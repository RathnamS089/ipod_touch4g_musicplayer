#import "PLPlayer.h"
#import "Audio/PLAudioEngine.h"
#import <AVFoundation/AVFoundation.h>

NSString *const PLPlayerTrackDidChangeNotification = @"PLPlayerTrackDidChange";
NSString *const PLPlayerStateDidChangeNotification = @"PLPlayerStateDidChange";

static NSString *const kStateKey = @"PLResumeState";
static NSString *const kEQKey = @"PLEQ";

@interface PLPlayer () <PLAudioEngineDelegate>
@end

@implementation PLPlayer {
    PLAudioEngine *_engine;
    NSArray *_items;              // MPMediaItems, in the order they were given
    NSMutableArray *_order;       // play order: NSNumber indexes into _items
    NSUInteger _pos;              // index into _order
    BOOL _wasPlayingBeforeInterruption;
    float _gains[10];
}

+ (instancetype)shared {
    static PLPlayer *p;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ p = [PLPlayer new]; });
    return p;
}

- (instancetype)init {
    if ((self = [super init])) {
        AVAudioSession *session = [AVAudioSession sharedInstance];
        [session setCategory:AVAudioSessionCategoryPlayback error:nil];
        [session setPreferredSampleRate:PLEngineSampleRate error:nil];
        [session setActive:YES error:nil];

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(interruption:) name:AVAudioSessionInterruptionNotification object:nil];
        [nc addObserver:self selector:@selector(routeChange:) name:AVAudioSessionRouteChangeNotification object:nil];

        _engine = [PLAudioEngine new];
        _engine.delegate = self;
        NSError *err = nil;
        if (![_engine setUp:&err]) NSLog(@"[Music] audio engine setup failed: %@", err);
        _items = @[];
        _order = [NSMutableArray array];
        [self loadEQ];
    }
    return self;
}

#pragma mark Queue

- (MPMediaItem *)itemAtPosition:(NSUInteger)pos {
    if (pos >= _order.count) return nil;
    return _items[[_order[pos] unsignedIntegerValue]];
}

- (MPMediaItem *)nowPlayingItem {
    PLTrack *t = _engine.currentTrack;
    return t ? t.item : [self itemAtPosition:_pos];
}

- (BOOL)playing { return _engine.playing; }
- (NSTimeInterval)currentTime { return _engine.currentTime; }
- (NSTimeInterval)duration { return [[self.nowPlayingItem valueForProperty:MPMediaItemPropertyPlaybackDuration] doubleValue]; }
- (NSUInteger)queuePosition { return _pos; }
- (NSUInteger)queueCount { return _order.count; }

static NSArray *PLPlayable(NSArray *items) {
    // DRM'd or cloud-only songs have no asset URL and can't be decoded by us.
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:items.count];
    for (MPMediaItem *it in items)
        if ([it valueForProperty:MPMediaItemPropertyAssetURL]) [out addObject:it];
    return out;
}

- (void)rebuildOrderKeeping:(NSInteger)itemIndex {
    NSUInteger n = _items.count;
    [_order removeAllObjects];
    for (NSUInteger i = 0; i < n; i++) [_order addObject:@(i)];
    if (_shuffle && n > 1) {
        for (NSUInteger i = n - 1; i > 0; i--) [_order exchangeObjectAtIndex:i withObjectAtIndex:arc4random_uniform((u_int32_t)i + 1)];
        if (itemIndex >= 0) {   // the current song goes first, the rest is shuffled behind it
            NSUInteger at = [_order indexOfObject:@(itemIndex)];
            [_order exchangeObjectAtIndex:0 withObjectAtIndex:at];
        }
    }
    _pos = itemIndex >= 0 ? [_order indexOfObject:@(itemIndex)] : 0;
}

- (void)playItems:(NSArray *)items startingAt:(NSUInteger)index {
    MPMediaItem *start = index < items.count ? items[index] : nil;
    _items = PLPlayable(items);
    if (!_items.count) return;
    NSUInteger startIdx = start ? [_items indexOfObjectIdenticalTo:start] : 0;
    if (startIdx == NSNotFound) startIdx = 0;
    [self rebuildOrderKeeping:startIdx];
    [self startPosition:_pos atTime:0 play:YES];
}

- (void)shuffleItems:(NSArray *)items {
    _shuffle = YES;
    NSArray *playable = PLPlayable(items);
    if (!playable.count) return;
    _items = playable;
    [self rebuildOrderKeeping:arc4random_uniform((u_int32_t)_items.count)];
    [self startPosition:0 atTime:0 play:YES];
    [self postState];
}

- (void)startPosition:(NSUInteger)pos atTime:(NSTimeInterval)t play:(BOOL)play {
    MPMediaItem *item = [self itemAtPosition:pos];
    if (!item) return;
    _pos = pos;
    PLTrack *track = [PLTrack trackWithItem:item tag:[_order[pos] integerValue]];
    if (!track) { [self skipFrom:pos]; return; }
    [_engine loadTrack:track atTime:t];
    if (play) [_engine play]; else [_engine pause];
    [self queueNext];
    [self updateNowPlayingInfo];
    [[NSNotificationCenter defaultCenter] postNotificationName:PLPlayerTrackDidChangeNotification object:self];
    [self postState];
}

- (NSUInteger)positionAfter:(NSUInteger)pos {
    if (!_order.count) return NSNotFound;
    if (_repeatMode == PLRepeatOne) return pos;
    if (pos + 1 < _order.count) return pos + 1;
    return _repeatMode == PLRepeatAll ? 0 : NSNotFound;
}

- (void)queueNext {
    NSUInteger n = [self positionAfter:_pos];
    MPMediaItem *item = n == NSNotFound ? nil : [self itemAtPosition:n];
    [_engine setNextTrack:item ? [PLTrack trackWithItem:item tag:[_order[n] integerValue]] : nil];
}

- (void)skipFrom:(NSUInteger)pos {
    NSUInteger n = [self positionAfter:pos];
    if (n == NSNotFound || n == pos) { [_engine stop]; [self postState]; return; }
    [self startPosition:n atTime:0 play:YES];
}

#pragma mark Transport

- (void)play {
    if (!_order.count) return;
    if (!_engine.currentTrack) { [self startPosition:_pos atTime:0 play:YES]; return; }
    [[AVAudioSession sharedInstance] setActive:YES error:nil];
    [_engine play];
    [self updateNowPlayingInfo];
    [self postState];
}

- (void)pause {
    [_engine pause];
    [self updateNowPlayingInfo];
    [self postState];
    [self saveState];
}

- (void)togglePlayPause { if (_engine.playing) [self pause]; else [self play]; }

- (void)next {
    if (!_order.count) return;
    NSUInteger n = _pos + 1 < _order.count ? _pos + 1 : (_repeatMode == PLRepeatOff ? NSNotFound : 0);
    if (n == NSNotFound) return;
    [self startPosition:n atTime:0 play:YES];
}

- (void)previous {
    if (!_order.count) return;
    if (_engine.currentTime > 3.0 || (_pos == 0 && _repeatMode == PLRepeatOff)) { [self seekTo:0]; return; }
    NSUInteger p = _pos > 0 ? _pos - 1 : _order.count - 1;
    [self startPosition:p atTime:0 play:YES];
}

- (void)seekTo:(NSTimeInterval)time {
    [_engine seekTo:time];
    [self updateNowPlayingInfo];
}

- (void)setShuffle:(BOOL)shuffle {
    if (_shuffle == shuffle) return;
    _shuffle = shuffle;
    if (_order.count) {
        NSInteger cur = [_order[_pos] integerValue];
        [self rebuildOrderKeeping:cur];
        [self queueNext];
    }
    [self postState];
}

- (void)setRepeatMode:(PLRepeatMode)repeatMode {
    _repeatMode = repeatMode;
    if (_order.count) [self queueNext];
    [self postState];
}

- (void)postState {
    [[NSNotificationCenter defaultCenter] postNotificationName:PLPlayerStateDidChangeNotification object:self];
}

#pragma mark Engine delegate

- (void)audioEngine:(PLAudioEngine *)engine didStartTrack:(PLTrack *)track {
    // Gapless transition (or a fresh load): sync our position to whatever is actually playing.
    NSUInteger pos = [_order indexOfObject:@(track.tag)];
    if (pos != NSNotFound) _pos = pos;
    [self queueNext];
    [self updateNowPlayingInfo];
    [[NSNotificationCenter defaultCenter] postNotificationName:PLPlayerTrackDidChangeNotification object:self];
    [self saveState];
}

- (void)audioEngine:(PLAudioEngine *)engine didFailTrack:(PLTrack *)track error:(NSError *)error {
    NSLog(@"[Music] can't play %@: %@", [track.item valueForProperty:MPMediaItemPropertyTitle], error);
    NSUInteger pos = [_order indexOfObject:@(track.tag)];
    if (pos == NSNotFound) return;
    PLTrack *cur = _engine.currentTrack;
    if (cur && cur.tag != track.tag) {
        // The queued next song failed while the current one keeps playing: queue the one after it.
        NSUInteger n = [self positionAfter:pos];
        MPMediaItem *item = (n == NSNotFound || n == pos) ? nil : [self itemAtPosition:n];
        if (item) [_engine setNextTrack:[PLTrack trackWithItem:item tag:[_order[n] integerValue]]];
        return;
    }
    if (!cur) [self skipFrom:pos];
    // If the current song is the broken one, the engine has already moved on to the queued next song
    // (or, at the end of the queue, it reports audioEngineDidFinish:).
}

- (void)audioEngineDidFinish:(PLAudioEngine *)engine {
    [_engine stop];   // drop the finished track so Play starts the queue again from the top
    _pos = 0;
    [self updateNowPlayingInfo];
    [self postState];
}

#pragma mark Audio session

- (void)interruption:(NSNotification *)n {
    NSUInteger type = [n.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue];
    if (type == AVAudioSessionInterruptionTypeBegan) {
        _wasPlayingBeforeInterruption = _engine.playing;
        [_engine pause];
        [self postState];
    } else {
        NSUInteger opts = [n.userInfo[AVAudioSessionInterruptionOptionKey] unsignedIntegerValue];
        if (_wasPlayingBeforeInterruption && (opts & AVAudioSessionInterruptionOptionShouldResume)) {
            dispatch_async(dispatch_get_main_queue(), ^{ [self play]; });
        }
    }
}

- (void)routeChange:(NSNotification *)n {
    // Headphones pulled out: pause, like every DAP should.
    NSUInteger reason = [n.userInfo[AVAudioSessionRouteChangeReasonKey] unsignedIntegerValue];
    if (reason == AVAudioSessionRouteChangeReasonOldDeviceUnavailable) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self pause]; });
    }
}

#pragma mark Lock screen

- (void)updateNowPlayingInfo {
    MPMediaItem *item = self.nowPlayingItem;
    if (!item) { [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = nil; return; }
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    for (NSString *key in @[MPMediaItemPropertyTitle, MPMediaItemPropertyArtist, MPMediaItemPropertyAlbumTitle,
                            MPMediaItemPropertyPlaybackDuration, MPMediaItemPropertyArtwork]) {
        id v = [item valueForProperty:key];
        if (v) info[key] = v;
    }
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(_engine.currentTime);
    info[MPNowPlayingInfoPropertyPlaybackRate] = @(_engine.playing ? 1.0 : 0.0);
    info[MPNowPlayingInfoPropertyPlaybackQueueIndex] = @(_pos);
    info[MPNowPlayingInfoPropertyPlaybackQueueCount] = @(_order.count);
    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = info;
}

- (void)handleRemoteControlEvent:(UIEvent *)event {
    if (event.type != UIEventTypeRemoteControl || _videoActive) return;
    switch (event.subtype) {
        case UIEventSubtypeRemoteControlPlay: [self play]; break;
        case UIEventSubtypeRemoteControlPause:
        case UIEventSubtypeRemoteControlStop: [self pause]; break;
        case UIEventSubtypeRemoteControlTogglePlayPause: [self togglePlayPause]; break;
        case UIEventSubtypeRemoteControlNextTrack: [self next]; break;
        case UIEventSubtypeRemoteControlPreviousTrack: [self previous]; break;
        default: break;
    }
}

#pragma mark Resume (Rockbox-style: come back exactly where you left off)

- (void)saveState {
    if (!_items.count) return;
    NSMutableArray *ids = [NSMutableArray arrayWithCapacity:_items.count];
    for (MPMediaItem *it in _items) [ids addObject:[it valueForProperty:MPMediaItemPropertyPersistentID]];
    NSDictionary *state = @{@"ids": ids, @"order": [_order copy], @"pos": @(_pos),
                            @"time": @(_engine.currentTime), @"shuffle": @(_shuffle), @"repeat": @(_repeatMode)};
    [[NSUserDefaults standardUserDefaults] setObject:state forKey:kStateKey];
}

- (void)restoreState {
    NSDictionary *state = [[NSUserDefaults standardUserDefaults] objectForKey:kStateKey];
    NSArray *ids = state[@"ids"];
    if (!ids.count) return;
    NSMutableDictionary *byID = [NSMutableDictionary dictionary];
    for (MPMediaItem *it in [MPMediaQuery songsQuery].items) byID[[it valueForProperty:MPMediaItemPropertyPersistentID]] = it;

    NSMutableArray *items = [NSMutableArray array];
    NSMutableDictionary *oldToNew = [NSMutableDictionary dictionary];
    [ids enumerateObjectsUsingBlock:^(NSNumber *pid, NSUInteger i, BOOL *stop) {
        MPMediaItem *it = byID[pid];
        if (it && [it valueForProperty:MPMediaItemPropertyAssetURL]) { oldToNew[@(i)] = @(items.count); [items addObject:it]; }
    }];
    if (!items.count) return;
    _items = items;
    _shuffle = [state[@"shuffle"] boolValue];
    _repeatMode = [state[@"repeat"] integerValue];
    [_order removeAllObjects];
    NSUInteger oldPos = [state[@"pos"] unsignedIntegerValue], newPos = 0;
    NSArray *oldOrder = state[@"order"];
    for (NSUInteger i = 0; i < oldOrder.count; i++) {
        NSNumber *mapped = oldToNew[oldOrder[i]];
        if (!mapped) continue;
        if (i <= oldPos) newPos = _order.count;
        [_order addObject:mapped];
    }
    if (!_order.count) { [self rebuildOrderKeeping:0]; newPos = 0; }
    BOOL samePlace = (oldPos < oldOrder.count && oldToNew[oldOrder[oldPos]] != nil);
    [self startPosition:newPos atTime:samePlace ? [state[@"time"] doubleValue] : 0 play:NO];
}

#pragma mark EQ

- (void)loadEQ {
    NSDictionary *eq = [[NSUserDefaults standardUserDefaults] objectForKey:kEQKey];
    _eqEnabled = [eq[@"on"] boolValue];
    _preamp = [eq[@"preamp"] floatValue];
    NSArray *g = eq[@"gains"];
    for (NSUInteger b = 0; b < PLEQBandCount; b++) {
        _gains[b] = b < g.count ? [g[b] floatValue] : 0;
        [_engine setGain:_gains[b] forBand:b];
    }
    [_engine setPreamp:_preamp];
    [_engine setEQEnabled:_eqEnabled];
}

- (void)saveEQ {
    NSMutableArray *g = [NSMutableArray array];
    for (NSUInteger b = 0; b < PLEQBandCount; b++) [g addObject:@(_gains[b])];
    [[NSUserDefaults standardUserDefaults] setObject:@{@"on": @(_eqEnabled), @"preamp": @(_preamp), @"gains": g} forKey:kEQKey];
}

- (void)setEqEnabled:(BOOL)eqEnabled { _eqEnabled = eqEnabled; [_engine setEQEnabled:eqEnabled]; [self saveEQ]; }
- (void)setPreamp:(float)preamp { _preamp = preamp; [_engine setPreamp:preamp]; [self saveEQ]; }
- (float)gainForBand:(NSUInteger)band { return band < PLEQBandCount ? _gains[band] : 0; }
- (void)setGain:(float)db forBand:(NSUInteger)band {
    if (band >= PLEQBandCount) return;
    _gains[band] = db;
    [_engine setGain:db forBand:band];
    [self saveEQ];
}

+ (NSDictionary *)presets {
    //            31   62  125  250  500   1k   2k   4k   8k  16k
    return @{
        @"Flat":     @[@0, @0, @0, @0, @0, @0, @0, @0, @0, @0],
        @"Bass":     @[@6, @5, @4, @2, @0, @0, @0, @0, @0, @0],
        @"Treble":   @[@0, @0, @0, @0, @0, @0, @2, @4, @5, @6],
        @"Vocal":    @[@-2, @-2, @-1, @1, @3, @3, @2, @1, @0, @-1],
        @"Loudness": @[@5, @4, @2, @0, @-1, @-1, @0, @2, @4, @5],
        @"IEM warm": @[@3, @3, @2, @1, @0, @0, @-1, @-2, @-1, @0],
    };
}

+ (NSArray *)eqPresetNames { return @[@"Flat", @"Bass", @"Treble", @"Vocal", @"Loudness", @"IEM warm"]; }

- (void)applyEQPreset:(NSString *)name {
    NSArray *g = [PLPlayer presets][name];
    if (!g) return;
    for (NSUInteger b = 0; b < PLEQBandCount; b++) {
        _gains[b] = [g[b] floatValue];
        [_engine setGain:_gains[b] forBand:b];
    }
    [self saveEQ];
}

@end
