// Shared building blocks for the library screens: list rows, album track rows, album tiles,
// and the base table controller with an iOS-style large title that hands off to the nav bar.

#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import "PLTheme.h"
#import "PLArtwork.h"

// A list row: optional art (square or round), title, subtitle, and a chevron or nothing.
@interface PLRowCell : UITableViewCell
@property (nonatomic, strong, readonly) UIImageView *art;
@property (nonatomic, strong, readonly) UILabel *title;
@property (nonatomic, strong, readonly) UILabel *subtitle;
@property (nonatomic) CGFloat artSide;          // 0 = no art
@property (nonatomic) BOOL showsChevron;
@property (nonatomic) BOOL showsSeparator;
@property (nonatomic) BOOL playing;             // accent title + bars on the right
@property (nonatomic, readonly) PLBarsView *bars;
- (void)loadArtFor:(MPMediaItem *)item style:(PLArtStyle)style;
@end

// A track row inside an album: number (or bars when it's the one playing), title, duration.
@interface PLTrackCell : UITableViewCell
@property (nonatomic, strong, readonly) UILabel *number;
@property (nonatomic, strong, readonly) UILabel *title;
@property (nonatomic, strong, readonly) UILabel *detail;    // artist, only when it differs from the album's
@property (nonatomic, strong, readonly) UILabel *duration;
@property (nonatomic, readonly) PLBarsView *bars;
@property (nonatomic) BOOL current;
@property (nonatomic) BOOL showsSeparator;
@end

// An album tile: art with title and artist underneath. Used in the grid and on the Library page.
@interface PLAlbumTile : UIView
@property (nonatomic) CGFloat side;
@property (nonatomic, strong) MPMediaItemCollection *album;
@property (nonatomic, copy) void (^onTap)(MPMediaItemCollection *album);
+ (CGFloat)heightForSide:(CGFloat)side;
- (void)setDimmed:(BOOL)dimmed;
@end

@interface PLAlbumGridCell : UICollectionViewCell
@property (nonatomic, strong, readonly) PLAlbumTile *tile;
@end

// Base for list screens.
@interface PLTableViewController : UITableViewController
@property (nonatomic, copy) NSString *largeTitle;         // set before viewDidLoad; nil = none
@property (nonatomic) CGFloat titleRevealOffset;          // scroll position where the bar title fades in
- (void)updateNavTitleForOffset:(CGFloat)y;
- (void)playerChanged;                                    // override to refresh now-playing marks
@end

// The large title block, also used as a collection view header.
@interface PLLargeTitleView : UICollectionReusableView
@property (nonatomic, strong, readonly) UILabel *label;
+ (CGFloat)height;
@end
