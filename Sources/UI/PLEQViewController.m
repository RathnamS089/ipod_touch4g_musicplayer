#import "PLEQViewController.h"
#import "PLTheme.h"
#import "../PLPlayer.h"
#import "../Audio/PLAudioEngine.h"

static const CGFloat kMaxDB = 12;

#pragma mark - Response curve

// A smooth line through the ten gains. Bands are an octave apart, so even spacing is a log-frequency axis.
@interface PLEQCurveView : UIView
@property (nonatomic, copy) NSArray *gains;     // NSNumber dB
@property (nonatomic) BOOL enabled;
@end

@implementation PLEQCurveView

- (void)setGains:(NSArray *)gains { _gains = [gains copy]; [self setNeedsDisplay]; }
- (void)setEnabled:(BOOL)enabled { _enabled = enabled; [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, mid = h / 2;
    NSUInteger n = _gains.count;
    if (n < 2) return;

    // 0 dB guide
    CGContextSetStrokeColorWithColor(c, [UIColor colorWithWhite:1 alpha:0.12].CGColor);
    CGContextSetLineWidth(c, 1);
    CGFloat dash[2] = {3, 3};
    CGContextSetLineDash(c, 0, dash, 2);
    CGContextMoveToPoint(c, 0, mid + 0.5);
    CGContextAddLineToPoint(c, w, mid + 0.5);
    CGContextStrokePath(c);
    CGContextSetLineDash(c, 0, NULL, 0);

    CGPoint pts[PLEQBandCount + 2];
    CGFloat step = w / n;
    for (NSUInteger i = 0; i < n; i++) {
        CGFloat db = _enabled ? [_gains[i] floatValue] : 0;
        pts[i + 1] = CGPointMake(step * (i + 0.5), mid - db / kMaxDB * (mid - 4));
    }
    pts[0] = CGPointMake(0, pts[1].y);
    pts[n + 1] = CGPointMake(w, pts[n].y);

    // Catmull-Rom through the points, as cubic Beziers.
    UIBezierPath *line = [UIBezierPath bezierPath];
    [line moveToPoint:pts[0]];
    for (NSUInteger i = 0; i < n + 1; i++) {
        CGPoint p0 = pts[i == 0 ? 0 : i - 1], p1 = pts[i], p2 = pts[i + 1], p3 = pts[MIN(i + 2, n + 1)];
        CGPoint c1 = CGPointMake(p1.x + (p2.x - p0.x) / 6, p1.y + (p2.y - p0.y) / 6);
        CGPoint c2 = CGPointMake(p2.x - (p3.x - p1.x) / 6, p2.y - (p3.y - p1.y) / 6);
        [line addCurveToPoint:p2 controlPoint1:c1 controlPoint2:c2];
    }
    UIColor *accent = _enabled ? [PLTheme accent] : [UIColor colorWithWhite:1 alpha:0.3];

    UIBezierPath *fill = [line copy];
    [fill addLineToPoint:CGPointMake(w, mid)];
    [fill addLineToPoint:CGPointMake(0, mid)];
    [fill closePath];
    CGContextSaveGState(c);
    [fill addClip];
    [[accent colorWithAlphaComponent:0.18] setFill];
    UIRectFill(self.bounds);
    CGContextRestoreGState(c);

    line.lineWidth = 2;
    line.lineCapStyle = kCGLineCapRound;
    [accent setStroke];
    [line stroke];
}

@end

#pragma mark - Sheet

@implementation PLEQViewController {
    UISwitch *_toggle;
    UIScrollView *_presets;
    PLEQCurveView *_curve;
    NSMutableArray *_sliders, *_valueLabels;
    UISlider *_preamp;
    UILabel *_preampValue;
    NSString *_preset;
}


static UIImage *PLSliderTrack(UIColor *color) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(7, 3), NO, 0);
    [color setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 7, 3) cornerRadius:1.5] fill];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img resizableImageWithCapInsets:UIEdgeInsetsMake(0, 3, 0, 3)];
}

static UIImage *PLKnob(void) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(26, 26), NO, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGContextSetShadowWithColor(c, CGSizeMake(0, 1), 3, [UIColor colorWithWhite:0 alpha:0.5].CGColor);
    [[UIColor whiteColor] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(4, 3, 18, 18)] fill];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (void)styleSlider:(UISlider *)s {
    [s setMinimumTrackImage:PLSliderTrack([PLTheme accent]) forState:UIControlStateNormal];
    [s setMaximumTrackImage:PLSliderTrack([UIColor colorWithWhite:1 alpha:0.16]) forState:UIControlStateNormal];
    [s setThumbImage:PLKnob() forState:UIControlStateNormal];
}

- (void)loadView {
    UIView *v = [[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame];
    v.backgroundColor = [UIColor colorWithWhite:0.09 alpha:1];
    self.view = v;
    CGFloat w = v.bounds.size.width;
    PLPlayer *p = [PLPlayer shared];

    UILabel *title = [PLTheme labelWithFont:[PLTheme medium:17] color:[UIColor whiteColor]];
    title.text = @"Equalizer";
    title.textAlignment = NSTextAlignmentCenter;
    title.frame = CGRectMake(80, 10, w - 160, 24);
    [v addSubview:title];

    UIButton *done = [UIButton buttonWithType:UIButtonTypeCustom];
    [done setTitle:@"Done" forState:UIControlStateNormal];
    done.titleLabel.font = [PLTheme medium:17];
    [done setTitleColor:[PLTheme accent] forState:UIControlStateNormal];
    [done setTitleColor:[[PLTheme accent] colorWithAlphaComponent:0.35] forState:UIControlStateHighlighted];
    done.frame = CGRectMake(w - 76, 4, 70, 36);
    [done addTarget:self action:@selector(doneTapped) forControlEvents:UIControlEventTouchUpInside];
    [v addSubview:done];

    UILabel *on = [PLTheme labelWithFont:[PLTheme regular:17] color:[UIColor whiteColor]];
    on.text = @"Equalizer On";
    on.frame = CGRectMake(PLMargin, 54, 200, 24);
    [v addSubview:on];
    _toggle = [UISwitch new];
    _toggle.onTintColor = [PLTheme accent];
    _toggle.on = p.eqEnabled;
    CGSize ts = _toggle.bounds.size;
    _toggle.frame = CGRectMake(w - PLMargin - ts.width, 66 - ts.height / 2, ts.width, ts.height);
    [_toggle addTarget:self action:@selector(toggled) forControlEvents:UIControlEventValueChanged];
    [v addSubview:_toggle];

    _presets = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 92, w, 34)];
    _presets.showsHorizontalScrollIndicator = NO;
    [v addSubview:_presets];
    [self buildPresets];

    _curve = [[PLEQCurveView alloc] initWithFrame:CGRectMake(PLMargin, 138, w - 2 * PLMargin, 64)];
    _curve.backgroundColor = [UIColor clearColor];
    [v addSubview:_curve];

    // Ten vertical faders.
    _sliders = [NSMutableArray array];
    _valueLabels = [NSMutableArray array];
    NSArray *freqs = [PLAudioEngine bandFrequencies];
    CGFloat colW = (w - 2 * 8) / PLEQBandCount, top = 216, faderH = 150;
    for (NSUInteger i = 0; i < PLEQBandCount; i++) {
        CGFloat cx = 8 + colW * (i + 0.5);
        UILabel *val = [PLTheme labelWithFont:[PLTheme medium:10] color:[UIColor colorWithWhite:1 alpha:0.7]];
        val.textAlignment = NSTextAlignmentCenter;
        val.frame = CGRectMake(cx - colW / 2, top, colW, 14);
        [v addSubview:val];
        [_valueLabels addObject:val];

        UISlider *s = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, faderH, 28)];
        [self styleSlider:s];
        s.minimumValue = -kMaxDB;
        s.maximumValue = kMaxDB;
        s.tag = i;
        s.transform = CGAffineTransformMakeRotation(-M_PI_2);
        s.center = CGPointMake(cx, top + 20 + faderH / 2);
        [s addTarget:self action:@selector(bandChanged:) forControlEvents:UIControlEventValueChanged];
        [v addSubview:s];
        [_sliders addObject:s];

        int hz = [freqs[i] intValue];
        UILabel *f = [PLTheme labelWithFont:[PLTheme regular:10] color:[UIColor colorWithWhite:1 alpha:0.45]];
        f.textAlignment = NSTextAlignmentCenter;
        f.text = hz >= 1000 ? [NSString stringWithFormat:@"%dk", hz / 1000] : [NSString stringWithFormat:@"%d", hz];
        f.frame = CGRectMake(cx - colW / 2, top + 24 + faderH, colW, 14);
        [v addSubview:f];
    }

    CGFloat py = top + 24 + faderH + 30;
    UILabel *pre = [PLTheme labelWithFont:[PLTheme regular:15] color:[UIColor whiteColor]];
    pre.text = @"Preamp";
    pre.frame = CGRectMake(PLMargin, py, 70, 28);
    [v addSubview:pre];
    _preamp = [[UISlider alloc] initWithFrame:CGRectMake(PLMargin + 72, py, w - 2 * PLMargin - 72 - 56, 28)];
    [self styleSlider:_preamp];
    _preamp.minimumValue = -12;
    _preamp.maximumValue = 0;
    [_preamp addTarget:self action:@selector(preampChanged) forControlEvents:UIControlEventValueChanged];
    [v addSubview:_preamp];
    _preampValue = [PLTheme labelWithFont:[PLTheme medium:13] color:[UIColor colorWithWhite:1 alpha:0.7]];
    _preampValue.textAlignment = NSTextAlignmentRight;
    _preampValue.frame = CGRectMake(w - PLMargin - 54, py, 54, 28);
    [v addSubview:_preampValue];

    [self syncFromPlayer];
}

- (void)buildPresets {
    [_presets.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    CGFloat x = PLMargin;
    CGRect selFrame = CGRectZero;
    for (NSString *name in [PLPlayer eqPresetNames]) {
        BOOL sel = [name isEqualToString:_preset];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        [b setTitle:name forState:UIControlStateNormal];
        b.titleLabel.font = [PLTheme medium:14];
        [b setTitleColor:sel ? [UIColor whiteColor] : [UIColor colorWithWhite:1 alpha:0.8] forState:UIControlStateNormal];
        b.backgroundColor = sel ? [PLTheme accent] : [UIColor colorWithWhite:1 alpha:0.1];
        b.layer.cornerRadius = 15;
        CGFloat bw = [name sizeWithFont:b.titleLabel.font].width + 28;
        b.frame = CGRectMake(x, 2, bw, 30);
        [b addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_presets addSubview:b];
        if (sel) selFrame = b.frame;
        x += bw + 8;
    }
    _presets.contentSize = CGSizeMake(x + PLMargin - 8, 34);
    // Keep the selected preset in view, with the screen margin around it.
    if (!CGRectIsEmpty(selFrame)) {
        [_presets scrollRectToVisible:CGRectInset(selFrame, -PLMargin, 0) animated:NO];
    }
}

- (void)syncFromPlayer {
    PLPlayer *p = [PLPlayer shared];
    NSMutableArray *gains = [NSMutableArray array];
    for (NSUInteger i = 0; i < PLEQBandCount; i++) {
        float db = [p gainForBand:i];
        [_sliders[i] setValue:db animated:YES];
        [_valueLabels[i] setText:[NSString stringWithFormat:@"%+.0f", db]];
        [gains addObject:@(db)];
    }
    _preamp.value = p.preamp;
    _preampValue.text = [NSString stringWithFormat:@"%+.1f dB", p.preamp];
    _curve.gains = gains;
    _curve.enabled = p.eqEnabled;
    CGFloat alpha = p.eqEnabled ? 1 : 0.4;
    for (UIView *s in _sliders) s.alpha = alpha;
    _preamp.alpha = alpha;
}

#pragma mark Actions

- (void)doneTapped { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)toggled {
    [PLPlayer shared].eqEnabled = _toggle.on;
    [self syncFromPlayer];
}

- (void)presetTapped:(UIButton *)b {
    _preset = [b titleForState:UIControlStateNormal];
    [[PLPlayer shared] applyEQPreset:_preset];
    if (!_toggle.on) { _toggle.on = YES; [PLPlayer shared].eqEnabled = YES; }
    [self buildPresets];
    [self syncFromPlayer];
}

- (void)bandChanged:(UISlider *)s {
    // Snap to half-dB steps: finer than the ear can place, coarse enough to hit 0 again.
    float db = roundf(s.value * 2) / 2;
    [[PLPlayer shared] setGain:db forBand:s.tag];
    [_valueLabels[s.tag] setText:[NSString stringWithFormat:@"%+.0f", db]];
    NSMutableArray *gains = [_curve.gains mutableCopy];
    gains[s.tag] = @(db);
    _curve.gains = gains;
    if (_preset) { _preset = nil; [self buildPresets]; }
}

- (void)preampChanged {
    float db = roundf(_preamp.value * 2) / 2;
    [PLPlayer shared].preamp = db;
    _preampValue.text = [NSString stringWithFormat:@"%+.1f dB", db];
}

@end
