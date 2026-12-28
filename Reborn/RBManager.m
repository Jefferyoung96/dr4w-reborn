#import "RBManager.h"
#import "RBWindow.h"
#import "RBController.h"
#import "RBFloating.h"
#import "RBPrefs.h"
#import "RBSystemHooks.h"
#import "RBSettings.h"
#import "RBDiagnostics.h"
#import "RBTouchPolicy.h"
#import <QuartzCore/QuartzCore.h>

#import <notify.h>
static NSTimer       *gLayoutTimer = nil;
static RBVolumeSequence gVolumeSequence = {0};

static BOOL RBMayPresent(void) {
    if (!RBEnabledForBundle([[NSBundle mainBundle] bundleIdentifier])) return NO;
    if (RBIsSpringBoard()) return !RBDeviceIsLocked() && RBHomeIsVisible();
    return [UIApplication sharedApplication].applicationState == UIApplicationStateActive;
}

static void RBStopLayoutPolling(void) {
    [gLayoutTimer invalidate];
    gLayoutTimer = nil;
}

static void RBStartLayoutPolling(void) {
    if (RBIsSpringBoard()) return;
    if ([RBPrefs isAppDisabled:[[NSBundle mainBundle] bundleIdentifier]] &&
        ![[RBManager shared] isShowing]) return;
    if (gLayoutTimer) return;
    __block CGRect lastBounds = CGRectNull;
    gLayoutTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
        CGRect host = RBHostBounds();
        if (CGRectEqualToRect(host, lastBounds) && ![[RBManager shared] isUsingTouchSeparation]) return;
        lastBounds = host;
        [[RBManager shared] layoutForCurrentHost];
    }];
    gLayoutTimer.tolerance = 0.2;
}

BOOL RBIsSpringBoard(void) {
    return [[[NSBundle mainBundle] bundleIdentifier] isEqualToString:@"com.apple.springboard"];
}

/* Split View / Slide Over: the scene only owns part of the screen, so every
   overlay must live inside this rect instead of the full screen. */
CGRect RBHostBounds(void) {
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        if (s.activationState == UISceneActivationStateForegroundActive)
            return ((UIWindowScene *)s).coordinateSpace.bounds;
    }
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]])
            return ((UIWindowScene *)s).coordinateSpace.bounds;
    }
    for (UIWindow *window in [UIApplication sharedApplication].windows) {
        if (!window.hidden && window.windowLevel == UIWindowLevelNormal && window.rootViewController)
            return window.bounds;
    }
    return [UIScreen mainScreen].bounds;
}

@interface RBManager ()
- (void)toggle;
- (void)closeIfSeparationDisabled;
- (void)presentWithTouchSeparation:(BOOL)separation manual:(BOOL)manual;
- (void)touchSeparationSceneDidDeactivate:(UIScene *)scene;
@end

@implementation RBManager {
    RBWindow *_window;
    UIWindow *_previousKey;
    RBController *_embeddedController;
    __weak UIWindow *_embeddedHost;
    BOOL _manualSeparation;
    NSString *_separationFailure;
    NSUInteger _presentationGeneration;
}

+ (instancetype)shared {
    static RBManager *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[RBManager alloc] init]; });
    return shared;
}

#pragma mark - window

- (UIWindowScene *)activeScene {
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        if (s.activationState == UISceneActivationStateForegroundActive) return (UIWindowScene *)s;
    }
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if (RBIsSpringBoard() && [s isKindOfClass:[UIWindowScene class]]) return (UIWindowScene *)s;
    }
    return nil;
}

- (BOOL)isShowing {
    return _embeddedController != nil || (_window != nil && !_window.hidden);
}

- (BOOL)isUsingTouchSeparation { return _embeddedController != nil; }

// The Pencil recognizer must live in the same view hierarchy as host controls.
- (BOOL)isNormalVisibleHost:(UIWindow *)window {
    return window && !window.hidden && window.alpha > 0.01 &&
        window.windowLevel == UIWindowLevelNormal && window.rootViewController != nil;
}

- (BOOL)isEligibleTouchHost:(UIWindow *)window {
    if (![self isNormalVisibleHost:window]) return NO;
    UIViewController *root = window.rootViewController;
    UIView *view = root.viewIfLoaded;
    return view && view.window == window && !root.presentedViewController &&
        !view.hidden && view.alpha > 0.01 && !CGRectIsEmpty(view.bounds) &&
        ![view isKindOfClass:UIScrollView.class];
}

- (UIWindow *)touchSeparationHostForScene:(UIWindowScene *)scene {
    NSArray<UIWindow *> *windows = scene ? scene.windows : UIApplication.sharedApplication.windows;
    UIWindow *key = scene ? scene.keyWindow : UIApplication.sharedApplication.keyWindow;
    // A plugin floating window or transient keyboard may be key. It is never
    // a drawing host. Fall back only to one unambiguous eligible content window.
    BOOL normalKey = key && [windows containsObject:key] && [self isNormalVisibleHost:key];
    BOOL eligibleKey = normalKey && [self isEligibleTouchHost:key];
    UIWindow *only = nil;
    unsigned eligibleCount = 0;
    for (UIWindow *candidate in windows) {
        if ([self isEligibleTouchHost:candidate]) { eligibleCount++; only = candidate; }
    }
    RBTouchHostChoice choice = RBChooseTouchHost(normalKey, eligibleKey, eligibleCount);
    RBDiagnostic(@"touch.host-selection", [NSString stringWithFormat:
        @"normalKey=%d eligibleKey=%d eligibleCount=%u choice=%d",
        normalKey, eligibleKey, eligibleCount, (int)choice]);
    if (choice == RBTouchHostKey) return key;
    if (choice == RBTouchHostOnly) return only;
    _separationFailure = normalKey ? @"当前主窗口不可用（可能有弹窗）" :
        (eligibleCount > 1 ? @"存在多个候选窗口" : @"没有可用的应用主窗口");
    return nil;
}

- (BOOL)presentEmbeddedForScene:(UIWindowScene *)scene {
    UIWindow *host = [self touchSeparationHostForScene:scene];
    UIViewController *parent = host.rootViewController;
    if (!host || ![self isEligibleTouchHost:host]) return NO;

    RBController *controller = [[RBController alloc] init];
    controller.separatesPencilTouches = YES;
    controller.routingStatus = @"实际模式：笔指分流";
    [parent addChildViewController:controller];
    controller.view.frame = parent.view.bounds;
    controller.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [parent.view addSubview:controller.view];
    [controller didMoveToParentViewController:parent];
    [controller attachPencilRecognizerToHost:parent.view];
    _embeddedController = controller;
    _embeddedHost = host;
    RBDiagnostic(@"present.shown", @"mode=pencil-separation");
    RBStartLayoutPolling();
    [[RBFloating shared] hide];
    return YES;
}

- (void)present {
    [self presentWithTouchSeparation:(!RBIsSpringBoard() && RBSettingBool(@"touchSeparationEnabled", NO)) manual:NO];
}

- (void)presentWithTouchSeparation:(BOOL)separation manual:(BOOL)manual {
    if ([self isShowing]) return;
    _presentationGeneration++;
    _separationFailure = nil;
    _manualSeparation = manual;
    separation = separation && !RBIsSpringBoard();
    if (!RBMayPresent()) {
        RBDiagnostic(@"present.skipped", @"policy-or-foreground");
        return;
    }
    UIWindowScene *scene = [self activeScene];
    if (separation) {
        UIWindowScene *keyScene = UIApplication.sharedApplication.keyWindow.windowScene;
        if (keyScene && keyScene.activationState == UISceneActivationStateForegroundActive)
            scene = keyScene;
    }
    if (!RBPolicyCanHostWindow(scene != nil, [UIApplication sharedApplication].connectedScenes.count)) {
        RBDiagnostic(@"present.skipped", @"no-active-scene");
        return;
    }

    RBDiagnostic(@"touch.requested", [NSString stringWithFormat:@"requested=%d manual=%d", separation, manual]);
    if (separation) {
        // Do not let the floating ball interfere with key-window selection.
        [[RBFloating shared] hide];
        if ([self presentEmbeddedForScene:scene]) return;
        RBDiagnostic(@"present.fallback", _separationFailure ?: @"no-eligible-host");
    }

    _previousKey = [UIApplication sharedApplication].keyWindow;

    RBWindow *w = [[RBWindow alloc] initWithFrame:RBHostBounds()];
    if (scene) w.windowScene = scene;
    w.windowLevel = UIWindowLevelAlert + 1000.0;
    w.backgroundColor = [UIColor clearColor];
    RBController *controller = [[RBController alloc] init];
    controller.routingStatus = separation ?
        [NSString stringWithFormat:@"实际模式：传统（分流失败：%@）", _separationFailure ?: @"主窗口不可用"] :
        (RBIsSpringBoard() ? @"实际模式：传统（主屏幕）" : @"实际模式：传统（实验开关未生效或未开启）");
    w.rootViewController = controller;
    w.hidden = NO;
    [w makeKeyAndVisible];
    _window = w;
    RBDiagnostic(@"present.shown", scene ? @"scene=active" : @"scene=legacy");
    RBStartLayoutPolling();

    [[RBFloating shared] hide];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (self->_window != w) return;
        if (!RBMayPresent()) return;
        [self->_window makeKeyWindow];
        [self->_window setHidden:NO];
    });
}

- (void)dismiss {
    _presentationGeneration++;
    _manualSeparation = NO;
    if (_embeddedController) {
        RBController *controller = _embeddedController;
        _embeddedController = nil;
        _embeddedHost = nil;
        [controller detachPencilRecognizer];
        // Close a plugin-owned popover/sheet without dismissing a host-owned one.
        [controller dismissOwnedPresentation];
        [controller willMoveToParentViewController:nil];
        [controller.view removeFromSuperview];
        [controller removeFromParentViewController];
        [[RBFloating shared] refreshVisibility];
        if ([RBPrefs isAppDisabled:[[NSBundle mainBundle] bundleIdentifier]]) RBStopLayoutPolling();
        return;
    }
    if (!_window) return;

    if ([_window.rootViewController isKindOfClass:RBController.class])
        [(RBController *)_window.rootViewController dismissOwnedPresentation];
    _window.hidden = YES;
    _window.rootViewController = nil;
    _window = nil;

    BOOL canRestoreKey = RBIsSpringBoard() ? !RBDeviceIsLocked() :
        [UIApplication sharedApplication].applicationState == UIApplicationStateActive;
    if (_previousKey && !_previousKey.hidden && canRestoreKey)
        [_previousKey makeKeyWindow];
    _previousKey = nil;

    [[RBFloating shared] refreshVisibility];
    if ([RBPrefs isAppDisabled:[[NSBundle mainBundle] bundleIdentifier]]) RBStopLayoutPolling();
}

- (void)closeIfSeparationDisabled {
    if (_embeddedController && !_manualSeparation && !RBSettingBool(@"touchSeparationEnabled", NO)) [self dismiss];
}

- (void)touchSeparationSceneDidDeactivate:(UIScene *)scene {
    if (_embeddedController && _embeddedHost.windowScene == scene) [self dismiss];
}

- (void)retryTouchSeparation {
    if (RBIsSpringBoard() || !RBMayPresent()) return;
    [self dismiss];
    NSUInteger generation = _presentationGeneration;
    // Let the previous key window and UIKit action sheet finish dismissing.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (self->_presentationGeneration != generation || [self isShowing] || !RBMayPresent()) return;
        [self presentWithTouchSeparation:YES manual:YES];
    });
}

- (void)toggle {
    if ([self isShowing]) [self dismiss];
    else [self present];
}

- (void)layoutForCurrentHost {
    if (_embeddedController) {
        UIViewController *parent = _embeddedController.parentViewController;
        if (!_embeddedHost || _embeddedHost.hidden ||
            parent.viewIfLoaded.window != _embeddedHost ||
            _embeddedController.view.superview != parent.viewIfLoaded) {
            [self dismiss];
        } else {
            if (!CGRectEqualToRect(_embeddedController.view.frame, parent.view.bounds))
                _embeddedController.view.frame = parent.view.bounds;
        }
    }
    if (_window) _window.frame = RBHostBounds();
    [[RBFloating shared] applyPrefs];
}

@end

#pragma mark - startup

__attribute__((constructor))
static void RBBootstrap(void) {
    RBDiagnostic(@"loaded", @"awaiting-main-thread");

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        NSBundle *bundle = [NSBundle mainBundle];
        if (![bundle.bundleURL.pathExtension.lowercaseString isEqualToString:@"app"] ||
            !bundle.bundleIdentifier.length || bundle.infoDictionary[@"NSExtension"] ||
            !NSClassFromString(@"UIApplication")) {
            RBDiagnostic(@"initialize.skipped", @"not-a-UIKit-app");
            return;
        }
        static dispatch_once_t once;
        dispatch_once(&once, ^{
        if (RBIsSpringBoard()) RBStartSettingsService();
        RBReloadSettings();
        __block BOOL wasEnabled = RBEnabledForBundle([[NSBundle mainBundle] bundleIdentifier]);
        RBDiagnostic(@"initialized", [NSString stringWithFormat:@"enabled=%d state=%ld scenes=%lu",
            wasEnabled,
            (long)[UIApplication sharedApplication].applicationState,
            (unsigned long)[UIApplication sharedApplication].connectedScenes.count]);
        RBObserveSettings(^{
            gVolumeSequence = (RBVolumeSequence){0};
            if (!RBMayPresent()) [[RBManager shared] dismiss];
            else [[RBManager shared] closeIfSeparationDisabled];
            BOOL enabled = RBEnabledForBundle([[NSBundle mainBundle] bundleIdentifier]);
            if (enabled && !wasEnabled)
                [[RBFloating shared] restoreForForeground];
            else [[RBFloating shared] refreshVisibility];
            wasEnabled = enabled;
            RBDiagnostic(@"settings.updated", [NSString stringWithFormat:@"enabled=%d", enabled]);
            RBStopLayoutPolling();
            if (RBMayPresent()) RBStartLayoutPolling();
        });

        int toggleToken = 0;
        notify_register_dispatch("com.dsh.dr4wreborn.toggle", &toggleToken, dispatch_get_main_queue(), ^(int t) {
            BOOL allowed = RBMayPresent();
            RBDiagnostic(@"toggle.received", [NSString stringWithFormat:@"enabled=%d allowed=%d state=%ld scenes=%lu",
                RBEnabledForBundle([[NSBundle mainBundle] bundleIdentifier]), allowed,
                (long)[UIApplication sharedApplication].applicationState,
                (unsigned long)[UIApplication sharedApplication].connectedScenes.count]);
            if (allowed) [[RBManager shared] toggle];
        });

        if (RBIsSpringBoard()) {
            BOOL installed = RBInstallVolumeHooks(^(BOOL up) {
                BOOL allowed = RBSettingBool(@"enabled", YES) &&
                    RBSettingBool(@"volumeShortcutEnabled", YES) && !RBDeviceIsLocked();
                if (RBVolumePress(&gVolumeSequence, up, CACurrentMediaTime(), allowed))
                    notify_post("com.dsh.dr4wreborn.toggle");
            });
            NSLog(@"[Dr4wReborn] volume button hooks: %@", installed ? @"ready" : @"unavailable");
            int lockToken = 0;
            notify_register_dispatch("com.apple.springboard.lockstate", &lockToken,
                dispatch_get_main_queue(), ^(int t) {
                    gVolumeSequence = (RBVolumeSequence){0};
                    if (RBDeviceIsLocked()) [[RBManager shared] dismiss];
                });
            return;
        }

        /* every app: its own ball */
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            RBReloadSettings();
            [[RBFloating shared] restoreForForeground];
            RBStartLayoutPolling();
        }];
        [nc addObserverForName:UISceneDidActivateNotification object:nil
                         queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
            RBReloadSettings();
            [[RBFloating shared] restoreForForeground];
            RBStartLayoutPolling();
        }];
        for (NSNotificationName name in @[UISceneWillDeactivateNotification, UISceneDidDisconnectNotification]) {
            [nc addObserverForName:name object:nil queue:[NSOperationQueue mainQueue]
                        usingBlock:^(NSNotification *note) {
                RBManager *manager = [RBManager shared];
                [manager touchSeparationSceneDidDeactivate:note.object];
                [[RBFloating shared] sceneDidDeactivate:note.object];
            }];
        }
        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            [[RBFloating shared] hide];
            RBStopLayoutPolling();
        }];
        [nc addObserverForName:UIApplicationWillResignActiveNotification
                        object:nil queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            [[RBManager shared] dismiss];
            [[RBFloating shared] hide];
            RBStopLayoutPolling();
        }];
        if ([UIApplication sharedApplication].applicationState == UIApplicationStateActive) {
            [[RBFloating shared] refreshVisibility];
            RBStartLayoutPolling();
        }
        });
    });
}
