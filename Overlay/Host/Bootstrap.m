#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/message.h>

@protocol AJOverlayCreating
+ (UIViewController *)makeController;
+ (void)pause;
+ (void)resume;
+ (void)stop;
@end

static Class<AJOverlayCreating> Factory(void) {
    return (Class<AJOverlayCreating>)NSClassFromString(@"AJOverlayFactory");
}
static BOOL requestedVisible;

static BOOL DeviceLocked(void) {
    Class cls = NSClassFromString(@"SBLockScreenManager");
    SEL shared = NSSelectorFromString(@"sharedInstance");
    SEL locked = NSSelectorFromString(@"isUILocked");
    if (![cls respondsToSelector:shared]) return YES;
    id manager = ((id (*)(id, SEL))objc_msgSend)(cls, shared);
    if (![manager respondsToSelector:locked]) return YES;
    return ((BOOL (*)(id, SEL))objc_msgSend)(manager, locked);
}

@interface AJOverlayWindow : UIWindow
@property(nonatomic, weak) UIView *panel;
@end
@implementation AJOverlayWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || !self.panel) return nil;
    CGPoint local = [self.panel convertPoint:point fromView:self];
    if (![self.panel pointInside:local withEvent:event]) return nil;
    return [super hitTest:point withEvent:event];
}
@end

@interface AJOverlayController : UIViewController
@property(nonatomic, strong) UIView *panel;
@property(nonatomic, strong) UIViewController *joystick;
@property(nonatomic, strong) UIButton *collapseButton;
@property(nonatomic) BOOL collapsed;
@property(nonatomic) CGFloat panelScale;
@property(nonatomic) CGPoint dragStart;
- (void)pauseInput;
- (void)resumeInput;
@end

@implementation AJOverlayController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
    self.panelScale = 1;
    self.panel = [[UIView alloc] initWithFrame:CGRectMake(20, 260, 250, 295)];
    self.panel.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.88];
    self.panel.layer.cornerRadius = 20;
    self.panel.clipsToBounds = YES;
    [self.view addSubview:self.panel];

    UILabel *handle = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, 148, 40)];
    handle.text = @"Andromeda  ⠿";
    handle.textColor = UIColor.whiteColor;
    handle.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    handle.userInteractionEnabled = YES;
    [handle addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(movePanel:)]];
    [self.panel addSubview:handle];

    self.collapseButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.collapseButton.frame = CGRectMake(165, 0, 40, 40);
    [self.collapseButton setTitle:@"−" forState:UIControlStateNormal];
    self.collapseButton.tintColor = UIColor.whiteColor;
    [self.collapseButton addTarget:self action:@selector(toggleCollapse) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:self.collapseButton];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(205, 0, 40, 40);
    close.tintColor = UIColor.whiteColor;
    [close setTitle:@"×" forState:UIControlStateNormal];
    [close addTarget:self action:@selector(closeOverlay) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:close];

    self.joystick = [Factory() makeController];
    if (self.joystick) {
        [self addChildViewController:self.joystick];
        self.joystick.view.frame = CGRectMake(0, 40, 250, 255);
        [self.panel addSubview:self.joystick.view];
        [self.joystick didMoveToParentViewController:self];
    }
    UIPinchGestureRecognizer *pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(resizePanel:)];
    [self.panel addGestureRecognizer:pinch];
    NSUserDefaults *prefs = [NSUserDefaults standardUserDefaults];
    if ([prefs objectForKey:@"AndromedaOverlayX"]) {
        self.panel.center = CGPointMake([prefs doubleForKey:@"AndromedaOverlayX"],
                                       [prefs doubleForKey:@"AndromedaOverlayY"]);
    }
}
- (BOOL)prefersStatusBarHidden { return YES; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self constrainPanel];
}
- (void)constrainPanel {
    UIEdgeInsets insets = self.view.safeAreaInsets;
    CGRect area = UIEdgeInsetsInsetRect(self.view.bounds, insets);
    if (area.size.width > 12 && area.size.height > 12) {
        CGFloat fit = MIN((area.size.width - 12) / self.panel.bounds.size.width,
                          (area.size.height - 12) / self.panel.bounds.size.height);
        self.panelScale = MIN(self.panelScale, fit);
        self.panel.transform = CGAffineTransformMakeScale(self.panelScale, self.panelScale);
    }
    CGFloat halfW = CGRectGetWidth(self.panel.bounds) * self.panelScale / 2;
    CGFloat halfH = CGRectGetHeight(self.panel.bounds) * self.panelScale / 2;
    CGFloat minX = CGRectGetMinX(area) + halfW + 6;
    CGFloat maxX = MAX(minX, CGRectGetMaxX(area) - halfW - 6);
    CGFloat minY = CGRectGetMinY(area) + halfH + 6;
    CGFloat maxY = MAX(minY, CGRectGetMaxY(area) - halfH - 6);
    self.panel.center = CGPointMake(MIN(MAX(self.panel.center.x, minX), maxX),
                                   MIN(MAX(self.panel.center.y, minY), maxY));
}
- (void)savePosition {
    NSUserDefaults *prefs = [NSUserDefaults standardUserDefaults];
    [prefs setDouble:self.panel.center.x forKey:@"AndromedaOverlayX"];
    [prefs setDouble:self.panel.center.y forKey:@"AndromedaOverlayY"];
}
- (void)pauseInput { [Factory() pause]; }
- (void)resumeInput { if (!self.collapsed) [Factory() resume]; }
- (void)movePanel:(UIPanGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [self pauseInput];
        self.dragStart = self.panel.center;
    }
    CGPoint delta = [gesture translationInView:self.view];
    self.panel.center = CGPointMake(self.dragStart.x + delta.x, self.dragStart.y + delta.y);
    [self constrainPanel];
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        [self savePosition];
        [self resumeInput];
    }
}
- (void)resizePanel:(UIPinchGestureRecognizer *)gesture {
    [self pauseInput];
    self.panelScale = MIN(1.2, MAX(0.7, self.panelScale * gesture.scale));
    gesture.scale = 1;
    self.panel.transform = CGAffineTransformMakeScale(self.panelScale, self.panelScale);
    [self constrainPanel];
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        [self resumeInput];
    }
}
- (void)toggleCollapse {
    [self pauseInput];
    self.collapsed = !self.collapsed;
    self.joystick.view.hidden = self.collapsed;
    self.panel.bounds = CGRectMake(0, 0, 250, self.collapsed ? 40 : 295);
    [self.collapseButton setTitle:self.collapsed ? @"+" : @"−" forState:UIControlStateNormal];
    [self constrainPanel];
    [self resumeInput];
}
- (void)closeOverlay {
    requestedVisible = NO;
    [self pauseInput];
    self.view.window.hidden = YES;
    [Factory() stop];
}
@end

static AJOverlayWindow *overlayWindow;
static AJOverlayController *overlayController;

static void RefreshVisibility(void) {
    if (!requestedVisible || DeviceLocked()) {
        [overlayController pauseInput];
        overlayWindow.hidden = YES;
        return;
    }
    if (!overlayWindow) {
        overlayController = [AJOverlayController new];
        UIWindowScene *scene = nil;
        for (UIScene *candidate in UIApplication.sharedApplication.connectedScenes) {
            if ([candidate isKindOfClass:UIWindowScene.class]
                && candidate.activationState == UISceneActivationStateForegroundActive) {
                scene = (UIWindowScene *)candidate;
                break;
            }
        }
        overlayWindow = scene ? [[AJOverlayWindow alloc] initWithWindowScene:scene]
                              : [[AJOverlayWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
        overlayWindow.frame = UIScreen.mainScreen.bounds;
        overlayWindow.backgroundColor = UIColor.clearColor;
        overlayWindow.windowLevel = UIWindowLevelAlert + 100;
        overlayWindow.rootViewController = overlayController;
        [overlayController loadViewIfNeeded];
        overlayWindow.panel = overlayController.panel;
    }
    // Do not take key-window status away from the foreground application.
    overlayWindow.hidden = NO;
    [overlayController resumeInput];
}

static void DarwinEvent(CFNotificationCenterRef center, void *observer, CFStringRef name,
                        const void *object, CFDictionaryRef info) {
    NSString *event = (__bridge NSString *)name;
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([event isEqualToString:@"com.chaitu.andromeda.overlay.show"]) requestedVisible = YES;
        if ([event isEqualToString:@"com.chaitu.andromeda.overlay.hide"]) requestedVisible = NO;
        RefreshVisibility();
    });
}

__attribute__((constructor)) static void InitializeOverlay(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        CFNotificationCenterRef center = CFNotificationCenterGetDarwinNotifyCenter();
        CFNotificationCenterAddObserver(center, NULL, DarwinEvent,
            CFSTR("com.chaitu.andromeda.overlay.show"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(center, NULL, DarwinEvent,
            CFSTR("com.chaitu.andromeda.overlay.hide"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(center, NULL, DarwinEvent,
            CFSTR("com.apple.springboard.lockstate"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationProtectedDataWillBecomeUnavailable
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                [overlayController pauseInput];
                overlayWindow.hidden = YES;
            }];
    });
}
