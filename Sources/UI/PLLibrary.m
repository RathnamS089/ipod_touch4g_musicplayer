#import "PLLibrary.h"

static NSString *const kRecentKey = @"PLRecentAlbums";

// -[NSArray firstObject] only became public API in iOS 7.
static id PLFirst(NSArray *a) { return a.count ? a[0] : nil; }

@implementation PLLibrary

+ (NSArray *)allAlbums {
    return [MPMediaQuery albumsQuery].collections;
}

+ (NSArray *)albumsByArtist:(MPMediaItemCollection *)artist {
    MPMediaQuery *q = [MPMediaQuery albumsQuery];
    // The Artists list is grouped by album artist, so filter the same way (keeps compilations together).
    NSNumber *pid = [artist.representativeItem valueForProperty:MPMediaItemPropertyAlbumArtistPersistentID];
    NSString *prop = MPMediaItemPropertyAlbumArtistPersistentID;
    if (!pid.unsignedLongLongValue) {
        pid = [artist.representativeItem valueForProperty:MPMediaItemPropertyArtistPersistentID];
        prop = MPMediaItemPropertyArtistPersistentID;
    }
    if (pid) [q addFilterPredicate:[MPMediaPropertyPredicate predicateWithValue:pid forProperty:prop]];
    // Newest first reads like a discography; albums without a date go last.
    return [q.collections sortedArrayUsingComparator:^NSComparisonResult(MPMediaItemCollection *a, MPMediaItemCollection *b) {
        NSDate *da = [a.representativeItem valueForProperty:MPMediaItemPropertyReleaseDate];
        NSDate *db = [b.representativeItem valueForProperty:MPMediaItemPropertyReleaseDate];
        if (da && db) return [db compare:da];
        if (da) return NSOrderedAscending;
        if (db) return NSOrderedDescending;
        return [[self albumTitleOf:a.representativeItem] localizedCaseInsensitiveCompare:[self albumTitleOf:b.representativeItem]];
    }];
}

+ (MPMediaItemCollection *)albumForItem:(MPMediaItem *)item {
    NSNumber *pid = [item valueForProperty:MPMediaItemPropertyAlbumPersistentID];
    if (!pid) return nil;
    MPMediaQuery *q = [MPMediaQuery albumsQuery];
    [q addFilterPredicate:[MPMediaPropertyPredicate predicateWithValue:pid forProperty:MPMediaItemPropertyAlbumPersistentID]];
    return PLFirst(q.collections);
}

+ (void)noteItemPlayed:(MPMediaItem *)item {
    NSNumber *pid = [item valueForProperty:MPMediaItemPropertyAlbumPersistentID];
    if (!pid) return;
    NSMutableArray *ids = [[[NSUserDefaults standardUserDefaults] arrayForKey:kRecentKey] mutableCopy] ?: [NSMutableArray array];
    [ids removeObject:pid];
    [ids insertObject:pid atIndex:0];
    while (ids.count > 20) [ids removeLastObject];
    [[NSUserDefaults standardUserDefaults] setObject:ids forKey:kRecentKey];
}

+ (NSArray *)recentAlbums:(NSUInteger)limit {
    NSMutableArray *out = [NSMutableArray array];
    for (NSNumber *pid in [[NSUserDefaults standardUserDefaults] arrayForKey:kRecentKey]) {
        MPMediaQuery *q = [MPMediaQuery albumsQuery];
        [q addFilterPredicate:[MPMediaPropertyPredicate predicateWithValue:pid forProperty:MPMediaItemPropertyAlbumPersistentID]];
        MPMediaItemCollection *album = PLFirst(q.collections);
        if (album) [out addObject:album];   // gone if deleted in iMazing since
        if (out.count == limit) return out;
    }
    if (out.count < limit) {
        // Fresh install: fill from the system's own play history (what the stock Music app played).
        // One pass to read each date once, then sort the small list.
        NSMutableArray *played = [NSMutableArray array];
        for (MPMediaItem *song in [MPMediaQuery songsQuery].items) {
            NSDate *d = [song valueForProperty:MPMediaItemPropertyLastPlayedDate];
            NSNumber *pid = [song valueForProperty:MPMediaItemPropertyAlbumPersistentID];
            if (d && pid) [played addObject:@[d, pid, song]];
        }
        [played sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[0] compare:a[0]]; }];
        NSMutableSet *seen = [NSMutableSet set];
        for (MPMediaItemCollection *album in out) {
            id pid = [album.representativeItem valueForProperty:MPMediaItemPropertyAlbumPersistentID];
            if (pid) [seen addObject:pid];
        }
        for (NSArray *entry in played) {
            if ([seen containsObject:entry[1]]) continue;
            [seen addObject:entry[1]];
            MPMediaItemCollection *album = [self albumForItem:entry[2]];
            if (album) [out addObject:album];
            if (out.count == limit) break;
        }
    }
    return out;
}

+ (NSString *)titleOf:(MPMediaItem *)item {
    return [item valueForProperty:MPMediaItemPropertyTitle] ?: @"Unknown Song";
}

+ (NSString *)artistOf:(MPMediaItem *)item {
    NSString *a = [item valueForProperty:MPMediaItemPropertyAlbumArtist];
    if (!a.length) a = [item valueForProperty:MPMediaItemPropertyArtist];
    return a.length ? a : @"Unknown Artist";
}

+ (NSString *)albumTitleOf:(MPMediaItem *)item {
    NSString *a = [item valueForProperty:MPMediaItemPropertyAlbumTitle];
    return a.length ? a : @"Unknown Album";
}

+ (NSString *)yearOf:(MPMediaItem *)item {
    NSDate *d = [item valueForProperty:MPMediaItemPropertyReleaseDate];
    if (!d) return nil;
    NSDateComponents *c = [[NSCalendar currentCalendar] components:NSYearCalendarUnit fromDate:d];
    return [NSString stringWithFormat:@"%ld", (long)c.year];
}

+ (NSString *)summaryOf:(NSArray *)items {
    double total = 0;
    for (MPMediaItem *i in items) total += [[i valueForProperty:MPMediaItemPropertyPlaybackDuration] doubleValue];
    long minutes = lround(total / 60);
    NSString *songs = items.count == 1 ? @"1 song" : [NSString stringWithFormat:@"%lu songs", (unsigned long)items.count];
    if (minutes >= 120) return [NSString stringWithFormat:@"%@, %ld hours %ld minutes", songs, minutes / 60, minutes % 60];
    return [NSString stringWithFormat:@"%@, %ld minute%@", songs, minutes, minutes == 1 ? @"" : @"s"];
}

+ (BOOL)item:(MPMediaItem *)a isItem:(MPMediaItem *)b {
    if (!a || !b) return NO;
    return [[a valueForProperty:MPMediaItemPropertyPersistentID] isEqual:[b valueForProperty:MPMediaItemPropertyPersistentID]];
}

@end
