// PLCoverFlowView: the landscape 3D album browser.
//
// Each cover is a plain CALayer holding one pre-rendered bitmap (cover + reflection), placed in a
// perspective stage (sublayerTransform.m34) and turned about its vertical axis. Position is one number,
// `offset`, in album units: 0 = first album centred, 3.5 = halfway between the 4th and 5th. Every frame
// maps offset to a transform per visible cover, so drag, fling, snap and tap-to-jump all share one path.
// Only ~15 layers exist at once; they're recycled as covers scroll off.

#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>

@class PLCoverFlowView;

@protocol PLCoverFlowDelegate <NSObject>
- (NSUInteger)numberOfCoversInCoverFlow:(PLCoverFlowView *)view;
- (MPMediaItem *)coverFlow:(PLCoverFlowView *)view itemAtIndex:(NSUInteger)index;   // album's representative song
@optional
- (void)coverFlow:(PLCoverFlowView *)view didFocusIndex:(NSUInteger)index;           // the centred album changed
- (void)coverFlow:(PLCoverFlowView *)view didTapCenterIndex:(NSUInteger)index;       // tap on the front cover
@end

// Geometry, exposed so the flip-to-tracks view can line up with the front cover.
extern const CGFloat PLCoverSide;          // points
extern const CGFloat PLCoverCenterY;       // from the top of the view

@interface PLCoverFlowView : UIView
@property (nonatomic, weak) id<PLCoverFlowDelegate> delegate;
@property (nonatomic, readonly) NSUInteger focusedIndex;
@property (nonatomic, readonly) CGFloat offset;

- (void)reloadData;
- (void)scrollToIndex:(NSUInteger)index animated:(BOOL)animated;
- (void)setFrontCoverHidden:(BOOL)hidden;    // while the flip view stands in for it
- (UIImage *)frontCoverImage;                 // the centred cover, without reflection
@end
