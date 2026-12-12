#import "PLCells.h"
#import "PLLibrary.h"
#import "../PLPlayer.h"

static UIView *PLSelectedBackground(void) {
    UIView *v = [UIView new];
    v.backgroundColor = [PLTheme selection];
    return v;
}

#pragma mark - PLRowCell

@implementation PLRowCell {
    UIImageView *_chevron;
    UIView *_separator;
    NSNumber *_artToken;
    PLArtStyle _artStyle;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid])) {
        self.backgroundColor = [PLTheme background];
        self.selectedBackgroundView = PLSelectedBackground();
        _art = [UIImageView new];
        _title = [PLTheme labelWithFont:[PLTheme regular:17] color:[PLTheme text]];
        _title.highlightedTextColor = [PLTheme text];
        _subtitle = [PLTheme labelWithFont:[PLTheme regular:13] color:[PLTheme secondaryText]];
        _subtitle.highlightedTextColor = [PLTheme secondaryText];
        _chevron = [[UIImageView alloc] initWithImage:[PLTheme icon:PLIconChevronRight size:14 color:[PLTheme tertiaryText]]];
        _bars = [[PLBarsView alloc] initWithFrame:CGRectMake(0, 0, 18, 14)];
        _separator = [UIView new];
        _separator.backgroundColor = [PLTheme hairline];
        for (UIView *v in @[_art, _title, _subtitle, _chevron, _bars, _separator]) [self.contentView addSubview:v];
        _showsSeparator = YES;
        _bars.hidden = YES;
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    _artToken = nil;
    _art.image = nil;
    self.playing = NO;
}

- (void)setPlaying:(BOOL)playing {
    _playing = playing;
    _bars.hidden = !playing;
    _title.textColor = playing ? [PLTheme accent] : [PLTheme text];
    _title.highlightedTextColor = _title.textColor;
    _bars.animating = playing && [PLPlayer shared].playing;
    [self setNeedsLayout];
}

- (void)loadArtFor:(MPMediaItem *)item style:(PLArtStyle)style {
    _artStyle = style;
    NSNumber *token = [item valueForProperty:MPMediaItemPropertyAlbumPersistentID] ?: @0;
    _artToken = token;
    PLArtwork *aw = [PLArtwork shared];
    _art.image = [aw cachedArtFor:item style:style side:_artSide] ?: [aw placeholderWithStyle:style side:_artSide];
    __weak PLRowCell *weak = self;
    [aw artFor:item style:style side:_artSide completion:^(UIImage *image) {
        PLRowCell *cell = weak;
        if (cell && [cell->_artToken isEqual:token]) cell->_art.image = image;
    }];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
    CGFloat x = PLMargin;
    _art.hidden = _artSide <= 0;
    if (_artSide > 0) {
        _art.frame = CGRectMake(PLMargin, roundf((h - _artSide) / 2), _artSide, _artSide);
        x += _artSide + 12;
    }
    CGFloat right = w - PLMargin;
    _chevron.hidden = !_showsChevron;
    if (_showsChevron) {
        _chevron.frame = CGRectMake(right - 14, roundf((h - 14) / 2), 14, 14);
        right -= 14 + 8;
    }
    if (_playing) {
        _bars.frame = CGRectMake(right - 18, roundf((h - 14) / 2), 18, 14);
        right -= 18 + 10;
    }
    BOOL two = _subtitle.text.length > 0;
    _subtitle.hidden = !two;
    if (two) {
        _title.frame = CGRectMake(x, roundf(h / 2 - 20), right - x, 21);
        _subtitle.frame = CGRectMake(x, roundf(h / 2 + 2), right - x, 17);
    } else {
        _title.frame = CGRectMake(x, roundf((h - 22) / 2), right - x, 22);
    }
    CGFloat hair = 1.0 / [UIScreen mainScreen].scale;
    _separator.hidden = !_showsSeparator;
    _separator.frame = CGRectMake(x, h - hair, w - x, hair);
}

@end

#pragma mark - PLTrackCell

@implementation PLTrackCell {
    UIView *_separator;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid])) {
        self.backgroundColor = [PLTheme background];
        self.selectedBackgroundView = PLSelectedBackground();
        _number = [PLTheme labelWithFont:[PLTheme regular:15] color:[PLTheme tertiaryText]];
        _number.textAlignment = NSTextAlignmentCenter;
        _number.highlightedTextColor = [PLTheme tertiaryText];
        _title = [PLTheme labelWithFont:[PLTheme regular:17] color:[PLTheme text]];
        _detail = [PLTheme labelWithFont:[PLTheme regular:13] color:[PLTheme secondaryText]];
        _duration = [PLTheme labelWithFont:[PLTheme regular:15] color:[PLTheme tertiaryText]];
        _duration.textAlignment = NSTextAlignmentRight;
        _duration.highlightedTextColor = [PLTheme tertiaryText];
        _detail.highlightedTextColor = [PLTheme secondaryText];
        _bars = [[PLBarsView alloc] initWithFrame:CGRectMake(0, 0, 18, 14)];
        _separator = [UIView new];
        _separator.backgroundColor = [PLTheme hairline];
        for (UIView *v in @[_number, _title, _detail, _duration, _bars, _separator]) [self.contentView addSubview:v];
        _showsSeparator = YES;
        self.current = NO;
    }
    return self;
}

- (void)setCurrent:(BOOL)current {
    _current = current;
    _bars.hidden = !current;
    _number.hidden = current;
    _bars.animating = current && [PLPlayer shared].playing;
    _title.textColor = current ? [PLTheme accent] : [PLTheme text];
    _title.highlightedTextColor = _title.textColor;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
    _number.frame = CGRectMake(PLMargin - 4, roundf((h - 20) / 2), 30, 20);
    _bars.frame = CGRectMake(PLMargin + 2, roundf((h - 14) / 2), 18, 14);
    CGFloat x = 52, right = w - PLMargin;
    _duration.frame = CGRectMake(right - 52, roundf((h - 20) / 2), 52, 20);
    right -= 60;
    BOOL two = _detail.text.length > 0;
    _detail.hidden = !two;
    if (two) {
        _title.frame = CGRectMake(x, roundf(h / 2 - 20), right - x, 21);
        _detail.frame = CGRectMake(x, roundf(h / 2 + 2), right - x, 17);
    } else {
        _title.frame = CGRectMake(x, roundf((h - 22) / 2), right - x, 22);
    }
    CGFloat hair = 1.0 / [UIScreen mainScreen].scale;
    _separator.hidden = !_showsSeparator;
    _separator.frame = CGRectMake(x, h - hair, w - x, hair);
}

@end

#pragma mark - PLAlbumTile

@implementation PLAlbumTile {
    UIImageView *_art;
    UILabel *_title, *_artist;
    NSNumber *_token;
}

+ (CGFloat)heightForSide:(CGFloat)side { return side + 46; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [PLTheme background];
        _art = [UIImageView new];
        _title = [PLTheme labelWithFont:[PLTheme medium:13] color:[PLTheme text]];
        _artist = [PLTheme labelWithFont:[PLTheme regular:13] color:[PLTheme secondaryText]];
        for (UIView *v in @[_art, _title, _artist]) [self addSubview:v];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)]];
    }
    return self;
}

- (void)setAlbum:(MPMediaItemCollection *)album {
    _album = album;
    MPMediaItem *rep = album.representativeItem;
    _title.text = [PLLibrary albumTitleOf:rep];
    _artist.text = [PLLibrary artistOf:rep];
    NSNumber *token = [rep valueForProperty:MPMediaItemPropertyAlbumPersistentID] ?: @0;
    _token = token;
    PLArtwork *aw = [PLArtwork shared];
    _art.image = [aw cachedArtFor:rep style:PLArtRounded side:_side] ?: [aw placeholderWithStyle:PLArtRounded side:_side];
    __weak PLAlbumTile *weak = self;
    [aw artFor:rep style:PLArtRounded side:_side completion:^(UIImage *image) {
        PLAlbumTile *tile = weak;
        if (tile && [tile->_token isEqual:token]) tile->_art.image = image;
    }];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _art.frame = CGRectMake(0, 0, _side, _side);
    _title.frame = CGRectMake(0, _side + 7, _side, 17);
    _artist.frame = CGRectMake(0, _side + 24, _side, 17);
}

- (void)setDimmed:(BOOL)dimmed { _art.alpha = dimmed ? 0.55 : 1; }
- (void)touchesBegan:(NSSet *)t withEvent:(UIEvent *)e { if (_onTap) [self setDimmed:YES]; [super touchesBegan:t withEvent:e]; }
- (void)touchesEnded:(NSSet *)t withEvent:(UIEvent *)e { [self setDimmed:NO]; [super touchesEnded:t withEvent:e]; }
- (void)touchesCancelled:(NSSet *)t withEvent:(UIEvent *)e { [self setDimmed:NO]; [super touchesCancelled:t withEvent:e]; }
- (void)tapped { if (_onTap && _album) _onTap(_album); }

@end

@implementation PLAlbumGridCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _tile = [[PLAlbumTile alloc] initWithFrame:self.contentView.bounds];
        _tile.side = frame.size.width;
        _tile.userInteractionEnabled = NO;    // the collection view handles selection
        [self.contentView addSubview:_tile];
    }
    return self;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [_tile setDimmed:highlighted];
}

@end

#pragma mark - Large title

@implementation PLLargeTitleView

+ (CGFloat)height { return 54; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [PLTheme background];
        _label = [PLTheme labelWithFont:[PLTheme bold:33] color:[PLTheme text]];
        _label.frame = CGRectMake(PLMargin, 6, frame.size.width - 2 * PLMargin, 40);
        _label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [self addSubview:_label];
    }
    return self;
}

@end

#pragma mark - PLTableViewController

@implementation PLTableViewController {
    UILabel *_navTitle;
}

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) _titleRevealOffset = -1;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UITableView *tv = self.tableView;
    tv.backgroundColor = [PLTheme background];
    tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    tv.rowHeight = PLRowHeight;
    tv.sectionIndexColor = [PLTheme accent];
    tv.sectionIndexTrackingBackgroundColor = [UIColor clearColor];

    if (_largeTitle) {
        PLLargeTitleView *header = [[PLLargeTitleView alloc] initWithFrame:CGRectMake(0, 0, tv.bounds.size.width, [PLLargeTitleView height])];
        header.label.text = _largeTitle;
        tv.tableHeaderView = header;
        if (_titleRevealOffset < 0) _titleRevealOffset = 30;
    }
    _navTitle = [PLTheme navTitleLabel:self.title ?: _largeTitle];
    self.navigationItem.titleView = _navTitle;
    [self updateNavTitleForOffset:0];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(playerChanged) name:PLPlayerTrackDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(playerChanged) name:PLPlayerStateDidChangeNotification object:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSArray *stack = self.navigationController.viewControllers;
    NSUInteger i = [stack indexOfObject:self];
    if (i != NSNotFound && i > 0) {
        UIViewController *prev = stack[i - 1];
        self.navigationItem.hidesBackButton = YES;
        self.navigationItem.leftBarButtonItem = [PLTheme backItemWithTitle:prev.title target:self action:@selector(goBack)];
    }
    [self playerChanged];
}

- (void)goBack { [self.navigationController popViewControllerAnimated:YES]; }

- (void)playerChanged {}

- (void)updateNavTitleForOffset:(CGFloat)y {
    CGFloat alpha = _titleRevealOffset < 0 ? 1 : MIN(1, MAX(0, (y - _titleRevealOffset) / 14));
    _navTitle.alpha = alpha;
}

- (void)scrollViewDidScroll:(UIScrollView *)sv { [self updateNavTitleForOffset:sv.contentOffset.y]; }

@end
