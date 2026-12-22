#import <Foundation/Foundation.h>

// Plays a short bundled "ding" (Source/DingData.c). Safe from any thread.
@interface MPDingPlayer : NSObject
+ (void)playDing;
@end
