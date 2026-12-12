#import "PLLibraryViewController.h"
#import "PLLibrary.h"
#import "PLListViewController.h"
#import "PLAlbumsViewController.h"
#import "PLAlbumViewController.h"
#import "PLVideosViewController.h"
#import "../PLPlayer.h"

enum { kSectionMenu = 0, kSectionRecent = 1 };

@implementation PLLibraryViewController {
    NSArray *_recent;
    CGFloat _tileSide;
    BOOL _empty;
}

- (instancetype)init {
    if ((self = [super init])) {
        self.title = @"Library";
        self.largeTitle = @"Library";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CGFloat w = self.tableView.bounds.size.width;
    _tileSide = floorf((w - 2 * PLMargin - 12) / 2);
    [self.tableView registerClass:[PLRowCell class] forCellReuseIdentifier:@"menu"];
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"tiles"];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadRecent];
}

- (void)reloadRecent {
    _empty = [MPMediaQuery songsQuery].items.count == 0;
    _recent = _empty ? @[] : [PLLibrary recentAlbums:8];
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:kSectionRecent] withRowAnimation:UITableViewRowAnimationNone];
}

#pragma mark Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 2; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (s == kSectionMenu) return 5;
    if (_empty) return 1;
    return (_recent.count + 1) / 2;
}

- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == kSectionMenu) return 48;
    if (_empty) return 120;
    return [PLAlbumTile heightForSide:_tileSide] + 14;
}

- (CGFloat)tableView:(UITableView *)tv heightForHeaderInSection:(NSInteger)s {
    return s == kSectionRecent && (_recent.count || _empty) ? 58 : 0;
}

- (UIView *)tableView:(UITableView *)tv viewForHeaderInSection:(NSInteger)s {
    if (s != kSectionRecent) return nil;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tv.bounds.size.width, 58)];
    v.backgroundColor = [PLTheme background];
    UILabel *l = [PLTheme labelWithFont:[PLTheme bold:22] color:[PLTheme text]];
    l.frame = CGRectMake(PLMargin, 24, 280, 26);
    l.text = _empty ? @"No Music Yet" : @"Recently Played";
    [v addSubview:l];
    return v;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == kSectionMenu) {
        PLRowCell *cell = [tv dequeueReusableCellWithIdentifier:@"menu" forIndexPath:ip];
        cell.title.text = @[@"Playlists", @"Artists", @"Albums", @"Songs", @"Music Videos"][ip.row];
        cell.title.font = [PLTheme regular:20];
        cell.title.textColor = cell.title.highlightedTextColor = [PLTheme accent];
        cell.subtitle.text = nil;
        cell.showsChevron = YES;
        cell.showsSeparator = YES;
        return cell;
    }

    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"tiles" forIndexPath:ip];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    [cell.contentView.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    if (_empty) {
        UILabel *l = [PLTheme labelWithFont:[PLTheme regular:15] color:[PLTheme secondaryText]];
        l.numberOfLines = 0;
        l.frame = CGRectMake(PLMargin, 0, tv.bounds.size.width - 2 * PLMargin, 60);
        l.text = @"Sync songs to this iPod with iMazing or iTunes and they'll show up here.";
        [cell.contentView addSubview:l];
        return cell;
    }
    __weak PLLibraryViewController *weak = self;
    for (NSUInteger col = 0; col < 2; col++) {
        NSUInteger i = ip.row * 2 + col;
        if (i >= _recent.count) break;
        PLAlbumTile *tile = [[PLAlbumTile alloc] initWithFrame:CGRectMake(PLMargin + col * (_tileSide + 12), 0, _tileSide,
                                                                         [PLAlbumTile heightForSide:_tileSide])];
        tile.side = _tileSide;
        tile.album = _recent[i];
        tile.onTap = ^(MPMediaItemCollection *album) { [weak openAlbum:album]; };
        [cell.contentView addSubview:tile];
    }
    return cell;
}

- (void)openAlbum:(MPMediaItemCollection *)album {
    [self.navigationController pushViewController:[[PLAlbumViewController alloc] initWithAlbum:album] animated:YES];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section != kSectionMenu) return;
    UIViewController *vc;
    switch (ip.row) {
        case 0: vc = [PLListViewController playlists]; break;
        case 1: vc = [PLListViewController artists]; break;
        case 2: vc = [PLAlbumsViewController new]; break;
        case 3: vc = [PLListViewController songs]; break;
        default: vc = [PLVideosViewController new]; break;
    }
    [self.navigationController pushViewController:vc animated:YES];
}

@end
