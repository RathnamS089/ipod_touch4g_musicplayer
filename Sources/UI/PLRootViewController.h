// The app's frame: the library navigation stack, the mini player docked under it, Now Playing as a
// sheet that slides up over both, and Cover Flow whenever the iPod is turned sideways.
// It's also the first responder for headphone and lock-screen remote events.

#import <UIKit/UIKit.h>

@interface PLRootViewController : UIViewController
- (void)showNowPlaying;
@end
