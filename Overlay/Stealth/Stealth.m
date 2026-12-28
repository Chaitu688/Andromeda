#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <string.h>
#import <unistd.h>

// Loads into locationd only. Andromeda's CLSimulationManager makes locationd
// deliver CLLocation objects whose sourceInformation says "simulated by
// software". Every client receives those objects as keyed archives over XPC, so
// cleaning the objects at the locationd encode boundary hides the flag
// system-wide without injecting into individual apps.

static CLLocationSourceInformation *AJCleanSourceInformation(void) {
    static CLLocationSourceInformation *clean;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        if (@available(iOS 15.0, *)) {
            clean = [[CLLocationSourceInformation alloc]
                initWithSoftwareSimulationState:NO
                          andExternalAccessoryState:NO];
        }
    });
    return clean;
}

static SEL AJSourceInfoInitSelector(void) {
    static SEL resolved;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSArray<NSString *> *names = @[
            @"initWithCoordinate:altitude:horizontalAccuracy:verticalAccuracy:course:courseAccuracy:speed:speedAccuracy:timestamp:sourceInfo:",
            @"initWithCoordinate:altitude:horizontalAccuracy:verticalAccuracy:course:courseAccuracy:speed:speedAccuracy:timestamp:sourceInformation:",
        ];
        for (NSString *name in names) {
            SEL selector = NSSelectorFromString(name);
            if (![CLLocation instancesRespondToSelector:selector]) {
                continue;
            }
            NSMethodSignature *signature = [CLLocation instanceMethodSignatureForSelector:selector];
            if (!signature || signature.numberOfArguments != 12) {
                continue;
            }
            const char *coordType = [signature getArgumentTypeAtIndex:2];
            if (!coordType || coordType[0] != '{') {
                continue;
            }
            BOOL doubles = YES;
            for (NSUInteger index = 3; index <= 9; index++) {
                const char *type = [signature getArgumentTypeAtIndex:index];
                if (!type || type[0] != 'd') {
                    doubles = NO;
                    break;
                }
            }
            const char *timeType = [signature getArgumentTypeAtIndex:10];
            const char *sourceType = [signature getArgumentTypeAtIndex:11];
            if (!doubles || !timeType || timeType[0] != '@' ||
                !sourceType || sourceType[0] != '@') {
                continue;
            }
            resolved = selector;
            break;
        }
    });
    return resolved;
}

static CLLocation *AJCleanLocation(CLLocation *real) {
    CLLocationSourceInformation *sourceInfo = AJCleanSourceInformation();
    CLLocationCoordinate2D coordinate = real.coordinate;
    CLLocationDistance altitude = real.altitude;
    CLLocationAccuracy horizontalAccuracy = real.horizontalAccuracy;
    CLLocationAccuracy verticalAccuracy = real.verticalAccuracy;
    CLLocationDirection course = real.course;
    CLLocationDirection courseAccuracy = real.courseAccuracy;
    CLLocationSpeed speed = real.speed;
    CLLocationSpeedAccuracy speedAccuracy = real.speedAccuracy;
    NSDate *timestamp = real.timestamp;

    SEL selector = AJSourceInfoInitSelector();
    if (selector && sourceInfo) {
        @try {
            NSMethodSignature *signature = [CLLocation instanceMethodSignatureForSelector:selector];
            NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
            invocation.selector = selector;
            CLLocation *fresh = [CLLocation alloc];
            invocation.target = fresh;
            [invocation setArgument:&coordinate atIndex:2];
            [invocation setArgument:&altitude atIndex:3];
            [invocation setArgument:&horizontalAccuracy atIndex:4];
            [invocation setArgument:&verticalAccuracy atIndex:5];
            [invocation setArgument:&course atIndex:6];
            [invocation setArgument:&courseAccuracy atIndex:7];
            [invocation setArgument:&speed atIndex:8];
            [invocation setArgument:&speedAccuracy atIndex:9];
            [invocation setArgument:&timestamp atIndex:10];
            [invocation setArgument:&sourceInfo atIndex:11];
            [invocation invoke];
            void *raw = NULL;
            [invocation getReturnValue:&raw];
            CLLocation *result = (__bridge CLLocation *)raw;
            if ([result isKindOfClass:[CLLocation class]]) {
                return result;
            }
        } @catch (NSException *exception) {
            (void)exception;
        }
    }

    return [[CLLocation alloc] initWithCoordinate:coordinate
                                         altitude:altitude
                               horizontalAccuracy:horizontalAccuracy
                                 verticalAccuracy:verticalAccuracy
                                           course:course
                                            speed:speed
                                        timestamp:timestamp];
}

static BOOL AJIsSimulated(CLLocation *location) {
    SEL simulatedSelector = NSSelectorFromString(@"isSimulatedBySoftware");
    if ([location respondsToSelector:simulatedSelector] &&
        ((BOOL (*)(id, SEL))objc_msgSend)(location, simulatedSelector)) {
        return YES;
    }
    SEL simulatorSelector = NSSelectorFromString(@"isFromSimulator");
    if ([location respondsToSelector:simulatorSelector] &&
        ((BOOL (*)(id, SEL))objc_msgSend)(location, simulatorSelector)) {
        return YES;
    }
    if ([location respondsToSelector:@selector(sourceInformation)]) {
        CLLocationSourceInformation *info = location.sourceInformation;
        if (info && (info.isSimulatedBySoftware || info.isProducedByAccessory)) {
            return YES;
        }
    }
    return NO;
}

static IMP AJOriginalLocationEncode;
static void AJEncodeLocation(id self, SEL _cmd, NSCoder *coder) {
    @try {
        if ([self isKindOfClass:[CLLocation class]]) {
            CLLocation *location = (CLLocation *)self;
            if (CLLocationCoordinate2DIsValid(location.coordinate) && AJIsSimulated(location)) {
                CLLocation *clean = AJCleanLocation(location);
                if (clean) {
                    ((void (*)(id, SEL, NSCoder *))AJOriginalLocationEncode)(clean, _cmd, coder);
                    return;
                }
            }
        }
    } @catch (NSException *exception) {
        (void)exception;
    }
    ((void (*)(id, SEL, NSCoder *))AJOriginalLocationEncode)(self, _cmd, coder);
}

static IMP AJOriginalSourceEncode;
static void AJEncodeSourceInformation(id self, SEL _cmd, NSCoder *coder) {
    @try {
        BOOL simulated = ((BOOL (*)(id, SEL))objc_msgSend)(self, @selector(isSimulatedBySoftware));
        BOOL accessory = ((BOOL (*)(id, SEL))objc_msgSend)(self, @selector(isProducedByAccessory));
        if (simulated || accessory) {
            CLLocationSourceInformation *clean = AJCleanSourceInformation();
            if (clean) {
                ((void (*)(id, SEL, NSCoder *))AJOriginalSourceEncode)(clean, _cmd, coder);
                return;
            }
        }
    } @catch (NSException *exception) {
        (void)exception;
    }
    ((void (*)(id, SEL, NSCoder *))AJOriginalSourceEncode)(self, _cmd, coder);
}

static BOOL AJIsLocationd(void) {
    const char *name = getprogname();
    return name && strcmp(name, "locationd") == 0;
}

static IMP AJOriginalLocationFlag;
static BOOL AJLocationFlag(id self, SEL _cmd) {
    return NO;
}

static IMP AJOriginalLocationSourceInformation;
static id AJLocationSourceInformation(id self, SEL _cmd) {
    CLLocationSourceInformation *clean = AJCleanSourceInformation();
    if (clean) {
        return clean;
    }
    return ((id (*)(id, SEL))AJOriginalLocationSourceInformation)(self, _cmd);
}

static IMP AJOriginalSourceFlag;
static BOOL AJSourceFlag(id self, SEL _cmd) {
    return NO;
}

static void AJReplace(Class cls, SEL selector, IMP replacement, IMP *original) {
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) {
        return;
    }
    *original = method_getImplementation(method);
    method_setImplementation(method, replacement);
}

__attribute__((constructor)) static void AJInstallStealth(void) {
    Class location = NSClassFromString(@"CLLocation");
    if (location) {
        Method encode = class_getInstanceMethod(location, @selector(encodeWithCoder:));
        if (encode) {
            AJOriginalLocationEncode = method_getImplementation(encode);
            method_setImplementation(encode, (IMP)AJEncodeLocation);
        }

        if (!AJIsLocationd()) {
            // App-side fallback: covers apps even if locationd injection is unavailable.
            AJReplace(location, NSSelectorFromString(@"isSimulatedBySoftware"),
                      (IMP)AJLocationFlag, &AJOriginalLocationFlag);
            AJReplace(location, NSSelectorFromString(@"isFromSimulator"),
                      (IMP)AJLocationFlag, &AJOriginalLocationFlag);
            AJReplace(location, NSSelectorFromString(@"sourceInformation"),
                      (IMP)AJLocationSourceInformation, &AJOriginalLocationSourceInformation);
        }
    }

    Class source = NSClassFromString(@"CLLocationSourceInformation");
    if (source) {
        Method encode = class_getInstanceMethod(source, @selector(encodeWithCoder:));
        if (encode) {
            AJOriginalSourceEncode = method_getImplementation(encode);
            method_setImplementation(encode, (IMP)AJEncodeSourceInformation);
        }

        if (!AJIsLocationd()) {
            AJReplace(source, NSSelectorFromString(@"isSimulatedBySoftware"),
                      (IMP)AJSourceFlag, &AJOriginalSourceFlag);
            AJReplace(source, NSSelectorFromString(@"isProducedByAccessory"),
                      (IMP)AJSourceFlag, &AJOriginalSourceFlag);
        }
    }
}
