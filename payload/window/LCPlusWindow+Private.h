//
//  LCPlusWindow+Private.h — LiveContainer Plus
//
#import "LCPlusWindow.h"
#import "LCPlusWindowUI.h"

NS_ASSUME_NONNULL_BEGIN

// Declared in the class extension or implementation of the stock window controller
API_AVAILABLE(ios(16.0))
@interface DecoratedAppSceneViewController (LCPlusStock)
@property(nonatomic) NSString *dataUUID;
@property(nonatomic) int pid;
@property(nonatomic) CGRect originalFrame;
@property(nonatomic) UIBarButtonItem *maximizeButton;
- (void)moveWindow:(UIPanGestureRecognizer *)sender;
- (void)maximizeWindow;
- (void)closeWindow;
- (void)updateOriginalFrame;
@end

// Per window state
API_AVAILABLE(ios(16.0))
@interface LCPlusWindowState : NSObject {
@public
    // where the window belongs (see LCPlusSnapEngine.h for normalized frames)
    BOOL hasRest, placed;
    LCPRect norm;
    CGSize size;            // of a floating window, in points
    CGPoint center;         // of a floating window, as a fraction of the work area
    CGSize floatingSize;    // before it was placed, to give back when it is dragged away

    // current gesture
    BOOL dragging, resizing, detachPending;
    CGRect startFrame;
    LCPRect startNorm;
    BOOL startPlaced, startFull;
    CGPoint startFinger, offset, eased;
    LCPMagnet magnetX, magnetY;
    LCPZone blockedZone;
    LCPRect target;
    int targetKind;         // 0 none, 1 cell, 2 full screen
    int edges;
    CFTimeInterval lastLiveUpdate;

    // state shown in menus
    BOOL onTop, locked, closed, restarting, sceneReady, peeking;
    CGFloat opacity, keyboardLift, keyboardHeight;
    int touchToken, keyboardToken;
    NSInteger peekToken;
    NSString *insetsKey;
}
@property(nonatomic, nullable) LCPlusTitleBar *bar;
@property(nonatomic, nullable) LCPlusGrip *grip;
@property(nonatomic, nullable) NSArray<LCPlusEdgeHandle *> *handles;
@property(nonatomic, nullable) CAShapeLayer *corner;
@property(nonatomic, nullable) UIView *splash, *stoppedView;
@end

API_AVAILABLE(ios(16.0))
@interface DecoratedAppSceneViewController (LCPlusPrivate)
- (LCPlusWindowState *)lcPlusState;
- (CGRect)lcPlusRestingFrame;
- (void)lcPlusSetFrame:(CGRect)frame animated:(BOOL)animated velocity:(CGFloat)velocity;
- (void)lcPlusPlace:(LCPRect)norm velocity:(CGFloat)velocity;
- (void)lcPlusRemember;
- (void)lcPlusUpdateChrome;
- (void)lcPlusBakeKeyboardLift;
- (nullable UIImage *)lcPlusIcon;
@end

API_AVAILABLE(ios(16.0))
@interface LCPlusOverview : NSObject
@property(class, nonatomic, readonly) BOOL isActive;
+ (void)enter;
+ (void)leaveSelecting:(nullable DecoratedAppSceneViewController *)window;
@end

NS_ASSUME_NONNULL_END
