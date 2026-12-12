#import "PLTheme.h"

@implementation PLTheme

#pragma mark Colour

+ (UIColor *)accent        { return [UIColor colorWithRed:1.00 green:0.27 blue:0.33 alpha:1]; }
+ (UIColor *)background    { return [UIColor whiteColor]; }
+ (UIColor *)text          { return [UIColor colorWithWhite:0.06 alpha:1]; }
+ (UIColor *)secondaryText { return [UIColor colorWithWhite:0.50 alpha:1]; }
+ (UIColor *)tertiaryText  { return [UIColor colorWithWhite:0.64 alpha:1]; }
+ (UIColor *)hairline      { return [UIColor colorWithWhite:0.86 alpha:1]; }
+ (UIColor *)fill          { return [UIColor colorWithWhite:0.95 alpha:1]; }
+ (UIColor *)selection     { return [UIColor colorWithWhite:0.92 alpha:1]; }

#pragma mark Type

+ (UIFont *)regular:(CGFloat)s { return [UIFont fontWithName:@"HelveticaNeue" size:s] ?: [UIFont systemFontOfSize:s]; }
+ (UIFont *)medium:(CGFloat)s  { return [UIFont fontWithName:@"HelveticaNeue-Medium" size:s] ?: [UIFont boldSystemFontOfSize:s]; }
+ (UIFont *)bold:(CGFloat)s    { return [UIFont fontWithName:@"HelveticaNeue-Bold" size:s] ?: [UIFont boldSystemFontOfSize:s]; }
+ (UIFont *)light:(CGFloat)s   { return [UIFont fontWithName:@"HelveticaNeue-Light" size:s] ?: [UIFont systemFontOfSize:s]; }

#pragma mark Icons

// A triangle pointing right, with softened corners (fill + round-joined stroke of the same path).
static void PLTriangle(CGContextRef c, CGFloat x, CGFloat y, CGFloat w, CGFloat h, CGFloat round) {
    CGContextSetLineJoin(c, kCGLineJoinRound);
    CGContextSetLineWidth(c, round);
    CGFloat i = round / 2;
    CGContextMoveToPoint(c, x + i, y + i);
    CGContextAddLineToPoint(c, x + w - i, y + h / 2);
    CGContextAddLineToPoint(c, x + i, y + h - i);
    CGContextClosePath(c);
    CGContextDrawPath(c, kCGPathFillStroke);
}

static void PLArrowHead(CGContextRef c, CGPoint tip, CGFloat angle, CGFloat len) {
    CGFloat a1 = angle + M_PI * 0.78, a2 = angle - M_PI * 0.78;
    CGContextMoveToPoint(c, tip.x + cos(a1) * len, tip.y + sin(a1) * len);
    CGContextAddLineToPoint(c, tip.x, tip.y);
    CGContextAddLineToPoint(c, tip.x + cos(a2) * len, tip.y + sin(a2) * len);
    CGContextStrokePath(c);
}

+ (UIImage *)icon:(PLIcon)icon size:(CGFloat)s color:(UIColor *)color {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) { [color getWhite:&r alpha:&a]; g = b = r; }
    NSString *key = [NSString stringWithFormat:@"%ld-%.1f-%.3f-%.3f-%.3f-%.3f", (long)icon, s, r, g, b, a];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;

    UIGraphicsBeginImageContextWithOptions(CGSizeMake(s, s), NO, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    [color setFill];
    [color setStroke];
    CGContextSetLineCap(c, kCGLineCapRound);
    CGContextSetLineJoin(c, kCGLineJoinRound);
    CGFloat lw = MAX(1.5, s * 0.075);
    CGContextSetLineWidth(c, lw);

    switch (icon) {
        case PLIconPlay:
            PLTriangle(c, s * 0.24, s * 0.16, s * 0.62, s * 0.68, s * 0.08);
            break;
        case PLIconPause: {
            CGFloat w = s * 0.2, h = s * 0.64, y = s * 0.18;
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(s * 0.24, y, w, h) cornerRadius:w * 0.25] fill];
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(s * 0.56, y, w, h) cornerRadius:w * 0.25] fill];
            break;
        }
        case PLIconNext:
        case PLIconPrevious: {
            if (icon == PLIconPrevious) { CGContextTranslateCTM(c, s, 0); CGContextScaleCTM(c, -1, 1); }
            PLTriangle(c, s * 0.08, s * 0.24, s * 0.44, s * 0.52, s * 0.06);
            PLTriangle(c, s * 0.48, s * 0.24, s * 0.44, s * 0.52, s * 0.06);
            break;
        }
        case PLIconShuffle: {
            // Two crossing paths, each ending in an arrowhead on the right.
            CGFloat x0 = s * 0.1, x1 = s * 0.84, top = s * 0.3, bot = s * 0.7;
            CGContextMoveToPoint(c, x0, top);
            CGContextAddCurveToPoint(c, s * 0.42, top, s * 0.5, bot, x1, bot);
            CGContextStrokePath(c);
            CGContextMoveToPoint(c, x0, bot);
            CGContextAddCurveToPoint(c, s * 0.42, bot, s * 0.5, top, x1, top);
            CGContextStrokePath(c);
            PLArrowHead(c, CGPointMake(x1 + lw * 0.3, top), 0, s * 0.14);
            PLArrowHead(c, CGPointMake(x1 + lw * 0.3, bot), 0, s * 0.14);
            break;
        }
        case PLIconRepeat:
        case PLIconRepeatOne: {
            CGFloat x0 = s * 0.14, x1 = s * 0.86, y0 = s * 0.28, y1 = s * 0.72, rad = s * 0.14;
            // top run, left to right, then down the right side
            CGContextMoveToPoint(c, x0, y1 - rad);
            CGContextAddArcToPoint(c, x0, y0, x0 + rad, y0, rad);
            CGContextAddLineToPoint(c, x1 - s * 0.04, y0);
            CGContextStrokePath(c);
            PLArrowHead(c, CGPointMake(x1 - s * 0.02, y0), 0, s * 0.13);
            CGContextMoveToPoint(c, x1, y0 + rad);
            CGContextAddArcToPoint(c, x1, y1, x1 - rad, y1, rad);
            CGContextAddLineToPoint(c, x0 + s * 0.04, y1);
            CGContextStrokePath(c);
            PLArrowHead(c, CGPointMake(x0 + s * 0.02, y1), M_PI, s * 0.13);
            if (icon == PLIconRepeatOne) {
                UIFont *f = [PLTheme bold:s * 0.3];
                NSString *one = @"1";
                CGSize sz = [one sizeWithFont:f];
                [one drawAtPoint:CGPointMake((s - sz.width) / 2, (s - sz.height) / 2) withFont:f];
            }
            break;
        }
        case PLIconChevronLeft:
            CGContextSetLineWidth(c, s * 0.12);
            CGContextMoveToPoint(c, s * 0.62, s * 0.16);
            CGContextAddLineToPoint(c, s * 0.3, s * 0.5);
            CGContextAddLineToPoint(c, s * 0.62, s * 0.84);
            CGContextStrokePath(c);
            break;
        case PLIconChevronRight:
            CGContextSetLineWidth(c, s * 0.1);
            CGContextMoveToPoint(c, s * 0.38, s * 0.2);
            CGContextAddLineToPoint(c, s * 0.66, s * 0.5);
            CGContextAddLineToPoint(c, s * 0.38, s * 0.8);
            CGContextStrokePath(c);
            break;
        case PLIconChevronDown:
            CGContextSetLineWidth(c, s * 0.1);
            CGContextMoveToPoint(c, s * 0.18, s * 0.38);
            CGContextAddLineToPoint(c, s * 0.5, s * 0.6);
            CGContextAddLineToPoint(c, s * 0.82, s * 0.38);
            CGContextStrokePath(c);
            break;
        case PLIconSpeakerLow:
        case PLIconSpeakerHigh: {
            CGContextMoveToPoint(c, s * 0.1, s * 0.38);
            CGContextAddLineToPoint(c, s * 0.26, s * 0.38);
            CGContextAddLineToPoint(c, s * 0.46, s * 0.2);
            CGContextAddLineToPoint(c, s * 0.46, s * 0.8);
            CGContextAddLineToPoint(c, s * 0.26, s * 0.62);
            CGContextAddLineToPoint(c, s * 0.1, s * 0.62);
            CGContextClosePath(c);
            CGContextFillPath(c);
            CGContextSetLineWidth(c, s * 0.07);
            CGContextAddArc(c, s * 0.5, s * 0.5, s * 0.16, -M_PI / 4, M_PI / 4, 0);
            CGContextStrokePath(c);
            if (icon == PLIconSpeakerHigh) {
                CGContextAddArc(c, s * 0.5, s * 0.5, s * 0.32, -M_PI / 4, M_PI / 4, 0);
                CGContextStrokePath(c);
            }
            break;
        }
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    [cache setObject:img forKey:key];
    return img;
}

#pragma mark Chrome

static UIImage *PLSolidImage(UIColor *color, CGFloat scale) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(1, 1), NO, scale);
    [color setFill];
    UIRectFill(CGRectMake(0, 0, 1, 1));
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

+ (void)styleNavigationBar:(UINavigationBar *)bar {
    // Flat white bar with a single hairline under it. On iOS 6 shadowImage only shows
    // when a custom background image is set, so set both. A 1x1 image at scale 2 is 0.5pt.
    [bar setBackgroundImage:PLSolidImage([self background], 1) forBarMetrics:UIBarMetricsDefault];
    bar.shadowImage = PLSolidImage([UIColor colorWithWhite:0 alpha:0.18], 2);
    bar.tintColor = [self background];     // iOS 6 tints the status bar from this
    bar.titleTextAttributes = @{ UITextAttributeFont: [self medium:17],
                                 UITextAttributeTextColor: [self text],
                                 UITextAttributeTextShadowColor: [UIColor clearColor],
                                 UITextAttributeTextShadowOffset: [NSValue valueWithUIOffset:UIOffsetZero] };
}

+ (UIBarButtonItem *)backItemWithTitle:(NSString *)title target:(id)target action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    UIFont *f = [self regular:17];
    title = title.length > 12 ? @"Back" : (title ?: @"Back");
    CGFloat w = [title sizeWithFont:f].width;
    b.frame = CGRectMake(0, 0, 22 + w + 6, 44);
    [b setImage:[self icon:PLIconChevronLeft size:22 color:[self accent]] forState:UIControlStateNormal];
    [b setImage:[self icon:PLIconChevronLeft size:22 color:[[self accent] colorWithAlphaComponent:0.3]] forState:UIControlStateHighlighted];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[self accent] forState:UIControlStateNormal];
    [b setTitleColor:[[self accent] colorWithAlphaComponent:0.3] forState:UIControlStateHighlighted];
    b.titleLabel.font = f;
    b.imageEdgeInsets = UIEdgeInsetsMake(0, -8, 0, 0);
    b.titleEdgeInsets = UIEdgeInsetsMake(1, -6, 0, 0);
    b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return [[UIBarButtonItem alloc] initWithCustomView:b];
}

+ (UILabel *)navTitleLabel:(NSString *)title {
    UILabel *l = [self labelWithFont:[self medium:17] color:[self text]];
    l.text = title;
    l.textAlignment = NSTextAlignmentCenter;
    [l sizeToFit];
    CGRect f = l.frame;
    f.size.width = MIN(f.size.width, 200);
    l.frame = f;
    return l;
}

+ (UIButton *)pillButton:(NSString *)title icon:(PLIcon)icon {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(21, 21), NO, 0);
    [[self fill] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 21, 21) cornerRadius:8] fill];
    UIImage *bg = [UIGraphicsGetImageFromCurrentImageContext() resizableImageWithCapInsets:UIEdgeInsetsMake(10, 10, 10, 10)];
    UIGraphicsEndImageContext();
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(21, 21), NO, 0);
    [[self selection] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 21, 21) cornerRadius:8] fill];
    UIImage *bgDown = [UIGraphicsGetImageFromCurrentImageContext() resizableImageWithCapInsets:UIEdgeInsetsMake(10, 10, 10, 10)];
    UIGraphicsEndImageContext();
    [b setBackgroundImage:bg forState:UIControlStateNormal];
    [b setBackgroundImage:bgDown forState:UIControlStateHighlighted];
    [b setImage:[self icon:icon size:16 color:[self accent]] forState:UIControlStateNormal];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[self accent] forState:UIControlStateNormal];
    b.titleLabel.font = [self medium:16];
    b.imageEdgeInsets = UIEdgeInsetsMake(0, -6, 0, 6);
    b.adjustsImageWhenHighlighted = NO;
    return b;
}

+ (UIView *)hairlineWithFrame:(CGRect)frame {
    frame.size.height = 1.0 / [UIScreen mainScreen].scale;
    UIView *v = [[UIView alloc] initWithFrame:frame];
    v.backgroundColor = [self hairline];
    return v;
}

+ (UILabel *)labelWithFont:(UIFont *)font color:(UIColor *)color {
    UILabel *l = [UILabel new];
    l.font = font;
    l.textColor = color;
    l.backgroundColor = [UIColor clearColor];
    return l;
}

+ (NSString *)timeString:(NSTimeInterval)t {
    if (!isfinite(t) || t < 0) t = 0;
    long s = (long)t;
    if (s >= 3600) return [NSString stringWithFormat:@"%ld:%02ld:%02ld", s / 3600, (s / 60) % 60, s % 60];
    return [NSString stringWithFormat:@"%ld:%02ld", s / 60, s % 60];
}

#pragma mark Motion

+ (CAKeyframeAnimation *)springWithKeyPath:(NSString *)keyPath from:(CGFloat)from to:(CGFloat)to
                                   damping:(CGFloat)zeta stiffness:(CGFloat)k {
    // Under-damped harmonic oscillator released from rest: x(t) = to + (from - to) e^(-z w t)(cos wd t + (z w / wd) sin wd t)
    CGFloat w0 = sqrt(k), wd = w0 * sqrt(MAX(1e-4, 1 - zeta * zeta));
    CGFloat duration = MIN(1.6, -log(0.002) / (zeta * w0));
    NSUInteger n = MAX(2, (NSUInteger)(duration * 60));
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:n + 1];
    for (NSUInteger i = 0; i <= n; i++) {
        CGFloat t = duration * i / n;
        CGFloat x = to + (from - to) * exp(-zeta * w0 * t) * (cos(wd * t) + (zeta * w0 / wd) * sin(wd * t));
        [values addObject:@(i == n ? to : x)];
    }
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:keyPath];
    a.values = values;
    a.duration = duration;
    a.calculationMode = kCAAnimationLinear;
    return a;
}

+ (void)springLayer:(CALayer *)layer toScale:(CGFloat)scale {
    CALayer *p = layer.presentationLayer ?: layer;
    CGFloat from = [[p valueForKeyPath:@"transform.scale.x"] floatValue];
    CAKeyframeAnimation *a = [self springWithKeyPath:@"transform.scale" from:from to:scale damping:0.62 stiffness:260];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    layer.transform = CATransform3DMakeScale(scale, scale, 1);
    [layer addAnimation:a forKey:@"spring"];
    [CATransaction commit];
}

@end

#pragma mark - Now-playing bars

@implementation PLBarsView {
    NSArray *_bars;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        _color = [PLTheme accent];
        NSMutableArray *bars = [NSMutableArray array];
        for (int i = 0; i < 4; i++) {
            CALayer *bar = [CALayer layer];
            bar.anchorPoint = CGPointMake(0.5, 1);
            bar.backgroundColor = _color.CGColor;
            bar.cornerRadius = 0.75;
            [self.layer addSublayer:bar];
            [bars addObject:bar];
        }
        _bars = bars;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGFloat bw = 3, gap = 2, total = 4 * bw + 3 * gap, x0 = (w - total) / 2;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [_bars enumerateObjectsUsingBlock:^(CALayer *bar, NSUInteger i, BOOL *stop) {
        bar.bounds = CGRectMake(0, 0, bw, h * 0.8);
        bar.position = CGPointMake(x0 + i * (bw + gap) + bw / 2, h * 0.9);
    }];
    [CATransaction commit];
    [self applyAnimation];
}

- (void)setColor:(UIColor *)color {
    _color = color;
    for (CALayer *b in _bars) b.backgroundColor = color.CGColor;
}

- (void)setAnimating:(BOOL)animating {
    if (_animating == animating) return;
    _animating = animating;
    [self applyAnimation];
}

- (void)applyAnimation {
    static const CGFloat periods[4] = {0.43, 0.61, 0.37, 0.53};
    static const CGFloat rest[4] = {0.45, 0.75, 0.35, 0.6};
    [_bars enumerateObjectsUsingBlock:^(CALayer *bar, NSUInteger i, BOOL *stop) {
        [bar removeAllAnimations];
        if (self->_animating) {
            CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.scale.y"];
            a.fromValue = @0.25;
            a.toValue = @1.0;
            a.duration = periods[i];
            a.autoreverses = YES;
            a.repeatCount = HUGE_VALF;
            a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            a.timeOffset = periods[i] * i * 0.7;
            [bar addAnimation:a forKey:@"bounce"];
        }
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        bar.transform = CATransform3DMakeScale(1, self->_animating ? 1 : rest[i], 1);
        [CATransaction commit];
    }];
}

// Core Animation drops animations when the view leaves the window; restart them on return.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self applyAnimation];
}

@end
