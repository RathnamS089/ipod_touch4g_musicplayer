#import "PLRootViewController.h"
#import "PLTheme.h"
#import "PLArtwork.h"
#import "PLLibrary.h"
#import "PLLibraryViewController.h"
#import "PLNowPlayingViewController.h"
#import "PLEQViewController.h"
#import "PLCoverFlowViewController.h"
#import "../PLPlayer.h"

#pragma mark - Mini player

@interface PLMiniPlayer : UIView
@property (nonatomic, copy) void (^onOpen)(void);
- (void)refresh;
- (void)tick;
@end

@implementation PLMiniPlayer {
    UIImageView *_art;
    UILabel *_title, *_artist;
    UIButton *_play, *_next;
    CALayer *_progress;
    NSNumber *_artKey;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor colorWithWhite:0.975 alpha:1];
        [self addSubview:[PLTheme hairlineWithFrame:CGRectMake(0, 0, frame.size.width, 1)]];
        _progress = [CALayer layer];
        _progress.backgroundColor = [PLTheme accent].CGColor;
        _progress.anchorPoint = CGPointZero;
        _progress.actions = @{ @"bounds": [NSNull null] };
        [self.layer addSublayer:_progress];

        _art = [[UIImageView alloc] initWithFrame:CGRectMake(12, 8, 42, 42)];
        _art.layer.shadowColor = [UIColor blackColor].CGColor;
        _art.layer.shadowOpacity = 0.15;
        _art.layer.shadowRadius = 3;
        _art.layer.shadowOffset = CGSizeMake(0, 1);
        _art.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_art.bounds cornerRadius:[PLArtwork cornerRadiusForSide:42]].CGPath;
        [self addSubview:_art];

        CGFloat w = frame.size.width;
        _title = [PLTheme labelWithFont:[PLTheme regular:15] color:[PLTheme text]];
        _title.frame = CGRectMake(66, 11, w - 66 - 100, 19);
        _artist = [PLTheme labelWithFont:[PLTheme regular:13] color:[PLTheme secondaryText]];
        _artist.frame = CGRectMake(66, 30, w - 66 - 100, 17);
        [self addSubview:_title];
        [self addSubview:_artist];

        _play = [self button:PLIconPlay action:@selector(playTapped)];
        _play.frame = CGRectMake(w - 96, 7, 44, 44);
        _next = [self button:PLIconNext action:@selector(nextTapped)];
        _next.frame = CGRectMake(w - 52, 7, 44, 44);

        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(open)]];
        UISwipeGestureRecognizer *up = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(open)];
        up.direction = UISwipeGestureRecognizerDirectionUp;
        [self addGestureRecognizer:up];
    }
    return self;
}

- (UIButton *)button:(PLIcon)icon action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b setImage:[PLTheme icon:icon size:24 color:[PLTheme text]] forState:UIControlStateNormal];
    [b setImage:[PLTheme icon:icon size:24 color:[PLTheme tertiaryText]] forState:UIControlStateHighlighted];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:b];
    return b;
}

- (void)open { if (_onOpen) _onOpen(); }
- (void)playTapped { [[PLPlayer shared] togglePlayPause]; }
- (void)nextTapped { [[PLPlayer shared] next]; }

- (void)refresh {
    PLPlayer *p = [PLPlayer shared];
    MPMediaItem *item = p.nowPlayingItem;
    _title.text = item ? [PLLibrary titleOf:item] : nil;
    _artist.text = item ? [PLLibrary artistOf:item] : nil;
    PLIcon icon = p.playing ? PLIconPause : PLIconPlay;
    [_play setImage:[PLTheme icon:icon size:24 color:[PLTheme text]] forState:UIControlStateNormal];
    [_play setImage:[PLTheme icon:icon size:24 color:[PLTheme tertiaryText]] forState:UIControlStateHighlighted];

    NSNumber *key = [item valueForProperty:MPMediaItemPropertyAlbumPersistentID] ?: @0;
    if (![key isEqual:_artKey]) {
        _artKey = key;
        PLArtwork *aw = [PLArtwork shared];
        _art.image = [aw cachedArtFor:item style:PLArtRounded side:42] ?: [aw placeholderWithStyle:PLArtRounded side:42];
        [aw artFor:item style:PLArtRounded side:42 completion:^(UIImage *image) {
            if ([key isEqual:self->_artKey]) self->_art.image = image;
        }];
    }
    [self tick];
}

- (void)tick {
    PLPlayer *p = [PLPlayer shared];
    CGFloat frac = p.duration > 0 ? MIN(1, p.currentTime / p.duration) : 0;
    _progress.frame = CGRectMake(0, 0, roundf(frac * self.bounds.size.width), 2);
}

@end

#pragma mark - Navigation controller

// Portrait only; the root decides when Cover Flow takes over.
@interface PLNavigationController : UINavigationController
@end

@implementation PLNavigationController
- (BOOL)shouldAutorotate { return NO; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskPortrait; }
@end

#pragma mark - Root

@implementation PLRootViewController {
    PLNavigationController *_nav;
    PLMiniPlayer *_mini;
    PLNowPlayingViewController *_nowPlaying;
    BOOL _nowPlayingShown;
    NSTimer *_clock;
}

- (BOOL)shouldAutorotate { return NO; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskPortrait; }

- (void)loadView {
    UIView *v = [[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame];
    v.backgroundColor = [PLTheme background];
    self.view = v;
    CGFloat w = v.bounds.size.width, h = v.bounds.size.height;

    _nav = [[PLNavigationController alloc] initWithRootViewController:[PLLibraryViewController new]];
    [PLTheme styleNavigationBar:_nav.navigationBar];
    [self addChildViewController:_nav];
    _nav.view.frame = v.bounds;
    _nav.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [v addSubview:_nav.view];
    [_nav didMoveToParentViewController:self];

    _mini = [[PLMiniPlayer alloc] initWithFrame:CGRectMake(0, h - PLMiniHeight, w, PLMiniHeight)];
    _mini.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    __weak PLRootViewController *weak = self;
    _mini.onOpen = ^{ [weak showNowPlaying]; };
    [v addSubview:_mini];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(playerChanged) name:PLPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(playerChanged) name:PLPlayerStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(orientationChanged) name:UIDeviceOrientationDidChangeNotification object:nil];
    [[UIDevice currentDevice] beginGeneratingDeviceOrientationNotifications];
    _clock = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(tick) userInfo:nil repeats:YES];
    [self playerChanged];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self becomeFirstResponder];
}

- (BOOL)canBecomeFirstResponder { return YES; }
- (void)remoteControlReceivedWithEvent:(UIEvent *)event { [[PLPlayer shared] handleRemoteControlEvent:event]; }

- (void)tick { if (!_mini.hidden) [_mini tick]; }

- (void)playerChanged {
    MPMediaItem *item = [PLPlayer shared].nowPlayingItem;
    if (item) [PLLibrary noteItemPlayed:item];
    BOOL hasItem = item != nil;
    // The library stops above the mini player rather than running under it: no blur on iOS 6,
    // so overlapping content would just look muddy.
    CGFloat h = self.view.bounds.size.height;
    _mini.hidden = !hasItem;
    _nav.view.frame = CGRectMake(0, 0, self.view.bounds.size.width, hasItem ? h - PLMiniHeight : h);
    [_mini refresh];
}

#pragma mark Now Playing sheet

- (PLNowPlayingViewController *)nowPlaying {
    if (_nowPlaying) return _nowPlaying;
    _nowPlaying = [PLNowPlayingViewController new];
    __weak PLRootViewController *weak = self;
    _nowPlaying.onClose = ^(CGFloat v) { [weak hideNowPlayingWithVelocity:v]; };
    _nowPlaying.onDrag = ^(CGFloat dy) { [weak dragNowPlaying:dy]; };
    _nowPlaying.onEQ = ^{ [weak showEQ]; };
    [self addChildViewController:_nowPlaying];
    _nowPlaying.view.frame = CGRectOffset(self.view.bounds, 0, self.view.bounds.size.height);
    _nowPlaying.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_nowPlaying.view];
    [_nowPlaying didMoveToParentViewController:self];
    return _nowPlaying;
}

- (void)showNowPlaying {
    if (![PLPlayer shared].nowPlayingItem || _nowPlayingShown) return;
    _nowPlayingShown = YES;
    PLNowPlayingViewController *np = [self nowPlaying];
    np.view.frame = CGRectOffset(self.view.bounds, 0, self.view.bounds.size.height);
    [np setVisible:YES];
    [[UIApplication sharedApplication] setStatusBarStyle:UIStatusBarStyleBlackOpaque animated:YES];
    [UIView animateWithDuration:0.42 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ np.view.frame = self.view.bounds; } completion:nil];
}

- (void)dragNowPlaying:(CGFloat)dy {
    UIView *v = _nowPlaying.view;
    if (dy < 0) {   // released short of closing: settle back up
        [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            v.frame = self.view.bounds;
        } completion:nil];
        return;
    }
    v.frame = CGRectOffset(self.view.bounds, 0, dy);
}

- (void)hideNowPlayingWithVelocity:(CGFloat)velocity {
    if (!_nowPlayingShown) return;
    _nowPlayingShown = NO;
    UIView *v = _nowPlaying.view;
    CGFloat h = self.view.bounds.size.height, remaining = h - v.frame.origin.y;
    // Carry the finger's speed into the slide so the hand-off feels continuous.
    NSTimeInterval d = velocity > 0 ? MAX(0.16, MIN(0.4, remaining / velocity)) : 0.36;
    [[UIApplication sharedApplication] setStatusBarStyle:UIStatusBarStyleDefault animated:YES];
    [UIView animateWithDuration:d delay:0 options:velocity > 0 ? UIViewAnimationOptionCurveLinear : UIViewAnimationOptionCurveEaseIn
                     animations:^{ v.frame = CGRectOffset(self.view.bounds, 0, h); }
                     completion:^(BOOL done) { [self->_nowPlaying setVisible:NO]; }];
}

- (void)showEQ {
    PLEQViewController *eq = [PLEQViewController new];
    eq.modalTransitionStyle = UIModalTransitionStyleCoverVertical;
    [self presentViewController:eq animated:YES completion:nil];
}

#pragma mark Cover Flow on rotation

- (void)orientationChanged {
    UIDeviceOrientation o = [UIDevice currentDevice].orientation;
    UIViewController *presented = self.presentedViewController;
    BOOL coverFlowUp = [presented isKindOfClass:[PLCoverFlowViewController class]];
    if (UIDeviceOrientationIsLandscape(o) && !presented) {
        PLCoverFlowViewController *cf = [PLCoverFlowViewController new];
        cf.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
        [self presentViewController:cf animated:YES completion:nil];
    } else if (o == UIDeviceOrientationPortrait && coverFlowUp && !presented.isBeingPresented) {
        [self dismissViewControllerAnimated:YES completion:^{
            // Restore the status bar the sheet underneath expects.
            [[UIApplication sharedApplication] setStatusBarStyle:self->_nowPlayingShown ? UIStatusBarStyleBlackOpaque
                                                                                        : UIStatusBarStyleDefault animated:NO];
            // Turned sideways again while it was closing: open it again.
            if (UIDeviceOrientationIsLandscape([UIDevice currentDevice].orientation)) [self orientationChanged];
        }];
    }
}

@end
