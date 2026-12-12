#import "PLVideosViewController.h"
#import "PLLibrary.h"
#import "../PLPlayer.h"
#import <AVFoundation/AVFoundation.h>

static const CGFloat kThumbW = 112, kThumbH = 63;   // 16:9
static const CGFloat kRowH = kThumbH + 16;

#pragma mark - Thumbnails

// Grabs one frame from each video on a background queue and keeps it in a small cache.
// iTunes rarely gives music videos usable artwork, so a real frame looks far better.
@interface PLVideoThumbs : NSObject
+ (instancetype)shared;
- (UIImage *)cachedFor:(MPMediaItem *)item;
- (void)thumbFor:(MPMediaItem *)item completion:(void (^)(UIImage *img))done;
@end

@implementation PLVideoThumbs {
    NSCache *_cache;
    dispatch_queue_t _queue;
}

+ (instancetype)shared {
    static PLVideoThumbs *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [PLVideoThumbs new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _cache = [NSCache new];
        _cache.totalCostLimit = 4 * 1024 * 1024;
        _queue = dispatch_queue_create("music.videothumbs", DISPATCH_QUEUE_SERIAL);
        [[NSNotificationCenter defaultCenter] addObserver:_cache selector:@selector(removeAllObjects)
                                                     name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (id)keyFor:(MPMediaItem *)item { return [item valueForProperty:MPMediaItemPropertyPersistentID]; }

- (UIImage *)cachedFor:(MPMediaItem *)item { return [_cache objectForKey:[self keyFor:item]]; }

- (void)thumbFor:(MPMediaItem *)item completion:(void (^)(UIImage *))done {
    id key = [self keyFor:item];
    NSURL *url = [item valueForProperty:MPMediaItemPropertyAssetURL];
    NSTimeInterval duration = [[item valueForProperty:MPMediaItemPropertyPlaybackDuration] doubleValue];
    MPMediaItemArtwork *artwork = [item valueForProperty:MPMediaItemPropertyArtwork];
    CGFloat scale = [UIScreen mainScreen].scale;
    dispatch_async(_queue, ^{
        UIImage *img = nil;
        if (url) {
            AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
            AVAssetImageGenerator *gen = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
            gen.appliesPreferredTrackTransform = YES;
            gen.maximumSize = CGSizeMake(kThumbW * scale * 1.5f, kThumbH * scale * 1.5f);
            // A frame a little way in, past fades from black and title cards.
            NSTimeInterval at = duration > 0 ? MIN(30, duration * 0.2) : 10;
            CGImageRef frame = [gen copyCGImageAtTime:CMTimeMakeWithSeconds(at, 600) actualTime:NULL error:NULL];
            if (frame) {
                img = [self fill:[UIImage imageWithCGImage:frame] scale:scale];
                CGImageRelease(frame);
            }
        }
        if (!img && artwork) {
            UIImage *art = [artwork imageWithSize:CGSizeMake(kThumbW * scale, kThumbH * scale)];
            if (art) img = [self fill:art scale:scale];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (img) [self->_cache setObject:img forKey:key cost:(NSUInteger)(kThumbW * kThumbH * scale * scale * 4)];
            done(img);
        });
    });
}

// Aspect-fill into the 16:9 thumbnail with small rounded corners, drawn once so scrolling is cheap.
- (UIImage *)fill:(UIImage *)src scale:(CGFloat)scale {
    CGSize box = CGSizeMake(kThumbW, kThumbH);
    UIGraphicsBeginImageContextWithOptions(box, YES, scale);
    [[UIColor blackColor] setFill];
    UIRectFill(CGRectMake(0, 0, box.width, box.height));
    CGFloat k = MAX(box.width / src.size.width, box.height / src.size.height);
    CGSize sz = CGSizeMake(src.size.width * k, src.size.height * k);
    [src drawInRect:CGRectMake((box.width - sz.width) / 2, (box.height - sz.height) / 2, sz.width, sz.height)];
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

@end

#pragma mark - Row

@interface PLVideoCell : UITableViewCell
@property (nonatomic, strong) MPMediaItem *item;
@end

@implementation PLVideoCell {
    UIImageView *_thumb;
    UILabel *_title, *_detail;
    UIView *_separator;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:style reuseIdentifier:rid])) {
        UIView *sel = [UIView new];
        sel.backgroundColor = [PLTheme selection];
        self.selectedBackgroundView = sel;

        _thumb = [[UIImageView alloc] initWithFrame:CGRectMake(PLMargin, 8, kThumbW, kThumbH)];
        _thumb.layer.cornerRadius = 4;
        _thumb.layer.masksToBounds = YES;
        _thumb.backgroundColor = [PLTheme fill];
        [self.contentView addSubview:_thumb];

        _title = [PLTheme labelWithFont:[PLTheme regular:16] color:[PLTheme text]];
        _title.numberOfLines = 2;
        _detail = [PLTheme labelWithFont:[PLTheme regular:13] color:[PLTheme secondaryText]];
        for (UILabel *l in @[_title, _detail]) {
            l.highlightedTextColor = l.textColor;
            [self.contentView addSubview:l];
        }
        _separator = [PLTheme hairlineWithFrame:CGRectZero];
        [self.contentView addSubview:_separator];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat x = PLMargin + kThumbW + 12, tw = w - x - PLMargin;
    CGSize t = [_title.text sizeWithFont:_title.font constrainedToSize:CGSizeMake(tw, 40) lineBreakMode:NSLineBreakByTruncatingTail];
    CGFloat block = t.height + 3 + 16;
    CGFloat y = floorf((kRowH - block) / 2);
    _title.frame = CGRectMake(x, y, tw, t.height);
    _detail.frame = CGRectMake(x, y + t.height + 3, tw, 16);
    _separator.frame = CGRectMake(x, kRowH - 0.5f, w - x, 0.5f);
}

- (void)setItem:(MPMediaItem *)item {
    _item = item;
    _title.text = [PLLibrary titleOf:item];
    _detail.text = [NSString stringWithFormat:@"%@ · %@", [PLLibrary artistOf:item],
                    [PLTheme timeString:[[item valueForProperty:MPMediaItemPropertyPlaybackDuration] doubleValue]]];
    _thumb.image = [[PLVideoThumbs shared] cachedFor:item];
    if (!_thumb.image) {
        __weak PLVideoCell *weak = self;
        [[PLVideoThumbs shared] thumbFor:item completion:^(UIImage *img) {
            PLVideoCell *c = weak;
            if (!c || c.item != item || !img) return;
            c->_thumb.alpha = 0;
            c->_thumb.image = img;
            [UIView animateWithDuration:0.2 animations:^{ c->_thumb.alpha = 1; }];
        }];
    }
    [self setNeedsLayout];
}

@end

#pragma mark - Full-screen player

// The system movie player, allowed to turn sideways, and paired with our player so the music
// pauses under it and the remote buttons leave the music alone while it's up.
@interface PLVideoPlayerViewController : MPMoviePlayerViewController
@end

@implementation PLVideoPlayerViewController

- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAllButUpsideDown; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [PLPlayer shared].videoActive = YES;
    [[UIApplication sharedApplication] setStatusBarHidden:YES withAnimation:UIStatusBarAnimationFade];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [PLPlayer shared].videoActive = NO;
    [[UIApplication sharedApplication] setStatusBarHidden:NO withAnimation:UIStatusBarAnimationFade];
    [[UIApplication sharedApplication] setStatusBarStyle:UIStatusBarStyleDefault animated:NO];
}

@end

#pragma mark - List

@implementation PLVideosViewController {
    NSArray *_videos;
}

+ (NSArray *)musicVideos {
    MPMediaQuery *q = [MPMediaQuery new];
    [q addFilterPredicate:[MPMediaPropertyPredicate predicateWithValue:@(MPMediaTypeMusicVideo)
                                                           forProperty:MPMediaItemPropertyMediaType]];
    return [q.items sortedArrayUsingComparator:^NSComparisonResult(MPMediaItem *a, MPMediaItem *b) {
        return [[PLLibrary titleOf:a] localizedCaseInsensitiveCompare:[PLLibrary titleOf:b]];
    }];
}

- (instancetype)init {
    if ((self = [super init])) {
        self.title = @"Music Videos";
        self.largeTitle = @"Music Videos";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:[PLVideoCell class] forCellReuseIdentifier:@"video"];
    self.tableView.rowHeight = kRowH;
    _videos = [PLVideosViewController musicVideos];
    if (!_videos.count) {
        UILabel *l = [PLTheme labelWithFont:[PLTheme regular:15] color:[PLTheme secondaryText]];
        l.numberOfLines = 0;
        l.frame = CGRectMake(PLMargin, 0, self.tableView.bounds.size.width - 2 * PLMargin, 80);
        l.text = @"No music videos yet. Sync some to this iPod with iMazing or iTunes, under Music Videos.";
        UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 80)];
        [footer addSubview:l];
        self.tableView.tableFooterView = footer;
    }
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return _videos.count; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    PLVideoCell *cell = [tv dequeueReusableCellWithIdentifier:@"video" forIndexPath:ip];
    cell.item = _videos[ip.row];
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    MPMediaItem *item = _videos[ip.row];
    NSURL *url = [item valueForProperty:MPMediaItemPropertyAssetURL];
    if (!url) {
        // Old iTunes Store videos with FairPlay DRM give no file URL to third-party apps.
        [[[UIAlertView alloc] initWithTitle:@"Can't Play This Video"
                                    message:@"It's copy-protected, so only Apple's Videos app can play it."
                                   delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil] show];
        return;
    }
    [[PLPlayer shared] pause];
    PLVideoPlayerViewController *mp = [[PLVideoPlayerViewController alloc] initWithContentURL:url];
    mp.moviePlayer.shouldAutoplay = YES;
    // Present from the root so the rotation handler sees it and doesn't open Cover Flow over the video.
    UIViewController *root = self.view.window.rootViewController ?: self;
    [root presentMoviePlayerViewControllerAnimated:mp];
}

@end
