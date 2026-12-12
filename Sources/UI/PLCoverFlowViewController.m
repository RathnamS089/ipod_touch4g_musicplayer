#import "PLCoverFlowViewController.h"
#import "PLCoverFlowView.h"
#import "PLTheme.h"
#import "PLLibrary.h"
#import "PLArtwork.h"
#import "../PLPlayer.h"

static const CGFloat kFlipSide = 236;   // the flipped track list is a bit larger than the cover

@interface PLCoverFlowViewController () <PLCoverFlowDelegate, UITableViewDataSource, UITableViewDelegate>
@end

@implementation PLCoverFlowViewController {
    NSArray *_albums;
    PLCoverFlowView *_flow;
    UILabel *_title, *_artist;
    UIView *_flipHost;              // stands in for the front cover while flipped
    UIImageView *_flipFront;
    UIView *_flipBack;
    UITableView *_tracks;
    MPMediaItemCollection *_flipAlbum;
    BOOL _flipping;
}

- (instancetype)init {
    if ((self = [super init])) {
        self.wantsFullScreenLayout = YES;
        _albums = [PLLibrary allAlbums];
    }
    return self;
}

#pragma mark Orientation (iOS 6: a landscape-only controller presented over the portrait app)

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }

- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation {
    // Device "landscape left" means the home button is on the right: interface landscape right.
    return [UIDevice currentDevice].orientation == UIDeviceOrientationLandscapeRight
        ? UIInterfaceOrientationLandscapeLeft : UIInterfaceOrientationLandscapeRight;
}

#pragma mark View

- (void)loadView {
    CGRect screen = [UIScreen mainScreen].bounds;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, screen.size.height, screen.size.width)];
    v.backgroundColor = [UIColor blackColor];
    self.view = v;

    _flow = [[PLCoverFlowView alloc] initWithFrame:v.bounds];
    _flow.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _flow.delegate = self;
    [v addSubview:_flow];

    _title = [PLTheme labelWithFont:[PLTheme medium:17] color:[UIColor whiteColor]];
    _artist = [PLTheme labelWithFont:[PLTheme regular:14] color:[UIColor colorWithWhite:1 alpha:0.6]];
    for (UILabel *l in @[_title, _artist]) {
        l.textAlignment = NSTextAlignmentCenter;
        l.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
        [v addSubview:l];
    }
    CGFloat w = v.bounds.size.width, h = v.bounds.size.height;
    _title.frame = CGRectMake(40, h - 52, w - 80, 22);
    _artist.frame = CGRectMake(40, h - 29, w - 80, 18);

    // While flipped, a tap anywhere outside the track list turns the cover back.
    UITapGestureRecognizer *outside = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tappedOutside:)];
    outside.cancelsTouchesInView = NO;
    [v addGestureRecognizer:outside];
}

- (void)tappedOutside:(UITapGestureRecognizer *)g {
    if (_flipHost && !CGRectContainsPoint(_flipHost.frame, [g locationInView:self.view])) [self flipBackToCover];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [_flow reloadData];
    MPMediaItemCollection *current = [PLLibrary albumForItem:[PLPlayer shared].nowPlayingItem];
    NSUInteger start = 0;
    if (current) {
        id pid = [current.representativeItem valueForProperty:MPMediaItemPropertyAlbumPersistentID];
        NSUInteger i = [_albums indexOfObjectPassingTest:^BOOL(MPMediaItemCollection *a, NSUInteger idx, BOOL *stop) {
            return [[a.representativeItem valueForProperty:MPMediaItemPropertyAlbumPersistentID] isEqual:pid];
        }];
        if (i != NSNotFound) start = i;
    }
    [_flow scrollToIndex:start animated:NO];
    [self updateLabels:start animated:NO];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(trackChanged)
                                                 name:PLPlayerTrackDidChangeNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [[UIApplication sharedApplication] setStatusBarHidden:YES withAnimation:UIStatusBarAnimationFade];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [[UIApplication sharedApplication] setStatusBarHidden:NO withAnimation:UIStatusBarAnimationFade];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [[PLArtwork shared] purgeCoverFlow];     // ~7 MB of bitmaps we won't need in portrait
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

#pragma mark Cover Flow delegate

- (NSUInteger)numberOfCoversInCoverFlow:(PLCoverFlowView *)view { return _albums.count; }

- (MPMediaItem *)coverFlow:(PLCoverFlowView *)view itemAtIndex:(NSUInteger)i {
    return [_albums[i] representativeItem];
}

- (void)coverFlow:(PLCoverFlowView *)view didFocusIndex:(NSUInteger)index {
    [self updateLabels:index animated:YES];
}

- (void)updateLabels:(NSUInteger)index animated:(BOOL)animated {
    if (index >= _albums.count) {
        _title.text = @"No Albums";
        _artist.text = @"Sync music with iMazing or iTunes";
        return;
    }
    MPMediaItem *rep = [_albums[index] representativeItem];
    if (animated) {
        CATransition *fade = [CATransition animation];
        fade.duration = 0.15;
        [_title.layer addAnimation:fade forKey:@"fade"];
        [_artist.layer addAnimation:fade forKey:@"fade"];
    }
    _title.text = [PLLibrary albumTitleOf:rep];
    _artist.text = [PLLibrary artistOf:rep];
}

- (void)coverFlow:(PLCoverFlowView *)view didTapCenterIndex:(NSUInteger)index {
    [self flipToTracks:_albums[index]];
}

#pragma mark Flip

- (CGRect)coverRect {
    CGFloat w = self.view.bounds.size.width;
    return CGRectMake(roundf(w / 2 - PLCoverSide / 2), PLCoverCenterY - PLCoverSide / 2, PLCoverSide, PLCoverSide);
}

- (CGRect)flippedRect {
    CGFloat w = self.view.bounds.size.width;
    return CGRectMake(roundf(w / 2 - kFlipSide / 2), roundf(PLCoverCenterY - kFlipSide / 2 + 6), kFlipSide, kFlipSide);
}

- (void)buildFlipBack {
    _flipBack = [[UIView alloc] initWithFrame:CGRectMake(0, 0, kFlipSide, kFlipSide)];
    _flipBack.backgroundColor = [UIColor colorWithWhite:0.11 alpha:1];
    _flipBack.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    UIButton *header = [UIButton buttonWithType:UIButtonTypeCustom];
    header.frame = CGRectMake(0, 0, kFlipSide, 44);
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addTarget:self action:@selector(flipBackToCover) forControlEvents:UIControlEventTouchUpInside];
    UILabel *t = [PLTheme labelWithFont:[PLTheme medium:13] color:[UIColor whiteColor]];
    t.frame = CGRectMake(12, 6, kFlipSide - 24, 17);
    t.text = [PLLibrary albumTitleOf:_flipAlbum.representativeItem];
    UILabel *a = [PLTheme labelWithFont:[PLTheme regular:11] color:[UIColor colorWithWhite:1 alpha:0.55]];
    a.frame = CGRectMake(12, 23, kFlipSide - 24, 15);
    a.text = [PLLibrary artistOf:_flipAlbum.representativeItem];
    [header addSubview:t];
    [header addSubview:a];
    [_flipBack addSubview:header];
    UIView *rule = [[UIView alloc] initWithFrame:CGRectMake(0, 44, kFlipSide, 0.5)];
    rule.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    rule.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_flipBack addSubview:rule];

    _tracks = [[UITableView alloc] initWithFrame:CGRectMake(0, 45, kFlipSide, kFlipSide - 45) style:UITableViewStylePlain];
    _tracks.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tracks.backgroundColor = [UIColor clearColor];
    _tracks.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tracks.rowHeight = 32;
    _tracks.dataSource = self;
    _tracks.delegate = self;
    _tracks.indicatorStyle = UIScrollViewIndicatorStyleWhite;
    [_flipBack addSubview:_tracks];
}

- (void)flipToTracks:(MPMediaItemCollection *)album {
    if (_flipping || _flipHost) return;
    _flipping = YES;
    _flipAlbum = album;

    _flipHost = [[UIView alloc] initWithFrame:[self coverRect]];
    _flipFront = [[UIImageView alloc] initWithFrame:_flipHost.bounds];
    _flipFront.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _flipFront.image = [_flow frontCoverImage];
    [_flipHost addSubview:_flipFront];
    [self.view addSubview:_flipHost];
    [_flow setFrontCoverHidden:YES];
    _flow.userInteractionEnabled = NO;

    [self buildFlipBack];
    _flipBack.frame = _flipHost.bounds;
    [UIView animateWithDuration:0.55 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
        self->_flipHost.frame = [self flippedRect];
        self->_flow.alpha = 0.35;
        self->_title.alpha = self->_artist.alpha = 0;
    } completion:nil];
    [UIView transitionFromView:_flipFront toView:_flipBack duration:0.55
                       options:UIViewAnimationOptionTransitionFlipFromRight | UIViewAnimationOptionCurveEaseInOut
                    completion:^(BOOL done) {
        self->_flipping = NO;
        [self scrollToCurrentTrack];
    }];
}

- (void)flipBackToCover {
    if (_flipping || !_flipHost) return;
    _flipping = YES;
    _flipFront.frame = _flipHost.bounds;
    [UIView animateWithDuration:0.55 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
        self->_flipHost.frame = [self coverRect];
        self->_flow.alpha = 1;
        self->_title.alpha = self->_artist.alpha = 1;
    } completion:nil];
    [UIView transitionFromView:_flipBack toView:_flipFront duration:0.55
                       options:UIViewAnimationOptionTransitionFlipFromLeft | UIViewAnimationOptionCurveEaseInOut
                    completion:^(BOOL done) {
        [self->_flow setFrontCoverHidden:NO];
        self->_flow.userInteractionEnabled = YES;
        [self->_flipHost removeFromSuperview];
        self->_flipHost = nil;
        self->_flipBack = nil;
        self->_tracks = nil;
        self->_flipping = NO;
    }];
}

- (void)scrollToCurrentTrack {
    NSArray *items = _flipAlbum.items;
    for (NSUInteger i = 0; i < items.count; i++) {
        if ([PLLibrary item:items[i] isItem:[PLPlayer shared].nowPlayingItem]) {
            [_tracks scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:i inSection:0]
                           atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
            break;
        }
    }
}

- (void)trackChanged { [_tracks reloadData]; }

#pragma mark Track list

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return _flipAlbum.items.count; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"t"];
    UILabel *num, *title, *time;
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"t"];
        cell.backgroundColor = [UIColor clearColor];
        UIView *sel = [UIView new];
        sel.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
        cell.selectedBackgroundView = sel;
        CGFloat w = kFlipSide;
        num = [PLTheme labelWithFont:[PLTheme regular:12] color:[UIColor colorWithWhite:1 alpha:0.4]];
        num.frame = CGRectMake(6, 8, 22, 16);
        num.textAlignment = NSTextAlignmentRight;
        num.tag = 1;
        title = [PLTheme labelWithFont:[PLTheme regular:13] color:[UIColor whiteColor]];
        title.frame = CGRectMake(36, 7, w - 36 - 50, 18);
        title.tag = 2;
        time = [PLTheme labelWithFont:[PLTheme regular:12] color:[UIColor colorWithWhite:1 alpha:0.4]];
        time.frame = CGRectMake(w - 48, 8, 38, 16);
        time.textAlignment = NSTextAlignmentRight;
        time.tag = 3;
        for (UILabel *l in @[num, title, time]) { l.highlightedTextColor = l.textColor; [cell.contentView addSubview:l]; }
    }
    num = (UILabel *)[cell.contentView viewWithTag:1];
    title = (UILabel *)[cell.contentView viewWithTag:2];
    time = (UILabel *)[cell.contentView viewWithTag:3];

    MPMediaItem *item = _flipAlbum.items[ip.row];
    NSUInteger n = [[item valueForProperty:MPMediaItemPropertyAlbumTrackNumber] unsignedIntegerValue];
    num.text = n ? [NSString stringWithFormat:@"%lu", (unsigned long)n] : @"";
    title.text = [PLLibrary titleOf:item];
    time.text = [PLTheme timeString:[[item valueForProperty:MPMediaItemPropertyPlaybackDuration] doubleValue]];
    BOOL current = [PLLibrary item:item isItem:[PLPlayer shared].nowPlayingItem];
    title.textColor = title.highlightedTextColor = current ? [PLTheme accent] : [UIColor whiteColor];
    // Alternate row tint, like the classic flipped list.
    cell.contentView.backgroundColor = ip.row % 2 ? [UIColor colorWithWhite:1 alpha:0.03] : [UIColor clearColor];
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    [[PLPlayer shared] playItems:_flipAlbum.items startingAt:ip.row];
}

@end
