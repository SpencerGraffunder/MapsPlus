#import "MPAdBlock.h"
#import "MapsPlus.h"
#import "MPSettings.h"
#import <netdb.h>
#import <dlfcn.h>
#import <objc/runtime.h>
@import UIKit;

// dyld interposing (self-contained; some iOS SDKs lack mach-o/dyld-interposing.h)
#define MP_DYLD_INTERPOSE(_rep, _repl) \
    __attribute__((used)) \
    static struct { const void *replacement; const void *replacee; } \
    _interpose_##_repl __attribute__((section("__DATA,__interpose"))) = \
    { (const void *)(unsigned long)&(_rep), (const void *)(unsigned long)&(_repl) };

#pragma mark - DNS blocklist

static BOOL MPHostBlocked(const char *host) {
    static const char *needles[] = {
        "doubleclick",            // googleads.g.doubleclick.net, doubleclick.net
        "googlesyndication",      // pagead2.googlesyndication.com
        "googleadservices",       // ad click/measurement
        "pagead",                 // any residual pagead host
        "ogads-pa",               // Google in-app promotional ads (maps promos)
        "adservice.google",       // adservices
        "adsystem",               // 3p fallbacks
        "googleads",              // googleadservices/… covered, plus googleadapis
    };
    for (size_t i = 0; i < sizeof(needles) / sizeof(needles[0]); i++)
        if (strstr(host, needles[i])) return YES;
    return NO;
}

static int (*MPOrigGetAddrInfo)(const char *, const char *,
                                const struct addrinfo *, struct addrinfo **);

// dyld rewrites getaddrinfo bindings process-wide (including our own calls),
// so grab the real implementation via dlsym, which ignores interposition.
// RTLD_DEFAULT searches in load order (libSystem first); our replacement is
// not exported under the name "getaddrinfo", so this can never return us.
__attribute__((constructor)) static void MPRigGetAddrInfo(void) {
    MPOrigGetAddrInfo = (int (*)(const char *, const char *,
                                 const struct addrinfo *, struct addrinfo **))
                        dlsym(RTLD_DEFAULT, "getaddrinfo");
    if (!MPOrigGetAddrInfo)
        MPOrigGetAddrInfo = (int (*)(const char *, const char *,
                                     const struct addrinfo *, struct addrinfo **))
                            dlsym(RTLD_NEXT, "getaddrinfo");
}

static int MPGetAddrInfo(const char *node, const char *service,
                         const struct addrinfo *hints, struct addrinfo **res) {
    if (node && MPSettings.blockAds && MPHostBlocked(node)) {
        MPLog(@"DNS blocked: %s", node);
        return EAI_NONAME;
    }
    if (!MPOrigGetAddrInfo) return EAI_SYSTEM;
    return MPOrigGetAddrInfo(node, service, hints, res);
}

MP_DYLD_INTERPOSE(MPGetAddrInfo, getaddrinfo)

#pragma mark - Sponsored UI sweep

static NSRegularExpression *MPAdLabelRe(void) {
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [NSRegularExpression
            regularExpressionWithPattern:@"^(sponsored|sponsored\\s*[·•].*|ad|ads|ads by .*|contains ads.*)$"
                                 options:NSRegularExpressionCaseInsensitive error:nil];
    });
    return re;
}

// Mark views we already hid so re-walking is cheap.
static const void *kMPHiddenKey = &kMPHiddenKey;

static UIView *MPSponsoredCardForLabel(UILabel *label) {
    UIView *v = label.superview;
    UIView *candidate = v;   // at minimum hide the label's own row fragment
    for (int i = 0; v && i < 6; i++) {
        NSString *cn = NSStringFromClass([v class]);
        if ([cn rangeOfString:@"Cell"].location != NSNotFound ||
            [cn rangeOfString:@"Card"].location != NSNotFound ||
            [cn rangeOfString:@"Item"].location != NSNotFound ||
            [cn rangeOfString:@"Row"].location != NSNotFound) {
            candidate = v;
            break;
        }
        // A superview much wider than tall that dwarfs the badge is the row.
        if (CGRectGetWidth(v.frame) >= 240 &&
            CGRectGetHeight(v.frame) > CGRectGetHeight(label.frame) &&
            CGRectGetHeight(v.frame) <= 320) {
            candidate = v;
        }
        v = v.superview;
    }
    return candidate;
}

static void MPSweepView(UIView *view, NSUInteger depth, NSUInteger *hiddenCount) {
    if (view.hidden || objc_getAssociatedObject(view, kMPHiddenKey)) return;
    if ([view isKindOfClass:[UILabel class]]) {
        NSString *text = [(UILabel *)view text];
        if (text.length && text.length <= 40) {
            NSRange r = [MPAdLabelRe() rangeOfFirstMatchInString:text
                                                         options:0
                                                           range:NSMakeRange(0, text.length)];
            if (r.location == 0 && (NSUInteger)r.length == text.length) {
                UIView *card = MPSponsoredCardForLabel((UILabel *)view);
                card.hidden = YES;
                objc_setAssociatedObject(card, kMPHiddenKey, @1, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                (*hiddenCount)++;
                MPLog(@"hid sponsored view: %@ (%@)", NSStringFromClass([card class]), text);
                return;
            }
        }
    }
    for (UIView *sub in view.subviews)
        MPSweepView(sub, depth + 1, hiddenCount);
}

static void MPSweepTick(void) {
    if (!MPSettings.blockAds) return;
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive) return;
    NSUInteger hidden = 0;
    @try {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            if (scene.activationState != UISceneActivationStateForegroundActive) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows)
                MPSweepView(w, 0, &hidden);
        }
    } @catch (NSException *e) {
        MPLog(@"sweep failed: %@", e);
    }
}

static dispatch_source_t gSweepTimer;   // retained forever (file scope on purpose)

void MPAdBlockInstall(void) {
    // getaddrinfo interposition is active from dyld load; nothing to do here.
    MPLog(@"DNS interpose armed");
    gSweepTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                         dispatch_get_main_queue());
    dispatch_source_set_timer(gSweepTimer, dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC),
                              NSEC_PER_SEC * 3 / 2, NSEC_PER_SEC / 2);
    dispatch_source_set_event_handler(gSweepTimer, ^{ MPSweepTick(); });
    dispatch_resume(gSweepTimer);
    MPLog(@"sponsored UI sweep armed");
}
