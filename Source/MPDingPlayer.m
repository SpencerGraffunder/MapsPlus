#import "MPDingPlayer.h"
#import "MapsPlus.h"
#import "DingData.h"
@import AVFoundation;

@implementation MPDingPlayer

+ (void)playDing {
    static AVAudioPlayer *player;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSData *wav = [NSData dataWithBytes:MPDingWav length:MPDingWavLen];
        NSError *err = nil;
        player = [[AVAudioPlayer alloc] initWithData:wav fileTypeHint:@"com.apple.coreaudio.format-wav" error:&err];
        if (!player) {
            player = [[AVAudioPlayer alloc] initWithData:wav error:&err];
        }
        if (!player) {
            MPLog(@"ding player init failed: %@", err);
            player = nil;
        } else {
            [player prepareToPlay];
        }
    });
    if (!player) return;
    // Play on the main queue: Maps owns the app audio session (duckOthers
    // while guidance plays); we deliberately do NOT touch the session so the
    // ding rides the same category as Google's own prompts.
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            [player setCurrentTime:0];
            [player play];
        } @catch (NSException *e) {
            MPLog(@"ding play failed: %@", e);
        }
    });
}

@end
