// PLAudioEngine: a small Rockbox-style playback engine.
//
//   AVAssetReader (decoder thread)  ->  lock-free ring (float PCM)  ->  AUGraph: [render cb] -> NBandEQ -> RemoteIO
//
// Because tracks are decoded into one continuous PCM stream, the next track is
// appended the moment the current one runs out: true gapless for ALAC/WAV/AIFF.

#import <Foundation/Foundation.h>
#import <MediaPlayer/MediaPlayer.h>

extern const double PLEngineSampleRate;   // 44100
extern const NSUInteger PLEQBandCount;    // 10

@interface PLTrack : NSObject
@property (nonatomic, strong) MPMediaItem *item;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic) NSTimeInterval duration;
@property (nonatomic) NSInteger tag;     // owner-defined (PLPlayer: index into its item array)
+ (instancetype)trackWithItem:(MPMediaItem *)item tag:(NSInteger)tag; // nil if the item has no playable asset URL (DRM / not on device)
@end

@class PLAudioEngine;

@protocol PLAudioEngineDelegate <NSObject>
// All delegate calls arrive on the main thread.
- (void)audioEngine:(PLAudioEngine *)engine didStartTrack:(PLTrack *)track;     // includes gapless transitions
- (void)audioEngine:(PLAudioEngine *)engine didFailTrack:(PLTrack *)track error:(NSError *)error;
- (void)audioEngineDidFinish:(PLAudioEngine *)engine;                           // ran out of audio, nothing queued
@end

@interface PLAudioEngine : NSObject

@property (nonatomic, weak) id<PLAudioEngineDelegate> delegate;
@property (nonatomic, readonly) BOOL playing;                 // output running
@property (nonatomic, readonly, strong) PLTrack *currentTrack;
@property (nonatomic, readonly) NSTimeInterval currentTime;

- (BOOL)setUp:(NSError **)error;                              // builds the AUGraph, starts the decoder thread

// Throws away everything buffered and starts decoding `track` at `time`.
- (void)loadTrack:(PLTrack *)track atTime:(NSTimeInterval)time;
// What to append when the current track runs out. nil = stop after the current track.
- (void)setNextTrack:(PLTrack *)track;

- (void)play;
- (void)pause;
- (void)stop;                                                 // pause + drop everything
- (void)seekTo:(NSTimeInterval)time;

// EQ (10 bands, see +bandFrequencies). Gains in dB, clamped to +/-12.
+ (NSArray *)bandFrequencies;
- (void)setEQEnabled:(BOOL)enabled;
- (void)setGain:(float)db forBand:(NSUInteger)band;
- (void)setPreamp:(float)db;

@end
