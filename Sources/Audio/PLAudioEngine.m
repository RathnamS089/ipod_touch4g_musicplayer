#import "PLAudioEngine.h"
#import "PLRingBuffer.h"
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreMedia/CoreMedia.h>
#include <pthread.h>
#include <unistd.h>

const double PLEngineSampleRate = 44100.0;
const NSUInteger PLEQBandCount = 10;

static const uint32_t kRingFrames = 44100 * 4;       // ~4 s of decoded audio (1.4 MB)
static const uint32_t kMinFreeToDecode = 16384;      // decode another chunk only when this much room exists
static const float kMaxBandGain = 12.0f;

#pragma mark - PLTrack

@implementation PLTrack
+ (instancetype)trackWithItem:(MPMediaItem *)item tag:(NSInteger)tag {
    NSURL *url = [item valueForProperty:MPMediaItemPropertyAssetURL];
    if (!url) return nil;
    PLTrack *t = [PLTrack new];
    t.item = item;
    t.url = url;
    t.duration = [[item valueForProperty:MPMediaItemPropertyPlaybackDuration] doubleValue];
    t.tag = tag;
    return t;
}
@end

// A run of frames in the ring that belongs to one track.
@interface PLSegment : NSObject
@property (nonatomic) uint64_t startFrame;          // ring writePos when this track's first frame went in
@property (nonatomic) NSTimeInterval startOffset;   // seconds into the track at startFrame
@property (nonatomic, strong) PLTrack *track;
@end
@implementation PLSegment
@end

#pragma mark - Render callback (real-time thread: no locks, no ObjC, no malloc)

typedef struct {
    PLRing ring;
} PLRenderContext;

static OSStatus PLRender(void *inRefCon, AudioUnitRenderActionFlags *ioActionFlags,
                         const AudioTimeStamp *inTimeStamp, UInt32 inBusNumber,
                         UInt32 inNumberFrames, AudioBufferList *ioData) {
    PLRenderContext *ctx = (PLRenderContext *)inRefCon;
    float *left = (float *)ioData->mBuffers[0].mData;
    float *right = (float *)ioData->mBuffers[ioData->mNumberBuffers > 1 ? 1 : 0].mData;
    uint32_t got = PLRingReadSplit(&ctx->ring, left, right, inNumberFrames);
    if (got < inNumberFrames) {
        memset(left + got, 0, (inNumberFrames - got) * sizeof(float));
        memset(right + got, 0, (inNumberFrames - got) * sizeof(float));
        if (got == 0) *ioActionFlags |= kAudioUnitRenderAction_OutputIsSilence;
    }
    return noErr;
}

#pragma mark - Engine

@implementation PLAudioEngine {
    PLRenderContext _ctx;
    AUGraph _graph;
    AudioUnit _eqUnit;
    BOOL _graphRunning;

    // Decoder state: guarded by _lock (decoder thread + main thread).
    pthread_mutex_t _lock;
    NSThread *_decoderThread;
    volatile BOOL _exit;
    AVAssetReader *_reader;
    AVAssetReaderOutput *_output;
    PLTrack *_decodingTrack;
    PLTrack *_pendingTrack;            // open this at the current write position
    NSTimeInterval _pendingOffset;
    PLTrack *_nextTrack;               // append this when the current one ends
    float *_carry;                     // frames decoded but not yet fitting in the ring
    uint32_t _carryFrames, _carryOffset, _carryCapacity;

    // Segment bookkeeping: guarded by _segLock (decoder + main; never held for long).
    pthread_mutex_t _segLock;
    NSMutableArray *_segments;
    BOOL _eof;                         // decoder has nothing more to add

    NSTimer *_pollTimer;
    PLTrack *_reportedTrack;
    PLSegment *_currentSegment;
    PLTrack *_loadingTrack;            // what loadTrack asked for, until its first frames play
    NSTimeInterval _loadingOffset;
    BOOL _wantPlay;

    BOOL _eqEnabled;
    float _gains[10];
    float _preamp;
}

- (instancetype)init {
    if ((self = [super init])) {
        PLRingInit(&_ctx.ring, kRingFrames);
        pthread_mutex_init(&_lock, NULL);
        pthread_mutex_init(&_segLock, NULL);
        _segments = [NSMutableArray array];
        _eqEnabled = NO;
    }
    return self;
}

- (void)dealloc {
    _exit = YES;
    if (_graph) { AUGraphStop(_graph); DisposeAUGraph(_graph); }
    free(_carry);
    // the ring is leaked on purpose if the decoder thread is still winding down; the engine lives for the app's lifetime anyway
}

+ (NSArray *)bandFrequencies {
    return @[@31, @62, @125, @250, @500, @1000, @2000, @4000, @8000, @16000];
}

#pragma mark Setup

static NSError *PLOSError(OSStatus st, NSString *what) {
    return [NSError errorWithDomain:NSOSStatusErrorDomain code:st
                           userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"%@ failed (%d)", what, (int)st]}];
}

#define PLCheck(expr, what) do { OSStatus _st = (expr); if (_st != noErr) { if (error) *error = PLOSError(_st, what); return NO; } } while (0)

- (BOOL)setUp:(NSError **)error {
    AudioStreamBasicDescription fmt = {0};
    fmt.mSampleRate = PLEngineSampleRate;
    fmt.mFormatID = kAudioFormatLinearPCM;
    fmt.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagIsNonInterleaved;
    fmt.mBitsPerChannel = 32;
    fmt.mChannelsPerFrame = 2;
    fmt.mFramesPerPacket = 1;
    fmt.mBytesPerFrame = sizeof(float);   // non-interleaved: per channel buffer
    fmt.mBytesPerPacket = sizeof(float);

    PLCheck(NewAUGraph(&_graph), @"NewAUGraph");

    AudioComponentDescription eqDesc = {kAudioUnitType_Effect, kAudioUnitSubType_NBandEQ, kAudioUnitManufacturer_Apple, 0, 0};
    AudioComponentDescription ioDesc = {kAudioUnitType_Output, kAudioUnitSubType_RemoteIO, kAudioUnitManufacturer_Apple, 0, 0};
    AUNode eqNode, ioNode;
    PLCheck(AUGraphAddNode(_graph, &eqDesc, &eqNode), @"add EQ node");
    PLCheck(AUGraphAddNode(_graph, &ioDesc, &ioNode), @"add IO node");
    PLCheck(AUGraphOpen(_graph), @"AUGraphOpen");

    AudioUnit ioUnit;
    PLCheck(AUGraphNodeInfo(_graph, eqNode, NULL, &_eqUnit), @"EQ node info");
    PLCheck(AUGraphNodeInfo(_graph, ioNode, NULL, &ioUnit), @"IO node info");

    // iOS renders 4096-frame slices when the screen is locked; without this the EQ errors out (-10874) on lock.
    UInt32 maxFrames = 4096;
    PLCheck(AudioUnitSetProperty(_eqUnit, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0, &maxFrames, sizeof(maxFrames)), @"EQ max frames");

    UInt32 bands = (UInt32)PLEQBandCount;
    PLCheck(AudioUnitSetProperty(_eqUnit, kAUNBandEQProperty_NumberOfBands, kAudioUnitScope_Global, 0, &bands, sizeof(bands)), @"EQ band count");

    PLCheck(AudioUnitSetProperty(_eqUnit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &fmt, sizeof(fmt)), @"EQ input format");
    PLCheck(AudioUnitSetProperty(_eqUnit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, &fmt, sizeof(fmt)), @"EQ output format");
    PLCheck(AudioUnitSetProperty(ioUnit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &fmt, sizeof(fmt)), @"IO input format");

    PLCheck(AUGraphConnectNodeInput(_graph, eqNode, 0, ioNode, 0), @"connect EQ -> IO");

    AURenderCallbackStruct cb = {PLRender, &_ctx};
    PLCheck(AUGraphSetNodeInputCallback(_graph, eqNode, 0, &cb), @"render callback");
    PLCheck(AUGraphInitialize(_graph), @"AUGraphInitialize");

    NSArray *freqs = [PLAudioEngine bandFrequencies];
    for (UInt32 b = 0; b < bands; b++) {
        AudioUnitParameterValue type = kAUNBandEQFilterType_Parametric;
        if (b == 0) type = kAUNBandEQFilterType_LowShelf;
        if (b == bands - 1) type = kAUNBandEQFilterType_HighShelf;
        AudioUnitSetParameter(_eqUnit, kAUNBandEQParam_FilterType + b, kAudioUnitScope_Global, 0, type, 0);
        AudioUnitSetParameter(_eqUnit, kAUNBandEQParam_Frequency + b, kAudioUnitScope_Global, 0, [freqs[b] floatValue], 0);
        AudioUnitSetParameter(_eqUnit, kAUNBandEQParam_Bandwidth + b, kAudioUnitScope_Global, 0, 1.0f, 0); // octaves
    }
    [self applyEQ];

    _decoderThread = [[NSThread alloc] initWithTarget:self selector:@selector(decoderMain) object:nil];
    _decoderThread.name = @"PLDecoder";
    [_decoderThread start];

    _pollTimer = [NSTimer timerWithTimeInterval:0.1 target:self selector:@selector(poll) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:_pollTimer forMode:NSRunLoopCommonModes];
    return YES;
}

#pragma mark Transport (main thread)

- (BOOL)playing { return _graphRunning; }

- (void)startGraph {
    if (_graph && !_graphRunning && AUGraphStart(_graph) == noErr) _graphRunning = YES;
}

- (void)stopGraph {
    if (_graph && _graphRunning) { AUGraphStop(_graph); _graphRunning = NO; }
}

- (void)play {
    _wantPlay = YES;
    [self startGraph];
}

- (void)pause {
    _wantPlay = NO;
    [self stopGraph];
}

- (void)stop {
    _wantPlay = NO;
    [self stopGraph];
    pthread_mutex_lock(&_lock);
    [self flushLocked];
    _nextTrack = nil;
    pthread_mutex_unlock(&_lock);
    _currentSegment = nil;
    _reportedTrack = nil;
    _loadingTrack = nil;
}

// Must hold _lock and have the graph stopped.
- (void)flushLocked {
    [_reader cancelReading];
    _reader = nil;
    _output = nil;
    _decodingTrack = nil;
    _pendingTrack = nil;
    _carryFrames = _carryOffset = 0;
    PLRingReset(&_ctx.ring);
    pthread_mutex_lock(&_segLock);
    [_segments removeAllObjects];
    _eof = NO;
    pthread_mutex_unlock(&_segLock);
}

- (void)loadTrack:(PLTrack *)track atTime:(NSTimeInterval)time {
    BOOL resume = _graphRunning;
    [self stopGraph];
    pthread_mutex_lock(&_lock);
    [self flushLocked];
    _pendingTrack = track;
    _pendingOffset = MAX(0, time);
    pthread_mutex_unlock(&_lock);
    _currentSegment = nil;
    _loadingTrack = track;
    _loadingOffset = MAX(0, time);
    if (resume || _wantPlay) [self startGraph];
}

- (void)seekTo:(NSTimeInterval)time {
    PLTrack *t = self.currentTrack;
    if (!t) return;
    if (t.duration > 0) time = MIN(time, t.duration - 0.5);
    [self loadTrack:t atTime:time];   // same PLTrack object => no "didStartTrack" for a seek
}

- (void)setNextTrack:(PLTrack *)track {
    // If the decoder already started appending a *different* following track, re-sync:
    // reload the current track at the current position so the new choice is honoured.
    BOOL stale = NO;
    pthread_mutex_lock(&_segLock);
    NSUInteger cur = _currentSegment ? [_segments indexOfObjectIdenticalTo:_currentSegment] : NSNotFound;
    if (cur != NSNotFound && cur + 1 < _segments.count) {
        PLTrack *buffered = ((PLSegment *)_segments[cur + 1]).track;
        stale = !(track && buffered.tag == track.tag && [buffered.url isEqual:track.url]);
    }
    pthread_mutex_unlock(&_segLock);

    if (stale) {
        PLTrack *current = self.currentTrack;
        NSTimeInterval at = self.currentTime;
        [self loadTrack:current atTime:at];
    }

    pthread_mutex_lock(&_lock);
    pthread_mutex_lock(&_segLock);
    BOOL idle = _eof;
    if (idle && track) _eof = NO;
    pthread_mutex_unlock(&_segLock);
    if (idle && track) {
        // Decoder already ran dry (e.g. the next track was set late): append right away.
        _pendingTrack = track;
        _pendingOffset = 0;
        _nextTrack = nil;
    } else {
        _nextTrack = track;
    }
    pthread_mutex_unlock(&_lock);
}

#pragma mark Position (main thread)

- (PLSegment *)segmentAtFrame:(uint64_t)frame {
    PLSegment *found = nil;
    for (PLSegment *s in _segments) {
        if (s.startFrame <= frame) found = s; else break;
    }
    return found;
}

- (PLTrack *)currentTrack {
    return _currentSegment ? _currentSegment.track : _loadingTrack;
}

- (NSTimeInterval)currentTime {
    PLSegment *s = _currentSegment;
    if (!s) return _loadingTrack ? _loadingOffset : 0;
    uint64_t rd = PLAtomicLoad(&_ctx.ring.readPos);
    if (rd < s.startFrame) return s.startOffset;
    return s.startOffset + (double)(rd - s.startFrame) / PLEngineSampleRate;
}

- (void)poll {
    uint64_t rd = PLAtomicLoad(&_ctx.ring.readPos);
    uint64_t wr = PLAtomicLoad(&_ctx.ring.writePos);

    pthread_mutex_lock(&_segLock);
    PLSegment *seg = [self segmentAtFrame:rd];
    if (seg) {
        // drop segments that have fully played
        NSUInteger idx = [_segments indexOfObjectIdenticalTo:seg];
        if (idx != NSNotFound && idx > 0) [_segments removeObjectsInRange:NSMakeRange(0, idx)];
    }
    BOOL finished = _eof && rd >= wr;
    pthread_mutex_unlock(&_segLock);

    if (seg) { _currentSegment = seg; _loadingTrack = nil; }
    if (seg && seg.track != _reportedTrack) {
        _reportedTrack = seg.track;
        [self.delegate audioEngine:self didStartTrack:seg.track];
    }
    if (finished && _graphRunning) {
        [self stopGraph];
        _wantPlay = NO;
        pthread_mutex_lock(&_segLock);
        _eof = NO;            // report once
        pthread_mutex_unlock(&_segLock);
        [self.delegate audioEngineDidFinish:self];
    }
}

#pragma mark Decoder thread

- (void)decoderMain {
    while (!_exit) {
        @autoreleasepool {
            pthread_mutex_lock(&_lock);
            BOOL worked = [self decodeStepLocked];
            pthread_mutex_unlock(&_lock);
            if (!worked) usleep(15000);
        }
    }
}

- (void)reportFailure:(PLTrack *)track error:(NSError *)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate audioEngine:self didFailTrack:track error:error];
    });
}

// Opens `track` for decoding and marks where it starts in the ring. Returns NO on failure.
- (BOOL)openTrackLocked:(PLTrack *)track offset:(NSTimeInterval)offset {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:track.url options:nil];
    NSArray *audioTracks = [asset tracksWithMediaType:AVMediaTypeAudio];
    NSError *err = nil;
    AVAssetReader *reader = audioTracks.count ? [AVAssetReader assetReaderWithAsset:asset error:&err] : nil;
    if (!reader) {
        [self reportFailure:track error:err ?: [NSError errorWithDomain:@"PLAudioEngine" code:1 userInfo:@{NSLocalizedDescriptionKey: @"No audio track"}]];
        return NO;
    }
    NSDictionary *settings = @{
        AVFormatIDKey: @(kAudioFormatLinearPCM),
        AVSampleRateKey: @(PLEngineSampleRate),
        AVNumberOfChannelsKey: @2,
        AVLinearPCMBitDepthKey: @32,
        AVLinearPCMIsFloatKey: @YES,
        AVLinearPCMIsNonInterleaved: @NO,
        AVLinearPCMIsBigEndianKey: @NO,
    };
    AVAssetReaderAudioMixOutput *output = [AVAssetReaderAudioMixOutput assetReaderAudioMixOutputWithAudioTracks:audioTracks audioSettings:settings];
    if (![reader canAddOutput:output]) {
        [self reportFailure:track error:[NSError errorWithDomain:@"PLAudioEngine" code:2 userInfo:@{NSLocalizedDescriptionKey: @"Can't decode this format"}]];
        return NO;
    }
    [reader addOutput:output];
    if (offset > 0) reader.timeRange = CMTimeRangeMake(CMTimeMakeWithSeconds(offset, (int32_t)PLEngineSampleRate), kCMTimePositiveInfinity);
    if (![reader startReading]) {
        [self reportFailure:track error:reader.error];
        return NO;
    }
    _reader = reader;
    _output = output;
    _decodingTrack = track;

    PLSegment *seg = [PLSegment new];
    seg.startFrame = _ctx.ring.writePos;
    seg.startOffset = offset;
    seg.track = track;
    pthread_mutex_lock(&_segLock);
    [_segments addObject:seg];
    pthread_mutex_unlock(&_segLock);
    return YES;
}

- (void)advanceLocked {
    _reader = nil;
    _output = nil;
    _decodingTrack = nil;
    // Try the queued next track; a broken one is reported and we stop (the player picks another).
    PLTrack *next = _nextTrack;
    _nextTrack = nil;
    if (next && [self openTrackLocked:next offset:0]) return;
    pthread_mutex_lock(&_segLock);
    _eof = YES;
    pthread_mutex_unlock(&_segLock);
}

- (BOOL)drainCarryLocked {
    if (!_carryFrames) return YES;
    uint32_t n = PLRingWrite(&_ctx.ring, _carry + (size_t)_carryOffset * 2, _carryFrames);
    _carryOffset += n;
    _carryFrames -= n;
    if (!_carryFrames) _carryOffset = 0;
    return _carryFrames == 0;
}

- (BOOL)decodeStepLocked {
    if (_pendingTrack) {
        PLTrack *t = _pendingTrack;
        NSTimeInterval off = _pendingOffset;
        _pendingTrack = nil;
        if (![self openTrackLocked:t offset:off]) [self advanceLocked];
        return YES;
    }
    if (!_reader) return NO;
    if (!_carryFrames && PLRingFreeFrames(&_ctx.ring) < kMinFreeToDecode) return NO;
    if (![self drainCarryLocked]) return NO;
    if (PLRingFreeFrames(&_ctx.ring) < kMinFreeToDecode) return NO;

    CMSampleBufferRef sb = [_output copyNextSampleBuffer];
    if (!sb) {
        if (_reader.status == AVAssetReaderStatusFailed) [self reportFailure:_decodingTrack error:_reader.error];
        [self advanceLocked];
        return YES;
    }

    AudioBufferList abl;
    CMBlockBufferRef block = NULL;
    OSStatus st = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(sb, NULL, &abl, sizeof(abl), NULL, NULL,
                                                                          kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment, &block);
    if (st == noErr && abl.mNumberBuffers >= 1) {
        const float *pcm = (const float *)abl.mBuffers[0].mData;
        uint32_t frames = abl.mBuffers[0].mDataByteSize / (2 * sizeof(float));
        uint32_t wrote = PLRingWrite(&_ctx.ring, pcm, frames);
        if (wrote < frames) {
            uint32_t left = frames - wrote;
            if (left > _carryCapacity) {
                _carry = (float *)realloc(_carry, (size_t)left * 2 * sizeof(float));
                _carryCapacity = left;
            }
            memcpy(_carry, pcm + (size_t)wrote * 2, (size_t)left * 2 * sizeof(float));
            _carryFrames = left;
            _carryOffset = 0;
        }
    }
    if (block) CFRelease(block);
    CFRelease(sb);
    return YES;
}

#pragma mark EQ

- (void)applyEQ {
    if (!_eqUnit) return;
    float maxBoost = 0;
    for (NSUInteger b = 0; b < PLEQBandCount; b++) {
        AudioUnitSetParameter(_eqUnit, kAUNBandEQParam_Gain + (UInt32)b, kAudioUnitScope_Global, 0, _gains[b], 0);
        AudioUnitSetParameter(_eqUnit, kAUNBandEQParam_BypassBand + (UInt32)b, kAudioUnitScope_Global, 0, _eqEnabled ? 0 : 1, 0);
        maxBoost = MAX(maxBoost, _gains[b]);
    }
    // Headroom: pull the level down by the largest boost so boosted bands never clip, plus the user's preamp.
    float global = _eqEnabled ? (_preamp - maxBoost) : 0;
    AudioUnitSetParameter(_eqUnit, kAUNBandEQParam_GlobalGain, kAudioUnitScope_Global, 0, global, 0);
}

- (void)setEQEnabled:(BOOL)enabled { _eqEnabled = enabled; [self applyEQ]; }

- (void)setGain:(float)db forBand:(NSUInteger)band {
    if (band >= PLEQBandCount) return;
    _gains[band] = MAX(-kMaxBandGain, MIN(kMaxBandGain, db));
    [self applyEQ];
}

- (void)setPreamp:(float)db { _preamp = MAX(-12.0f, MIN(0.0f, db)); [self applyEQ]; }

@end
