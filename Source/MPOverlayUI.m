#import "MPOverlayUI.h"
#import "MapsPlus.h"
#import "MPSettingsViewController.h"
@import UIKit;

static const void *kMPButtonOriginKey = &kMPButtonOriginKey;

#pragma mark - button

@interface MPPlusButton : UIButton
@end

@implementation MPPlusButton
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 46, 46)])) {
        [self setTitle:@"M+" forState:UIControlStateNormal];
        [self setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        self.titleLabel.font = [UIFont boldSystemFontOfSize:17];
        self.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.62];
        self.layer.cornerRadius = 23;
        self.layer.borderWidth = 1.5;
        self.layer.borderColor = [[UIColor systemOrangeColor] CGColor];
        self.accessibilityLabel = @"Maps Plus settings";
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
            initWithTarget:self action:@selector(handlePan:)];
        [self addGestureRecognizer:pan];
    }
    return self;
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    UIView *root = self.superview;
    if (!root) return;
    CGPoint t = [pan translationInView:root];
    self.center = CGPointMake(self.center.x + t.x, self.center.y + t.y);
    [pan setTranslation:CGPointZero inView:root];
    if (pan.state == UIGestureRecognizerStateEnded) {
        // Snap to the nearer edge, keep inside the safe area, remember spot.
        CGFloat w = CGRectGetWidth(root.bounds);
        CGFloat x = self.center.x < w / 2 ? 30 : w - 30;
        UIEdgeInsets safe = root.safeAreaInsets;
        CGFloat minY = safe.top + 40, maxY = CGRectGetHeight(root.bounds) - safe.bottom - 40;
        CGFloat y = fmin(fmax(self.center.y, minY), maxY);
        [UIView animateWithDuration:0.18 animations:^{ self.center = CGPointMake(x, y); }];
        [[NSUserDefaults standardUserDefaults] setFloat:x forKey:@"MPxBtnX"];
        [[NSUserDefaults standardUserDefaults] setFloat:y forKey:@"MPxBtnY"];
    }
}
@end

#pragma mark - controller

@interface MPOverlayViewController : UIViewController <UIGestureRecognizerDelegate>
@property (nonatomic, strong) MPPlusButton *button;
@end

@implementation MPOverlayViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.button = [MPPlusButton new];
    [self.view addSubview:self.button];
    [self.button addTarget:self action:@selector(openSettings)
          forControlEvents:UIControlEventTouchUpInside];

    // Restore remembered position (set once — after that the button moves
    // with drags; Maps rotates under us rarely mid-nav).
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    CGFloat x = [d floatForKey:@"MPxBtnX"], y = [d floatForKey:@"MPxBtnY"];
    if (x <= 0 || y <= 0) { x = 30; y = [UIScreen mainScreen].bounds.size.height * 0.45; }
    self.button.center = CGPointMake(x, y);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // Keep the button on-screen after rotation without disturbing the rest.
    CGSize sz = self.view.bounds.size;
    CGPoint c = self.button.center;
    c.x = fmin(fmax(c.x, 30), sz.width - 30);
    c.y = fmin(fmax(c.y, 60), sz.height - 60);
    self.button.center = c;
}

- (void)openSettings {
    MPLog(@"opening settings");
    UIAlertController *placeholder = nil; (void)placeholder;
    UINavigationController *nav =
        [[UINavigationController alloc] initWithRootViewController:[MPSettingsViewController new]];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    UIViewController *root = self.presentedViewController; (void)root;
    [self presentViewController:nav animated:YES completion:nil];
}
@end

#pragma mark - install

static UIWindow *MPMakeOverlayWindow(UIWindowScene *scene) {
    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    w.windowLevel = UIWindowLevelAlert - 50;   // above Maps UI, below alerts
    w.backgroundColor = [UIColor clearColor];
    w.userInteractionEnabled = YES;
    MPOverlayViewController *vc = [MPOverlayViewController new];
    vc.view.frame = scene.coordinateSpace.bounds;
    w.rootViewController = vc;
    w.hidden = NO;
    return w;
}

static UIWindow *gOverlayWindow;   // retained forever

void MPOverlayInstall(void) {
    void (^make)(void) = ^{
        if (gOverlayWindow) return;
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]] &&
                scene.activationState == UISceneActivationStateForegroundActive) {
                gOverlayWindow = MPMakeOverlayWindow((UIWindowScene *)scene);
                MPLog(@"overlay window attached");
                return;
            }
        }
    };
    dispatch_async(dispatch_get_main_queue(), make);
    // Scene can take a beat on cold start; retry once.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), make);
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UISceneDidActivateNotification object:nil queue:nil
                    usingBlock:^(NSNotification *n) {
        if (!gOverlayWindow) make();
    }];
}
