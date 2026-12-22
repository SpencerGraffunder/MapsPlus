#import <Foundation/Foundation.h>

// Tracks live speed + distance travelled so a scheduled ding can fire at a
// chosen remaining distance before the maneuver. Uses the app's own location
// authorization (we just create our own CLLocationManager inside the app).
@interface MPTurnTracker : NSObject
+ (instancetype)shared;

// Current speed estimate in m/s, or -1 when no fresh fix is available.
- (double)currentSpeedMPS;

// Watch for a turn announced `announcedMeters` ahead: calls `fire` once the
// remaining distance drops to `leadMeters` (or immediately if it is already
// closer, or if location/speed is unavailable). Cancels any pending ding for
// the same `key` that has not fired yet. Pass announcedMeters <= 0 for an
// "immediate" ding.
- (void)scheduleDingForKey:(NSString *)key
           announcedMeters:(double)announcedMeters
                leadMeters:(double)leadMeters
                      fire:(dispatch_block_t)fire;

- (void)cancelPendingForKey:(NSString *)key;
- (void)cancelAllPending;
@end
