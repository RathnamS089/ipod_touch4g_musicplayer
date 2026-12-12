// PLPlayer: the queue, shuffle/repeat, resume, lock screen + remote controls, EQ settings.
// Everything here runs on the main thread.

#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>

extern NSString *const PLPlayerTrackDidChangeNotification;
extern NSString *const PLPlayerStateDidChangeNotification;

typedef NS_ENUM(NSInteger, PLRepeatMode) {
    PLRepeatOff = 0,
    PLRepeatAll,
    PLRepeatOne,
};

@interface PLPlayer : NSObject

+ (instancetype)shared;

@property (nonatomic, readonly) MPMediaItem *nowPlayingItem;
@property (nonatomic, readonly) BOOL playing;
@property (nonatomic, readonly) NSTimeInterval currentTime;
@property (nonatomic, readonly) NSTimeInterval duration;
@property (nonatomic, readonly) NSUInteger queuePosition;   // 0-based, in play order
@property (nonatomic, readonly) NSUInteger queueCount;

@property (nonatomic) BOOL shuffle;
@property (nonatomic) PLRepeatMode repeatMode;

- (void)playItems:(NSArray *)items startingAt:(NSUInteger)index;   // MPMediaItems
- (void)shuffleItems:(NSArray *)items;

- (void)play;
- (void)pause;
- (void)togglePlayPause;
- (void)next;
- (void)previous;
- (void)seekTo:(NSTimeInterval)time;

// EQ (persisted)
@property (nonatomic) BOOL eqEnabled;
@property (nonatomic) float preamp;                       // dB, -12..0
- (float)gainForBand:(NSUInteger)band;
- (void)setGain:(float)db forBand:(NSUInteger)band;
+ (NSArray *)eqPresetNames;
- (void)applyEQPreset:(NSString *)name;

// Set while a music video plays full screen, so headphone and lock-screen buttons don't restart the music under it.
@property (nonatomic) BOOL videoActive;

- (void)handleRemoteControlEvent:(UIEvent *)event;
- (void)saveState;
- (void)restoreState;

@end
