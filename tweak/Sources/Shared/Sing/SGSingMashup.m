// The stem mode (Sing.h): one song goes over into the next of the queue on the beat, part by part, and the two can be mixed by hand
// while both are there. With the Instruments model the parts are four, else two, the vocals and the rest.
//
//     1. Alone. A song has a stretch of its own (SGKeyStemCross: some seconds of it, or nearly all): a mark in it where the next one
//        comes in, and an end where that one takes over. Meanwhile the engine separates as far ahead as its rings go
//        (SGSingEngineSetMashLead), and the song's beat, its bars and its key are heard (SGSingBeatModel.h, or SGSingBeat.h without
//        the model), again as more of it is there. Mark and end are put on its bars.
//     2. Crossing. A few seconds before the mark, or as the user asks, Spotify is asked for the next song. As the request goes out
//        (SGSingMashupLeave) what is separated ahead is taken out, up to the end, and the engine plays it on from the very frame
//        it was at, so the song goes on as if nothing had been, while the new one loads unheard and has its beat heard.
//     3. Mixed. The new song comes in at the mark, on the bar, the old one at its tempo by then. By itself it brings its drums,
//        then its bass and melody, and its voice at the end; asked for by the user, all but its voice at once. The parts can be
//        changed by hand, which is kept for the next time these two meet. At the end the old song is over, and the new one is alone.
//
// Everything of the sound is in memory and gone with the mode. What is kept is each song's tempo and key, and the mixes made.
//
// Threading: the public functions on main, but for SGSingMashupLeave's, any; the rest on a serial queue of its own, on a timer
// while it is on.
#import "Core/SGCore.h"
#import <os/lock.h>
#import <stdatomic.h>
#import "SGSingBeat.h"
#import "SGSingBeatModel.h"
#import "SGSingBed.h"
#import "SGSingClip.h"
#import "SGSingEngine.h"
#import "SGSingMashup.h"
#import "SGSingPass.h"
#import "SGSingRecipe.h"
#import "SGSingStart.h"
#import "SGSingStretch.h"
#import "SGSingTones.h"
#import "SGSingWindow.h"

static const double kEvery = 0.1;
static const double kHeardIn = 4.4, kHeardMost = 29;        // seconds a beat is first heard in, and the most it is heard in
static const double kHeardAgain = 20;                       // and with this many in, it is asked for afresh, once: the model costs seconds of the CPU
static const double kHeardMore = 16;                        // and this many are enough to tell it by whole bars without that
static const double kSettles = 3;                           // seconds between looks at whether the loop is still on the beat
static const double kSettledOver = 8;
static const double kLeavesEnd = 6;                         // of a song's last seconds, not used
static const double kGetsReady = 8.5;                         // before the mark the next song is asked for
static const double kGetsSought = 1.8;                       // and this much sooner where it is to be sought in, with a bar more for its voice
static const double kMostLead = 2.6;                        // seconds of that bar at the most
static const double kLeastMash = 8;                         // seconds of a mashup by hand before it goes over to the song under it
static const double kNamedAfter = 2;                       // seconds into this song's wait for the next one's lyrics
static const double kSeekWithin = 3;                        // seconds that seek has to be carried out in
static const double kMostSlid = 2.6;                        // semitones the next song may come in away from its own key and go back to it from
static const double kLeastPace = 0.8, kMostPace = 1.2;     // how far the voice goes along with the beat of another song
static const double kWaitedFor = 18;                         // seconds of a song's clip that are told apart where it is waited for
static const double kOpensWithin = 4;                       // seconds a song that was just begun may still be sought to its best part in
static const double kJustBegun = 5;                         // seconds into it a song may be to count as that
static const double kMostRide = 0.26;                        // of the tempo: the most a voice is taken along with, faster or slower
static const double kEarly = 0.022;                         // a part goes over this much before its beat, as in the engine
static const double kLeastWay = 11.4;                       // seconds of a way over at the least: the next song is asked for, sought in, and heard before its end
static const double kMostAhead = 30;                         // seconds of this song read ahead at the most
static const double kLeastAhead = 6.5;                      // of the song separated ahead before it may be left; the wait for the next one is longer, and its last bars go round over the rest of that
static const double kLeastUnder = 2.5;                      // and before the next song's music may come in under its voice, which is then all of it that is heard
static const double kRushed = 12;                           // seconds the two share where that is asked for now
static const double kFullAhead = 7;                         // and what a stretch leaves time for
static const double kFills = 0.42;                          // how fast that fills at the least, a second of it in a second (Spotify decodes no faster)
static const double kMixLead = 15;                          // held ahead while two songs play: the beat is told near what plays
static const double kLeastShared = 3.5;                     // left of the old song as it is left, in whole bars
static const double kComes = 10;                            // and past its end the next song's music is waited for, where it is on its way
static const double kStep = 0.04, kMostSlide = 0.1;         // of the tempo: a step of the way to the next song's, and the most that is slid over
static const double kHeardKnown = 3;                         // enough of a song whose clip was heard already
enum { kSongsKept = 3000, kPairsKept = 300, kMisses = 3 };

NSNotificationName const SGSingMashupDidChangeNotification = @"SGSingMashupDidChange";

// A loop the engine may be reading, let go of a second after it says it does not. A copy of one that only sits elsewhere on the
// beat shares the sound of the first.
@interface SGSingLoop : NSObject
@property (nonatomic) SGSingLoop *owner;
@property (nonatomic) CFAbsoluteTime unusedSince;
@property (nonatomic) NSMutableData *voice;   // the vocals of a way over, the only sound of its own beside its owner's
@end

@implementation SGSingLoop {
@public
    SGSingBase base;
    SGSingBedSpare spare;
}
- (void)dealloc {
    for (int p = 0; p < kSGSingMashParts && !_owner; p++) free(base.loop[p][0]), free(base.loop[p][1]);
    free(spare.sound[0]), free(spare.sound[1]);
}
@end

#pragma mark - what main knows

static SGSingMashupState sg_state;
static SGSingStemPhase sg_phase;
static double sg_progress;
static BOOL sg_failed, sg_fourParts, sg_byHand;
static NSString *sg_going;           // the song the way over is to, nil with none under way
static unsigned sg_next;             // the parts that are the next song's by now, as heard, a bit each
static unsigned sg_lies, sg_gone;    // the ones it lies over, and the ones that left their place empty
static int sg_will[kSGSingMashParts] = {-1, -1, -1, -1};   // what each does on the way over that is made or under way, an SGSingAction, -1 for none
static unsigned sg_off;              // the parts of one song alone turned off
static unsigned sg_parts;            // from the loop, a bit each
static SGSingEngine *sg_mixes;
static NSUInteger sg_run;            // counts the starts and stops: what an earlier one still says is dropped
static NSString *sg_playing, *sg_base;   // the songs: the one that plays, and the one the loop is of
static atomic_bool sg_canCross;
static _Atomic float sg_near;        // how much of what a way over takes is there, 0 to 1

#pragma mark - what the queue knows

static dispatch_queue_t sg_queue;
static dispatch_source_t sg_timer;
static NSUInteger sg_running;        // the start it runs for
static SGSingEngine *sg_engine;
static double sg_rate;
static BOOL sg_apart;
// The song that plays in mono, `heard` frames from `from` on: the whole of it, and it without the vocals.
static float *sg_whole, *sg_rest;
static struct {
    unsigned generation;
    BOOL begun, known;
    uint64_t start, keptTo, from, heard, total, settled;
    int looks, misses;               // the times a beat was looked for, and not found
    BOOL modeled, again;             // the model told it; and it was heard again without it, from more of the song
    double beat, period;             // the position of a bar's first beat, and the frames from beat to beat
    float notes[12];
} sg_song;
static CFAbsoluteTime sg_moved;
// What notes its music and its voice have, over all of it that was heard, whatever was sought in it.
static SGSingTones sg_music, sg_voice;
static SGSingSheet *sg_sheet;        // and what each of its parts is like
static NSString *sg_tonesOf;
static double sg_shifted;            // what the loop under it was shifted by, and when that was looked at again
static CFAbsoluteTime sg_shiftedAt;
static BOOL sg_rekeys;               // the key asked for is another one now
static NSInteger sg_keySet;          // the settings as they were last taken up
static NSInteger sg_recipeSet;
static unsigned sg_partsSet;
static SGSingLoop *sg_loop;          // the one that plays, or is to
static NSMutableArray<SGSingLoop *> *sg_loops;
static SGSingStemPhase sg_now;       // sg_phase, here
static unsigned sg_leaves;           // the generation the tail was of
static double sg_loudOf;             // of the tail's instruments
static float sg_tailNotes[12];
static BOOL sg_hand;                 // sg_byHand, here
static SGSingLeave sg_how;           // what asked for the way to the next song
static BOOL sg_sought;                // since the last look at the time
static BOOL sg_asked;                // the next song was asked for already, for this one's mark
// Spotify's clock against the engine's: seconds into the song at a position are position / rate + offset, in this generation.
static struct { BOOL known; unsigned generation; double offset, duration; } sg_clock;
static struct { BOOL known; unsigned generation; double beat, period, rate; } sg_pulse;   // sg_song's, for main; under sg_barLock
static double sg_begins;             // where the song's stretch begins, in seconds of the song
static double sg_joined;             // how far the tail was as the new song came in
// The tail's place in its song, for the bar: seconds into its stretch it begins at and lasts, the mark and the end.
static struct { double from, lasts, mark, to; } sg_tail;
static os_unfair_lock sg_barLock = OS_UNFAIR_LOCK_INIT;
static SGSingStemBar sg_bar;
// How its `at` goes on between two ticks, which a beat being heard holds up for seconds: by how far the loop is, or by what has played.
static struct { BOOL loop, late, goes; unsigned generation; double from, lasts, rate, since, mark, to, shownSince; } sg_barRuns;   // and the mark and the end really gone by
// What the bar shows of a stretch, from its beginning on: where the mark and the end are moves by a bar or two as the beat is heard
// better, and nobody is to see that. The place in it is stretched to fit (onBar), so it is at the mark as the next song comes in.
static struct { BOOL known; NSInteger how; double begins, duration, mark, to, more, since, shownSince, wasMark, wasTo, wasShown; } sg_shown;   // `more`: what the stretch is longer by, for enough to be ahead at its mark
static atomic_bool sg_two, sg_may;   // two songs, or the way to the second; and SGSingMashupMayHold
// The music of another song under this one's voice.
// By URI, NSNull for a song without one; under itself.
static NSMutableDictionary<NSString *, id> *clips(void) {
    static NSMutableDictionary *all;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ all = [NSMutableDictionary dictionary]; });
    return all;
}
static NSArray<NSString *> *sg_likely;                  // main's
static BOOL sg_fetches;                                 // main's
static NSString *sg_waitsFor;                           // main's: the song a mashup was asked for with
static BOOL sg_frugal;                                  // main's: memory ran low, so only the next song's is kept, until the stem mode ends
static NSString *sg_under;                              // asked for, here; nil for none
static NSString *sg_likeliest;                          // here
static SGSingLoop *sg_underLoop;                        // made for the tempo of the song that plays, of sg_underOf
static NSString *sg_underOf;
static double sg_underPeriod;
// The way over by itself (or by a finger that holds next) with the next song's music in hand, its clip's: from the mark on that comes in
// under this song's voice a part at a time, at this song's tempo and in its key, and the next song itself where this one ends.
static atomic_bool sg_rush;                             // asked for now, rather than at the mark
static BOOL sg_auto;                                    // under way, with this song still Spotify's
static BOOL sg_blend;                                   // the tail is of the two already
static double sg_fromRest, sg_autoEnd;                  // positions: where its melody comes in, and the end
// The whole of it made in advance (SGSingBed.h) out of sg_underLoop, so many bars long, and by what plan.
static SGSingLoop *sg_bed;
static SGSingBedPlan sg_bedPlan;
static int sg_bedBars;
static BOOL sg_bedMaking, sg_underMaking;
static double sg_bedEntry;                              // the bed's first beat, in its frames
static unsigned sg_turned, sg_layered, sg_emptied;      // the parts of it that had their turn, a bit each: taken over, lain over, and left
// This song's voice from where the tempo goes on, taken along with it: from 0.05 s before there, both channels, `sg_rideFrames` each.
static NSMutableData *sg_ride;
static uint64_t sg_rideFrames;
static NSMutableData *sg_rideKept;                      // and the parts this song keeps to the end, together
static SGSingLoop *sg_rideOf;                           // the bed it goes with
static BOOL sg_rides;                                   // and it is in the tail
static int sg_paced;                                    // of a way over: 1 on its way to the next song's tempo, 2 with the bed itself going there
static double sg_opens;                                 // where the song that plays is being sought to by itself, its stretch to begin there; 0 for not
static BOOL sg_opened;                                  // and it was asked for
static CFAbsoluteTime sg_opensBy;                       // until when that, or what comes of it, is waited for
static NSString *sg_goesTo;                             // the song the way over is to
static double sg_overAt;                                // where the mashup by hand began, a position
static double sg_aim;                                   // the bar the way over out of it is to begin at, 0 before one is picked
static BOOL sg_late;                                    // past the mark with the way over still to begin: the bar waits there
// What is known of songs before they are heard, by URI (SGSingStart.h); and where the one that is coming is come into: sought there once
// Spotify has it.
static NSMutableDictionary<NSString *, SGSingOutline *> *sg_outlines;
// The length the way over was made for, which that keeps once it began; until then another choice is taken up at once. -1 for not taken up yet.
static NSInteger sg_howKept = -1;
static double sg_stays;                                 // seconds this song's stretch is longer by, as it was told to stay at its mark
static BOOL sg_staysOn;                                 // and with no stretch to be longer, to its end
// The bars this song's stretch has, and what they were told from: told again only where that is another by now, and no more once the way
// over is made. `held`, the beat was told otherwise since, and the bars with it: they stay, as the mark would move again.
static struct { BOOL known, held, song, clip, outline; NSInteger how; int looks; double period, madeAt; SGSingWindow window, made; } sg_window;
static NSString *sg_windowFor;
static double sg_startAt, sg_leads;                     // and how much sooner than there, a bar for its voice, 0 for none
static CFAbsoluteTime sg_soughtAt;
// The lines of the song that plays, from where to where each is sung, in seconds of it: a way over ends between two.
static NSArray<NSNumber *> *sg_lines;
static NSString *sg_linesOf;
static unsigned sg_soughtFrom;
static BOOL sg_cut;                                     // the way over is a cut, with no beat shared
static unsigned sg_solo;             // the parts heard alone, 0 for all
// By hand, main's: how loud each part is, how far the fader between two songs is, and how fast all of it goes.
static float sg_volumes[kSGSingMashParts] = {1, 1, 1, 1};
static double sg_fader, sg_speed = 1;
static atomic_bool sg_faded;         // the fader is off its middle: a mashup in a hand is not gone over out of
static const double kByHand = 0.35;    // seconds a part given by hand takes
static unsigned sg_mask;             // the parts asked for, here
static int sg_kept_mix = -1;         // the mix kept for these two, -1 for none
// How the parts go over by themselves: from how far of the way on each does, and over how much of it. Bars are told apart from those by
// being 1 and more: that many before the end, and that many long.
typedef struct { double from[kSGSingMashParts], over[kSGSingMashParts]; } Way;
// In SGSingMixPart's order, the vocals, the drums, the bass, the rest: as in a way over made in advance, the drums, the bass, the melody, and
// the voice at the end.
static const Way kWay = {{2, 0, 0.25, 0.5}, {2, 0.06, 0.004, 0.2}};
static const float kHeadroom = 0.08f;
// How loud the next song may come in for the one before to be followed by one as loud; and its voice: in the bar before its first one up to a
// third of itself, and up from there over some bars, as this one's leaves a bar before that.
static const float kLeastEnters = 0.3f, kMostEnters = 1.3f, kSings = 0.34f;
static const int kLoudOver = 8;      // bars it takes from there to be as loud as it is
static unsigned sg_rests;            // parts of neither song for now, a bit each: taken up with sg_mask
static Way sg_way;
static double sg_joins;              // where in the tail the new song was to come in
static BOOL sg_hurry;                // the rest of the way at the next bar
static NSString *sg_uri, *sg_leftUri;   // the song that plays and the one the loop is of, here

static NSInteger setting(NSString *key) { return SGInt(key, 0); }

// The beats a change by hand waits for.
static double gridBeats(void) {
    static const double kGrid[] = {4, 1, 0, 0.5, 0.25};
    NSInteger how = SGInt(SGKeyStemSwap, 1);
    return SGEnabled(SGKeyStemSnap) ? kGrid[how < 0 || how > 4 ? 1 : how] : 0;
}

static double loudness(const float *values, uint64_t count) {
    double sum = 0;
    for (uint64_t i = 0; i < count; i++) sum += values[i] * values[i];
    return count ? sqrt(sum / count) : 0;
}

static double sg_leastShare = 1;   // main thread: the least of what is heard that was the old song's, on this way over

static void tell(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGSingMashupDidChangeNotification object:nil];
}

static void onMain(void (^does)(void)) {
    NSUInteger run = sg_running;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (run == sg_run && sg_state != SGSingMashupOff) does();
    });
}

// The parts of what is heard that are the next song's, or under it, the other song's.
static unsigned nextParts(void) {
    const unsigned all = (1u << kSGSingMashParts) - 1;
    if (sg_now == SGSingStemOver) return sg_auto ? sg_turned & sg_mask : sg_mask;
    if (sg_now == SGSingStemCrossing) return sg_blend ? sg_turned : 0;
    return sg_now == SGSingStemMixed ? all & ~sg_mask : 0;
}

static unsigned lying(void) { return (sg_now == SGSingStemOver && sg_auto) || (sg_now == SGSingStemCrossing && sg_blend) ? sg_layered : 0; }
static unsigned emptied(void) { return (sg_now == SGSingStemOver && sg_auto) || (sg_now == SGSingStemCrossing && sg_blend) ? sg_emptied : 0; }

static void say(double progress, BOOL failed) {
    static double said = -1;
    static BOOL saidFailed;
    SGSingStemPhase phase = sg_now;
    static SGSingStemPhase saidPhase = -1;
    static NSUInteger saidRun;
    unsigned mask = sg_mask, next = nextParts(), lies = lying(), gone = emptied();
    NSString *going = sg_goesTo;
    static unsigned saidMask, saidNext, saidLies, saidGone;
    if (saidRun == sg_running && fabs(progress - said) < 0.02 && (progress < 1 || said >= 1) && failed == saidFailed && phase == saidPhase && mask == saidMask && next == saidNext && lies == saidLies && gone == saidGone) return;
    said = progress, saidFailed = failed, saidPhase = phase, saidRun = sg_running, saidMask = mask, saidNext = next, saidLies = lies, saidGone = gone;
    onMain(^{
        sg_state = progress >= 1 || phase != SGSingStemAlone ? SGSingMashupOn : SGSingMashupGathering;
        sg_phase = phase;
        if (phase == SGSingStemAlone) sg_leastShare = 1;
        sg_progress = progress;
        sg_failed = failed;
        sg_parts = mask;
        sg_next = next;
        sg_lies = lies, sg_gone = gone;
        sg_going = going;
        if (phase == SGSingStemAlone) sg_base = nil;
        if (phase != SGSingStemOver || !sg_byHand) sg_fader = 0, atomic_store(&sg_faded, false);
        tell();
    });
}

#pragma mark - what is kept of the songs

static NSMutableDictionary<NSString *, NSDictionary *> *sg_facts;   // under itself

static NSURL *factsFile(void) {
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [support URLByAppendingPathComponent:@"Vitrine/Sing/songs-2.plist"];
}

static NSMutableDictionary<NSString *, NSDictionary *> *facts(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *read = [NSDictionary dictionaryWithContentsOfURL:factsFile()];
        sg_facts = [read isKindOfClass:NSDictionary.class] ? [read mutableCopy] : [NSMutableDictionary dictionary];
    });
    return sg_facts;
}

SGSingSongFacts SGSingFactsOf(NSString *uri) {
    if (!uri) return (SGSingSongFacts){0, -1};
    NSDictionary *known;
    @synchronized (facts()) {
        known = facts()[uri];
    }
    NSNumber *bpm = known[@"bpm"], *key = known[@"key"];
    if (![bpm isKindOfClass:NSNumber.class] || ![key isKindOfClass:NSNumber.class]) return (SGSingSongFacts){0, -1};
    return (SGSingSongFacts){bpm.doubleValue, key.intValue};
}

// Who says so, the surer the higher: one says nothing against a surer one.
typedef enum { ToldBySpotify, HeardInClip, HeardInSong, ModeledInClip, ModeledInSong } Says;

static Says saysOf(NSString *uri) {
    @synchronized (facts()) {
        NSNumber *by = uri ? facts()[uri][@"by"] : nil;
        return [by isKindOfClass:NSNumber.class] ? (Says)by.intValue : ToldBySpotify;
    }
}

static void keepFactsOf(NSString *uri, double bpm, int key, Says by) {
    if (!uri || bpm <= 0) return;
    const BOOL heard = by == HeardInSong || by == ModeledInSong;
    NSDictionary *now = @{@"bpm": @(round(10 * bpm) / 10), @"key": @(key), @"by": @(by)};
    NSDictionary *all;
    @synchronized (facts()) {
        if ((facts()[uri] && (by < saysOf(uri) || by == ToldBySpotify)) || [facts()[uri] isEqualToDictionary:now]) return;
        if (facts().count >= kSongsKept) [facts() removeObjectForKey:facts().allKeys.firstObject];
        facts()[uri] = now;
        all = [facts() copy];
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [NSFileManager.defaultManager createDirectoryAtURL:factsFile().URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        [all writeToURL:factsFile() error:nil];
    });
    if (heard) onMain(^{ tell(); });
}

// A song is counted as it is felt: a trap at 145 beats a minute, whose snare falls on the third of four, at 72.
static const double kFeltFast = 130;
static BOOL feltAtHalf(void);
static BOOL snareOnThree(const float hits[32]);

static void keepFacts(void) {
    const double bpm = 60 * sg_rate / sg_song.period;
    keepFactsOf(sg_uri, bpm > kFeltFast && feltAtHalf() ? bpm / 2 : bpm, SGSingKeyOf(sg_song.notes), sg_song.modeled ? ModeledInSong : HeardInSong);
}
static void keepTold(NSString *uri, double bpm, int key) { keepFactsOf(uri, bpm, key, ToldBySpotify); }

NSString *SGSingKeyText(int key) {
    return key < 0 ? nil : [NSString stringWithFormat:@"%d%@", SGSingCamelot(key), key < 12 ? @"B" : @"A"];
}

BOOL SGSingFactsAgree(SGSingSongFacts one, SGSingSongFacts other) {
    if (one.bpm <= 0 || other.bpm <= 0) return NO;
    double folded = SGSingFoldPeriod(other.bpm, one.bpm);
    return fabs(folded / one.bpm - 1) < 0.08 && SGSingKeysAgree(one.key, other.key);
}

static NSString *const kPairs = @"spotifyglass.sing.stem.pairs";

static NSString *pairOf(NSString *one, NSString *other) {
    return one && other ? [NSString stringWithFormat:@"%@|%@", one, other] : nil;
}

static int keptMix(NSString *pair) {
    NSNumber *mix = pair ? [NSUserDefaults.standardUserDefaults dictionaryForKey:kPairs][pair] : nil;
    return [mix isKindOfClass:NSNumber.class] ? mix.intValue & 0xF : -1;
}

static void keepMix(NSString *pair, unsigned mix) {
    if (!pair || keptMix(pair) == (int)mix) return;
    NSMutableDictionary *pairs = [[NSUserDefaults.standardUserDefaults dictionaryForKey:kPairs] mutableCopy] ?: [NSMutableDictionary dictionary];
    if (pairs.count >= kPairsKept) [pairs removeObjectForKey:pairs.allKeys.firstObject];
    pairs[pair] = @(mix);
    [NSUserDefaults.standardUserDefaults setObject:pairs forKey:kPairs];
}

#pragma mark - the loops

static SGSingClip *clipOf(NSString *uri);

static BOOL has(int part) {
    return sg_apart || part == kSGSingMashVocals || part == kSGSingMashRest;
}

// Any thread; `apart` as has() has it.
static SGSingLoop *roomFor(uint64_t frames, BOOL apart) {
    SGSingLoop *loop = [SGSingLoop new];
    for (int p = 0; p < kSGSingMashParts; p++) {
        for (int c = 0; c < 2 && (apart || p == kSGSingMashVocals || p == kSGSingMashRest); c++) {
            if (!(loop->base.loop[p][c] = malloc((size_t)frames * sizeof(int16_t)))) return nil;
        }
    }
    loop->base.frames = frames;
    loop->base.gain = 1;
    return loop;
}

// Kept until the engine has let go of it (sweep).
static void keep(SGSingLoop *loop) {
    if (!loop) return;
    if (!sg_loops) sg_loops = [NSMutableArray array];
    loop.unusedSince = 0;
    if (![sg_loops containsObject:loop]) [sg_loops addObject:loop];
}

static SGSingLoop *newLoop(uint64_t frames) {
    SGSingLoop *loop = roomFor(frames, sg_apart);
    keep(loop);
    return loop;
}

static void sweep(void) {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    for (SGSingLoop *loop in sg_loops.copy) {
        if (loop == sg_loop || SGSingEngineUsesBase(sg_engine, &loop->base)) loop.unusedSince = 0;
        else if (!loop.unusedSince) loop.unusedSince = now;
        else if (now - loop.unusedSince > 1) [sg_loops removeObject:loop];
    }
}

static int16_t packed(float value) {
    return (int16_t)(fmaxf(-1.99f, fminf(value, 1.99f)) * kSGSingLoopScale);
}

#pragma mark - the song

static float evenTrim(void);

static void begin(unsigned generation, uint64_t from) {
    memset(&sg_song, 0, sizeof sg_song);
    sg_song.generation = generation;
    sg_song.begun = YES;
    sg_song.start = sg_song.from = sg_song.keptTo = sg_song.settled = from;
}

// What the engine has separated since, into the two monos.
static void take(SGSingEnginePlace at) {
    static float room[8][8192];
    uint64_t most = (uint64_t)(kHeardMost * sg_rate);
    if (sg_tonesOf != sg_uri && ![sg_tonesOf isEqualToString:sg_uri]) {
        sg_tonesOf = sg_uri;
        memset(&sg_music, 0, sizeof sg_music);
        memset(&sg_voice, 0, sizeof sg_voice);
        if (sg_sheet) memset(sg_sheet, 0, sizeof *sg_sheet);
    }
    while (at.ready > sg_song.keptTo) {
        uint64_t count = MIN(at.ready - sg_song.keptTo, 8192);
        float *song[2] = {room[0], room[1]}, *parts[3][2] = {{room[2], room[3]}, {room[4], room[5]}, {room[6], room[7]}};
        if (!SGSingEngineCopy(sg_engine, sg_song.generation, sg_song.keptTo, count, song, parts, sg_apart ? 3 : 1)) {
            // Behind the rings: it goes on from what plays.
            SGSingEnginePlace now = SGSingEngineWhere(sg_engine);
            if (now.generation != sg_song.generation) return;
            uint64_t start = sg_song.start;
            BOOL known = sg_song.known;
            const BOOL modeled = sg_song.modeled;
            double beat = sg_song.beat, period = sg_song.period;
            begin(now.generation, MAX(now.base, now.played));
            sg_song.modeled = modeled;
            sg_song.start = start;
            sg_song.known = known, sg_song.beat = beat, sg_song.period = period;
            return;
        }
        if (sg_song.heard + count > most) {
            // The oldest goes, a second at a time.
            uint64_t gone = MIN(sg_song.heard, (uint64_t)sg_rate);
            memmove(sg_whole, sg_whole + gone, (sg_song.heard - gone) * sizeof(float));
            memmove(sg_rest, sg_rest + gone, (sg_song.heard - gone) * sizeof(float));
            sg_song.from += gone;
            sg_song.heard -= gone;
        }
        for (uint64_t i = 0; i < count; i++) {
            sg_whole[sg_song.heard + i] = (song[0][i] + song[1][i]) / 2;
            sg_rest[sg_song.heard + i] = (song[0][i] - parts[0][0][i] + song[1][i] - parts[0][1][i]) / 2;
        }
        // Its notes, those of the music without the drums, which have none.
        static float mono[3][8192];
        float *voice = room[2], *music = room[4];
        for (uint64_t i = 0; i < count; i++) {
            voice[i] = (parts[0][0][i] + parts[0][1][i]) / 2;
            mono[0][i] = sg_apart ? (room[4][i] + room[5][i]) / 2 : 0;
            mono[1][i] = sg_apart ? (room[6][i] + room[7][i]) / 2 : 0;
            music[i] = sg_rest[sg_song.heard + i] - mono[0][i];
            mono[2][i] = music[i] - mono[1][i];
        }
        if (sg_sheet && sg_apart) SGSingSheetAdd(sg_sheet, (const float *const[]){voice, mono[0], mono[1], mono[2]}, sg_song.keptTo, count, sg_rate);
        SGSingTonesAdd(&sg_voice, voice, count, sg_rate);
        SGSingTonesAdd(&sg_music, music, count, sg_rate);
        sg_song.heard += count;
        sg_song.total += count;
        sg_song.keptTo += count;
        sg_moved = CFAbsoluteTimeGetCurrent();
    }
}

static void takeUpPulse(SGSingPulse pulse, uint64_t from, BOOL model, double heard, CFAbsoluteTime began) {
    // A song whose tempo was known stays at it when only the count is another, half or double.
    BOOL news = !sg_song.known || fabs(log2(pulse.period / sg_song.period)) > 0.01;
    sg_song.known = YES;
    sg_song.modeled = model;
    sg_song.beat = (double)from + pulse.beat;
    sg_song.period = pulse.period;
    sg_song.settled = sg_song.keptTo;
    if (sg_now == SGSingStemAlone && !sg_auto) SGSingEngineSetTrim(sg_engine, evenTrim(), 1.5);
    SGSingTonesNotes(sg_music.heard < 3 ? &sg_voice : &sg_music, sg_song.notes);
    if (news) SGLog(@"stems: %.1f beats a minute, %@, told %@ from %.1f s in %.0f ms; it is played at %+.1f dB, as loud as the others", 60 * sg_rate / pulse.period, SGSingKeyText(SGSingKeyOf(sg_song.notes)),
                    model ? @"by the model" : @"without the model", heard / sg_rate, (CFAbsoluteTimeGetCurrent() - began) * 1000, 20 * log10(evenTrim()));
    keepFacts();
}

// The beat in all that is heard, at once and without the model, about `near` frames apart where that is known (0). NO where there is none to hear.
static BOOL hearQuick(double near) {
    SGSingPulse pulse;
    CFAbsoluteTime began = CFAbsoluteTimeGetCurrent();
    if (!SGSingHearPulse(sg_rest, sg_song.heard, sg_rate, near, &pulse)) return NO;
    SGSingSharpenPulse(sg_rest, sg_song.heard, sg_rate, &pulse);
    takeUpPulse(pulse, sg_song.from, NO, sg_song.heard, began);
    return YES;
}

// The beat of this song as it was told before by the model, in it or in its clip: 0 where it was not.
static double knownPeriod(void) {
    const double bpm = saysOf(sg_uri) >= ModeledInClip ? SGSingFactsOf(sg_uri).bpm : 0;
    return bpm > 0 ? 60 * sg_rate / bpm : 0;
}

// A song with none to hear, a voice and a piano: what comes in under it has one of its own, the next song's where that is known.
static void keepNoBeat(void) {
    SGSingClip *clip = clipOf(sg_likeliest);
    sg_song.known = YES;
    sg_song.beat = (double)sg_song.from;
    sg_song.period = clip.heard ? clip->pulse.period * sg_rate / kSGSingRate : sg_rate / 2;
    sg_song.settled = sg_song.keptTo;
    SGSingTonesNotes(sg_music.heard < 3 ? &sg_voice : &sg_music, sg_song.notes);
    SGLog(@"stems: no beat to hear in this song, so it is counted at %.1f a minute", 60 * sg_rate / sg_song.period);
}

// By the model, which takes an iPhone seconds: away from this queue, whose ticks nothing may hold up, and taken up if the song is
// still alone by then.
static void hearByModel(void) {
    static atomic_bool busy;
    if (atomic_exchange(&busy, true)) return;
    uint64_t frames = sg_song.heard, from = sg_song.from, start = sg_song.start;
    double rate = sg_rate;
    unsigned generation = sg_song.generation;
    float *whole = malloc((size_t)frames * sizeof(float)), *rest = malloc((size_t)frames * sizeof(float));
    if (!whole || !rest) {
        free(whole);
        free(rest);
        atomic_store(&busy, false);
        return;
    }
    memcpy(whole, sg_whole, (size_t)frames * sizeof(float));
    memcpy(rest, sg_rest, (size_t)frames * sizeof(float));
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        CFAbsoluteTime began = CFAbsoluteTimeGetCurrent();
        SGSingPulse pulse;
        BOOL told = SGSingBeatModelHear(whole, frames, rate, &pulse);
        if (told) SGSingSharpenPulse(rest, frames, rate, &pulse);
        free(whole);
        free(rest);
        atomic_store(&busy, false);
        if (!told) return;
        dispatch_async(sg_queue, ^{
            if (sg_engine && sg_now == SGSingStemAlone && sg_song.begun && sg_song.generation == generation && sg_song.start == start) takeUpPulse(pulse, from, YES, frames, began);
        });
    });
}

// The beat known, put on the last seconds' attacks: a song played by hand drifts. The loop under it slides along.
static void settle(void) {
    uint64_t over = MIN(sg_song.heard, (uint64_t)(kSettledOver * sg_rate)), skip = sg_song.heard - over;
    double from = (double)(sg_song.from + skip), bar = 4 * sg_song.period;
    SGSingPulse pulse = {.period = sg_song.period, .beat = sg_song.beat - from};
    pulse.beat -= floor(pulse.beat / bar) * bar;
    SGSingSharpenPulse(sg_rest + skip, over, sg_rate, &pulse);
    double beat = from + pulse.beat, off = beat - sg_song.beat;
    off -= round(off / sg_song.period) * sg_song.period;
    // Half of the way, so one bar with a fill in it does not pull it off.
    double bars = floor((from - sg_song.beat) / bar);
    sg_song.beat += bars * bar + off / 2;
    sg_song.period += (pulse.period - sg_song.period) / 4;
    sg_song.settled = sg_song.keptTo;
    if (sg_now == SGSingStemAlone && !sg_auto) SGSingEngineSetTrim(sg_engine, evenTrim(), 0.6);
}

static void slideLoop(void) {
    if ((sg_now != SGSingStemMixed && sg_now != SGSingStemOver) || !sg_loop || sg_cut) return;
    SGSingLoop *next = [SGSingLoop new];
    next.owner = sg_loop.owner ?: sg_loop;
    next->base = sg_loop->base;
    // The same beat of the loop as before, counted from the place just heard.
    double away = round((sg_song.beat - next->base.beat) / next->base.period);
    next->base.beat = sg_song.beat - (next->base.baked ? away : fmod(away, next->base.beats)) * sg_song.period;
    next->base.period = sg_song.period;
    [sg_loops addObject:next];
    sg_loop = next;
    SGSingEngineSetBase(sg_engine, &next->base);
}

#pragma mark - going over

static const unsigned kV = 1 << kSGSingMashVocals, kD = 1 << kSGSingMashDrums, kB = 1 << kSGSingMashBass, kR = 1 << kSGSingMashRest;

static void setMask(unsigned mask, double snap) {
    sg_mask = mask;
    SGSingEngineSetMashSnap(sg_engine, snap);
    SGSingEngineSetMashParts(sg_engine, mask | sg_rests << kSGSingMashRests);
}

// Bars from where the new song comes in to the old one's end.
static double barsShared(void) {
    return sg_loop ? fmax(1, (1 - sg_joins) * sg_loop->base.beats / 4) : 1;
}

static double startOf(int part) {
    double from = sg_way.from[part];
    return from >= 1 ? 1 - (from + 0.4) / fmax(from + 0.4, barsShared()) : from;
}

static void fadeAll(double seconds) {
    for (int p = 0; p < kSGSingMashParts; p++) SGSingEngineSetMashFade(sg_engine, p, seconds);
}

// The seconds each part takes, and the parts that are the old song's as the new one comes in.
static unsigned openWay(void) {
    double bars = barsShared(), bar = 4 * sg_loop->base.period / sg_rate;
    unsigned mask = 0;
    for (int p = 0; p < kSGSingMashParts; p++) {
        double over = sg_way.over[p];
        SGSingEngineSetMashFade(sg_engine, p, fmax(0.02, (over >= 1 ? fmin(over, bars / 2) - 0.1 : over * bars) * bar));
        if (startOf(p) > 0.001) mask |= 1u << p;
    }
    return mask;
}

void SGSingMashupLines(NSString *uri, NSArray<NSNumber *> *bounds) {
    if (sg_state == SGSingMashupOff || !sg_queue) return;
    dispatch_async(sg_queue, ^{ sg_lines = bounds, sg_linesOf = uri; });
}

static BOOL quiet(void) {
    for (int p = 0; p < kSGSingMashParts; p++) if (sg_volumes[p] != 1) return YES;
    return NO;
}
BOOL SGSingMashupHolds(void) { return atomic_load(&sg_two) || sg_off || sg_solo || quiet(); }
void SGSingMashupMayHold(BOOL may) { atomic_store(&sg_may, may); }

static void tellHold(SGSingEngine *engine) {
    if (engine) SGSingEngineSetHold(engine, SGSingMashupHolds() && atomic_load(&sg_may));
}

static void fadeAll(double seconds);
// Every song is heard about as loud as every other, and as two of them together: most are mastered to the very top of full scale, where one
// alone was twice as loud as the way over to it, and the limiter after all this (SGSingGlide.m) worked without a rest, which is heard as a
// crackle. As SGSingLoudness has it, what comes to some 13 LUFS under full scale; a quiet song is turned up by 3 dB at the most.
static const double kEven = 0.20;

static float evenTrim(void) {
    static NSString *of;
    static double most;
    if (of != sg_uri && ![of isEqualToString:sg_uri]) of = sg_uri, most = clipOf(sg_uri).loud;
    // By the loudest there was of it: a quiet verse is not turned up, nor what follows it down.
    if (sg_song.heard > 3 * sg_rate) most = fmax(most, SGSingLoudness(sg_whole, sg_song.heard, sg_rate));
    return most > 0 ? (float)fmax(0.3, fmin(kEven / most, 1.4)) : 1;
}

static void setPaceIn(double to, double seconds);

static void alone(void) {
    // With the old song over, what is still down for it would be silence: the new one is whole at once.
    if (sg_engine && sg_now == SGSingStemMixed && SGSingEngineLoopOver(sg_engine)) fadeAll(0.03);
    sg_now = SGSingStemAlone;
    atomic_store(&sg_two, false);
    tellHold(sg_engine);
    sg_under = nil;
    sg_cut = sg_auto = sg_blend = sg_rides = NO;
    sg_bed = nil;
    sg_ride = nil;
    sg_rideOf = nil;
    sg_rideKept = nil;
    sg_turned = sg_layered = sg_emptied = 0;
    sg_startAt = sg_leads = 0;
    sg_goesTo = nil;
    sg_aim = 0;
    sg_late = NO;
    setPaceIn(1, 3);
    SGSingEngineSetFader(sg_engine, 0);
    SGSingEngineKeepTail(sg_engine, false);
    sg_hand = sg_hurry = NO;
    sg_kept_mix = -1;
    sg_rests = 0;
    setMask(0, 0);
    SGSingEngineSetMashOff(sg_engine, 0);
    SGSingEngineSetMashSolo(sg_engine, -1);
    sg_asked = NO;
    sg_loop = nil;
    SGSingEngineSetBase(sg_engine, NULL);
    onMain(^{ for (int p = 0; p < kSGSingMashParts; p++) sg_will[p] = -1; });
}

// Seconds into the song that plays at a position of the engine's, and back.
static double secondsAt(double position) { return position / sg_rate + sg_clock.offset; }
static double positionAt(double seconds) { return (seconds - sg_clock.offset) * sg_rate; }

typedef struct { BOOL marks; double mark, end, last; } Plan;   // positions; `last`, the last of the song that may be used

enum { kNoMix = 3 };
static NSInteger kindOfMix(void) {
    // While the model is on its way (a minute after each install) there are no parts to go over with, and no mark to go by unused.
    if (!atomic_load(&sg_may) && sg_now == SGSingStemAlone && !sg_auto) return kNoMix;
    if (sg_staysOn && sg_now == SGSingStemAlone && !sg_auto) return kNoMix;
    NSInteger how = setting(SGKeyStemCross);
    if (how < 0 || how > 3) how = 0;
    // Two songs that go together end as they began; until then another choice has its mark at once.
    if (sg_howKept < 0 || (!sg_auto && (sg_now == SGSingStemAlone || sg_now == SGSingStemOver))) sg_howKept = how;
    return sg_howKept;
}

// Whether a song has a stretch of its own, rather than being played to its end.
static BOOL stretched(NSInteger how) { return how == 0 || how == 1; }

// A place in a stretch with its mark and its end at `mark` and `to`, in one that has them at `shownMark` and `shownTo`; -1 for no mark.
// `since` and `shownSince`, how far it was and what was shown as the mark was heard to be elsewhere: from there it goes on to the mark's new place,
// a little faster or slower, and never jumps, nor goes back.
static double onBar(double at, double since, double mark, double to, double shownSince, double shownMark, double shownTo) {
    if (since > 0 && at <= since) return at * shownSince / since;
    double shown;
    if (mark > 0 && shownMark > 0) {
        if (at <= mark) shown = shownSince + (at - since) * (shownMark - shownSince) / fmax(mark - since, 0.1);
        else shown = shownMark + (at - mark) * (shownTo - shownMark) / fmax(to - mark, 0.1);
    } else {
        shown = to > 0 ? shownSince + (at - since) * (shownTo - shownSince) / fmax(to - since, 0.1) : at;
    }
    return fmax(shown, shownSince);
}

static SGSingClip *clipOf(NSString *uri);
static NSString *nextOne(void) { return sg_goesTo ?: sg_under ?: sg_likeliest; }

static SGSingPair pairNow(void) {
    NSString *next = nextOne();
    SGSingClip *clip = clipOf(next);
    SGSingSongFacts mine = SGSingFactsOf(sg_uri), other = SGSingFactsOf(next);
    SGSingPair pair = {mine.key, other.key, mine.bpm, other.bpm, false};
    if (sg_song.known && sg_rate > 0) pair.key = SGSingKeyOf(sg_song.notes), pair.bpm = 60 * sg_rate / sg_song.period;
    if (clip.heard) {
        float notes[12];
        SGSingTonesNotes(&clip->tones, notes);
        pair.otherKey = SGSingKeyOf(notes), pair.otherBpm = 60 * kSGSingRate / clip->pulse.period;
        keepFactsOf(next, clip.half ? pair.otherBpm / 2 : pair.otherBpm, pair.otherKey, clip.modeled ? ModeledInClip : HeardInClip);
    }
    pair.half = pair.bpm > kFeltFast && feltAtHalf();
    return pair;
}

// The bars of this song's stretch: told again as more is known of the two songs, until the way over is made or near.
static SGSingWindow windowNow(NSInteger how) {
    NSString *next = nextOne();
    const BOOL clip = clipOf(next).heard, outline = sg_outlines[sg_uri ?: @""] != nil, another = next != sg_windowFor && ![next isEqualToString:sg_windowFor];
    const double told = sg_window.known && sg_song.known && sg_window.period > 0 ? sg_window.period / sg_song.period : 1;
    const BOOL same = sg_window.known && told < 1.2 && told > 0.83 && sg_window.how == how && !another && (sg_window.held || (sg_window.song == sg_song.known && sg_window.looks == sg_song.looks && sg_window.clip == clip && sg_window.outline == outline));
    const BOOL made = sg_window.known && sg_window.how == how && (sg_auto || sg_now != SGSingStemAlone || (!another && (sg_bed || sg_bedMaking)));
    if (sg_window.known && sg_window.how == how && !another && !same && !sg_auto && sg_now == SGSingStemAlone && sg_song.known && sg_window.period > 0) {
        // Told to go at half the beats, or twice, or in threes, since it was made: as long as it was in seconds, not in bars.
        const double times = told;
        if (times > 1.2 || times < 0.83) {
            // From the bars it was made with each time, for one that is told back to be what it was.
            SGSingWindow *window = &sg_window.window;
            const SGSingWindow *of = &sg_window.made;
            const double all = sg_window.madeAt > 0 ? sg_window.madeAt / sg_song.period : times;
            window->shared = MAX(2, (int)lround(of->shared * all)), window->alone = MAX(2, (int)lround(of->alone * all)), window->phrase = MAX(2, (int)lround(of->phrase * all));
            // In whole pairs of bars: a way over has quarters.
            window->shared = MAX(4, window->shared / 2 * 2);
            SGLog(@"stems: the beat is told %.2f times as fast now, so the two share %d bars", times, window->shared);
            sg_bed = nil;
            sg_window.held = YES;
        }
        if (made || sg_window.held) sg_window.period = sg_song.period;
        if (sg_window.held) return sg_window.window;
    }
    if (same || made) return sg_window.window;
    const SGSingPair pair = pairNow();
    const SGSingWindow was = sg_window.window, now = SGSingWindowOf((int)how, pair, kLeastWay + (stretched(how) && setting(SGKeyStemStart) == 0 ? fmin(240 / (pair.bpm > 0 ? pair.bpm : 120), kMostLead) : 0));
    const BOOL news = !sg_window.known || sg_window.song != sg_song.known || sg_window.outline != outline || was.shared != now.shared || was.alone != now.alone || was.phrase != now.phrase;
    sg_window.known = YES, sg_window.held = NO, sg_window.song = sg_song.known, sg_window.clip = clip, sg_window.outline = outline;
    sg_window.how = how, sg_window.looks = sg_song.looks, sg_window.window = now;
    sg_window.made = now;
    sg_window.period = sg_window.madeAt = sg_song.known ? sg_song.period : 0;
    sg_windowFor = next;
    if (news) {
        sg_shown.known = NO;
        if (sg_song.known) {
            SGLog(@"stems: %d bars of this song and %d of the two: %.0f beats a minute%s in %@, the next one %.0f in %@, %d hours apart, so %.1f times as long", now.alone, now.shared, pair.bpm, pair.half ? ", felt at half," : "", SGSingKeyText(pair.key) ?: @"-",
                  pair.otherBpm, SGSingKeyText(pair.otherKey) ?: @"-", SGSingHoursApart(pair.key, pair.otherKey), now.times);
        }
    }
    return now;
}

// The end of a phrase near a position: phrases are counted from where the song's beat drops, or from its first bar, and one that a part of the
// song ends with is worth a little more or less of it. -1 for none between the two bounds.
static double phraseNear(double near, double soonest, double last, double bar, int bars) {
    SGSingOutline *outline = sg_outlines[sg_uri ?: @""];
    const double drops = positionAt(outline.drop), begins = positionAt(0), phrase = bars * bar;
    const double first = sg_song.beat + (outline.drop > 0 ? round((drops - sg_song.beat) / bar) : ceil((begins - sg_song.beat) / bar - 0.05)) * bar;
    double best = -1, least = INFINITY;
    for (long k = lround(ceil((soonest - first) / phrase - 0.02)), to = lround(floor((last - first) / phrase + 0.02)); k <= to; k++) {
        const double at = first + (double)k * phrase;
        double cost = fabs(at - near) / bar;
        for (NSNumber *section in outline.sections) if (fabs(positionAt(section.doubleValue) - at) < 0.8 * bar) cost -= 0.75 * bars;
        if (cost < least) least = cost, best = at;
    }
    return best;
}

// Where the song that plays lets the next one in and is over, on its bars once they are known.
static Plan planNow(void) {
    NSInteger how = kindOfMix();
    const SGSingWindow window = windowNow(how);
    const BOOL parts = stretched(how);
    const double bpm = SGSingFactsOf(sg_uri).bpm, bar = 4 * (sg_song.known ? sg_song.period : 60 * sg_rate / (bpm > 0 ? bpm : 120));
    double last = positionAt(fmax(sg_clock.duration - kLeavesEnd, 0)), from = positionAt(sg_begins);
    double end = parts ? fmin(from + (window.alone + window.shared) * bar + sg_shown.more * sg_rate, last) : last;
    Plan plan = {how != kNoMix, end - window.shared * bar, end, last};
    if (!sg_song.known) return plan;
    if (sg_auto) {
        plan.marks = YES, plan.mark = sg_fromRest, plan.end = sg_autoEnd;
        return plan;
    }
    // It ends with a phrase, of the song or of what is left of it.
    // The song has most of its bars to itself before that, however near a phrase of it ends.
    const double soonest = from + (window.shared + (parts ? MAX(2, window.alone - 2) : 2)) * bar + sg_shown.more * sg_rate, phrase = phraseNear(end, soonest, last, bar, window.phrase);
    plan.end = phrase > 0 && (!parts || fabs(phrase - end) <= 1.01 * window.phrase * bar) ? phrase : sg_song.beat + floor((end - sg_song.beat) / bar + 0.3) * bar;
    plan.mark = plan.end - window.shared * bar;
    return plan;
}

// Where the next song is come into, in seconds of it: 0 but in a mix of songs' best parts, and where that is known.
static double startNext(void) {
    NSString *next = nextOne();
    return next && stretched(kindOfMix()) && setting(SGKeyStemStart) == 0 ? sg_outlines[next].start : 0;
}

// And a bar of that song before there, for its voice to be heard coming: 0 where there is none.
static double leadNext(void) {
    const double start = startNext(), bpm = sg_outlines[nextOne() ?: @""].bpm;
    SGSingClip *clip = clipOf(nextOne());
    double bar = bpm > 0 ? 240 / bpm : clip.heard ? 4 * clip->pulse.period / kSGSingRate : 0;
    if (bar > kMostLead) bar /= 2;
    return start - bar > 0.5 ? bar : 0;
}

// The seconds before the end of this song's stretch the next one is asked for.
static double readyIn(void) { return (kGetsReady + (startNext() > 0 ? kGetsSought + leadNext() : 0)) * fmax(1, SGSingEnginePace(sg_engine)); }

// Whether a mashup by hand is heard, whose song is the one to go over to.
static BOOL mashed(void) {
    return sg_now == SGSingStemOver && !sg_auto && sg_under && sg_underLoop && [sg_underOf isEqualToString:sg_under] && sg_loop && (sg_loop.owner ?: sg_loop) == sg_underLoop;
}

// Whether the next song's own music is there to go over with.
static BOOL blends(void) {
    if (sg_now == SGSingStemOver) return mashed();
    return sg_underLoop && sg_likeliest && [sg_underOf isEqualToString:sg_likeliest];
}

// Where the voice leaves: at the quietest fifth of a second from `from` to `latest`, the nearer the better, in frames of `voice`.
static uint64_t breathIn(const int16_t *voice, uint64_t from, uint64_t latest) {
    const uint64_t piece = (uint64_t)(0.02 * sg_rate), wide = 10;
    if (latest < from + (wide + 2) * piece) return latest;
    uint64_t count = (latest - from) / piece, best = latest;
    double least = INFINITY, sum = 0;
    double *loud = calloc((size_t)count, sizeof(double));
    for (uint64_t k = 0; loud && k < count; k++) {
        for (uint64_t i = from + k * piece; i < from + (k + 1) * piece; i++) loud[k] += voice[i] * (double)voice[i];
        sum += loud[k] - (k >= wide ? loud[k - wide] : 0);
        double far = (double)(count - 1 - k) / (double)count, cost = sqrt(fmax(sum, 0)) * (1 + 0.5 * far) + 2000 * far;
        if (k + 1 >= wide && cost < least) least = cost, best = from + (k + 1 - wide / 2) * piece;
    }
    free(loud);
    return best;
}

// The voice from `lo` to `hi` leaves at a breath from `heard` on, and its last beat goes into an echo on the half beats that dies away.
static void leaveOff(int16_t *const voice[2], uint64_t frames, uint64_t lo, uint64_t heard, uint64_t hi, double period) {
    const uint64_t bar = (uint64_t)(4 * period), fade = (uint64_t)(0.09 * sg_rate), leaves = breathIn(voice[0], MAX(heard, hi > bar ? hi - bar : 0), hi);
    if (leaves <= lo + fade || leaves > hi) return;
    const uint64_t thrown = MIN((uint64_t)period, leaves - lo), every = (uint64_t)(period / 2);
    float *sent = calloc((size_t)thrown + 1, sizeof(float));
    for (int c = 0; c < 2 && sent; c++) {
        float low = 0, lower = 0, by = (float)(1 - exp(-2 * M_PI * 3200 / sg_rate)), under = (float)(1 - exp(-2 * M_PI * 250 / sg_rate)), loud = 0.5f;
        for (uint64_t i = 0; i < thrown; i++) {
            float x = voice[c][leaves - thrown + i] * fminf(1, 3.0f * (float)i / (float)thrown);
            low += (x - low) * by;
            lower += (low - lower) * under;
            sent[i] = low - lower;
        }
        for (uint64_t i = leaves - fade; i < hi; i++) voice[c][i] = i < leaves ? (int16_t)(voice[c][i] * (float)(leaves - i) / (float)fade) : 0;
        for (int k = 1; k <= 7; k++, loud *= 0.58f) {
            for (uint64_t i = 0; i < thrown; i++) {
                uint64_t to = leaves - thrown + i + (uint64_t)k * every;
                if (to < leaves || to >= frames) continue;
                float end = fminf(1, (float)(thrown - i) / 400.0f);
                voice[c][to] = (int16_t)fmaxf(-32000, fminf(voice[c][to] + sent[i] * loud * end, 32000));
            }
        }
    }
    free(sent);
}

// The parts of a plan that this song keeps to the end.
static unsigned keptBy(const SGSingBedPlan *plan) {
    unsigned parts = 0;
    for (int p = kSGSingMashDrums; p < kSGSingMashParts; p++) if (!plan->on && SGSingBedStays(plan->does[p])) parts |= 1u << p;
    return parts;
}

// Some of this song's parts from one position to another over what is in `sound`, whose first frame is at the position `zero`.
static BOOL layParts(SGSingEnginePlace at, unsigned which, uint64_t from, uint64_t to, double zero, float loud, int16_t *const sound[2], uint64_t frames) {
    static float room[8][8192];
    float *song[2] = {room[0], room[1]}, *parts[3][2] = {{room[2], room[3]}, {room[4], room[5]}, {room[6], room[7]}};
    const float v = which & kV ? loud : 0, d = which & kD ? loud : 0, b = which & kB ? loud : 0, r = which & kR ? loud : 0;
    while (from < to) {
        const uint64_t count = MIN(to - from, 8192), into = (uint64_t)llround((double)from - zero);
        if (into + count > frames || !SGSingEngineCopy(sg_engine, at.generation, from, count, song, parts, sg_apart ? 3 : 1)) return NO;
        for (int c = 0; c < 2; c++) {
            for (uint64_t i = 0; i < count; i++) {
                const float voice = parts[0][c][i], hits = sg_apart ? parts[1][c][i] : 0, low = sg_apart ? parts[2][c][i] : 0;
                sound[c][into + i] = packed(sound[c][into + i] * (1.0f / kSGSingLoopScale) + v * voice + d * hits + b * low + r * (song[c][i] - voice - hits - low));
            }
        }
        from += count;
    }
    return YES;
}

// A ride (makeRide) in the place of what is in `sound` from `begins` + `lead` on, into which it goes over just before there.
static void layRide(NSData *ride, uint64_t rides, uint64_t begins, uint64_t lead, float loud, int16_t *const sound[2], uint64_t frames) {
    const uint64_t over = (uint64_t)(0.02 * sg_rate);
    for (int c = 0; c < 2; c++) {
        const float *from = (const float *)ride.bytes + (uint64_t)c * rides;
        for (uint64_t i = lead - over; i < rides && begins + i < frames; i++) {
            const float in = fminf(1, (float)(i - (lead - over)) / (float)over), was = i < lead ? sound[c][begins + i] * (1.0f / kSGSingLoopScale) : 0;
            sound[c][begins + i] = packed(was * (1 - in) + loud * from[i] * in);
        }
    }
}

// The rest of the two together: the bed that is heard already, and under its voices' place all that is left of this song, as far as that
// is separated: its drums, its bass and its melody to where they have their turn, and its voice to where that is over, through the glide where
// there was the time to take it along.
static SGSingLoop *restOfBoth(SGSingEnginePlace at, double *joins) {
    if (!sg_song.known || at.generation != sg_song.generation || !sg_clock.known || sg_clock.generation != at.generation) return nil;
    if (!sg_loop || !sg_loop->base.baked) return nil;
    const SGSingBase *bed = &sg_loop->base;
    const SGSingBedPlan plan = sg_bedPlan;
    const uint64_t frames = bed->frames;
    const double pace = (double)bed->frames / bed->beats / bed->period, now = (double)at.played;
    SGSingLoop *tail = [SGSingLoop new];
    tail.owner = sg_loop.owner ?: sg_loop;
    tail->base = *bed;
    tail.voice = [NSMutableData dataWithLength:2 * (size_t)frames * sizeof(int16_t)];
    if (!tail.voice) return nil;
    int16_t *const voice[2] = {tail.voice.mutableBytes, (int16_t *)tail.voice.mutableBytes + frames};
    // From here on frame for frame, as the voice goes: from the place the engine has it at now.
    tail->base.entry = bed->entry + (now - bed->beat) * (pace - 1);
    tail->base.beats = (double)frames / bed->period;
    const double zero = bed->beat - tail->base.entry;   // the position of its first frame
    uint64_t first = MAX(at.base, at.played - MIN(at.played, (uint64_t)(0.2 * sg_rate)));
    if ((double)first < zero) first = (uint64_t)ceil(zero);
    const double from0 = zero + bed->entry;             // and of its first beat
    const uint64_t spare = (uint64_t)(0.05 * sg_rate), ready = at.ready > spare ? at.ready - spare : 0, glides = (uint64_t)llround(bed->entry + SGSingBedPlace(&plan, plan.glide));
    const uint64_t goes = (uint64_t)fmax(0, zero + (double)glides);
    sg_rides = sg_ride && sg_rideOf == tail.owner && ready >= goes && first + spare < goes;
    static float room[8][8192];
    float *song[2] = {room[0], room[1]}, *parts[3][2] = {{room[2], room[3]}, {room[4], room[5]}, {room[6], room[7]}};
    uint64_t last = MIN(goes, ready);
    // What was made to go along with the tempo begins 0.05 s before that goes, over which the one goes over into the other.
    const uint64_t lead = (uint64_t)(0.05 * sg_rate), begins = glides > lead ? glides - lead : 0;
    const float trim = SGSingEngineTrim(sg_engine);
    const unsigned keeps = sg_apart ? keptBy(&plan) : 0;
    if (last > first + (uint64_t)(0.3 * sg_rate)) {
        if (!layParts(at, kV, first, last, zero, trim, voice, frames)) return nil;
        uint64_t ends = MIN((uint64_t)llround((double)last - zero), frames);
        if (sg_rides) {
            layRide(sg_ride, sg_rideFrames, begins, lead, trim, voice, frames);
            ends = MIN(begins + sg_rideFrames, frames);
        }
        // The last bar is for its echo, and for the next song's voice to be heard coming.
        ends = MIN(ends, (uint64_t)llround(bed->entry + SGSingBedPlace(&plan, plan.join - 4)) + (uint64_t)(0.05 * sg_rate));
        // A line that would be cut by the end is not begun, where that leaves no more than two bars without a voice.
        if (sg_lines.count && [sg_linesOf isEqualToString:sg_uri]) {
            const double end = SGSingBedBeat(&plan, (double)ends - bed->entry);
            for (NSUInteger k = 0; k + 1 < sg_lines.count; k += 2) {
                const double starts = (positionAt(sg_lines[k].doubleValue) - from0) / bed->period, stops = (positionAt(sg_lines[k + 1].doubleValue) - from0) / bed->period;
                if (starts < end - 0.3 && stops > end + 0.3 && starts > end - 8 && starts > 1) ends = MIN(ends, (uint64_t)llround(bed->entry + SGSingBedPlace(&plan, starts) - 0.03 * sg_rate));
            }
        }
        // It gives way over its last two bars, a little.
        const double ducks = fmax(0, (double)ends - 8 * bed->period);
        for (int c = 0; c < 2; c++) for (uint64_t i = (uint64_t)ducks; i < ends; i++) voice[c][i] = (int16_t)(voice[c][i] * (1 - 0.3f * (float)(((double)i - ducks) / ((double)ends - ducks))));
        leaveOff(voice, frames, (uint64_t)llround((double)first - zero), (uint64_t)llround(now - zero) + (uint64_t)(0.3 * sg_rate), ends, sg_rides ? plan.own * plan.rate / kSGSingRate : bed->period);
    }
    // The parts it keeps to where the next song comes in, along with the tempo as its voice is; what is missing of them by then, that song's own.
    if (keeps && last > first) {
        NSMutableData *stays = [NSMutableData dataWithLength:2 * (size_t)frames * sizeof(int16_t)];
        if (!stays) return nil;
        int16_t *const kept[2] = {stays.mutableBytes, (int16_t *)stays.mutableBytes + frames};
        if (!layParts(at, keeps, first, last, zero, trim, kept, frames)) return nil;
        double until = (double)last - zero;
        if (sg_rides && sg_rideKept) {
            layRide(sg_rideKept, sg_rideFrames, begins, lead, trim, kept, frames);
            until = (double)(begins + sg_rideFrames);
        }
        const double early = kEarly * sg_rate, drops = bed->entry + SGSingBedPlace(&plan, plan.join) - early, fades = 0.012 * sg_rate;
        const SGSingBedSpare *spare = &((SGSingLoop *)(sg_loop.owner ?: sg_loop))->spare;
        double gives = drops;
        if (until < drops + fades) gives = fmax((double)spare->from + fades, bed->entry + SGSingBedPlace(&plan, floor(SGSingBedBeat(&plan, until - fades - bed->entry) + 1e-6)) - early);
        for (int c = 0; c < 2; c++) {
            for (uint64_t i = 0; i < frames; i++) {
                const float out = (float)fmax(0, fmin((gives + fades - (double)i) / fades, 1));
                float sum = out * kept[c][i];
                if (out < 1 && gives < drops && spare->sound[c] && i >= spare->from && i < spare->from + spare->frames) sum += (1 - out) * spare->sound[c][i - spare->from];
                if (sum != 0) voice[c][i] = packed((voice[c][i] + sum) * (1.0f / kSGSingLoopScale));
            }
        }
        if (gives < drops) SGLog(@"stems: what this song keeps is there to %.1f s before its end, and the next one's own from there on", (drops - gives) / sg_rate);
    }
    // Its drums, its bass and its melody, down as the engine takes them down (mashGains, closeParts).
    const double early = kEarly * sg_rate, cuts = 0.018 * sg_rate;
    double turns[kSGSingMashParts], fades[kSGSingMashParts], over0 = 0;
    for (int p = kSGSingMashDrums; p < kSGSingMashParts; p++) {
        turns[p] = from0 + bed->turns[p] * bed->period - early;
        fades[p] = p == kSGSingMashRest ? fmax(cuts, plan.fades[p] * bed->period) : cuts;
        if (keeps >> p & 1) turns[p] = 0, fades[p] = cuts;   // in there already
        else over0 = fmax(over0, turns[p] + fades[p]);
    }
    const uint64_t gone = (uint64_t)fmax(0, ceil(over0)), until = MIN(gone, ready);
    const double cut = until < gone ? 0.4 * sg_rate : 0;
    SGSingPass closing[2][2] = {{{0}}};
    for (uint64_t from = first; from < until;) {
        uint64_t count = MIN(until - from, 8192), to = (uint64_t)llround((double)from - zero);
        if (to + count > frames || !SGSingEngineCopy(sg_engine, at.generation, from, count, song, parts, sg_apart ? 3 : 1)) break;
        for (uint64_t i = 0; i < count; i++) {
            const double place = (double)(from + i);
            float loud[kSGSingMashParts];
            for (int p = kSGSingMashDrums; p < kSGSingMashParts; p++) {
                loud[p] = keeps >> p & 1 ? 0 : trim * (place <= turns[p] ? 1 : cosf((float)(fmin(1, (place - turns[p]) / fades[p]) * M_PI_2)));
                if (cut > 0) loud[p] *= (float)fmin(1, ((double)until - place) / cut);
            }
            float in[2];
            for (int k = 0; k < 2; k++) {
                const int p = k ? kSGSingMashRest : kSGSingMashDrums;
                const double closes = from0 + bed->closes[p] * bed->period, over = (bed->closed[p] - bed->closes[p]) * bed->period;
                in[k] = over > 0 ? (float)fmax(0, fmin((place - closes) / (0.05 * sg_rate), 1)) : 0;
                if (over > 0 && (i % 32 == 0)) for (int c = 0; c < 2; c++) SGSingPassSet(&closing[k][c], SGSingCorner(k == 0, (place - closes) / over), sg_rate);
            }
            for (int c = 0; c < 2; c++) {
                float hits = sg_apart ? parts[1][c][i] : 0, low = sg_apart ? parts[2][c][i] : 0, rest = song[c][i] - parts[0][c][i] - hits - low;
                hits += in[0] * (SGSingPassLow(&closing[0][c], hits) - hits);
                rest += in[1] * (SGSingPassLow(&closing[1][c], rest) - rest);
                voice[c][to + i] = packed(voice[c][to + i] * (1.0f / kSGSingLoopScale) + loud[kSGSingMashRest] * rest + loud[kSGSingMashDrums] * hits + loud[kSGSingMashBass] * low);
            }
        }
        from += count;
    }
    for (int c = 0; c < 2; c++) tail->base.loop[kSGSingMashVocals][c] = voice[c];
    tail->base.generation = at.generation;
    tail->base.from = first;
    tail->base.carries = true;
    keep(tail);
    const double enters = bed->entry + SGSingBedPlace(&plan, plan.join);
    *joins = sg_joins = enters / (double)frames;
    sg_tail.from = secondsAt(zero) - sg_begins;
    sg_tail.lasts = (double)frames / sg_rate;
    sg_tail.mark = secondsAt(sg_fromRest) - sg_begins;
    sg_tail.to = secondsAt(zero + enters) - sg_begins;
    return tail;
}

// The song that plays from the bar it is in on, taken out of what is separated ahead, as a loop that is played once: up to the end
// planned, or as far as there is, in whole bars. `joins`, where in it the next song is to come in.
static SGSingLoop *restOfSong(SGSingEnginePlace at, SGSingLeave how, double *joins) {
    if (!sg_song.known || at.generation != sg_song.generation || !sg_clock.known || sg_clock.generation != at.generation) return nil;
    double bar = 4 * sg_song.period;
    Plan plan = planNow();
    double begins = sg_song.beat + floor(((double)at.played - sg_song.beat) / bar) * bar;
    double farthest = sg_song.beat + floor((fmin((double)at.ready, plan.last) - sg_song.beat) / bar) * bar, end = fmin(plan.end, farthest);
    // Asked for with the end near, or by a skip, it has a stretch of its own.
    if (how != SGSingLeaveSkip && end < at.played + (kGetsReady + 5) * sg_rate) end = farthest;
    if (how == SGSingLeaveSkip) end = fmin(farthest, begins + ceil(((double)at.played + kGetsReady * sg_rate - begins) / bar) * bar + 7 * bar);
    if (end < at.played + kLeastShared * sg_rate) return nil;
    uint64_t frames = (uint64_t)llround(end - begins);
    SGSingLoop *loop = newLoop(frames);
    if (!loop) return nil;
    for (int p = 0; p < kSGSingMashParts; p++) for (int c = 0; c < 2 && has(p); c++) memset(loop->base.loop[p][c], 0, (size_t)frames * sizeof(int16_t));
    // What of the bar the rings no longer have was played already, and is not played again.
    int64_t first = llround(begins), have = MAX(first, (int64_t)at.base);
    have = MAX(have, (int64_t)at.played - (int64_t)(0.2 * sg_rate));
    static float room[8][8192];
    int stems = sg_apart ? 3 : 1;
    for (int64_t from = have; from < first + (int64_t)frames;) {
        uint64_t count = MIN((uint64_t)(first + (int64_t)frames - from), 8192), to = (uint64_t)(from - first);
        float *song[2] = {room[0], room[1]}, *parts[3][2] = {{room[2], room[3]}, {room[4], room[5]}, {room[6], room[7]}};
        if (!SGSingEngineCopy(sg_engine, at.generation, (uint64_t)from, count, song, parts, stems)) return nil;
        for (int c = 0; c < 2; c++) {
            for (uint64_t i = 0; i < count; i++) {
                float rest = song[c][i];
                for (int p = 0; p < stems; p++) {
                    rest -= parts[p][c][i];
                    loop->base.loop[p][c][to + i] = packed(parts[p][c][i]);
                }
                loop->base.loop[kSGSingMashRest][c][to + i] = packed(rest);
            }
        }
        from += (int64_t)count;
    }
    loop->base.beats = round((end - begins) / sg_song.period);
    loop->base.period = sg_song.period;
    loop->base.beat = begins;
    loop->base.generation = at.generation;
    loop->base.gain = SGSingEngineTrim(sg_engine);
    // Round again it goes from the first bar that is there from its beginning on, eight at the most.
    double whole = (double)frames - bar * ceil(fmax(0, (double)have - begins) / bar - 0.001);
    loop->base.again = whole >= bar ? fmin(whole, 8 * bar) : 0;
    double mark = how == SGSingLeaveAuto ? fmin(plan.mark, end - 4 * bar) : 0;
    *joins = sg_joins = fmax(0, (mark - begins) / (double)frames);
    sg_tail.from = secondsAt(begins) - sg_begins;
    sg_tail.lasts = (double)frames / sg_rate;
    // Asked for, the next song comes in as soon as it can, which is about this far off.
    sg_tail.mark = secondsAt(how == SGSingLeaveAuto ? fmax(mark, (double)at.played) : (double)at.played + kGetsReady * sg_rate) - sg_begins;
    sg_tail.to = secondsAt(end) - sg_begins;
    if (sg_tail.mark > sg_tail.to - 1) sg_tail.mark = -1;
    return loop;
}

static float *monoOf(const SGSingBase *base) {
    float *mono = calloc((size_t)base->frames, sizeof(float));
    for (int p = kSGSingMashDrums; mono && p < kSGSingMashParts; p++) {
        for (int c = 0; c < 2 && base->loop[p][c]; c++) {
            for (uint64_t i = 0; i < base->frames; i++) mono[i] += base->loop[p][c][i] * (0.5f / kSGSingLoopScale);
        }
    }
    return mono;
}

// The next song's voice in the last bar before its first one: quiet, and coming up to where the song itself has it from there on, at the tempo
// and in the key that the tail is in by then. Into the tail's own voice; NO where that bar is not separated, or is about to be played.
static BOOL singAhead(SGSingLoop *tail, SGSingLoop *into, double entry, double ahead, float loud) {
    const SGSingBedPlan plan = sg_bedPlan;
    const SGSingBase *bed = &tail->base;
    const double period = sg_song.period, beats = fmin(4, ahead / period), first = plan.join - beats;
    const uint64_t frames = bed->frames, lead = (uint64_t)(0.05 * sg_rate), up = (uint64_t)llround(beats * period);
    const double begins = bed->entry + SGSingBedPlace(&plan, first), ends = bed->entry + SGSingBedPlace(&plan, plan.join) - kEarly * sg_rate;
    const SGSingEnginePlace at = SGSingEngineWhere(sg_engine);
    if (beats < 0.4 || at.generation != sg_song.generation || at.ready < (uint64_t)entry + lead || entry < (double)(at.base + up)) return NO;
    if (SGSingEngineLoopPlace(sg_engine) * (double)frames > begins - 4.2 * bed->period) return NO;
    const uint64_t from = (uint64_t)llround(entry) - up, before = MIN(lead, from - at.base), has = before + up + lead, made = (uint64_t)llround(ends - begins);
    float *room = malloc((size_t)(6 * has + 2 * made) * sizeof(float));
    if (!room) return NO;
    float *song[2] = {room, room + has}, *parts[1][2] = {{room + 2 * has, room + 3 * has}}, *const out[2] = {room + 6 * has, room + 6 * has + made};
    BOOL done = SGSingEngineCopy(sg_engine, at.generation, from - before, has, song, parts, 1);
    const float *const voice[2] = {parts[0][0], parts[0][1]};
    done = done && SGSingStretchMelody(voice, has, ^double(double frame) {
        return (double)before + (SGSingBedBeat(&plan, begins - bed->entry + frame) - first) * period;
    }, plan.shift, out, made, sg_rate);
    if (done) {
        into.voice = [tail.voice mutableCopy];
        done = into.voice != nil;
    }
    for (int c = 0; done && c < 2; c++) {
        int16_t *sound = (int16_t *)into.voice.mutableBytes + (uint64_t)c * frames;
        const uint64_t place = (uint64_t)llround(begins);
        for (uint64_t i = 0; i < made && place + i < frames; i++) {
            const float rises = kSings * sinf((float)i / (float)made * (float)M_PI_2), leaves = fminf(1, (float)(made - i) / (0.015f * (float)sg_rate));
            sound[place + i] = packed(sound[place + i] * (1.0f / kSGSingLoopScale) + loud * rises * leaves * out[c][i]);
        }
        into->base.loop[kSGSingMashVocals][c] = sound;
    }
    free(room);
    return done;
}

// The next song comes in as loud as what it follows, and from there to as loud as every song is, over some bars.
static void comeUp(float enters) {
    const double bars = kLoudOver * 4 * sg_song.period / sg_rate;
    const float to = evenTrim();
    SGSingEngineSetTrim(sg_engine, to, fmax(0.15, fabs(20 * log10(to / fmax(enters, 0.1))) / fmax(bars, 6)));
}

// The tail's bars at the new song's tempo and key, and on the way there.
static void meet(void) {
    SGSingLoop *tail = sg_loop;
    if (sg_blend) {
        // By its end it is at the new song's tempo and in its key: that song comes in there, a bar of its own on a bar of it, and takes
        // each part over on the first beat of that bar.
        const double enters = sg_joins * (double)tail->base.frames, bar = 4 * sg_song.period;
        double ahead = fmod(sg_song.beat - (double)sg_song.start, bar);
        if (ahead < 0) ahead += bar;
        // Gone into a bar sooner than where it is to come in, it does on the bar after that.
        if (sg_leads > 0) ahead += fmax(0, ceil((sg_leads * sg_rate - ahead) / bar - 0.06)) * bar;
        const double entry = (double)sg_song.start + ahead;
        SGSingLoop *last = [SGSingLoop new];
        last.owner = tail.owner ?: tail;
        last.voice = tail.voice;
        last->base = tail->base;
        last->base.entry = enters;
        last->base.beat = entry;
        last->base.period = sg_song.period;
        last->base.beats = (double)tail->base.frames / sg_song.period;
        last->base.from = sg_song.start;
        last->base.generation = sg_song.generation;
        memset(last->base.turns, 0, sizeof last->base.turns);
        memset(last->base.closes, 0, sizeof last->base.closes);
        memset(last->base.closed, 0, sizeof last->base.closed);
        last->base.alone = true;
        const float loud = fmaxf(kLeastEnters, fminf(sg_bedPlan.gain, kMostEnters));
        const double seconds = bar / sg_rate;
        last->base.enters = loud;
        last->base.sings = kSings;
        last->base.singsOver = (float)((seconds > 2.4 ? 2 : seconds < 1.6 ? 4 : 3) * bar);
        const BOOL sings = singAhead(tail, last, entry, ahead, loud);
        comeUp(loud);
        keep(last);
        sg_loop = last;
        sg_cut = NO;
        sg_kept_mix = -1;
        sg_rests = 0;
        // What it has before its first beat is heard over the bar before.
        SGSingEngineSetTailJoins(sg_engine, fmax(0, enters - ahead) / (double)tail->base.frames);
        // What is left of the old voice is its echo. Where the new song is brought near its key, all that is not that song is not to be there
        // any more, as it would be shifted twice.
        const BOOL slides = sg_bedPlan.slides;
        SGSingEngineSetKey(sg_engine, slides ? (float)sg_bedPlan.shift : 0, fmax(8, fmin(10 * fabs(sg_bedPlan.shift), 22)));
        // Soon, as the bar on the screen is at its end there and the new song's begins with it.
        SGSingEngineSetMashFade(sg_engine, kSGSingMashVocals, slides ? 0.25 : fmin(0.5, bar / sg_rate));
        SGSingEngineSetMashFade(sg_engine, kSGSingMashRest, slides ? 0.1 : fmin(0.4, bar / sg_rate));
        SGSingEngineSetMashFade(sg_engine, kSGSingMashDrums, 0.018);
        SGSingEngineSetMashFade(sg_engine, kSGSingMashBass, 0.018);
        setMask(0, 4);
        const SGSingBase *only = &last->base;
        SGSingEngineSetSteps(sg_engine, &only, 1);
        SGLog(@"stems: the next song comes in at its own %.1f beats a minute, %.2f s of it before its first bar%s, %+.2f semitones from its key, at %.2f of how loud it is", 60 * sg_rate / sg_song.period, ahead / sg_rate,
              sings ? " with its voice heard coming" : "", slides ? sg_bedPlan.shift : 0, loud);
        return;
    }
    const double after = loudness(sg_rest, sg_song.heard);
    const float comes = sg_loudOf > 0 && after > 0 ? (float)fmax(kLeastEnters, fmin(sg_loudOf * tail->base.gain / after, kMostEnters)) : 1;
    comeUp(comes);
    double own = SGSingFoldPeriod(tail->base.period, sg_song.period), beats = round((double)tail->base.frames / own), off = sg_song.period / own - 1;
    // Half as many beats for a song felt at half the tempo: whole bars all the same.
    if (fabs(remainder(beats, 4)) > 0.01) own = tail->base.period, beats = tail->base.beats, off = sg_song.period / own - 1;
    int between = fabs(off) > kMostSlide ? 0 : MIN(kSGSingMostSteps - 1, (int)ceil(fabs(off) / kStep) - 1);
    between = MAX(0, between);
    // With the output stretched the old song goes at the new one's tempo from the first step on, and both are heard at the old one's; from
    // there the two go over to the new one's together, for most of the time they share.
    BOOL glides = SGSingEngineGlides(sg_engine) && fabs(off) <= kMostSlide;
    if (glides) between = 0;
    SGSingEngineSetGlide(sg_engine, glides ? sg_song.period / own : 1, fmax(4, fmin(0.8 * (1 - sg_joins) * beats * sg_song.period / sg_rate, 18)));
    // Two tempos too far apart to share one, and nothing of the new song in hand but itself: nothing is stretched. The old one goes on
    // to its last bar, the new one begins there, and that one is gone within it. At other tempos the old song keeps its key to the end: a voice that jumps to another is heard as a fault.
    sg_cut = fabs(off) > kMostSlide;
    if (sg_cut) {
        SGSingLoop *cut = [SGSingLoop new];
        cut.owner = tail.owner ?: tail;
        cut->base = tail->base;
        cut->base.beat = cut->base.from = sg_song.start;
        cut->base.enters = comes;
        cut->base.generation = sg_song.generation;
        [sg_loops addObject:cut];
        sg_loop = cut;
        SGSingEngineSetGlide(sg_engine, 1, 1);
        SGSingEngineSetTailJoins(sg_engine, fmax(sg_joins, 1 - 4 / tail->base.beats));
        fadeAll(3 * tail->base.period / sg_rate);
        SGSingEngineSetMashFade(sg_engine, kSGSingMashBass, 0.05);
        SGSingEngineSetMashFade(sg_engine, kSGSingMashDrums, 0.05);
        setMask(0, 0);
        const SGSingBase *only = &cut->base;
        SGSingEngineSetSteps(sg_engine, &only, 1);
        SGLog(@"stems: %.1f and %.1f beats a minute are too far apart, so it cuts on the bar", 60 * sg_rate / own, 60 * sg_rate / sg_song.period);
        return;
    }
    int shift = 0;
    CFAbsoluteTime began = CFAbsoluteTimeGetCurrent();
    float *guide = monoOf(&tail->base);
    const SGSingBase *steps[kSGSingMostSteps];
    SGSingLoop *last = nil;
    int made = 0;
    for (int i = 1; guide && i <= between + 1; i++) {
        BOOL ends = i == between + 1;
        double period = glides ? sg_song.period : own + (sg_song.period - own) * i / (between + 1);
        uint64_t frames = (uint64_t)llround(beats * period);
        SGSingLoop *loop = newLoop(frames);
        if (!loop) break;
        const int16_t *from[2 * kSGSingMashParts];
        int16_t *to[2 * kSGSingMashParts];
        int channels = 0;
        for (int p = 0; p < kSGSingMashParts; p++) {
            for (int c = 0; c < 2 && has(p); c++) from[channels] = tail->base.loop[p][c], to[channels++] = loop->base.loop[p][c];
        }
        if (!SGSingStretchLoop(guide, from, channels, tail->base.frames, to, frames, (double)shift * i / (between + 1), sg_rate)) break;
        loop->base.beats = beats;
        loop->base.period = period;
        loop->base.headroom = tail->base.headroom;
        loop->base.again = tail->base.again * (double)frames / (double)tail->base.frames;
        loop->base.gain = tail->base.gain;
        if (ends) {
            loop->base.enters = comes;
            loop->base.beat = sg_song.beat;
            loop->base.from = sg_song.start;
            loop->base.generation = sg_song.generation;
        }
        steps[made++] = &loop->base;
        last = loop;
    }
    free(guide);
    if (made <= between) {
        SGLog(@"stems: no memory for the way to the next song");
        return;
    }
    sg_kept_mix = sg_how == SGSingLeaveMash ? keptMix(pairOf(sg_leftUri, sg_uri)) : -1;
    sg_loop = last;
    if (sg_how == SGSingLeaveMash) {
        // Asked for: all but the voice within a bar.
        sg_way = (Way){{2, 0, 0, 0}, {2, 0, 0, 0}};
        setMask(openWay(), 4);
        for (int p = kSGSingMashDrums; p < kSGSingMashParts; p++) SGSingEngineSetMashFade(sg_engine, p, p == kSGSingMashBass ? 0.05 : 3 * sg_song.period / sg_rate);
    } else {
        sg_way = kWay;
        // The instruments are one where the model does not tell them apart.
        if (!sg_apart) for (int p = kSGSingMashDrums; p < kSGSingMashParts; p++) sg_way.from[p] = 0, sg_way.over[p] = 0.6;
        sg_rests = 0;
        setMask(openWay(), 4);
        SGLog(@"stems: goes over with this song's own last bars: the drums, the bass, the melody, and then the voice");
    }
    SGSingEngineSetSteps(sg_engine, steps, (unsigned)made);
    SGLog(@"stems: from %.1f beats a minute to %.1f in %d steps, %+d semitones, made in %.0f ms", 60 * sg_rate / own, 60 * sg_rate / sg_song.period, made, shift,
          (CFAbsoluteTimeGetCurrent() - began) * 1000);
}

static SGSingClip *clipOf(NSString *uri) {
    if (!uri) return nil;
    @synchronized (clips()) {
        id clip = clips()[uri];
        return [clip isKindOfClass:SGSingClip.class] ? clip : nil;
    }
}

// Where in a bar the hits are, in sixteenths: of the low end in the first half, of all above it in the second. Each half about 0 and of length 1.
static BOOL patternOf(float (^at)(uint64_t), uint64_t frames, double beat, double period, double rate, float into[32]) {
    double cell = period / 4, bar = 4 * period, first = fmod(beat, bar);
    if (first < 0) first += bar;
    int bars = (int)fmin(12, floor(((double)frames - first) / bar));
    if (bars < 2) return NO;
    double sums[2][16] = {{0}}, before[2] = {0};
    float low = 0, by = (float)(1 - exp(-2 * M_PI * 150 / rate));
    for (int k = 0; k < bars * 16; k++) {
        double loud[2] = {0};
        // The first half of the sixteenth, a little early: an attack is heard there, and what rings on is in the one before too.
        uint64_t from = (uint64_t)fmax(0, first + (k - 0.1) * cell), to = MIN(frames, (uint64_t)(first + (k + 0.9) * cell));
        for (uint64_t i = from; i < to; i++) {
            float x = at(i);
            low += (x - low) * by;
            if ((double)(i - from) > 0.5 * cell) continue;
            loud[0] += low * low, loud[1] += (x - low) * (x - low);
        }
        for (int b = 0; b < 2; b++) {
            double now = sqrt(loud[b]);
            sums[b][k % 16] += fmax(0, now - before[b]);
            before[b] = now;
        }
    }
    for (int b = 0; b < 2; b++) {
        double mean = 0, size = 0;
        for (int k = 0; k < 16; k++) mean += sums[b][k] / 16;
        for (int k = 0; k < 16; k++) size += (sums[b][k] - mean) * (sums[b][k] - mean);
        for (int k = 0; k < 16; k++) into[16 * b + k] = size > 0 ? (float)((sums[b][k] - mean) / sqrt(size)) : 0;
    }
    return YES;
}

// Whether a fast song is felt at half its beats, as most over 150 a minute are: its snare falls on the third of four, not on the second and
// the fourth.
static BOOL feltAtHalf(void) {
    float hits[32];
    const float *rest = sg_rest;
    if (!sg_song.known || !rest || !patternOf(^float(uint64_t i) { return rest[i]; }, sg_song.heard, sg_song.beat - (double)sg_song.from, sg_song.period, sg_rate, hits)) return NO;
    return snareOnThree(hits);
}

// Only a snare that is there on the third beat says that a song is felt at half its beats: a fast one is not taken for slow for want of one.
static BOOL snareOnThree(const float hits[32]) { return hits[16 + 8] > 0.05f && fminf(hits[16 + 4], hits[16 + 12]) <= hits[16 + 8] + 0.1f; }

static BOOL clipFeltAtHalf(SGSingClip *clip) {
    float hits[32];
    int16_t *const (*parts)[2] = (int16_t *const (*)[2])clip->parts;
    if (60 * kSGSingRate / clip->pulse.period <= kFeltFast) return NO;
    if (!patternOf(^float(uint64_t i) {
        return (parts[kSGSingMashDrums][0][i] + parts[kSGSingMashBass][0][i] + parts[kSGSingMashRest][0][i]) * (1.0f / kSGSingLoopScale);
    }, clip->frames, clip->pulse.beat, clip->pulse.period, kSGSingRate, hits)) return NO;
    return snareOnThree(hits);
}

// The beats the clip's bar is turned by, 0 to 3, for its kick and snare to fall where this song's own do: the voice was sung to those.
static int turnOf(SGSingClip *clip, double own) {
    float mine[32], theirs[32];
    const float *rest = sg_rest;
    if (!patternOf(^float(uint64_t i) { return rest[i]; }, sg_song.heard, sg_song.beat - (double)sg_song.from, sg_song.period, sg_rate, mine)) return 0;
    int16_t *const (*parts)[2] = (int16_t *const (*)[2])clip->parts;
    if (!patternOf(^float(uint64_t i) {
        return (parts[kSGSingMashDrums][0][i] + parts[kSGSingMashBass][0][i] + parts[kSGSingMashRest][0][i]) * (1.0f / kSGSingLoopScale);
    }, clip->frames, clip->pulse.beat, own, kSGSingRate, theirs)) return 0;
    int best = 0;
    float most = -INFINITY;
    for (int turn = 0; turn < 4; turn++) {
        float like = turn ? -0.25f : 0;   // the first beat as it was told, unless another is clearly better
        for (int b = 0; b < 2; b++) for (int k = 0; k < 16; k++) like += mine[16 * b + k] * theirs[16 * b + (k + 4 * turn) % 16];
        if (like > most) most = like, best = turn;
    }
    if (best) SGLog(@"stems: the other song's bar is turned by %d beats, onto this one's hits", best);
    return best;
}

// What a loop of a clip is to be made as: found here, where the song that plays is known, and made away from here (loopMade), as it
// takes a phone a second or two, in which nothing else would be told or asked for.
typedef struct {
    double rate, period, own, first, target;   // target: the song's beat at kSGSingRate
    double shift;
    int bar, bars;
    float gain, headroom;
    BOOL apart;
} Making;

// Eight bars of the clip, or four, where its beat is loudest, at the tempo of the song that plays and in a key that goes with it. No bars where it has none.
// The semitones another song's music is to be shifted by under this one's voice.
static double shiftOf(SGSingClip *clip) {
    NSInteger keys = setting(SGKeyStemKey);
    if (keys == 2) return 0;
    // Left to its speed, as a record is: higher the faster it goes.
    if (keys == 3) return 12 * log2(SGSingFoldPeriod(clip->pulse.period, sg_song.period * kSGSingRate / sg_rate) * sg_rate / kSGSingRate / sg_song.period);
    double shift = SGSingTonesShift(&clip->tones, &sg_music, &sg_voice, keys == 1, NULL);
    return fabs(shift) > 4.5 ? SGSingTonesShift(&clip->tones, &sg_music, &sg_voice, false, NULL) : shift;   // the nearest that goes well, rather than a toy's sound
}

static Making makingOf(SGSingClip *clip) {
    Making making = {.rate = sg_rate, .period = sg_song.period, .apart = sg_apart, .headroom = kHeadroom};
    making.target = sg_song.period * kSGSingRate / sg_rate;
    making.own = SGSingFoldPeriod(clip->pulse.period, making.target);
    double bar = 4 * making.own;
    making.first = fmod(clip->pulse.beat + turnOf(clip, making.own) * making.own, bar);
    int all = (int)floor(((double)clip->frames - making.first) / bar), bars = all >= 8 ? 8 : all >= 4 ? 4 : all >= 2 ? 2 : 0;
    // By the bar that has the least of a low end, not by how loud they all are: eight loud ones can have two without any. Four that all have it
    // rather than eight that do not.
    SGSingLows lows;
    SGSingLowsOf(clip, making.first, making.own, &lows);
    double loudest = 1, louds[kSGSingLowBars] = {0};
    for (int k = 0; k < MIN(all, kSGSingLowBars); k++) {
        for (uint64_t i = (uint64_t)(making.first + k * bar), end = (uint64_t)(making.first + (k + 1) * bar); i < end; i += 32) {
            louds[k] += abs(clip->parts[kSGSingMashDrums][0][i]) + abs(clip->parts[kSGSingMashBass][0][i]) + abs(clip->parts[kSGSingMashRest][0][i]) / 2;
        }
        loudest = fmax(loudest, louds[k]);
    }
    BOOL whole = NO;
    for (int count = bars; count && !whole && count >= MIN(bars, 4); count /= 2) {
        double most = -1;
        for (int k = 0; k + count <= MIN(all, kSGSingLowBars); k++) {
            int gap;
            const float worst = SGSingLowsWorst(&lows, k, count, &gap);
            const BOOL has = SGSingLowsWhole(worst, gap);
            double loud = 0;
            for (int j = 0; j < count; j++) loud += louds[k + j] / count / loudest;
            const double score = fmin(worst, 0.8) - 0.02 * MAX(0, gap - 6) + 0.6 * loud;
            if ((whole && !has) || (count < bars && !has) || (whole == has && score <= most)) continue;
            most = score, whole = has, making.bar = k, bars = count;
        }
    }
    making.bars = bars;
    making.shift = shiftOf(clip);
    // As loud under this voice as under its own, song for song. By the music
    // alone, a quiet stretch of this song made it a whisper.
    double song = SGSingLoudness(sg_whole, sg_song.heard, sg_rate) * SGSingEngineTrim(sg_engine);
    making.gain = clip.loud > 0 && song > 0 ? (float)fmax(kLeastEnters, fmin(song / clip.loud, kMostEnters)) : 1;
    return making;
}

// Any thread. Each part by the way that suits it (SGSingStretch.h): a drum is struck as it was played, only sooner or later.
static SGSingLoop *loopMade(SGSingClip *clip, Making making) {
    const double bar = 4 * making.own, begins = making.first + making.bar * bar, pace = making.own / making.target, ratio = making.rate / kSGSingRate;
    const uint64_t made = (uint64_t)llround(4 * making.bars * making.target), out = (uint64_t)llround(4 * making.bars * making.period), clipFrames = clip->frames;
    // Made with a little of what comes before it, which its end goes over into: round it goes with no seam.
    const uint64_t lead = 4410, count = lead + made;
    SGSingLoop *loop = roomFor(out, making.apart);
    if (!loop) return nil;
    __block atomic_bool failed = false;
    int16_t *(*into)[2] = loop->base.loop;
    dispatch_apply(kSGSingMashParts, DISPATCH_APPLY_AUTO, ^(size_t p) {
        if (!into[p][0]) return;
        float *in = malloc(2 * (size_t)clipFrames * sizeof(float)), *room = malloc((size_t)(2 * count + out) * sizeof(float));
        if (!in || !room) {
            failed = true;
        } else {
            const float *const from[2] = {in, in + clipFrames};
            float *const to[2] = {room, room + count}, *other = room + 2 * count;
            for (int c = 0; c < 2; c++) for (uint64_t i = 0; i < clipFrames; i++) in[(uint64_t)c * clipFrames + i] = clip->parts[p][c][i] * (1.0f / kSGSingLoopScale);
            if (p == kSGSingMashBass) {
                SGSingLows lows;
                SGSingLowsOf(clip, making.first, making.own, &lows);
                if (SGSingLowsFill(&lows)) SGSingLowsLay(&lows, clip, making.first, making.own, (float *const[2]){in, in + clipFrames});
            }
            SGSingMap source = ^double(double frame) { return begins + (frame - (double)lead) * pace; };
            SGSingMap output = ^double(double frame) { return (frame - begins) / pace + (double)lead; };
            if (!(p == kSGSingMashDrums ? SGSingStretchDrums(from, clipFrames, source, output, to, count, kSGSingRate) : SGSingStretchMelody(from, clipFrames, source, making.shift, to, count, kSGSingRate))) failed = true;
            const uint64_t over = MIN(lead, (uint64_t)1100);   // 25 ms
            for (int c = 0; c < 2 && !failed; c++) {
                const float *sound = to[c] + lead;
                for (uint64_t i = 0; begins > (double)over * pace && i < over; i++) {
                    float goes = (float)(i + 1) / (float)over;
                    to[c][lead + made - over + i] = to[c][lead + made - over + i] * (1 - goes) + to[c][lead - over + i] * goes;
                }
                // For an output at another rate.
                if (made != out) {
                    if (!SGSingResample(sound, made, 1 / ratio, other, out)) failed = true;
                    sound = other;
                }
                for (uint64_t i = 0; i < out; i++) into[p][c][i] = packed(sound[i]);
            }
        }
        free(in);
        free(room);
    });
    if (failed) return nil;
    loop->base.beats = 4 * making.bars;
    loop->base.period = making.period;
    loop->base.gain = making.gain;
    loop->base.headroom = making.headroom;
    loop->base.repeats = true;
    return loop;
}

static SGSingBedPlan sg_underPlan;   // what a way over out of sg_underLoop goes by; its beats are for makeBed to say

static void makeUnder(NSString *uri, SGSingClip *clip) {
    if (sg_underMaking) return;
    Making making = makingOf(clip);
    if (!making.bars) {
        clip.failed = YES, clip.heard = NO;
        return;
    }
    sg_underMaking = YES;
    unsigned generation = sg_song.generation;
    NSUInteger run = sg_running;
    CFAbsoluteTime began = CFAbsoluteTimeGetCurrent();
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        SGSingLoop *made = loopMade(clip, making);
        dispatch_async(sg_queue, ^{
            sg_underMaking = NO;
            if (run != sg_running || !sg_engine) return;
            if (!made) {
                clip.failed = YES, clip.heard = NO;
                return;
            }
            if (generation != sg_song.generation || !sg_song.known) return;   // of a song that is not the one that plays now
            made->base.beat = sg_song.beat;
            sg_underLoop = made;
            sg_underOf = uri;
            sg_underPeriod = making.period;
            sg_bed = nil;
            sg_underPlan = (SGSingBedPlan){.rate = making.rate, .period = making.period, .own = making.own, .first = making.first, .shift = making.shift, .bar = making.bar, .bars = making.bars, .gain = making.gain};
            sg_shifted = making.shift;
            sg_shiftedAt = CFAbsoluteTimeGetCurrent();
            SGLog(@"stems: %d bars of another song's music, from %.1f beats a minute to %.1f, %+.2f semitones, made in %.0f ms", making.bars, 60 * kSGSingRate / making.own,
                  60 * making.rate / making.period, making.shift, (CFAbsoluteTimeGetCurrent() - began) * 1000);
        });
    });
}

// How much faster or slower the two go together, for the voice to go with the other song's beat at the tempo that has of its own.
static double pacedBy(void) {
    const double own = sg_underPlan.own * sg_underPlan.rate / kSGSingRate, pace = own > 0 && sg_song.period > 0 ? sg_song.period / own : 1;
    return fabs(pace - 1) < 0.01 ? 1 : fmax(kLeastPace, fmin(pace, kMostPace));
}

static void setPaceIn(double to, double seconds) {
    SGSingEngineSetPaceTo(sg_engine, to, fabs(to - SGSingEngineOwnPace(sg_engine)) / fmax(seconds, 0.5));
}

// How loud what is left of a part of a clip is with its low end taken off, as a layer has it (SGSingBed.m).
static double loudOver(SGSingClip *clip, int part, double hertz) {
    SGSingPass passes[2] = {{0}};
    double sum = 0;
    for (int k = 0; k < 2; k++) SGSingPassSet(&passes[k], hertz, kSGSingRate);
    for (uint64_t i = 0; i < clip->frames; i++) {
        const float x = SGSingPassHigh(&passes[1], SGSingPassHigh(&passes[0], clip->parts[part][0][i] * (1.0f / kSGSingLoopScale)));
        sum += x * x;
    }
    return sqrt(sum / (double)MAX(clip->frames, 1));
}

// What each part does on the way over, by how it goes with what this song has (SGSingRecipe.h), and how loud it is to be for that.
static void planParts(SGSingBedPlan *plan, SGSingClip *clip) {
    memset(plan->does, 0, sizeof plan->does);
    memset(plan->evens, 0, sizeof plan->evens);
    plan->low = 0;
    if (plan->on || !sg_apart || !clip.apart || !clip->sheet || !sg_sheet || sg_sheet->hops < 400) return;
    static SGSingStemFacts mine[kSGSingSheetParts], other[kSGSingSheetParts];
    float notes[12];
    for (int p = 0; p < kSGSingSheetParts; p++) {
        SGSingStemFactsOf(sg_sheet, p, sg_song.beat, sg_song.period, sg_rate, &mine[p]);
        SGSingStemFactsOf(clip->sheet, p, plan->first, plan->own, kSGSingRate, &other[p]);
    }
    SGSingTonesNotes(&clip->tones, notes);
    const int key = SGSingKeyOf(notes), heard = key < 0 ? -1 : ((key % 12 + (int)lround(plan->shift)) % 12 + 12) % 12 + key / 12 * 12, hours = SGSingHoursApart(SGSingKeyOf(sg_song.notes), heard);
    const NSInteger strategy = setting(SGKeyStemRecipe);
    const SGSingRecipe recipe = SGSingRecipeOf(strategy < 0 || strategy > 3 ? kSGSingRecipeAuto : (SGSingStrategy)strategy, mine, other, plan->shift, hours);
    // Fourteen decibels or so under all of this song's music, whatever is left of it.
    static const double kUnder[kSGSingMashParts] = {0, 0.2, 0.16, 0.25}, kOver[kSGSingMashParts] = {0, 6000, 350, 800};
    const double trim = SGSingEngineTrim(sg_engine), music = trim * sqrt(mine[1].loud * mine[1].loud + mine[2].loud * mine[2].loud + mine[3].loud * mine[3].loud);
    plan->low = (float)(trim * sqrt(mine[1].share[0] * mine[1].loud * mine[1].loud + mine[2].share[0] * mine[2].loud * mine[2].loud));
    for (int p = kSGSingMashDrums; p < kSGSingMashParts; p++) {
        plan->does[p] = recipe.does[p];
        // Each as loud as the one it takes the place of while the two sound, near enough: a sparse bass is not turned up for its rests.
        if (mine[p].heard && other[p].heard) plan->evens[p] = (float)fmax(0.5, fmin(pow(trim * mine[p].strong / (other[p].strong * plan->gain), 0.85), 1.25));
        if (plan->does[p] != kSGSingLayers) continue;
        const double left = loudOver(clip, p, kOver[p]) * plan->gain * (plan->evens[p] > 0 ? plan->evens[p] : 1);
        plan->layer[p] = left > 1e-5 ? (float)fmax(0.1, fmin(kUnder[p] * music / left, 2.5)) : 0;
    }
    SGLog(@"stems: of the next song the drums %s, the bass %s and the melody %s (%.2f, all taking over %.2f; %d hours apart, its drums %.0f%% of a tone with %.0f strikes a bar)", SGSingActionText(recipe.does[1]),
          SGSingActionText(recipe.does[2]), SGSingActionText(recipe.does[3]), recipe.score, recipe.full, hours, 100 * other[1].tonal, other[1].density);
}

// Whether the song that plays has a low end in every bar that is separated ahead: its bass can only be left on where it does, as one that rests
// there would leave the way over with none. `lasts`, the bars from `mark` on that it has one in, up to its first rest.
static BOOL songHolds(float low, double mark, int *lasts) {
    static SGSingLows lows;
    static float room[8][8192];
    const SGSingEnginePlace at = SGSingEngineWhere(sg_engine);
    *lasts = 0;
    if (!sg_apart || !sg_song.known || at.generation != sg_song.generation || sg_song.period < 1) return NO;
    const double bar = 4 * sg_song.period, first = sg_song.beat + ceil(((double)MAX(at.base, at.played) - sg_song.beat) / bar) * bar;
    const int bars = (int)MIN((double)kSGSingLowBars, floor(((double)at.ready - first) / bar));
    if (bars < 2) return NO;
    float *song[2] = {room[0], room[1]}, *parts[3][2] = {{room[2], room[3]}, {room[4], room[5]}, {room[6], room[7]}};
    memset(&lows, 0, sizeof lows);
    lows.bars = bars;
    const float by = (float)(1 - exp(-2 * M_PI * 150 / sg_rate));
    float a = 0, b = 0;
    const uint64_t to = (uint64_t)(first + bars * bar);
    for (uint64_t from = (uint64_t)first; from < to;) {
        const uint64_t count = MIN(to - from, 8192);
        if (!SGSingEngineCopy(sg_engine, at.generation, from, count, song, parts, 3)) return NO;
        for (uint64_t i = 0; i < count; i++) {
            a += (parts[1][0][i] + parts[2][0][i] - a) * by, b += (a - b) * by;
            const int cell = (int)(((double)(from + i) - first) * 16 / bar);
            if (cell < 16 * bars) lows.cells[cell] += b * b;
        }
        from += count;
    }
    float loud[kSGSingLowBars] = {0};
    for (int k = 0; k < 16 * bars; k++) lows.cells[k] = sqrtf(lows.cells[k] / (float)(bar / 16)), loud[k / 16] += lows.cells[k] * lows.cells[k] / 16;
    for (int k = 0; k < bars; k++) lows.strong = fmaxf(lows.strong, sqrtf(loud[k]));
    int gap;
    const float worst = SGSingLowsWorst(&lows, 0, bars, &gap);
    const BOOL holds = SGSingLowsWhole(worst, gap) && lows.strong * SGSingEngineTrim(sg_engine) >= 0.5f * low;
    const int begins = MAX(0, (int)lround((mark - first) / bar));
    BOOL rested = begins >= bars && !holds;
    for (int k = begins; k < bars && !rested; k++) {
        int rests;
        rested = !SGSingLowsWhole(SGSingLowsWorst(&lows, begins, k + 1 - begins, &rests), rests);
        if (!rested) *lasts = k + 1 - begins;
    }
    if (!rested) *lasts = kSGSingLowBars;   // for as far as it is known
    if (lows.strong * SGSingEngineTrim(sg_engine) < 0.5f * low) *lasts = 0;
    SGLog(@"stems: this song's low end in the %d bars ahead is %.0f%% of its loudest in the bar that has the least, %d sixteenths on end without, and there for %d bars or more from the mark on: %@", bars, 100 * worst, gap, *lasts, holds ? @"its bass can stay" : @"its bass is not one to stay");
    return holds;
}

// The way over that many bars long, made and kept until it begins. `phase`, the beat of the loop it goes on from where that is heard
// already; -1 where it is not.
static void makeBed(int bars, int phase, double mark, BOOL soon) {
    if (sg_bedMaking || !sg_underLoop) return;
    SGSingLoop *from = sg_underLoop;
    SGSingClip *clip = clipOf(sg_underOf);
    if (!clip) return;
    SGSingBedPlan plan = sg_underPlan;
    plan.period = from->base.period;
    plan.on = phase >= 0;
    plan.phase = MAX(0, phase);
    // Within a few semitones the next song comes in in the key that goes with this one, and goes back to its own while it plays.
    plan.slides = fabs(plan.shift) > 0.04 && fabs(plan.shift) <= kMostSlid && SGSingEngineGlides(sg_engine);
    // Of the quarter of the way a part has, what it takes to go over: half, unless another speed is set.
    static const double kShare[] = {0.5, 0.25, 0.75, 1, 0};
    const NSInteger speed = setting(SGKeyStemFade);
    planParts(&plan, clip);
    SGSingBedTurns(&plan, bars, clip.apart && from->base.loop[kSGSingMashDrums][0], kShare[speed < 0 || speed > 4 ? 0 : speed]);
    if (clip.apart && sg_apart && !plan.on && plan.does[kSGSingMashBass] != kSGSingLeaves) {
        SGSingLows lows;
        SGSingLowsOf(clip, plan.first, plan.own, &lows);
        int gap;
        const float worst = SGSingLowsWorst(&lows, plan.bar, plan.bars, &gap);
        int lasts;
        const BOOL fills = SGSingLowsFill(&lows), holds = songHolds(plan.low, mark, &lasts);
        if (fills && !holds) {
            // This song's own rests on the way: the next one's comes in at its turn, or where this one's first rest is if that is sooner, with no
            // hole in it; at the soonest as soon as the drums have.
            plan.does[kSGSingMashBass] = kSGSingSwaps;
            if (4 * lasts < plan.turns[kSGSingMashBass]) {
                // Of a song told at half its beats, two of them are as long.
                const int soon = MAX(plan.period > 0.7 * plan.rate ? 2 : 4, 4 * lasts);
                plan.fades[kSGSingMashDrums] = MIN(plan.fades[kSGSingMashDrums], soon);
                plan.turns[kSGSingMashBass] = soon;
            }
        }
        const BOOL turns = SGSingBedHolds(&plan, &lows);
        SGLog(@"stems: the next song's low end is %.0f%% of its loudest in the bar that has the least, %d sixteenths on end without%s: %@", 100 * worst, gap, lows.filled ? ", and filled from its other bars" : "",
              turns && plan.does[kSGSingMashBass] == kSGSingSwaps ? [NSString stringWithFormat:@"its bass comes in on beat %d, and this one's goes %.2f of a beat later", plan.turns[kSGSingMashBass], plan.hands] : @"this song's bass stays to the end");
    }
    sg_bedMaking = YES;
    CFAbsoluteTime began = CFAbsoluteTimeGetCurrent();
    // With seconds to go it is made without a hurry, off the cores the sound is rendered on.
    dispatch_async(dispatch_get_global_queue(soon ? QOS_CLASS_USER_INITIATED : QOS_CLASS_UTILITY, 0), ^{
        SGSingLoop *bed = [SGSingLoop new];
        BOOL made = SGSingBedMake(clip, &from->base, &plan, &bed->base, &bed->spare);
        dispatch_async(sg_queue, ^{
            sg_bedMaking = NO;
            if (!sg_engine || from != sg_underLoop || (sg_song.known && fabs(plan.period / sg_song.period - 1) > 0.006)) return;
            if (!made) {
                SGLog(@"stems: no memory for the way to the next song");
                clip.failed = YES, clip.heard = NO;
                sg_underLoop = nil;
                return;
            }
            sg_bed = bed;
            sg_bedPlan = plan;
            sg_bedBars = bars;
            onMain(^{ for (int p = 0; p < kSGSingMashParts; p++) sg_will[p] = p == kSGSingMashVocals || plan.on ? kSGSingSwaps : (int)plan.does[p]; });
            SGLog(@"stems: the way to the next song is made, %d bars%@, its drums over %d beats, its bass after %d bars and its melody after %d, to its own tempo from beat %d on, %+.2f semitones %@, in %.0f ms", bars,
                  plan.on ? @" out of the mashup" : @"", plan.fades[kSGSingMashDrums], plan.turns[kSGSingMashBass] / 4, plan.turns[kSGSingMashRest] / 4, plan.glide, plan.shift, plan.slides ? @"which that song goes back from as it plays" : @"up to its end",
                  (CFAbsoluteTimeGetCurrent() - began) * 1000);
        });
    });
}

// It begins at `from`, a bar of the song that plays: what of that goes there is told to the engine now.
static void goOver(double from, const char *why) {
    SGSingLoop *bed = sg_bed;
    sg_bed = nil;
    bed->base.beat = from;
    bed->base.period = sg_song.period;
    // Out of the mashup that one plays up to the very bar, and this goes on with it.
    const BOOL out = sg_bedPlan.on;
    bed->base.from = (uint64_t)fmax(0, out ? from : from - bed->base.entry);
    bed->base.generation = sg_song.generation;
    keep(bed);
    sg_loop = bed;
    sg_auto = YES;
    sg_fromRest = from;
    sg_autoEnd = from + SGSingBedPlace(&sg_bedPlan, sg_bedPlan.join);
    sg_bedEntry = bed->base.entry;
    sg_turned = out ? sg_mask : 0;
    sg_layered = sg_emptied = 0;
    sg_goesTo = sg_underOf;
    sg_under = nil;
    sg_aim = 0;
    sg_ride = sg_rideKept = nil;
    sg_rideOf = nil;
    sg_rides = NO;
    sg_paced = 0;
    SGSingEngineSetFader(sg_engine, 0);
    NSString *to = sg_goesTo;
    const SGSingBedPlan plan = sg_bedPlan;
    onMain(^{
        sg_going = to;
        for (int p = 0; p < kSGSingMashParts; p++) sg_will[p] = p == kSGSingMashVocals || plan.on ? kSGSingSwaps : (int)plan.does[p];
        sg_byHand = NO;
        sg_fader = 0;
        atomic_store(&sg_faded, false);
        tell();
    });
    atomic_store(&sg_rush, false);
    atomic_store(&sg_two, true);
    tellHold(sg_engine);
    SGSingEngineSetMashOff(sg_engine, 0);
    // Each part of this song goes as the next one's has its turn (SGSingBase's turns): the drums' kick and the bass on that beat, the melody over some bars.
    SGSingEngineSetMashFade(sg_engine, kSGSingMashVocals, 0.1);
    SGSingEngineSetMashFade(sg_engine, kSGSingMashRest, fmax(0.02, sg_bedPlan.fades[kSGSingMashRest] * sg_bedPlan.period / sg_rate));
    SGSingEngineSetMashFade(sg_engine, kSGSingMashDrums, 0.018);
    SGSingEngineSetMashFade(sg_engine, kSGSingMashBass, 0.018);
    sg_rests = 0;
    SGSingEngineSetBase(sg_engine, &bed->base);
    setMask(kD | kB | kR, 4);
    double beat = sg_song.period / sg_rate;
    SGLog(@"stems: %s, %@, its bass %.1f s on, its melody after %.1f s, and its beat drops after %.1f s", why, out ? @"the mashup goes over to the song under it" : @"the next song's drums come in", sg_bedPlan.turns[kSGSingMashBass] * beat,
          sg_bedPlan.turns[kSGSingMashRest] * beat, (sg_autoEnd - from) / sg_rate);
}

// Which of its parts had their turn, by the beat of it that is heard.
static void countTurns(double beat) {
    // From its beginning on both go over to the next song's tempo together, this one's voice with them. Near the end the bed goes there by
    // itself, and by as much as it does the pace goes back, for that song to come in as it is.
    const SGSingBedPlan *plan = &sg_bedPlan;
    if (beat >= 0 && sg_paced < 1) sg_paced = 1, setPaceIn(pacedBy(), fmax(4, plan->glide * plan->period / sg_rate - 1));
    if (beat >= plan->glide && sg_paced < 2) sg_paced = 2, setPaceIn(1, (SGSingBedPlace(plan, plan->join) - SGSingBedPlace(plan, plan->glide)) / sg_rate - 0.2);
    static const unsigned kBits[] = {kD, kB, kR};
    static const int kParts[] = {kSGSingMashDrums, kSGSingMashBass, kSGSingMashRest};
    for (int k = 0; k < 3; k++) {
        // The drums are the next song's from the first cymbal of it on, as the eye has it; the melody in the middle of its way.
        if (beat < plan->turns[kParts[k]] + (k ? 0.5 * plan->fades[kParts[k]] : 0.5) - 0.05) continue;
        const SGSingAction does = plan->on ? kSGSingSwaps : plan->does[kParts[k]];
        if (does == kSGSingSwaps) sg_turned |= kBits[k];
        else if (does == kSGSingLayers) sg_layered |= kBits[k];
        else if (does == kSGSingLeaves) sg_emptied |= kBits[k];
    }
    if (beat >= plan->join - 0.5) sg_turned |= kD | kB | kR, sg_layered = sg_emptied = 0;
    if (beat >= (sg_rides ? plan->join - 4 : MIN(plan->glide, plan->join - 4)) - 0.5 && sg_now == SGSingStemCrossing) sg_turned |= kV;
}

// This song's voice through the beats in which the tempo goes to the next song's, along with it and at its own pitch: made once that much
// of it is separated ahead, which takes a phone some tenths of a second and so is done away from here.
static void makeRide(SGSingEnginePlace at) {
    SGSingLoop *bed = sg_loop.owner ?: sg_loop;
    if (!sg_auto || sg_rideOf == bed || at.generation != sg_song.generation) return;
    const SGSingBedPlan plan = sg_bedPlan;
    const double period = plan.period, own = plan.own * plan.rate / kSGSingRate, turns = plan.glide * period;
    if (fabs(own / period - 1) > kMostRide) {
        sg_rideOf = bed;
        return;
    }
    const uint64_t lead = (uint64_t)(0.05 * sg_rate), from = (uint64_t)llround(sg_fromRest + turns) - lead, whole = (uint64_t)llround((plan.join - plan.glide) * period) + 2 * lead;
    if (at.base > from) return;
    uint64_t frames = whole;
    if (at.ready < from + whole + lead) {
        // Not all of it is separated yet. Shortly before the next song is asked for what there is has to do.
        if (sg_autoEnd - (double)at.played > (readyIn() + 0.7) * sg_rate || at.ready < from + 2 * lead + (uint64_t)sg_rate) return;
        frames = at.ready - lead - from;
    }
    sg_rideOf = bed;
    // Its voice, and with it the parts it keeps to the end, each by itself: the song, the voice, the drums and the bass, and what those leave.
    const unsigned keeps = sg_apart ? keptBy(&plan) : 0;
    const int stems = keeps ? 3 : 1;
    float *in = malloc(2 * (size_t)(1 + stems) * (size_t)frames * sizeof(float));
    for (uint64_t done = 0; in && done < frames;) {
        uint64_t count = MIN(frames - done, 8192);
        float *song[2], *parts[3][2];
        for (int c = 0; c < 2; c++) {
            song[c] = in + (uint64_t)c * frames + done;
            for (int s = 0; s < stems; s++) parts[s][c] = in + (uint64_t)(2 * (1 + s) + c) * frames + done;
        }
        if (!SGSingEngineCopy(sg_engine, at.generation, from + done, count, song, parts, stems)) free(in), in = NULL;
        done += count;
    }
    if (!in) return;
    const uint64_t made = (uint64_t)llround(SGSingBedPlace(&plan, fmin(plan.join, plan.glide + ((double)frames - 2 * (double)lead) / period)) - turns) + lead;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableData *out = [NSMutableData dataWithLength:2 * (size_t)made * sizeof(float)], *kept = keeps ? [NSMutableData dataWithLength:2 * (size_t)made * sizeof(float)] : nil;
        const float *const voice[2] = {in + 2 * frames, in + 3 * frames};
        float *const to[2] = {out.mutableBytes, (float *)out.mutableBytes + made};
        SGSingMap source = ^double(double frame) { return (double)lead + (SGSingBedBeat(&plan, turns + frame - (double)lead) - plan.glide) * period; };
        SGSingMap output = ^double(double frame) { return (double)lead + SGSingBedPlace(&plan, plan.glide + (frame - (double)lead) / period) - turns; };
        BOOL rides = out && SGSingStretchMelody(voice, frames, source, 0, to, made, plan.rate);
        float *piece = kept ? malloc(2 * (size_t)made * sizeof(float)) : NULL;
        for (int p = kSGSingMashDrums; rides && piece && p < kSGSingMashParts; p++) {
            if (~keeps >> p & 1) continue;
            float *part[2], *const bent[2] = {piece, piece + made};
            for (int c = 0; c < 2; c++) {
                part[c] = in + (uint64_t)(p == kSGSingMashRest ? c : 2 * (1 + p) + c) * frames;
                if (p == kSGSingMashRest) for (uint64_t i = 0; i < frames; i++) part[c][i] -= in[(uint64_t)(2 + c) * frames + i] + in[(uint64_t)(4 + c) * frames + i] + in[(uint64_t)(6 + c) * frames + i];
            }
            memset(piece, 0, 2 * (size_t)made * sizeof(float));
            const float *const of[2] = {part[0], part[1]};
            rides = p == kSGSingMashDrums ? SGSingStretchDrums(of, frames, source, output, bent, made, plan.rate) : SGSingStretchMelody(of, frames, source, 0, bent, made, plan.rate);
            // A part that is hardly there in the last beats is not taken down in them as well.
            SGSingBedPlan last = plan;
            const uint64_t ends = (uint64_t)fmin((double)made, SGSingBedPlace(&plan, plan.join) - turns + (double)lead), thins = (uint64_t)fmax(0, SGSingBedPlace(&plan, plan.join - plan.breaks) - turns + (double)lead);
            double low[2] = {0};
            for (uint64_t i = 0; i < ends; i++) low[i >= thins] += bent[0][i] * bent[0][i];
            if (ends <= thins || !thins || low[1] / (double)(ends - thins) < 0.36 * low[0] / (double)thins) last.breaks = 0;
            for (int c = 0; c < 2; c++) {
                SGSingBedBreath breath;
                SGSingBedBreathes(&breath, &last, p, (double)lead - turns);
                float *sum = (float *)kept.mutableBytes + (uint64_t)c * made;
                for (uint64_t i = 0; i < made; i++) sum[i] += SGSingBedBreathOf(&breath, (double)i, bent[c][i]);
            }
        }
        free(piece);
        free(in);
        dispatch_async(sg_queue, ^{
            if (!rides || sg_rideOf != bed || !sg_auto) return;
            sg_ride = out;
            sg_rideKept = piece ? kept : nil;
            sg_rideFrames = made;
        });
    });
}

// Its first beat is there: for the player to show the two.
static void wentOver(void) {
    sg_now = SGSingStemOver;
    NSString *of = sg_underOf;
    onMain(^{
        sg_base = of;
        sg_byHand = NO;
        tell();
    });
}

// The parts a mashup by hand has from the other song: all but the voice, unless set otherwise.
static unsigned partsUnder(void) {
    unsigned parts = (unsigned)SGInt(SGKeyStemParts, kD | kB | kR) & (kV | kD | kB | kR);
    if (!sg_apart) parts = parts & kR ? parts | kD | kB : parts & ~(kD | kB);
    return parts ?: kD | kB | kR;
}

// Its music in and out, and made ready before it is asked for.
static void under(SGSingEnginePlace at) {
    if (!sg_song.known || (sg_now != SGSingStemAlone && sg_now != SGSingStemOver)) return;
    if (sg_auto) {
        if (sg_now == SGSingStemAlone && (double)at.played >= sg_fromRest - 0.05 * sg_rate) wentOver();
        if (sg_now == SGSingStemOver) countTurns(((double)at.played - sg_fromRest) / sg_song.period);
        makeRide(at);
        return;
    }
    // Made for another tempo than the song is told to have by now, its parts would come in on no beat of it.
    if (sg_bed && fabs(sg_bedPlan.period / sg_song.period - 1) > 0.006) {
        SGLog(@"stems: the way to the next song was made for %.1f beats a minute, not %.1f, and is made again", 60 * sg_rate / sg_bedPlan.period, 60 * sg_rate / sg_song.period);
        sg_bed = nil;
    }
    NSString *uri = sg_under ?: sg_now == SGSingStemOver ? nil : sg_likeliest;
    SGSingClip *clip = clipOf(uri);
    if (clip.refined && sg_now == SGSingStemAlone && !sg_underMaking) {
        clip.refined = NO;
        clip->pulse = clip->better;
        clip.modeled = YES;
        clip.half = clipFeltAtHalf(clip);
        if ([sg_underOf isEqualToString:uri]) sg_underOf = nil;   // made again on the better beat
    }
    // The more of this song was heard, the surer its key: what is in hand is made again where that is told otherwise by now.
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (sg_now == SGSingStemAlone && !sg_under && clip.heard && [sg_underOf isEqualToString:uri] && !sg_bed && !sg_bedMaking && !sg_underMaking && now - sg_shiftedAt > 8) {
        sg_shiftedAt = now;
        if (fabs(shiftOf(clip) - sg_shifted) > 0.3) sg_underOf = nil;
    }
    if (sg_rekeys && !sg_underMaking && !sg_bedMaking) {
        sg_rekeys = NO;
        if (clip.heard && [sg_underOf isEqualToString:uri] && fabs(shiftOf(clip) - sg_shifted) > 0.01) sg_underOf = nil, sg_bed = nil;
    }
    BOOL off = ![sg_underOf isEqualToString:uri] || (sg_now == SGSingStemAlone && fabs(sg_underPeriod / sg_song.period - 1) > 0.006);
    if (clip.heard && off) makeUnder(uri, clip);
    if (sg_under && sg_underLoop && [sg_underOf isEqualToString:sg_under] && sg_loop != sg_underLoop && sg_loop.owner != sg_underLoop) {
        BOOL first = sg_now == SGSingStemAlone;
        // It may have been made a while ago, and let go of by the sweep since.
        keep(sg_underLoop);
        sg_underLoop->base.beat = sg_song.beat;
        sg_underLoop->base.period = sg_song.period;
        sg_underLoop->base.from = at.played;
        sg_underLoop->base.generation = at.generation;
        sg_underLoop->base.over = 0;
        sg_overAt = (double)at.played;
        sg_aim = 0;
        if (!first) {
            // Another song under the same voice: on the next bar, over as many beats as was asked for.
            static const double kOver[] = {8, 4, 16, 32, 0.05};   // beats
            NSInteger how = setting(SGKeyStemFade);
            const double bar = 4 * sg_song.period;
            sg_underLoop->base.from = (uint64_t)fmax(0, sg_song.beat + ceil(((double)at.played + 0.05 * sg_rate - sg_song.beat) / bar) * bar);
            sg_underLoop->base.over = (float)(kOver[how < 0 || how > 4 ? 0 : how] * sg_song.period / sg_rate);
        }
        sg_loop = sg_underLoop;
        sg_now = SGSingStemOver;
        atomic_store(&sg_two, true);
        tellHold(sg_engine);
        SGSingEngineSetBase(sg_engine, &sg_loop->base);
        setPaceIn(pacedBy(), first ? 6 : 4);
        if (first) {
            fadeAll(0.6);
            SGSingEngineSetMashFade(sg_engine, kSGSingMashBass, 0.02);
            SGSingEngineSetMashFade(sg_engine, kSGSingMashDrums, 0.02);
            setMask(partsUnder(), 4);
        }
        NSString *of = sg_under;
        onMain(^{
            sg_base = of;
            sg_byHand = YES;
            tell();
        });
        return;
    }
    if (sg_now != SGSingStemOver || sg_under) return;
    if (sg_mask) {
        sg_rests = 0;
        fadeAll(0.4);
        SGSingEngineSetMashFade(sg_engine, kSGSingMashBass, 0.02);
        SGSingEngineSetMashFade(sg_engine, kSGSingMashDrums, 0.02);
        setMask(0, 4);
        return;
    }
    if (SGSingEngineMashNow(sg_engine)) return;
    for (int p = 0; p < kSGSingMashParts; p++) if (SGSingEngineMashShare(sg_engine, p) > 0.001) return;
    alone();
    sg_underOf = nil;   // its beat has slid along with the song
}

static void cross(SGSingEnginePlace at) {
    static BOOL met;
    SGSingTailState tail = SGSingEngineTail(sg_engine);
    if (at.generation == sg_leaves) {
        met = NO;
        return;   // the flush is on its way
    }
    if (tail == kSGSingTailJoined && sg_song.begun && sg_song.known) {
        sg_now = SGSingStemMixed;
        sg_joined = SGSingEngineLoopPlace(sg_engine);
        if (sg_kept_mix >= 0) {
            sg_hand = YES;
            SGSingEngineLoopSings(sg_engine);
            fadeAll(kByHand);
            setMask((unsigned)sg_kept_mix, 4);
            onMain(^{ sg_byHand = YES; });
        }
        SGSingEngineSetMashLead(sg_engine, kMixLead);
        SGLog(@"stems: the next song is in");
        return;
    }
    if (tail == kSGSingTailNone) {
        SGLog(@"stems: the way to the next song ended before it was in");
        double from = sg_soughtAt ? sg_startAt : 0;
        alone();
        begin(at.generation, at.base);
        sg_begins = from;
        return;
    }
    // Until Spotify has landed, what comes in is still the old song.
    if (SGSingEngineLandedIn(sg_engine) != at.generation) return;
    if (sg_startAt > 0) {
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (!sg_soughtAt) {
            // The song is there: sought to where it is best come into, with the way over going on.
            sg_soughtAt = now;
            sg_soughtFrom = at.generation;
            SGSingEngineKeepTail(sg_engine, true);
            double to = sg_startAt;
            onMain(^{ SGKaraokeSeekTo(to); });
            return;
        }
        if (at.generation == sg_soughtFrom) {
            if (now - sg_soughtAt < kSeekWithin) return;
            SGLog(@"stems: Spotify did not go to %.1f s of the next song, so that begins at its beginning", sg_startAt);
            sg_startAt = 0;
        }
        SGSingEngineKeepTail(sg_engine, false);
    }
    if (!sg_song.begun || sg_song.generation != at.generation) {
        begin(at.generation, at.base);
        // The new song from its first frame, or from where it was sought to.
        sg_clock.offset = sg_startAt - (double)at.base / sg_rate;
        sg_clock.generation = at.generation;
        sg_clock.known = YES;
        met = NO;
    }
    take(at);
    // As much as it takes, or as there is to be had: a song Spotify hands over slowly.
    BOOL dry = sg_song.heard >= 3.5 * sg_rate && CFAbsoluteTimeGetCurrent() - sg_moved > 2;
    SGSingClip *clip = clipOf(sg_uri);
    double known = clip.heard ? clip->pulse.period * sg_rate / kSGSingRate : 0;
    // And the bar before it comes in, with a little more, for its voice.
    const double needs = fmax(known ? kHeardKnown : kHeardIn, sg_blend && sg_leads > 0 ? 1.5 * sg_leads + 0.2 : 0);
    if (met || (sg_song.heard < needs * sg_rate && !dry)) return;
    met = YES;
    // Its tempo is known from its clip, told from far more of it: only where its beats are is to be heard.
    BOOL heard = hearQuick(known);
    if (known && !heard) heard = hearQuick(0);
    if (!heard) {
        // No beat yet (it starts with a voice alone, or a pad): it comes in at the old one's tempo, with the first sound of it.
        uint64_t first = 0;
        while (first < sg_song.heard && fabsf(sg_whole[first]) < 0.01f) first++;
        sg_song.known = YES;
        sg_song.beat = (double)(sg_song.from + (first < sg_song.heard ? first : 0));
        sg_song.period = sg_loop->base.period;
        memcpy(sg_song.notes, sg_tailNotes, sizeof sg_tailNotes);
        SGLog(@"stems: no beat to hear in the next song's beginning, so it keeps the last one's");
    }
    meet();
}

static void mix(SGSingEnginePlace at) {
    double place = SGSingEngineLoopPlace(sg_engine), way = (place - sg_joined) / fmax(1 - sg_joined, 0.01);
    BOOL over = SGSingEngineLoopOver(sg_engine);
    if (sg_hurry) {
        sg_rests = 0;
        if (sg_mask) fadeAll(4 * sg_song.period / sg_rate), setMask(0, 4);
    } else {
        // Each at the bar that follows; by hand, only the end is the way's: whatever is left of the old song goes in its last bars.
        unsigned mask = sg_mask;
        for (int p = 0; p < kSGSingMashParts; p++) if (way >= (sg_hand ? startOf(kSGSingMashVocals) : startOf(p))) mask &= ~(1u << p);
        if (mask != sg_mask) {
            if (sg_hand) fadeAll(1.8 * 4 * sg_song.period / sg_rate);
            setMask(mask, 4);
        }
    }
    BOOL left = sg_mask || SGSingEngineMashNow(sg_engine);
    for (int p = 0; p < kSGSingMashParts; p++) left = left || SGSingEngineMashShare(sg_engine, p) > 0.001;
    if (!over && left) return;
    SGLog(@"stems: the next song is alone");
    alone();
    sg_begins = sg_clock.known && sg_clock.generation == at.generation ? fmax(0, secondsAt((double)at.played)) : 0;
}

// The bar as the player draws it, and how far ahead the engine is to be; and the time for the next song, once.
static void keepTime(SGSingEnginePlace at) {
    SGSingStemBar bar = {.mark = -1, .from = fmax(0, sg_begins)};
    double mark = -1, to = 0;
    BOOL crossed = sg_now == SGSingStemCrossing || sg_now == SGSingStemMixed;
    if (crossed) {
        bar.known = YES;
        // By itself it goes on as it was shown; asked for, it is another stretch, and shown as it is.
        BOOL as = sg_how == SGSingLeaveAuto && sg_shown.known && sg_shown.mark > 0 && sg_tail.mark > 0;
        mark = sg_tail.mark, to = sg_tail.to;
        bar.mark = as ? sg_shown.mark : mark;
        bar.to = as ? sg_shown.to : to;
        bar.at = onBar(sg_tail.from + SGSingEngineLoopPlace(sg_engine) * sg_tail.lasts, 0, mark, to, 0, bar.mark, bar.to);
    } else if (sg_clock.known && sg_clock.generation == at.generation && sg_clock.duration > 0) {
        Plan plan = planNow();
        double heard = secondsAt((double)at.played);
        // Sought out of its stretch, the song begins another there; and so it does as the models come in, as there was no mark until then.
        NSInteger how = kindOfMix();
        static NSInteger before = -1, chose = -1;
        const NSInteger chosen = setting(SGKeyStemCross);
        BOOL comes = before == kNoMix && how != kNoMix && chosen == chose;
        before = how, chose = chosen;
        BOOL past = heard > secondsAt(plan.end) + kComes + 3 || (sg_sought && heard > secondsAt(plan.end) - 5);
        sg_sought = NO;
        if (heard < sg_begins - 1 || past || (comes && !sg_auto)) {
            if (sg_auto && sg_now == SGSingStemAlone) alone();
            sg_auto = NO;
            sg_begins = fmax(0, heard < 5 ? 0 : heard);
            sg_stays = 0;
            sg_asked = NO;
            plan = planNow();
        }
        bar.known = YES;
        if (!sg_shown.known || sg_shown.how != how || fabs(sg_shown.begins - sg_begins) > 0.01 || fabs(sg_shown.duration - sg_clock.duration) > 0.5) {
            // From nothing ahead (the first song, one sought in) the mark waits for what the way over takes, rather than go by unused.
            const double ahead = at.ready > at.played ? (at.ready - at.played) / sg_rate : 0, soonest = fmax(0, heard - sg_begins) + fmax(0, kFullAhead - ahead) / kFills + kGetsReady;
            const double alone = windowNow(how).alone * 4 * (sg_song.known ? sg_song.period / sg_rate : 0.5);
            sg_shown.more = sg_auto || !stretched(how) ? 0 : fmax(sg_stays, soonest - alone);
            plan = planNow();
            const double mark = secondsAt(plan.mark) - sg_begins, ends = fmax(1, secondsAt(plan.end) - sg_begins);
            sg_shown.known = YES, sg_shown.how = how, sg_shown.begins = sg_begins, sg_shown.duration = sg_clock.duration;
            sg_shown.mark = plan.marks && mark > 1 ? mark : -1, sg_shown.to = ends;
            sg_shown.since = sg_shown.shownSince = sg_shown.wasTo = 0;
            plan = planNow();
        }
        to = secondsAt(plan.end) - sg_begins;
        mark = plan.marks && secondsAt(plan.mark) > sg_begins ? secondsAt(plan.mark) - sg_begins : -1;
        bar.mark = sg_shown.mark;
        bar.to = sg_shown.to;
        const double gone = heard - sg_begins;
        if (sg_shown.wasTo > 0 && gone > 0 && (fabs(mark - sg_shown.wasMark) > 0.05 || fabs(to - sg_shown.wasTo) > 0.05 || bar.mark != sg_shown.wasShown)) {
            const double shown = onBar(gone, sg_shown.since, sg_shown.wasMark, sg_shown.wasTo, sg_shown.shownSince, sg_shown.wasShown, bar.to);
            sg_shown.since = gone, sg_shown.shownSince = fmin(shown, bar.to);
        }
        if (!sg_shown.wasTo || gone == sg_shown.since) sg_shown.wasMark = mark, sg_shown.wasTo = to, sg_shown.wasShown = bar.mark;
        bar.at = onBar(gone, sg_shown.since, mark, to, sg_shown.shownSince, bar.mark, bar.to);
        // Past the mark with the next song's music still on its way, or a mashup only just begun: it waits at the mark for the way over.
        const BOOL waits = sg_under || blends() || SGSingMashupOverNear(sg_likeliest) >= 0.1;
        sg_late = bar.mark > 0 && plan.marks && !sg_asked && (sg_auto ? sg_late : waits && (double)at.played >= plan.mark && stretched(how));
        if (sg_late) bar.at = sg_auto ? fmax(bar.at, bar.mark) : bar.mark;
        // To the end of the stretch and a window more, but never into the song Spotify has after this one.
        double ahead = fmin(at.played + fmin(kMostAhead * sg_rate, fmax(plan.end + 2.5 * sg_rate - at.played, 28 * sg_rate)), plan.last + 4 * sg_rate) - at.played;
        SGSingEngineSetMashLead(sg_engine, ahead / sg_rate);
        const double barOf = 4 * sg_song.period, now = (double)at.played;
        const BOOL mash = mashed();
        BOOL rush = atomic_load(&sg_rush) && (sg_now == SGSingStemAlone || mash) && !sg_auto;
        BOOL may = atomic_load(&sg_may) && (plan.marks || rush) && (!sg_asked || rush) && (!sg_under || sg_auto || mash) && (rush || !mash || !atomic_load(&sg_faded)) && (rush || plan.end < plan.last + sg_rate);
        if (may && !sg_auto && (sg_now == SGSingStemAlone || mash) && sg_song.known && blends() && (rush || now > plan.mark - 12 * sg_rate)) {
            // At the mark this song plays on, and the next one's music comes in under its voice. Where that is in hand only after the mark
            // was gone by, it does from here on, as if asked for now: a stretch of its own, or what is left of the song.
            BOOL own = rush || now > plan.mark + 0.5 * barOf;
            double from = sg_song.beat + ceil((now + 0.15 * sg_rate - sg_song.beat) / barOf) * barOf;
            if (!own && plan.mark > now + 0.15 * sg_rate) from = plan.mark;
            int phase = -1;
            if (mash) {
                // Out of a mashup by hand it goes over to the song whose music is there already, on from where that is: from the mark, or once
                // the mashup has been heard for a while. Its bar is picked ahead, for the way over to be made to go on from it.
                if (sg_aim <= now + 0.1 * sg_rate) {
                    double soonest = fmax(now + 3.5 * sg_rate, rush ? 0 : sg_overAt + kLeastMash * sg_rate);
                    sg_aim = sg_song.beat + ceil((soonest - sg_song.beat) / barOf) * barOf;
                    if (!rush && plan.mark > sg_aim) sg_aim = plan.mark;
                }
                from = sg_song.beat + round((sg_aim - sg_song.beat) / barOf) * barOf;
                own = own || from > plan.mark + 0.5 * barOf;
                const int beats = (int)lround(sg_loop->base.beats);
                phase = (int)(llround((from - sg_loop->base.beat) / sg_loop->base.period) % beats);
                if (phase < 0) phase += beats;
            }
            const int least = (int)ceil((readyIn() + 0.9) * sg_rate / barOf), room = (int)floor((plan.last - from) / barOf + 0.02);
            int bars = (int)round((plan.end - from) / barOf);
            if (rush) bars = (int)ceil(kRushed * sg_rate / barOf);
            // Late, it ends where it was to all the same, where that is not too near by now; or with the phrase after that.
            for (const int phrase = windowNow(how).phrase; own && !rush && bars < MAX(4, least);) bars += phrase;
            bars = MIN(MAX(bars, MAX(3, least)), room);
            if (sg_bed && abs(sg_bedBars - bars) <= (rush ? 2 : 1) && sg_bedBars <= room) bars = sg_bedBars;
            if (bars >= 3 && bars * barOf > (readyIn() + 0.8) * sg_rate) {
                if (!sg_bed || sg_bedBars != bars || (mash ? !sg_bedPlan.on || sg_bedPlan.phase != phase : sg_bedPlan.on)) {
                    makeBed(bars, phase, from, from - now < 4 * sg_rate);
                } else if (at.ready > at.played + (uint64_t)(kLeastUnder * sg_rate) && from - now < 3 * sg_rate) {
                    goOver(from, rush ? "asked for" : own ? "late" : "at its mark");
                    // Begun after its mark, it is shown as from there.
                    if (!rush && from > plan.mark + 0.1 * barOf) sg_late = YES;
                    if (rush) {
                        double shown = fmax(0.1, secondsAt(from) - sg_begins);
                        sg_shown.mark = shown, sg_shown.to = shown + (sg_autoEnd - from) / sg_rate;
                    }
                    sg_asked = NO;
                }
            }
            may = NO;
        }
        // The next song asked for ahead of where the two part. With none of its music to be had it is that song itself that comes in at the
        // mark; while its music is on its way that is waited for, to the end and a little past it.
        NSString *goes = sg_goesTo ?: (mash ? sg_under : nil);
        double near = SGSingMashupOverNear(goes ?: sg_likeliest), until = stretched(how) ? plan.end + (near >= 0.1 ? kComes : 0) * sg_rate : plan.end - (kGetsReady + 3) * sg_rate;
        double asks = sg_auto ? sg_autoEnd - readyIn() * sg_rate : near < 0 ? fmin(plan.mark - kGetsReady * sg_rate, plan.end - (kGetsReady + 3) * sg_rate) : until;
        const char *why = NULL;
        if (may && !rush && atomic_load(&sg_canCross) && now > asks) {
            sg_asked = YES;
            SGLog(@"stems: %.1f s before its %@, the next song is asked for", ((sg_auto ? sg_autoEnd : plan.mark) - now) / sg_rate, sg_auto ? @"end" : @"mark");
            onMain(^{ SGSingMashupGoTo(goes, SGSingLeaveAuto); });
        } else if (mash && !sg_auto && !sg_asked && plan.marks && now > plan.last - 2 * sg_rate) {
            why = "the song ends in a mashup";
        } else if (sg_auto && !sg_asked && now > sg_autoEnd + barOf) {
            why = "too little of its voice is separated";
        } else if (plan.marks && !sg_auto && !sg_asked && !sg_under && sg_now == SGSingStemAlone && stretched(how) && now > until) {
            // Whatever kept the two from going together, the bar's end is the next song's.
            why = !sg_song.known ? "no beat is heard" : !blends() ? "none of the next song's music is in hand" : "too little is separated ahead";
        }
        if (why) {
            sg_asked = YES;
            SGLog(@"stems: at its end with nothing to go over with (%s, %.1f s ahead): the next song begins", why, ((double)at.ready - now) / sg_rate);
            onMain(^{ SGSingMashupGoTo(goes, SGSingLeaveAuto); });   // which is a skip like any other where there is nothing to leave with
        }
    }
    if (sg_song.known) SGSingEngineSetGrid(sg_engine, sg_song.generation, sg_song.beat, sg_song.period);
    os_unfair_lock_lock(&sg_barLock);
    if (bar.known || crossed) sg_bar = bar;
    BOOL loop = crossed;
    sg_pulse = (__typeof__(sg_pulse)){sg_song.known && sg_now != SGSingStemCrossing, sg_song.generation, sg_song.beat, sg_song.period, sg_rate};
    if (bar.known) {
        sg_barRuns.loop = loop;
        sg_barRuns.late = !loop && sg_late;
        sg_barRuns.goes = sg_auto;
        sg_barRuns.generation = at.generation;
        sg_barRuns.from = loop ? sg_tail.from : sg_clock.offset - sg_begins;
        sg_barRuns.lasts = sg_tail.lasts;
        sg_barRuns.rate = sg_rate;
        sg_barRuns.mark = mark;
        sg_barRuns.to = to;
        sg_barRuns.since = loop ? 0 : sg_shown.since;
        sg_barRuns.shownSince = loop ? 0 : sg_shown.shownSince;
    }
    os_unfair_lock_unlock(&sg_barLock);
}

static void tick(void) {
    if (!sg_engine) return;
    sweep();
    SGSingEnginePlace at = SGSingEngineWhere(sg_engine);
    if (SGSingEngineRate(sg_engine) != sg_rate) {
        // Another output at another rate: all that was kept is the old one's.
        say(0, YES);
        return;
    }
    if (sg_now == SGSingStemCrossing) {
        cross(at);
        if (sg_now == SGSingStemCrossing && sg_blend) countTurns(SGSingBedBeat(&sg_bedPlan, SGSingEngineLoopPlace(sg_engine) * (double)sg_loop->base.frames - sg_bedEntry));
        keepTime(at);
        say(sg_song.begun && sg_song.generation == at.generation ? fmin(0.99, sg_song.heard / (kHeardIn * sg_rate)) : 0, NO);
        return;
    }
    if (!sg_song.begun || at.generation != sg_song.generation) {
        // A seek, or a song with nothing to go over from.
        if (sg_now != SGSingStemAlone || sg_auto) alone();
        begin(at.generation, MAX(at.base, MIN(at.played, at.ready)));
        sg_asked = NO;
        sg_sought = YES;
        if (sg_opens > 0 && sg_opened) sg_begins = sg_opens, sg_opens = 0, sg_shown.known = NO;
        sg_moved = CFAbsoluteTimeGetCurrent();
    }
    if (sg_opens > 0) {
        // Once Spotify is there: a seek before that is lost. A song that followed on by itself says nothing of it, and is there.
        const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (now > sg_opensBy || sg_now != SGSingStemAlone) {
            sg_opens = 0;
        } else if (!sg_opened && (SGSingEngineLandedIn(sg_engine) == at.generation || now > sg_opensBy - kOpensWithin + 1)) {
            const double to = sg_opens;
            sg_opened = YES;
            sg_opensBy = now + kSeekWithin;
            onMain(^{ SGKaraokeSeekTo(to); });
        }
    }
    take(at);
    BOOL first = !sg_song.known && sg_song.heard >= kHeardIn * sg_rate;
    if (first && sg_song.looks == 0) {
        // Heard again a little later, where there was nothing to hear yet.
        if (hearQuick(knownPeriod()) || hearQuick(0)) hearByModel();
        else if (++sg_song.misses < kMisses) sg_song.heard = 0, sg_song.from = sg_song.keptTo;
        else keepNoBeat();
    } else if (sg_song.known && !sg_song.modeled && !sg_song.again && !knownPeriod() && sg_now == SGSingStemAlone && !sg_auto && sg_song.total >= kHeardMore * sg_rate) {
        // Out of its first seconds a step of three can be taken for the beat: with whole bars to go by it is told again, where the model is still at it.
        sg_song.again = YES;
        hearQuick(0);
    } else if (sg_song.known && !sg_song.looks && sg_song.total >= kHeardAgain * sg_rate) {
        sg_song.looks++;
        // In a mix the loop goes by the tempo it was made for: another one is only taken up alone.
        if (sg_now == SGSingStemAlone) hearByModel();
        else settle(), slideLoop();
    } else if (sg_song.known && sg_song.keptTo - sg_song.settled >= kSettles * sg_rate) {
        settle();
        slideLoop();
    }
    if (sg_now == SGSingStemMixed) mix(at);
    under(at);
    // Ready to go over: a beat, the clock, and enough of the song ahead to play on with. With the next one's music under it that is no
    // more than its voice for the while until that song is asked for.
    BOOL here = sg_song.known && sg_clock.known && sg_clock.generation == at.generation;
    double least = sg_auto ? 0.8 : fmax(kLeastAhead, kLeastShared + 0.3 + 4 * sg_song.period / sg_rate), ahead = at.ready > at.played ? (at.ready - at.played) / sg_rate : 0;
    SGSingEngineSetAsideAhead(sg_engine, (sg_under && !sg_auto) || (sg_now == SGSingStemAlone && !clipOf(sg_likeliest).heard) ? 2 : kLeastAhead + 1);
    BOOL can = here && (sg_now == SGSingStemAlone ? !sg_auto : sg_now == SGSingStemOver && sg_auto) && ahead > least;
    atomic_store(&sg_canCross, can);
    atomic_store(&sg_near, can ? 1 : (float)fmin(ahead / least, sg_song.known ? 0.98 : 0.9));
    keepTime(at);
    // With the models still on their way nothing is told apart for a while: the song plays, and the rest comes when they do.
    say(sg_song.known ? 1 : fmin(0.99, sg_song.heard / (kHeardIn * sg_rate)), NO);
}

#pragma mark - on and off

static void letGo(void) {
    if (sg_timer) dispatch_source_cancel(sg_timer);
    sg_timer = nil;
    if (sg_engine) {
        alone();
        SGSingEngineSetMash(sg_engine, false);
        SGSingEngineSetSpeed(sg_engine, 1);
        SGSingEngineSetTrim(sg_engine, 1, 3);
        for (int p = 0; p < kSGSingMashParts; p++) SGSingEngineSetMashVolume(sg_engine, p, 1);
        SGSingEngineSetAside(sg_engine, nil);
    }
    sg_underLoop = sg_bed = nil;
    sg_underOf = sg_likeliest = nil;
    atomic_store(&sg_canCross, false);
    os_unfair_lock_lock(&sg_barLock);
    sg_bar = (SGSingStemBar){0};
    sg_pulse.known = NO;
    os_unfair_lock_unlock(&sg_barLock);
    memset(&sg_clock, 0, sizeof sg_clock);
    sg_shown.known = NO;
    if (sg_engine) SGSingEngineSetMashLead(sg_engine, 0);
    free(sg_whole);
    free(sg_rest);
    free(sg_sheet);
    sg_whole = sg_rest = NULL, sg_sheet = NULL;
    memset(&sg_song, 0, sizeof sg_song);
    SGSingBeatModelRelease();
}

void SGSingMashupStart(SGSingEngine *engine, NSString *track) {
    if (sg_state != SGSingMashupOff || !engine) return;
    if (!sg_queue) sg_queue = dispatch_queue_create("spotifyglass.stems", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    sg_state = SGSingMashupGathering;
    sg_phase = SGSingStemAlone;
    sg_progress = 0;
    sg_failed = sg_byHand = NO;
    BOOL apart = SGStagePartsApart();
    sg_fourParts = apart;
    sg_mixes = engine;
    sg_parts = sg_off = sg_next = sg_lies = sg_gone = 0;
    sg_solo = 0;
    sg_fader = 0, sg_speed = 1;
    atomic_store(&sg_faded, false);
    for (int p = 0; p < kSGSingMashParts; p++) sg_volumes[p] = 1;
    sg_playing = track;
    sg_base = nil;
    SGSingEngineSetMashSolo(engine, -1);
    NSUInteger run = ++sg_run;
    dispatch_async(sg_queue, ^{
        letGo();
        sg_running = run;
        sg_engine = engine;
        sg_rate = SGSingEngineRate(engine);
        sg_uri = track;
        sg_howKept = -1;
        sg_window.known = NO;
        sg_stays = 0, sg_staysOn = NO;
        sg_apart = apart;
        sg_sheet = calloc(1, sizeof *sg_sheet);
        sg_tonesOf = nil;
        SGSingEngineSetTrim(engine, 1, 6);
        sg_moved = CFAbsoluteTimeGetCurrent();
        sg_begins = -1;   // from where it is, at the clock's first word
        sg_whole = malloc((size_t)((kHeardMost + 1) * sg_rate) * sizeof(float));
        sg_rest = malloc((size_t)((kHeardMost + 1) * sg_rate) * sizeof(float));
        BOOL made = sg_whole && sg_rest;
        if (!made) {
            say(0, YES);
            return;
        }
        SGSingEngineSetMash(engine, true);
        SGSingEngineMashFrom(engine, 0);   // as sung from here on, whatever the mix was
        SGSingEngineSetHeldSnap(engine, gridBeats(), SGHidden(SGKeyStemRestore));
        sg_keySet = setting(SGKeyStemKey), sg_partsSet = partsUnder(), sg_recipeSet = setting(SGKeyStemRecipe);
        sg_timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, sg_queue);
        // repeats: what the engine has separated and played is only there to be read; ends with the stem mode (letGo)
        dispatch_source_set_timer(sg_timer, DISPATCH_TIME_NOW, (uint64_t)(kEvery * NSEC_PER_SEC), (uint64_t)(kEvery / 5 * NSEC_PER_SEC));
        dispatch_source_set_event_handler(sg_timer, ^{ tick(); });
        dispatch_resume(sg_timer);
    });
    tell();
}

void SGSingMashupStop(void) {
    if (sg_state == SGSingMashupOff) return;
    sg_state = SGSingMashupOff;
    sg_phase = SGSingStemAlone;
    sg_parts = sg_off = sg_next = sg_lies = sg_gone = 0;
    sg_solo = 0;
    sg_base = nil;
    sg_likely = nil;
    sg_fetches = sg_frugal = NO;
    atomic_store(&sg_rush, false);
    @synchronized (clips()) {
        [clips() removeAllObjects];
    }
    sg_run++;
    dispatch_async(sg_queue, ^{
        sg_opens = 0;
        letGo();
        // The last loop goes once the render has faded it out; while Spotify is paused, with the next start.
        for (int s = 1; s <= 3; s++) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * s * NSEC_PER_SEC), sg_queue, ^{ if (sg_engine && !sg_timer) sweep(); });
    });
    tell();
}

void SGSingMashupClock(double heard, double duration) {
    if (sg_state == SGSingMashupOff || heard < 0 || duration <= 0) return;
    dispatch_async(sg_queue, ^{
        if (!sg_engine || !sg_timer) return;
        SGSingEnginePlace at = SGSingEngineWhere(sg_engine);
        // Told once for each stretch of sound without a break: from there on what has played is a better clock than Spotify's, whose
        // word of what is held ahead can be seconds off.
        if (!sg_clock.known || sg_clock.generation != at.generation) sg_clock.offset = heard - at.played / sg_rate;
        sg_clock.known = YES;
        sg_clock.generation = at.generation;
        sg_clock.duration = duration;
        if (sg_begins < 0) sg_begins = heard < 5 ? 0 : heard;
    });
}

void SGSingMashupHurry(BOOL on) { atomic_store(&sg_rush, on); }

BOOL SGSingMashupLeave(SGSingLeave how) {
    if (how == SGSingLeaveNow || !atomic_load(&sg_canCross)) return NO;
    __block BOOL left = NO;
    dispatch_sync(sg_queue, ^{
        // With no wait for the new song's sound there is nothing to cover.
        if (!sg_engine || !sg_timer || !(sg_now == SGSingStemAlone ? !sg_auto : sg_now == SGSingStemOver && sg_auto) || !atomic_load(&sg_may)) return;
        SGSingEnginePlace at = SGSingEngineWhere(sg_engine);
        if (at.generation != sg_song.generation) return;
        take(at);
        double joins = 0;
        BOOL both = sg_auto;
        SGSingLoop *tail = both ? restOfBoth(at, &joins) : restOfSong(at, how, &joins);
        if (!tail) {
            SGLog(@"stems: not enough of the song ahead to go over with, so the next song starts as ever");
            return;
        }
        sg_loudOf = loudness(sg_rest, sg_song.heard);
        memcpy(sg_tailNotes, sg_song.notes, sizeof sg_tailNotes);
        sg_leaves = at.generation;
        sg_leftUri = sg_uri;
        sg_loop = tail;
        sg_now = SGSingStemCrossing;
        sg_how = how;
        sg_hand = sg_hurry = sg_auto = NO;
        sg_blend = both;
        sg_under = nil;
        sg_song.begun = NO;
        sg_leads = both ? leadNext() : 0;
        sg_startAt = both ? startNext() - sg_leads : 0;
        sg_soughtAt = 0;
        atomic_store(&sg_canCross, false);
        // Before the flush that follows: the next song is waited for, with this one over the wait.
        atomic_store(&sg_two, true);
        tellHold(sg_engine);
        SGSingEngineSetBase(sg_engine, &tail->base);
        SGSingEngineSetMashOff(sg_engine, 0);
        SGSingEngineArmTail(sg_engine, joins);
        left = YES;
        SGLog(@"stems: %.0f bars of this song play on, the next one comes in %.1f s from now at the soonest", tail->base.beats / 4,
              fmax(0, tail->base.beat + joins * tail->base.frames - at.played) / sg_rate);
        onMain(^{
            sg_phase = SGSingStemCrossing;
            sg_byHand = NO;
            sg_off = 0;
            sg_base = sg_playing;
            tell();
        });
    });
    return left;
}

static NSMutableDictionary<NSString *, SGSingOutline *> *sg_known;   // main's copy of sg_outlines

static void keepOutline(NSString *uri, SGSingOutline *outline) {
    if (!sg_known || sg_known.count > 200) sg_known = [NSMutableDictionary dictionary];
    sg_known[uri] = outline;
    if (outline.bpm > 0) keepTold(uri, outline.bpm, outline.key);
    dispatch_async(sg_queue, ^{
        if (!sg_outlines || sg_outlines.count > 200) sg_outlines = [NSMutableDictionary dictionary];
        sg_outlines[uri] = outline;
    });
}

// A song that was just begun goes on from some bars before its beat drops, rather than from its first second. Not one that came in out of a
// way over, which is where it is to be.
static BOOL opensNow(void) { return sg_phase == SGSingStemAlone || sg_phase == SGSingStemOver; }

static void openSong(NSString *track) {
    NSInteger how = setting(SGKeyStemCross);
    if (!track || !opensNow() || !stretched(how) || setting(SGKeyStemStart) != 0) return;
    const CFAbsoluteTime began = CFAbsoluteTimeGetCurrent();
    const NSUInteger run = sg_run;
    __block BOOL gone = NO;
    void (^go)(double) = ^(double at) {
        if (gone || at < 5 || run != sg_run || sg_state == SGSingMashupOff || !opensNow() || ![sg_playing isEqualToString:track] || CFAbsoluteTimeGetCurrent() - began > kOpensWithin) return;
        gone = YES;
        SGLog(@"stems: the song begins at %.1f s, some bars before its beat drops", at);
        dispatch_async(sg_queue, ^{
            sg_opens = at;
            sg_opened = NO;
            sg_opensBy = CFAbsoluteTimeGetCurrent() + kOpensWithin;
        });
    };
    SGSingOutline *known = sg_known[track];
    if (known) {
        go(known.opens);
        return;
    }
    SGSingFindStart(track, ^(SGSingOutline *outline) {
        keepOutline(track, outline);
        go(outline.opens);
    });
}

void SGSingMashupSongBegan(uint64_t position, double seconds, NSString *track) {
    if (sg_state == SGSingMashupOff) return;
    sg_playing = track;
    if (sg_phase == SGSingStemAlone && sg_off) sg_off = 0, tellHold(sg_mixes);
    dispatch_async(sg_queue, ^{
        if (![sg_uri isEqualToString:track]) sg_howKept = -1, sg_window.known = NO, sg_stays = 0, sg_staysOn = NO;
        sg_uri = track;
        sg_under = nil;
        sg_opens = 0;
        if (sg_engine && sg_now == SGSingStemAlone) sg_begins = 0, sg_asked = NO, SGSingEngineSetMashOff(sg_engine, 0);
        if (!sg_engine || !sg_timer || sg_now == SGSingStemCrossing) return;
        SGSingEnginePlace at = SGSingEngineWhere(sg_engine);
        // A skip's or a seek's new sound is begun already; this is a song that follows on from the last without a break.
        if (!sg_song.begun || at.generation != sg_song.generation || position < sg_song.start + (uint64_t)(3 * sg_rate)) return;
        if (sg_now != SGSingStemAlone || sg_auto) alone();
        begin(at.generation, MAX(position, at.base));
        sg_begins = 0;
        // Its first frame is at `position`; how long it is comes with the clock's next word.
        sg_clock.offset = -(double)position / sg_rate;
        sg_clock.generation = at.generation;
        sg_clock.known = YES;
    });
    if (seconds < kJustBegun) openSong(track);
    tell();
}

#pragma mark - the clips

static void fetchNext(void) {
    if (sg_fetches || sg_state == SGSingMashupOff) return;
    NSString *uri = nil;
    @synchronized (clips()) {
        for (NSString *likely in sg_likely) if (!uri && !clips()[likely]) uri = likely;
        // The three likeliest at most: each is some 25 MB.
        for (NSString *kept in clips().allKeys) if (![sg_likely containsObject:kept] && ![kept isEqualToString:sg_base] && ![kept isEqualToString:sg_playing]) [clips() removeObjectForKey:kept];
    }
    if (!uri) return;
    sg_fetches = YES;
    NSUInteger run = sg_run;
    void (^over)(void) = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            if (run != sg_run) return;
            sg_fetches = NO;
            if (sg_state != SGSingMashupOff) tell();
            fetchNext();
        });
    };
    SGSingFetchClip(uri, ^(SGSingClip *clip) {
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL on = run == sg_run && sg_state != SGSingMashupOff && sg_mixes;
            if (on || !clip) {
                @synchronized (clips()) {
                    clips()[uri] = clip ?: (id)NSNull.null;
                }
            }
            if (!on || !clip) {
                over();
                return;
            }
            // With a finger waiting for it, as much as makes a loop; else as much as there is, for a longer one.
            if ([uri isEqualToString:sg_waitsFor] || atomic_load(&sg_rush)) [clip keepTo:kWaitedFor];
            [clip separateOn:sg_mixes done:^{
                dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                    if (!clip.failed) [clip hear];
                    if (clip.heard && !clip.modeled) clip.half = clipFeltAtHalf(clip);
                    over();
                });
            }];
        });
    });
}

// Where the next song is best come into, once for each: a little into this one, when the lyrics' sources have been told that song's name.
static void findStart(NSString *uri) {
    static NSMutableSet<NSString *> *found;
    if (!uri || [found containsObject:uri]) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kNamedAfter * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (sg_state == SGSingMashupOff || ![sg_likely.firstObject isEqualToString:uri] || [found containsObject:uri]) return;
        if (!found || found.count > 200) found = [NSMutableSet set];
        [found addObject:uri];
        SGSingFindStart(uri, ^(SGSingOutline *outline) { keepOutline(uri, outline); });
    });
}

void SGSingMashupClips(NSArray<NSString *> *uris) {
    if (sg_frugal && uris.count > 1) uris = @[uris.firstObject];
    if (sg_state == SGSingMashupOff || [uris isEqualToArray:sg_likely]) return;
    sg_likely = [uris copy];
    NSString *first = uris.firstObject;
    dispatch_async(sg_queue, ^{ sg_likeliest = first; });
    findStart(first);
    fetchNext();
}

BOOL SGSingMashupShed(void) {
    if (sg_state == SGSingMashupOff || sg_frugal) return NO;
    sg_frugal = YES;
    BOOL any = NO;
    @synchronized (clips()) {
        for (NSString *kept in clips().allKeys) {
            if ([kept isEqualToString:sg_likely.firstObject] || [kept isEqualToString:sg_base] || clips()[kept] == NSNull.null) continue;
            [clips() removeObjectForKey:kept];
            any = YES;
        }
    }
    if (sg_likely.count > 1) sg_likely = @[sg_likely.firstObject];
    return any;
}

double SGSingMashupOverNear(NSString *uri) {
    if (!uri) return 0;
    @synchronized (clips()) {
        id clip = clips()[uri];
        if (!clip) return 0;
        if (![clip isKindOfClass:SGSingClip.class] || ((SGSingClip *)clip).failed) return -1;
        return 0.1 + 0.88 * ((SGSingClip *)clip).progress;
    }
}

void SGSingMashupOver(NSString *uri) {
    if (sg_state == SGSingMashupOff || !sg_queue) return;
    sg_waitsFor = uri;
    if (uri && ![sg_likely containsObject:uri]) SGSingMashupClips(@[uri]);
    dispatch_async(sg_queue, ^{
        if (sg_auto && uri && [uri isEqualToString:sg_goesTo]) return;   // on the way to it already
        // The one that plays whole again near its mark or past it: it has another stretch from here on, rather than being left at once.
        if (!uri && (sg_auto || sg_under) && sg_clock.known && sg_song.known) {
            const double now = (double)SGSingEngineWhere(sg_engine).played;
            if (sg_auto || now > planNow().mark - 4 * sg_rate) sg_begins = fmax(0, secondsAt(now)), sg_shown.known = NO, sg_late = NO;
        }
        if (sg_auto) {
            // A hand on it: this song plays on, and is not left at this mark any more.
            if (sg_now == SGSingStemAlone) alone();
            sg_auto = NO;
            sg_goesTo = nil;
            sg_asked = uri == nil;
            sg_rests = 0;
        }
        if (uri && !sg_under) sg_asked = NO;
        if (uri && sg_under && ![uri isEqualToString:sg_under]) sg_overAt = (double)SGSingEngineWhere(sg_engine).played, sg_aim = 0, sg_bed = nil;
        if (sg_now == SGSingStemAlone || sg_now == SGSingStemOver) sg_under = uri;
    });
}

SGSingMashupState SGSingMashupNow(void) { return sg_state; }
SGSingStemPhase SGSingMashupPhase(void) { return sg_phase; }
double SGSingMashupProgress(void) { return fmin(1, sg_progress); }
BOOL SGSingMashupFailed(void) { return sg_failed; }
BOOL SGSingMashupCanCross(void) { return sg_state != SGSingMashupOff && atomic_load(&sg_canCross); }
double SGSingMashupNear(void) { return SGSingMashupCanCross() ? 1 : fmin(0.98, atomic_load(&sg_near)); }
NSString *SGSingMashupBaseTrack(void) { return sg_base; }
NSString *SGSingMashupGoingTo(void) { return sg_going; }

SGSingStemBar SGSingMashupBar(void) {
    os_unfair_lock_lock(&sg_barLock);
    SGSingStemBar bar = sg_bar;
    __typeof__(sg_barRuns) runs = sg_barRuns;
    os_unfair_lock_unlock(&sg_barLock);
    if (!bar.known || !sg_mixes || runs.rate <= 0) return bar;
    if (runs.loop) {
        bar.at = onBar(runs.from + SGSingEngineLoopPlace(sg_mixes) * runs.lasts, runs.since, runs.mark, runs.to, runs.shownSince, bar.mark, bar.to);
    } else {
        SGSingEnginePlace now = SGSingEngineWhere(sg_mixes);
        if (now.generation == runs.generation) bar.at = onBar(now.played / runs.rate + runs.from, runs.since, runs.mark, runs.to, runs.shownSince, bar.mark, bar.to);
        if (runs.late) bar.at = runs.goes ? fmax(bar.at, bar.mark) : bar.mark;
    }
    bar.at = fmax(0, fmin(bar.at, bar.to));
    return bar;
}

BOOL SGSingMashupBeat(double *period, double *next) {
    os_unfair_lock_lock(&sg_barLock);
    __typeof__(sg_pulse) pulse = sg_pulse;
    os_unfair_lock_unlock(&sg_barLock);
    if (!pulse.known || !sg_mixes || pulse.period < 1 || pulse.rate <= 0) return NO;
    SGSingEnginePlace now = SGSingEngineWhere(sg_mixes);
    if (now.generation != pulse.generation) return NO;
    double beats = ((double)now.played - pulse.beat) / pulse.period;
    *period = pulse.period / pulse.rate / SGSingEnginePace(sg_mixes);
    *next = (ceil(beats) - beats) * *period;
    return YES;
}

void SGSingMashupSeek(double seconds) {
    if (sg_state == SGSingMashupOff || sg_phase != SGSingStemAlone) return;
    dispatch_async(sg_queue, ^{
        os_unfair_lock_lock(&sg_barLock);
        double at = onBar(seconds, sg_barRuns.shownSince, sg_bar.mark, sg_bar.to, sg_barRuns.since, sg_barRuns.mark, sg_barRuns.to);
        os_unfair_lock_unlock(&sg_barLock);
        double to = fmax(0, sg_begins + at);
        if (sg_begins < 0) return;
        onMain(^{ SGKaraokeSeekTo(to); });
    });
}

double SGSingMashupShare(void) {
    if (!sg_mixes || sg_phase == SGSingStemAlone) return 1;
    // By how much of a song each part is to the ear.
    static const double kOf[kSGSingMashParts] = {0.36, 0.24, 0.16, 0.24};
    double sum = 0;
    for (int p = 0; p < kSGSingMashParts; p++) {
        const double other = sg_phase == SGSingStemMixed ? 1 - SGSingEngineMashShare(sg_mixes, p) : sg_next >> p & 1 ? 1 : sg_lies >> p & 1 ? 0.25 : 0;
        sum += kOf[p] * (1 - other);
    }
    const double fader = SGSingMashupFader();
    // On the way over a song only ever becomes less of what is heard, whatever is counted as the one comes in for the other.
    if (sg_going && fader == 0 && !sg_byHand) return sg_leastShare = fmin(sg_leastShare, sum);
    return fader < 0 ? sum + (1 - sum) * -fader : sum * (1 - fader);
}

int SGSingMashupWill(SGSingMixPart part) { return sg_will[part]; }
BOOL SGSingMashupLies(SGSingMixPart part) { return sg_lies >> part & 1; }
BOOL SGSingMashupGone(SGSingMixPart part) { return sg_gone >> part & 1; }

BOOL SGSingMashupHeard(float song[kSGSingMixParts], float other[kSGSingMixParts]) {
    return sg_mixes && sg_state != SGSingMashupOff && SGSingEngineReadHeard(sg_mixes, song, other);
}

// The mark goes further on by another stretch of the song alone, or away with none to be had; a way over that is about to begin is given up.
void SGSingMashupStay(void) {
    if (sg_state == SGSingMashupOff || !sg_queue) return;
    dispatch_async(sg_queue, ^{
        if (!sg_engine || sg_now != SGSingStemAlone || sg_begins < 0) return;
        if (sg_auto) alone();
        const NSInteger how = kindOfMix();
        const double bar = 4 * (sg_song.known ? sg_song.period / sg_rate : 0.5), by = fmax(windowNow(how).alone * bar, 16);
        const Plan plan = planNow();
        if (stretched(how) && secondsAt(plan.end) + by < secondsAt(plan.last) + 1) sg_stays = sg_shown.more + by;
        else sg_staysOn = YES;
        sg_bed = nil;
        sg_shown.known = NO, sg_late = NO, sg_asked = NO;
        SGLog(@"stems: told to stay at its mark: %@", sg_staysOn ? @"to the song's end" : @"for another stretch");
    });
}

BOOL SGSingMashupPartOn(SGSingMixPart part) { return !(sg_off >> part & 1); }

void SGSingMashupSetPartOn(SGSingMixPart part, BOOL on) {
    if (!sg_mixes || sg_phase != SGSingStemAlone || (!on && !SGSingMashupHasPart(part))) return;
    unsigned bits = 1u << part;
    if (!sg_fourParts && part == SGSingMixMelody) bits |= kD | kB;
    sg_off = on ? sg_off & ~bits : sg_off | bits;
    SGSingEngineSetMashOff(sg_mixes, sg_off);
    tellHold(sg_mixes);
    tell();
}

float SGSingMashupVolume(SGSingMixPart part) { return sg_volumes[part]; }

void SGSingMashupSetVolume(SGSingMixPart part, float volume) {
    if (!sg_mixes || !SGSingMashupHasPart(part)) return;
    volume = fmaxf(0, fminf(volume, 1));
    // What the model does not tell apart is in the melody, and as loud as that.
    for (int p = 0; p < kSGSingMashParts; p++) {
        if (p != (int)part && (sg_fourParts || part != SGSingMixMelody || p == kSGSingMashVocals)) continue;
        sg_volumes[p] = volume;
        SGSingEngineSetMashVolume(sg_mixes, p, volume);
    }
    tellHold(sg_mixes);
}

BOOL SGSingMashupFades(void) { return sg_mixes && sg_phase == SGSingStemOver && sg_byHand; }
double SGSingMashupFader(void) { return SGSingMashupFades() ? sg_fader : 0; }

void SGSingMashupSetFader(double place) {
    if (!SGSingMashupFades()) return;
    sg_fader = fmax(-1, fmin(place, 1));
    atomic_store(&sg_faded, sg_fader != 0);
    SGSingEngineSetFader(sg_mixes, (float)sg_fader);
}

double SGSingMashupSpeed(void) { return sg_speed; }

void SGSingMashupSetSpeed(double speed) {
    if (!sg_mixes || !SGSingEngineGlides(sg_mixes)) return;
    sg_speed = fmax(0.8, fmin(speed, 1.2));
    SGSingEngineSetSpeed(sg_mixes, sg_speed);
}

double SGSingMashupPace(void) { return sg_mixes && sg_state != SGSingMashupOff ? SGSingEnginePace(sg_mixes) : 1; }

double SGSingMashupShifted(void) {
    __block double by = 0;
    // With one song alone, what the next one's music in hand is.
    if (sg_queue && sg_state != SGSingMashupOff) dispatch_sync(sg_queue, ^{ by = sg_now == SGSingStemMixed || (sg_now == SGSingStemAlone && ![sg_underOf isEqualToString:sg_likeliest]) ? 0 : sg_underPlan.shift; });
    return by;
}

int SGSingMashupMatch(NSString *uri) {
    const SGSingSongFacts mine = SGSingFactsOf(sg_playing), other = SGSingFactsOf(uri);
    return SGSingMatch((SGSingPair){mine.key, other.key, mine.bpm, other.bpm, false});
}

void SGSingMashupLearn(NSString *uri, void (^done)(void)) {
    SGSingFindFacts(uri, ^(double bpm, int key) {
        keepTold(uri, bpm, key);
        done();
    });
}

void SGSingMashupHearSong(NSInteger which) {
    if (sg_mixes) SGSingEngineSetMashSolo(sg_mixes, which < 0 ? -1 : which ? kSGSingMashNewSong : kSGSingMashOldSong);
}

#pragma mark - the parts

BOOL SGSingMashupHasPart(SGSingMixPart part) {
    return part == SGSingMixVocals || part == SGSingMixMelody || (sg_fourParts && sg_mixes && SGSingEngineTellsParts(sg_mixes));
}
BOOL SGSingMashupFromBase(SGSingMixPart part) { return sg_parts >> part & 1; }
BOOL SGSingMashupIsNext(SGSingMixPart part) { return sg_next >> part & 1; }

BOOL SGSingMashupSettled(SGSingMixPart part) {
    // On its way over by itself, a part whose turn is still to come is where it is to be.
    unsigned parts = sg_phase == SGSingStemOver && !sg_byHand ? sg_next : sg_parts;
    return !sg_mixes || (sg_phase != SGSingStemMixed && sg_phase != SGSingStemOver) || fabs(SGSingEngineMashShare(sg_mixes, part) - (parts >> part & 1)) < 0.05;
}

void SGSingMashupSettingsChanged(void) {
    if (sg_state == SGSingMashupOff || !sg_mixes) return;
    SGSingEngineSetHeldSnap(sg_mixes, gridBeats(), SGHidden(SGKeyStemRestore));
    dispatch_async(sg_queue, ^{
        // Under a voice already, its parts go where they are set to now; and what is in hand is made again in the key asked for.
        const NSInteger key = setting(SGKeyStemKey);
        const unsigned parts = partsUnder();
        if (key != sg_keySet) sg_rekeys = !sg_auto;
        const NSInteger recipe = setting(SGKeyStemRecipe);
        if (recipe != sg_recipeSet && !sg_auto) sg_bed = nil;
        sg_recipeSet = recipe;
        if (parts != sg_partsSet && mashed()) {
            fadeAll(kByHand);
            setMask(parts, gridBeats());
        }
        sg_keySet = key, sg_partsSet = parts;
    });
}

// `keeps`, for the next time these two meet.
static void setParts(unsigned parts, BOOL keeps) {
    if (!parts) {
        if (sg_phase == SGSingStemOver) SGSingMashupOver(nil);
        else SGSingMashupFinish();
        return;
    }
    sg_parts = parts;
    sg_next = sg_phase == SGSingStemMixed ? ~parts & ((1u << kSGSingMashParts) - 1) : parts;
    sg_byHand = YES;
    double snap = gridBeats();
    SGSingEngineLoopSings(sg_mixes);
    if (keeps && sg_phase == SGSingStemMixed) keepMix(pairOf(sg_base, sg_playing), parts);
    dispatch_async(sg_queue, ^{
        if (sg_now != SGSingStemMixed && sg_now != SGSingStemOver) return;
        sg_hand = YES;
        unsigned mask = sg_loop->base.loop[kSGSingMashVocals][0] ? parts : parts & ~kV;   // the way over has none of the next song's voice
        for (int p = 0; p < kSGSingMashParts; p++) SGSingEngineSetMashFade(sg_engine, p, p == kSGSingMashBass ? 0.05 : kByHand);
        setMask(mask, snap);
    });
    tell();
}

void SGSingMashupSetFromBase(SGSingMixPart part, BOOL fromBase) {
    if (!sg_mixes || (sg_phase != SGSingStemMixed && sg_phase != SGSingStemOver) || !SGSingMashupHasPart(part)) return;
    unsigned parts = fromBase ? sg_parts | 1u << part : sg_parts & ~(1u << part);
    // The drums and the bass a model does not tell apart are in the melody, and go where it goes.
    if (!sg_fourParts && part == SGSingMixMelody) parts = fromBase ? parts | kD | kB : parts & ~(kD | kB);
    setParts(parts, YES);
}

void SGSingMashupShuffle(void) {
    if (!sg_mixes || sg_phase != SGSingStemMixed) return;
    // The old song's voice over the new one, the new voice over the old song, the old voice and melody on the new beat, and the
    // new ones on the old beat.
    const unsigned mixes[] = {kV, kD | kB | kR, kV | kR, kD | kB};
    unsigned count = sg_fourParts ? 4 : 2, next = 0;
    for (unsigned i = 0; i < count; i++) if (mixes[i] == sg_parts) next = (i + 1) % count;
    setParts(mixes[next], NO);
}

void SGSingMashupFinish(void) {
    if (sg_phase != SGSingStemMixed) return;
    sg_byHand = NO;
    dispatch_async(sg_queue, ^{
        sg_hand = NO;
        sg_hurry = YES;
    });
}

BOOL SGSingMashupByHand(void) { return sg_byHand; }

void SGSingMashupSolo(unsigned parts) {
    if (!sg_mixes) return;
    // What a model does not tell apart is in the melody.
    if (!sg_fourParts && parts >> SGSingMixMelody & 1) parts |= kD | kB;
    sg_solo = parts;
    tellHold(sg_mixes);
    SGSingEngineSetMashSolo(sg_mixes, parts ? (int)parts : -1);
}
