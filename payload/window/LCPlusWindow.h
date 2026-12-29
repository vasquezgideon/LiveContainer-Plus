//
//  LCPlusWindow.h — LiveContainer Plus
//  Behaviour added to LiveContainer's multitasking windows. Everything the patched files and the Swift side call is here.
//
@import UIKit;
#if __has_include("../MultitaskSupport/DecoratedAppSceneViewController.h")
#import "../MultitaskSupport/DecoratedAppSceneViewController.h"
#import "../MultitaskSupport/VirtualWindowsHostView.h"
#else // LiveContainer 3.8 and earlier
#import "../../MultitaskSupport/DecoratedAppSceneViewController.h"
#import "../../MultitaskSupport/VirtualWindowsHostView.h"
#endif

NS_ASSUME_NONNULL_BEGIN

// The area windows are arranged in: the safe area, or the whole screen while the dock is collapsed
FOUNDATION_EXPORT CGRect LCPlusWorkArea(UIWindow * _Nullable window);
FOUNDATION_EXPORT CGFloat LCPlusBarHeight(void);
FOUNDATION_EXPORT UIColor *LCPlusAccentColor(void);
// A handle that should get this touch although it is outside every window, or nil
FOUNDATION_EXPORT UIView * _Nullable LCPlusHandleForTouch(VirtualWindowsHostView *host, CGPoint point) API_AVAILABLE(ios(16.0));

API_AVAILABLE(ios(16.0))
@interface DecoratedAppSceneViewController (LCPlus)
// Called from the patched stock code
- (void)lcPlusWindowDidLoad;
- (void)lcPlusPlaceNewWindowInView:(UIView *)root;
- (void)lcPlusProcessStarted;
- (void)lcPlusSceneWillActivate;
- (BOOL)lcPlusHandleMove:(UIPanGestureRecognizer *)gesture;
- (BOOL)lcPlusHandleResize:(UIPanGestureRecognizer *)gesture;
- (BOOL)lcPlusHandleRestore;
- (BOOL)lcPlusHidesBar;
- (void)lcPlusApplyStockFrame:(CGRect)frame;
- (void)lcPlusApplyInsets:(UIMutableApplicationSceneSettings *)settings;
- (void)lcPlusWillMinimize;
- (void)lcPlusWindowDidClose;
- (void)lcPlusShowStoppedView:(UIView *)stockLabel;
- (void)lcPlusActivate;

// Actions
@property(nonatomic, readonly) NSString *lcPlusContainer, *lcPlusBundle, *lcPlusName;
@property(nonatomic, readonly) BOOL lcPlusIsMinimized, lcPlusIsActive, lcPlusOnTop;
- (void)lcPlusPlaceX:(double)x y:(double)y w:(double)w h:(double)h NS_SWIFT_NAME(lcPlusPlace(x:y:w:h:)); // fractions of the work area
- (void)lcPlusToggleOnTop;
- (void)lcPlusToggleFullScreen;
- (void)lcPlusShow; // from minimized
- (void)lcPlusClose;
- (void)lcPlusRestart;
- (void)lcPlusPickLayout;
@end

API_AVAILABLE(ios(16.0))
@interface LCPlusWindows : NSObject
@property(class, nonatomic, readonly) NSArray<DecoratedAppSceneViewController *> *all; // back to front, including minimized
@property(class, nonatomic, readonly, nullable) DecoratedAppSceneViewController *active;
+ (nullable DecoratedAppSceneViewController *)windowForView:(nullable UIView *)view NS_SWIFT_NAME(window(for:));
+ (void)windowShown:(nullable UIView *)view NS_SWIFT_NAME(windowShown(_:)); // brought back by the stock dock
+ (void)tile;
+ (void)tileWithStyle:(NSInteger)style NS_SWIFT_NAME(tile(style:));
+ (void)showAll;
+ (void)minimizeAll;
+ (void)closeAll;
+ (void)toggleOverview;
+ (void)workAreaChanged;
+ (void)restack;
+ (void)setNeedsAutoTile;

// Workspaces: a list of {bundle, container, x, y, w, h, placed, full, minimized, scale}
+ (NSArray<NSDictionary<NSString *, id> *> *)snapshot NS_SWIFT_NAME(snapshot());
// The next window opened for this container starts at this place
+ (void)enqueuePlacement:(NSDictionary<NSString *, id> *)placement container:(NSString *)container NS_SWIFT_NAME(enqueue(_:container:));
// Moves windows that are already open, minimizes the ones that don't belong, returns the entries that must be launched
+ (NSArray<NSDictionary<NSString *, id> *> *)restore:(NSArray<NSDictionary<NSString *, id> *> *)entries NS_SWIFT_NAME(restore(_:));

// For the settings screens
+ (NSInteger)layoutCount NS_SWIFT_NAME(layoutCount());
+ (NSString *)nameOfLayout:(NSInteger)layout NS_SWIFT_NAME(layoutName(_:));
+ (UIImage *)imageOfLayout:(NSInteger)layout NS_SWIFT_NAME(layoutImage(_:)); // template
- (instancetype)init NS_UNAVAILABLE;
@end

NS_ASSUME_NONNULL_END
