#import "PLArtwork.h"
#import <Accelerate/Accelerate.h>

const CGFloat PLCoverFlowReflection = 0.42;
const CGFloat PLCoverFlowBorderPx = 1;

#pragma mark - Pixel helpers (plain Core Graphics: safe on any thread)

static CGContextRef PLBitmap(size_t w, size_t h) {
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    // BGRA premultiplied is the GPU's native layout on iOS: no conversion when it's uploaded.
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, 0, cs, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(cs);
    CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
    return c;
}

static UIImage *PLFinish(CGContextRef c, CGFloat scale) {
    CGImageRef cg = CGBitmapContextCreateImage(c);
    UIImage *img = [UIImage imageWithCGImage:cg scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(cg);
    CGContextRelease(c);
    return img;
}

// Scale to fill `rect`, cropping the long side (covers are usually square already).
static void PLDrawFill(CGContextRef c, CGImageRef img, CGRect rect) {
    CGFloat iw = CGImageGetWidth(img), ih = CGImageGetHeight(img);
    CGFloat s = MAX(rect.size.width / iw, rect.size.height / ih);
    CGRect r = CGRectMake(CGRectGetMidX(rect) - iw * s / 2, CGRectGetMidY(rect) - ih * s / 2, iw * s, ih * s);
    CGContextSaveGState(c);
    CGContextClipToRect(c, rect);
    CGContextDrawImage(c, r, img);
    CGContextRestoreGState(c);
}

// Neutral stand-in: soft grey gradient with a beamed pair of notes.
static void PLDrawPlaceholder(CGContextRef c, CGRect rect, BOOL dark) {
    CGContextSaveGState(c);
    CGContextClipToRect(c, rect);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat top = dark ? 0.30 : 0.93, bottom = dark ? 0.18 : 0.84;
    CGFloat comps[8] = {top, top, top, 1, bottom, bottom, bottom, 1};
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
    // CG's y axis points up: start at the top edge.
    CGContextDrawLinearGradient(c, g, CGPointMake(0, CGRectGetMaxY(rect)), CGPointMake(0, CGRectGetMinY(rect)), 0);
    CGGradientRelease(g);
    CGColorSpaceRelease(cs);

    CGFloat w = rect.size.width, h = rect.size.height, x = rect.origin.x, y = rect.origin.y;
    CGFloat ink = dark ? 0.45 : 0.72;
    CGContextSetRGBFillColor(c, ink, ink, ink, 1);
    CGContextSetRGBStrokeColor(c, ink, ink, ink, 1);
    CGFloat stem = w * 0.035;
    // Positions in a y-up unit square.
    CGPoint h1 = CGPointMake(0.36, 0.34), h2 = CGPointMake(0.62, 0.38);
    CGFloat rx = 0.085, ry = 0.065;
    for (int i = 0; i < 2; i++) {
        CGPoint p = i ? h2 : h1;
        CGContextSaveGState(c);
        CGContextTranslateCTM(c, x + p.x * w, y + p.y * h);
        CGContextRotateCTM(c, 0.35);
        CGContextFillEllipseInRect(c, CGRectMake(-rx * w, -ry * h, 2 * rx * w, 2 * ry * h));
        CGContextRestoreGState(c);
    }
    CGFloat s1x = x + (h1.x + rx * 0.86) * w, s2x = x + (h2.x + rx * 0.86) * w;
    CGContextSetLineWidth(c, stem);
    CGContextMoveToPoint(c, s1x, y + (h1.y + 0.02) * h); CGContextAddLineToPoint(c, s1x, y + 0.70 * h);
    CGContextMoveToPoint(c, s2x, y + (h2.y + 0.02) * h); CGContextAddLineToPoint(c, s2x, y + 0.74 * h);
    CGContextStrokePath(c);
    CGContextSetLineWidth(c, stem * 2.6);
    CGContextSetLineCap(c, kCGLineCapButt);
    CGContextMoveToPoint(c, s1x - stem / 2, y + 0.69 * h);
    CGContextAddLineToPoint(c, s2x + stem / 2, y + 0.73 * h);
    CGContextStrokePath(c);
    CGContextRestoreGState(c);
}

// Caller releases. (Built by hand: CGPathCreateWithRoundedRect is iOS 7+.)
static CGPathRef PLRoundPathCreate(CGRect r, CGFloat rad) {
    CGMutablePathRef p = CGPathCreateMutable();
    CGFloat x0 = CGRectGetMinX(r), x1 = CGRectGetMaxX(r), y0 = CGRectGetMinY(r), y1 = CGRectGetMaxY(r);
    rad = MIN(rad, MIN(r.size.width, r.size.height) / 2);
    CGPathMoveToPoint(p, NULL, x0 + rad, y0);
    CGPathAddArcToPoint(p, NULL, x1, y0, x1, y1, rad);
    CGPathAddArcToPoint(p, NULL, x1, y1, x0, y1, rad);
    CGPathAddArcToPoint(p, NULL, x0, y1, x0, y0, rad);
    CGPathAddArcToPoint(p, NULL, x0, y0, x1, y0, rad);
    CGPathCloseSubpath(p);
    return p;
}

static UIImage *PLRenderRounded(CGImageRef src, CGFloat side, CGFloat scale, BOOL circle) {
    size_t px = (size_t)lround(side * scale);
    CGContextRef c = PLBitmap(px, px);
    CGRect r = CGRectMake(0, 0, px, px);
    CGFloat radius = circle ? px / 2.0 : [PLArtwork cornerRadiusForSide:side] * scale;
    CGPathRef path = PLRoundPathCreate(r, radius);
    CGContextAddPath(c, path);
    CGContextClip(c);
    CGPathRelease(path);
    if (src) PLDrawFill(c, src, r); else PLDrawPlaceholder(c, r, NO);
    // A faint inner keyline so white covers don't melt into the white page.
    CGPathRef inner = PLRoundPathCreate(CGRectInset(r, 0.5, 0.5), MAX(0, radius - 0.5));
    CGContextAddPath(c, inner);
    CGPathRelease(inner);
    CGContextSetRGBStrokeColor(c, 0, 0, 0, 0.08);
    CGContextSetLineWidth(c, 1);
    CGContextStrokePath(c);
    return PLFinish(c, scale);
}

static UIImage *PLRenderBlur(CGImageRef src) {
    // Render tiny, blur hard, darken. The view scales it up to full screen; a blurred
    // field is smooth, so bilinear upscaling shows no blocks, and it costs ~16 KB.
    const size_t px = 64;
    CGContextRef c = PLBitmap(px, px);
    CGRect r = CGRectMake(0, 0, px, px);
    if (src) PLDrawFill(c, src, r); else PLDrawPlaceholder(c, r, YES);

    vImage_Buffer a = { CGBitmapContextGetData(c), px, px, CGBitmapContextGetBytesPerRow(c) };
    void *tmp = malloc(a.rowBytes * px);
    vImage_Buffer b = { tmp, px, px, a.rowBytes };
    // Three box passes approximate a Gaussian.
    for (int pass = 0; pass < 3; pass++) {
        vImageBoxConvolve_ARGB8888(&a, &b, NULL, 0, 0, 11, 11, NULL, kvImageEdgeExtend);
        memcpy(a.data, b.data, a.rowBytes * px);
    }
    free(tmp);
    CGContextSetRGBFillColor(c, 0, 0, 0, 0.32);
    CGContextFillRect(c, r);
    return PLFinish(c, 1);
}

static UIImage *PLRenderCoverFlow(CGImageRef src, CGFloat side, CGFloat scale) {
    size_t p = (size_t)lround(side * scale);
    size_t refl = (size_t)lround(p * PLCoverFlowReflection);
    size_t border = (size_t)PLCoverFlowBorderPx;
    size_t w = p + 2 * border, h = p + refl + 2 * border;
    CGContextRef c = PLBitmap(w, h);
    CGRect cover = CGRectMake(border, border + refl, p, p);   // y-up: reflection sits below the cover
    CGRect reflRect = CGRectMake(border, border, p, refl);

    // Reflection: the cover mirrored about its bottom edge, faded out with a destination-in gradient.
    CGContextSaveGState(c);
    CGContextClipToRect(c, reflRect);
    CGContextTranslateCTM(c, 0, 2 * CGRectGetMinY(cover));
    CGContextScaleCTM(c, 1, -1);
    if (src) PLDrawFill(c, src, cover); else PLDrawPlaceholder(c, cover, YES);
    CGContextRestoreGState(c);

    CGContextSaveGState(c);
    CGContextClipToRect(c, reflRect);
    CGContextSetBlendMode(c, kCGBlendModeDestinationIn);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat comps[8] = {1, 1, 1, 0.36, 1, 1, 1, 0};
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, NULL, 2);
    CGContextDrawLinearGradient(c, g, CGPointMake(0, CGRectGetMaxY(reflRect)), CGPointMake(0, CGRectGetMinY(reflRect)), 0);
    CGGradientRelease(g);
    CGColorSpaceRelease(cs);
    CGContextRestoreGState(c);

    if (src) PLDrawFill(c, src, cover); else PLDrawPlaceholder(c, cover, YES);
    return PLFinish(c, scale);
}

#pragma mark - Loader

@interface PLArtRequest : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, strong) MPMediaItemArtwork *artwork;
@property (nonatomic) PLArtStyle style;
@property (nonatomic) CGFloat side;
@end
@implementation PLArtRequest
@end

@implementation PLArtwork {
    NSCache *_cache;            // lists, grid, now playing
    NSCache *_flowCache;        // big cover flow bitmaps, purged on leaving landscape
    NSMutableDictionary *_waiters;   // key -> [blocks]; main thread only
    NSMutableArray *_stack;          // pending requests, newest last
    BOOL _busy;
    dispatch_queue_t _queue;
    CGFloat _scale;
}

+ (instancetype)shared {
    static PLArtwork *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [PLArtwork new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _cache = [NSCache new];
        _cache.totalCostLimit = 10 * 1024 * 1024;
        _flowCache = [NSCache new];
        _flowCache.totalCostLimit = 14 * 1024 * 1024;
        _waiters = [NSMutableDictionary dictionary];
        _stack = [NSMutableArray array];
        _queue = dispatch_queue_create("music.artwork", DISPATCH_QUEUE_SERIAL);
        _scale = [UIScreen mainScreen].scale;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(memoryWarning)
                                                     name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (void)memoryWarning {
    [_flowCache removeAllObjects];
    [_cache removeAllObjects];
}

+ (CGFloat)cornerRadiusForSide:(CGFloat)side {
    return MIN(8, MAX(3, roundf(side * 0.03)));
}

- (NSString *)keyFor:(MPMediaItem *)item style:(PLArtStyle)style side:(CGFloat)side {
    unsigned long long pid = [[item valueForProperty:MPMediaItemPropertyAlbumPersistentID] unsignedLongLongValue];
    if (!pid) pid = [[item valueForProperty:MPMediaItemPropertyPersistentID] unsignedLongLongValue];
    return [NSString stringWithFormat:@"%llx:%ld:%.0f", pid, (long)style, side];
}

- (NSCache *)cacheFor:(PLArtStyle)style { return style == PLArtCoverFlow ? _flowCache : _cache; }

- (UIImage *)cachedArtFor:(MPMediaItem *)item style:(PLArtStyle)style side:(CGFloat)side {
    if (!item) return nil;
    return [[self cacheFor:style] objectForKey:[self keyFor:item style:style side:side]];
}

- (void)artFor:(MPMediaItem *)item style:(PLArtStyle)style side:(CGFloat)side completion:(PLArtBlock)done {
    if (!item) { done([self placeholderWithStyle:style side:side]); return; }
    NSString *key = [self keyFor:item style:style side:side];
    UIImage *hit = [[self cacheFor:style] objectForKey:key];
    if (hit) { done(hit); return; }

    NSMutableArray *w = _waiters[key];
    if (w) {
        [w addObject:[done copy]];
        // Already queued: move it to the top so what's on screen now wins.
        NSUInteger i = [_stack indexOfObjectPassingTest:^BOOL(PLArtRequest *r, NSUInteger idx, BOOL *stop) { return [r.key isEqualToString:key]; }];
        if (i != NSNotFound) { id r = _stack[i]; [_stack removeObjectAtIndex:i]; [_stack addObject:r]; }
        return;
    }
    _waiters[key] = [NSMutableArray arrayWithObject:[done copy]];
    PLArtRequest *r = [PLArtRequest new];
    r.key = key;
    r.artwork = [item valueForProperty:MPMediaItemPropertyArtwork];
    r.style = style;
    r.side = side;
    [_stack addObject:r];
    // Rows flicked past long ago aren't worth decoding; their cells re-ask if they come back.
    while (_stack.count > 48) {
        PLArtRequest *old = _stack[0];
        [_stack removeObjectAtIndex:0];
        [_waiters removeObjectForKey:old.key];
    }
    [self pump];
}

- (void)pump {
    if (_busy || !_stack.count) return;
    _busy = YES;
    PLArtRequest *r = [_stack lastObject];
    [_stack removeLastObject];
    CGFloat scale = _scale;
    dispatch_async(_queue, ^{
        UIImage *out;
        @autoreleasepool {
            CGFloat px = r.style == PLArtBlur ? 128 : r.side * scale;
            UIImage *src = [r.artwork imageWithSize:CGSizeMake(px, px)];
            CGImageRef cg = src.CGImage;
            switch (r.style) {
                case PLArtRounded:   out = PLRenderRounded(cg, r.side, scale, NO); break;
                case PLArtCircle:    out = PLRenderRounded(cg, r.side, scale, YES); break;
                case PLArtBlur:      out = PLRenderBlur(cg); break;
                case PLArtCoverFlow: out = PLRenderCoverFlow(cg, r.side, scale); break;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            NSUInteger cost = (NSUInteger)(out.size.width * out.size.height * out.scale * out.scale * 4);
            [[self cacheFor:r.style] setObject:out forKey:r.key cost:cost];
            NSArray *blocks = self->_waiters[r.key];
            [self->_waiters removeObjectForKey:r.key];
            for (PLArtBlock b in blocks) b(out);
            self->_busy = NO;
            [self pump];
        });
    });
}

- (UIImage *)placeholderWithStyle:(PLArtStyle)style side:(CGFloat)side {
    NSString *key = [NSString stringWithFormat:@"placeholder:%ld:%.0f", (long)style, side];
    NSCache *cache = [self cacheFor:style];
    UIImage *img = [cache objectForKey:key];
    if (img) return img;
    switch (style) {
        case PLArtRounded:   img = PLRenderRounded(NULL, side, _scale, NO); break;
        case PLArtCircle:    img = PLRenderRounded(NULL, side, _scale, YES); break;
        case PLArtBlur:      img = PLRenderBlur(NULL); break;
        case PLArtCoverFlow: img = PLRenderCoverFlow(NULL, side, _scale); break;
    }
    [cache setObject:img forKey:key];
    return img;
}

- (void)purgeCoverFlow {
    [_flowCache removeAllObjects];
}

@end
