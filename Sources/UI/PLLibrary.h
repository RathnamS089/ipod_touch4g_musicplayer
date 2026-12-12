// PLLibrary: small helpers over MPMediaQuery, plus our own "recently played" list
// (iOS 6 has no API to update the system's play history from a third-party player).

#import <Foundation/Foundation.h>
#import <MediaPlayer/MediaPlayer.h>

@interface PLLibrary : NSObject

+ (NSArray *)allAlbums;                                         // MPMediaItemCollection, by album title
+ (NSArray *)albumsByArtist:(MPMediaItemCollection *)artist;    // one artist's albums, by year then title
+ (MPMediaItemCollection *)albumForItem:(MPMediaItem *)item;    // the album a song belongs to
+ (NSArray *)recentAlbums:(NSUInteger)limit;                    // most recent first
+ (void)noteItemPlayed:(MPMediaItem *)item;

+ (NSString *)titleOf:(MPMediaItem *)item;
+ (NSString *)artistOf:(MPMediaItem *)item;                     // album artist where set
+ (NSString *)albumTitleOf:(MPMediaItem *)item;
+ (NSString *)yearOf:(MPMediaItem *)item;                       // nil if unknown
+ (NSString *)summaryOf:(NSArray *)items;                       // "12 songs, 48 minutes"
+ (BOOL)item:(MPMediaItem *)a isItem:(MPMediaItem *)b;

@end
