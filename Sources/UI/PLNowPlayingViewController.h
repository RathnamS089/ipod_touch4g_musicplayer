// Now Playing: blurred cover backdrop, big art that eases back when paused, scrubber, transport,
// volume, shuffle / repeat, and a way into the EQ. Lives as a sheet over the library; drag it down to close.

#import <UIKit/UIKit.h>

@interface PLNowPlayingViewController : UIViewController
@property (nonatomic, copy) void (^onClose)(CGFloat velocity);    // root animates it away
@property (nonatomic, copy) void (^onDrag)(CGFloat offset);       // root follows the finger
@property (nonatomic, copy) void (^onEQ)(void);
- (void)setVisible:(BOOL)visible;                                   // starts/stops the clock
@end
