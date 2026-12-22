#import "MPSettingsViewController.h"
#import "MapsPlus.h"
#import "MPSettings.h"
#import "MPDingPlayer.h"
#import "MPTurnTracker.h"

typedef struct { double meters; const char *title; const char *footer; } MPLeadOption;

static const MPLeadOption kLeadOptions[] = {
    { 0,     "Right away (Google's own timing)", "" },
    { 30.48, "About 100 feet before the turn",   "" },
    { 76.2,  "About 250 feet before the turn",   "" },
    { 152.4, "About 500 feet before the turn",   "" },
    { 304.8, "About 1000 feet before the turn",  "" },
    { 25,    "About 25 meters before the turn",  "" },
    { 100,   "About 100 meters before the turn", "" },
    { 250,   "About 250 meters before the turn", "" },
    { 500,   "About 500 meters before the turn", "" },
};
static const NSUInteger kLeadCount = sizeof(kLeadOptions) / sizeof(kLeadOptions[0]);

@interface MPSettingsViewController ()
@end

@implementation MPSettingsViewController

- (instancetype)init {
    if ((self = [self initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"Maps Plus";
        self.navigationItem.rightBarButtonItem =
            [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                          target:self
                                                          action:@selector(done)];
    }
    return self;
}

- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSUInteger)leadSelection {
    double cur = MPSettings.leadMeters;
    for (NSUInteger i = 0; i < kLeadCount; i++)
        if (fabs(kLeadOptions[i].meters - cur) < 1.0) return i;
    return 0;
}

#pragma mark - table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    switch (s) {
        case 0: return 1 + (MPSettings.dingOnly ? kLeadCount + 1 : 0); // switch [+lead options +test]
        case 1: return 1;
        default: return 2;
    }
}

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    switch (s) {
        case 0: return @"Turn notifications";
        case 1: return @"Ads & sponsored";
        default: return @"About";
    }
}

- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    switch (s) {
        case 0:
            return @"Google Maps decides when to prompt a turn by distance — "
                   @"road type and speed set thresholds Google picked internally; "
                   @"there is no official setting. Maps Plus reads each guidance "
                   @"announcement and re-times the ding to fire at your chosen "
                   @"distance before the turn. A ding can be delayed closer to "
                   @"the turn, but never earlier than Google's own announcement.";
        case 1:
            return @"Blocks Google ad/promo endpoints (doubleclick, adservices, "
                   "in-app promo ads) at the DNS layer and hides rows labeled "
                   "\u201cSponsored\u201d in search and Explore.";
        default: return @"Made for sideloading (LiveContainer / Sideloadly / ESign). "
                         "Sign-in and push may behave differently in re-signed apps.";
    }
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell;
    if (ip.section == 0) {
        if (ip.row == 0) {
            cell = [tv dequeueReusableCellWithIdentifier:@"sw"];
            if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                                     reuseIdentifier:@"sw"];
            cell.textLabel.text = @"Ding instead of voice";
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            UISwitch *sw = [UISwitch new];
            sw.on = MPSettings.dingOnly;
            [sw addTarget:self action:@selector(toggleDing:)
         forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
            cell.textLabel.textColor = [UIColor labelColor];
        } else if (!MPSettings.dingOnly) {
            cell = [UITableViewCell new];
        } else {
            NSUInteger leadIdx = ip.row - 1;
            if (leadIdx == kLeadCount) {   // last row: test ding
                cell = [tv dequeueReusableCellWithIdentifier:@"test"];
                if (!cell) cell = [[UITableViewCell alloc]
                    initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"test"];
                cell.textLabel.text = @"Test ding";
                cell.textLabel.textColor = [UIColor systemOrangeColor];
                cell.accessoryView = nil;
                cell.accessoryType = UITableViewCellAccessoryNone;
            } else {
                cell = [tv dequeueReusableCellWithIdentifier:@"lead"];
                if (!cell) cell = [[UITableViewCell alloc]
                    initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"lead"];
                cell.textLabel.text = [NSString stringWithUTF8String:kLeadOptions[leadIdx].title];
                cell.textLabel.textColor = [UIColor labelColor];
                cell.accessoryView = nil;
                cell.accessoryType = (leadIdx == [self leadSelection])
                    ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
            }
        }
    } else if (ip.section == 1) {
        cell = [tv dequeueReusableCellWithIdentifier:@"ad"];
        if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                                reuseIdentifier:@"ad"];
        cell.textLabel.text = @"Block ads & sponsored content";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.textColor = [UIColor labelColor];
        UISwitch *sw = [UISwitch new];
        sw.on = MPSettings.blockAds;
        [sw addTarget:self action:@selector(toggleAds:)
     forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    } else {
        cell = [tv dequeueReusableCellWithIdentifier:@"about"];
        if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                                reuseIdentifier:@"about"];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryView = nil;
        cell.accessoryType = UITableViewCellAccessoryNone;
        if (ip.row == 0) {
            cell.textLabel.text = @"Maps Plus";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"v%@", MP_VERSION];
        } else {
            cell.textLabel.text = @"Source";
            cell.detailTextLabel.text = @"github.com/SpencerGraffunder/MapsPlus";
        }
        cell.textLabel.textColor = [UIColor labelColor];
    }
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 0 && MPSettings.dingOnly) {
        NSUInteger leadIdx = ip.row - 1;
        if (leadIdx < kLeadCount) {
            [[NSUserDefaults standardUserDefaults] setDouble:kLeadOptions[leadIdx].meters
                                                    forKey:MPKeyLeadMeters];
            [tv reloadSections:[NSIndexSet indexSetWithIndex:0]
              withRowAnimation:UITableViewRowAnimationNone];
        } else if (leadIdx == kLeadCount) {
            [MPDingPlayer playDing];
        }
    }
}

- (void)toggleDing:(UISwitch *)sw {
    [[NSUserDefaults standardUserDefaults] setBool:sw.on forKey:MPKeyDingOnly];
    if (!sw.on) [[MPTurnTracker shared] cancelAllPending];
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:0]
                  withRowAnimation:UITableViewRowAnimationFade];
}

- (void)toggleAds:(UISwitch *)sw {
    [[NSUserDefaults standardUserDefaults] setBool:sw.on forKey:MPKeyBlockAds];
}

@end
