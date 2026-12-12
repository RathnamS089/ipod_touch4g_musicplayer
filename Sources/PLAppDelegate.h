#import <UIKit/UIKit.h>

@interface PLAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

// Receives headphone-remote / lock-screen / dock events even when nothing else is first responder.
@interface PLApplication : UIApplication
@end
