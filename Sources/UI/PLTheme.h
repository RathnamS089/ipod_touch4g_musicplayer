// PLTheme: one place for colour, type, spacing, icons and motion, so every screen agrees.
// Light library, dark Now Playing, one coral accent. Everything drawn in code (no image assets),
// so it's sharp at @2x on the iPod's 640x960 Retina panel.

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

// Spacing grid (points)
#define PLMargin      16.0f
#define PLRowHeight   56.0f
#define PLMiniHeight  58.0f

typedef NS_ENUM(NSInteger, PLIcon) {
    PLIconPlay, PLIconPause, PLIconNext, PLIconPrevious,
    PLIconShuffle, PLIconRepeat, PLIconRepeatOne,
    PLIconChevronLeft, PLIconChevronRight, PLIconChevronDown,
    PLIconSpeakerLow, PLIconSpeakerHigh,
};

@interface PLTheme : NSObject

// Colour
+ (UIColor *)accent;            // coral, our own (not Apple's brand red)
+ (UIColor *)background;        // library white
+ (UIColor *)text;              // near-black
+ (UIColor *)secondaryText;     // grey for subtitles
+ (UIColor *)tertiaryText;      // lighter grey (track numbers, durations)
+ (UIColor *)hairline;          // separators
+ (UIColor *)fill;              // pill buttons, placeholders
+ (UIColor *)selection;         // row highlight

// Type: Helvetica Neue, the system face on iOS 6
+ (UIFont *)regular:(CGFloat)size;
+ (UIFont *)medium:(CGFloat)size;
+ (UIFont *)bold:(CGFloat)size;
+ (UIFont *)light:(CGFloat)size;

// Icons: vector-drawn, any size and colour, cached
+ (UIImage *)icon:(PLIcon)icon size:(CGFloat)size color:(UIColor *)color;

// Chrome
+ (void)styleNavigationBar:(UINavigationBar *)bar;
+ (UIBarButtonItem *)backItemWithTitle:(NSString *)title target:(id)target action:(SEL)action;
+ (UILabel *)navTitleLabel:(NSString *)title;     // fades in as the large title scrolls away
+ (UIButton *)pillButton:(NSString *)title icon:(PLIcon)icon;   // "Play" / "Shuffle"
+ (UIView *)hairlineWithFrame:(CGRect)frame;
+ (UILabel *)labelWithFont:(UIFont *)font color:(UIColor *)color;

+ (NSString *)timeString:(NSTimeInterval)t;

// Motion: a damped spring as a keyframe animation (UIKit's spring API arrived in iOS 7).
+ (CAKeyframeAnimation *)springWithKeyPath:(NSString *)keyPath from:(CGFloat)from to:(CGFloat)to
                                   damping:(CGFloat)damping stiffness:(CGFloat)stiffness;
// The same spring for a whole transform (scale only), used by the Now Playing art.
+ (void)springLayer:(CALayer *)layer toScale:(CGFloat)scale;

@end

// Animated "now playing" bars shown in place of a track number.
@interface PLBarsView : UIView
@property (nonatomic) BOOL animating;
@property (nonatomic, strong) UIColor *color;
@end
