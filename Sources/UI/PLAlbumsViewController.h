// Albums as a two-column grid of covers. With an artist, it's that artist's discography.
#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>

@interface PLAlbumsViewController : UICollectionViewController
- (instancetype)init;                                          // every album
- (instancetype)initWithArtist:(MPMediaItemCollection *)artist;
@end
