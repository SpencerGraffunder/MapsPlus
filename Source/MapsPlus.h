#import <Foundation/Foundation.h>

#ifndef MP_VERSION
#define MP_VERSION "dev"
#endif

extern NSString *const MPLogTag;
void MPLog(NSString *fmt, ...);
