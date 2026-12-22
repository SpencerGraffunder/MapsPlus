#import "MPTurnTracker.h"
#import "MapsPlus.h"
@import CoreLocation;
@import UIKit;

@interface MPPendingDing : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, assign) double announcedMeters;   // distance to turn at announcement
@property (nonatomic, assign) double leadMeters;        // target remaining distance
@property (nonatomic, assign) double traveled;          // meters since announcement
@property (nonatomic, assign) NSTimeInterval createdAt; // for expiry
@property (nonatomic, copy) dispatch_block_t fire;
@property (nonatomic, assign) BOOL fired;
@end
@implementation MPPendingDing
@end

@interface MPTurnTracker () <CLLocationManagerDelegate>
@property (nonatomic, strong) CLLocationManager *manager;
@property (nonatomic, strong) CLLocation *lastFix;
@property (nonatomic, assign) NSTimeInterval lastFixAt;
@property (nonatomic, strong) NSMutableDictionary<NSString *, MPPendingDing *> *pending;
@property (nonatomic, strong) dispatch_source_t timer;
@property (nonatomic, strong) dispatch_queue_t queue;
@end

@implementation MPTurnTracker

+ (instancetype)shared {
    static MPTurnTracker *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[MPTurnTracker alloc] init]; });
    return inst;
}

- (instancetype)init {
    if ((self = [super init])) {
        _pending = [NSMutableDictionary dictionary];
        _queue = dispatch_queue_create("mapsplus.tracker", DISPATCH_QUEUE_SERIAL);
        _manager = [[CLLocationManager alloc] init];
        _manager.delegate = self;
        _manager.desiredAccuracy = kCLLocationAccuracyBest;
        _manager.distanceFilter = kCLDistanceFilterNone;
        [_manager startUpdatingLocation];
        [self startTimer];
    }
    return self;
}

- (void)startTimer {
    self.timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, self.queue);
    dispatch_source_set_timer(self.timer, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC),
                              NSEC_PER_SEC, NSEC_PER_SEC / 4);
    __weak typeof(self) ws = self;
    dispatch_source_set_event_handler(self.timer, ^{ [ws evaluate]; });
    dispatch_resume(self.timer);
}

- (double)currentSpeedMPS {
    __block double sp = -1;
    dispatch_sync(self.queue, ^{
        if ([[NSDate date] timeIntervalSince1970] - self.lastFixAt < 10.0) {
            CLLocation *f = self.lastFix;
            if (f && f.speed >= 0 && f.speedAccuracy < 1.0) sp = f.speed;
            else if (f && f.speed >= 0) sp = f.speed;   // accept even coarse speed
        }
    });
    return sp;
}

#pragma mark CLLocationManagerDelegate

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    dispatch_async(self.queue, ^{
        CLLocation *fix = locations.lastObject;
        if (!fix) return;
        // Ignore stale/cached fixes (>1 min old).
        if (-[fix.timestamp timeIntervalSinceNow] > 60) return;
        CLLocation *prev = self.lastFix;
        if (prev) {
            CLLocationDistance d = [fix distanceFromLocation:prev];
            if (d < 250) { // plausible per-update hop; ignore big jumps (tunnel re-acquire)
                for (MPPendingDing *p in self.pending.allValues) p.traveled += d;
            }
        }
        self.lastFix = fix;
        self.lastFixAt = [[NSDate date] timeIntervalSince1970];
        [self evaluateLocked];
    });
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {}

#pragma mark scheduling

- (void)scheduleDingForKey:(NSString *)key
           announcedMeters:(double)announcedMeters
                leadMeters:(double)leadMeters
                      fire:(dispatch_block_t)fire {
    dispatch_async(self.queue, ^{
        // A new announcement for the same maneuver replaces the old one.
        MPPendingDing *old = self.pending[key];
        if (old && !old.fired) [self.pending removeObjectForKey:key];

        if (announcedMeters <= 0) { [self fireNow:fire]; return; }

        double speed = -1;
        if ([[NSDate date] timeIntervalSince1970] - self.lastFixAt < 10.0 && self.lastFix)
            speed = MAX(self.lastFix.speed, 0);
        if (speed < 0 || announcedMeters <= leadMeters + 15) {
            // No usable speed, or already closer than the lead target:
            // ding now (we can never ding *earlier* than Google's cue).
            [self fireNow:fire];
            return;
        }
        MPPendingDing *p = [MPPendingDing new];
        p.key = key;
        p.announcedMeters = announcedMeters;
        p.leadMeters = leadMeters;
        p.traveled = 0;
        p.createdAt = [[NSDate date] timeIntervalSince1970];
        p.fire = fire;
        self.pending[key] = p;
        MPLog(@"ding scheduled for %.0fm lead (announced %.0fm, speed %.1fm/s)",
              leadMeters, announcedMeters, speed);
    });
}

- (void)cancelPendingForKey:(NSString *)key {
    dispatch_async(self.queue, ^{ [self.pending removeObjectForKey:key]; });
}

- (void)cancelAllPending {
    dispatch_async(self.queue, ^{ [self.pending removeAllObjects]; });
}

- (void)evaluate { dispatch_async(self.queue, ^{ [self evaluateLocked]; }); }

- (void)evaluateLocked {
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSMutableArray<NSString *> *done = [NSMutableArray array];
    for (MPPendingDing *p in self.pending.allValues) {
        if (now - p.createdAt > 240) { [done addObject:p.key]; continue; }  // expired
        double remaining = p.announcedMeters - p.traveled;
        if (remaining <= p.leadMeters || remaining < 10) {
            [self fireNow:p.fire];
            [done addObject:p.key];
        }
    }
    [self.pending removeObjectsForKeys:done];
}

- (void)fireNow:(dispatch_block_t)fire {
    if (!fire) return;
    fire();
}

@end
