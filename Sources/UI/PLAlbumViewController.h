// One album (or playlist): cover and details, Play / Shuffle, then its tracks.
#import "PLCells.h"

@interface PLAlbumViewController : PLTableViewController
- (instancetype)initWithAlbum:(MPMediaItemCollection *)album;
- (instancetype)initWithPlaylist:(MPMediaPlaylist *)playlist;
@end
