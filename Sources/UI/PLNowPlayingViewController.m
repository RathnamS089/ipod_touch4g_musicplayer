#import "PLNowPlayingViewController.h"
#import <MediaPlayer/MediaPlayer.h>
#import "PLTheme.h"
#import "PLArtwork.h"
#import "PLLibrary.h"
#import "PLScrubber.h"
#import "../PLPlayer.h"

static const CGFloat kPausedScale = 0.84;

@interface PLNowPlayingViewController () <UIGestureRecognizerDelegate>
@end

@implementation PLNowPlayingViewController {
    UIImageView *_backdrop, *_backdropNext;
    UIView *_artHolder;          // carries the shadow and the play/pause scale
    UIImageView *_art;
    CGFloat _artSide;
    PLScrubber *_scrubber;
    UILabel *_title, *_subtitle;
    UIButton *_close, *_eq, *_prev, *_play, *_next, *_shuffle, *_repeat;
    UIView *_grabber;
    MPVolumeView *_volume;
    UIImageView *_volLow, *_volHigh;
    NSTimer *_clock;
    NSNumber *_shownItem;
    BOOL _visible;
}

- (void)loadView {
    UIView *v = [[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame];
    v.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1];
    v.clipsToBounds = YES;
    self.view = v;

    _backdrop = [UIImageView new];
    _backdropNext = [UIImageView new];
    for (UIImageView *b in @[_backdrop, _backdropNext]) {
        b.contentMode = UIViewContentModeScaleAspectFill;
        b.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        b.frame = v.bounds;
        [v addSubview:b];
    }
    _backdropNext.alpha = 0;

    _grabber = [UIView new];
    _grabber.backgroundColor = [UIColor colorWithWhite:1 alpha:0.35];
    _grabber.layer.cornerRadius = 2.5;
    [v addSubview:_grabber];

    _close = [self iconButton:PLIconChevronDown size:26 action:@selector(closeTapped)];
    _close.alpha = 0.8;

    _eq = [UIButton buttonWithType:UIButtonTypeCustom];
    [_eq setTitle:@"EQ" forState:UIControlStateNormal];
    _eq.titleLabel.font = [PLTheme bold:12];
    [_eq setTitleColor:[UIColor colorWithWhite:1 alpha:0.85] forState:UIControlStateNormal];
    [_eq setTitleColor:[UIColor colorWithWhite:1 alpha:0.3] forState:UIControlStateHighlighted];
    _eq.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.45].CGColor;
    _eq.layer.borderWidth = 1;
    _eq.layer.cornerRadius = 6;
    [_eq addTarget:self action:@selector(eqTapped) forControlEvents:UIControlEventTouchUpInside];
    [v addSubview:_eq];

    _artHolder = [UIView new];
    _artHolder.layer.shadowColor = [UIColor blackColor].CGColor;
    _artHolder.layer.shadowOpacity = 0.45;
    _artHolder.layer.shadowRadius = 18;
    _artHolder.layer.shadowOffset = CGSizeMake(0, 12);
    _art = [UIImageView new];
    [_artHolder addSubview:_art];
    [v addSubview:_artHolder];

    _scrubber = [PLScrubber new];
    [_scrubber addTarget:self action:@selector(scrubbed) forControlEvents:UIControlEventValueChanged];
    [v addSubview:_scrubber];

    _title = [PLTheme labelWithFont:[PLTheme medium:20] color:[UIColor whiteColor]];
    _subtitle = [PLTheme labelWithFont:[PLTheme regular:16] color:[UIColor colorWithWhite:1 alpha:0.62]];
    for (UILabel *l in @[_title, _subtitle]) {
        l.textAlignment = NSTextAlignmentCenter;
        l.lineBreakMode = NSLineBreakByTruncatingTail;
        [v addSubview:l];
    }

    _prev = [self iconButton:PLIconPrevious size:32 action:@selector(prevTapped)];
    _play = [self iconButton:PLIconPlay size:44 action:@selector(playTapped)];
    _next = [self iconButton:PLIconNext size:32 action:@selector(nextTapped)];
    _shuffle = [self iconButton:PLIconShuffle size:20 action:@selector(shuffleTapped)];
    _repeat = [self iconButton:PLIconRepeat size:20 action:@selector(repeatTapped)];
    for (UIButton *b in @[_shuffle, _repeat]) b.layer.cornerRadius = 6;

    _volume = [MPVolumeView new];
    _volume.showsRouteButton = NO;
    [_volume setMinimumVolumeSliderImage:[self trackImage:0.85] forState:UIControlStateNormal];
    [_volume setMaximumVolumeSliderImage:[self trackImage:0.22] forState:UIControlStateNormal];
    [_volume setVolumeThumbImage:[self thumbImage] forState:UIControlStateNormal];
    [v addSubview:_volume];
    _volLow = [[UIImageView alloc] initWithImage:[PLTheme icon:PLIconSpeakerLow size:16 color:[UIColor colorWithWhite:1 alpha:0.6]]];
    _volHigh = [[UIImageView alloc] initWithImage:[PLTheme icon:PLIconSpeakerHigh size:16 color:[UIColor colorWithWhite:1 alpha:0.6]]];
    [v addSubview:_volLow];
    [v addSubview:_volHigh];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    pan.delegate = self;
    [v addGestureRecognizer:pan];
}

- (UIButton *)iconButton:(PLIcon)icon size:(CGFloat)size action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b setImage:[PLTheme icon:icon size:size color:[UIColor whiteColor]] forState:UIControlStateNormal];
    [b setImage:[PLTheme icon:icon size:size color:[UIColor colorWithWhite:1 alpha:0.35]] forState:UIControlStateHighlighted];
    b.adjustsImageWhenHighlighted = NO;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b];
    return b;
}

- (UIImage *)trackImage:(CGFloat)alpha {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(7, 3), NO, 0);
    [[UIColor colorWithWhite:1 alpha:alpha] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 7, 3) cornerRadius:1.5] fill];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img resizableImageWithCapInsets:UIEdgeInsetsMake(0, 3, 0, 3)];
}

- (UIImage *)thumbImage {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGContextSetShadowWithColor(c, CGSizeMake(0, 1), 3, [UIColor colorWithWhite:0 alpha:0.35].CGColor);
    [[UIColor whiteColor] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(5, 4, 14, 14)] fill];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

#pragma mark Layout
// Controls are anchored to the bottom; the art takes whatever height is left above them.

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, H = self.view.bounds.size.height, cx = w / 2;
    _grabber.frame = CGRectMake(cx - 18, 7, 36, 5);
    _close.frame = CGRectMake(4, 0, 44, 40);
    _eq.frame = CGRectMake(w - PLMargin - 36, 10, 36, 22);

    _volume.frame = CGRectMake(48, H - 32, w - 96, 23);
    _volLow.center = CGPointMake(30, H - 20);
    _volHigh.center = CGPointMake(w - 30, H - 20);

    CGFloat ty = H - 74;
    _play.frame = CGRectMake(cx - 32, ty - 28, 64, 56);
    _prev.frame = CGRectMake(cx - 32 - 80, ty - 28, 64, 56);
    _next.frame = CGRectMake(cx - 32 + 80, ty - 28, 64, 56);
    _shuffle.frame = CGRectMake(14, ty - 16, 34, 32);
    _repeat.frame = CGRectMake(w - 14 - 34, ty - 16, 34, 32);

    _subtitle.frame = CGRectMake(PLMargin, H - 124, w - 2 * PLMargin, 20);
    _title.frame = CGRectMake(PLMargin, H - 150, w - 2 * PLMargin, 25);
    _scrubber.frame = CGRectMake(24, H - 192, w - 48, 36);

    CGFloat top = 38, bottom = H - 200;
    CGFloat side = floorf(MIN(w - 64, bottom - top));
    if (side != _artSide) {
        _artSide = side;
        _shownItem = nil;    // re-render art at the new size
    }
    // Set bounds/center, not frame: the holder carries a scale transform.
    _artHolder.bounds = CGRectMake(0, 0, side, side);
    _artHolder.center = CGPointMake(cx, top + (bottom - top) / 2);
    _art.frame = _artHolder.bounds;
    _artHolder.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_artHolder.bounds
                                                             cornerRadius:[PLArtwork cornerRadiusForSide:side]].CGPath;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(trackChanged) name:PLPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(stateChanged) name:PLPlayerStateDidChangeNotification object:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)setVisible:(BOOL)visible {
    _visible = visible;
    [_clock invalidate];
    _clock = nil;
    if (visible) {
        [self.view layoutIfNeeded];
        [self trackChanged];
        [self stateChanged];
        _clock = [NSTimer scheduledTimerWithTimeInterval:0.25 target:self selector:@selector(tick) userInfo:nil repeats:YES];
    }
}

#pragma mark Updates

- (void)trackChanged {
    if (!_visible) return;
    PLPlayer *p = [PLPlayer shared];
    MPMediaItem *item = p.nowPlayingItem;
    _title.text = item ? [PLLibrary titleOf:item] : @"Not Playing";
    NSString *album = [item valueForProperty:MPMediaItemPropertyAlbumTitle];
    NSString *artist = item ? [PLLibrary artistOf:item] : @"";
    _subtitle.text = album.length ? [NSString stringWithFormat:@"%@ — %@", artist, album] : artist;
    _scrubber.duration = p.duration;
    _scrubber.value = p.currentTime;

    NSNumber *key = [item valueForProperty:MPMediaItemPropertyAlbumPersistentID] ?: @(-1);
    if ([key isEqual:_shownItem]) return;     // same album: keep the art, no flicker
    BOOL first = _shownItem == nil;
    _shownItem = key;

    PLArtwork *aw = [PLArtwork shared];
    __weak PLNowPlayingViewController *weak = self;
    [aw artFor:item style:PLArtRounded side:_artSide completion:^(UIImage *image) {
        PLNowPlayingViewController *s = weak;
        if (!s || ![s->_shownItem isEqual:key]) return;
        if (!first) {
            CATransition *fade = [CATransition animation];
            fade.duration = 0.3;
            [s->_art.layer addAnimation:fade forKey:@"fade"];
        }
        s->_art.image = image;
    }];
    [aw artFor:item style:PLArtBlur side:0 completion:^(UIImage *image) {
        PLNowPlayingViewController *s = weak;
        if (!s || ![s->_shownItem isEqual:key]) return;
        [s crossfadeBackdrop:image animated:!first];
    }];
}

- (void)crossfadeBackdrop:(UIImage *)image animated:(BOOL)animated {
    if (!animated) { _backdrop.image = image; return; }
    _backdropNext.image = image;
    [UIView animateWithDuration:0.45 animations:^{ self->_backdropNext.alpha = 1; } completion:^(BOOL done) {
        self->_backdrop.image = image;
        self->_backdropNext.alpha = 0;
    }];
}

- (void)stateChanged {
    if (!_visible) return;
    PLPlayer *p = [PLPlayer shared];
    PLIcon icon = p.playing ? PLIconPause : PLIconPlay;
    [_play setImage:[PLTheme icon:icon size:44 color:[UIColor whiteColor]] forState:UIControlStateNormal];
    [_play setImage:[PLTheme icon:icon size:44 color:[UIColor colorWithWhite:1 alpha:0.35]] forState:UIControlStateHighlighted];

    // The cover steps back when paused and comes forward on play, on a spring.
    CGFloat target = p.playing || !p.nowPlayingItem ? 1 : kPausedScale;
    CGFloat now = [[_artHolder.layer valueForKeyPath:@"transform.scale.x"] floatValue];
    if (fabs(now - target) > 0.001) [PLTheme springLayer:_artHolder.layer toScale:target];
    _artHolder.layer.shadowOpacity = p.playing ? 0.45 : 0.25;

    [self styleToggle:_shuffle on:p.shuffle icon:PLIconShuffle];
    [self styleToggle:_repeat on:p.repeatMode != PLRepeatOff icon:p.repeatMode == PLRepeatOne ? PLIconRepeatOne : PLIconRepeat];
}

- (void)styleToggle:(UIButton *)b on:(BOOL)on icon:(PLIcon)icon {
    UIColor *c = on ? [PLTheme accent] : [UIColor colorWithWhite:1 alpha:0.75];
    [b setImage:[PLTheme icon:icon size:20 color:c] forState:UIControlStateNormal];
    b.backgroundColor = on ? [UIColor colorWithWhite:1 alpha:0.92] : [UIColor clearColor];
}

- (void)tick {
    PLPlayer *p = [PLPlayer shared];
    _scrubber.duration = p.duration;
    _scrubber.value = p.currentTime;
}

#pragma mark Actions

- (void)playTapped { [[PLPlayer shared] togglePlayPause]; }
- (void)prevTapped { [[PLPlayer shared] previous]; }
- (void)nextTapped { [[PLPlayer shared] next]; }
- (void)scrubbed { [[PLPlayer shared] seekTo:_scrubber.value]; }
- (void)closeTapped { if (_onClose) _onClose(0); }
- (void)eqTapped { if (_onEQ) _onEQ(); }

- (void)shuffleTapped {
    PLPlayer *p = [PLPlayer shared];
    p.shuffle = !p.shuffle;
    [self stateChanged];
}

- (void)repeatTapped {
    PLPlayer *p = [PLPlayer shared];
    p.repeatMode = (p.repeatMode + 1) % 3;
    [self stateChanged];
}

#pragma mark Drag to dismiss

- (BOOL)gestureRecognizerShouldBegin:(UIPanGestureRecognizer *)g {
    // Only a mostly-downward drag that doesn't start on the scrubber or volume.
    CGPoint p = [g locationInView:self.view];
    if (CGRectContainsPoint(CGRectInset(_scrubber.frame, -10, -16), p) || CGRectContainsPoint(CGRectInset(_volume.frame, 0, -10), p)) return NO;
    CGPoint v = [g velocityInView:self.view];
    return v.y > 0 && fabs(v.y) > fabs(v.x);
}

- (void)panned:(UIPanGestureRecognizer *)g {
    CGFloat dy = MAX(0, [g translationInView:self.view.superview].y);
    switch (g.state) {
        case UIGestureRecognizerStateChanged:
            if (_onDrag) _onDrag(dy);
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled: {
            CGFloat v = [g velocityInView:self.view.superview].y;
            BOOL close = g.state == UIGestureRecognizerStateEnded && (dy > 140 || v > 900);
            if (close && _onClose) _onClose(v);
            else if (_onDrag) _onDrag(-1);    // -1: settle back
            break;
        }
        default: break;
    }
}

@end
