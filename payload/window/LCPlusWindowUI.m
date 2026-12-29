//
//  LCPlusWindowUI.m — LiveContainer Plus
//
#import "LCPlusWindowUI.h"

void LCPlusMakeTouchable(UIView *view) {
    view.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.012];
    @try {
        [view.layer setValue:@YES forKey:@"hitTestsAsOpaque"];
    } @catch (NSException *e) {} // older systems don't have it; the faint fill does the job there
}

static NSInteger layoutCells(NSInteger layout, CGRect area, LCPRect *cells) {
    const LCPlusConfig *cfg = LCPlusGetConfig();
    int cols = cfg->snap.cols ?: 3, rows = cfg->snap.rows ?: 2;
    return LCPLayoutCells((LCPLayout)layout, LCPlusRect(area), cols, rows, cells);
}

#pragma mark - Title bar

// Builds its menu at the moment it opens, so check marks and titles are always current
@interface LCPlusMenuButton : UIButton
@property(nonatomic, copy) UIMenu *(^provider)(void);
@end
@implementation LCPlusMenuButton
- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configurationForMenuAtLocation:(CGPoint)location {
    UIMenu *menu = self.provider ? self.provider() : nil;
    if (menu) self.menu = menu;
    return [super contextMenuInteraction:interaction configurationForMenuAtLocation:location];
}
@end

@implementation LCPlusTitleBar {
    UIVisualEffectView *_background;
    LCPlusMenuButton *_menuButton;
    UILabel *_label;
    LCPlusMenuButton *_close, *_zoom, *_minimize;
    UIImage *_icon;
}

- (instancetype)initWithTitle:(NSString *)title icon:(UIImage *)icon {
    self = [super initWithFrame:CGRectMake(0, 0, 320, LCPlusBarHeight())];
    _icon = icon;
    _active = YES;
    _background = [UIVisualEffectView new];
    _background.userInteractionEnabled = NO;
    [self addSubview:_background];

    _label = [UILabel new];
    _label.text = title;
    _label.lineBreakMode = NSLineBreakByTruncatingTail;
    _label.isAccessibilityElement = NO;
    [self addSubview:_label];

    __weak typeof(self) weakSelf = self;
    UIMenu *placeholder = [UIMenu menuWithChildren:@[[UIAction actionWithHandler:^(UIAction *action) {}]]];
    _menuButton = [LCPlusMenuButton buttonWithType:UIButtonTypeCustom];
    _menuButton.showsMenuAsPrimaryAction = YES;
    _menuButton.accessibilityLabel = title;
    _menuButton.menu = placeholder;
    _menuButton.provider = ^UIMenu *{ return [weakSelf.delegate titleBarMenu]; };
    [self addSubview:_menuButton];

    _close = [self buttonNamed:@"Close" action:@selector(tapClose)];
    _zoom = [self buttonNamed:@"Full screen" action:@selector(tapZoom)];
    _minimize = [self buttonNamed:@"Minimize" action:@selector(tapMinimize)];
    // Tap = full screen, hold = layouts
    _zoom.menu = placeholder;
    _zoom.provider = ^UIMenu *{ return [weakSelf.delegate titleBarZoomMenu]; };
    [self reload];
    return self;
}

- (LCPlusMenuButton *)buttonNamed:(NSString *)name action:(SEL)action {
    LCPlusMenuButton *b = [LCPlusMenuButton buttonWithType:UIButtonTypeSystem];
    b.accessibilityLabel = name;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:b];
    return b;
}

- (void)tapClose { [self.delegate titleBarClose]; }
- (void)tapZoom { [self.delegate titleBarZoom]; }
- (void)tapMinimize { [self.delegate titleBarMinimize]; }

- (void)setActive:(BOOL)active {
    if (_active == active) return;
    _active = active;
    [self updateButtons];
}

- (void)setZoomed:(BOOL)zoomed {
    if (_zoomed == zoomed) return;
    _zoomed = zoomed;
    [self updateButtons];
}

- (void)reload {
    const LCPlusConfig *cfg = LCPlusGetConfig();
    _background.effect = LCPlusMakeEffect(cfg->material);
    _background.backgroundColor = cfg->material == LCPlusMaterialSolid ? UIColor.secondarySystemBackgroundColor : nil;
    UIImageSymbolConfiguration *size = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold];
    if (cfg->barIcon && _icon) {
        [_menuButton setImage:[_icon imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] forState:UIControlStateNormal];
        _menuButton.imageView.contentMode = UIViewContentModeScaleAspectFit;
        _menuButton.imageView.layer.cornerCurve = kCACornerCurveContinuous;
        _menuButton.imageView.clipsToBounds = YES;
        _menuButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentFill;
        _menuButton.contentVerticalAlignment = UIControlContentVerticalAlignmentFill;
    } else {
        [_menuButton setImage:[UIImage systemImageNamed:@"ellipsis" withConfiguration:size] forState:UIControlStateNormal];
        _menuButton.tintColor = UIColor.secondaryLabelColor;
        _menuButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
        _menuButton.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    }
    [self updateButtons];
    [self setNeedsLayout];
}

- (void)updateButtons {
    const LCPlusConfig *cfg = LCPlusGetConfig();
    _label.textColor = _active ? UIColor.labelColor : UIColor.secondaryLabelColor;
    _label.font = [UIFont systemFontOfSize:MIN(15, cfg->barHeight * 0.38) weight:UIFontWeightSemibold];
    NSArray<UIButton *> *buttons = @[_close, _zoom, _minimize];
    NSArray<NSString *> *symbols;
    CGFloat points = 11;
    if (cfg->buttonStyle == LCPlusButtonSymbols) {
        symbols = @[@"xmark.circle.fill", _zoomed ? @"arrow.down.right.and.arrow.up.left.circle.fill" : @"arrow.up.left.and.arrow.down.right.circle.fill", @"minus.circle.fill"];
        points = MIN(20, cfg->barHeight * 0.52);
    } else if (cfg->buttonStyle == LCPlusButtonDots) {
        symbols = @[@"circle.fill", @"circle.fill", @"circle.fill"];
        points = 13;
    } else {
        symbols = @[@"xmark", _zoomed ? @"arrow.down.right.and.arrow.up.left" : @"arrow.up.left.and.arrow.down.right", @"minus"];
        points = 13;
    }
    NSArray<UIColor *> *colors = @[UIColor.systemRedColor, UIColor.systemGreenColor, UIColor.systemYellowColor];
    [buttons enumerateObjectsUsingBlock:^(UIButton *b, NSUInteger i, BOOL *stop) {
        UIColor *color = cfg->buttonStyle == LCPlusButtonPlain ? UIColor.labelColor : colors[i];
        if (!self.active) color = cfg->buttonStyle == LCPlusButtonPlain ? UIColor.tertiaryLabelColor : UIColor.systemGray3Color;
        UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:points weight:UIImageSymbolWeightSemibold];
        [b setImage:[UIImage systemImageNamed:symbols[i] withConfiguration:config] forState:UIControlStateNormal];
        b.tintColor = color;
    }];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    const LCPlusConfig *cfg = LCPlusGetConfig();
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    _background.frame = self.bounds;
    BOOL left = cfg->buttonsLeft || cfg->bottomBar; // the resize corner is at the bottom right
    CGFloat step = MIN(34, MAX(26, h * 0.86));
    NSArray<UIButton *> *buttons = @[_close, _zoom, _minimize];
    // Narrow windows keep close and zoom, then only close
    NSInteger visible = w < 110 ? 1 : (w < 150 ? 2 : 3);
    for (NSInteger i = 0; i < 3; i++) {
        buttons[i].hidden = i >= visible;
        CGFloat x = left ? 5 + step * i : w - 5 - step * (i + 1);
        buttons[i].frame = CGRectMake(x, 0, step, h);
    }
    CGFloat side = cfg->barIcon && _icon ? MIN(24, h - 10) : 26;
    CGFloat pad = 9;
    CGFloat menuX = left ? w - pad - side : pad;
    BOOL roomForMenu = w >= 5 + step * visible + side + pad + 4;
    _menuButton.hidden = !roomForMenu;
    _menuButton.frame = CGRectMake(menuX, (h - side) / 2, side, side);
    _menuButton.imageView.layer.cornerRadius = side * 0.225;
    CGFloat labelLeft = left ? 5 + step * visible + 8 : (roomForMenu ? CGRectGetMaxX(_menuButton.frame) + 8 : pad);
    CGFloat labelRight = left ? (roomForMenu ? menuX - 8 : w - pad) : w - 5 - step * visible - 6;
    _label.hidden = labelRight - labelLeft < 26;
    _label.textAlignment = left ? NSTextAlignmentRight : NSTextAlignmentLeft;
    _label.frame = CGRectMake(labelLeft, 0, MAX(0, labelRight - labelLeft), h);
}

// Small buttons, finger-sized targets
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha < 0.01 || !self.userInteractionEnabled || ![self pointInside:point withEvent:event]) return nil;
    if (!_menuButton.hidden && CGRectContainsPoint(CGRectInset(_menuButton.frame, -8, -10), point)) return _menuButton;
    for (UIButton *b in @[_close, _zoom, _minimize]) {
        if (!b.hidden && CGRectContainsPoint(b.frame, point)) return b;
    }
    return self;
}
@end

#pragma mark - Handles

@implementation LCPlusEdgeHandle
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    LCPlusMakeTouchable(self);
    return self;
}
@end

@implementation LCPlusGrip {
    UIView *_pill;
    NSInteger _token;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    LCPlusMakeTouchable(self);
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Window handle";
    _pill = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 38, 5)];
    _pill.userInteractionEnabled = NO;
    _pill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.85];
    _pill.layer.cornerRadius = 2.5;
    _pill.layer.shadowColor = UIColor.blackColor.CGColor;
    _pill.layer.shadowOpacity = 0.55;
    _pill.layer.shadowRadius = 2;
    _pill.layer.shadowOffset = CGSizeZero;
    [self addSubview:_pill];
    [self wake];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _pill.center = CGPointMake(self.bounds.size.width / 2, 7);
}

- (void)wake {
    LCPlusGripStyle style = LCPlusGetConfig()->gripStyle;
    NSInteger token = ++_token;
    [UIView animateWithDuration:0.15 animations:^{ self->_pill.alpha = style == LCPlusGripInvisible ? 0 : 1; }];
    if (style != LCPlusGripSubtle) return;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        LCPlusGrip *s = weakSelf;
        if (!s || s->_token != token) return;
        [UIView animateWithDuration:0.5 animations:^{ s->_pill.alpha = 0.22; }];
    });
}
@end

@implementation LCPlusFeedback
static UISelectionFeedbackGenerator *gTick;
static UIImpactFeedbackGenerator *gThump;
+ (void)prepare {
    if (!LCPlusGetConfig()->haptics) return;
    if (!gTick) {
        gTick = [UISelectionFeedbackGenerator new];
        gThump = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleRigid];
    }
    [gTick prepare];
    [gThump prepare];
}
+ (void)tick {
    if (LCPlusGetConfig()->haptics) { [gTick selectionChanged]; [gTick prepare]; }
}
+ (void)thump {
    if (LCPlusGetConfig()->haptics) { [gThump impactOccurredWithIntensity:0.75]; [gThump prepare]; }
}
@end

#pragma mark - Drag UI

@implementation LCPlusDragUI {
    UIVisualEffectView *_target;
    UIView *_tint;
    UIView *_guideX, *_guideY;
    UILabel *_readout;
    BOOL _targetVisible;
}

+ (instancetype)shared {
    static LCPlusDragUI *ui;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ ui = [LCPlusDragUI new]; });
    return ui;
}

- (instancetype)init {
    self = [super init];
    _target = [[UIVisualEffectView alloc] initWithEffect:nil];
    _target.userInteractionEnabled = NO;
    _target.clipsToBounds = YES;
    _target.layer.cornerCurve = kCACornerCurveContinuous;
    _tint = [UIView new];
    _tint.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_target.contentView addSubview:_tint];
    _guideX = [self guide];
    _guideY = [self guide];
    _readout = [UILabel new];
    _readout.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold];
    _readout.textColor = UIColor.whiteColor;
    _readout.textAlignment = NSTextAlignmentCenter;
    _readout.backgroundColor = [UIColor colorWithWhite:0 alpha:0.62];
    _readout.layer.cornerRadius = 13;
    _readout.layer.masksToBounds = YES;
    return self;
}

- (UIView *)guide {
    UIView *g = [UIView new];
    g.userInteractionEnabled = NO;
    g.layer.cornerRadius = 1;
    g.layer.shadowOpacity = 0.9;
    g.layer.shadowRadius = 4;
    g.layer.shadowOffset = CGSizeZero;
    return g;
}

- (void)showTarget:(CGRect)frame inView:(UIView *)host below:(UIView *)window {
    UIColor *accent = LCPlusAccentColor();
    if (!_targetVisible) {
        _targetVisible = YES;
        [_target.layer removeAllAnimations];
        _target.effect = LCPlusMakeEffect(LCPlusMaterialGlass);
        _target.frame = CGRectInset(window.frame, 10, 10); // grows out of the window
        _target.alpha = 0;
    }
    _tint.frame = _target.bounds;
    _tint.backgroundColor = [accent colorWithAlphaComponent:0.22];
    _target.layer.borderColor = [accent colorWithAlphaComponent:0.9].CGColor;
    _target.layer.borderWidth = 2;
    _target.layer.cornerRadius = MAX(8, LCPlusGetConfig()->radius);
    [host insertSubview:_target belowSubview:window];
    [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_target.frame = CGRectInset(frame, 3, 3);
        self->_target.alpha = 1;
    } completion:nil];
}

- (void)hideTarget {
    if (!_targetVisible) return;
    _targetVisible = NO;
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_target.alpha = 0;
    } completion:^(BOOL finished) {
        if (!self->_targetVisible) [self->_target removeFromSuperview];
    }];
}

- (void)showGuideX:(NSNumber *)x y:(NSNumber *)y inView:(UIView *)host span:(CGRect)span {
    if (!LCPlusGetConfig()->guides) x = y = nil;
    UIColor *accent = LCPlusAccentColor();
    CGRect all = CGRectInset(span, -14, -14);
    void (^set)(UIView *, NSNumber *, CGRect) = ^(UIView *guide, NSNumber *value, CGRect frame) {
        if (!value) {
            [guide removeFromSuperview];
            return;
        }
        guide.backgroundColor = accent;
        guide.layer.shadowColor = accent.CGColor;
        guide.frame = frame;
        if (guide.superview != host) [host addSubview:guide];
        else [host bringSubviewToFront:guide];
    };
    set(_guideX, x, CGRectMake(x.doubleValue - 1, all.origin.y, 2, all.size.height));
    set(_guideY, y, CGRectMake(all.origin.x, y.doubleValue - 1, all.size.width, 2));
}

- (void)showReadout:(NSString *)text at:(CGPoint)center inView:(UIView *)host {
    if (!LCPlusGetConfig()->readout) return;
    _readout.text = text;
    CGSize s = [_readout sizeThatFits:CGSizeMake(300, 30)];
    _readout.bounds = CGRectMake(0, 0, s.width + 22, 26);
    _readout.center = center;
    if (_readout.superview != host) [host addSubview:_readout];
    else [host bringSubviewToFront:_readout];
}

- (void)endDrag {
    [self hideTarget];
    [_guideX removeFromSuperview];
    [_guideY removeFromSuperview];
    [_readout removeFromSuperview];
}
@end

#pragma mark - Layout thumbnail

@implementation LCPlusLayoutThumb {
    UIView *_card;
    NSMutableArray<UIView *> *_cells;
    LCPRect _norms[LCP_MAX_CELLS];
    NSInteger _count;
}

- (instancetype)initWithLayout:(NSInteger)layout area:(CGRect)area {
    self = [super initWithFrame:CGRectZero];
    _layout = layout;
    _highlighted = -1;
    _cells = [NSMutableArray array];
    _count = layoutCells(layout, area, _norms);
    _card = [UIView new];
    _card.userInteractionEnabled = NO;
    _card.backgroundColor = UIColor.secondarySystemBackgroundColor;
    _card.layer.cornerRadius = 8;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.layer.shadowOpacity = 0.3;
    _card.layer.shadowRadius = 8;
    _card.layer.shadowOffset = CGSizeMake(0, 3);
    _card.alpha = 0;
    [self addSubview:_card];
    for (NSInteger i = 0; i < _count; i++) {
        UIView *c = [UIView new];
        c.userInteractionEnabled = NO;
        c.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:c];
        [_cells addObject:c];
    }
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = @(LCPLayoutName((LCPLayout)layout));
    [self paint];
    return self;
}

- (void)paint {
    [_cells enumerateObjectsUsingBlock:^(UIView *c, NSUInteger i, BOOL *stop) {
        c.backgroundColor = (NSInteger)i == self->_highlighted ? LCPlusAccentColor() : [UIColor.labelColor colorWithAlphaComponent:0.2];
    }];
}

// Grows downwards out of the bar, so even the cells of a 4 × 4 grid are big enough for a finger
- (void)setRaised:(BOOL)raised {
    _raised = raised;
    const CGFloat s = 1.6;
    self.layer.zPosition = raised ? 1 : 0;
    _card.alpha = raised ? 1 : 0;
    self.transform = raised ? CGAffineTransformConcat(CGAffineTransformMakeScale(s, s), CGAffineTransformMakeTranslation(0, self.bounds.size.height * (s - 1) / 2))
                            : CGAffineTransformIdentity;
}

- (void)setHighlighted:(NSInteger)highlighted {
    if (_highlighted == highlighted) return;
    _highlighted = highlighted;
    [self paint];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat gap = _count > 9 ? 1.5 : 2.5;
    _card.frame = CGRectInset(self.bounds, -5, -5);
    [_cells enumerateObjectsUsingBlock:^(UIView *c, NSUInteger i, BOOL *stop) {
        c.frame = LCPlusCGRect(LCPDenormalize(LCPlusRect(CGRectInset(self.bounds, -gap, -gap)), self->_norms[i], gap));
        c.layer.cornerRadius = self->_count > 9 ? 2 : 4;
    }];
}

- (NSInteger)cellAtPoint:(CGPoint)p nearest:(BOOL)nearest {
    NSInteger best = -1;
    CGFloat bestDistance = CGFLOAT_MAX;
    for (NSInteger i = 0; i < _count; i++) {
        CGRect f = _cells[i].frame;
        CGFloat dx = MAX(0, MAX(CGRectGetMinX(f) - p.x, p.x - CGRectGetMaxX(f)));
        CGFloat dy = MAX(0, MAX(CGRectGetMinY(f) - p.y, p.y - CGRectGetMaxY(f)));
        CGFloat d = hypot(dx, dy);
        if (d < bestDistance) { bestDistance = d; best = i; }
    }
    return (nearest || bestDistance < 1) ? best : -1;
}

- (LCPRect)normForCell:(NSInteger)cell {
    return cell >= 0 && cell < _count ? _norms[cell] : LCPRectMake(0, 0, 1, 1);
}
@end

static NSArray<NSNumber *> *enabledLayouts(void) {
    const LCPlusConfig *cfg = LCPlusGetConfig();
    NSMutableArray *out = [NSMutableArray array];
    for (NSInteger i = 0; i < LCPLayoutCount; i++) {
        if (cfg->layouts & (1u << i)) [out addObject:@(i)];
    }
    return out.count ? out : @[@(LCPLayoutColumns2), @(LCPLayoutRows2), @(LCPLayoutQuarters)];
}

#pragma mark - Snap bar

@implementation LCPlusSnapBar {
    UIVisualEffectView *_panel;
    UIView *_row; // on top of the panel and not clipped by it
    UIView *_pill;
    NSArray<LCPlusLayoutThumb *> *_thumbs;
    CGRect _area;
    BOOL _open, _armed, _running;
    LCPlusLayoutThumb *_hot;
}

+ (instancetype)shared {
    static LCPlusSnapBar *bar;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ bar = [[LCPlusSnapBar alloc] initWithFrame:CGRectZero]; });
    return bar;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    self.userInteractionEnabled = NO;
    _panel = [[UIVisualEffectView alloc] initWithEffect:nil];
    _panel.clipsToBounds = YES;
    _panel.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_panel];
    _row = [UIView new];
    [self addSubview:_row];
    _pill = [UIView new];
    _pill.layer.cornerRadius = 2.5;
    [_row addSubview:_pill];
    return self;
}

- (CGFloat)regionBottom { return MAX(CGRectGetMinY(_area), self.safeAreaInsets.top) + (_open ? 152 : 112); }

- (void)beginInWindow:(UIWindow *)window area:(CGRect)area finger:(CGPoint)finger {
    [self end];
    if (!LCPlusGetConfig()->snapBar || !window) return;
    _running = YES;
    _area = area;
    self.frame = window.bounds;
    self.alpha = 1;
    [window addSubview:self];
    // Rows of a tall phone or columns of a wide iPad: the thumbnails have the shape of the screen
    NSArray<NSNumber *> *layouts = enabledLayouts();
    CGFloat width = MIN(area.size.width - 20, 560), gap = 9, pad = 11;
    CGFloat aspect = MAX(0.62, MIN(1.5, area.size.width / area.size.height));
    CGFloat h = 64, w = h * aspect;
    NSInteger fit = MAX(1, (NSInteger)((width - 2 * pad + gap) / (w + gap)));
    if ((NSInteger)layouts.count > fit) {
        w = MAX(30, (width - 2 * pad + gap) / layouts.count - gap); // squeeze first, drop only what is left
        fit = MAX(1, (NSInteger)((width - 2 * pad + gap) / (w + gap)));
        layouts = [layouts subarrayWithRange:NSMakeRange(0, MIN(layouts.count, (NSUInteger)fit))];
    }
    for (UIView *t in _thumbs) [t removeFromSuperview];
    NSMutableArray *thumbs = [NSMutableArray array];
    CGFloat x = pad;
    for (NSNumber *l in layouts) {
        LCPlusLayoutThumb *t = [[LCPlusLayoutThumb alloc] initWithLayout:l.integerValue area:area];
        t.frame = CGRectMake(x, pad, w, h);
        [_row addSubview:t];
        [thumbs addObject:t];
        x += w + gap;
    }
    _thumbs = thumbs;
    CGFloat total = x - gap + pad;
    _panel.effect = LCPlusMakeEffect(LCPlusMaterialGlass);
    _panel.layer.cornerRadius = 20;
    _panel.bounds = _row.bounds = CGRectMake(0, 0, total, h + 2 * pad);
    _pill.backgroundColor = [UIColor.labelColor colorWithAlphaComponent:0.45];
    _pill.frame = CGRectMake(total / 2 - 18, h + 2 * pad - 9, 36, 5);
    _open = NO;
    // A drag that starts up here is usually just a move; the bar waits until the finger has left the area once
    _armed = finger.y > self.regionBottom + 10;
    [self positionOpen:NO];
    _panel.alpha = _row.alpha = 0;
}

- (void)positionOpen:(BOOL)open {
    CGFloat h = _panel.bounds.size.height, top = MAX(CGRectGetMinY(_area), self.safeAreaInsets.top);
    _panel.center = _row.center = CGPointMake(CGRectGetMidX(_area), open ? top + 10 + h / 2 : top - h / 2 + 16);
    for (UIView *t in _thumbs) t.alpha = open ? 1 : 0;
    _pill.alpha = open ? 0 : 1;
}

- (BOOL)updateWithFinger:(CGPoint)finger norm:(LCPRect *)norm {
    if (!_running) return NO;
    if (!_armed) {
        if (finger.y > self.regionBottom + 10) _armed = YES;
        else return NO;
    }
    BOOL open = finger.y < self.regionBottom && finger.y > CGRectGetMinY(_area) + 8;
    if (open != _open || _panel.alpha == 0) {
        _open = open;
        [UIView animateWithDuration:0.36 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0
                            options:UIViewAnimationOptionBeginFromCurrentState animations:^{
            self->_panel.alpha = self->_row.alpha = 1;
            [self positionOpen:open];
        } completion:nil];
    }
    LCPlusLayoutThumb *hot = nil;
    NSInteger cell = -1;
    if (open) {
        CGPoint p = [self convertPoint:finger toView:_row];
        CGRect reach = CGRectInset(_row.bounds, -8, -8);
        reach.size.height += 48; // the raised thumbnail hangs out of the bar
        if (CGRectContainsPoint(reach, p)) {
            CGFloat best = CGFLOAT_MAX;
            for (LCPlusLayoutThumb *t in _thumbs) {
                CGFloat d = fabs(t.center.x - p.x) - (t == _hot ? 14 : 0); // stay with the current one a little longer
                if (d < best) { best = d; hot = t; }
            }
            cell = [hot cellAtPoint:[_row convertPoint:p toView:hot] nearest:YES];
        }
    }
    if (hot != _hot) {
        _hot.highlighted = -1;
        LCPlusLayoutThumb *previous = _hot;
        _hot = hot;
        [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
            previous.raised = NO;
            hot.raised = YES;
        } completion:nil];
    }
    hot.highlighted = cell;
    if (cell < 0) return NO;
    if (norm) *norm = [hot normForCell:cell];
    return YES;
}

- (void)end {
    if (!_running) return;
    _running = NO;
    _hot.highlighted = -1;
    _hot.raised = NO;
    _hot = nil;
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        [self positionOpen:NO];
        self->_panel.alpha = self->_row.alpha = 0;
    } completion:^(BOOL finished) {
        if (!self->_running) [self removeFromSuperview];
    }];
}
@end

#pragma mark - Layout picker

@implementation LCPlusLayoutPicker {
    UIVisualEffectView *_panel;
    NSArray<LCPlusLayoutThumb *> *_thumbs;
    void (^_pick)(LCPRect);
}

+ (void)showInWindow:(UIWindow *)window area:(CGRect)area title:(NSString *)title pick:(void (^)(LCPRect))pick {
    if (!window) return;
    LCPlusLayoutPicker *p = [[LCPlusLayoutPicker alloc] initWithFrame:window.bounds];
    p.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    p->_pick = [pick copy];
    [p buildWithArea:area title:title];
    [window addSubview:p];
    p.alpha = 0;
    p->_panel.transform = CGAffineTransformMakeScale(0.92, 0.92);
    LCPlusAnimate(0, ^{
        p.alpha = 1;
        p->_panel.transform = CGAffineTransformIdentity;
    }, nil);
}

- (void)buildWithArea:(CGRect)area title:(NSString *)title {
    self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    self.accessibilityViewIsModal = YES;
    _panel = [[UIVisualEffectView alloc] initWithEffect:LCPlusMakeEffect(LCPlusMaterialGlass)];
    _panel.clipsToBounds = YES;
    _panel.layer.cornerRadius = 28;
    _panel.layer.cornerCurve = kCACornerCurveContinuous;
    _panel.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin
        | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [self addSubview:_panel];

    UILabel *label = [UILabel new];
    label.text = title;
    label.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    label.textAlignment = NSTextAlignmentCenter;
    [_panel.contentView addSubview:label];

    CGFloat pad = 18, gap = 14, columns = area.size.width > area.size.height ? 6 : 4;
    CGFloat width = MIN(area.size.width - 32, columns * 96);
    CGFloat w = floor((width - 2 * pad - (columns - 1) * gap) / columns);
    CGFloat h = floor(w / MAX(0.62, MIN(1.5, area.size.width / area.size.height)));
    label.frame = CGRectMake(pad, 14, width - 2 * pad, 24);
    NSMutableArray *thumbs = [NSMutableArray array];
    for (NSInteger i = 0; i < LCPLayoutCount; i++) {
        LCPlusLayoutThumb *t = [[LCPlusLayoutThumb alloc] initWithLayout:i area:area];
        t.frame = CGRectMake(pad + (i % (NSInteger)columns) * (w + gap), 50 + (i / (NSInteger)columns) * (h + gap), w, h);
        [_panel.contentView addSubview:t];
        [thumbs addObject:t];
    }
    _thumbs = thumbs;
    CGFloat rows = ceil(LCPLayoutCount / columns);
    _panel.bounds = CGRectMake(0, 0, width, 50 + rows * (h + gap) - gap + pad);
    _panel.center = CGPointMake(CGRectGetMidX(area), CGRectGetMidY(area));

    // One recognizer for tap and slide: the cell under the finger lights up, lifting it picks
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(press:)];
    press.minimumPressDuration = 0;
    press.allowableMovement = CGFLOAT_MAX;
    [self addGestureRecognizer:press];
}

- (void)press:(UILongPressGestureRecognizer *)g {
    CGPoint p = [g locationInView:_panel.contentView];
    LCPlusLayoutThumb *hot = nil;
    for (LCPlusLayoutThumb *t in _thumbs) {
        if (CGRectContainsPoint(CGRectInset(t.frame, -7, -7), p)) hot = t;
    }
    NSInteger cell = hot ? [hot cellAtPoint:[_panel.contentView convertPoint:p toView:hot] nearest:YES] : -1;
    for (LCPlusLayoutThumb *t in _thumbs) {
        NSInteger next = t == hot ? cell : -1;
        if (next >= 0 && t.highlighted != next) [LCPlusFeedback tick];
        t.highlighted = next;
    }
    if (g.state == UIGestureRecognizerStateEnded) {
        if (hot) {
            LCPRect norm = [hot normForCell:cell];
            [self dismiss];
            if (_pick) _pick(norm);
        } else if (!CGRectContainsPoint(_panel.bounds, p)) {
            [self dismiss];
        }
    }
}

- (BOOL)accessibilityPerformEscape {
    [self dismiss];
    return YES;
}

- (void)dismiss {
    self.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.18 animations:^{ self.alpha = 0; } completion:^(BOOL finished) { [self removeFromSuperview]; }];
}
@end
