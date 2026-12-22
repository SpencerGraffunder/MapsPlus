#import "MPSpeechHooks.h"
#import "MapsPlus.h"
#import "MPSettings.h"
#import "MPDingPlayer.h"
#import "MPTurnTracker.h"
#import <objc/runtime.h>
#import <objc/message.h>
@import AVFoundation;

#pragma mark - utterance parsing

// Parses "in 500 feet", "in 0.3 miles", "in 250 m", "in about 2 minutes",
// "half a mile", "a quarter mile" out of a guidance sentence.
// Returns distance in METERS, or -1 when nothing parses.
static double MMParseAnnouncedDistance(NSString *lower) {
    static NSRegularExpression *numUnit;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        numUnit = [NSRegularExpression
            regularExpressionWithPattern:@"in\\s+(?:about\\s+|approximately\\s+)?([0-9]+(?:[.,][0-9]+)?)\\s*(miles?|mi|feet|foot|ft|meters?|metres?|km|kilometers?|kilometres?|minutes?|mins?|min)\\b"
                                 options:0 error:nil];
    });
    NSTextCheckingResult *m = [numUnit firstMatchInString:lower options:0
                                                   range:NSMakeRange(0, lower.length)];
    if (m) {
        NSString *numStr = [[lower substringWithRange:[m rangeAtIndex:1]]
                            stringByReplacingOccurrencesOfString:@"," withString:@"."];
        double n = numStr.doubleValue;
        NSString *unit = [lower substringWithRange:[m rangeAtIndex:2]];
        if ([unit hasPrefix:@"mile"] || [unit isEqualToString:@"mi"]) return n * 1609.344;
        if ([unit isEqualToString:@"feet"] || [unit isEqualToString:@"foot"] || [unit isEqualToString:@"ft"])
            return n * 0.3048;
        if ([unit hasPrefix:@"k"]) return n * 1000.0;                       // km/kilometer...
        if ([unit hasPrefix:@"min"]) return n * 60.0 * MAX([MPTurnTracker shared].currentSpeedMPS, 0);
        return n;                                                          // meters
    }
    if ([lower containsString:@"half a mile"] || [lower containsString:@"half an mile"]) return 804.7;
    if ([lower containsString:@"quarter mile"] || [lower containsString:@"quarter of a mile"]) return 402.3;
    return -1;
}

// Coarse maneuver identity so the advance announcement and the final one for
// the SAME turn collapse into a single ding.
static NSString *MPManeuverKey(NSString *lower) {
    struct { const char *needle; const char *key; } tab[] = {
        { "u-turn", "uturn" }, { "u turn", "uturn" },
        { "turn left", "left" }, { "turn sharp left", "left" },
        { "turn slight left", "left" }, { "slight left", "left" },
        { "keep left", "left" }, { "bear left", "left" },
        { "turn right", "right" }, { "turn sharp right", "right" },
        { "turn slight right", "right" }, { "slight right", "right" },
        { "keep right", "right" }, { "bear right", "right" },
        { "merge", "merge" }, { "exit", "exit" }, { "ramp", "exit" },
        { "roundabout", "roundabout" }, { "fork", "fork" },
        { "continue", "continue" }, { "head", "continue" },
        { "arriv", "arrive" },
    };
    for (size_t i = 0; i < sizeof(tab) / sizeof(tab[0]); i++)
        if ([lower containsString:@(tab[i].needle)])
            return [NSString stringWithUTF8String:tab[i].key];
    return nil;
}

static BOOL MPShouldSilenceEntirely(NSString *lower) {
    static const char *quiet[] = {
        "recalculat", "rerout", "gettin", "checking for traffic",
        "in a few moments", "in a second", "thanks", "okay", "ok,",
        "voice guidance", "traffic conditions ahead", "speed camera",
        "screenshot", "share", "calling", "message",
    };
    for (size_t i = 0; i < sizeof(quiet) / sizeof(quiet[0]); i++)
        if ([lower containsString:@(quiet[i])]) return YES;
    return NO;
}

#pragma mark - router

static void MPHandleUtterance(NSString *speechString) {
    NSString *lower = [speechString lowercaseString];
    MPLog(@"utterance suppressed: %@", speechString);

    if (MPShouldSilenceEntirely(lower)) return;

    double announced = MMParseAnnouncedDistance(lower);
    double lead = MPSettings.leadMeters;
    NSString *key = MPManeuverKey(lower);

    if (!key && announced < 0) return;   // nothing actionable — stay silent

    dispatch_block_t ding = ^{ [MPDingPlayer playDing]; };

    if (announced > 0 && lead > 0) {
        [[MPTurnTracker shared] scheduleDingForKey:key ?: [NSString stringWithFormat:@"gen-%lu", (unsigned long)lower.hash]
                                   announcedMeters:announced
                                        leadMeters:lead
                                              fire:ding];
    } else {
        // Immediate cue: the final "Turn right now" style instruction always
        // supersedes any pending ding for the same maneuver.
        if (announced < 0 && key) [[MPTurnTracker shared] cancelPendingForKey:key];
        ding();
    }
}

#pragma mark - AVSpeechSynthesizer hook

static IMP MPOriginalSpeak = NULL;

static BOOL MPSpeakUtterance(id self, SEL _cmd, AVSpeechUtterance *utterance) {
    if (MPSettings.dingOnly && utterance.speechString.length) {
        @try {
            MPHandleUtterance(utterance.speechString);
        } @catch (NSException *e) {
            MPLog(@"utterance handling failed: %@", e);
        }
        // Keep Maps' guidance audio state machine happy: real speech would
        // call these back; without them ducking could stay engaged.
        __weak AVSpeechSynthesizer *synth = (AVSpeechSynthesizer *)self;
        id del = ((AVSpeechSynthesizer *)self).delegate;
        SEL started = @selector(speechSynthesizer:didStartSpeakingUtterance:);
        SEL finished = @selector(speechSynthesizer:didFinishSpeakingUtterance:);
        if (del && [del respondsToSelector:started]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                ((void (*)(id, SEL, id, id))objc_msgSend)(del, started, synth, utterance);
            });
        }
        if (del && [del respondsToSelector:finished]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                ((void (*)(id, SEL, id, id))objc_msgSend)(del, finished, synth, utterance);
            });
        }
        return YES;
    }
    return ((BOOL (*)(id, SEL, AVSpeechUtterance *))MPOriginalSpeak)(self, _cmd, utterance);
}

void MPSpeechHooksInstall(void) {
    Class c = NSClassFromString(@"AVSpeechSynthesizer");
    if (!c) { MPLog(@"AVSpeechSynthesizer not found!"); return; }
    Method m = class_getInstanceMethod(c, @selector(speakUtterance:));
    if (!m) { MPLog(@"speakUtterance: not found!"); return; }
    // Replace the IMP directly (keeps the method list untouched; the dylib
    // outlives the process so we never restore).
    MPOriginalSpeak = method_setImplementation(m, (IMP)MPSpeakUtterance);
    MPLog(@"speech hook installed");
}
