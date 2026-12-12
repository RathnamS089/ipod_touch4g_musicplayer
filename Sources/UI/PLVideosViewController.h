// Music Videos: the music videos synced to the iPod, with a frame grabbed from each as its
// thumbnail. Tapping one pauses the music and plays the video full screen.
#import "PLCells.h"

@interface PLVideosViewController : PLTableViewController
+ (NSArray *)musicVideos;   // MPMediaItems, sorted by title
@end
