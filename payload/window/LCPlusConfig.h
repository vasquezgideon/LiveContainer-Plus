//
//  LCPlusConfig.h — LiveContainer Plus
//  Multitasking settings, read once and refreshed when they change.
//
@import UIKit;
#import "LCPlusSnapEngine.h"

typedef NS_ENUM(NSInteger, LCPlusBarStyle) { LCPlusBarStylePlus = 0, LCPlusBarStyleSystem };
typedef NS_ENUM(NSInteger, LCPlusBarMode) { LCPlusBarModeAlways = 0, LCPlusBarModeAuto, LCPlusBarModeHandle };
typedef NS_ENUM(NSInteger, LCPlusMaterial) { LCPlusMaterialGlass = 0, LCPlusMaterialBlur, LCPlusMaterialSolid };
typedef NS_ENUM(NSInteger, LCPlusButtonStyle) { LCPlusButtonSymbols = 0, LCPlusButtonDots, LCPlusButtonPlain };
typedef NS_ENUM(NSInteger, LCPlusAnimation) { LCPlusAnimationSmooth = 0, LCPlusAnimationSnappy, LCPlusAnimationBouncy, LCPlusAnimationNone };
typedef NS_ENUM(NSInteger, LCPlusGripStyle) { LCPlusGripVisible = 0, LCPlusGripSubtle, LCPlusGripInvisible };
typedef NS_ENUM(NSInteger, LCPlusOpenMode) { LCPlusOpenRemember = 0, LCPlusOpenCascade, LCPlusOpenCenter };
typedef NS_ENUM(NSInteger, LCPlusTapAction) { LCPlusTapFullScreen = 0, LCPlusTapMinimize, LCPlusTapLayouts, LCPlusTapOverview, LCPlusTapNothing };

typedef struct {
    // snapping
    LCPSnapConfig snap;
    BOOL zones, corners, fillFree, flick, swap, snapBar, linked, restoreSize, guides, haptics, readout;
    NSInteger topAction;
    // windows
    BOOL liveResize, edgeHandles, tapToFront, keyboardLift, shadow, highlight, autoTile, fullScreenCollapsed;
    LCPlusAnimation animation;
    LCPlusOpenMode openMode;
    NSInteger tileStyle;
    double mainRatio, defaultScale, dim;
    // look
    LCPlusBarStyle barStyle;
    LCPlusBarMode barMode;
    LCPlusMaterial material;
    LCPlusButtonStyle buttonStyle;
    LCPlusGripStyle gripStyle;
    LCPlusTapAction doubleTap;
    BOOL buttonsLeft, barIcon, bottomBar;
    double barHeight, radius, border;
    NSInteger accent;
    unsigned layouts; // bit per LCPLayout shown in the snap bar
} LCPlusConfig;

FOUNDATION_EXPORT NSNotificationName const LCPlusConfigDidChangeNotification;

const LCPlusConfig *LCPlusGetConfig(void);
UIColor *LCPlusAccentColor(void);
CGFloat LCPlusBarHeight(void);
UIVisualEffect *LCPlusMakeEffect(LCPlusMaterial material);

static inline CGRect LCPlusCGRect(LCPRect r) { return CGRectMake(r.x, r.y, r.w, r.h); }
static inline LCPRect LCPlusRect(CGRect r) { return LCPRectMake(r.origin.x, r.origin.y, r.size.width, r.size.height); }

// Spring animation in the style picked in settings; honours Reduce Motion
void LCPlusAnimate(CGFloat velocity, void (^animations)(void), void (^completion)(void));
