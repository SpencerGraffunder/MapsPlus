#import <Foundation/Foundation.h>

// Swizzles -[AVSpeechSynthesizer speakUtterance:] — the path Google Maps
// standard voice uses for turn guidance — and routes utterances to the
// ding engine when the "ding instead of voice" option is on.
void MPSpeechHooksInstall(void);
