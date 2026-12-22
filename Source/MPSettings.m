#import "MPSettings.h"

NSString *const MPKeyDingOnly = @"MPxDingOnly";
NSString *const MPKeyLeadMeters = @"MPxDingLeadMeters";
NSString *const MPKeyBlockAds = @"MPxBlockAds";

static void MPRegisterDefaults(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [[NSUserDefaults standardUserDefaults] registerDefaults:@{
            MPKeyDingOnly : @NO,
            MPKeyLeadMeters : @0.0,
            MPKeyBlockAds : @YES,
        }];
    });
}

@implementation MPSettings
+ (BOOL)dingOnly {
    MPRegisterDefaults();
    return [[NSUserDefaults standardUserDefaults] boolForKey:MPKeyDingOnly];
}
+ (double)leadMeters {
    MPRegisterDefaults();
    return [[NSUserDefaults standardUserDefaults] doubleForKey:MPKeyLeadMeters];
}
+ (BOOL)blockAds {
    MPRegisterDefaults();
    return [[NSUserDefaults standardUserDefaults] boolForKey:MPKeyBlockAds];
}
@end
