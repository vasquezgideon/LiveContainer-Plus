//
//  LCPlusWindowUI.h — LiveContainer Plus
//  The visible parts of multitasking: title bar, handles, snap preview, guides, snap bar and layout picker.
//
#import "LCPlusConfig.h"

NS_ASSUME_NONNULL_BEGIN

// Transparent views above an app only receive touches when the render server treats them as opaque
void LCPlusMakeTouchable(UIView *view);

API_AVAILABLE(ios(16.0))
@protocol LCPlusTitleBarDelegate <NSObject>
- (void)titleBarClose;
- (void)titleBarZoom;
- (void)titleBarMinimize;
- (UIMenu *)titleBarMenu;
- (UIMenu *)titleBarZoomMenu;
@end

API_AVAILABLE(ios(16.0))
@interface LCPlusTitleBar : UIView
@property(nonatomic, weak) id<LCPlusTitleBarDelegate> delegate;
@property(nonatomic) BOOL active, zoomed;
- (instancetype)initWithTitle:(NSString *)title icon:(nullable UIImage *)icon;
- (void)reload; // after a settings change
@end

// Invisible strip or corner that resizes a window
@interface LCPlusEdgeHandle : UIView
@property(nonatomic) int edges;
@end

// Small pill at the top of a window without a bar
@interface LCPlusGrip : UIView
- (void)wake;
@end

@interface LCPlusFeedback : NSObject
+ (void)prepare;
+ (void)tick;   // an edge caught a line
+ (void)thump;  // a drop target changed
@end

// Everything drawn while a window is dragged. Never takes touches.
API_AVAILABLE(ios(16.0))
@interface LCPlusDragUI : NSObject
+ (instancetype)shared;
- (void)showTarget:(CGRect)frame inView:(UIView *)host below:(UIView *)window;
- (void)hideTarget;
- (void)showGuideX:(nullable NSNumber *)x y:(nullable NSNumber *)y inView:(UIView *)host span:(CGRect)span;
- (void)showReadout:(NSString *)text at:(CGPoint)center inView:(UIView *)host;
- (void)endDrag;
@end

// One layout as a small picture of its cells
@interface LCPlusLayoutThumb : UIView
@property(nonatomic) NSInteger layout;
@property(nonatomic) NSInteger highlighted; // -1 = none
@property(nonatomic) BOOL raised;
- (instancetype)initWithLayout:(NSInteger)layout area:(CGRect)area;
- (NSInteger)cellAtPoint:(CGPoint)point nearest:(BOOL)nearest;
- (LCPRect)normForCell:(NSInteger)cell;
@end

// Slides in from the top while a window is dragged; drop on a cell to place the window there
API_AVAILABLE(ios(16.0))
@interface LCPlusSnapBar : UIView
+ (instancetype)shared;
- (void)beginInWindow:(UIWindow *)window area:(CGRect)area finger:(CGPoint)finger;
// YES when the finger is over a cell
- (BOOL)updateWithFinger:(CGPoint)finger norm:(LCPRect *)norm;
- (void)end;
@end

// The same layouts, larger and tappable
API_AVAILABLE(ios(16.0))
@interface LCPlusLayoutPicker : UIView
+ (void)showInWindow:(UIWindow *)window area:(CGRect)area title:(NSString *)title pick:(void (^)(LCPRect norm))pick;
@end

NS_ASSUME_NONNULL_END
