#import "PLAppDelegate.h"
#import "PLPlayer.h"
#import "UI/PLTheme.h"
#import "UI/PLRootViewController.h"

@implementation PLApplication
// Headphone remote, lock screen and dock events land here even if nothing is first responder.
- (void)remoteControlReceivedWithEvent:(UIEvent *)event { [[PLPlayer shared] handleRemoteControlEvent:event]; }
@end

@implementation PLAppDelegate

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    [app setStatusBarStyle:UIStatusBarStyleDefault animated:NO];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = [PLTheme background];
    self.window.rootViewController = [PLRootViewController new];
    [self.window makeKeyAndVisible];

    [app beginReceivingRemoteControlEvents];
    [[PLPlayer shared] restoreState];    // paused, at the exact spot you left
    return YES;
}

- (void)applicationDidEnterBackground:(UIApplication *)app { [[PLPlayer shared] saveState]; }
- (void)applicationWillTerminate:(UIApplication *)app { [[PLPlayer shared] saveState]; }

@end
