#import <Foundation/Foundation.h>

// Two layers of ad/sponsored suppression:
//  1. DNS: getaddrinfo interposition for known Google/mobile ad endpoints
//     (covers NSURLSession, CFNetwork and Cronet's native resolver).
//  2. UI: a sweep that hides views labeled "Sponsored"/"Ad".
void MPAdBlockInstall(void);
