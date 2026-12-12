// PLArtwork: decodes, downsizes and styles album art off the main thread, and caches the result.
//
// Why: the A4 can't afford to decode a 1400px embedded cover and clip it with cornerRadius every
// time a cell scrolls on screen. So each image is rendered once, at the exact pixel size it's shown,
// with the rounding, blur or reflection already baked in, and the GPU only ever composites plain
// opaque-ish bitmaps. Requests are served newest-first, so the rows you're looking at load before
// the ones you flicked past.

#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>

typedef NS_ENUM(NSInteger, PLArtStyle) {
    PLArtRounded,     // small rounded square (lists, grid, mini player, Now Playing)
    PLArtCircle,      // artist thumbnails
    PLArtBlur,        // Now Playing backdrop: tiny, heavily blurred, darkened
    PLArtCoverFlow,   // square cover + fading reflection + 1px clear border for smooth 3D edges
};

// Cover Flow geometry shared by the renderer and the 3D view.
extern const CGFloat PLCoverFlowReflection;   // reflection height as a fraction of the cover
extern const CGFloat PLCoverFlowBorderPx;     // transparent border, in pixels

typedef void (^PLArtBlock)(UIImage *image);

@interface PLArtwork : NSObject

+ (instancetype)shared;

// side is in points. Returns nil if not rendered yet.
- (UIImage *)cachedArtFor:(MPMediaItem *)item style:(PLArtStyle)style side:(CGFloat)side;

// Calls back on the main thread (immediately if cached). Items without artwork get a drawn placeholder.
- (void)artFor:(MPMediaItem *)item style:(PLArtStyle)style side:(CGFloat)side completion:(PLArtBlock)done;

// Drawn stand-in, used while loading.
- (UIImage *)placeholderWithStyle:(PLArtStyle)style side:(CGFloat)side;

// Drop the big Cover Flow bitmaps when leaving landscape.
- (void)purgeCoverFlow;

+ (CGFloat)cornerRadiusForSide:(CGFloat)side;

@end
