#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/message.h>

@protocol AJOverlayCreating
+ (UIViewController *)makeJoystickController;
+ (UIViewController *)makeOptionsController;
+ (double)joystickSize;
+ (double)overlayOpacity;
+ (BOOL)joystickVisible;
+ (BOOL)isPaused;
+ (void)showSection:(NSString *)section;
+ (void)toggleJoystick;
+ (void)togglePause;
+ (void)pause;
+ (void)resume;
+ (void)stop;
@end
static Class<AJOverlayCreating> Factory(void) {
    return (Class<AJOverlayCreating>)NSClassFromString(@"AJOverlayFactory");
}
static BOOL requestedVisible;
static UIColor *Blue(void) { return [UIColor colorWithRed:0.30 green:0.55 blue:0.96 alpha:1]; }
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
@property(nonatomic, copy) NSArray<UIView *> *interactiveViews;
@end
@implementation AJOverlayWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden) return nil;
    for (UIView *control in self.interactiveViews) {
        BOOL visible = control.window == self;
        for (UIView *ancestor = control; ancestor && ancestor != self; ancestor = ancestor.superview) {
            if (ancestor.hidden || ancestor.alpha <= 0.01) { visible = NO; break; }
        }
        if (visible && [control pointInside:[control convertPoint:point fromView:self] withEvent:event]) {
            return [super hitTest:point withEvent:event];
        }
    }
    return nil;
}
@end

@interface AJStickContainer : UIView
@property(nonatomic) CGFloat diameter;
@end
@implementation AJStickContainer
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    CGRect handle = CGRectMake((self.bounds.size.width - 60) / 2, 0, 60, 22);
    if (CGRectContainsPoint(handle, point)) return YES;
    CGPoint center = CGPointMake(self.bounds.size.width / 2, 26 + self.diameter / 2);
    return hypot(point.x - center.x, point.y - center.y) <= self.diameter / 2;
}
@end

@interface AJMenuButton : UIButton
@property(nonatomic, strong) UIView *circle;
@property(nonatomic, strong) UIImageView *icon;
@property(nonatomic, strong) UILabel *caption;
@property(nonatomic) BOOL labelOnLeft;
@end
@implementation AJMenuButton
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.circle = [UIView new];
        self.circle.backgroundColor = UIColor.whiteColor;
        self.circle.layer.cornerRadius = 22;
        self.circle.layer.borderWidth = 2;
        self.circle.layer.borderColor = Blue().CGColor;
        self.circle.userInteractionEnabled = NO;
        [self addSubview:self.circle];
        self.icon = [UIImageView new];
        self.icon.tintColor = Blue();
        self.icon.contentMode = UIViewContentModeScaleAspectFit;
        [self.circle addSubview:self.icon];
        self.caption = [UILabel new];
        self.caption.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        self.caption.textColor = [UIColor colorWithWhite:0.12 alpha:1];
        self.caption.backgroundColor = UIColor.whiteColor;
        self.caption.layer.cornerRadius = 12;
        self.caption.clipsToBounds = YES;
        self.caption.textAlignment = NSTextAlignmentCenter;
        [self addSubview:self.caption];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat x = self.labelOnLeft ? self.bounds.size.width - 44 : 0;
    self.circle.frame = CGRectMake(x, 0, 44, 44);
    self.icon.frame = CGRectMake(11, 11, 22, 22);
    self.caption.frame = CGRectMake(self.labelOnLeft ? 0 : 50, 5, 112, 34);
    self.caption.hidden = self.bounds.size.width < 100;
}
@end

@interface AJOverlayController : UIViewController
@property(nonatomic, strong) UIButton *bubble;
@property(nonatomic, strong) UIButton *feedButton;
@property(nonatomic) BOOL feedVisible;
@property(nonatomic, strong) AJStickContainer *stick;
@property(nonatomic, strong) UILabel *dragHandle;
@property(nonatomic, strong) UIViewController *joystick;
@property(nonatomic, strong) UIViewController *options;
@property(nonatomic, strong) UIView *optionsCard;
@property(nonatomic, strong) UILabel *cardTitle;
@property(nonatomic, strong) UIButton *cardClose;
@property(nonatomic, copy) NSArray<AJMenuButton *> *actions;
@property(nonatomic) BOOL expanded;
@property(nonatomic) BOOL optionsVisible;
@property(nonatomic) CGPoint dragStart;
- (void)pauseInput;
- (void)resumeInput;
@end

@implementation AJOverlayController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
    self.bubble = [UIButton buttonWithType:UIButtonTypeSystem];
    self.bubble.bounds = CGRectMake(0, 0, 56, 56);
    self.bubble.center = CGPointMake(42, 200);
    self.bubble.backgroundColor = Blue();
    self.bubble.tintColor = UIColor.whiteColor;
    self.bubble.layer.cornerRadius = 28;
    self.bubble.accessibilityLabel = @"Open floating controls";
    [self.bubble addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];
    [self.bubble addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(moveBubble:)]];
    [self.view addSubview:self.bubble];

    self.feedButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.feedButton.backgroundColor = [UIColor colorWithRed:0.30 green:0.22 blue:0.58 alpha:1];
    self.feedButton.tintColor = UIColor.whiteColor;
    [self.feedButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [self.feedButton setTitle:@"Feed" forState:UIControlStateNormal];
    [self.feedButton setImage:[UIImage systemImageNamed:@"list.bullet"] forState:UIControlStateNormal];
    self.feedButton.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    self.feedButton.layer.cornerRadius = 22;
    self.feedButton.accessibilityLabel = @"Feed";
    self.feedButton.accessibilityHint = @"Opens the sample feed. Touch and hold for filters.";
    [self.feedButton addTarget:self action:@selector(toggleFeed) forControlEvents:UIControlEventTouchUpInside];
    UILongPressGestureRecognizer *holdFeed = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(holdFeed:)];
    [self.feedButton addGestureRecognizer:holdFeed];
    [self.view addSubview:self.feedButton];

    self.stick = [AJStickContainer new];
    self.stick.center = CGPointMake(UIScreen.mainScreen.bounds.size.width - 100,
                                    UIScreen.mainScreen.bounds.size.height - 190);
    [self.view addSubview:self.stick];
    self.dragHandle = [UILabel new];
    self.dragHandle.text = @"✥";
    self.dragHandle.font = [UIFont systemFontOfSize:20 weight:UIFontWeightSemibold];
    self.dragHandle.textAlignment = NSTextAlignmentCenter;
    self.dragHandle.textColor = Blue();
    self.dragHandle.backgroundColor = [UIColor colorWithWhite:1 alpha:0.9];
    self.dragHandle.layer.cornerRadius = 11;
    self.dragHandle.clipsToBounds = YES;
    self.dragHandle.userInteractionEnabled = YES;
    self.dragHandle.accessibilityLabel = @"Move joystick";
    [self.dragHandle addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(moveStick:)]];
    [self.stick addSubview:self.dragHandle];
    self.joystick = [Factory() makeJoystickController];
    if (self.joystick) {
        [self addChildViewController:self.joystick];
        [self.stick addSubview:self.joystick.view];
        [self.joystick didMoveToParentViewController:self];
    }

    NSArray *symbols = @[@"mappin.and.ellipse", @"speedometer", @"slider.horizontal.3", @"gamecontroller", @"pause.fill", @"stop.fill", @"map.fill"];
    NSArray *labels = @[@"Teleport", @"Speed", @"Appearance", @"Show joystick", @"Pause", @"Stop", @"Map"];
    NSMutableArray *buttons = [NSMutableArray new];
    for (NSInteger i = 0; i < labels.count; i++) {
        AJMenuButton *button = [[AJMenuButton alloc] initWithFrame:CGRectZero];
        button.tag = i;
        button.icon.image = [UIImage systemImageNamed:symbols[i]];
        button.caption.text = labels[i];
        button.accessibilityLabel = labels[i];
        [button addTarget:self action:@selector(actionTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:button];
        [buttons addObject:button];
    }
    self.actions = buttons;
    self.optionsCard = [UIView new];
    self.optionsCard.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    self.optionsCard.backgroundColor = UIColor.whiteColor;
    self.optionsCard.layer.cornerRadius = 16;
    self.optionsCard.clipsToBounds = YES;
    [self.view addSubview:self.optionsCard];
    self.cardTitle = [UILabel new];
    self.cardTitle.text = @"Floating controls";
    self.cardTitle.textColor = [UIColor colorWithWhite:0.12 alpha:1];
    self.cardTitle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    [self.optionsCard addSubview:self.cardTitle];
    self.cardClose = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.cardClose setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    self.cardClose.tintColor = [UIColor colorWithWhite:0.25 alpha:1];
    self.cardClose.accessibilityLabel = @"Close options";
    [self.cardClose addTarget:self action:@selector(closeOptions) forControlEvents:UIControlEventTouchUpInside];
    [self.optionsCard addSubview:self.cardClose];
    self.options = [Factory() makeOptionsController];
    if (self.options) {
        [self addChildViewController:self.options];
        [self.optionsCard addSubview:self.options.view];
        [self.options didMoveToParentViewController:self];
    }
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:@"AJBubbleX"]) self.bubble.center = CGPointMake([defaults doubleForKey:@"AJBubbleX"], [defaults doubleForKey:@"AJBubbleY"]);
    if ([defaults objectForKey:@"AJStickX"]) self.stick.center = CGPointMake([defaults doubleForKey:@"AJStickX"], [defaults doubleForKey:@"AJStickY"]);
    __weak AJOverlayController *weakSelf = self;
    [[NSNotificationCenter defaultCenter] addObserverForName:@"AndromedaOverlayPreferencesChanged" object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { [weakSelf layoutControls]; }];
}
- (BOOL)prefersStatusBarHidden { return YES; }
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; [self layoutControls]; }
- (CGRect)usableArea { return UIEdgeInsetsInsetRect(self.view.bounds, self.view.safeAreaInsets); }
- (void)constrain:(UIView *)item inArea:(CGRect)area {
    CGFloat halfW = item.bounds.size.width / 2, halfH = item.bounds.size.height / 2;
    CGFloat minX = CGRectGetMinX(area) + halfW + 6, minY = CGRectGetMinY(area) + halfH + 6;
    CGFloat maxX = MAX(minX, CGRectGetMaxX(area) - halfW - 6), maxY = MAX(minY, CGRectGetMaxY(area) - halfH - 6);
    item.center = CGPointMake(MIN(MAX(item.center.x, minX), maxX), MIN(MAX(item.center.y, minY), maxY));
}
- (void)layoutControls {
    if (!self.bubble) return;
    CGRect area = [self usableArea];
    if (area.size.width <= 0 || area.size.height <= 0) return;
    CGFloat opacity = MIN(1, MAX(0.2, [Factory() overlayOpacity]));
    CGFloat diameter = MIN(220, MAX(90, [Factory() joystickSize]));
    self.stick.diameter = diameter;
    self.stick.bounds = CGRectMake(0, 0, diameter + 20, diameter + 34);
    self.dragHandle.frame = CGRectMake((diameter - 40) / 2, 0, 60, 22);
    self.joystick.view.frame = CGRectMake(10, 26, diameter, diameter);
    self.stick.hidden = ![Factory() joystickVisible];
    self.stick.alpha = opacity;
    self.bubble.alpha = opacity;
    [self constrain:self.bubble inArea:area];
    [self constrain:self.stick inArea:area];
    CGRect feedFrame = CGRectMake(CGRectGetMinX(area) + 12, CGRectGetMaxY(area) - 56, 84, 44);
    if (CGRectIntersectsRect(feedFrame, self.bubble.frame)) feedFrame.origin.y -= 64;
    self.feedButton.frame = feedFrame;
    [self.bubble setImage:[UIImage systemImageNamed:self.expanded ? @"xmark" : @"location.fill"] forState:UIControlStateNormal];
    self.bubble.accessibilityLabel = self.expanded ? @"Collapse floating controls" : @"Expand floating controls";
    NSInteger count = self.actions.count;
    // Keep all seven actions reachable on short landscape screens.
    NSInteger columns = count * 52 - 8 > area.size.height - 12 ? 2 : 1;
    NSInteger rows = (count + columns - 1) / columns;
    CGFloat height = rows * 52 - 8;
    CGFloat buttonWidth = self.optionsVisible || columns > 1 ? 44 : 164;
    CGFloat width = columns * (buttonWidth + 8) - 8;
    BOOL leftLabels = self.bubble.center.x > CGRectGetMidX(area);
    CGFloat x = leftLabels ? self.bubble.center.x + 22 - width : self.bubble.center.x - 22;
    CGFloat y = CGRectGetMaxY(self.bubble.frame) + 10;
    if (y + height > CGRectGetMaxY(area) - 6) y = CGRectGetMinY(self.bubble.frame) - height - 10;
    if (y < CGRectGetMinY(area) + 6) {
        // On short landscape screens, put the stack beside the blue anchor.
        x = leftLabels ? CGRectGetMinX(self.bubble.frame) - width - 10 : CGRectGetMaxX(self.bubble.frame) + 10;
        y = self.bubble.center.y - height / 2;
    }
    x = MIN(MAX(x, CGRectGetMinX(area) + 6), MAX(CGRectGetMinX(area) + 6, CGRectGetMaxX(area) - width - 6));
    y = MIN(MAX(y, CGRectGetMinY(area) + 6), MAX(CGRectGetMinY(area) + 6, CGRectGetMaxY(area) - height - 6));
    for (NSInteger i = 0; i < self.actions.count; i++) {
        AJMenuButton *button = self.actions[i];
        button.frame = CGRectMake(x + (i / rows) * (buttonWidth + 8), y + (i % rows) * 52, buttonWidth, 44);
        button.labelOnLeft = leftLabels;
        button.hidden = !self.expanded || self.feedVisible;
        button.alpha = opacity;
        [button setNeedsLayout];
    }
    AJMenuButton *visibility = self.actions[3];
    visibility.caption.text = [Factory() joystickVisible] ? @"Hide joystick" : @"Show joystick";
    visibility.accessibilityLabel = visibility.caption.text;
    AJMenuButton *pause = self.actions[4];
    pause.icon.image = [UIImage systemImageNamed:[Factory() isPaused] ? @"play.fill" : @"pause.fill"];
    pause.caption.text = [Factory() isPaused] ? @"Resume" : @"Pause";
    pause.accessibilityLabel = pause.caption.text;
    CGFloat cardW = MIN(292, area.size.width - 12), cardH = MIN(430, area.size.height - 12);
    CGFloat cardX = leftLabels ? CGRectGetMinX(self.bubble.frame) - cardW - 10 : CGRectGetMaxX(self.bubble.frame) + 10;
    CGFloat cardY = self.bubble.center.y - 28;
    cardX = MIN(MAX(cardX, CGRectGetMinX(area) + 6), CGRectGetMaxX(area) - cardW - 6);
    cardY = MIN(MAX(cardY, CGRectGetMinY(area) + 6), CGRectGetMaxY(area) - cardH - 6);
    if (self.feedVisible) {
        cardX = CGRectGetMidX(area) - cardW / 2;
        cardY = MAX(CGRectGetMinY(area) + 6, CGRectGetMinY(feedFrame) - cardH - 8);
    }
    self.optionsCard.frame = CGRectMake(cardX, cardY, cardW, cardH);
    self.optionsCard.alpha = 1;
    self.optionsCard.hidden = !self.feedVisible && (!self.optionsVisible || !self.expanded);
    self.cardTitle.frame = CGRectMake(14, 0, cardW - 54, 40);
    self.cardClose.frame = CGRectMake(cardW - 40, 0, 40, 40);
    self.options.view.frame = CGRectMake(0, 40, cardW, cardH - 40);
}
- (void)pauseInput { [Factory() pause]; }
- (void)resumeInput { [Factory() resume]; }
- (void)toggleMenu {
    [self pauseInput];
    self.expanded = !self.expanded;
    self.feedVisible = NO;
    self.optionsVisible = NO;
    [self layoutControls];
    [self resumeInput];
}
- (void)closeOptions {
    self.optionsVisible = NO;
    self.feedVisible = NO;
    [self layoutControls];
}
- (void)openFeedShowingFilters:(BOOL)showFilters {
    self.optionsVisible = NO;
    self.feedVisible = YES;
    self.cardTitle.text = @"Feed";
    [Factory() showSection:showFilters ? @"feed-filters" : @"feed"];
    [self layoutControls];
}
- (void)toggleFeed {
    if (self.feedVisible) [self closeOptions];
    else [self openFeedShowingFilters:NO];
}
- (void)holdFeed:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) [self openFeedShowingFilters:YES];
}
- (void)actionTapped:(AJMenuButton *)sender {
    [self pauseInput];
    if (sender.tag < 3) {
        NSArray *sections = @[@"teleport", @"speed", @"appearance"];
        NSArray *titles = @[@"Teleport", @"Speed", @"Appearance"];
        [Factory() showSection:sections[sender.tag]];
        self.cardTitle.text = titles[sender.tag];
        self.optionsVisible = YES;
    } else if (sender.tag == 3) {
        [Factory() toggleJoystick];
    } else if (sender.tag == 4) {
        [Factory() togglePause];
    } else if (sender.tag == 6) {
        [Factory() showSection:@"map"];
        self.cardTitle.text = @"Map";
        self.optionsVisible = YES;
    } else {
        requestedVisible = NO;
        self.view.window.hidden = YES;
        [Factory() stop];
        return;
    }
    [self layoutControls];
    [self resumeInput];
}
- (void)savePositions {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setDouble:self.bubble.center.x forKey:@"AJBubbleX"];
    [defaults setDouble:self.bubble.center.y forKey:@"AJBubbleY"];
    [defaults setDouble:self.stick.center.x forKey:@"AJStickX"];
    [defaults setDouble:self.stick.center.y forKey:@"AJStickY"];
}
- (void)move:(UIPanGestureRecognizer *)gesture item:(UIView *)item {
    if (gesture.state == UIGestureRecognizerStateBegan) { [self pauseInput]; self.dragStart = item.center; }
    CGPoint delta = [gesture translationInView:self.view];
    item.center = CGPointMake(self.dragStart.x + delta.x, self.dragStart.y + delta.y);
    [self layoutControls];
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        [self savePositions];
        [self resumeInput];
    }
}
- (void)moveBubble:(UIPanGestureRecognizer *)gesture { [self move:gesture item:self.bubble]; }
- (void)moveStick:(UIPanGestureRecognizer *)gesture { [self move:gesture item:self.stick]; }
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
            if ([candidate isKindOfClass:UIWindowScene.class] && candidate.activationState == UISceneActivationStateForegroundActive) {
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
        NSMutableArray *controls = [NSMutableArray arrayWithArray:overlayController.actions];
        [controls addObjectsFromArray:@[overlayController.bubble, overlayController.feedButton, overlayController.stick, overlayController.optionsCard]];
        overlayWindow.interactiveViews = controls;
    }
    overlayWindow.hidden = NO;
    [overlayController resumeInput];
}
static void DarwinEvent(CFNotificationCenterRef center, void *observer, CFStringRef name,
                        const void *object, CFDictionaryRef info) {
    NSString *event = (__bridge NSString *)name;
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([event isEqualToString:@"com.chaitu.andromeda.overlay.show"]) {
            requestedVisible = YES;
            overlayController.expanded = NO;
            overlayController.optionsVisible = NO;
            overlayController.feedVisible = NO;
            [overlayController layoutControls];
        }
        if ([event isEqualToString:@"com.chaitu.andromeda.overlay.hide"]) requestedVisible = NO;
        RefreshVisibility();
    });
}
__attribute__((constructor)) static void InitializeOverlay(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        CFNotificationCenterRef center = CFNotificationCenterGetDarwinNotifyCenter();
        CFNotificationCenterAddObserver(center, NULL, DarwinEvent, CFSTR("com.chaitu.andromeda.overlay.show"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(center, NULL, DarwinEvent, CFSTR("com.chaitu.andromeda.overlay.hide"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(center, NULL, DarwinEvent, CFSTR("com.apple.springboard.lockstate"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationProtectedDataWillBecomeUnavailable object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                [overlayController pauseInput];
                overlayWindow.hidden = YES;
            }];
    });
}
