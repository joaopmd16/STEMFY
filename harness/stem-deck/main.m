// The stem mode's player on the simulator, with no Spotify and no sound: the discs, the bar, the four parts and the options as the tweak
// compiles them (PlayerStems.m and what is beside it), over a made-up queue and a mashup that goes by a clock. Every step is drawn into
// Documents/<when>-<what>.jpg, those of a movement several times, for the way there to be looked at too; and the log ends with "deck: done",
// or it did not get there.
//     harness/stem-deck/build.sh; harness/stem-deck/shots.sh <udid> <folder>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Player/Player.h"
#import "Redesigned/Player/PlayerMix.h"
#import "Redesigned/Player/SGRSpectrum.h"
#import "Redesigned/ContextMenu/ContextMenu.h"
#import "Redesigned/Theme/PlayerSkin.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Navigation/Links.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Sing/Sing.h"
#import "Shared/Sing/SGSingMix.h"

#pragma mark - Spotify

@implementation SPTPlayerTrack { @public NSString *_uri, *_name, *_by; }
- (id)URI { return _uri; }
- (id)artistURI { return nil; }
- (NSString *)artistName { return _by; }
- (NSString *)trackTitle { return _name; }
- (NSDictionary *)metadata { return @{}; }
- (NSString *)provider { return @"context"; }
- (NSString *)UID { return _uri; }
@end

static NSArray<SPTPlayerTrack *> *sg_tracks;
static NSInteger sg_at;
static BOOL sg_paused;
@implementation SPTPlayerState
- (SPTPlayerTrack *)track { return sg_tracks[(NSUInteger)sg_at]; }
- (NSArray *)future { return [sg_tracks subarrayWithRange:NSMakeRange((NSUInteger)sg_at + 1, sg_tracks.count - (NSUInteger)sg_at - 1)]; }
- (BOOL)isPaused { return sg_paused; }
- (BOOL)isPlaying { return YES; }
- (double)duration { return 200; }
- (double)position { return 40; }
- (id)playOrigin { return nil; }
- (id)sleepTimer { return nil; }
- (id)contextURI { return nil; }
- (NSDictionary *)contextMetadata { return nil; }
- (id)options { return nil; }
- (id)restrictions { return nil; }
- (BOOL)isLoading { return NO; }
- (BOOL)isBuffering { return NO; }
- (double)positionAsOfTimestamp { return 40; }
- (NSDate *)timestamp { return nil; }
- (double)playbackSpeed { return 1; }
- (NSArray *)reverse { return @[]; }
@end
NSString *SGURIString(id uri) { return uri; }
SPTPlayerState *SGPlayerState(void) {
    static SPTPlayerState *state;
    return state ?: (state = [SPTPlayerState new]);
}

// A cover of its own for each song: two colors, a figure, and shapes of other colors out to its edge, as a real one has.
static UIImage *coverOf(NSInteger k) {
    static const CGFloat kHues[] = {0.58, 0.06, 0.83, 0.33};
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(320, 320)] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        const CGFloat hue = kHues[k % 4];
        NSArray *colors = @[(id)[UIColor colorWithHue:hue saturation:0.85 brightness:0.9 alpha:1].CGColor, (id)[UIColor colorWithHue:fmod(hue + 0.12, 1) saturation:0.8 brightness:0.35 alpha:1].CGColor];
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
        CGContextDrawLinearGradient(context.CGContext, gradient, CGPointZero, CGPointMake(320, 320), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
        for (int i = 0; i < 26; i++) {
            const CGFloat turn = i * 2.4, away = 95 + 11 * (i % 7), size = 14 + 9 * (i % 5);
            [[UIColor colorWithHue:fmod(hue + 0.09 * (i % 4) + 0.95, 1) saturation:0.3 + 0.15 * (i % 4) brightness:i % 3 ? 0.95 : 0.12 alpha:0.9] setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(160 + cos(turn) * away - size / 2, 160 + sin(turn) * away - size / 2, size, size * 1.3)] fill];
        }
        [[UIColor colorWithWhite:1 alpha:0.85] setFill];
        for (int i = 0; i <= k; i++) [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(70 + 45 * i, 90 + 30 * i, 34, 150 - 25 * i) cornerRadius:12] fill];
    }];
}
void SGRTrackArtwork(id track, void (^done)(UIImage *image)) {
    const NSInteger k = (NSInteger)[sg_tracks indexOfObject:track];
    dispatch_async(dispatch_get_main_queue(), ^{ done(coverOf(k)); });
}
NSNotificationName const SGRNowPlayingArtworkDidChangeNotification = @"harness.artwork";
UIImage *SGRNowPlayingArtwork(NSString **trackURI, NSString **identity) { return nil; }

#pragma mark - the mashup, by hand

static struct { SGSingStemPhase phase; BOOL hand; double at, mark, to; unsigned next, lies, gone; double fader; int will[4]; } sg = {SGSingStemAlone, NO, 1, 33.8, 49.8, 0, 0, 0, 0, {-1, -1, -1, -1}};
static CFTimeInterval sg_since;
NSNotificationName const SGSingMashupDidChangeNotification = @"harness.mashup";
static void tell(void) { [NSNotificationCenter.defaultCenter postNotificationName:SGSingMashupDidChangeNotification object:nil]; }
static double now(void) { return CACurrentMediaTime(); }
SGSingMashupState SGSingMashupNow(void) { return SGSingMashupOn; }
SGSingStemPhase SGSingMashupPhase(void) { return sg.phase; }
SGSingStemBar SGSingMashupBar(void) { return (SGSingStemBar){YES, sg.at + now() - sg_since, sg.mark, sg.to, 20}; }
BOOL SGSingMashupBeat(double *period, double *next) { *period = 0.5; *next = 0.5 - fmod(now(), 0.5); return YES; }
NSString *SGSingMashupBaseTrack(void) { return sg.phase == SGSingStemAlone ? nil : @"spotify:track:1"; }
NSString *SGSingMashupGoingTo(void) { return sg.phase == SGSingStemOver && !sg.hand ? @"spotify:track:1" : nil; }
BOOL SGSingMashupByHand(void) { return sg.hand; }
BOOL SGSingMashupFades(void) { return sg.phase == SGSingStemOver && sg.hand; }
double SGSingMashupFader(void) { return sg.fader; }
void SGSingMashupSetFader(double place) { sg.fader = place; }
BOOL SGSingMashupIsNext(SGSingMixPart part) { return sg.next >> part & 1; }
BOOL SGSingMashupLies(SGSingMixPart part) { return sg.lies >> part & 1; }
BOOL SGSingMashupGone(SGSingMixPart part) { return sg.gone >> part & 1; }
int SGSingMashupWill(SGSingMixPart part) { return sg.will[part]; }
double SGSingMashupShare(void) {
    static const double kOf[4] = {0.36, 0.24, 0.16, 0.24};
    double sum = 0;
    for (int p = 0; p < 4; p++) sum += kOf[p] * (sg.next >> p & 1 ? 0 : sg.lies >> p & 1 ? 0.75 : 1);
    return sg.fader < 0 ? sum + (1 - sum) * -sg.fader : sum * (1 - sg.fader);
}
BOOL SGSingMashupHeard(float song[4], float other[4]) {
    for (int p = 0; p < 4; p++) song[p] = (float)(0.09 + 0.07 * sin(now() * (3 + p))), other[p] = sg.phase == SGSingStemAlone ? 0 : 0.08f;
    return YES;
}
static BOOL sg_silent, sg_hot;
uint64_t SGRSpectrumRead(float levels[SGRSpectrumBands]) {
    for (int i = 0; i < SGRSpectrumBands; i++) levels[i] = (float)(-22 - i * 1.1 + 13 * sin(now() * 7 + i * 1.7) * sin(now() * 2.3 + i));
    // With no sound the count of analyses stands still, as on a phone whose output is not read.
    static uint64_t count;
    return sg_silent ? count : ++count;
}
BOOL SGSingMashupFailed(void) { return NO; }
BOOL SGSingMashupHasPart(SGSingMixPart part) { return YES; }
BOOL SGSingMashupPartOn(SGSingMixPart part) { return YES; }
BOOL SGSingMashupSettled(SGSingMixPart part) { return YES; }
BOOL SGSingMashupFromBase(SGSingMixPart part) { return sg.next >> part & 1; }
float SGSingMashupVolume(SGSingMixPart part) { return part == SGSingMixBass && sg.phase == SGSingStemAlone ? 0.6f : 1; }
SGSingSongFacts SGSingFactsOf(NSString *uri) { return [uri hasSuffix:@"0"] ? (SGSingSongFacts){124, 9} : [uri hasSuffix:@"1"] ? (SGSingSongFacts){128, 2} : (SGSingSongFacts){0, -1}; }
NSString *SGSingKeyText(int key) { return key < 0 ? nil : [NSString stringWithFormat:@"%d%@", (key * 7 + 7) % 12 + 1, key < 12 ? @"B" : @"A"]; }
double SGSingMashupPace(void) { return 1; }
double SGSingMashupSpeed(void) { return 1; }
double SGSingMashupShifted(void) { return -1; }
int SGSingMashupMatch(NSString *uri) { return 80; }
double SGSingMashupNear(void) { return 1; }
double SGSingMashupOverNear(NSString *uri) { return 1; }
BOOL SGSingMashupCanCross(void) { return YES; }
NSString *SGSingMashupNote(void) { return nil; }
NSString *SGSingMashupReport(void) { return @"22 s · 100% · 640 ms"; }
NSString *SGSingWhereText(void) { return nil; }
NSString *SGSingMashupPicked(void) { return nil; }
void SGSingMashupPick(NSString *uri) {}
void SGSingMashupLearn(NSString *uri, void (^done)(void)) {}
void SGSingMashupClips(NSArray<NSString *> *uris) {}
void SGSingMashupFinish(void) {}
void SGSingMashupHearSong(NSInteger which) {}
void SGSingMashupHurry(BOOL on) { NSLog(@"deck: hurry %d", on); }
void SGSingMashupStay(void) { NSLog(@"deck: stay"); }
void SGSingMashupOver(NSString *uri) {}
void SGSingMashupSeek(double seconds) {}
void SGSingMashupSetFromBase(SGSingMixPart part, BOOL fromBase) {}
void SGSingMashupSetPartOn(SGSingMixPart part, BOOL on) {}
void SGSingMashupSetSpeed(double speed) {}
void SGSingMashupSetVolume(SGSingMixPart part, float volume) {}
void SGSingMashupSettingsChanged(void) {}
void SGSingMashupShuffle(void) {}
void SGSingMashupSolo(unsigned parts) {}
void SGSingMashupTurn(BOOL on) {}
void SGSingMashupGoTo(NSString *uri, SGSingLeave how) {}
BOOL SGSingMixBeta(void) { return YES; }
void SGSingMixSetBeta(BOOL on) {}
NSString *SGSingMixPartName(SGSingMixPart part) { return SGL(@[@"Vocals", @"Drums", @"Bass", @"Melody"][part]); }
NSString *SGSingMixPartSymbol(SGSingMixPart part) { return @[@"mic.fill", @"circle.grid.cross.fill", @"speaker.wave.2.fill", @"pianokeys"][part]; }

#pragma mark - the rest of the tweak

static UIView *sg_host;
UIView *SGRPlayerSpotifyView(void) { return sg_host; }
CGRect SGRPlayerStemsFade(BOOL faded) { return CGRectMake(0, 62, 402, 48); }
BOOL SGRPlayerClean(void) { return NO; }
BOOL SGRPlayerLyricsOpen(void) { return NO; }
void SGRPlayerToggleLyrics(void) {}
UIView *SGRPlayerCoverList(void) { return nil; }
CGRect SGRPlayerCoverFrameIn(UIView *host) { return CGRectNull; }
UIColor *SGRPlayerLitColor(void) { return [UIColor colorWithRed:0.12 green:0.84 blue:0.38 alpha:1]; }
void SGRPlayerFieldApplyBackground(void) {}
void SGRPlayerFieldHoldArtwork(UIImage *image, NSString *identity) {}
void SGRPlayerLandscapeBackgroundChanged(void) {}
void SGRPlayerLyricLineUpdate(void) {}
void SGRPlayerMenuWatch(UIView *button) {}
void SGRPlayerShare(void) {}
BOOL SGRPlayerMixReady(void) { return YES; }
void SGRPlayerMixPresent(UIView *anchor) {}
void SGRPlayerMotionFollowBackground(void) {}
UIFont *SGRPlayerTitleFont(UIContentSizeCategory largest) { return [UIFont systemFontOfSize:20 weight:UIFontWeightBold]; }
void SGRPlayerSoundWanted(BOOL wanted) { NSLog(@"deck: the sound is wanted: %d", wanted); }
void SGRPlayerVisualiserUpdate(void) {}
BOOL SGRPlayerSkinShowing(void) { return NO; }
BOOL SGRPlayerIsTransitioning(void) { return NO; }
BOOL SGRPlainCheckOn(void) { return NO; }
UIColor *SGRAccentColor(void) { return nil; }
BOOL SGRAccentSwap(CGFloat *r, CGFloat *g, CGFloat *b) { return NO; }
void SGRSetSheetPaintRoot(UIView *root) {}
void SGRHoldClear(UIView *view) {}
id SGKaraokePlayer(void) { return nil; }
void SGKaraokeSeek(NSInteger ms) {}
BOOL SGOpenSpotifyURI(NSURL *uri) { return YES; }
void SGDressPageBar(UIViewController *page) {}
void SGPlacePageBar(UIViewController *page) {}
void SGUndressPageBar(UIViewController *page) {}

#pragma mark - what it does

@interface NSObject (Deck)
- (void)toggleParts;
- (void)showSlot:(BOOL)shown;
- (void)aim:(BOOL)moving;
- (void)draw;
- (void)showTitle;
- (void)picked;
@end

// A phone that is hot: at Serious, as with the models at work.
static NSProcessInfoThermalState heat(id self, SEL _cmd) { return sg_hot ? NSProcessInfoThermalStateSerious : NSProcessInfoThermalStateNominal; }

@interface HarnessDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation HarnessDelegate {
    CFTimeInterval _began;
}

- (void)shoot:(NSString *)what {
    UIWindow *window = self.window;
    UIImage *shot = [[[UIGraphicsImageRenderer alloc] initWithSize:window.bounds.size format:({ UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat new]; f.scale = 1; f; })] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [window drawViewHierarchyInRect:window.bounds afterScreenUpdates:NO];
    }];
    NSString *folder = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    [UIImageJPEGRepresentation(shot, 0.6) writeToFile:[folder stringByAppendingPathComponent:[NSString stringWithFormat:@"%05.2f-%@.jpg", now() - _began - kReady, what]] atomically:YES];
}

// The covers are made a while after launch, on a busy Mac a long one.
static const double kReady = 14;
- (void)at:(double)seconds do:(void (^)(void))does {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((seconds < 1 ? seconds : seconds + kReady) * NSEC_PER_SEC)), dispatch_get_main_queue(), does);
}

- (void)at:(double)seconds shoot:(NSString *)what { [self at:seconds do:^{ [self shoot:what]; }]; }

- (void)through:(double)from to:(double)to shoot:(NSString *)what {
    for (double t = from; t <= to; t += 0.09) [self at:t shoot:what];
}

static void set(double at, SGSingStemPhase phase, BOOL hand, unsigned next, unsigned lies) {
    sg.at = at, sg.phase = phase, sg.hand = hand, sg.next = next, sg.lies = lies;
    sg_since = now();
    tell();
}

static id deck(void) {
    for (UIView *view in sg_host.subviews) if ([NSStringFromClass(view.class) isEqualToString:@"SGRStemDeck"]) return view;
    return nil;
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    _began = sg_since = now();
    method_setImplementation(class_getInstanceMethod(object_getClass(NSProcessInfo.processInfo), @selector(thermalState)), (IMP)heat);
    NSMutableArray *tracks = [NSMutableArray array];
    NSArray *names = @[@"Uma música de nome comprido demais para caber ao lado do disco", @"A próxima, também de nome comprido", @"Terceira", @"Quarta"], *by = @[@"Artista Um, Artista Dois, Artista Três", @"Outra Artista", @"Trio", @"Banda"];
    for (NSUInteger i = 0; i < 4; i++) {
        SPTPlayerTrack *track = [SPTPlayerTrack new];
        track->_uri = [NSString stringWithFormat:@"spotify:track:%lu", (unsigned long)i], track->_name = names[i], track->_by = by[i];
        [tracks addObject:track];
    }
    sg_tracks = tracks;
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *root = [UIViewController new];
    root.view.backgroundColor = [UIColor colorWithRed:0.1 green:0.12 blue:0.2 alpha:1];
    self.window.rootViewController = root;
    [self.window makeKeyAndVisible];
    [self at:0.6 do:^{
        sg_host = root.view;
        SGRPlayerStemsLayout(sg_host);
        SGRGlyphButton *stems = SGRPlayerMakeMashupButton();
        stems.frame = CGRectMake(16, 64, SGRPlayerMashupButtonWidth(stems), 44);
        [sg_host addSubview:stems];
        SGRGlassCapsuleInside(stems, "stems", stems.bounds.size, NO);
    }];
    [self at:1.1 shoot:@"alone"];
    // Hot, the ring moves on: two pictures of it are to differ. And without a sound there is none.
    [self at:1.2 do:^{ sg_hot = YES; }];
    [self at:1.7 shoot:@"hot-1"];
    [self at:1.95 shoot:@"hot-2"];
    [self at:2 do:^{ sg_silent = YES; }];
    [self at:2.9 shoot:@"silent"];
    [self at:2.95 do:^{ sg_hot = sg_silent = NO; }];
    // The disc into four, and back.
    [self at:3 do:^{ [deck() toggleParts]; }];
    [self through:3.03 to:3.9 shoot:@"split"];
    [self at:4.6 shoot:@"four"];
    [self at:5 do:^{ [deck() toggleParts]; }];
    [self through:5.03 to:5.9 shoot:@"joined"];
    // The mark: further off at once, then the capsule.
    [self at:6.2 do:^{ sg.mark = 21, sg.to = 37; }];
    [self at:6.35 shoot:@"mark-goes"];
    [self at:6.9 do:^{ set(18, SGSingStemAlone, NO, 0, 0); }];
    [self at:7.6 shoot:@"pill"];
    // On the way over: the drums, then the bass and a layer of the melody.
    [self at:8 do:^{ set(21, SGSingStemOver, NO, 1 << SGSingMixDrums, 0); }];
    [self through:8.05 to:8.5 shoot:@"two-comes"];
    [self at:9.2 shoot:@"two-drums"];
    [self at:9.4 do:^{ set(27, SGSingStemOver, NO, 1 << SGSingMixDrums | 1 << SGSingMixBass, 1 << SGSingMixMelody); }];
    [self at:10.4 shoot:@"two-layer"];
    [self at:10.6 do:^{ [deck() toggleParts]; }];
    // Apart from each other: pictures in a row leave the animation no time between them.
    for (int i = 0; i < 3; i++) [self at:10.75 + i * 0.6 shoot:@"two-split"];
    [self at:14.5 shoot:@"two-four"];
    [self at:14.7 do:^{ [deck() toggleParts]; }];
    // The fader, to the other song.
    [self at:15.7 do:^{
        set(12, SGSingStemOver, YES, 0xE, 0);
        [deck() showSlot:YES];
    }];
    [self at:16.4 shoot:@"fader-middle"];
    [self at:16.5 do:^{ sg.fader = 0.6; [deck() aim:YES]; [deck() draw]; [deck() showTitle]; }];
    [self at:17.3 shoot:@"fader-other"];
    [self at:17.5 do:^{ sg.fader = 0; [deck() showSlot:NO]; set(9, SGSingStemAlone, NO, 0, 0); }];
    // The options, a tab after another.
    [self at:18.1 do:^{
        sg.will[0] = 0, sg.will[1] = 0, sg.will[2] = 2, sg.will[3] = 1;
        SGRPlayerStemOptionsPresent(sg_host);
    }];
    for (int tab = 0; tab < 4; tab++) {
        [self at:19.5 + tab * 1.4 do:^{
            UINavigationController *nav = (UINavigationController *)self.window.rootViewController.presentedViewController;
            UISegmentedControl *tabs = (UISegmentedControl *)nav.topViewController.navigationItem.titleView;
            if (![tabs isKindOfClass:UISegmentedControl.class]) return;
            tabs.selectedSegmentIndex = tab;
            [tabs sendActionsForControlEvents:UIControlEventValueChanged];
        }];
        if (tab) [self at:19.5 + tab * 1.4 + 0.12 shoot:[NSString stringWithFormat:@"tab%d-goes", tab]];
        [self at:20.5 + tab * 1.4 shoot:[NSString stringWithFormat:@"tab%d", tab]];
    }
    [self at:26 do:^{ NSLog(@"deck: done"); printf("deck: done\n"); fflush(stdout); }];
    return YES;
}

@end

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(HarnessDelegate.class)); }
}
