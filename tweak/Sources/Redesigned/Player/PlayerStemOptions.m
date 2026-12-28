// The stem mode's options (PlayerStems.m), behind the sliders under its discs: how it goes over to the next song, the key the other song is
// in, what waits for the beat, and whose parts a mashup is made of (Shared/Sing/Sing.h's SGKeyStem…). A sheet of the mod's own rows on
// glass, in four tabs, so that nothing is out of sight at half its height: one goes over into the other, a little to the side. What is set in it
// is taken up as it is set. At its foot is how far ahead the sound is.
// Threading: main thread only, but for the settings' observer.
#import <os/lock.h>
#import "Core/SGCore.h"
#import "Core/SGGlass.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Sing/Sing.h"
#import "Shared/Sing/SGSingMix.h"
#import "PlayerMix.h"

typedef NS_ENUM(NSInteger, Tab) { TabTransition, TabKey, TabBeat, TabMashup };
static NSArray<SGModSection *> *sectionsOf(Tab tab);

@interface SGRStemOptions : SGModPage
@end

@implementation SGRStemOptions {
    UISegmentedControl *_tabs;
    NSInteger _tab;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _tabs = [[UISegmentedControl alloc] initWithItems:@[SGL(@"Transition"), SGL(@"Key"), SGL(@"Beat"), SGL(@"Mashup")]];
    _tabs.apportionsSegmentWidthsByContent = YES;
    _tabs.selectedSegmentIndex = _tab;
    [_tabs addTarget:self action:@selector(picked) forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView = _tabs;
}

- (void)picked {
    const NSInteger to = _tabs.selectedSegmentIndex;
    if (to == _tab) return;
    const CGFloat side = (to > _tab) == (self.view.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionLeftToRight) ? 26 : -26;
    _tab = to;
    UITableView *list = self.tableView;
    UIView *before = SGRReduceMotion() ? nil : [list snapshotViewAfterScreenUpdates:NO];
    before.frame = list.frame;
    if (before) [list.superview insertSubview:before aboveSubview:list];
    [self replaceSettingsSections:sectionsOf((Tab)to)];
    [list setContentOffset:CGPointMake(0, -list.adjustedContentInset.top) animated:NO];
    if (!before) return;
    list.alpha = 0;
    list.transform = CGAffineTransformMakeTranslation(side, 0);
    [UIView animateWithDuration:0.42 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        list.transform = CGAffineTransformIdentity;
        before.transform = CGAffineTransformMakeTranslation(-side, 0);
    } completion:nil];
    // The one is gone before the other is there to be read: the two at once are a tangle of lines.
    [UIView animateWithDuration:0.11 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{ before.alpha = 0; } completion:^(BOOL finished) { [before removeFromSuperview]; }];
    [UIView animateWithDuration:0.24 delay:0.08 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{ list.alpha = 1; } completion:nil];
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

// A choice whose names stand in another order than the numbers they are stored as.
static SGModRow *choice(NSString *title, NSString *subtitle, NSString *key, NSInteger fallback, NSArray<NSString *> *names, NSArray<NSNumber *> *values) {
    return SGSegmentRow(title, subtitle, names, ^NSInteger {
        NSUInteger at = [values indexOfObject:@(SGInt(key, fallback))];
        return at == NSNotFound ? (NSInteger)[values indexOfObject:@(fallback)] : (NSInteger)at;
    }, ^(NSInteger index) {
        if (index < 0 || index >= (NSInteger)values.count) return;
        NSInteger value = values[(NSUInteger)index].integerValue;
        if (SGInt(key, fallback) != value) SGSetInt(key, value);
    });
}

static const NSInteger kAllButVocals = 1 << SGSingMixDrums | 1 << SGSingMixBass | 1 << SGSingMixMelody;

static SGModRow *partRow(SGSingMixPart part) {
    SGModRow *row = SGSegmentRow(SGSingMixPartName(part), nil, @[@"This song", @"The other"], ^NSInteger {
        return SGInt(SGKeyStemParts, kAllButVocals) >> part & 1;
    }, ^(NSInteger index) {
        NSInteger parts = SGInt(SGKeyStemParts, kAllButVocals), to = index ? parts | 1 << part : parts & ~(1 << part);
        if (to != parts) SGSetInt(SGKeyStemParts, to);
    });
    return SGWithPartSymbol(row, SGSingMixPartSymbol(part));
}

static NSString *signature(void) {
    return [NSString stringWithFormat:@"%ld %ld %ld %d %d %ld %ld", (long)SGInt(SGKeyStemRecipe, 0), (long)SGInt(SGKeyStemKey, 0), (long)SGInt(SGKeyStemSwap, 1), SGEnabled(SGKeyStemSnap), SGHidden(SGKeyStemRestore), (long)SGInt(SGKeyStemParts, kAllButVocals),
                                      (long)SGInt(SGKeyStemCross, 0)];
}

static void observe(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
        static NSString *known;
        known = signature();
        SGObservePrefs(^{
            NSString *now = signature();
            os_unfair_lock_lock(&lock);
            BOOL same = [now isEqualToString:known];
            known = now;
            os_unfair_lock_unlock(&lock);
            if (!same) dispatch_async(dispatch_get_main_queue(), ^{ SGSingMashupSettingsChanged(); });
        });
    });
}

static NSString *bpmText(double bpm) { return [NSString stringWithFormat:@"%.0f BPM", bpm]; }

// A song's tempo and its hour on the Camelot clock, and the one it is brought to where it is shifted.
static NSString *factsText(NSString *uri, BOOL other) {
    SGSingSongFacts facts = SGSingFactsOf(uri);
    if (facts.bpm <= 0) return @"–";
    NSString *key = SGSingKeyText(facts.key), *bpm = bpmText(facts.bpm * (other ? 1 : SGSingMashupPace()));
    if (!key) return bpm;
    const int by = other ? (int)lround(SGSingMashupShifted()) : 0;
    NSString *heard = SGSingKeyText(((facts.key % 12 + by) % 12 + 12) % 12 + facts.key / 12 * 12);
    return [heard isEqualToString:key] ? [NSString stringWithFormat:@"%@ · %@", bpm, key] : [NSString stringWithFormat:@"%@ · %@ → %@", bpm, key, heard];
}

// What a part does on the way over that is made or under way.
static SGModRow *doesRow(SGSingMixPart part) {
    SGModRow *row = SGStatRow(SGSingMixPartName(part), ^NSString * {
        switch (SGSingMashupWill(part)) {
            case 0: return SGL(@"Swaps");
            case 1: return SGL(@"Layer");
            case 2: return SGL(@"Stays");
            case 3: return SGL(@"Drops out");
            default: return @"–";
        }
    });
    return SGWithPartSymbol(row, SGSingMixPartSymbol(part));
}

static NSArray<SGModSection *> *sectionsOf(Tab tab) {
    if (tab == TabTransition) {
        return @[
            SGNotedSection(@"Transition", @[
                choice(@"Length", nil, SGKeyStemCross, 0, @[@"Short", @"Balanced", @"Full song", @"Off"], @[@1, @0, @2, @3]),
                choice(@"Stem strategy", nil, SGKeyStemRecipe, 0, @[@"Automatic", @"Complete", @"Groove only", @"Texture"], @[@0, @1, @2, @3]),
                choice(@"Next song starts", nil, SGKeyStemStart, 0, @[@"On its drop", @"At the beginning"], @[@0, @1]),
                SGPageRow(@"Suggested next", ^UIViewController * { return SGRPlayerStemNextPage(); }),
            ], @"Length is how much of this song plays before the next one, and the mark on the bar moves at once. Automatic swaps the parts that go well together, lays some thinly over this song's, and keeps the ones that would clash. The voice is always last."),
            SGNotedSection(@"This transition", @[doesRow(SGSingMixDrums), doesRow(SGSingMixBass), doesRow(SGSingMixMelody), doesRow(SGSingMixVocals)], nil),
        ];
    }
    if (tab == TabKey) {
        SGModRow *(^keys)(void) = ^SGModRow * { return choice(@"Match the other song", nil, SGKeyStemKey, 0, @[@"Camelot", @"Same key", @"Original", @"With speed"], @[@0, @1, @2, @3]); };
        // Two keys to look at take two songs.
        SGModRow *strategy = SGPageRow(@"Key strategy", ^UIViewController * { return SGRPlayerStemKeyPage(keys()); });
        strategy.lacks = ^BOOL { return SGRPlayerStemsNext() == nil; };
        SGModRow *speed = SGSliderRow(@"Speed", nil, 0.8, 1.2, 0.01, ^double { return SGSingMashupSpeed(); }, ^(double value) { SGSingMashupSetSpeed(value); }, ^NSString *(double value) {
            SGSingSongFacts facts = SGSingFactsOf(SGURIString(SGPlayerState().track.URI));
            NSString *times = [NSString stringWithFormat:@"%.2fx", value];
            return facts.bpm > 0 ? [NSString stringWithFormat:@"%@ · %@", bpmText(facts.bpm * SGSingMashupPace() / SGSingMashupSpeed() * value), times] : times;
        });
        return @[
            SGNotedSection(@"Tempo and key", @[
                SGStatRow(@"This song", ^NSString * { return factsText(SGURIString(SGPlayerState().track.URI), NO); }),
                SGStatRow(@"The other", ^NSString * { return factsText(SGRPlayerStemsNext(), YES); }),
                strategy,
            ], nil),
            SGNotedSection(@"Key", @[keys()], @"Only the other song is shifted; the voice of this one stays as it is. Camelot takes the nearest key that fits. With speed lets the pitch follow the tempo, like a record."),
            SGNotedSection(@"Speed", @[speed], @"Faster or slower in the same key, until the stem mode is off."),
        ];
    }
    if (tab == TabBeat) {
        SGModRow *grid = choice(@"Beat grid", nil, SGKeyStemSwap, 1, @[@"Bar", @"Beat", @"½ beat", @"¼ beat"], @[@0, @1, @3, @4]), *back = SGHideRow(@"Back at once", @"The other parts are back the moment you let go", SGKeyStemRestore);
        grid.dimsWithout = back.dimsWithout = SGKeyStemSnap;
        return @[SGNotedSection(@"On the beat", @[SGSwitchRow(@"Snap to the beat", @"Parts you hold, turn off or swap wait for the beat", SGKeyStemSnap), grid, back], nil)];
    }
    return @[SGNotedSection(@"Mashup", @[
        partRow(SGSingMixVocals), partRow(SGSingMixMelody), partRow(SGSingMixBass), partRow(SGSingMixDrums),
        choice(@"Changing the other song", nil, SGKeyStemFade, 0, @[@"Cut", @"Quick", @"Medium", @"Smooth", @"Full"], @[@4, @1, @0, @2, @3]),
    ], @"Which song each part comes from, and how fast one song takes another's place: at once, or over one bar, two, four or eight. The parts of a transition go by this too.")];
}

void SGRPlayerStemOptionsPresent(UIView *anchor) {
    UIViewController *top = anchor.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (!top || top.isBeingDismissed) return;
    observe();
    NSString *report = SGSingMashupReport();
    SGRStemOptions *page = [[SGRStemOptions alloc] initWithTitle:@"Mix options" intro:nil sections:sectionsOf(TabTransition) footer:report];
    page.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:page action:@selector(close)];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:page];
    SGPresentDark(nav);
    SGGlassSheet(nav);
    UISheetPresentationController *sheet = nav.sheetPresentationController;
    sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    // The discs stay in sight and in use over it, so what is set is seen and heard.
    sheet.largestUndimmedDetentIdentifier = UISheetPresentationControllerDetentIdentifierMedium;
    sheet.prefersGrabberVisible = YES;
    [top presentViewController:nav animated:YES completion:nil];
}
