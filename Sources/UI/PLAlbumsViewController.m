#import "PLAlbumsViewController.h"
#import "PLCells.h"
#import "PLLibrary.h"
#import "PLAlbumViewController.h"

@implementation PLAlbumsViewController {
    NSArray *_albums;
    CGFloat _side;
    UILabel *_navTitle;
}

static UICollectionViewFlowLayout *PLGridLayout(CGFloat *sideOut) {
    CGFloat w = [UIScreen mainScreen].bounds.size.width;
    CGFloat side = floorf((w - 2 * PLMargin - 12) / 2);
    UICollectionViewFlowLayout *l = [UICollectionViewFlowLayout new];
    l.itemSize = CGSizeMake(side, [PLAlbumTile heightForSide:side]);
    l.minimumInteritemSpacing = 12;
    l.minimumLineSpacing = 14;
    l.sectionInset = UIEdgeInsetsMake(4, PLMargin, 20, PLMargin);
    *sideOut = side;
    return l;
}

- (instancetype)init { return [self initWithArtist:nil]; }

- (instancetype)initWithArtist:(MPMediaItemCollection *)artist {
    CGFloat side;
    UICollectionViewFlowLayout *layout = PLGridLayout(&side);
    if ((self = [super initWithCollectionViewLayout:layout])) {
        _side = side;
        if (artist) {
            _albums = [PLLibrary albumsByArtist:artist];
            self.title = [PLLibrary artistOf:artist.representativeItem];
        } else {
            _albums = [PLLibrary allAlbums];
            self.title = @"Albums";
        }
        layout.headerReferenceSize = CGSizeMake(0, [PLLargeTitleView height]);
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.collectionView.backgroundColor = [PLTheme background];
    self.collectionView.alwaysBounceVertical = YES;
    [self.collectionView registerClass:[PLAlbumGridCell class] forCellWithReuseIdentifier:@"album"];
    [self.collectionView registerClass:[PLLargeTitleView class] forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
                   withReuseIdentifier:@"title"];
    _navTitle = [PLTheme navTitleLabel:self.title];
    _navTitle.alpha = 0;
    self.navigationItem.titleView = _navTitle;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSArray *stack = self.navigationController.viewControllers;
    NSUInteger i = [stack indexOfObject:self];
    if (i != NSNotFound && i > 0) {
        self.navigationItem.hidesBackButton = YES;
        self.navigationItem.leftBarButtonItem = [PLTheme backItemWithTitle:[stack[i - 1] title] target:self action:@selector(goBack)];
    }
}

- (void)goBack { [self.navigationController popViewControllerAnimated:YES]; }

- (void)scrollViewDidScroll:(UIScrollView *)sv {
    _navTitle.alpha = MIN(1, MAX(0, (sv.contentOffset.y - 30) / 14));
}

- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return _albums.count; }

- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    PLAlbumGridCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"album" forIndexPath:ip];
    cell.tile.side = _side;
    cell.tile.album = _albums[ip.item];
    return cell;
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)cv viewForSupplementaryElementOfKind:(NSString *)kind
                                 atIndexPath:(NSIndexPath *)ip {
    PLLargeTitleView *v = [cv dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:@"title" forIndexPath:ip];
    v.label.text = self.title;
    v.label.adjustsFontSizeToFitWidth = YES;
    return v;
}

- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    [self.navigationController pushViewController:[[PLAlbumViewController alloc] initWithAlbum:_albums[ip.item]] animated:YES];
}

@end
