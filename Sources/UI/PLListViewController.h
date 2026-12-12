// Artists, Songs and Playlists: plain lists with thumbnails and an A-Z index.
#import "PLCells.h"

@interface PLListViewController : PLTableViewController
+ (instancetype)artists;
+ (instancetype)songs;
+ (instancetype)playlists;
@end
