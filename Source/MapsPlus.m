// MapsPlus.dylib — Google Maps sideloaded tweak (ding-only guidance,
// adjustable ding lead distance, ad/sponsored suppression).
// Loaded as a plain LC_LOAD_DYLIB; no jailbreak hooks required.
#import "MapsPlus.h"
#import "MPSettings.h"
#import "MPSpeechHooks.h"
#import "MPAdBlock.h"
#import "MPOverlayUI.h"
@import UIKit;

NSString *const MPLogTag = @"MapsPlus";

void MPLog(NSString *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    NSString *body = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[%@] %@", MPLogTag, body);
}

static void MPBootstrap(void) {
    MPLog(@"Maps Plus v%@ booting (dingOnly=%d lead=%.0fm blockAds=%d)",
          MP_VERSION, MPSettings.dingOnly, MPSettings.leadMeters, MPSettings.blockAds);
    MPSpeechHooksInstall();
    MPAdBlockInstall();
    MPOverlayInstall();
}

// @catch inside a block literal trips clang under ARC; keep it in a plain fn.
static void MPSafeBootstrap(void) {
    @try {
        MPBootstrap();
    } @catch (NSException *e) {
        MPLog(@"bootstrap failed: %@", e);
    }
}

__attribute__((constructor)) static void MPInit(void) {
    @autoreleasepool {
        // Defer everything until the app has finished launching so the
        // runtime, key window and location stack all exist.
        __block id obs = [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidFinishLaunchingNotification
                        object:nil queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            [[NSNotificationCenter defaultCenter] removeObserver:obs];
            obs = nil;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                MPSafeBootstrap();
            });
        }];
    }
}
