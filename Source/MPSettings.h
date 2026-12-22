#import <Foundation/Foundation.h>

// UserDefaults keys (registered domain — persist with the app container).
extern NSString *const MPKeyDingOnly;    // BOOL   replace spoken guidance with a ding
extern NSString *const MPKeyLeadMeters;  // DOUBLE ding at ~this many meters before the
                                         //        turn (0 = right when Google speaks)
extern NSString *const MPKeyBlockAds;    // BOOL   block ad endpoints + Sponsored UI

@interface MPSettings : NSObject
+ (BOOL)dingOnly;
+ (double)leadMeters;
+ (BOOL)blockAds;
@end
