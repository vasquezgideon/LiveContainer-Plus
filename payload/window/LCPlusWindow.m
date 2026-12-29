//
//  LCPlusWindow.m — LiveContainer Plus
//
#import "LCPlusWindow+Private.h"
#import "LiveContainerSwiftUI-Swift.h"
#import "../../LiveContainer/utils.h"
#import <objc/runtime.h>
#include <notify.h>

static __weak DecoratedAppSceneViewController *gActive API_AVAILABLE(ios(16.0));
static NSMutableDictionary<NSString *, NSMutableArray<NSDictionary *> *> *gPlacements;
static NSString *const kFramesKey = @"LCPlusFrames";

CGRect LCPlusWorkArea(UIWindow *window) {
    if (!window) return UIScreen.mainScreen.bounds;
    if (LCPlusGetConfig()->fullScreenCollapsed && MultitaskDockManager.shared.isCollapsed) return window.bounds;
    return UIEdgeInsetsInsetRect(window.bounds, window.safeAreaInsets);
}

static CGRect pixelAligned(LCPRect r) {
    CGFloat s = UIScreen.mainScreen.scale;
    CGFloat x0 = round(r.x * s) / s, y0 = round(r.y * s) / s, x1 = round((r.x + r.w) * s) / s, y1 = round((r.y + r.h) * s) / s;
    return CGRectMake(x0, y0, x1 - x0, y1 - y0); // edges are rounded, not sizes, so neighbours always meet
}

API_AVAILABLE(ios(16.0))
static BOOL isVisible(DecoratedAppSceneViewController *vc) {
    return !vc.lcPlusState->closed && !vc.view.hidden && vc.view.alpha > 0.1;
}

@implementation LCPlusWindowState
- (instancetype)init {
    self = [super init];
    opacity = 1;
    touchToken = keyboardToken = NOTIFY_TOKEN_INVALID;
    return self;
}
- (void)dealloc {
    if (touchToken != NOTIFY_TOKEN_INVALID) notify_cancel(touchToken);
    if (keyboardToken != NOTIFY_TOKEN_INVALID) notify_cancel(keyboardToken);
}
@end

API_AVAILABLE(ios(16.0))
@interface DecoratedAppSceneViewController (LCPlusBar) <LCPlusTitleBarDelegate>
@end

@implementation DecoratedAppSceneViewController (LCPlus)

- (LCPlusWindowState *)lcPlusState {
    static char key;
    LCPlusWindowState *st = objc_getAssociatedObject(self, &key);
    if (!st) {
        st = [LCPlusWindowState new];
        objc_setAssociatedObject(self, &key, st, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return st;
}

- (NSString *)lcPlusContainer { return self.dataUUID ?: @""; }
- (NSString *)lcPlusBundle { return self.appSceneVC.bundleId ?: @""; }
- (NSString *)lcPlusName { return self.title ?: @""; }
- (BOOL)lcPlusIsMinimized { return self.view.hidden || self.view.alpha < 0.1; }
- (BOOL)lcPlusIsActive { return gActive == self; }
- (BOOL)lcPlusOnTop { return self.lcPlusState->onTop; }
- (UIImage *)lcPlusIcon { return [MultitaskDockManager.shared lcPlusIconWithName:self.lcPlusName container:self.lcPlusContainer]; }

#pragma mark - Life cycle

- (void)lcPlusWindowDidLoad {
    [self lcPlusRebuildBar];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(lcPlusConfigChanged)
                                               name:LCPlusConfigDidChangeNotification object:nil];
    if (!self.isMaximized) [self lcPlusRemember];
    [self lcPlusUpdateChrome];
}

- (void)lcPlusPlaceNewWindowInView:(UIView *)root {
    LCPlusWindowState *st = self.lcPlusState;
    const LCPlusConfig *cfg = LCPlusGetConfig();
    if (!self.isMaximized) self.view.center = CGPointMake(CGRectGetMidX(root.bounds), CGRectGetMidY(root.bounds));
    [self lcPlusRemember];

    NSMutableArray *queue = gPlacements[self.lcPlusContainer];
    NSDictionary *placement = queue.firstObject;
    if (placement) {
        [queue removeObjectAtIndex:0];
        [self lcPlusApplyPlacement:placement];
    } else {
        NSDictionary *saved = cfg->openMode == LCPlusOpenRemember
            ? [NSUserDefaults.lcSharedDefaults dictionaryForKey:kFramesKey][self.lcPlusBundle] : nil;
        if (saved) {
            BOOL full = self.isMaximized;
            [self lcPlusApplyPlacement:saved];
            if (!full) [self lcPlusAvoidCovering];
        } else if (cfg->openMode != LCPlusOpenCenter && !self.isMaximized) {
            [self lcPlusAvoidCovering];
        }
    }
    if (!st->sceneReady) [self lcPlusShowSplash];
    if (!placement || ![placement[@"minimized"] boolValue]) {
        [self lcPlusActivate];
        if (cfg->animation != LCPlusAnimationNone && !UIAccessibilityIsReduceMotionEnabled()) {
            self.view.transform = CGAffineTransformMakeScale(0.88, 0.88);
            self.view.alpha = 0.15;
            LCPlusAnimate(0, ^{
                self.view.transform = CGAffineTransformIdentity;
                self.view.alpha = 1;
            }, nil);
        }
    }
    [LCPlusWindows setNeedsAutoTile];
}

// Don't open exactly on top of another window: take the mirrored cell when it is free, otherwise step aside
- (void)lcPlusAvoidCovering {
    LCPlusWindowState *st = self.lcPlusState;
    BOOL (^taken)(LCPRect) = ^BOOL(LCPRect norm) {
        for (DecoratedAppSceneViewController *vc in LCPlusWindows.all) {
            if (vc != self && isVisible(vc) && !vc.isMaximized && LCPRectNear(vc.lcPlusState->norm, norm, 0.03)) return YES;
        }
        return NO;
    };
    if (!taken(st->norm)) return;
    if (st->placed) {
        LCPRect n = st->norm;
        LCPRect options[3] = { LCPRectMake(1 - n.x - n.w, n.y, n.w, n.h), LCPRectMake(n.x, 1 - n.y - n.h, n.w, n.h),
                               LCPRectMake(1 - n.x - n.w, 1 - n.y - n.h, n.w, n.h) };
        for (int i = 0; i < 3; i++) {
            if (taken(options[i])) continue;
            [self lcPlusPlace:options[i] velocity:0];
            return;
        }
        st->placed = NO;
        CGRect area = LCPlusWorkArea(self.view.window);
        CGRect f = self.view.frame;
        f.size = CGSizeMake(MIN(f.size.width, area.size.width * 0.8), MIN(f.size.height, area.size.height * 0.62));
        f.origin = CGPointMake(CGRectGetMidX(area) - f.size.width / 2, CGRectGetMidY(area) - f.size.height / 2);
        [self lcPlusSetFrame:f animated:NO velocity:0];
        [self lcPlusRemember];
    }
    CGRect area = LCPlusWorkArea(self.view.window);
    for (int i = 0; i < 12 && taken(st->norm); i++) {
        CGRect f = CGRectOffset(self.view.frame, 26, 30);
        if (CGRectGetMaxX(f) > CGRectGetMaxX(area) || CGRectGetMaxY(f) > CGRectGetMaxY(area)) f.origin = CGPointMake(area.origin.x + 8 + 6 * i, area.origin.y + 8);
        [self lcPlusSetFrame:f animated:NO velocity:0];
        [self lcPlusRemember];
    }
}

- (void)lcPlusProcessStarted {
    LCPlusWindowState *st = self.lcPlusState;
    if (st->touchToken != NOTIFY_TOKEN_INVALID || self.pid <= 0) return;
    __weak typeof(self) weakSelf = self;
    // Touches and the keyboard go straight to the app's own process; it tells us about both
    NSString *touch = [NSString stringWithFormat:@"com.kdt.livecontainer.plus.%d.touch", self.pid];
    notify_register_dispatch(touch.UTF8String, &st->touchToken, dispatch_get_main_queue(), ^(int token) {
        if (LCPlusGetConfig()->tapToFront && !LCPlusOverview.isActive) [weakSelf lcPlusActivate];
    });
    NSString *keyboard = [NSString stringWithFormat:@"com.kdt.livecontainer.plus.%d.keyboard", self.pid];
    notify_register_dispatch(keyboard.UTF8String, &st->keyboardToken, dispatch_get_main_queue(), ^(int token) {
        uint64_t height = 0;
        notify_get_state(token, &height);
        [weakSelf lcPlusKeyboardChanged:height];
    });
}

- (void)lcPlusSceneWillActivate {
    LCPlusWindowState *st = self.lcPlusState;
    double scale = self.scaleRatio;
    if (fabs(scale - 1) < 0.001) scale = LCPlusGetConfig()->defaultScale;
    if (fabs(scale - 1) > 0.001) [self lcPlusApplyScale:scale];
    if (st->sceneReady) return;
    st->sceneReady = YES;
    UIView *splash = st.splash;
    st.splash = nil;
    [UIView animateWithDuration:0.35 delay:0.25 options:0 animations:^{ splash.alpha = 0; } completion:^(BOOL finished) { [splash removeFromSuperview]; }];
}

- (void)lcPlusApplyScale:(double)scale {
    self.scaleRatio = scale;
    self.appSceneVC.scaleRatio = scale;
    if (self.appSceneVC.usesHostingControllerAPI) {
        self.appSceneVC.contentView.transform = CGAffineTransformMakeScale(scale, scale);
    } else {
        self.appSceneVC.contentView.layer.sublayerTransform = CATransform3DMakeScale(scale, scale, 1);
    }
}

- (void)lcPlusConfigChanged {
    [self lcPlusRebuildBar];
    [self updateVerticalConstraints]; // bar height, hidden bars
    [self.lcPlusState.grip wake];
    [self.view setNeedsLayout];
    [self lcPlusUpdateChrome];
    if (!self.isMaximized && !self.lcPlusIsMinimized && self.lcPlusState->placed) {
        [self lcPlusSetFrame:self.lcPlusRestingFrame animated:YES velocity:0]; // a new gap
    }
}

- (void)lcPlusWillMinimize {
    [self lcPlusEndPeek];
    if (gActive == self) {
        gActive = nil;
        for (DecoratedAppSceneViewController *vc in LCPlusWindows.all.reverseObjectEnumerator) {
            if (vc == self || !isVisible(vc)) continue;
            [vc lcPlusActivate];
            break;
        }
    }
    [MultitaskDockManager.shared lcPlusWindowsChanged];
    [LCPlusWindows setNeedsAutoTile];
}

- (void)lcPlusWindowDidClose {
    LCPlusWindowState *st = self.lcPlusState;
    if (st->closed) return;
    BOOL restarting = st->restarting;
    NSString *bundle = self.lcPlusBundle, *container = self.lcPlusContainer;
    if (!restarting) [self lcPlusSaveFrame];
    [self lcPlusWillMinimize];
    st->closed = YES;
    if (restarting) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [MultitaskDockManager.shared lcPlusOpenWithBundle:bundle container:container];
        });
    }
}

#pragma mark - Placement

- (void)lcPlusRemember {
    LCPlusWindowState *st = self.lcPlusState;
    CGRect area = LCPlusWorkArea(self.view.window), f = self.view.frame;
    if (self.isMaximized) {
        if (st->hasRest) return;
        CGRect o = self.originalFrame;
        f = CGRectMake(o.origin.x * area.size.width, o.origin.y * area.size.height, o.size.width, o.size.height);
    }
    if (area.size.width < 1 || f.size.width < 1) return;
    st->hasRest = YES;
    if (st->placed) return; // norm is exact already
    st->norm = LCPNormalize(LCPlusRect(area), LCPlusRect(f), LCPlusGetConfig()->snap.gap);
    st->size = f.size;
    st->center = CGPointMake((CGRectGetMidX(f) - area.origin.x) / area.size.width, (CGRectGetMidY(f) - area.origin.y) / area.size.height);
}

- (CGRect)lcPlusRestingFrame {
    LCPlusWindowState *st = self.lcPlusState;
    CGRect area = LCPlusWorkArea(self.view.window);
    if (!st->hasRest) [self lcPlusRemember];
    if (st->placed) return pixelAligned(LCPDenormalize(LCPlusRect(area), st->norm, LCPlusGetConfig()->snap.gap));
    CGFloat w = MIN(st->size.width, area.size.width), h = MIN(st->size.height, area.size.height);
    CGRect f = CGRectMake(area.origin.x + st->center.x * area.size.width - w / 2, area.origin.y + st->center.y * area.size.height - h / 2, w, h);
    return [self lcPlusReachable:f];
}

// The top of a window always stays where a finger can get it
- (CGRect)lcPlusReachable:(CGRect)f {
    CGRect area = LCPlusWorkArea(self.view.window);
    CGFloat keep = MIN(72, f.size.width);
    f.origin.x = MAX(CGRectGetMinX(area) - f.size.width + keep, MIN(CGRectGetMaxX(area) - keep, f.origin.x));
    f.origin.y = MAX(CGRectGetMinY(area), MIN(CGRectGetMaxY(area) - MAX(44, LCPlusBarHeight()), f.origin.y));
    return pixelAligned(LCPlusRect(f));
}

- (void)lcPlusSetFrame:(CGRect)f animated:(BOOL)animated velocity:(CGFloat)velocity {
    BOOL resized = !CGSizeEqualToSize(self.view.frame.size, f.size);
    void (^apply)(void) = ^{
        // The app is resized once, together with the animation, instead of a moment later
        if (resized) self.appSceneVC.shouldSkipDebounceOnce = YES;
        self.view.frame = f;
        [self.view layoutIfNeeded];
        self.appSceneVC.shouldSkipDebounceOnce = NO;
    };
    if (animated && !self.view.hidden) LCPlusAnimate(velocity, apply, nil);
    else apply();
    [self updateOriginalFrame];
}

- (void)lcPlusPlace:(LCPRect)norm velocity:(CGFloat)velocity {
    LCPlusWindowState *st = self.lcPlusState;
    if (!st->placed && !self.isMaximized && st->hasRest) st->floatingSize = st->size;
    st->placed = st->hasRest = YES;
    st->norm = norm;
    if (self.isMaximized) [self lcPlusLeaveFullScreen];
    [self lcPlusSetFrame:self.lcPlusRestingFrame animated:YES velocity:velocity];
    [self lcPlusSaveFrame];
}

- (void)lcPlusPlaceX:(double)x y:(double)y w:(double)w h:(double)h {
    if (self.lcPlusIsMinimized) [self lcPlusShow];
    if (x <= 0 && y <= 0 && w >= 1 && h >= 1) {
        if (!self.isMaximized) [self maximizeWindow];
    } else {
        [self lcPlusPlace:LCPRectMake(x, y, w, h) velocity:0];
    }
    [self lcPlusActivate];
}

- (NSDictionary *)lcPlusPlacement {
    LCPlusWindowState *st = self.lcPlusState;
    if (!self.isMaximized) [self lcPlusRemember];
    return @{
        @"bundle": self.lcPlusBundle, @"container": self.lcPlusContainer, @"name": self.lcPlusName,
        @"placed": @(st->placed), @"x": @(st->norm.x), @"y": @(st->norm.y), @"w": @(st->norm.w), @"h": @(st->norm.h),
        @"pw": @(st->size.width), @"ph": @(st->size.height), @"cx": @(st->center.x), @"cy": @(st->center.y),
        @"full": @(self.isMaximized), @"minimized": @(self.lcPlusIsMinimized), @"scale": @(self.scaleRatio), @"onTop": @(st->onTop),
    };
}

- (void)lcPlusApplyPlacement:(NSDictionary *)p {
    LCPlusWindowState *st = self.lcPlusState;
    double (^num)(NSString *, double) = ^double(NSString *key, double fallback) {
        id v = p[key];
        double d = [v isKindOfClass:NSNumber.class] ? [v doubleValue] : fallback;
        return isfinite(d) ? d : fallback;
    };
    LCPRect n = LCPRectMake(num(@"x", 0), num(@"y", 0), num(@"w", 0), num(@"h", 0));
    if (n.w < 0.05 || n.h < 0.05 || n.w > 1.5 || n.h > 1.5) return;
    st->hasRest = YES;
    st->placed = num(@"placed", 0) != 0;
    st->norm = n;
    st->size = CGSizeMake(MAX(LCP_MIN_SIDE, num(@"pw", 320)), MAX(LCP_MIN_SIDE, num(@"ph", 480)));
    st->center = CGPointMake(num(@"cx", 0.5), num(@"cy", 0.5));
    st->onTop = num(@"onTop", 0) != 0;
    double scale = MAX(0.5, MIN(2, num(@"scale", 1)));
    if (fabs(scale - self.scaleRatio) > 0.001) {
        self.scaleRatio = scale; // applied when the scene is ready
        if (st->sceneReady) [self lcPlusApplyScale:scale];
    }
    BOOL full = p[@"full"] ? [p[@"full"] boolValue] : self.isMaximized;
    if (!self.isMaximized) [self lcPlusSetFrame:self.lcPlusRestingFrame animated:st->sceneReady && !full velocity:0];
    if (full != self.isMaximized) [self maximizeWindow];
    if ([p[@"minimized"] boolValue] && !self.lcPlusIsMinimized) [self minimizeWindow];
}

- (void)lcPlusSaveFrame {
    if (LCPlusGetConfig()->openMode != LCPlusOpenRemember || !self.lcPlusBundle.length) return;
    NSUserDefaults *defaults = NSUserDefaults.lcSharedDefaults;
    NSMutableDictionary *all = [[defaults dictionaryForKey:kFramesKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableDictionary *p = [self.lcPlusPlacement mutableCopy];
    [p removeObjectsForKeys:@[@"full", @"minimized", @"onTop", @"container", @"name", @"bundle"]];
    if ([all[self.lcPlusBundle] isEqual:p]) return;
    if (all.count > 80) [all removeObjectForKey:all.allKeys.firstObject];
    all[self.lcPlusBundle] = p;
    [defaults setObject:all forKey:kFramesKey];
}

// The stock code re-applies the frame on every scene update. During a gesture that made windows jump back.
- (void)lcPlusApplyStockFrame:(CGRect)frame {
    LCPlusWindowState *st = self.lcPlusState;
    if (st->dragging || st->resizing || st->keyboardLift > 0 || LCPlusOverview.isActive || self.isMaximized) return;
    CGRect f = st->hasRest ? self.lcPlusRestingFrame : frame;
    if (LCPRectNear(LCPlusRect(f), LCPlusRect(self.view.frame), 0.75)) return;
    [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self.view.frame = f; } completion:nil];
}

#pragma mark - Full screen

- (void)lcPlusLeaveFullScreen {
    self.isMaximized = NO;
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightMedium];
    self.maximizeButton.image = [UIImage systemImageNamed:@"arrow.up.left.and.arrow.down.right.circle" withConfiguration:config];
    self.resizeHandle.alpha = 1;
    [self updateVerticalConstraints];
    __weak typeof(self) weakSelf = self;
    [self.appSceneVC updateFrameWithSettingsBlock:^(UIMutableApplicationSceneSettings *settings) {
        [weakSelf lcPlusApplyInsets:settings];
    }];
    [self lcPlusUpdateChrome];
}

// Runs first in the stock maximizeWindow. Going back is ours, so a placed window returns to its exact cell.
- (BOOL)lcPlusHandleRestore {
    [self lcPlusEndPeek];
    if (!self.isMaximized) {
        [self lcPlusBakeKeyboardLift];
        [self lcPlusRemember];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.32 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self lcPlusUpdateChrome]; });
        return NO;
    }
    [self lcPlusLeaveFullScreen];
    [self lcPlusSetFrame:self.lcPlusRestingFrame animated:YES velocity:0];
    return YES;
}

- (void)lcPlusToggleFullScreen {
    if (self.lcPlusIsMinimized) {
        [self lcPlusShow];
        if (self.isMaximized) return;
    }
    [self maximizeWindow];
    [self lcPlusActivate];
}

- (void)lcPlusShow {
    [self lcPlusActivate];
    if (!self.lcPlusIsMinimized) return;
    [self.view.layer removeAllAnimations];
    self.view.transform = CGAffineTransformMakeScale(0.8, 0.8);
    self.view.hidden = NO;
    LCPlusAnimate(0, ^{
        self.view.alpha = 1;
        self.view.transform = CGAffineTransformIdentity;
    }, nil);
    if (!self.isMaximized) [self lcPlusSetFrame:self.lcPlusRestingFrame animated:NO velocity:0];
    [MultitaskDockManager.shared lcPlusWindowsChanged];
    [LCPlusWindows setNeedsAutoTile];
}

- (void)lcPlusClose { [self closeWindow]; }

- (void)lcPlusToggleOnTop {
    self.lcPlusState->onTop = !self.lcPlusState->onTop;
    if (self.lcPlusState->onTop) [self lcPlusActivate];
    [LCPlusWindows restack];
}

- (void)lcPlusRestart {
    NSMutableDictionary *p = [self.lcPlusPlacement mutableCopy];
    p[@"minimized"] = @NO;
    [LCPlusWindows enqueuePlacement:p container:self.lcPlusContainer];
    self.lcPlusState->restarting = YES;
    [self closeWindow];
}

- (void)lcPlusPickLayout {
    UIWindow *window = self.view.window;
    __weak typeof(self) weakSelf = self;
    [LCPlusLayoutPicker showInWindow:window area:LCPlusWorkArea(window) title:self.lcPlusName pick:^(LCPRect n) {
        [weakSelf lcPlusPlaceX:n.x y:n.y w:n.w h:n.h];
    }];
}

- (void)lcPlusActivate {
    LCPlusWindowState *st = self.lcPlusState;
    UIView *host = self.view.superview;
    if (st->closed || !host) return;
    DecoratedAppSceneViewController *previous = gActive;
    if (host.subviews.lastObject != self.view) [host bringSubviewToFront:self.view];
    gActive = self;
    [LCPlusWindows restack];
    if (previous == self) return;
    [UIView animateWithDuration:0.2 animations:^{
        [previous lcPlusUpdateChrome];
        [self lcPlusUpdateChrome];
    }];
    [MultitaskDockManager.shared lcPlusWindowsChanged];
}

#pragma mark - Moving

API_AVAILABLE(ios(16.0))
static int collectOthers(DecoratedAppSceneViewController *me, LCPRect *frames, LCPRect *norms, int *normCount) {
    int n = 0, m = 0;
    for (DecoratedAppSceneViewController *vc in LCPlusWindows.all) {
        if (vc == me || !isVisible(vc) || vc.isMaximized || n >= 32) continue;
        frames[n++] = LCPlusRect(vc.view.frame);
        if (norms && vc.lcPlusState->placed) norms[m++] = vc.lcPlusState->norm;
    }
    if (normCount) *normCount = m;
    return n;
}

- (BOOL)lcPlusHandleMove:(UIPanGestureRecognizer *)g {
    UIView *host = self.view.superview;
    if (!host) return NO;
    CGPoint finger = [g locationInView:host], velocity = [g velocityInView:host];
    LCPlusWindowState *st = self.lcPlusState;
    switch (g.state) {
        case UIGestureRecognizerStateBegan:
            [self lcPlusActivate];
            if (st->locked) return YES;
            [self lcPlusBeginMove:finger translation:[g translationInView:host]];
            break;
        case UIGestureRecognizerStateChanged:
            if (st->dragging) [self lcPlusContinueMove:finger velocity:velocity];
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            if (st->dragging) [self lcPlusEndMove:finger velocity:velocity cancelled:g.state != UIGestureRecognizerStateEnded];
            break;
        default: break;
    }
    return YES;
}

- (void)lcPlusBeginMove:(CGPoint)finger translation:(CGPoint)moved {
    LCPlusWindowState *st = self.lcPlusState;
    const LCPlusConfig *cfg = LCPlusGetConfig();
    st->peekToken++; // the bar stays while it is being dragged
    [self lcPlusBakeKeyboardLift];
    [self.view.layer removeAllAnimations];
    [LCPlusFeedback prepare];
    [st.grip wake];
    CGPoint start = CGPointMake(finger.x - moved.x, finger.y - moved.y);
    st->dragging = YES;
    st->startFrame = self.view.frame;
    st->startFinger = start;
    st->offset = CGPointMake(start.x - st->startFrame.origin.x, start.y - st->startFrame.origin.y);
    st->eased = CGPointZero;
    st->startFull = self.isMaximized;
    st->startPlaced = st->placed && !st->startFull;
    st->startNorm = st->norm;
    st->magnetX = st->magnetY = (LCPMagnet){ 0 };
    st->targetKind = 0;
    CGSize back = st->floatingSize;
    BOOL differs = back.width < 1 || fabs(back.width - st->startFrame.size.width) > 2 || fabs(back.height - st->startFrame.size.height) > 2;
    st->detachPending = self.isMaximized || (st->placed && cfg->restoreSize && differs);
    UIWindow *window = self.view.window;
    CGRect area = LCPlusWorkArea(window);
    st->blockedZone = LCPZoneAt(LCPlusRect(window.bounds), LCPlusRect(area), start.x, start.y, cfg->corners, (LCPTopAction)cfg->topAction);
    [LCPlusSnapBar.shared beginInWindow:window area:area finger:start];
}

// A full screen or placed window lets go after a short pull and gets its own size back under the finger
- (void)lcPlusDetachAt:(CGPoint)finger {
    LCPlusWindowState *st = self.lcPlusState;
    CGRect area = LCPlusWorkArea(self.view.window), f = st->startFrame;
    CGSize size = st->floatingSize;
    if (size.width < 1) size = st->placed || !st->hasRest ? CGSizeMake(MIN(320, area.size.width * 0.8), MIN(524, area.size.height * 0.7)) : st->size;
    size = CGSizeMake(MIN(size.width, area.size.width), MIN(size.height, area.size.height));
    CGFloat along = f.size.width > 0 ? st->offset.x / f.size.width : 0.5;
    st->offset = CGPointMake(along * size.width, MIN(st->offset.y, LCPlusBarHeight() * 0.6));
    st->detachPending = st->placed = NO;
    if (self.isMaximized) [self lcPlusLeaveFullScreen];
    [self lcPlusSetFrame:CGRectMake(finger.x - st->offset.x, finger.y - st->offset.y, size.width, size.height) animated:YES velocity:0];
}

- (void)lcPlusContinueMove:(CGPoint)finger velocity:(CGPoint)velocity {
    LCPlusWindowState *st = self.lcPlusState;
    const LCPlusConfig *cfg = LCPlusGetConfig();
    if (st->detachPending) {
        if (hypot(finger.x - st->startFinger.x, finger.y - st->startFinger.y) < (self.isMaximized ? 26 : 12)) return;
        [self lcPlusDetachAt:finger];
    }
    st->placed = NO;
    UIWindow *window = self.view.window;
    UIView *host = self.view.superview;
    CGRect area = LCPlusWorkArea(window);
    LCPRect others[32], norms[32], cell;
    int placedCount = 0, count = collectOthers(self, others, norms, &placedCount);

    // 1. Where would it land? Snap bar first, then the screen edges.
    int kind = 0;
    if ([LCPlusSnapBar.shared updateWithFinger:finger norm:&cell]) {
        kind = 1;
    } else if (cfg->zones) {
        LCPZone zone = LCPZoneAt(LCPlusRect(window.bounds), LCPlusRect(area), finger.x, finger.y, cfg->corners, (LCPTopAction)cfg->topAction);
        if (zone != st->blockedZone) st->blockedZone = LCPZoneNone; // a drag that starts at the edge has to leave it first
        else zone = LCPZoneNone;
        if (zone == LCPZoneFull) {
            kind = 2;
            cell = LCPRectMake(0, 0, 1, 1);
        } else if (zone != LCPZoneNone) {
            kind = 1;
            cell = cfg->fillFree ? LCPFillFree(zone, norms, placedCount) : LCPZoneNorm(zone);
        }
    }
    if (kind != st->targetKind || (kind && !LCPRectNear(cell, st->target, 1e-6))) {
        st->targetKind = kind;
        if (kind) {
            st->target = cell;
            [LCPlusDragUI.shared showTarget:LCPlusCGRect(LCPDenormalize(LCPlusRect(area), cell, kind == 2 ? 0 : cfg->snap.gap)) inView:host below:self.view];
            [LCPlusFeedback thump];
        } else {
            [LCPlusDragUI.shared hideTarget];
        }
    }

    // 2. Follow the finger, gently held by lines worth stopping at. Fast moves pass through.
    CGRect f = CGRectMake(finger.x - st->offset.x, finger.y - st->offset.y, self.view.bounds.size.width, self.view.bounds.size.height);
    BOOL slow = hypot(velocity.x, velocity.y) < 650 && !kind;
    LCPLine lines[LCP_MAX_LINES];
    BOOL hadX = st->magnetX.locked, hadY = st->magnetY.locked;
    double atX = st->magnetX.at, atY = st->magnetY.at;
    int n = LCPMoveLines(LCPlusRect(area), LCPlusRect(f), others, count, &cfg->snap, 0, lines);
    double dx = LCPMagnetUpdate(&st->magnetX, f.origin.x, CGRectGetMaxX(f), lines, n, kind ? 0 : cfg->snap.strength, slow);
    n = LCPMoveLines(LCPlusRect(area), LCPlusRect(f), others, count, &cfg->snap, 1, lines);
    double dy = LCPMagnetUpdate(&st->magnetY, f.origin.y, CGRectGetMaxY(f), lines, n, kind ? 0 : cfg->snap.strength, slow);
    if ((st->magnetX.locked && (!hadX || atX != st->magnetX.at)) || (st->magnetY.locked && (!hadY || atY != st->magnetY.at))) [LCPlusFeedback tick];
    // Ease into and out of the line instead of jumping
    st->eased.x += (dx - st->eased.x) * 0.42;
    st->eased.y += (dy - st->eased.y) * 0.42;
    self.view.frame = CGRectOffset(f, st->eased.x, st->eased.y);

    CGRect span = self.view.frame;
    for (int i = 0; i < count; i++) {
        CGRect o = LCPlusCGRect(others[i]);
        CGFloat reach = cfg->snap.gap + 1;
        BOOL onX = st->magnetX.locked && (fabs(CGRectGetMinX(o) - st->magnetX.at) <= reach || fabs(CGRectGetMaxX(o) - st->magnetX.at) <= reach);
        BOOL onY = st->magnetY.locked && (fabs(CGRectGetMinY(o) - st->magnetY.at) <= reach || fabs(CGRectGetMaxY(o) - st->magnetY.at) <= reach);
        if (onX || onY) span = CGRectUnion(span, o);
    }
    [LCPlusDragUI.shared showGuideX:st->magnetX.locked ? @(st->magnetX.at) : nil y:st->magnetY.locked ? @(st->magnetY.at) : nil
                             inView:host span:CGRectIntersection(span, CGRectInset(host.bounds, 14, 14))];
}

- (void)lcPlusEndMove:(CGPoint)finger velocity:(CGPoint)velocity cancelled:(BOOL)cancelled {
    LCPlusWindowState *st = self.lcPlusState;
    const LCPlusConfig *cfg = LCPlusGetConfig();
    st->dragging = NO;
    [LCPlusSnapBar.shared end];
    [LCPlusDragUI.shared endDrag];
    if (st->peeking) [self lcPlusEndPeekAfter:1.2];
    if (st->detachPending) { // never moved far enough to let go
        st->detachPending = NO;
        if (!self.isMaximized) [self lcPlusSetFrame:self.lcPlusRestingFrame animated:YES velocity:0];
        return;
    }
    UIWindow *window = self.view.window;
    CGRect area = LCPlusWorkArea(window), f = self.view.frame;
    CGFloat speed = hypot(velocity.x, velocity.y);
    if (!st->startPlaced) st->floatingSize = f.size;

    int kind = cancelled ? 0 : st->targetKind;
    LCPRect cell = st->target;
    if (!kind && !cancelled && cfg->flick && speed > 1700) { // thrown at an edge
        double x = finger.x, y = finger.y;
        LCPProject(&x, &y, velocity.x, velocity.y, LCPlusRect(window.bounds));
        LCPZone zone = LCPZoneAt(LCPlusRect(window.bounds), LCPlusRect(area), x, y, cfg->corners, (LCPTopAction)cfg->topAction);
        if (zone == LCPZoneFull) {
            kind = 2;
        } else if (zone != LCPZoneNone) {
            LCPRect others[32], norms[32];
            int count = 0;
            collectOthers(self, others, norms, &count);
            kind = 1;
            cell = cfg->fillFree ? LCPFillFree(zone, norms, count) : LCPZoneNorm(zone);
        }
    }
    if (kind == 2 || (kind == 1 && LCPRectNear(cell, LCPRectMake(0, 0, 1, 1), 1e-6))) {
        [self lcPlusSetFrame:[self lcPlusReachable:st->startPlaced || st->startFull ? f : st->startFrame] animated:NO velocity:0];
        [self lcPlusRemember];
        [self maximizeWindow];
        return;
    }
    if (kind == 1) {
        if (cfg->swap && st->startPlaced) { // trade places with the window that is there
            for (DecoratedAppSceneViewController *vc in LCPlusWindows.all) {
                if (vc == self || !isVisible(vc) || vc.isMaximized || !vc.lcPlusState->placed || !LCPRectNear(vc.lcPlusState->norm, cell, 0.02)) continue;
                [vc lcPlusPlace:st->startNorm velocity:0];
                break;
            }
        }
        [self lcPlusPlace:cell velocity:speed / 900];
        [LCPlusFeedback tick];
        return;
    }

    // Free: finish on the line it was pulled to, glide a little, and recognize exact cells
    f = CGRectMake(finger.x - st->offset.x, finger.y - st->offset.y, f.size.width, f.size.height);
    LCPRect others[32];
    LCPLine lines[LCP_MAX_LINES];
    int count = collectOthers(self, others, NULL, NULL);
    BOOL glide = !cancelled && speed > 250 && cfg->animation != LCPlusAnimationNone;
    if (glide && !st->magnetX.locked) f.origin.x += MAX(-90, MIN(90, velocity.x * 0.07));
    if (glide && !st->magnetY.locked) f.origin.y += MAX(-90, MIN(90, velocity.y * 0.07));
    int n = LCPMoveLines(LCPlusRect(area), LCPlusRect(f), others, count, &cfg->snap, 0, lines);
    f.origin.x += LCPMagnetUpdate(&st->magnetX, f.origin.x, CGRectGetMaxX(f), lines, n, cfg->snap.strength, YES);
    n = LCPMoveLines(LCPlusRect(area), LCPlusRect(f), others, count, &cfg->snap, 1, lines);
    f.origin.y += LCPMagnetUpdate(&st->magnetY, f.origin.y, CGRectGetMaxY(f), lines, n, cfg->snap.strength, YES);
    f = [self lcPlusReachable:f];
    bool placed = false;
    LCPRect norm = LCPSettle(LCPlusRect(area), LCPlusRect(f), &cfg->snap, 0, 0, &placed);
    if (placed) {
        [self lcPlusPlace:norm velocity:speed / 900];
        return;
    }
    [self lcPlusSetFrame:f animated:YES velocity:speed / 900];
    [self lcPlusRemember];
    [self lcPlusSaveFrame];
    [self lcPlusUpdateChrome];
}

#pragma mark - Resizing

- (BOOL)lcPlusHandleResize:(UIPanGestureRecognizer *)g {
    UIView *host = self.view.superview;
    if (!host) return NO;
    LCPlusWindowState *st = self.lcPlusState;
    CGPoint moved = [g translationInView:host];
    switch (g.state) {
        case UIGestureRecognizerStateBegan: {
            [self lcPlusActivate];
            if (st->locked || self.isMaximized) return YES;
            [self lcPlusEndPeek];
            [self lcPlusBakeKeyboardLift];
            [self.view.layer removeAllAnimations];
            [LCPlusFeedback prepare];
            st->edges = [g.view isKindOfClass:LCPlusEdgeHandle.class] ? ((LCPlusEdgeHandle *)g.view).edges : (LCPEdgeRight | LCPEdgeBottom);
            st->resizing = YES;
            st->startFrame = self.view.frame;
            st->magnetX = st->magnetY = (LCPMagnet){ 0 };
            for (DecoratedAppSceneViewController *vc in LCPlusWindows.all) vc.lcPlusState->startFrame = vc.view.frame;
            break;
        }
        case UIGestureRecognizerStateChanged:
            if (st->resizing) [self lcPlusResizeBy:moved velocity:[g velocityInView:host] final:NO];
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            if (!st->resizing) break;
            [self lcPlusResizeBy:moved velocity:CGPointZero final:YES];
            st->resizing = NO;
            [LCPlusDragUI.shared endDrag];
            [self lcPlusRefreshInsets];
            break;
        default: break;
    }
    return YES;
}

- (void)lcPlusResizeBy:(CGPoint)moved velocity:(CGPoint)velocity final:(BOOL)final {
    LCPlusWindowState *st = self.lcPlusState;
    const LCPlusConfig *cfg = LCPlusGetConfig();
    UIView *host = self.view.superview;
    CGRect area = LCPlusWorkArea(self.view.window);
    double gap = cfg->snap.gap;

    // Always computed from the frames at the start, so nothing accumulates
    NSMutableArray<DecoratedAppSceneViewController *> *windows = [NSMutableArray arrayWithObject:self];
    LCPRect frames[33];
    frames[0] = LCPlusRect(st->startFrame);
    for (DecoratedAppSceneViewController *vc in LCPlusWindows.all) {
        if (vc == self || !isVisible(vc) || vc.isMaximized || vc.lcPlusState->locked || windows.count > 32) continue;
        frames[windows.count] = LCPlusRect(vc.lcPlusState->startFrame);
        [windows addObject:vc];
    }
    int count = (int)windows.count;
    LCPLinkRole roles[33];
    BOOL touched[33] = { YES };
    NSNumber *guides[2] = { nil, nil };
    static const int kEdges[4] = { LCPEdgeLeft, LCPEdgeRight, LCPEdgeTop, LCPEdgeBottom };
    for (int e = 0; e < 4; e++) {
        int edge = kEdges[e];
        if (!(st->edges & edge)) continue;
        int axis = e < 2 ? 0 : 1;
        BOOL maxEdge = edge == LCPEdgeRight || edge == LCPEdgeBottom;
        CGRect s = st->startFrame;
        double from = edge == LCPEdgeLeft ? CGRectGetMinX(s) : edge == LCPEdgeRight ? CGRectGetMaxX(s) : edge == LCPEdgeTop ? CGRectGetMinY(s) : CGRectGetMaxY(s);
        double at = from + (axis == 0 ? moved.x : moved.y);

        if (cfg->linked) {
            LCPFindLinks(frames, count, 0, edge, gap, roles);
        } else {
            for (int i = 0; i < count; i++) roles[i] = i ? LCPLinkNone : LCPLinkSame;
        }
        LCPRect still[33]; // linked windows move along, so they can't be something to snap to
        int stillCount = 0;
        for (int i = 1; i < count; i++) if (roles[i] == LCPLinkNone) still[stillCount++] = frames[i];

        LCPRect raw = frames[0];
        LCPMoveEdge(&raw, edge, at, LCP_MIN_SIDE);
        LCPLine lines[LCP_MAX_LINES];
        LCPMagnet *magnet = axis == 0 ? &st->magnetX : &st->magnetY;
        BOOL had = magnet->locked;
        double was = magnet->at;
        int n = LCPResizeLines(LCPlusRect(area), raw, still, stillCount, &cfg->snap, edge, lines);
        double speed = fabs(axis == 0 ? velocity.x : velocity.y);
        double strength = MIN(cfg->snap.strength, final ? cfg->snap.strength : 10);
        double d = axis == 0 ? LCPMagnetUpdate(magnet, raw.x, raw.x + raw.w, lines, n, strength, speed < 420)
                             : LCPMagnetUpdate(magnet, raw.y, raw.y + raw.h, lines, n, strength, speed < 420);
        if (magnet->locked && (!had || was != magnet->at)) [LCPlusFeedback tick];
        if (magnet->locked) guides[axis] = @(magnet->at);
        at += d;
        // Not past the screen edge
        double limit = axis == 0 ? (maxEdge ? CGRectGetMaxX(area) - gap : CGRectGetMinX(area) + gap)
                                 : (maxEdge ? CGRectGetMaxY(area) - gap : CGRectGetMinY(area) + gap);
        if (maxEdge ? from <= limit + 1 : from >= limit - 1) at = maxEdge ? MIN(at, limit) : MAX(at, limit);
        LCPApplyLinked(frames, count, 0, edge, at, gap, roles, LCP_MIN_SIDE);
        for (int i = 1; i < count; i++) if (roles[i] != LCPLinkNone) touched[i] = YES;
    }

    if (final) {
        bool placed = false;
        LCPRect norm = LCPSettle(LCPlusRect(area), frames[0], &cfg->snap, st->edges, cfg->snap.fractions ? MAX(14, cfg->snap.strength * 1.5) : 0, &placed);
        if (placed) { // looks like a half, third or quarter: make it exact, and take the linked windows along
            LCPRect exact = LCPDenormalize(LCPlusRect(area), norm, gap);
            for (int e = 0; e < 4; e++) {
                int edge = kEdges[e];
                if (!(st->edges & edge)) continue;
                double at = edge == LCPEdgeLeft ? exact.x : edge == LCPEdgeRight ? exact.x + exact.w : edge == LCPEdgeTop ? exact.y : exact.y + exact.h;
                if (cfg->linked) LCPFindLinks(frames, count, 0, edge, gap, roles);
                else for (int i = 0; i < count; i++) roles[i] = i ? LCPLinkNone : LCPLinkSame;
                LCPApplyLinked(frames, count, 0, edge, at, gap, roles, LCP_MIN_SIDE);
            }
        }
        for (int i = 0; i < count; i++) {
            if (!touched[i]) continue;
            LCPlusWindowState *other = windows[i].lcPlusState;
            bool exact = false;
            LCPRect n = LCPSettle(LCPlusRect(area), frames[i], &cfg->snap, 0, 0, &exact);
            // A tiled window that was resized freely still belongs to its place, only with new proportions
            BOOL keep = exact || other->placed;
            if (keep) {
                other->placed = other->hasRest = YES;
                other->norm = n;
            } else {
                other->floatingSize = CGSizeZero;
            }
            [windows[i] lcPlusSetFrame:keep ? windows[i].lcPlusRestingFrame : pixelAligned(frames[i]) animated:YES velocity:0];
            [windows[i] lcPlusRemember];
            [windows[i] lcPlusSaveFrame];
            [windows[i] lcPlusUpdateChrome];
            [windows[i].appSceneVC updateFrameWithSettingsBlock:nil];
        }
        return;
    }

    CFTimeInterval now = CACurrentMediaTime();
    BOOL live = cfg->liveResize && now - st->lastLiveUpdate > 0.06; // the apps redraw while the finger moves, but not 120 times a second
    if (live) st->lastLiveUpdate = now;
    for (int i = 0; i < count; i++) {
        if (!touched[i]) continue;
        windows[i].appSceneVC.shouldSkipDebounceOnce = live;
        windows[i].view.frame = LCPlusCGRect(frames[i]);
        [windows[i].view layoutIfNeeded];
        windows[i].appSceneVC.shouldSkipDebounceOnce = NO;
    }
    CGRect f = self.view.frame;
    [LCPlusDragUI.shared showGuideX:guides[0] y:guides[1] inView:host span:CGRectIntersection(f, CGRectInset(host.bounds, 14, 14))];
    LCPRect norm = LCPNormalize(LCPlusRect(area), LCPlusRect(f), gap);
    [LCPlusDragUI.shared showReadout:[NSString stringWithFormat:@"%.0f × %.0f%%", norm.w * 100, norm.h * 100]
                                  at:CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f)) inView:host];
}

#pragma mark - Keyboard

- (void)lcPlusKeyboardChanged:(CGFloat)height {
    LCPlusWindowState *st = self.lcPlusState;
    st->keyboardHeight = height;
    CGFloat lift = 0;
    UIWindow *window = self.view.window;
    if (height > 0 && LCPlusGetConfig()->keyboardLift && !self.isMaximized && window && !st->dragging && !st->resizing) {
        CGRect f = self.lcPlusRestingFrame, area = LCPlusWorkArea(window);
        CGFloat covered = CGRectGetMaxY(f) - (window.bounds.size.height - height);
        lift = MAX(0, MIN(covered, f.origin.y - area.origin.y));
    }
    if (fabs(lift - st->keyboardLift) < 0.5) return;
    st->keyboardLift = lift;
    [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self.view.transform = CGAffineTransformMakeTranslation(0, -lift);
    } completion:nil];
}

- (void)lcPlusBakeKeyboardLift {
    LCPlusWindowState *st = self.lcPlusState;
    if (st->keyboardLift <= 0) return;
    CGRect f = self.view.frame;
    st->keyboardLift = 0;
    self.view.transform = CGAffineTransformIdentity;
    self.view.frame = f;
}

#pragma mark - Scene insets

- (UIEdgeInsets)lcPlusDesiredInsets {
    UIWindow *w = self.view.window;
    if (!w || !LCPlusGetConfig()->fullScreenCollapsed || !MultitaskDockManager.shared.isCollapsed) return UIEdgeInsetsZero;
    UIEdgeInsets dev = w.safeAreaInsets, ins;
    CGRect f = self.view.frame, b = w.bounds;
    ins.top = MAX(0, MIN(f.size.height, dev.top - CGRectGetMinY(f)));
    ins.left = MAX(0, MIN(f.size.width, dev.left - CGRectGetMinX(f)));
    ins.bottom = MAX(0, MIN(f.size.height, CGRectGetMaxY(f) - CGRectGetMaxY(b) + dev.bottom));
    ins.right = MAX(0, MIN(f.size.width, CGRectGetMaxX(f) - CGRectGetMaxX(b) + dev.right));
    if (!self.navigationBar.hidden) { // the bar covers that edge
        if (LCPlusGetConfig()->bottomBar) ins.bottom = 0;
        else ins.top = 0;
    }
    return ins;
}

- (void)lcPlusApplyInsets:(UIMutableApplicationSceneSettings *)settings {
    UIEdgeInsets ins = [self lcPlusDesiredInsets];
    self.lcPlusState->insetsKey = NSStringFromUIEdgeInsets(ins);
    CGFloat r = self.scaleRatio > 0 ? self.scaleRatio : 1;
    ins = UIEdgeInsetsMake(ins.top / r, ins.left / r, ins.bottom / r, ins.right / r);
    settings.peripheryInsets = ins;
    BOOL phone = UIDevice.currentDevice.userInterfaceIdiom != UIUserInterfaceIdiomPad;
    UIInterfaceOrientation orientation = self.view.window.windowScene.interfaceOrientation;
    settings.safeAreaInsetsPortrait = phone ? LCUIEdgeInsetsRotateToOrientation(ins, orientation) : ins;
}

- (void)lcPlusRefreshInsets {
    LCPlusWindowState *st = self.lcPlusState;
    if (self.isMaximized) {
        st->insetsKey = nil;
        return;
    }
    if (!self.view.window || st->dragging || st->resizing) return;
    NSString *key = NSStringFromUIEdgeInsets([self lcPlusDesiredInsets]);
    if ([key isEqualToString:st->insetsKey ?: NSStringFromUIEdgeInsets(UIEdgeInsetsZero)]) return;
    __weak typeof(self) weakSelf = self;
    [self.appSceneVC updateFrameWithSettingsBlock:^(UIMutableApplicationSceneSettings *settings) { [weakSelf lcPlusApplyInsets:settings]; }];
}

#pragma mark - Window bar

- (BOOL)lcPlusHidesBar {
    BOOL collapsed = MultitaskDockManager.shared.isCollapsed;
    switch (LCPlusGetConfig()->barMode) {
        case LCPlusBarModeAlways: return collapsed && self.isMaximized; // stock
        case LCPlusBarModeHandle: return YES;
        default: return collapsed;
    }
}

- (void)lcPlusRebuildBar {
    LCPlusWindowState *st = self.lcPlusState;
    BOOL plus = LCPlusGetConfig()->barStyle == LCPlusBarStylePlus;
    if (plus && st.bar) {
        [st.bar reload];
        return;
    }
    if (plus == (st.bar != nil)) return;
    UINavigationBarAppearance *appearance = [UINavigationBarAppearance new];
    if (plus) {
        LCPlusTitleBar *bar = [[LCPlusTitleBar alloc] initWithTitle:self.lcPlusName icon:self.lcPlusIcon];
        bar.delegate = self;
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(moveWindow:)];
        pan.maximumNumberOfTouches = 1;
        [bar addGestureRecognizer:pan];
        UITapGestureRecognizer *twice = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(lcPlusBarDoubleTap:)];
        twice.numberOfTapsRequired = 2;
        twice.cancelsTouchesInView = NO;
        [bar addGestureRecognizer:twice];
        [self.view addSubview:bar];
        st.bar = bar;
        self.navigationBar.items = @[]; // keeps its place in the layout, draws nothing
        [appearance configureWithTransparentBackground];
    } else {
        [st.bar removeFromSuperview];
        st.bar = nil;
        self.navigationBar.items = @[self.navigationItem];
        [appearance configureWithDefaultBackground];
    }
    self.navigationBar.standardAppearance = appearance;
    self.navigationBar.scrollEdgeAppearance = appearance;
}

- (void)lcPlusBarDoubleTap:(UITapGestureRecognizer *)g {
    UIView *hit = [g.view hitTest:[g locationInView:g.view] withEvent:nil];
    if (![hit isKindOfClass:UIControl.class]) [self lcPlusRunTapAction];
}

- (void)lcPlusRunTapAction {
    switch (LCPlusGetConfig()->doubleTap) {
        case LCPlusTapFullScreen: [self lcPlusToggleFullScreen]; break;
        case LCPlusTapMinimize: [self minimizeWindow]; break;
        case LCPlusTapLayouts: [self lcPlusPickLayout]; break;
        case LCPlusTapOverview: [LCPlusWindows toggleOverview]; break;
        default: break;
    }
}

// Without a bar: tap the handle to bring the bar back over the app for a moment
- (void)lcPlusGripTap:(UITapGestureRecognizer *)g {
    LCPlusWindowState *st = self.lcPlusState;
    [self lcPlusActivate];
    if (!st.bar) { // system bar: it can't float above the app, so open the dock, which shows every bar
        if (MultitaskDockManager.shared.isCollapsed) [MultitaskDockManager.shared toggleDockCollapse];
        return;
    }
    st->peeking = YES;
    st.bar.hidden = NO;
    st.bar.alpha = 0;
    [self lcPlusLayoutChrome];
    [UIView animateWithDuration:0.2 animations:^{ st.bar.alpha = 1; }];
    [self lcPlusEndPeekAfter:3.5];
}

- (void)lcPlusEndPeekAfter:(NSTimeInterval)delay {
    NSInteger token = ++self.lcPlusState->peekToken;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakSelf && weakSelf.lcPlusState->peekToken == token) [weakSelf lcPlusEndPeek];
    });
}

- (void)lcPlusEndPeek {
    LCPlusWindowState *st = self.lcPlusState;
    if (!st->peeking) return;
    st->peeking = NO;
    st->peekToken++;
    [UIView animateWithDuration:0.2 animations:^{ st.bar.alpha = 0; } completion:^(BOOL finished) {
        st.bar.alpha = 1;
        [self lcPlusLayoutChrome];
    }];
}

- (void)titleBarClose { [self closeWindow]; }
- (void)titleBarZoom { [self lcPlusToggleFullScreen]; }
- (void)titleBarMinimize { [self minimizeWindow]; }

- (UIMenu *)titleBarZoomMenu {
    __weak typeof(self) weakSelf = self;
    UIAction *(^place)(NSString *, NSString *, LCPZone) = ^UIAction *(NSString *title, NSString *symbol, LCPZone zone) {
        return [UIAction actionWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil handler:^(UIAction *action) {
            LCPRect n = LCPZoneNorm(zone);
            [weakSelf lcPlusPlaceX:n.x y:n.y w:n.w h:n.h];
        }];
    };
    return [UIMenu menuWithChildren:@[
        [UIAction actionWithTitle:@"Layouts" image:[UIImage systemImageNamed:@"rectangle.split.2x2"] identifier:nil handler:^(UIAction *action) { [weakSelf lcPlusPickLayout]; }],
        place(@"Left Half", @"rectangle.lefthalf.filled", LCPZoneLeft), place(@"Right Half", @"rectangle.righthalf.filled", LCPZoneRight),
        place(@"Top Half", @"rectangle.tophalf.filled", LCPZoneTop), place(@"Bottom Half", @"rectangle.bottomhalf.filled", LCPZoneBottom),
        [UIAction actionWithTitle:@"Tile All" image:[UIImage systemImageNamed:@"square.grid.2x2"] identifier:nil handler:^(UIAction *action) { [LCPlusWindows tile]; }],
    ]];
}

- (UIMenu *)titleBarMenu {
    LCPlusWindowState *st = self.lcPlusState;
    __weak typeof(self) weakSelf = self;
    UIAction *(^item)(NSString *, NSString *, BOOL, void (^)(void)) = ^UIAction *(NSString *title, NSString *symbol, BOOL on, void (^run)(void)) {
        UIAction *a = [UIAction actionWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil handler:^(UIAction *action) { run(); }];
        a.state = on ? UIMenuElementStateOn : UIMenuElementStateOff;
        return a;
    };
    NSMutableArray *opacity = [NSMutableArray array];
    for (NSNumber *v in @[@1.0, @0.85, @0.7, @0.5, @0.3]) {
        [opacity addObject:item([NSString stringWithFormat:@"%.0f%%", v.doubleValue * 100], @"", fabs(st->opacity - v.doubleValue) < 0.01, ^{
            weakSelf.lcPlusState->opacity = v.doubleValue;
            [weakSelf lcPlusUpdateChrome];
        })];
    }
    UIMenu *arrange = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[
        item(@"Layouts", @"rectangle.split.2x2", NO, ^{ [weakSelf lcPlusPickLayout]; }),
        item(self.isMaximized ? @"Exit Full Screen" : @"Full Screen", @"arrow.up.left.and.arrow.down.right", NO, ^{ [weakSelf lcPlusToggleFullScreen]; }),
        item(@"Overview", @"rectangle.3.group", NO, ^{ [LCPlusWindows toggleOverview]; }),
    ]];
    UIMenu *options = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[
        item(@"Keep on Top", @"square.stack.3d.up", st->onTop, ^{ [weakSelf lcPlusToggleOnTop]; }),
        item(@"Lock Position", @"lock", st->locked, ^{
            weakSelf.lcPlusState->locked = !weakSelf.lcPlusState->locked;
            [weakSelf lcPlusLayoutChrome];
        }),
        [UIMenu menuWithTitle:@"Opacity" image:[UIImage systemImageNamed:@"circle.lefthalf.filled"] identifier:nil options:0 children:opacity],
    ]];
    UIMenu *app = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[
        item(@"New Window", @"plus.rectangle.on.rectangle", NO, ^{
            [MultitaskDockManager.shared lcPlusOpenWithBundle:weakSelf.lcPlusBundle container:weakSelf.lcPlusContainer];
        }),
        item(@"Restart App", @"arrow.clockwise", NO, ^{ [weakSelf lcPlusRestart]; }),
    ]];
    NSMutableArray *all = [NSMutableArray arrayWithObjects:arrange, options, app, nil];
    // The stock entries: copy PID, picture in picture, scale
    UIMenu *(^stock)(NSArray *) = self.navigationItem.titleMenuProvider;
    UIMenu *stockMenu = stock ? stock(@[]) : nil;
    if (stockMenu.children.count) {
        [all addObject:[UIMenu menuWithTitle:stockMenu.title image:nil identifier:nil options:UIMenuOptionsDisplayInline children:stockMenu.children]];
    }
    return [UIMenu menuWithChildren:all];
}

#pragma mark - Chrome

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self lcPlusLayoutChrome];
    [self lcPlusUpdateChrome];
    [self lcPlusRefreshInsets];
}

- (void)lcPlusLayoutChrome {
    LCPlusWindowState *st = self.lcPlusState;
    const LCPlusConfig *cfg = LCPlusGetConfig();
    CGRect b = self.view.bounds;
    if (b.size.width < 1) return;
    BOOL barHidden = self.navigationBar.hidden || self.navigationBar.alpha < 0.01;
    BOOL collapsed = MultitaskDockManager.shared.isCollapsed;

    if (st.bar) {
        st.bar.hidden = barHidden && !st->peeking;
        st.bar.zoomed = self.isMaximized;
        if (!barHidden) st.bar.frame = self.navigationBar.frame;
        else if (st->peeking) {
            // Below the notch when the window reaches under it
            CGFloat top = cfg->bottomBar ? 0 : MAX(0, self.view.window.safeAreaInsets.top - self.view.frame.origin.y);
            CGFloat h = LCPlusBarHeight();
            st.bar.frame = CGRectMake(0, cfg->bottomBar ? b.size.height - h : top, b.size.width, h);
            [self.view bringSubviewToFront:st.bar];
        }
    }

    BOOL needGrip = barHidden && !st->peeking && (!self.isMaximized || (cfg->barMode == LCPlusBarModeHandle && !collapsed));
    if (needGrip && !st.grip) {
        LCPlusGrip *grip = [[LCPlusGrip alloc] initWithFrame:CGRectZero];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(moveWindow:)];
        pan.maximumNumberOfTouches = 1;
        [grip addGestureRecognizer:pan];
        UITapGestureRecognizer *twice = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(lcPlusRunTapAction)];
        twice.numberOfTapsRequired = 2;
        [grip addGestureRecognizer:twice];
        UITapGestureRecognizer *once = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(lcPlusGripTap:)];
        [once requireGestureRecognizerToFail:twice];
        [grip addGestureRecognizer:once];
        [self.view addSubview:grip];
        st.grip = grip;
    }
    st.grip.hidden = !needGrip;
    // Only the middle of the top edge, so buttons in the app's own corners stay reachable
    CGFloat gripWidth = MIN(150, b.size.width * 0.46);
    st.grip.frame = CGRectMake((b.size.width - gripWidth) / 2, 0, gripWidth, 22);

    [self lcPlusLayoutHandles:!self.isMaximized && !st->locked && cfg->edgeHandles];
    [self lcPlusStyleCorner];
    // With the dock collapsed only the app shows; the edges still resize
    self.resizeHandle.hidden = st->locked || (barHidden && cfg->edgeHandles);
    st.splash.frame = st.stoppedView.frame = self.appSceneVC.view.frame;
}

- (void)lcPlusLayoutHandles:(BOOL)enabled {
    LCPlusWindowState *st = self.lcPlusState;
    if (!enabled) {
        for (UIView *h in st.handles) h.hidden = YES;
        return;
    }
    static const int kEdges[8] = { LCPEdgeLeft, LCPEdgeRight, LCPEdgeTop, LCPEdgeBottom,
        LCPEdgeLeft | LCPEdgeTop, LCPEdgeRight | LCPEdgeTop, LCPEdgeLeft | LCPEdgeBottom, LCPEdgeRight | LCPEdgeBottom };
    if (!st.handles) {
        NSMutableArray *handles = [NSMutableArray array];
        for (int i = 0; i < 8; i++) {
            LCPlusEdgeHandle *h = [[LCPlusEdgeHandle alloc] initWithFrame:CGRectZero];
            h.edges = kEdges[i];
            UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(lcPlusHandleResize:)];
            pan.maximumNumberOfTouches = 1;
            [h addGestureRecognizer:pan];
            [self.view insertSubview:h belowSubview:self.resizeHandle];
            [handles addObject:h];
        }
        st.handles = handles;
    }
    // At the edge of the screen there is nothing to resize, and swipes there belong to the app and the system
    CGRect f = self.view.frame, screen = self.view.superview.bounds;
    int flush = 0;
    if (CGRectGetMinX(f) <= 1) flush |= LCPEdgeLeft;
    if (CGRectGetMaxX(f) >= CGRectGetMaxX(screen) - 1) flush |= LCPEdgeRight;
    if (CGRectGetMinY(f) <= 1) flush |= LCPEdgeTop;
    if (CGRectGetMaxY(f) >= CGRectGetMaxY(screen) - 1) flush |= LCPEdgeBottom;
    CGFloat w = self.view.bounds.size.width, h = self.view.bounds.size.height, t = 8, c = 20;
    CGRect frames[8] = {
        CGRectMake(0, c, t, h - 2 * c), CGRectMake(w - t, c, t, h - 2 * c), CGRectMake(c, 0, w - 2 * c, t - 2), CGRectMake(c, h - t, w - 2 * c, t),
        CGRectMake(0, 0, c, c), CGRectMake(w - c, 0, c, c), CGRectMake(0, h - c, c, c), CGRectMake(w - c, h - c, c, c),
    };
    // The bar's buttons sit in the top corners
    BOOL barAtTop = !self.navigationBar.hidden && !LCPlusGetConfig()->bottomBar;
    if (barAtTop) frames[4].size = frames[5].size = CGSizeMake(10, 10), frames[5].origin.x = w - 10;
    for (NSUInteger i = 0; i < st.handles.count; i++) {
        LCPlusEdgeHandle *handle = st.handles[i];
        handle.frame = frames[i];
        handle.hidden = (handle.edges & flush) != 0;
    }
}

// A rounded corner mark instead of the white triangle
- (void)lcPlusStyleCorner {
    LCPlusWindowState *st = self.lcPlusState;
    const LCPlusConfig *cfg = LCPlusGetConfig();
    if (!st.corner) {
        for (UIView *v in self.resizeHandle.subviews) v.hidden = YES;
        LCPlusMakeTouchable(self.resizeHandle);
        st.corner = [CAShapeLayer layer];
        st.corner.fillColor = nil;
        st.corner.lineCap = kCALineCapRound;
        st.corner.lineWidth = 3.5;
        st.corner.shadowOpacity = 0.4;
        st.corner.shadowRadius = 1.5;
        st.corner.shadowOffset = CGSizeZero;
        [self.resizeHandle.layer addSublayer:st.corner];
    }
    CGSize s = self.resizeHandle.bounds.size;
    CGFloat r = MAX(6, cfg->radius - 6), inset = 7, arm = 5;
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(s.width - inset, s.height - inset - r - arm)];
    [path addLineToPoint:CGPointMake(s.width - inset, s.height - inset - r)];
    [path addArcWithCenter:CGPointMake(s.width - inset - r, s.height - inset - r) radius:r startAngle:0 endAngle:M_PI_2 clockwise:YES];
    [path addLineToPoint:CGPointMake(s.width - inset - r - arm, s.height - inset)];
    st.corner.path = path.CGPath;
    st.corner.strokeColor = [UIColor colorWithWhite:1 alpha:gActive == self ? 0.85 : 0.45].CGColor;
}

- (void)lcPlusUpdateChrome {
    LCPlusWindowState *st = self.lcPlusState;
    const LCPlusConfig *cfg = LCPlusGetConfig();
    UIView *host = self.view.superview, *content = self.appSceneVC.view, *backing = self.contentView.superview;
    if (!host || !content) return;
    BOOL active = gActive == self, full = self.isMaximized, plus = st.bar != nil;
    BOOL barShown = !(self.navigationBar.hidden || self.navigationBar.alpha < 0.01);

    // With the dock collapsed, corners at the edge of the screen are square, like a full screen launch
    CGRect f = self.view.frame, screen = host.bounds;
    const CGFloat e = 1.5;
    BOOL whole = cfg->fullScreenCollapsed && MultitaskDockManager.shared.isCollapsed;
    BOOL l = whole && CGRectGetMinX(f) <= e, r = whole && CGRectGetMaxX(f) >= CGRectGetMaxX(screen) - e;
    BOOL t = whole && CGRectGetMinY(f) <= e, bo = whole && CGRectGetMaxY(f) >= CGRectGetMaxY(screen) - e;
    CACornerMask mask = 0;
    if (!full && !l && !t) mask |= kCALayerMinXMinYCorner;
    if (!full && !r && !t) mask |= kCALayerMaxXMinYCorner;
    if (!full && !l && !bo) mask |= kCALayerMinXMaxYCorner;
    if (!full && !r && !bo) mask |= kCALayerMaxXMaxYCorner;
    const CACornerMask top = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner, bottom = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    CGFloat radius = MIN(cfg->radius, MIN(f.size.width, f.size.height) / 2);
    void (^round)(UIView *, CACornerMask) = ^(UIView *v, CACornerMask corners) {
        v.layer.cornerCurve = kCACornerCurveContinuous;
        v.layer.cornerRadius = corners ? radius : 0;
        v.layer.maskedCorners = corners ?: (top | bottom);
        v.layer.masksToBounds = YES;
    };
    CACornerMask forBar = cfg->bottomBar ? bottom : top;
    round(content, barShown ? mask & ~forBar : mask);
    round(backing, barShown ? mask & ~forBar : mask);
    if (plus) round(st.bar, st->peeking ? 0 : mask & forBar);

    CALayer *layer = self.view.layer;
    layer.cornerCurve = kCACornerCurveContinuous;
    layer.cornerRadius = mask ? radius : 0;
    layer.maskedCorners = mask ?: (top | bottom);
    layer.masksToBounds = !plus; // the system bar can't round its own corners
    UIColor *edge = active && cfg->highlight ? LCPlusAccentColor() : [UIColor colorWithWhite:0.5 alpha:0.35];
    layer.borderColor = [edge resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    layer.borderWidth = full || (l && r && t && bo) ? 0 : cfg->border;

    BOOL shadow = plus && cfg->shadow && !full && mask != 0;
    layer.shadowColor = UIColor.blackColor.CGColor;
    layer.shadowOpacity = shadow ? (active ? 0.42 : 0.24) : 0;
    layer.shadowRadius = active ? 18 : 10;
    layer.shadowOffset = CGSizeMake(0, active ? 8 : 4);
    if (shadow) {
        UIRectCorner corners = (UIRectCorner)mask; // same bits
        CGPathRef path = [UIBezierPath bezierPathWithRoundedRect:self.view.bounds byRoundingCorners:corners cornerRadii:CGSizeMake(radius, radius)].CGPath;
        if (!CGPathEqualToPath(path, layer.shadowPath)) {
            NSTimeInterval duration = UIView.inheritedAnimationDuration;
            if (duration > 0 && layer.shadowPath) {
                CABasicAnimation *grow = [CABasicAnimation animationWithKeyPath:@"shadowPath"];
                grow.fromValue = (__bridge id)(layer.presentationLayer.shadowPath ?: layer.shadowPath);
                grow.duration = duration;
                grow.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
                [layer addAnimation:grow forKey:@"lcPlusShadow"];
            }
            layer.shadowPath = path;
        }
    } else {
        layer.shadowPath = NULL;
    }

    // Inactive windows are dimmed by fading them over black: anything laid on top would swallow the app's touches
    BOOL dimmed = cfg->dim > 0 && !active && !full && st->opacity > 0.99;
    content.alpha = dimmed ? 1 - cfg->dim : st->opacity;
    backing.backgroundColor = dimmed ? UIColor.blackColor : (st->opacity > 0.99 ? UIColor.systemBackgroundColor : UIColor.clearColor);
    self.view.backgroundColor = plus ? UIColor.clearColor : UIColor.systemBackgroundColor;
    st.bar.active = active;
}

#pragma mark - Placeholder views

- (void)lcPlusShowSplash {
    LCPlusWindowState *st = self.lcPlusState;
    UIImage *icon = self.lcPlusIcon;
    if (!icon || st.splash) return;
    UIView *splash = [[UIView alloc] initWithFrame:self.appSceneVC.view.frame];
    splash.userInteractionEnabled = NO;
    UIImageView *image = [[UIImageView alloc] initWithImage:icon];
    image.frame = CGRectMake(0, 0, 72, 72);
    image.layer.cornerRadius = 16;
    image.layer.cornerCurve = kCACornerCurveContinuous;
    image.clipsToBounds = YES;
    image.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    image.center = CGPointMake(CGRectGetMidX(splash.bounds), CGRectGetMidY(splash.bounds));
    [splash addSubview:image];
    [self.view insertSubview:splash aboveSubview:self.appSceneVC.view];
    st.splash = splash;
}

- (void)lcPlusShowStoppedView:(UIView *)stockLabel {
    LCPlusWindowState *st = self.lcPlusState;
    stockLabel.hidden = YES;
    [st.splash removeFromSuperview];
    st.splash = nil;
    UIVisualEffectView *panel = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    panel.frame = self.appSceneVC.view.frame;
    UIImageView *icon = [[UIImageView alloc] initWithImage:self.lcPlusIcon];
    icon.layer.cornerRadius = 13;
    icon.layer.cornerCurve = kCACornerCurveContinuous;
    icon.clipsToBounds = YES;
    [icon.widthAnchor constraintEqualToConstant:56].active = YES;
    [icon.heightAnchor constraintEqualToConstant:56].active = YES;
    icon.hidden = icon.image == nil;
    UILabel *text = [UILabel new];
    text.text = [NSString stringWithFormat:@"%@ stopped", self.lcPlusName];
    text.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    text.textAlignment = NSTextAlignmentCenter;
    text.numberOfLines = 2;
    __weak typeof(self) weakSelf = self;
    UIButtonConfiguration *primary = UIButtonConfiguration.filledButtonConfiguration;
    primary.title = @"Reopen";
    primary.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    primary.baseBackgroundColor = LCPlusAccentColor();
    UIButtonConfiguration *plain = UIButtonConfiguration.plainButtonConfiguration;
    plain.title = @"Close";
    UIButton *reopen = [UIButton buttonWithConfiguration:primary primaryAction:[UIAction actionWithHandler:^(UIAction *action) { [weakSelf lcPlusRestart]; }]];
    UIButton *close = [UIButton buttonWithConfiguration:plain primaryAction:[UIAction actionWithHandler:^(UIAction *action) { [weakSelf lcPlusClose]; }]];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[icon, text, reopen, close]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [panel.contentView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:panel.contentView.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:panel.contentView.centerYAnchor],
        [stack.widthAnchor constraintLessThanOrEqualToAnchor:panel.contentView.widthAnchor constant:-20],
    ]];
    [self.view insertSubview:panel aboveSubview:self.appSceneVC.view];
    st.stoppedView = panel;
    panel.alpha = 0;
    [UIView animateWithDuration:0.25 animations:^{ panel.alpha = 1; }];
}
@end

#pragma mark - All windows

@implementation LCPlusWindows
static BOOL gTilePending;

+ (NSArray<DecoratedAppSceneViewController *> *)all {
    NSMutableArray *out = [NSMutableArray array];
    for (UIView *v in MultitaskDockManager.shared.windowHostingView.subviews) {
        DecoratedAppSceneViewController *vc = [self windowForView:v];
        if (vc) [out addObject:vc];
    }
    return out;
}

+ (DecoratedAppSceneViewController *)active { return gActive; }

+ (DecoratedAppSceneViewController *)windowForView:(UIView *)view {
    if (![view isKindOfClass:UIStackView.class]) return nil;
    id owner = view._viewDelegate;
    if (![owner isKindOfClass:DecoratedAppSceneViewController.class]) return nil;
    return ((DecoratedAppSceneViewController *)owner).lcPlusState->closed ? nil : owner;
}

+ (void)windowShown:(UIView *)view {
    [[self windowForView:view] lcPlusActivate];
    [MultitaskDockManager.shared lcPlusWindowsChanged];
    [self setNeedsAutoTile];
}

+ (NSInteger)layoutCount { return LCPLayoutCount; }
+ (NSString *)nameOfLayout:(NSInteger)layout { return @(LCPLayoutName((LCPLayout)layout)); }

+ (UIImage *)imageOfLayout:(NSInteger)layout {
    const LCPlusConfig *cfg = LCPlusGetConfig();
    CGRect screen = UIScreen.mainScreen.bounds;
    CGFloat h = 34, w = round(h * MAX(0.62, MIN(1.5, screen.size.width / screen.size.height)));
    LCPRect cells[LCP_MAX_CELLS];
    int n = LCPLayoutCells((LCPLayout)layout, LCPlusRect(screen), cfg->snap.cols ?: 3, cfg->snap.rows ?: 2, cells);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h)];
    CGMutablePathRef path = CGPathCreateMutable();
    CGFloat gap = n > 9 ? 1.5 : 2;
    for (int i = 0; i < n; i++) {
        CGRect r = LCPlusCGRect(LCPDenormalize(LCPRectMake(-gap, -gap, w + 2 * gap, h + 2 * gap), cells[i], gap));
        CGFloat radius = MIN(2.5, MIN(r.size.width, r.size.height) / 2);
        CGPathAddRoundedRect(path, NULL, r, radius, radius);
    }
    UIBezierPath *shape = [UIBezierPath bezierPathWithCGPath:path];
    CGPathRelease(path);
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [UIColor.blackColor setFill];
        [shape fill];
    }];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

+ (NSArray<DecoratedAppSceneViewController *> *)visible {
    return [self.all filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(DecoratedAppSceneViewController *vc, NSDictionary *bindings) {
        return isVisible(vc);
    }]];
}

+ (void)tile { [self tileWithStyle:LCPlusGetConfig()->tileStyle]; }

+ (void)tileWithStyle:(NSInteger)style {
    const LCPlusConfig *cfg = LCPlusGetConfig();
    NSMutableArray<DecoratedAppSceneViewController *> *windows = [NSMutableArray array];
    for (DecoratedAppSceneViewController *vc in self.visible) if (!vc.lcPlusState->locked) [windows addObject:vc];
    NSInteger n = MIN(windows.count, LCP_MAX_CELLS);
    if (n == 0) return;
    CGRect area = LCPlusWorkArea(windows.firstObject.view.window);
    LCPRect cells[LCP_MAX_CELLS];
    LCPTile(LCPlusRect(area), (int)n, (LCPTileStyle)style, cfg->mainRatio, cells);
    if (style == LCPTileCascade) {
        for (NSInteger i = 0; i < n; i++) {
            DecoratedAppSceneViewController *vc = windows[i];
            if (vc.isMaximized) [vc lcPlusLeaveFullScreen];
            vc.lcPlusState->placed = NO;
            [vc lcPlusSetFrame:pixelAligned(LCPDenormalize(LCPlusRect(area), cells[i], cfg->snap.gap)) animated:YES velocity:0];
            [vc lcPlusRemember];
        }
        return;
    }
    BOOL used[LCP_MAX_CELLS] = { NO };
    if (style == LCPTileMain && gActive && [windows containsObject:gActive]) { // the window in use gets the big cell
        used[0] = YES;
        [windows removeObject:gActive];
        [gActive lcPlusPlace:cells[0] velocity:0];
    }
    // Every window goes to the free cell closest to it, so things move as little as possible
    while (windows.count) {
        DecoratedAppSceneViewController *best = nil;
        NSInteger bestCell = -1;
        double bestDistance = INFINITY;
        for (DecoratedAppSceneViewController *vc in windows) {
            CGPoint c = CGPointMake((CGRectGetMidX(vc.view.frame) - area.origin.x) / area.size.width, (CGRectGetMidY(vc.view.frame) - area.origin.y) / area.size.height);
            for (NSInteger i = 0; i < n; i++) {
                if (used[i]) continue;
                double d = hypot(cells[i].x + cells[i].w / 2 - c.x, cells[i].y + cells[i].h / 2 - c.y);
                if (d < bestDistance) { bestDistance = d; best = vc; bestCell = i; }
            }
        }
        if (bestCell < 0) break;
        used[bestCell] = YES;
        [windows removeObject:best];
        if (n == 1 && best.isMaximized) break;
        [best lcPlusPlace:cells[bestCell] velocity:0];
    }
}

+ (void)setNeedsAutoTile {
    if (!LCPlusGetConfig()->autoTile || gTilePending) return;
    gTilePending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        gTilePending = NO;
        for (DecoratedAppSceneViewController *vc in self.visible) if (vc.isMaximized) return; // full screen was chosen on purpose
        [self tile];
    });
}

+ (void)showAll {
    for (DecoratedAppSceneViewController *vc in self.all) if (vc.lcPlusIsMinimized) [vc lcPlusShow];
}

+ (void)minimizeAll {
    for (DecoratedAppSceneViewController *vc in self.visible) [vc minimizeWindow];
}

+ (void)closeAll {
    for (DecoratedAppSceneViewController *vc in self.all) [vc lcPlusClose];
}

+ (void)toggleOverview {
    if (LCPlusOverview.isActive) [LCPlusOverview leaveSelecting:nil];
    else [LCPlusOverview enter];
}

// Dock collapsed or expanded, device rotated, safe area changed: every window goes to the same place in the new area
+ (void)workAreaChanged {
    if (LCPlusOverview.isActive) [LCPlusOverview leaveSelecting:nil];
    for (DecoratedAppSceneViewController *vc in self.all) {
        LCPlusWindowState *st = vc.lcPlusState;
        st->insetsKey = nil;
        if (vc.isMaximized || st->dragging || st->resizing) continue;
        [vc lcPlusBakeKeyboardLift];
        [vc lcPlusSetFrame:vc.lcPlusRestingFrame animated:YES velocity:0];
        [vc.view setNeedsLayout];
    }
}

+ (void)restack {
    UIView *host = MultitaskDockManager.shared.windowHostingView;
    NSArray *all = self.all;
    for (DecoratedAppSceneViewController *vc in all) {
        if (vc.lcPlusState->onTop && !vc.view.hidden) [host bringSubviewToFront:vc.view];
    }
}

+ (NSArray<NSDictionary<NSString *, id> *> *)snapshot {
    NSMutableArray *out = [NSMutableArray array];
    for (DecoratedAppSceneViewController *vc in self.all) [out addObject:vc.lcPlusPlacement];
    return out;
}

+ (void)enqueuePlacement:(NSDictionary<NSString *, id> *)placement container:(NSString *)container {
    if (!gPlacements) gPlacements = [NSMutableDictionary dictionary];
    NSMutableArray *queue = gPlacements[container] ?: (gPlacements[container] = [NSMutableArray array]);
    [queue addObject:placement];
}

+ (NSArray<NSDictionary<NSString *, id> *> *)restore:(NSArray<NSDictionary<NSString *, id> *> *)entries {
    NSMutableArray<DecoratedAppSceneViewController *> *open = [self.all mutableCopy];
    NSMutableArray *missing = [NSMutableArray array];
    for (NSDictionary *p in entries) {
        NSString *container = p[@"container"];
        DecoratedAppSceneViewController *match = nil;
        for (DecoratedAppSceneViewController *vc in open) if ([vc.lcPlusContainer isEqualToString:container]) { match = vc; break; }
        if (!match) {
            if (container.length) [self enqueuePlacement:p container:container];
            [missing addObject:p];
            continue;
        }
        [open removeObject:match];
        if (match.lcPlusIsMinimized && ![p[@"minimized"] boolValue]) [match lcPlusShow];
        [match lcPlusApplyPlacement:p];
        if (![p[@"minimized"] boolValue]) [match lcPlusActivate]; // entries are stored back to front
    }
    for (DecoratedAppSceneViewController *vc in open) if (!vc.lcPlusIsMinimized) [vc minimizeWindow];
    return missing;
}
@end

#pragma mark - Host view

UIView *LCPlusHandleForTouch(VirtualWindowsHostView *host, CGPoint point) {
    if (!LCPlusGetConfig()->edgeHandles || LCPlusOverview.isActive) return nil;
    NSArray<DecoratedAppSceneViewController *> *all = LCPlusWindows.all;
    for (DecoratedAppSceneViewController *vc in all) {
        if (isVisible(vc) && CGRectContainsPoint(vc.view.frame, point)) return nil;
    }
    // Next to a window, on empty ground: a wider target than the thin strip inside
    const CGFloat reach = 14;
    for (DecoratedAppSceneViewController *vc in all.reverseObjectEnumerator) {
        LCPlusWindowState *st = vc.lcPlusState;
        if (!isVisible(vc) || vc.isMaximized || st->locked || !CGRectContainsPoint(CGRectInset(vc.view.frame, -reach, -reach), point)) continue;
        CGRect inner = CGRectInset(vc.view.frame, 16, 16);
        int edges = 0;
        if (point.x < CGRectGetMinX(inner)) edges |= LCPEdgeLeft;
        if (point.x > CGRectGetMaxX(inner)) edges |= LCPEdgeRight;
        if (point.y < CGRectGetMinY(inner)) edges |= LCPEdgeTop;
        if (point.y > CGRectGetMaxY(inner)) edges |= LCPEdgeBottom;
        for (LCPlusEdgeHandle *h in st.handles) if (h.edges == edges && !h.hidden) return h;
    }
    return nil;
}

@implementation VirtualWindowsHostView (LCPlus)
- (void)layoutSubviews {
    [super layoutSubviews];
    [self lcPlusCheckArea];
}

- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self lcPlusCheckArea];
}

- (void)lcPlusCheckArea {
    static CGRect last;
    if (!self.window) return;
    CGRect area = UIEdgeInsetsInsetRect(self.window.bounds, self.window.safeAreaInsets);
    if (CGRectEqualToRect(area, last)) return;
    BOOL first = CGRectIsEmpty(last);
    last = area;
    if (first) return;
    dispatch_async(dispatch_get_main_queue(), ^{ [LCPlusWindows workAreaChanged]; });
}
@end
