#import "PLAlbumViewController.h"
#import "PLLibrary.h"
#import "../PLPlayer.h"

static const CGFloat kArt = 136;

@implementation PLAlbumViewController {
    NSArray *_items;
    NSString *_heading, *_byline, *_meta;
    BOOL _isPlaylist;
    NSString *_albumArtist;
}

- (instancetype)initWithAlbum:(MPMediaItemCollection *)album {
    if ((self = [super init])) {
        _items = album.items;
        MPMediaItem *rep = album.representativeItem;
        _heading = [PLLibrary albumTitleOf:rep];
        _albumArtist = [PLLibrary artistOf:rep];
        _byline = _albumArtist;
        NSString *genre = [rep valueForProperty:MPMediaItemPropertyGenre];
        NSString *year = [PLLibrary yearOf:rep];
        NSMutableArray *bits = [NSMutableArray array];
        if (genre.length) [bits addObject:genre];
        if (year) [bits addObject:year];
        _meta = [bits componentsJoinedByString:@" · "];
        self.title = _heading;
    }
    return self;
}

- (instancetype)initWithPlaylist:(MPMediaPlaylist *)playlist {
    if ((self = [super init])) {
        _isPlaylist = YES;
        _items = playlist.items;
        _heading = [playlist valueForProperty:MPMediaPlaylistPropertyName] ?: @"Playlist";
        _byline = @"Playlist";
        self.title = _heading;
    }
    return self;
}

- (void)viewDidLoad {
    self.titleRevealOffset = kArt;
    [super viewDidLoad];
    UITableView *tv = self.tableView;
    [tv registerClass:[PLTrackCell class] forCellReuseIdentifier:@"track"];
    tv.tableHeaderView = [self headerView];
    tv.tableFooterView = [self footerView];
}

- (UIView *)headerView {
    CGFloat w = self.tableView.bounds.size.width;
    UIView *h = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 0)];
    h.backgroundColor = [PLTheme background];

    UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectMake(PLMargin, 10, kArt, kArt)];
    MPMediaItem *rep = _items.count ? _items[0] : nil;
    PLArtwork *aw = [PLArtwork shared];
    art.image = [aw cachedArtFor:rep style:PLArtRounded side:kArt] ?: [aw placeholderWithStyle:PLArtRounded side:kArt];
    [aw artFor:rep style:PLArtRounded side:kArt completion:^(UIImage *image) { art.image = image; }];
    // Soft shadow under the cover; an explicit path keeps it cheap to composite.
    art.layer.shadowColor = [UIColor blackColor].CGColor;
    art.layer.shadowOpacity = 0.18;
    art.layer.shadowRadius = 8;
    art.layer.shadowOffset = CGSizeMake(0, 4);
    art.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:art.bounds cornerRadius:[PLArtwork cornerRadiusForSide:kArt]].CGPath;
    [h addSubview:art];

    CGFloat x = PLMargin + kArt + 14, tw = w - x - PLMargin;
    UILabel *title = [PLTheme labelWithFont:[PLTheme medium:19] color:[PLTheme text]];
    title.numberOfLines = 3;
    title.text = _heading;
    CGSize ts = [_heading sizeWithFont:title.font constrainedToSize:CGSizeMake(tw, 3 * 23) lineBreakMode:NSLineBreakByTruncatingTail];
    title.frame = CGRectMake(x, 12, tw, ts.height);
    [h addSubview:title];

    UILabel *by = [PLTheme labelWithFont:[PLTheme regular:17] color:_isPlaylist ? [PLTheme secondaryText] : [PLTheme accent]];
    by.text = _byline;
    by.frame = CGRectMake(x, CGRectGetMaxY(title.frame) + 2, tw, 21);
    [h addSubview:by];

    if (_meta.length) {
        UILabel *meta = [PLTheme labelWithFont:[PLTheme regular:13] color:[PLTheme secondaryText]];
        meta.text = _meta;
        meta.frame = CGRectMake(x, CGRectGetMaxY(by.frame) + 3, tw, 17);
        [h addSubview:meta];
    }

    CGFloat by0 = 10 + kArt + 16, bw = floorf((w - 2 * PLMargin - 12) / 2);
    UIButton *play = [PLTheme pillButton:@"Play" icon:PLIconPlay];
    play.frame = CGRectMake(PLMargin, by0, bw, 42);
    [play addTarget:self action:@selector(playAll) forControlEvents:UIControlEventTouchUpInside];
    UIButton *shuffle = [PLTheme pillButton:@"Shuffle" icon:PLIconShuffle];
    shuffle.frame = CGRectMake(PLMargin + bw + 12, by0, bw, 42);
    [shuffle addTarget:self action:@selector(shuffleAll) forControlEvents:UIControlEventTouchUpInside];
    play.enabled = shuffle.enabled = _items.count > 0;
    [h addSubview:play];
    [h addSubview:shuffle];

    CGFloat bottom = by0 + 42 + 14;
    [h addSubview:[PLTheme hairlineWithFrame:CGRectMake(PLMargin, bottom - 1, w - PLMargin, 1)]];
    h.frame = CGRectMake(0, 0, w, bottom);
    return h;
}

- (UIView *)footerView {
    CGFloat w = self.tableView.bounds.size.width;
    UIView *f = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 64)];
    UILabel *l = [PLTheme labelWithFont:[PLTheme regular:13] color:[PLTheme secondaryText]];
    l.frame = CGRectMake(PLMargin, 12, w - 2 * PLMargin, 18);
    l.text = [PLLibrary summaryOf:_items];
    [f addSubview:l];
    return f;
}

- (void)playAll { [[PLPlayer shared] playItems:_items startingAt:0]; }
- (void)shuffleAll { [[PLPlayer shared] shuffleItems:_items]; }

- (void)playerChanged {
    for (PLTrackCell *cell in self.tableView.visibleCells) {
        NSIndexPath *ip = [self.tableView indexPathForCell:cell];
        if (ip) cell.current = [PLLibrary item:_items[ip.row] isItem:[PLPlayer shared].nowPlayingItem];
    }
}

#pragma mark Table

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return _items.count; }

- (NSString *)detailFor:(MPMediaItem *)item {
    NSString *artist = [item valueForProperty:MPMediaItemPropertyArtist];
    if (_isPlaylist) return [PLLibrary artistOf:item];
    // Compilations and features: show the track artist only where it differs from the album's.
    return artist.length && ![artist isEqualToString:_albumArtist] ? artist : nil;
}

- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return [self detailFor:_items[ip.row]] ? 56 : 46;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    PLTrackCell *cell = [tv dequeueReusableCellWithIdentifier:@"track" forIndexPath:ip];
    MPMediaItem *item = _items[ip.row];
    NSUInteger n = _isPlaylist ? ip.row + 1 : [[item valueForProperty:MPMediaItemPropertyAlbumTrackNumber] unsignedIntegerValue];
    cell.number.text = n ? [NSString stringWithFormat:@"%lu", (unsigned long)n] : @"";
    cell.title.text = [PLLibrary titleOf:item];
    cell.detail.text = [self detailFor:item];
    cell.duration.text = [PLTheme timeString:[[item valueForProperty:MPMediaItemPropertyPlaybackDuration] doubleValue]];
    cell.showsSeparator = ip.row + 1 < (NSInteger)_items.count;
    cell.current = [PLLibrary item:item isItem:[PLPlayer shared].nowPlayingItem];
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    [[PLPlayer shared] playItems:_items startingAt:ip.row];
}

@end
