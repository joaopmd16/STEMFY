// The stem mode's way from one song into the next, on the Mac: the engine, SGSingMashup.m and the beat as the tweak compiles them,
// two made-up songs, a Spotify that takes a while to skip, and a separator that takes a while and calls fixed shares of the sound
// its parts. What was played is looked at afterward: no silence, the old song on its own beat until its end, the new song's parts in one
// after another under the old one's voice, on its beats, no low end in the last bar and all of it as the new song drops in.
// First a mashup by hand in the first song, with the third one's clip under it, given up again; then the way over to the second song by
// itself, which goes on under a seek, as that is come into at 40 s, where its lyrics would have its chorus; then in that one a mashup with
// the third left alone, which at the mark goes over to it, at a far tempo. The bar is watched for going backward all along.
// The stretcher, the way over's own key, the keys of made-up chords and the drop in a made-up analysis by themselves come first. With a word
// after it, another day: `slow`, a model hardly faster than the song; `noclip`, no music of the next song to be had; `loads`, the model
// there only after 45 s; `held`, a mashup with next held in it; there the next song is to come in all the same; `begins`, a song tapped on; `hands`, the volumes, the
// speed and the fader; `clean`, soft songs
// a semitone apart, for a click to be heard, and the next song's key on its way back to its own; `groove` and `texture`, a way over in which
// this song keeps its melody, or its bass, to the end; `loud`, a next song four times as loud as this one; `modes`, another length chosen, and
// the song told to stay, as it plays.
// `starve`, songs over full scale, skipped on by hand to ones that Spotify has hardly anything of yet: no click in that either.
// `holes`, a next song whose bass is there in only some of its bars, for the low end to be there all the way over to it: this song's stays until
// the next one's is struck for good, or to the end; and with `both`, this song's rests as well, and is not one to stay. `pair <folder>`, the same with two real songs, told apart in advance: for each, <k>.mix, .v,
// .d and .b, floats at 44.1 kHz, mono, some minutes of it (nothing of theirs is in the repository), `long` after it for the balanced length, and `full` for all parts to take over.
//     stems/build.sh [folder with VitrineBeat.mlmodelc]; then build/stems/stems [slow|noclip|loads|held|begins|hands|clean|groove|texture|loud|modes|starve] [file.wav]
#import <Foundation/Foundation.h>
#import <mach/mach_time.h>
#import <pthread.h>
#import <stdatomic.h>
#import "Shared/Sing/SGSingEngine.h"
#import "Shared/Sing/SGSingSeparator.h"
#import "Shared/Sing/SGSingMashup.h"
#import "Shared/Sing/SGSingGlide.h"
#import "Shared/Sing/SGSingClip.h"
#import "Shared/Sing/SGSingBed.h"
#import "Shared/Sing/SGSingDrop.h"
#import "Shared/Sing/SGSingRecipe.h"
#import "Shared/Sing/SGSingStart.h"
#import "Shared/Sing/SGSingStretch.h"
#import "Shared/Sing/SGSingTones.h"
#import "Shared/Sing/SGSingWindow.h"
#import "SGPrefs.h"

enum { kRate = 44100, kSlice = 512, kSeconds = 180 };
static const double kOverAt = 9, kBackAt = 24;   // the mashup asked for and given up, before the first song's mark
static NSInteger sg_cross = 1, sg_key = 2, sg_recipe = 1;
NSInteger SGInt(NSString *key, NSInteger fallback) {
    if ([key isEqualToString:SGKeyStemCross]) return sg_cross;
    if ([key isEqualToString:SGKeyStemKey]) return sg_key;
    if ([key isEqualToString:SGKeyStemRecipe]) return sg_recipe;
    return fallback;
}
BOOL SGHidden(NSString *key) { return NO; }
BOOL SGEnabled(NSString *key) { return YES; }
BOOL SGStagePartsApart(void) { return YES; }

typedef struct { double bpm, first, tone; } Song;
static const Song kSongs[3] = {{120, 0.31, 1000}, {126.5, 1.24, 2000}, {98, 0.12, 3000}};
static float *sg_sound[3];
static bool sg_holes, sg_pair, sg_full, sg_both;
static float *sg_parts[3][3];   // the voice, the drums and the bass of a song that is not told apart by fixed shares
static const long kLong = 200L * kRate;

// Kick, snare and hat, and a short tone of its own on each beat, twice as loud on the first of a bar.
static void make(int s) {
    long n = 200L * kRate;
    float *o = sg_sound[s] = calloc((size_t)n, sizeof(float));
    double beat = 60 / kSongs[s].bpm;
    srand(s + 1);
    for (long b = 0; kSongs[s].first + b * beat < 199; b++) {
        long at = lround((kSongs[s].first + b * beat) * kRate);
        for (long i = 0; i < kRate / 5; i++) {
            double t = i / (double)kRate, noise = rand() / (double)RAND_MAX * 2 - 1;
            if (b % 2 == 0) o[at + i] += 0.35 * exp(-t / 0.05) * sin(2 * M_PI * (50 * t + 1.2 * (1 - exp(-t / 0.02))));
            else o[at + i] += 0.14 * exp(-t / 0.04) * noise;
            o[at + i] += 0.04 * exp(-t / 0.008) * noise;
            if (t < 0.03) o[at + i] += (b % 4 == 0 ? 0.24 : 0.12) * sin(2 * M_PI * kSongs[s].tone * t);
            o[at + i] += 0.02 * sin(2 * M_PI * 110 * pow(2, (b / 4 % 4) * 5 / 12.0) * t);
        }
    }
}

// A song of its parts: a voice, a kit without a low end, a bass of `shape` (a bar of it each, 1 where that is struck) and chords.
static void makeParts(int s, const int shape[8]) {
    const long n = 200L * kRate;
    for (int p = 0; p < 3; p++) sg_parts[s][p] = calloc((size_t)n, 4);
    float *o = sg_sound[s] = calloc((size_t)n, 4);
    const double beat = 60 / kSongs[s].bpm;
    srand(s + 9);
    // From its very beginning on: nothing of it is silent.
    for (long b = -(long)floor(kSongs[s].first / beat); kSongs[s].first + b * beat < 199; b++) {
        const long at = lround((kSongs[s].first + b * beat) * kRate);
        const bool bass = shape[(b + 32) / 4 % 8] && b % 2 == 0;
        for (long i = 0; i < (long)(1.9 * beat * kRate); i++) {
            const double t = i / (double)kRate, noise = rand() / (double)RAND_MAX * 2 - 1;
            if (t < 0.2) sg_parts[s][1][at + i] += 0.3 * exp(-t / 0.03) * (noise - 0.6 * sin(2 * M_PI * 180 * t)) * (b % 2 ? 1 : 0.5);
            if (bass) sg_parts[s][2][at + i] += 0.5 * exp(-t / 0.5) * sin(2 * M_PI * 55 * t) * fmin(1, t / 0.004);
            if (t < beat) sg_parts[s][0][at + i] += 0.1 * sin(2 * M_PI * (440 + 6 * sin(30 * t)) * t) * sin(M_PI * t / beat), o[at + i] += 0.06 * sin(2 * M_PI * kSongs[s].tone * t) * sin(M_PI * t / beat);
        }
    }
    for (long i = 0; i < n; i++) o[i] += sg_parts[s][0][i] + sg_parts[s][1][i] + sg_parts[s][2][i];
}

static float *readAll(const char *folder, int s, const char *what) {
    char path[1024];
    snprintf(path, sizeof path, "%s/%d.%s", folder, s, what);
    float *to = calloc((size_t)kLong, 4);
    FILE *file = fopen(path, "rb");
    if (!file || fread(to, 4, (size_t)kLong, file) < 60 * kRate) return printf("FAILED: no %s\n", path), exit(1), NULL;
    fclose(file);
    return to;
}

// Four chords of a key, struck softly on each beat with a low note under them, near full scale: nothing in it changes from one frame to the
// next by much, so a click is one of the engine's. The keys are a semitone apart.
static void makeClean(int s) {
    static const int kChords[4][3] = {{0, 4, 7}, {-5, -1, 2}, {-3, 0, 4}, {-7, -3, 0}};
    static const double kKeys[3] = {0, 1, 2};
    long n = 200L * kRate;
    float *o = sg_sound[s] = calloc((size_t)n, sizeof(float));
    double beat = 60 / kSongs[s].bpm, phases[4][3] = {{0}};
    for (long i = 0; i < n; i++) {
        double t = i / (double)kRate - kSongs[s].first, beats = t / beat;
        long b = (long)floor(beats);
        double into = (beats - floor(beats)) * beat, left = beat - into, x = 0;
        // Up in 12 ms and down before the next, as a cosine goes.
        double env = (into < 0.012 ? 0.5 - 0.5 * cos(M_PI * into / 0.012) : 1) * exp(-into / 0.22) * (left < 0.03 ? 0.5 - 0.5 * cos(M_PI * left / 0.03) : 1);
        long bar = b >= 0 ? b / 4 : 0;
        for (int k = 0; k < 3; k++) {
            double hertz = 261.63 * pow(2, (kKeys[s] + kChords[bar % 4][k]) / 12);
            for (int h = 0; h < 3; h++) phases[k][h] = fmod(phases[k][h] + (h + 1) * hertz / kRate, 1), x += 0.13 / (1 + 1.5 * h) * sin(2 * M_PI * phases[k][h]);
        }
        phases[3][0] = fmod(phases[3][0] + 65.4 * pow(2, (kKeys[s] + kChords[bar % 4][0]) / 12) / kRate, 1);
        x = x * env + (b % 4 == 0 ? 0.55 : b % 2 == 0 ? 0.45 : 0.18) * env * sin(2 * M_PI * phases[3][0]);
        // As loud as songs are, and rounded: cut off, it would have clicks of its own.
        if (t >= 0) o[i] = (float)(0.99 * tanh(1.4 * x));
    }
}

static double now(void) {
    static mach_timebase_info_data_t base;
    if (!base.denom) mach_timebase_info(&base);
    return mach_absolute_time() * (double)base.numer / base.denom / 1e9;
}

// Which song a window is of and where in it, by its loudest frames: -1 for none.
static long placeOf(const float *window, int *song) {
    int at = 0;
    for (int i = 1; i < kSGSingWindowFrames - 64; i++) if (fabsf(window[i]) > fabsf(window[at])) at = i;
    if (fabsf(window[at]) < 0.01f) return -1;
    for (int s = 0; s < 3; s++) {
        for (long i = 0; sg_parts[s][0] && i < kLong - 64; i++) {
            int k = 0;
            while (k < 64 && fabsf(sg_sound[s][i + k] - window[at + k]) < 2e-3f) k++;
            if (k == 64) return *song = s, i - at;
        }
    }
    return -1;
}
static bool sg_slow, sg_noClip, sg_loads, sg_holds, sg_clean, sg_begins, sg_hands, sg_keeps, sg_loud, sg_modes, sg_starve;
@interface Shares : SGSingSeparator
@end
@implementation Shares {
    float *_left, *_right;
    int _song;
    long _place;
}
- (int)stems { return kSGSingMostStems; }
- (BOOL)separateLeft:(const float *)left right:(const float *)right vocalsLeft:(float *)l vocalsRight:(float *)r error:(NSError **)error {
    if (!_left) _left = malloc(kSGSingWindowFrames * 4), _right = malloc(kSGSingWindowFrames * 4);
    memcpy(_left, left, kSGSingWindowFrames * 4);
    memcpy(_right, right, kSGSingWindowFrames * 4);
    for (int i = 0; i < kSGSingWindowFrames; i++) l[i] = left[i] * 0.1f, r[i] = right[i] * 0.1f;
    if (sg_parts[0][0]) {
        _place = placeOf(left, &_song);
        [self read:0 left:l right:r];
    }
    usleep(sg_slow ? 1250000 : 300000);
    return YES;
}
// What of the window is not of that place (where the sound was gone away from) is silence, and nobody's.
- (void)read:(int)part left:(float *)left right:(float *)right {
    for (long i = 0; i < kSGSingWindowFrames; i++) {
        const long at = _place + i;
        left[i] = right[i] = _place > -kSGSingWindowFrames && _place != -1 && at >= 0 && at < kLong && fabsf(_left[i] - sg_sound[_song][at]) < 2e-3f ? sg_parts[_song][part][at] : 0;
    }
}
- (void)readStem:(int)stem left:(float *)left right:(float *)right {
    if (sg_parts[0][0]) return [self read:stem left:left right:right];
    float share = stem == 1 ? 0.4f : 0.2f;
    for (int i = 0; i < kSGSingWindowFrames; i++) left[i] = _left[i] * share, right[i] = _right[i] * share;
}
@end

static atomic_int sg_track, sg_next = -1;
static atomic_long sg_seek = -1;
static double sg_from[3];   // where in each song it was gone into last, in seconds
static atomic_ulong sg_place;
static double sg_decoded = kRate * 1.6, sg_due;
static bool sg_refills;
// As Spotify was heard to on an iPhone (2026-12-25): it has 1.6 s, and the next so much a while after that runs low, in the middle of a
// pull as well as between two; read faster, it hands over zeros and says nothing. A decoded song is hardly ever exactly 0, as these
// are between two beats: a noise 90 dB down.
static OSStatus pull(void *context, UInt32 frames, float *left, float *right, UInt32 *sounding) {
    int track = atomic_load(&sg_track);
    unsigned long at = atomic_load(&sg_place);
    UInt32 dry = 0;
    for (UInt32 i = 0; i < frames; i++) {
        if ((double)at >= sg_decoded && sg_refills && dry >= 100) sg_decoded = at + 1.6 * kRate, sg_refills = false, sg_due = 0;
        if ((double)at < sg_decoded) left[i] = right[i] = sg_sound[track][at] + (at & 1 ? 3e-5f : -3e-5f), at++;
        else left[i] = right[i] = 0, dry++;
    }
    if (sounding) *sounding = frames;
    atomic_store(&sg_place, at);
    return noErr;
}

static SGSingEngine *sg_engine;
static float *sg_out;
static atomic_bool sg_done;
static void *play(void *context) {
    float left[kSlice], right[kSlice];
    double began = now();
    for (long b = 0; b * kSlice < (long)kSeconds * kRate; b++) {
        while (now() - began < b * kSlice / (double)kRate) usleep(1000);
        int next = atomic_exchange(&sg_next, -1);
        if (next >= 0) {
            atomic_store(&sg_track, next);
            atomic_store(&sg_place, 0);
            sg_decoded = kRate * (sg_starve ? 0.3 : 1.6), sg_due = 0, sg_refills = false;
        }
        long seek = atomic_exchange(&sg_seek, -1);
        if (seek >= 0) {
            atomic_store(&sg_place, seek);
            sg_from[atomic_load(&sg_track)] = seek / (double)kRate;
            sg_decoded = seek + kRate * 1.6, sg_due = 0, sg_refills = false;
        }
        double at = b * kSlice / (double)kRate, has = sg_decoded - atomic_load(&sg_place);
        if (!sg_due && has < 1.2 * kRate) sg_due = at + 1.15;
        sg_refills = sg_due && at >= sg_due;
        if (sg_refills && has > 0) sg_decoded = atomic_load(&sg_place) + 1.6 * kRate, sg_due = 0, sg_refills = false;
        struct { AudioBufferList list; AudioBuffer second; } out = {{2, {{1, sizeof left, left}}}, {1, sizeof right, right}};
        SGSingGlideRender(sg_engine, kSlice, &out.list, pull, NULL);
        memcpy(sg_out + b * kSlice, left, sizeof left);
    }
    atomic_store(&sg_done, true);
    return NULL;
}

static void after(double seconds, void (^does)(void)) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), does);
}

static double sg_began;
static atomic_bool sg_skips;
static int sg_begans;
static void skipTo(int track, SGSingLeave how) {
    printf("%.1f s: asked for song %d (%d): ready to go over %d, it does %d\n", now() - sg_began, track, (int)how, SGSingMashupCanCross(), SGSingMashupLeave(how));
    atomic_store(&sg_skips, true);
    SGSingEngineFlush(sg_engine);
    SGSingEngineSetLeadCap(sg_engine, 0);
    after(0.7, ^{ atomic_store(&sg_next, track); });
    after(0.8, ^{
        sg_begans++;
        SGSingMashupSongBegan(SGSingEngineWhere(sg_engine).written, sg_from[track], [NSString stringWithFormat:@"song %d", track]);
        SGSingEngineLanded(sg_engine, atomic_load(&sg_place) / (double)kRate);
        SGSingEngineSetLeadCap(sg_engine, INFINITY);
        atomic_store(&sg_skips, false);
    });
}

void SGSingMashupGo(id track, SGSingLeave how) { if (atomic_load(&sg_track) < 2) skipTo(MIN(atomic_load(&sg_track) + 1, 2), how); }
// Spotify's seek runs through methods of its own, and each drops the sound held.
void SGSingMashupGoTo(NSString *uri, SGSingLeave how) {
    if (!uri) SGSingMashupGo(nil, how);
    else if (atomic_load(&sg_track) < 2) skipTo([uri characterAtIndex:uri.length - 1] - '0', how);
}
void SGKaraokeSeekTo(double seconds) {
    printf("%.1f s: sought to %.1f s\n", now() - sg_began, seconds);
    atomic_store(&sg_skips, true);
    SGSingEngineFlush(sg_engine);
    SGSingEngineSetLeadCap(sg_engine, 0);
    after(0.05, ^{ SGSingEngineFlush(sg_engine); });
    long to = lround(seconds * kRate);
    after(0.45, ^{ atomic_store(&sg_seek, to); });
    after(0.55, ^{
        SGSingEngineLanded(sg_engine, (atomic_load(&sg_place) - to) / (double)kRate);
        SGSingEngineSetLeadCap(sg_engine, INFINITY);
        atomic_store(&sg_skips, false);
    });
}
@implementation SGSingOutline
@end
void SGSingFindStart(NSString *uri, void (^done)(SGSingOutline *outline)) {
    SGSingOutline *outline = [SGSingOutline new];
    outline.key = -1;
    if (sg_holes || sg_pair) return done(outline);
    // The second song's beat drops at a bar's first beat about 41 s in.
    if ([uri isEqualToString:@"song 1"]) outline.start = 40, outline.opens = 32, outline.drop = 1.24 + 21 * 240 / 126.5, outline.bpm = 126.5;
    done(outline);
}
void SGSingFindFacts(NSString *uri, void (^done)(double bpm, int key)) {}
// The first 28 s of the song the URI names, off the main thread as a fetch answers.
void SGSingFetchClip(NSString *uri, void (^done)(SGSingClip *clip)) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        SGSingClip *clip = nil;
        for (int s = 0; s < 3 && !sg_noClip; s++) {
            if (![uri isEqualToString:[NSString stringWithFormat:@"song %d", s]]) continue;
            clip = [[SGSingClip alloc] initWithLeft:sg_sound[s] right:sg_sound[s] frames:28 * kRate];
            clip.uri = uri;
        }
        done(clip);
    });
}

// What Sing.x tells twice a second, and the bar as the player draws it.
static void clocks(void) {
    static int count;
    if (!atomic_load(&sg_skips) && SGSingMashupPhase() != SGSingStemCrossing) {
        SGSingEnginePlace at = SGSingEngineWhere(sg_engine);
        SGSingMashupClock(fmax(0, atomic_load(&sg_place) / (double)kRate - (at.written - (double)at.played) / kRate), 180);
    }
    SGSingStemBar bar = SGSingMashupBar();
    if (++count % 4 == 0) printf("%.1f s: phase %d, bar %.1f of %.1f, mark %.1f, old parts %d%d%d%d, share %.2f\n", now() - sg_began, (int)SGSingMashupPhase(), bar.at, bar.to, bar.mark,
                                 SGSingMashupFromBase(0), SGSingMashupFromBase(1), SGSingMashupFromBase(2), SGSingMashupFromBase(3), SGSingMashupShare());
    if (count % 8 == 0) {
        SGSingEngineStats stats = SGSingEngineReadStats(sg_engine);
        printf("%.1f s: lead %.1f, separated %.1f, %llu windows, mixing %d, gave up %d, %llu stops, beat heard %.2f, ready to go over %d\n", now() - sg_began, stats.lead, stats.ready, stats.windows,
               stats.mixing, SGSingEngineGaveUp(sg_engine), stats.aheadStops, SGSingMashupProgress(), SGSingMashupCanCross());
    }
    after(0.5, ^{ clocks(); });
}

static int sg_drops;
static double sg_drop, sg_dropAt;
static double sg_overFrom;    // as the first way over began
static double sg_joined[3];   // as each song came in for the one before
// (Up to a second, as a beat is heard better, the player hides, and more: PlayerStemBar.m.)
// The bar between two looks at it: a fall is a fault unless the song or its stretch changed (one begins again near 0).
static void watch(void) {
    static SGSingStemBar last;
    static int song;
    static bool crossed;
    SGSingStemPhase phase = SGSingMashupPhase();
    if (crossed && phase != SGSingStemCrossing && !sg_joined[atomic_load(&sg_track)]) sg_joined[atomic_load(&sg_track)] = now() - sg_began;
    crossed = phase == SGSingStemCrossing;
    if (!sg_overFrom && phase == SGSingStemOver) sg_overFrom = now() - sg_began;
    if (SGSingMashupPhase() == SGSingStemCrossing) {
        last.known = NO;
    } else {
        SGSingStemBar bar = SGSingMashupBar();
        int track = atomic_load(&sg_track) + 10 * sg_begans;   // one that follows itself is another
        double fall = last.at - bar.at;
        if (last.known && bar.known && track == song && fabs(bar.to - last.to) < 0.01 && fall > 1 && bar.at >= 1) {
            sg_drops++;
            if (fall > sg_drop) sg_drop = fall, sg_dropAt = now() - sg_began;
        }
        last = bar, song = track;
    }
    after(0.1, ^{ watch(); });
}

// How loud a tone is in 30 ms from `at`.
static double tone(long at, double hertz) {
    double a = 0, b = 0;
    int n = kRate * 3 / 100;
    for (int i = 0; i < n; i++) a += sg_out[at + i] * cos(2 * M_PI * hertz * i / kRate), b += sg_out[at + i] * sin(2 * M_PI * hertz * i / kRate);
    return 2 * hypot(a, b) / n;
}

typedef struct { double at, loud; } Hit;
static int hits(double hertz, double from, double to, Hit *into) {
    int count = 0;
    double last = 0, before = 0;
    for (double t = from; t < to; t += 0.002) {
        double loud = tone((long)(t * kRate), hertz), next = tone((long)((t + 0.002) * kRate), hertz);
        if (loud > 0.012 && loud >= before && loud > next && t - last > 0.15) into[count++] = (Hit){t, loud}, last = t;
        before = loud;
    }
    return count;
}

// A tone and clicks, a fifth longer and at another key: how loud, how high and how far off the clicks are.
static int stretches(void) {
    enum { kIn = kRate * 6, kOut = kRate * 7 };
    float *in = calloc(2 * kIn, 4), *out = calloc(2 * kOut, 4);
    for (int i = 0; i < kIn; i++) in[i] = 0.5f * sinf(2 * (float)M_PI * 440 * i / kRate), in[kIn + i] = 0.25f * sinf(2 * (float)M_PI * 660 * i / kRate);
    const float *from[2] = {in, in + kIn};
    float *to[2] = {out, out + kOut};
    CFAbsoluteTime began = CFAbsoluteTimeGetCurrent();
    bool made = SGSingStretchMelody(from, kIn, ^double(double y) { return y / 1.2; }, 2, to, kOut, kRate);
    double took = CFAbsoluteTimeGetCurrent() - began, loud[2] = {0}, high[2] = {0};
    for (int c = 0; c < 2; c++) {
        double sum = 0, first = 0, last = 0;
        int turns = 0;
        for (int i = kRate; i < 5 * kRate; i++) {
            sum += to[c][i] * to[c][i];
            if (to[c][i - 1] < 0 && to[c][i] >= 0) {
                double at = i - to[c][i] / (to[c][i] - to[c][i - 1]);
                if (!turns++) first = at;
                last = at;
            }
        }
        loud[c] = sqrt(2 * sum / (4 * kRate));
        high[c] = (turns - 1) * kRate / (last - first);
    }
    printf("stretch: a tone of 440 is now %.2f (493.88 asked for), of 660 %.2f (740.83), %.3f and %.3f loud (0.5 and 0.25), in %.0f ms\n", high[0], high[1], loud[0], loud[1], took * 1000);
    int bad = !made || fabs(high[0] - 493.88) > 0.7 || fabs(high[1] - 740.83) > 1.2 || fabs(loud[0] - 0.5) > 0.03 || fabs(loud[1] - 0.25) > 0.02;
    memset(in, 0, 2 * kIn * 4);
    for (int k = 1; k < 11; k++) for (int i = 0; i < 1500; i++) in[k * kRate / 2 + i] = in[kIn + k * kRate / 2 + i] = 0.6f * expf(-i / 300.0f) * sinf(i * 0.4f);
    made = SGSingStretchDrums(from, kIn, ^double(double y) { return y / 1.1; }, ^double(double x) { return x * 1.1; }, to, kOut, kRate);
    double off = 0, change = 0;
    for (int k = 1; k < 11; k++) {
        // Where it fits the click as it was best, and how much is left of the difference there.
        int want = (int)lround(k * kRate / 2 * 1.1), best = 0;
        double most = -1;
        for (int d = -400; d <= 400; d++) {
            double sum = 0;
            for (int i = 0; i < 1200; i++) sum += to[0][want + d + i] * in[k * kRate / 2 + i];
            if (sum > most) most = sum, best = d;
        }
        double left = 0, all = 0;
        for (int i = 0; i < 1200; i++) left += pow(to[0][want + best + i] - in[k * kRate / 2 + i], 2), all += pow(in[k * kRate / 2 + i], 2);
        off = fmax(off, abs(best)), change = fmax(change, sqrt(left / all));
    }
    printf("stretch: a click is %.1f ms off its place at most, and %.0f%% other than it was\n", off * 1000 / kRate, change * 100);
    bad += !made || off > 0.003 * kRate || change > 0.1;
    free(in);
    free(out);
    return bad;
}

// A steady sound's pitch, from where it goes up through 0.
static double pitch(const int16_t *sound, long from, long to) {
    double first = 0, last = 0;
    int turns = 0;
    for (long i = from; i < to; i++) {
        if (sound[i - 1] >= 0 || sound[i] < 0) continue;
        double at = i - sound[i] / (double)(sound[i] - sound[i - 1]);
        if (!turns++) first = at;
        last = at;
    }
    return turns > 1 ? (turns - 1) * kRate / (last - first) : 0;
}

// The way over by itself, of three steady tones: each part silent to its turn, two semitones up to where it goes to its own key.
static int beds(void) {
    float *sound = calloc(18 * kRate, 4);
    SGSingClip *clip = [[SGSingClip alloc] initWithLeft:sound right:sound frames:18 * kRate];
    free(sound);
    const double up = pow(2, 2 / 12.0), tones[kSGSingMashParts] = {0, 700, 110, 445};
    SGSingBase loop = {.frames = 16 * 22050, .beats = 16, .period = 22050, .gain = 1}, bed;
    for (int p = kSGSingMashDrums; p < kSGSingMashParts; p++) {
        double shifted = p == kSGSingMashDrums ? tones[p] : tones[p] * up;
        for (int c = 0; c < 2; c++) {
            loop.loop[p][c] = malloc(loop.frames * 2);
            for (uint64_t i = 0; i < loop.frames; i++) loop.loop[p][c][i] = (int16_t)(8000 * sin(2 * M_PI * shifted * i / kRate));
            for (uint64_t i = 0; i < clip->frames; i++) clip->parts[p][c][i] = (int16_t)(8000 * sin(2 * M_PI * tones[p] * i / kRate));
        }
    }
    SGSingBedPlan plan = {.rate = kRate, .period = 22050, .own = 22050 * 120 / 126.0, .first = 1000, .shift = 2, .bars = 4, .gain = 1};
    SGSingBedTurns(&plan, 8, true, 0.5);
    CFAbsoluteTime began = CFAbsoluteTimeGetCurrent();
    int bad = !SGSingBedMake(clip, &loop, &plan, &bed, NULL);
    if (bad) return printf("bed: not made\n"), bad;
    printf("bed: drums over %d beats, bass at %d, melody at %d over %d, the tempo from %d, thin for %d, in at %d, made in %.0f ms\n", plan.fades[1], plan.turns[2], plan.turns[3], plan.fades[3], plan.glide, plan.breaks, plan.join, (CFAbsoluteTimeGetCurrent() - began) * 1000);
    bad += plan.turns[1] || plan.fades[1] != 4 || plan.turns[2] != 8 || plan.fades[2] || plan.turns[3] != 16 || plan.fades[3] != 4 || plan.glide != 24 || bed.turns[1] != 4;
    // The drums, a tone at 700 Hz here, from the top down: hardly there at first, whole after their time.
    double drums[2] = {0};
    for (long i = 0; i < 22050 / 2; i++) drums[0] = fmax(drums[0], abs(bed.loop[1][0][(long)bed.entry + i])), drums[1] = fmax(drums[1], abs(bed.loop[1][0][(long)bed.entry + 5 * 22050 + i]));
    printf("bed: the drums are %.0f at most in their first half beat, and %.0f after their time\n", drums[0], drums[1]);
    bad += drums[0] > 800 || drums[1] < 7500;
    for (int p = kSGSingMashBass; p < kSGSingMashParts; p++) {
        double turn = bed.entry + SGSingBedPlace(&plan, plan.turns[p]), key = bed.entry + SGSingBedPlace(&plan, plan.join - plan.breaks);
        int before = 0;
        for (long i = 0; i < (long)(turn - 0.04 * kRate); i++) before = MAX(before, abs(bed.loop[p][0][i]));
        if (p == kSGSingMashBass) {
            // Little of it in the last beats, and all of it as they end.
            int thin = 0, whole = 0;
            for (long i = (long)(key + 0.1 * kRate); i < (long)(bed.entry + SGSingBedPlace(&plan, plan.join) - 0.05 * kRate); i++) thin = MAX(thin, abs(bed.loop[p][0][i]));
            for (long i = (long)(bed.entry + SGSingBedPlace(&plan, plan.join)); i < (long)bed.frames; i++) whole = MAX(whole, abs(bed.loop[p][0][i]));
            printf("bed: the bass is %d at most in the last beats, and %d after them\n", thin, whole);
            bad += thin > 5600 || thin < 2500 || whole < 7500;
        }
        double first = pitch(bed.loop[p][0], (long)(turn + 2 * kRate), (long)(turn + 3 * kRate)), late = pitch(bed.loop[p][0], (long)(key - kRate), (long)(key - 0.1 * kRate)), after = pitch(bed.loop[p][0], (long)(key + 0.1 * kRate), (long)(key + 0.7 * kRate)),
               alone = pitch(bed.loop[p][0], (long)(bed.entry + SGSingBedPlace(&plan, plan.join) + 0.1 * kRate), (long)bed.frames - 2000);
        printf("bed: part %d is %d before its turn, then %.2f and %.2f Hz (%.2f asked for), %.2f in the last beats, %.2f alone (%.0f)\n", p, before, first, late, tones[p] * up, after, alone, tones[p]);
        bad += before > 0 || fabs(first / (tones[p] * up) - 1) > 0.002 || fabs(late / (tones[p] * up) - 1) > 0.004 || (p != kSGSingMashBass && fabs(after / (tones[p] * up) - 1) > 0.004) || fabs(alone / tones[p] - 1) > 0.002;
    }
    // And where the next song comes in in that key, what follows is in it too.
    SGSingBase slid;
    SGSingBedPlan slides = plan;
    slides.slides = true;
    double follows = 0;
    if (SGSingBedMake(clip, &loop, &slides, &slid, NULL)) {
        follows = pitch(slid.loop[kSGSingMashRest][0], (long)(slid.entry + SGSingBedPlace(&plan, plan.join) + 0.1 * kRate), (long)slid.frames - 2000);
        for (int p = 0; p < kSGSingMashParts; p++) for (int c = 0; c < 2; c++) free(slid.loop[p][c]);
    }
    printf("bed: for a song that slides back it is %.2f Hz after its end too\n", follows);
    bad += fabs(follows / (445 * up) - 1) > 0.002;
    // Out of a mashup it goes on from the very frame of the loop that is heard there.
    SGSingBase on;
    SGSingBedPlan out = plan;
    out.on = true, out.phase = 8;
    SGSingBedTurns(&out, 8, true, 0.5);
    int apart = 0;
    if (SGSingBedMake(clip, &loop, &out, &on, NULL)) {
        for (long i = 0; i < 4 * kRate; i++) apart = MAX(apart, abs(on.loop[kSGSingMashRest][0][(long)on.entry + i] - loop.loop[kSGSingMashRest][0][(8 * 22050 + i) % (long)loop.frames]));
        for (int p = 0; p < kSGSingMashParts; p++) for (int c = 0; c < 2; c++) free(on.loop[p][c]);
    } else apart = 32767;
    printf("bed: out of a mashup it is %d of 8000 off the loop at most\n", apart);
    bad += apart > 40;
    // The same with a melody that only lies over this song's and drums that stay out: thin or silent to the end, and all there after it; and what
    // is missing of the two is in the spare one.
    SGSingBase lies;
    SGSingBedSpare spare;
    SGSingBedPlan over = plan;
    over.does[kSGSingMashDrums] = kSGSingKeeps, over.does[kSGSingMashRest] = kSGSingLayers, over.layer[kSGSingMashRest] = 1;
    if (SGSingBedMake(clip, &loop, &over, &lies, &spare)) {
        int most[2][2] = {{0}}, missing = 0;
        const long drops = (long)(lies.entry + SGSingBedPlace(&over, over.join));
        for (long i = 0; i < (long)lies.frames; i++) {
            if (labs(i - drops) < 2000) continue;
            most[0][i > drops] = MAX(most[0][i > drops], abs(lies.loop[kSGSingMashDrums][0][i])), most[1][i > drops] = MAX(most[1][i > drops], abs(lies.loop[kSGSingMashRest][0][i]));
        }
        for (uint64_t i = 0; i < spare.frames; i++) missing = MAX(missing, abs(spare.sound[0][i]));
        printf("bed: drums that stay out are %d before the end and %d after it, a melody lying over (445 Hz of 800 and up) %d and %d; the spare has %d\n", most[0][0], most[0][1], most[1][0], most[1][1], missing);
        bad += most[0][0] || most[0][1] < 7500 || most[1][0] > 2500 || most[1][0] < 200 || most[1][1] < 7500 || missing < 7500 || lies.turns[kSGSingMashDrums] != over.join || lies.turns[kSGSingMashBass] != over.turns[kSGSingMashBass];
        for (int p = 0; p < kSGSingMashParts; p++) for (int c = 0; c < 2; c++) free(lies.loop[p][c]);
        free(spare.sound[0]), free(spare.sound[1]);
    } else bad++;
    for (double beat = 0; beat < 40; beat += 0.37) bad += fabs(SGSingBedBeat(&plan, SGSingBedPlace(&plan, beat)) - beat) > 1e-6;
    for (int p = 0; p < kSGSingMashParts; p++) for (int c = 0; c < 2; c++) free(loop.loop[p][c]), free(bed.loop[p][c]);
    return bad;
}

// Four chords of a key, a voice on their notes, tuned off concert pitch: the other song's are to end up in tune with it, in the same key or the next one.
static void chords(SGSingTones *music, SGSingTones *voice, int key, const int prog[4], double off) {
    static const int kScale[2][7] = {{0, 2, 4, 5, 7, 9, 11}, {0, 2, 3, 5, 7, 8, 10}};
    const int *scale = kScale[key / 12];
    float *room = calloc(2 * 8 * kRate, 4), *sung = room + 8 * kRate;
    memset(music, 0, sizeof *music), memset(voice, 0, sizeof *voice);
    for (int b = 0; b < 4; b++) {
        for (int n = 0; n < 5; n++) {
            int step = prog[b] + (n < 4 ? 2 * (n % 3) : 1), note = (n == 0 ? 36 : n == 4 ? 60 : 48) + key % 12 + scale[step % 7] + 12 * (step / 7);
            double hertz = 440 * pow(2, (note + off - 69) / 12);
            for (int i = 0; i < 2 * kRate; i++) {
                double t = i / (double)kRate, x = 0;
                for (int h = 1; h < 6; h++) x += sin(2 * M_PI * hertz * h * t) * pow(0.6, h) * exp(-t);
                if (n < 4) room[2 * b * kRate + i] += 0.2 * x;
                if (n == 1 || (n == 4 && i > kRate)) sung[2 * b * kRate + i] += 0.3 * x;
            }
        }
    }
    SGSingTonesAdd(music, room, 8 * kRate, kRate);
    SGSingTonesAdd(voice, sung, 8 * kRate, kRate);
    free(room);
}

static int keys(void) {
    static const int kProgs[2][4] = {{0, 4, 5, 3}, {0, 5, 2, 6}};
    static SGSingTones mine, sings, theirs, other;
    int bad = 0, pairs = 0;
    double worst = 0;
    CFAbsoluteTime took = 0;
    for (int a = 0; a < 24; a += 5) {
        for (int b = 1; b < 24; b += 6) {
            double tuned = (a * 7 % 9 - 4) / 10.0, tunedB = (b * 5 % 9 - 4) / 10.0;
            chords(&mine, &sings, a, kProgs[a / 12], tuned);
            chords(&theirs, &other, b, kProgs[b / 12], tunedB);
            CFAbsoluteTime began = CFAbsoluteTimeGetCurrent();
            double shift = SGSingTonesShift(&theirs, &mine, &sings, false, NULL), whole = shift - (tuned - tunedB);
            took = fmax(took, CFAbsoluteTimeGetCurrent() - began);
            int hours[2] = {a, b};
            hours[1] = ((b % 12 + (int)lround(whole)) % 12 + 12) % 12 + b / 12 * 12;
            for (int k = 0; k < 2; k++) hours[k] = (hours[k] < 12 ? hours[k] : (hours[k] + 3) % 12) * 7 % 12;
            int apart = abs(hours[0] - hours[1]);
            apart = MIN(apart, 12 - apart);
            worst = fmax(worst, fabs(whole - round(whole)));
            bad += apart > 1 || fabs(whole - round(whole)) > 0.07;
            pairs++;
        }
    }
    printf("keys: %d of %d pairs do not go together, %.2f of a semitone out of tune at most, told in %.1f ms\n", bad, pairs, worst, took * 1000);
    return bad;
}

// The bars two songs share: at the tempos João's own examples have, and never longer or shorter than there is the sound for.
static int windows(void) {
    static const struct { int length; double bpm, other; int key, otherKey, shared; } kAsked[] = {
        {0, 78, 80.5, 0, 14, 16}, {0, 140, 146, 0, 2, 16}, {1, 120, 121, 0, 7, 6}, {1, 120, 126, 0, 2, 8}, {1, 120, 140, 0, 4, 8}, {2, 120, 125, 0, 2, 24}, {0, 160, 166, 0, 2, 32},
    };
    int bad = 0;
    for (int i = 0; i < 7; i++) {
        SGSingWindow window = SGSingWindowOf(kAsked[i].length, (SGSingPair){kAsked[i].key, kAsked[i].otherKey, kAsked[i].bpm, kAsked[i].other, kAsked[i].bpm > 150}, 11.4);
        printf("window: length %d at %.0f and %.0f, %d hours apart: %d bars alone and %d together, %.0f s\n", kAsked[i].length, kAsked[i].bpm, kAsked[i].other, SGSingHoursApart(kAsked[i].key, kAsked[i].otherKey), window.alone, window.shared, window.shared * 240 / kAsked[i].bpm);
        bad += window.shared != kAsked[i].shared;
    }
    for (double bpm = 60; bpm < 200; bpm += 1) for (int length = 0; length < 3; length++) for (int key = 0; key < 24; key++) {
        SGSingWindow window = SGSingWindowOf(length, (SGSingPair){0, key, bpm, bpm * (1 + key * 0.01), bpm > 150}, 11.4);
        const double seconds = window.shared * 240 / bpm;
        bad += seconds < 11.4 || seconds > (length == 1 ? 18.1 : 49.6) || window.alone < 8;
    }
    return bad;
}

// Three minutes with a quiet verse and a beat that drops at 48 s, on the bar after its chorus begins to be sung.
static int drops(void) {
    NSMutableArray *bars = [NSMutableArray array], *segments = [NSMutableArray array];
    for (double t = 0.4; t < 180; t += 2) [bars addObject:@{@"start": @(t), @"duration": @2, @"confidence": @0.7}];
    for (double t = 0; t < 180; t += 0.25) {
        bool loud = (t >= 48.4 && t < 80) || t >= 112.4;
        [segments addObject:@{@"start": @(t), @"duration": @0.25, @"loudness_start": @(loud ? -14 : -24), @"loudness_max": @(loud ? -5 : -13)}];
    }
    NSDictionary *analysis = @{@"bars": bars, @"segments": segments, @"sections": @[@{@"start": @0}, @{@"start": @48}, @{@"start": @"none"}]};
    double bar = 0, found = SGSingDropIn(analysis, @[@47.9], 12, 105, &bar), none = SGSingDropIn(@{@"bars": bars, @"segments": @[]}, nil, 12, 105, NULL), odd = SGSingDropIn((NSDictionary *)@[], nil, 12, 105, NULL);
    printf("drop: found at %.1f s (48.4), %.1f with nothing to go by, %.1f with nonsense\n", found, none, odd);
    return fabs(found - 48.4) > 0.01 || bar != 2 || none != -1 || odd != -1;
}

// How loud the low end is from `from` on, in dB.
static double lowEnd(double from, double seconds) {
    double sum = 0;
    float a = 0, b = 0;
    for (long i = (long)(from * kRate) - 4000; i < (long)((from + seconds) * kRate); i++) {
        a += (sg_out[i] - a) * 0.014f, b += (a - b) * 0.014f;
        if (i >= (long)(from * kRate)) sum += b * b;
    }
    return 10 * log10(sum / (seconds * kRate) + 1e-9);
}

// Where the sound bends from one frame to the next far more than it does around there: a click.
static int clicks(double from, double to) {
    int found = 0;
    double last = -1;
    for (long i = (long)(from * kRate); i < (long)(to * kRate); i++) {
        double bend = fabs(sg_out[i + 1] - 2.0 * sg_out[i] + sg_out[i - 1]);
        if (bend < 0.02 || i / (double)kRate - last < 0.02) continue;
        double around = 0;
        for (long k = i - 800; k < i + 800; k++) if (labs(k - i) > 130) around = fmax(around, fabs(sg_out[k + 1] - 2.0 * sg_out[k] + sg_out[k - 1]));
        if (bend < 3 * around) continue;
        last = i / (double)kRate;
        found++;
        printf("click at %.3f s: %.3f, against %.3f around it\n", last, bend, around);
    }
    return found;
}

// The strongest of a run of frequencies about `hertz`, in semitones from it.
static double offKey(double at, double seconds, double hertz) {
    double best = 0, most = -1;
    for (double cents = -200; cents <= 200; cents += 5) {
        double f = hertz * pow(2, cents / 1200), a = 0, b = 0;
        for (long i = (long)(at * kRate); i < (long)((at + seconds) * kRate); i++) a += sg_out[i] * cos(2 * M_PI * f * i / kRate), b += sg_out[i] * sin(2 * M_PI * f * i / kRate);
        if (hypot(a, b) > most) most = hypot(a, b), best = cents / 100;
    }
    return best;
}

// What was played from `from` on, a line for each half second: how loud it is (dB), its low end and its top alone, its loudest frame, and each song's own tone.
static void levels(const char *name, double from, double to) {
    for (double t = from; t < to; t += 0.5) {
        double all = 0, low = 0, high = 0, top = 0, tones[3] = {0};
        float a = 0, b = 0, c = 0;
        long at = (long)(t * kRate);
        for (long i = at - 4000; i < at + kRate / 2; i++) {
            float x = sg_out[i];
            a += (x - a) * 0.014f, b += (a - b) * 0.014f, c += (x - c) * 0.4f;
            if (i < at) continue;
            all += x * x, low += b * b, high += (x - c) * (x - c), top = fmax(top, fabsf(x));
        }
        for (int s = 0; s < 3; s++) for (double u = t; u < t + 0.5; u += 0.01) tones[s] = fmax(tones[s], tone((long)(u * kRate), kSongs[s].tone));
        printf("%s %.1f s: %.1f dB, low %.1f, high %.1f, top %.2f, tones %.3f %.3f %.3f\n", name, t, 10 * log10(all / (kRate / 2) + 1e-9), 10 * log10(low / (kRate / 2) + 1e-9), 10 * log10(high / (kRate / 2) + 1e-9), top,
               tones[0], tones[1], tones[2]);
    }
}

static SGSingStemBar sg_marks[5];

// What the parts of a next song are to do, for songs told by hand: all take over in one key; drums with a tone of their own far off it and
// many strikes stay out, a melody in the next key with few of them lies over this one's; and the choices that leave nothing to tell.
static int recipes(void) {
    SGSingStemFacts mine[kSGSingSheetParts], other[kSGSingSheetParts];
    static const int kScale[7] = {0, 2, 4, 5, 7, 9, 11};
    for (int s = 0; s < 2; s++) {
        for (int p = 0; p < kSGSingSheetParts; p++) {
            SGSingStemFacts *facts = s ? &other[p] : &mine[p];
            *facts = (SGSingStemFacts){.heard = true, .loud = 0.1, .share = {0.1, 0.6, 0.3}, .density = 6, .full = 0.6, .tonal = 1};
            if (p == kSGSingSheetDrums) facts->tonal = 0, facts->share[0] = 0.5, facts->hits[0] = facts->hits[8] = 0.7f;
            if (p == kSGSingSheetBass) facts->share[0] = 0.8;
            for (int n = 0; n < 12; n++) facts->notes[n] = -0.34f;
            for (int k = 0; k < 7; k++) facts->notes[kScale[k]] = 0.24f;
        }
    }
    int bad = 0;
    void (^say)(const char *, SGSingRecipe) = ^(const char *name, SGSingRecipe recipe) {
        printf("recipe: %s: the drums %s, the bass %s, the melody %s (%.2f, all %.2f)\n", name, SGSingActionText(recipe.does[1]), SGSingActionText(recipe.does[2]), SGSingActionText(recipe.does[3]), recipe.score, recipe.full);
    };
    SGSingRecipe same = SGSingRecipeOf(kSGSingRecipeAuto, mine, other, 0, 0);
    say("two in one key", same);
    bad += same.does[1] || same.does[2] || same.does[3];
    SGSingStemFacts *drums = &other[kSGSingSheetDrums], *melody = &other[kSGSingSheetRest];
    drums->tonal = 1, drums->share[0] = 0.8, drums->density = 20;
    for (int n = 0; n < 12; n++) drums->notes[n] = n == 1 ? 0.95f : -0.09f;
    melody->density = 1, melody->full = 0.2;
    SGSingRecipe picks = SGSingRecipeOf(kSGSingRecipeAuto, mine, other, 0, 1);
    say("an 808 off its key, a melody with room in it", picks);
    bad += picks.does[1] != kSGSingKeeps || picks.does[2] != kSGSingSwaps || picks.does[3] != kSGSingLayers;
    SGSingRecipe full = SGSingRecipeOf(kSGSingRecipeFull, mine, other, 0, 1), groove = SGSingRecipeOf(kSGSingRecipeGroove, mine, other, 0, 1);
    bad += full.does[1] || full.does[3] || groove.does[1] || groove.does[2] || groove.does[3] != kSGSingKeeps;
    float *tone = calloc(4 * kRate, 4);
    for (int i = 0; i < 4 * kRate; i++) tone[i] = 0.1414f * sinf(2 * (float)M_PI * 997 * i / kRate);
    const double loud = SGSingLoudness(tone, 4 * kRate, kRate);
    printf("recipe: a tone of 0.1 at 997 Hz is %.4f loud (0.108)\n", loud);
    free(tone);
    return bad + (fabs(loud - 0.108) > 0.002);
}

// The low end over the way over, against that of the song alone before it: the quietest bar, and the longest hole. And the highest peak of all.
static int lowEnds(void) {
    const double from = sg_overFrom + (sg_both || sg_pair ? 2.4 : 0), to = sg_joined[1], bar = 1.6;
    double sum = 0, worst = INFINITY, at = 0, hole = 0, run = 0, holeAt = 0, top = 0;
    int count = 0;
    for (double t = sg_overFrom - 12; t < sg_overFrom; t += 0.1) sum += pow(10, lowEnd(t, 0.1) / 10), count++;
    const double usual = 10 * log10(sum / count);
    for (double t = from; t + bar <= to; t += 0.1) {
        const double here = lowEnd(t, bar);
        if (here < worst) worst = here, at = t;
    }
    for (double t = from; t < to; t += 0.05) {
        run = lowEnd(t, 0.05) < usual - 18 ? run + 0.05 : 0;
        if (run > hole) hole = run, holeAt = t;
    }
    // The blow as the next song comes in: the loudest half second of the low end in the two bars after it, against that of the way over's second half.
    double blow = -99, held = -99;
    for (double t = to - 0.2; t < to + 4; t += 0.05) blow = fmax(blow, lowEnd(t, 0.5));
    for (double t = (from + to) / 2; t < to - 1; t += 0.05) held = fmax(held, lowEnd(t, 0.5));
    printf("the low end is %+.1f dB louder at its loudest as the next song comes in than on the way there\n", blow - held);
    for (long i = kRate; i < (kSeconds - 1L) * kRate; i++) top = fmax(top, fabsf(sg_out[i]));
    for (double t = from - 6; t < to + 9; t += 0.5) {
        double all = 0, peak = 0;
        for (long i = (long)(t * kRate); i < (long)((t + 0.5) * kRate); i++) all += sg_out[i] * sg_out[i], peak = fmax(peak, fabsf(sg_out[i]));
        printf("low: %+.1f s%s: %.1f dB, low end %.1f, top %.2f\n", t - from, t < from ? " alone" : t < to ? "" : " next", 10 * log10(all / (kRate / 2) + 1e-9), lowEnd(t, 0.5), peak);
    }
    printf("the way over was from %.1f to %.1f s; the low end was %.1f dB before it, %.1f in its quietest %.1f s (at %+.1f), and gone for %.2f s at the most (to %+.1f); the highest peak is %.3f\n", from, to, usual, worst, bar, at - from, hole, holeAt - from, top);
    // As long as the length asked for is, whatever tempo the song was told to have on the way.
    return (from < 5 || to < from + 8 || to - from > (sg_cross == 1 ? 21 : 56)) + (worst < usual - 9) + (hole > 1.3) + (top >= 0.85) + (blow - held > 7);
}

// How loud a stretch is, in dB.
static double levelOf(double from, double seconds) {
    double sum = 0;
    for (long i = (long)(from * kRate); i < (long)((from + seconds) * kRate); i++) sum += sg_out[i] * sg_out[i];
    return 10 * log10(sum / (seconds * kRate) + 1e-9);
}

// Where the next song's first bar is that is all its own: a while after it came in, as it is gone into a bar sooner for its voice.
static double entryOf(int c) {
    return sg_joined[c] + (c == 1 ? kSongs[1].first + 21 * 240 / kSongs[1].bpm - sg_from[1] : kSongs[c].first);
}

static double sg_second = -1;
static void mashInSecond(void) {
    if (atomic_load(&sg_track) == 1 && SGSingMashupPhase() == SGSingStemAlone) {
        after(4, ^{
            sg_second = now() - sg_began;
            SGSingMashupClips(@[@"song 2"]);
            SGSingMashupOver(@"song 2");
        });
        return;
    }
    after(0.2, ^{ mashInSecond(); });
}

static void writeSound(const char *path) {
    FILE *file = fopen(path, "wb");
    if (!file) return;
    uint32_t frames = kSeconds * kRate, bytes = frames * 2, head[11] = {0x46464952, 36 + bytes, 0x45564157, 0x20746d66, 16, 0x00010001, kRate, kRate * 2, 0x00100002, 0x61746164, bytes};
    fwrite(head, 4, 11, file);
    for (uint32_t i = 0; i < frames; i++) {
        int16_t value = (int16_t)(fmaxf(-1, fminf(sg_out[i], 1)) * 32767);
        fwrite(&value, 2, 1, file);
    }
    fclose(file);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        for (int i = 1; i < argc; i++) sg_slow |= !strcmp(argv[i], "slow"), sg_noClip |= !strcmp(argv[i], "noclip"), sg_loads |= !strcmp(argv[i], "loads"), sg_holds |= !strcmp(argv[i], "held"), sg_clean |= !strcmp(argv[i], "clean"), sg_begins |= !strcmp(argv[i], "begins"), sg_hands |= !strcmp(argv[i], "hands"), sg_loud |= !strcmp(argv[i], "loud"), sg_modes |= !strcmp(argv[i], "modes");
        for (int i = 1; i < argc; i++) if (!strcmp(argv[i], "groove") || !strcmp(argv[i], "texture")) sg_keeps = true, sg_recipe = argv[i][0] == 'g' ? 2 : 3;
        const char *folder = NULL;
        for (int i = 1; i < argc; i++) {
            sg_holes |= !strcmp(argv[i], "holes");
            sg_both |= !strcmp(argv[i], "both");
            if (!strcmp(argv[i], "pair") && i + 1 < argc) sg_pair = true, folder = argv[i + 1];
            if (!strcmp(argv[i], "long")) sg_cross = 0;
            sg_full |= !strcmp(argv[i], "full");
            sg_starve |= !strcmp(argv[i], "starve");
        }
        if (sg_holes || sg_pair) sg_key = 0, sg_recipe = sg_full ? 1 : 0;
        sg_clean |= sg_starve;
        const bool worse = sg_starve || sg_holes || sg_pair || sg_slow || sg_noClip || sg_loads || sg_holds || sg_begins || sg_hands || sg_keeps || sg_loud || sg_modes;
        int bad = 0;
        setvbuf(stdout, NULL, _IOLBF, 0);
        if (sg_clean) sg_key = 0;
        if (!worse && !sg_clean) bad += stretches() + beds() + keys() + drops() + windows() + recipes();
        for (int s = 0; s < 3; s++) sg_clean ? makeClean(s) : make(s);
        if (sg_holes) makeParts(0, sg_both ? (int[8]){1, 0, 0, 1, 0, 0, 0, 1} : (int[8]){1, 1, 1, 1, 1, 1, 1, 1}), makeParts(1, (int[8]){0, 0, 0, 1, 0, 1, 0, 0});
        static const char *const kNames[] = {"v", "d", "b"};
        for (int s = 0; s < 2 && sg_pair; s++) {
            sg_sound[s] = readAll(folder, s, "mix");
            for (int p = 0; p < 3; p++) sg_parts[s][p] = readAll(folder, s, kNames[p]);
        }
        if (sg_starve) for (int s = 0; s < 3; s++) for (long i = 0; i < 200L * kRate; i++) sg_sound[s][i] *= 1.3f;
        if (sg_loud) for (long i = 0; i < 200L * kRate; i++) sg_sound[0][i] *= 0.4f, sg_sound[1][i] *= 1.6f;
        sg_out = calloc((size_t)(kSeconds + 1) * kRate, sizeof(float));
        sg_engine = SGSingEngineCreate();
        SGSingEngineSetSeparator(sg_engine, [[Shares alloc] initWithModel:nil]);
        SGSingEngineSetLevel(sg_engine, 1);
        SGSingMashupMayHold(!sg_loads);
        if (sg_loads) after(45, ^{ SGSingMashupMayHold(true); });
        SGSingEngineSetOn(sg_engine, true);
        SGSingGlideOn(sg_engine, YES);
        SGSingMashupStart(sg_engine, @"song 0");
        pthread_t thread;
        pthread_create(&thread, NULL, play, NULL);
        sg_began = now();
        clocks();
        watch();
        if (worse && !sg_starve) SGSingMashupClips(@[@"song 1"]);
        if (sg_starve) {
            // Skipped on by hand, each time to a song of which Spotify has a third of a second, and the rest a second later.
            for (int k = 0; k < 8; k++) after(6 + 7 * k, ^{ skipTo((k + 1) % 3, SGSingLeaveNow); });
        }
        if (sg_begins) {
            // A song tapped on: it goes on from some bars before its best part, and its stretch begins there.
            after(12, ^{ skipTo(1, SGSingLeaveNow); });
            after(20, ^{ SGSingMashupClips(@[@"song 2"]); });
        }
        if (sg_hands) {
            after(8, ^{ SGSingMashupSetVolume(SGSingMixBass, 0), SGSingMashupSetVolume(SGSingMixDrums, 0), SGSingMashupSetVolume(SGSingMixMelody, 0); });
            after(11, ^{ for (int p = 0; p < kSGSingMixParts; p++) SGSingMashupSetVolume((SGSingMixPart)p, 1); });
            after(12, ^{ SGSingMashupSetSpeed(1.2); });
            after(16, ^{ SGSingMashupSetSpeed(1); });
            after(17, ^{ SGSingMashupOver(@"song 1"); });
            // Off its middle it holds the way over back, which is due 8 s after the mashup began.
            after(23, ^{ SGSingMashupSetFader(-1); });
            after(26, ^{ SGSingMashupSetFader(1); });
            after(29, ^{ SGSingMashupSetFader(0); });
        }
        if (sg_modes) {
            // Nearly all of the song, then a short stretch of it, none at all, a short one again; and there it is told to stay.
            sg_cross = 2;
            after(12, ^{ sg_marks[0] = SGSingMashupBar(), sg_cross = 1; });
            after(12.5, ^{ sg_marks[1] = SGSingMashupBar(), sg_cross = 3; });
            after(13, ^{ sg_marks[2] = SGSingMashupBar(), sg_cross = 1; });
            after(13.5, ^{ sg_marks[3] = SGSingMashupBar(), SGSingMashupStay(); });
            after(14, ^{ sg_marks[4] = SGSingMashupBar(); });
        }
        if (sg_holds) {
            after(kOverAt, ^{ SGSingMashupOver(@"song 1"); });
            after(17, ^{ SGSingMashupHurry(YES); });
        }
        if (!worse) {
            after(kOverAt, ^{
                SGSingMashupClips(@[@"song 2", @"song 1"]);
                SGSingMashupOver(@"song 2");
            });
            after(kBackAt, ^{
                SGSingMashupOver(nil);
                SGSingMashupClips(@[@"song 1", @"song 2"]);
            });
            // The second song has it with the third from where it is alone on.
            dispatch_async(dispatch_get_main_queue(), ^{ mashInSecond(); });
        }
        after(sg_loud || sg_keeps || sg_modes || sg_holes || sg_pair ? 80 : 155, ^{ SGSingMashupClips(@[]); });
        while (!atomic_load(&sg_done)) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        if (argc > 1 && strstr(argv[argc - 1], ".wav")) writeSound(argv[argc - 1]);
        if (sg_starve) {
            const int found = clicks(1, 70);
            printf(found ? "FAILED: %d clicks where the sound is late or over full scale\n" : "all right (%d clicks)\n", found);
            return found != 0;
        }
        // Silence: nothing at all for longer than a beat of the slowest and a little.
        long quiet = 0, longest = 0, where = 0;
        for (long i = 4 * kRate; i < (kSeconds - 1L) * kRate; i++) {
            quiet = fabsf(sg_out[i]) < 1e-4f ? quiet + 1 : 0;
            if (quiet > longest) longest = quiet, where = i;
        }
        printf("longest silence %.3f s, ending at %.2f s\n", longest / (double)kRate, where / (double)kRate);
        // A seek is a wait of its own.
        bad += longest > kRate * (sg_begins ? 1.0 : 0.45);
        static Hit one[600], two[600];
        if (sg_holes || sg_pair) {
            bad += lowEnds();
            printf(bad ? "FAILED: %d\n" : "all right (%d)\n", bad);
            return bad != 0;
        }
        if (sg_hands) {
            // How loud each song's tone is, in the middle of each thing done; and how fast its beats are.
            double (^most)(int, double, double) = ^double(int song, double from, double to) {
                double loud = 0;
                for (double t = from; t < to; t += 0.004) loud = fmax(loud, tone((long)(t * kRate), kSongs[song].tone));
                return loud;
            };
            double (^beats)(double, double) = ^double(double from, double to) {
                static Hit found[100];
                int count = hits(kSongs[0].tone, from, to, found);
                return count > 1 ? (found[count - 1].at - found[0].at) / (count - 1) : 0;
            };
            const double whole = most(0, 5, 7.5), voice = most(0, 8.8, 10.8), fast = beats(13, 15.8), slow = beats(4.5, 7.8), both[2] = {most(0, 20.5, 22.8), most(1, 20.5, 22.8)};
            const double one[2] = {most(0, 23.8, 25.8), most(1, 23.8, 25.8)}, other[2] = {most(0, 26.8, 28.8), most(1, 26.8, 28.8)};
            printf("a voice alone is %.2f of the song (0.1); at 1.2 its beats are %.3f s apart, from %.3f (0.417 of 0.5)\n", voice / whole, fast, slow);
            printf("of %.3f alone, in a mashup the two are %.3f and %.3f; at its one end %.3f and %.3f, at the other %.3f and %.3f\n", whole, both[0], both[1], one[0], one[1], other[0], other[1]);
            bad += fabs(voice / whole - 0.1) > 0.04 || fabs(fast - 0.4167) > 0.006 || fabs(slow - 0.5) > 0.004;
            bad += one[1] > 0.01 || one[0] < 0.6 * whole || other[0] > 0.01 || other[1] < 0.8 * both[1];
            printf(bad ? "FAILED: %d\n" : "all right (%d)\n", bad);
            return bad != 0;
        }
        if (sg_modes) {
            for (int k = 0; k < 5; k++) printf("bar %d: %.1f of %.1f, mark %.1f\n", k, sg_marks[k].at, sg_marks[k].to, sg_marks[k].mark);
            printf("the next song came in at %.1f s; the bar went backward %d times\n", sg_joined[1], sg_drops);
            // At once: sooner, away, there again, and further on.
            bad += sg_marks[0].mark < 100 || sg_marks[1].mark < 0 || sg_marks[1].mark > 60 || sg_marks[1].to > sg_marks[0].to - 40 || sg_marks[2].mark >= 0 || sg_marks[3].mark < 0 || sg_marks[3].mark > 60;
            bad += sg_marks[4].mark < sg_marks[3].mark + 10 || sg_marks[4].at < sg_marks[3].at || fabs(sg_joined[1] - sg_marks[4].to - 2) > 8 || sg_drops > 0;
            printf(bad ? "FAILED: %d\n" : "all right (%d)\n", bad);
            return bad != 0;
        }
        if (sg_loud || sg_keeps) {
            const double bar = 240 / kSongs[1].bpm, entry = entryOf(1), was = 240 / kSongs[0].bpm;
            levels(sg_loud ? "loud:" : "keeps:", entry - 20, entry + 24);
            // From half a second to the next, over the way over and the bars after it, no step up or down that is heard as one.
            double deepest = 0, highest = 0, usual = levelOf(entry - 6 * bar, 4 * bar), alone = levelOf(entry - 16 - 5 * was, 4 * was);
            for (double t = entry - 7 * bar; t < entry + 8 * bar; t += bar / 4) {
                const double here = levelOf(t, bar / 2) - usual;
                deepest = fmin(deepest, here);
                if (t < entry + bar) highest = fmax(highest, here + usual - alone);
            }
            printf("the next song came in at %.1f s, its first bar at %.1f; against the song alone, it is %.1f dB there and %.1f a while after; against the bars before, the quietest half bar %.1f\n", sg_joined[1], entry, levelOf(entry, bar) - alone, levelOf(entry + 9 * bar, bar) - alone, deepest);
            bad += sg_joined[1] < 20 || deepest < -9 || highest > 5;
            if (sg_loud) bad += levelOf(entry, bar) - alone > 3.5 || levelOf(entry + 9 * bar, bar) - levelOf(entry, bar) < 1.5;
            // How much of the old song is there, bar for bar back from the entry: what it keeps is there to the last bar, and gone in the next.
            double whole = 0, shares[8] = {0}, after = 0;
            for (double t = 6; t < 10; t += 0.004) whole = fmax(whole, tone((long)(t * kRate), kSongs[0].tone));
            for (int k = 0; k < 8; k++) for (double t = entry - (k + 1) * was; t < entry - k * was - 0.05; t += 0.004) shares[k] = fmax(shares[k], tone((long)(t * kRate), kSongs[0].tone) / whole);
            for (double t = entry + 0.1; t < entry + 3 * bar; t += 0.004) after = fmax(after, tone((long)(t * kRate), kSongs[0].tone) / whole);
            printf("of the old song, from 8 bars before to the last:");
            for (int k = 7; k >= 0; k--) printf(" %.2f", shares[k]);
            printf(", and %.2f after\n", after);
            bad += after > 0.12;
            if (sg_keeps) bad += shares[1] < 0.14 || shares[2] < 0.16;   // three tenths of it is its melody, two its bass, and all of it a fifth lower with two songs
            // From 80 s on nothing is next, and the songs are gone through as they are.
            printf("the bar went backward %d times, last by %.1f s at %.1f s\n", sg_drops, sg_drop, sg_dropAt);
            bad += sg_drops > 0 && sg_dropAt < 80;
            printf(bad ? "FAILED: %d\n" : "all right (%d)\n", bad);
            return bad != 0;
        }
        if (sg_begins) {
            printf("the song tapped on was gone into at %.1f s (32), and the one after it in at %.1f s; the bar went backward %d times, %.2f s at worst (at %.1f s)\n", sg_from[1], sg_joined[2], sg_drops, sg_drop, sg_dropAt);
            // Its bar begins anew where it is gone into, a moment after it began.
            bad += fabs(sg_from[1] - 32) > 0.1 || sg_joined[2] < 35 || sg_joined[2] > 100 || sg_drops > 1 || sg_drop > 1.5;
            printf(bad ? "FAILED: %d\n" : "all right (%d)\n", bad);
            return bad != 0;
        }
        if (worse) {
            int a = hits(kSongs[0].tone, 6, kSeconds - 5, one), b = hits(kSongs[1].tone, 6, kSeconds - 5, two), both = 0;
            for (int i = 0; i < b; i++) for (int k = 0; k < a; k++) both += fabs(one[k].at - two[i].at) < 0.04;
            printf("the new song in at %.1f s, the old one over at %.1f s, %d beats of both; the bar went backward %d times\n", b ? two[0].at : -1, a ? one[a - 1].at : -1, both, sg_drops);
            bad += !b || !a || one[a - 1].at > (sg_loads ? 140 : sg_holds ? 45 : 90) || both < (sg_noClip ? 0 : sg_slow ? 3 : 6) || sg_drops > 0;
            printf(bad ? "FAILED: %d\n" : "all right (%d)\n", bad);
            return bad != 0;
        }
        if (sg_clean) {
            int found = clicks(4, kSeconds - 2);
            for (int c = 1; c < 3; c++) {
                // The next song's root, where its first chord is played in the bars after it came in and a while later.
                double joined = sg_joined[c] > 0 ? entryOf(c) : 0, bar = 240 / kSongs[c].bpm, root = 261.63 * pow(2, c / 12.0);
                printf("song %d came in at %.1f s, off its key by", c, joined);
                for (int k = 0; joined > 0 && k < 14 && joined + (k + 1) * bar < kSeconds - 2; k++) printf(" %.2f", offKey(joined + k * bar + 0.3, bar - 0.6, root));
                printf(" semitones, bar for bar\n");
                bad += joined <= 0;
            }
            double loudest = 0;
            for (long i = 0; i < (long)kSeconds * kRate; i++) loudest = fmax(loudest, fabs(sg_out[i]));
            printf("the loudest sample is %.3f\n", loudest);
            bad += loudest > 0.999;
            printf("%d clicks; the bar went backward %d times\n", found, sg_drops);
            bad += found > 0 || sg_drops > 0;
            printf(bad ? "FAILED: %d\n" : "all right (%d)\n", bad);
            return bad != 0;
        }
        // The mashup: the clip's beat heard between, on the first song's (as heard before it), and gone 3 s after.
        int main0 = hits(kSongs[0].tone, 4, kOverAt - 0.2, one), all = hits(kSongs[2].tone, kOverAt, kBackAt, two), clip = 0;
        for (int i = 0; i < all; i++) if (two[i].loud > 0.02) two[clip++] = two[i];
        // Beside the first song's voice, which goes along with the clip's tempo: from 120 beats a minute to its 98 or as near as it goes.
        static Hit voice[600];
        int sung = hits(kSongs[0].tone, kOverAt, kBackAt, voice), beside = 0;
        double apart = 0, slowest = 0;
        for (int i = 0; i < clip; i++) {
            double near = 9;
            for (int k = 0; k < sung; k++) if (fabs(voice[k].at - two[i].at) < fabs(near)) near = voice[k].at - two[i].at;
            if (fabs(near) < 0.12) apart = fmax(apart, fabs(near)), beside++;
            if (i && two[i].at - two[i - 1].at < 0.8) slowest = fmax(slowest, two[i].at - two[i - 1].at);
        }
        double started = clip ? two[0].at - kOverAt : -1;
        int left = 0, late = hits(kSongs[2].tone, kBackAt + 3, 42, two);
        for (int i = 0; i < late; i++) left += two[i].loud > 0.02;
        printf("mashup: started %.1f s after it was asked for, %d beats of the clip, %d of them beside the voice's, %.0f ms off at most, the slowest %.3f s (from 0.5 to 0.612), %d still heard 3 s after its end\n", started, clip, beside, apart * 1000, slowest, left);
        bad += !main0 || clip < 8 || beside < 4 || apart > 0.03 || left > 0 || slowest < 0.54 || slowest > 0.65;
        printf("the bar went backward %d times, %.2f s at worst (at %.1f s)\n", sg_drops, sg_drop, sg_dropAt);
        bad += sg_drops > 0;
        for (int c = 0; c < 2; c++) {
            // From where the way over began, by itself or out of the mashup, to a while after the next song came in.
            const double joined = sg_joined[c + 1] > 0 ? entryOf(c + 1) : 0, from = c ? sg_second : kBackAt + 2, barLasts = 240 / kSongs[c].bpm;
            if (joined < from + 6 || joined > kSeconds - 12) {
                printf("song %d never came in (%.1f)\n", c + 1, joined);
                bad++;
                continue;
            }
            int a = hits(kSongs[c].tone, from, joined + 8, one), b = hits(kSongs[c + 1].tone, from, joined + 8, two);
            levels(c ? "over 1:" : "over 0:", joined - 14, joined + 5);
            double worst = 0, whole = 0, last = 0;
            int both = 0;
            for (int i = 0; i < b; i++) {
                double near = 9;
                for (int k = 0; k < a; k++) if (fabs(one[k].at - two[i].at) < fabs(near)) near = one[k].at - two[i].at;
                if (fabs(near) < 0.12) worst = fmax(worst, fabs(near)), both++;
            }
            // How much of the old song's tone is there, bar for bar, back from where the next song came in: down a part at a time, its voice the last of it.
            double shares[10] = {0};
            for (double t = (c ? sg_second : kOverAt) - 5; t < (c ? sg_second : kOverAt); t += 0.004) whole = fmax(whole, tone((long)(t * kRate), kSongs[c].tone));
            for (int k = 9; k >= -1; k--) {
                double most = 0, theirs = 0;
                for (double t = joined - (k + 1) * barLasts; t < joined - k * barLasts; t += 0.004) most = fmax(most, tone((long)(t * kRate), kSongs[c].tone)), theirs = fmax(theirs, tone((long)(t * kRate), kSongs[c + 1].tone));
                if (k >= 0) shares[k] = most / whole;
                else last = most / whole;
                printf("song %d, %d bars before the next one: %.2f of it, %.3f of the next one, the low end %.1f dB\n", c, k + 1, most / whole, theirs, lowEnd(joined - (k + 1) * barLasts, barLasts));
            }
            // It comes in with up to a bar before its first beat: the drop is where the low end rises the most.
            double rise = -99;
            for (double t = joined - 0.1; t < joined + 1.2 * barLasts; t += 0.04) rise = fmax(rise, lowEnd(t, 0.2 * barLasts) - lowEnd(t - 0.4 * barLasts, 0.36 * barLasts));
            printf("song %d came in at %.1f s; %d beats of both, %.0f ms apart at most; its low end drops in by %.1f dB\n", c + 1, joined, both, worst * 1000, rise);
            bad += both < 8 || worst > 0.04 || last > 0.08 || rise < 3;
            for (int k = 8; k >= 1; k--) bad += shares[k] > shares[k + 1] + 0.1;
            // By itself its melody goes first, and its drums stay for half of the way.
            if (!c) bad += shares[7] < 0.7 || shares[6] < 0.35 || shares[3] > 0.55 || shares[3] < 0.15 || shares[1] > 0.15;
        }
        printf("the second song was gone into at %.1f s (40, and a bar sooner), the third at %.1f s (0)\n", sg_from[1], sg_from[2]);
        bad += fabs(sg_from[1] - 40 + 240 / 126.5) > 0.1 || sg_from[2] != 0;
        printf(bad ? "FAILED: %d\n" : "all right (%d)\n", bad);
        return bad != 0;
    }
}
