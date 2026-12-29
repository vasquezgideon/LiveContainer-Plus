//
//  LCPlusOverview.m — LiveContainer Plus
//  Every window side by side, still running. Tap one to go there, swipe it up to close it.
//
#import "LCPlusWindow+Private.h"
#import "LiveContainerSwiftUI-Swift.h"

API_AVAILABLE(ios(16.0))
@interface LCPlusOverviewCard : UIView
@property(nonatomic) DecoratedAppSceneViewController *window_;
@property(nonatomic) BOOL wasMinimized;
@property(nonatomic) UIView *caption;
@end
@implementation LCPlusOverviewCard
@end

API_AVAILABLE(ios(16.0))
@interface LCPlusOverviewController : NSObject
@property(nonatomic) UIView *cover;
@property(nonatomic) UIVisualEffectView *backdrop;
@property(nonatomic) NSMutableArray<LCPlusOverviewCard *> *cards;
@end

static LCPlusOverviewController *gOverview API_AVAILABLE(ios(16.0));

@implementation LCPlusOverviewController

- (BOOL)open {
    VirtualWindowsHostView *host = MultitaskDockManager.shared.windowHostingView;
    UIWindow *window = host.window;
    NSArray<DecoratedAppSceneViewController *> *windows = LCPlusWindows.all;
    if (!window || !windows.count) return NO;

    _backdrop = [[UIVisualEffectView alloc] initWithEffect:nil];
    _backdrop.frame = host.bounds;
    _backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [host insertSubview:_backdrop atIndex:0];

    // The apps draw below, this takes all touches
    _cover = [[UIView alloc] initWithFrame:window.bounds];
    LCPlusMakeTouchable(_cover);
    _cover.accessibilityViewIsModal = YES;
    [_cover addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapCover)]];
    [window addSubview:_cover];

    _cards = [NSMutableArray array];
    for (DecoratedAppSceneViewController *vc in windows) {
        LCPlusOverviewCard *card = [LCPlusOverviewCard new];
        card.window_ = vc;
        [vc lcPlusBakeKeyboardLift];
        card.wasMinimized = vc.lcPlusIsMinimized;
        [card addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapCard:)]];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panCard:)];
        pan.maximumNumberOfTouches = 1;
        [card addGestureRecognizer:pan];
        card.isAccessibilityElement = YES;
        card.accessibilityLabel = vc.lcPlusName;
        card.accessibilityTraits = UIAccessibilityTraitButton;
        card.caption = [self captionFor:vc];
        [_cover addSubview:card];
        [_cover addSubview:card.caption];
        [_cards addObject:card];
        if (card.wasMinimized) {
            [vc.view.layer removeAllAnimations];
            vc.view.hidden = NO;
            vc.view.alpha = 0;
        }
    }
    for (LCPlusOverviewCard *card in _cards) card.caption.alpha = 0;
    [self layoutAnimated:YES];
    return YES;
}

- (UIView *)captionFor:(DecoratedAppSceneViewController *)vc {
    UIImageView *icon = [[UIImageView alloc] initWithImage:vc.lcPlusIcon];
    icon.layer.cornerRadius = 5;
    icon.layer.cornerCurve = kCACornerCurveContinuous;
    icon.clipsToBounds = YES;
    icon.hidden = icon.image == nil;
    [icon.widthAnchor constraintEqualToConstant:22].active = YES;
    [icon.heightAnchor constraintEqualToConstant:22].active = YES;
    UILabel *name = [UILabel new];
    name.text = vc.lcPlusName;
    name.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    name.textColor = UIColor.whiteColor;
    name.layer.shadowOpacity = 0.6;
    name.layer.shadowRadius = 3;
    name.layer.shadowOffset = CGSizeZero;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, name]];
    row.spacing = 7;
    row.alignment = UIStackViewAlignmentCenter;
    row.userInteractionEnabled = NO;
    return row;
}

- (void)layoutAnimated:(BOOL)animated {
    UIWindow *window = _cover.window;
    NSInteger n = _cards.count;
    if (!window || !n) return;
    CGRect area = CGRectInset(UIEdgeInsetsInsetRect(window.bounds, window.safeAreaInsets), 16, 16);
    LCPRect storage[LCP_MAX_CELLS], *cells = storage; // blocks can't capture arrays; both blocks run before this returns
    LCPTile(LCPlusRect(area), (int)MIN(n, LCP_MAX_CELLS), LCPTileAuto, 0.5, cells);
    void (^apply)(void) = ^{
        self->_backdrop.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
        [self->_cards enumerateObjectsUsingBlock:^(LCPlusOverviewCard *card, NSUInteger i, BOOL *stop) {
            if (i >= LCP_MAX_CELLS) return;
            CGRect cell = LCPlusCGRect(LCPDenormalize(LCPlusRect(area), cells[i], 18));
            cell.size.height -= 30; // caption
            UIView *v = card.window_.view;
            CGSize size = v.bounds.size;
            CGFloat s = MIN(1, MIN(cell.size.width / size.width, cell.size.height / size.height));
            CGPoint middle = CGPointMake(CGRectGetMidX(cell), CGRectGetMidY(cell));
            v.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(s, s), CGAffineTransformMakeTranslation(middle.x - v.center.x, middle.y - v.center.y));
            v.alpha = 1;
            card.transform = CGAffineTransformIdentity;
            card.frame = CGRectMake(middle.x - size.width * s / 2, middle.y - size.height * s / 2, size.width * s, size.height * s);
            CGSize text = [card.caption systemLayoutSizeFittingSize:CGSizeMake(cell.size.width, 24)];
            card.caption.bounds = CGRectMake(0, 0, MIN(text.width, cell.size.width), 24);
            card.caption.center = CGPointMake(middle.x, CGRectGetMaxY(card.frame) + 18);
            card.caption.alpha = 1;
        }];
    };
    if (animated) LCPlusAnimate(0, apply, nil);
    else apply();
}

- (void)tapCover { [LCPlusOverview leaveSelecting:nil]; }

- (void)tapCard:(UITapGestureRecognizer *)g {
    [LCPlusFeedback prepare];
    [LCPlusFeedback tick];
    [LCPlusOverview leaveSelecting:((LCPlusOverviewCard *)g.view).window_];
}

- (void)panCard:(UIPanGestureRecognizer *)g {
    LCPlusOverviewCard *card = (LCPlusOverviewCard *)g.view;
    CGFloat y = MIN(0, [g translationInView:_cover].y), v = [g velocityInView:_cover].y;
    UIView *window = card.window_.view;
    if (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged) {
        CGFloat before = card.transform.ty;
        card.transform = CGAffineTransformMakeTranslation(0, y);
        window.transform = CGAffineTransformConcat(window.transform, CGAffineTransformMakeTranslation(0, y - before));
        window.alpha = card.caption.alpha = MAX(0.2, 1 + y / 320);
        return;
    }
    if (g.state == UIGestureRecognizerStateEnded && (y < -130 || v < -900)) {
        [_cards removeObject:card];
        [UIView animateWithDuration:0.22 animations:^{
            window.transform = CGAffineTransformConcat(window.transform, CGAffineTransformMakeTranslation(0, -420));
            window.alpha = card.caption.alpha = 0;
        } completion:^(BOOL finished) {
            [card.caption removeFromSuperview];
            [card removeFromSuperview];
            [card.window_ lcPlusClose];
        }];
        if (_cards.count) [self layoutAnimated:YES];
        else [LCPlusOverview leaveSelecting:nil];
        return;
    }
    [self layoutAnimated:YES];
}

- (void)closeSelecting:(DecoratedAppSceneViewController *)selected {
    NSArray<LCPlusOverviewCard *> *cards = _cards;
    UIVisualEffectView *backdrop = _backdrop;
    UIView *cover = _cover;
    [cover removeFromSuperview];
    [selected lcPlusActivate];
    LCPlusAnimate(0, ^{
        backdrop.effect = nil;
        for (LCPlusOverviewCard *card in cards) {
            UIView *v = card.window_.view;
            v.transform = CGAffineTransformIdentity;
            if (card.wasMinimized && card.window_ != selected) v.alpha = 0;
        }
    }, ^{
        [backdrop removeFromSuperview];
        for (LCPlusOverviewCard *card in cards) {
            if (card.wasMinimized && card.window_ != selected && !LCPlusOverview.isActive) card.window_.view.hidden = YES;
        }
        [MultitaskDockManager.shared lcPlusWindowsChanged];
    });
}
@end

@implementation LCPlusOverview
+ (BOOL)isActive { return gOverview != nil; }

+ (void)enter {
    if (gOverview) return;
    LCPlusOverviewController *controller = [LCPlusOverviewController new];
    gOverview = controller;
    if (![controller open]) gOverview = nil;
}

+ (void)leaveSelecting:(DecoratedAppSceneViewController *)window {
    LCPlusOverviewController *controller = gOverview;
    gOverview = nil;
    [controller closeSelecting:window];
}
@end
