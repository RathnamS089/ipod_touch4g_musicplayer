#import "PLListViewController.h"
#import "PLLibrary.h"
#import "PLAlbumsViewController.h"
#import "PLAlbumViewController.h"
#import "../PLPlayer.h"

typedef NS_ENUM(NSInteger, PLListKind) { PLListArtists, PLListSongs, PLListPlaylists };

@implementation PLListViewController {
    PLListKind _kind;
    NSArray *_items;        // MPMediaItem (songs) or MPMediaItemCollection
    NSArray *_sections;     // MPMediaQuerySection, nil when short
}

- (instancetype)initWithKind:(PLListKind)kind title:(NSString *)title items:(NSArray *)items sections:(NSArray *)sections {
    if ((self = [super init])) {
        _kind = kind;
        _items = items ?: @[];
        // An index only helps once the list is longer than a couple of screens.
        _sections = (sections.count > 1 && _items.count > 20) ? sections : nil;
        self.title = title;
        self.largeTitle = title;
    }
    return self;
}

+ (instancetype)artists {
    MPMediaQuery *q = [MPMediaQuery artistsQuery];
    q.groupingType = MPMediaGroupingAlbumArtist;
    return [[self alloc] initWithKind:PLListArtists title:@"Artists" items:q.collections sections:q.collectionSections];
}

+ (instancetype)songs {
    MPMediaQuery *q = [MPMediaQuery songsQuery];
    return [[self alloc] initWithKind:PLListSongs title:@"Songs" items:q.items sections:q.itemSections];
}

+ (instancetype)playlists {
    MPMediaQuery *q = [MPMediaQuery playlistsQuery];
    return [[self alloc] initWithKind:PLListPlaylists title:@"Playlists" items:q.collections sections:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:[PLRowCell class] forCellReuseIdentifier:@"row"];
    if (_kind == PLListSongs && _items.count) self.tableView.tableHeaderView = [self songsHeader];
}

// Songs gets a Shuffle button under the large title, like the album page.
- (UIView *)songsHeader {
    CGFloat w = self.tableView.bounds.size.width, top = [PLLargeTitleView height];
    UIView *h = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, top + 42 + 14)];
    h.backgroundColor = [PLTheme background];
    PLLargeTitleView *t = [[PLLargeTitleView alloc] initWithFrame:CGRectMake(0, 0, w, top)];
    t.label.text = self.largeTitle;
    [h addSubview:t];
    UIButton *shuffle = [PLTheme pillButton:@"Shuffle All" icon:PLIconShuffle];
    shuffle.frame = CGRectMake(PLMargin, top, w - 2 * PLMargin, 42);
    [shuffle addTarget:self action:@selector(shuffleAll) forControlEvents:UIControlEventTouchUpInside];
    [h addSubview:shuffle];
    return h;
}

- (void)shuffleAll { [[PLPlayer shared] shuffleItems:_items]; }

- (void)playerChanged {
    if (_kind != PLListSongs) return;
    for (PLRowCell *cell in self.tableView.visibleCells) {
        NSIndexPath *ip = [self.tableView indexPathForCell:cell];
        if (ip) cell.playing = [PLLibrary item:_items[[self indexFor:ip]] isItem:[PLPlayer shared].nowPlayingItem];
    }
}

#pragma mark Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return _sections ? _sections.count : 1; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return _sections ? [_sections[s] range].length : _items.count;
}

- (NSUInteger)indexFor:(NSIndexPath *)ip {
    return (_sections ? [_sections[ip.section] range].location : 0) + ip.row;
}

- (NSArray *)sectionIndexTitlesForTableView:(UITableView *)tv { return [_sections valueForKey:@"title"]; }

- (NSInteger)tableView:(UITableView *)tv sectionForSectionIndexTitle:(NSString *)title atIndex:(NSInteger)index { return index; }

- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    return _kind == PLListSongs ? 60 : PLRowHeight + 8;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    PLRowCell *cell = [tv dequeueReusableCellWithIdentifier:@"row" forIndexPath:ip];
    id obj = _items[[self indexFor:ip]];
    cell.showsSeparator = YES;
    switch (_kind) {
        case PLListArtists: {
            MPMediaItemCollection *artist = obj;
            cell.artSide = 48;
            cell.title.text = [PLLibrary artistOf:artist.representativeItem];
            cell.subtitle.text = nil;
            cell.showsChevron = !_sections;
            [cell loadArtFor:artist.representativeItem style:PLArtCircle];
            break;
        }
        case PLListSongs: {
            MPMediaItem *song = obj;
            cell.artSide = 44;
            cell.title.text = [PLLibrary titleOf:song];
            cell.subtitle.text = [PLLibrary artistOf:song];
            cell.showsChevron = NO;
            cell.playing = [PLLibrary item:song isItem:[PLPlayer shared].nowPlayingItem];
            [cell loadArtFor:song style:PLArtRounded];
            break;
        }
        case PLListPlaylists: {
            MPMediaPlaylist *pl = obj;
            cell.artSide = 48;
            cell.title.text = [pl valueForProperty:MPMediaPlaylistPropertyName];
            cell.subtitle.text = pl.count == 1 ? @"1 song" : [NSString stringWithFormat:@"%lu songs", (unsigned long)pl.count];
            cell.showsChevron = YES;
            [cell loadArtFor:pl.representativeItem style:PLArtRounded];
            break;
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSUInteger i = [self indexFor:ip];
    switch (_kind) {
        case PLListArtists:
            [self.navigationController pushViewController:[[PLAlbumsViewController alloc] initWithArtist:_items[i]] animated:YES];
            break;
        case PLListSongs:
            [[PLPlayer shared] playItems:_items startingAt:i];
            break;
        case PLListPlaylists:
            [self.navigationController pushViewController:[[PLAlbumViewController alloc] initWithPlaylist:_items[i]] animated:YES];
            break;
    }
}

@end
