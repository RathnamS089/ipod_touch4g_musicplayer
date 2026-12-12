// PLScrubber: the Now Playing progress bar.
// Thin track, small knob that grows while you hold it, elapsed / remaining times underneath.
// Drag up off the bar for finer control (half speed past 50 pt, quarter past 100 pt), like the stock player.
// Sends UIControlEventValueChanged once, on release; `value` is then the time to seek to.

#import <UIKit/UIKit.h>

@interface PLScrubber : UIControl
@property (nonatomic) NSTimeInterval duration;
@property (nonatomic) NSTimeInterval value;          // ignored while the user is scrubbing
@property (nonatomic, readonly) BOOL scrubbing;
@end
