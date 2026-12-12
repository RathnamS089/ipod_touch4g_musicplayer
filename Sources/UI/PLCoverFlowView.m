#import "PLCoverFlowView.h"
#import <QuartzCore/QuartzCore.h>
#import "PLArtwork.h"

const CGFloat PLCoverSide = 160;
const CGFloat PLCoverCenterY = 122;

// Stage geometry (points). Tuned on paper against the 480x320 landscape screen;
// see mockups/render_mockups.py, which projects with the same numbers.
static const CGFloat kFocal = 550;          // perspective distance: m34 = -1/kFocal
static const CGFloat kSideAngle = 72;       // degrees a side cover is turned
static const CGFloat kSideOffset = 106;     // centre of the first side cover, from screen centre
static const CGFloat kSideSpacing = 34;     // between further side covers
static const CGFloat kSideDepth = 110;      // how far side covers sit behind the front one
static const CGFloat kDragUnit = 72;        // finger travel per album while dragging
static const NSInteger kReach = 7;          // covers kept live each side of centre

// Motion
static const CGFloat kSpring = 9.0;         // critically damped spring, rad/s
static const CGFloat kFlingLookahead = 0.34;// seconds of momentum projected when choosing the snap target
static const CGFloat kMaxVelocity = 40;     // albums per second

typedef struct { CGFloat x, z, angle; } PLCoverPose;

static PLCoverPose PLPoseFor(CGFloat d) {
    CGFloat s = d < 0 ? -1 : 1, a = fabs(d), t = MIN(1, a);
    PLCoverPose p;
    p.x = s * (kSideOffset * t + MAX(0, a - 1) * kSideSpacing);
    p.z = -kSideDepth * t - MAX(0, a - 1) * 0.5;     // the small extra keeps draw order stable
    // Side covers face the centre: a left cover turns its face rightwards (positive rotation about y),
    // so its outer edge comes forward and its inner edge recedes behind the front cover.
    p.angle = -s * kSideAngle * t * M_PI / 180;
    return p;
}

@implementation PLCoverFlowView {
    CALayer *_stage;
    NSMutableDictionary *_live;     // @(index) -> CALayer
    NSMutableArray *_pool;
    NSUInteger _count;
    CGFloat _offset;
    NSUInteger _focused;
    BOOL _frontHidden;

    // drag
    CGFloat _dragStart;
    // spring
    CADisplayLink *_link;
    CGFloat _target, _springX0, _springV0;
    CFTimeInterval _springT0;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor blackColor];
        _live = [NSMutableDictionary dictionary];
        _pool = [NSMutableArray array];

        _stage = [CALayer layer];
        CATransform3D persp = CATransform3DIdentity;
        persp.m34 = -1.0 / kFocal;
        _stage.sublayerTransform = persp;
        [self.layer addSublayer:_stage];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
        [self addGestureRecognizer:pan];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
        [self addGestureRecognizer:tap];
    }
    return self;
}

- (void)dealloc { [_link invalidate]; }

- (void)willMoveToWindow:(UIWindow *)w {
    if (!w) { [_link invalidate]; _link = nil; }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    // The stage's centre is the vanishing point: put it on the covers' centre line.
    _stage.frame = CGRectMake(0, PLCoverCenterY - h / 2, w, h);
    [CATransaction commit];
    [self layoutCovers];
}

#pragma mark Data

- (void)reloadData {
    for (CALayer *l in _live.allValues) { l.hidden = YES; [_pool addObject:l]; }
    [_live removeAllObjects];
    _count = [_delegate numberOfCoversInCoverFlow:self];
    _offset = MIN(_offset, MAX(0, (CGFloat)_count - 1));
    [self layoutCovers];
}

- (CGFloat)offset { return _offset; }

- (CALayer *)dequeueLayer {
    CALayer *l = [_pool lastObject];
    if (l) { [_pool removeLastObject]; l.hidden = NO; return l; }
    l = [CALayer layer];
    l.contentsScale = [UIScreen mainScreen].scale;
    l.contentsGravity = kCAGravityResize;
    l.opaque = NO;
    // No implicit animations: every frame is set explicitly.
    l.actions = @{ @"transform": [NSNull null], @"position": [NSNull null], @"zPosition": [NSNull null],
                   @"contents": [NSNull null], @"bounds": [NSNull null], @"hidden": [NSNull null],
                   @"anchorPoint": [NSNull null], @"opacity": [NSNull null] };
    [_stage addSublayer:l];
    return l;
}

- (void)setImage:(UIImage *)img onLayer:(CALayer *)l {
    l.contents = (__bridge id)img.CGImage;
    l.bounds = CGRectMake(0, 0, img.size.width, img.size.height);
    // Turn about the cover's own centre, not the centre of cover + reflection.
    CGFloat border = PLCoverFlowBorderPx / img.scale;
    l.anchorPoint = CGPointMake(0.5, (border + PLCoverSide / 2) / img.size.height);
}

- (CALayer *)layerForIndex:(NSUInteger)i {
    NSNumber *key = @(i);
    CALayer *l = _live[key];
    if (l) return l;
    l = [self dequeueLayer];
    _live[key] = l;
    MPMediaItem *item = [_delegate coverFlow:self itemAtIndex:i];
    PLArtwork *aw = [PLArtwork shared];
    UIImage *img = [aw cachedArtFor:item style:PLArtCoverFlow side:PLCoverSide];
    [self setImage:img ?: [aw placeholderWithStyle:PLArtCoverFlow side:PLCoverSide] onLayer:l];
    if (!img) {
        __weak PLCoverFlowView *weak = self;
        [aw artFor:item style:PLArtCoverFlow side:PLCoverSide completion:^(UIImage *image) {
            PLCoverFlowView *s = weak;
            CALayer *still = s ? s->_live[key] : nil;
            if (still != l) return;    // recycled for another album meanwhile
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            [s setImage:image onLayer:l];
            [CATransaction commit];
        }];
    }
    return l;
}

#pragma mark Layout: offset -> transforms

- (void)layoutCovers {
    if (!_count) return;
    CGFloat w = _stage.bounds.size.width, h = _stage.bounds.size.height;
    NSInteger lo = MAX(0, (NSInteger)floor(_offset) - kReach);
    NSInteger hi = MIN((NSInteger)_count - 1, (NSInteger)ceil(_offset) + kReach);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSNumber *key in [_live allKeys]) {
        NSInteger i = key.integerValue;
        if (i < lo || i > hi) {
            CALayer *l = _live[key];
            l.hidden = YES;
            l.contents = nil;
            [_pool addObject:l];
            [_live removeObjectForKey:key];
        }
    }
    // Ask for the nearest covers last: the art loader serves newest requests first.
    NSMutableArray *order = [NSMutableArray array];
    for (NSInteger i = lo; i <= hi; i++) [order addObject:@(i)];
    [order sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        CGFloat da = fabs(a.integerValue - self->_offset), db = fabs(b.integerValue - self->_offset);
        return da > db ? NSOrderedAscending : da < db ? NSOrderedDescending : NSOrderedSame;
    }];
    NSUInteger front = (NSUInteger)lround(_offset);
    for (NSNumber *n in order) {
        NSInteger i = n.integerValue;
        CALayer *l = [self layerForIndex:i];
        PLCoverPose p = PLPoseFor(i - _offset);
        l.position = CGPointMake(w / 2 + p.x, h / 2);
        l.zPosition = p.z;
        l.transform = CATransform3DMakeRotation(p.angle, 0, 1, 0);
        l.hidden = _frontHidden && (NSUInteger)i == front;
    }
    [CATransaction commit];

    NSUInteger f = (NSUInteger)MIN((CGFloat)_count - 1, MAX(0, lround(_offset)));
    if (f != _focused) {
        _focused = f;
        if ([_delegate respondsToSelector:@selector(coverFlow:didFocusIndex:)]) [_delegate coverFlow:self didFocusIndex:f];
    }
}

- (void)setFrontCoverHidden:(BOOL)hidden {
    _frontHidden = hidden;
    [self layoutCovers];
}

- (UIImage *)frontCoverImage {
    CALayer *l = _live[@(_focused)];
    CGImageRef full = (__bridge CGImageRef)l.contents;
    if (!full) return nil;
    CGFloat scale = l.contentsScale, b = PLCoverFlowBorderPx, side = PLCoverSide * scale;
    CGImageRef crop = CGImageCreateWithImageInRect(full, CGRectMake(b, b, side, side));
    UIImage *img = [UIImage imageWithCGImage:crop scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(crop);
    return img;
}

#pragma mark Motion

- (CGFloat)clampedTarget:(CGFloat)x {
    return MIN(MAX(0, roundf(x)), MAX(0, (CGFloat)_count - 1));
}

- (void)startSpringTo:(CGFloat)target velocity:(CGFloat)v {
    _target = target;
    _springX0 = _offset - target;
    _springV0 = v;
    _springT0 = CACurrentMediaTime();
    if (!_link) {
        _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
        [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
}

- (void)stopMotion {
    [_link invalidate];
    _link = nil;
}

// Closed-form critically damped spring, so it's the same at 30 or 60 fps:
// x(t) = (x0 + (v0 + w x0) t) e^(-w t)
- (void)step:(CADisplayLink *)link {
    CGFloat t = CACurrentMediaTime() - _springT0, w = kSpring;
    CGFloat e = exp(-w * t);
    CGFloat x = (_springX0 + (_springV0 + w * _springX0) * t) * e;
    CGFloat v = (_springV0 - w * (_springV0 + w * _springX0) * t) * e;
    _offset = _target + x;
    if (fabs(x) < 0.0015 && fabs(v) < 0.02) {
        _offset = _target;
        [self stopMotion];
    }
    [self layoutCovers];
}

- (void)scrollToIndex:(NSUInteger)index animated:(BOOL)animated {
    if (!_count) return;
    CGFloat target = [self clampedTarget:index];
    if (!animated) {
        [self stopMotion];
        _offset = target;
        [self layoutCovers];
        return;
    }
    // Keep any velocity already in flight so a tap mid-glide doesn't jerk.
    CGFloat v = 0;
    if (_link) {
        CGFloat t = CACurrentMediaTime() - _springT0, w = kSpring;
        v = (_springV0 - w * (_springV0 + w * _springX0) * t) * exp(-w * t);
    }
    [self startSpringTo:target velocity:v];
}

#pragma mark Gestures

- (void)panned:(UIPanGestureRecognizer *)g {
    if (!_count) return;
    CGFloat tx = [g translationInView:self].x;
    switch (g.state) {
        case UIGestureRecognizerStateBegan:
            [self stopMotion];
            _dragStart = _offset;
            break;
        case UIGestureRecognizerStateChanged: {
            CGFloat raw = _dragStart - tx / kDragUnit, max = (CGFloat)_count - 1;
            // Rubber-band past either end.
            if (raw < 0) raw = raw * 0.35;
            else if (raw > max) raw = max + (raw - max) * 0.35;
            _offset = raw;
            [self layoutCovers];
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled: {
            CGFloat v = -[g velocityInView:self].x / kDragUnit;
            v = MAX(-kMaxVelocity, MIN(kMaxVelocity, v));
            CGFloat target = [self clampedTarget:_offset + v * kFlingLookahead];
            // A gentle push should still move one album in the direction pushed.
            if (target == roundf(_offset) && fabs(v) > 1.2) target = [self clampedTarget:roundf(_offset) + (v > 0 ? 1 : -1)];
            [self startSpringTo:target velocity:v];
            break;
        }
        default: break;
    }
}

// Which cover is under the finger: project each live cover's left/right edges the same way
// Core Animation will, and take the frontmost one that spans the tap.
- (void)tapped:(UITapGestureRecognizer *)g {
    if (!_count) return;
    CGPoint p = [g locationInView:self];
    CGFloat cx = self.bounds.size.width / 2;
    NSInteger best = -1;
    CGFloat bestZ = -CGFLOAT_MAX;
    for (NSNumber *key in _live) {
        NSInteger i = key.integerValue;
        PLCoverPose pose = PLPoseFor(i - _offset);
        CGFloat half = PLCoverSide / 2, minX = CGFLOAT_MAX, maxX = -CGFLOAT_MAX, top = CGFLOAT_MAX, bottom = -CGFLOAT_MAX;
        for (int edge = -1; edge <= 1; edge += 2) {
            CGFloat X = pose.x + edge * half * cos(pose.angle);
            CGFloat Z = pose.z - edge * half * sin(pose.angle);
            CGFloat k = kFocal / (kFocal - Z);
            minX = MIN(minX, cx + X * k);
            maxX = MAX(maxX, cx + X * k);
            top = MIN(top, PLCoverCenterY - half * k);
            bottom = MAX(bottom, PLCoverCenterY + half * k);
        }
        if (p.x >= minX && p.x <= maxX && p.y >= top && p.y <= bottom && pose.z > bestZ) {
            bestZ = pose.z;
            best = i;
        }
    }
    if (best < 0) return;
    if ((NSUInteger)best == _focused && fabs(_offset - best) < 0.05) {
        if ([_delegate respondsToSelector:@selector(coverFlow:didTapCenterIndex:)]) [_delegate coverFlow:self didTapCenterIndex:best];
    } else {
        [self scrollToIndex:best animated:YES];
    }
}

@end
