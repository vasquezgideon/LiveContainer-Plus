//
//  LCPlusConfig.m — LiveContainer Plus
//
#import "LCPlusConfig.h"
#import "../../LiveContainer/utils.h"
#include <dlfcn.h>

NSNotificationName const LCPlusConfigDidChangeNotification = @"LCPlusConfigDidChange";

static LCPlusConfig gConfig;

static BOOL flag(NSString *key, BOOL fallback) {
    id v = [NSUserDefaults.lcSharedDefaults objectForKey:key];
    return v ? [v boolValue] : fallback;
}

static NSInteger integer(NSString *key, NSInteger fallback, NSInteger lo, NSInteger hi) {
    id v = [NSUserDefaults.lcSharedDefaults objectForKey:key];
    return MAX(lo, MIN(hi, v ? [v integerValue] : fallback));
}

static double number(NSString *key, double fallback, double lo, double hi) {
    id v = [NSUserDefaults.lcSharedDefaults objectForKey:key];
    double d = v ? [v doubleValue] : fallback;
    return isfinite(d) ? MAX(lo, MIN(hi, d)) : fallback;
}

static LCPlusConfig load(void) {
    LCPlusConfig c;
    memset(&c, 0, sizeof(c)); // compared with memcmp, so padding must be stable
    c.snap.gap = number(@"LCPlusWindowGap", 0, 0, 32);
    c.snap.strength = number(@"LCPlusSnapStrength", 12, 0, 32);
    c.snap.edges = true;
    c.snap.center = flag(@"LCPlusSnapMid", YES);
    c.snap.windows = flag(@"LCPlusSnapWindows", YES);
    c.snap.fractions = flag(@"LCPlusSmartSnap", YES);
    switch (integer(@"LCPlusSnapGrid", 0, 0, 7)) {
        case 1: c.snap.cols = 2; c.snap.rows = 1; break;
        case 2: c.snap.cols = 3; c.snap.rows = 1; break;
        case 3: c.snap.cols = 4; c.snap.rows = 1; break;
        case 4: c.snap.cols = 2; c.snap.rows = 2; break;
        case 5: c.snap.cols = 3; c.snap.rows = 3; break;
        case 6: c.snap.cols = 4; c.snap.rows = 4; break;
        case 7:
            c.snap.cols = (int)integer(@"LCPlusSnapCols", 3, 1, 8);
            c.snap.rows = (int)integer(@"LCPlusSnapRows", 2, 1, 8);
            break;
        default: break;
    }
    c.zones = flag(@"LCPlusEdgeDrop", YES);
    c.corners = flag(@"LCPlusCornerDrop", YES);
    c.topAction = integer(@"LCPlusTopEdge", LCPTopAuto, LCPTopAuto, LCPTopOff);
    c.fillFree = flag(@"LCPlusFillFree", YES);
    c.flick = flag(@"LCPlusFlick", YES);
    c.swap = flag(@"LCPlusSwap", YES);
    c.snapBar = flag(@"LCPlusSnapBar", YES);
    c.linked = flag(@"LCPlusLinkedResize", YES);
    c.restoreSize = flag(@"LCPlusRestoreSize", YES);
    c.guides = flag(@"LCPlusGuides", YES);
    c.haptics = flag(@"LCPlusHaptics", YES);
    c.readout = flag(@"LCPlusReadout", YES);

    c.liveResize = flag(@"LCPlusLiveResize", YES);
    c.edgeHandles = flag(@"LCPlusEdgeHandles", YES);
    c.tapToFront = flag(@"LCPlusTapToFront", YES);
    c.keyboardLift = flag(@"LCPlusKeyboardLift", YES);
    c.shadow = flag(@"LCPlusShadow", YES);
    c.highlight = flag(@"LCPlusHighlight", YES);
    c.autoTile = flag(@"LCPlusAutoTile", NO);
    c.fullScreenCollapsed = flag(@"LCPlusFullScreenCollapsed", YES);
    c.animation = integer(@"LCPlusAnimation", LCPlusAnimationSmooth, 0, LCPlusAnimationNone);
    c.openMode = integer(@"LCPlusOpenMode", LCPlusOpenRemember, 0, LCPlusOpenCenter);
    c.tileStyle = integer(@"LCPlusTileStyle", LCPTileAuto, 0, LCPTileCascade);
    c.mainRatio = number(@"LCPlusMainRatio", 0.6, 0.3, 0.8);
    c.defaultScale = number(@"LCPlusDefaultScale", 1, 0.5, 2);
    c.dim = number(@"LCPlusDim", 0, 0, 0.6);

    c.barStyle = integer(@"LCPlusBarStyle", LCPlusBarStylePlus, 0, LCPlusBarStyleSystem);
    c.barMode = integer(@"LCPlusBarMode", flag(@"LCPlusAutoHideBars", YES) ? LCPlusBarModeAuto : LCPlusBarModeAlways, 0, LCPlusBarModeHandle);
    c.material = integer(@"LCPlusBarMaterial", LCPlusMaterialGlass, 0, LCPlusMaterialSolid);
    c.buttonStyle = integer(@"LCPlusButtonStyle", LCPlusButtonSymbols, 0, LCPlusButtonPlain);
    c.gripStyle = integer(@"LCPlusGripStyle", LCPlusGripSubtle, 0, LCPlusGripInvisible);
    c.doubleTap = integer(@"LCPlusDoubleTap", LCPlusTapFullScreen, 0, LCPlusTapNothing);
    c.buttonsLeft = flag(@"LCPlusButtonsLeft", NO);
    c.barIcon = flag(@"LCPlusBarIcon", YES);
    c.bottomBar = [NSUserDefaults.lcSharedDefaults boolForKey:@"LCMultitaskBottomWindowBar"];
    c.barHeight = number(@"LCPlusBarHeight", 36, 28, 52);
    c.radius = number(@"LCPlusCornerRadius", 14, 0, 40);
    c.border = number(@"LCPlusBorder", 1, 0, 4);
    c.accent = integer(@"LCPlusAccent", 0, 0, 9);
    c.layouts = (unsigned)integer(@"LCPlusSnapBarLayouts", 0xFFF & ~(1 << LCPLayoutColumns4) & ~(1 << LCPLayoutOneTwo) & ~(1 << LCPLayoutCustom), 0, 0xFFF);
    return c;
}

const LCPlusConfig *LCPlusGetConfig(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gConfig = load();
        [NSNotificationCenter.defaultCenter addObserverForName:NSUserDefaultsDidChangeNotification object:nil
                                                         queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            LCPlusConfig next = load();
            if (memcmp(&next, &gConfig, sizeof(next)) == 0) return;
            gConfig = next;
            [NSNotificationCenter.defaultCenter postNotificationName:LCPlusConfigDidChangeNotification object:nil];
        }];
    });
    return &gConfig;
}

UIColor *LCPlusAccentColor(void) {
    switch (LCPlusGetConfig()->accent) {
        case 1: return UIColor.systemIndigoColor;
        case 2: return UIColor.systemPurpleColor;
        case 3: return UIColor.systemPinkColor;
        case 4: return UIColor.systemRedColor;
        case 5: return UIColor.systemOrangeColor;
        case 6: return UIColor.systemYellowColor;
        case 7: return UIColor.systemGreenColor;
        case 8: return UIColor.systemTealColor;
        case 9: return UIColor.whiteColor;
        default: return UIColor.systemBlueColor;
    }
}

CGFloat LCPlusBarHeight(void) {
    const LCPlusConfig *c = LCPlusGetConfig();
    return c->barStyle == LCPlusBarStyleSystem ? 44 : c->barHeight;
}

static BOOL glassAvailable(void) {
    static BOOL available;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        bool (*enabled)(void) = dlsym(RTLD_DEFAULT, "_UISolariumEnabled"); // false in compatibility mode
        available = NSClassFromString(@"UIGlassEffect") && (!enabled || enabled());
    });
    return available;
}

UIVisualEffect *LCPlusMakeEffect(LCPlusMaterial material) {
    if (material == LCPlusMaterialGlass && glassAvailable()) {
        return [[NSClassFromString(@"UIGlassEffect") alloc] init];
    }
    return material == LCPlusMaterialSolid ? nil : [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
}

void LCPlusAnimate(CGFloat velocity, void (^animations)(void), void (^completion)(void)) {
    LCPlusAnimation style = LCPlusGetConfig()->animation;
    void (^done)(BOOL) = ^(BOOL finished) { if (completion) completion(); };
    if (style == LCPlusAnimationNone) {
        animations();
        done(YES);
        return;
    }
    UIViewAnimationOptions options = UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.18 delay:0 options:options | UIViewAnimationOptionCurveEaseOut animations:animations completion:done];
        return;
    }
    NSTimeInterval duration = style == LCPlusAnimationSnappy ? 0.26 : (style == LCPlusAnimationBouncy ? 0.55 : 0.38);
    CGFloat damping = style == LCPlusAnimationSnappy ? 0.92 : (style == LCPlusAnimationBouncy ? 0.68 : 1.0);
    [UIView animateWithDuration:duration delay:0 usingSpringWithDamping:damping initialSpringVelocity:MIN(12, fabs(velocity))
                        options:options animations:animations completion:done];
}
