#import "PLScrubber.h"
#import "PLTheme.h"

static const CGFloat kTrackY = 10, kTrackH = 3, kKnob = 8, kKnobActive = 22;

@implementation PLScrubber {
    CALayer *_track, *_fill, *_knob;
    UILabel *_elapsed, *_remaining;
    NSTimeInterval _scrubValue;
    CGFloat _lastX;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _track = [CALayer layer];
        _track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.22].CGColor;
        _track.cornerRadius = kTrackH / 2;
        _fill = [CALayer layer];
        _fill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.85].CGColor;
        _fill.cornerRadius = kTrackH / 2;
        _fill.anchorPoint = CGPointMake(0, 0.5);
        _knob = [CALayer layer];
        _knob.backgroundColor = [UIColor whiteColor].CGColor;
        _knob.bounds = CGRectMake(0, 0, kKnob, kKnob);
        _knob.cornerRadius = kKnob / 2;
        _knob.shadowColor = [UIColor blackColor].CGColor;
        _knob.shadowOpacity = 0.25;
        _knob.shadowRadius = 3;
        _knob.shadowOffset = CGSizeMake(0, 1);
        for (CALayer *l in @[_track, _fill, _knob]) [self.layer addSublayer:l];

        _elapsed = [PLTheme labelWithFont:[PLTheme medium:12] color:[UIColor colorWithWhite:1 alpha:0.6]];
        _remaining = [PLTheme labelWithFont:[PLTheme medium:12] color:[UIColor colorWithWhite:1 alpha:0.6]];
        _remaining.textAlignment = NSTextAlignmentRight;
        [self addSubview:_elapsed];
        [self addSubview:_remaining];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _track.frame = CGRectMake(0, kTrackY, w, kTrackH);
    [CATransaction commit];
    _elapsed.frame = CGRectMake(0, kTrackY + 9, 80, 15);
    _remaining.frame = CGRectMake(w - 80, kTrackY + 9, 80, 15);
    [self render];
}

- (void)setValue:(NSTimeInterval)value {
    _value = value;
    if (!_scrubbing) [self render];
}

- (void)setDuration:(NSTimeInterval)duration {
    _duration = duration;
    [self render];
}

- (void)render {
    NSTimeInterval t = _scrubbing ? _scrubValue : _value;
    CGFloat frac = _duration > 0 ? MIN(1, MAX(0, t / _duration)) : 0;
    CGFloat w = self.bounds.size.width;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fill.bounds = CGRectMake(0, 0, MAX(kTrackH, frac * w), kTrackH);
    _fill.position = CGPointMake(0, kTrackY + kTrackH / 2);
    _knob.position = CGPointMake(roundf(frac * w), kTrackY + kTrackH / 2);
    [CATransaction commit];
    _elapsed.text = [PLTheme timeString:t];
    _remaining.text = [@"-" stringByAppendingString:[PLTheme timeString:MAX(0, _duration - t)]];
}

- (void)setKnobActive:(BOOL)active {
    CGFloat s = active ? kKnobActive / kKnob : 1;
    [PLTheme springLayer:_knob toScale:s];
    UIColor *c = [UIColor colorWithWhite:1 alpha:active ? 0.95 : 0.6];
    _elapsed.textColor = _remaining.textColor = c;
}

#pragma mark Tracking

- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e {
    return CGRectContainsPoint(CGRectInset(self.bounds, -10, -12), p);   // generous target for a thin bar
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (_duration <= 0) return NO;
    _scrubbing = YES;
    CGPoint p = [touch locationInView:self];
    // Grab near the knob = continue from where it is; tap elsewhere = jump there.
    CGFloat knobX = _knob.position.x;
    if (fabs(p.x - knobX) > 30) _scrubValue = MIN(1, MAX(0, p.x / self.bounds.size.width)) * _duration;
    else _scrubValue = _value;
    _lastX = p.x;
    [self setKnobActive:YES];
    [self render];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    CGPoint p = [touch locationInView:self];
    CGFloat lift = MAX(0, kTrackY - p.y);
    CGFloat rate = lift > 100 ? 0.25 : lift > 50 ? 0.5 : 1;
    _scrubValue += (p.x - _lastX) / self.bounds.size.width * _duration * rate;
    _scrubValue = MIN(_duration, MAX(0, _scrubValue));
    _lastX = p.x;
    [self render];
    return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    _value = _scrubValue;
    _scrubbing = NO;
    [self setKnobActive:NO];
    [self render];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)cancelTrackingWithEvent:(UIEvent *)event {
    _scrubbing = NO;
    [self setKnobActive:NO];
    [self render];
}

@end
