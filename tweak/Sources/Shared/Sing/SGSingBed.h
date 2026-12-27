// The way over to the next song, made in advance out of its clip and laid under the voice of the song that plays (SGSingMashup.m). Its
// parts take the place of this song's one after another, each a quarter of the way after the last: its drums, from the cymbals down to the
// kick, which goes over on a bar; its bass, at once on a bar; its melody, up out of the highs as this song's closes; and the voice at the
// end, which is the next song itself (SGSingPass.h). The last two beats before that have little of a low end: so its beat drops as it comes in. This song's voice is over all of it to there, while
// the tempo glides to the next song's own; and some bars of that song follow at that, for as long as it is late. After Passable's transitions
// (github.com/nikolaus018/passable, MIT License, Copyright (c) 2026 Nikolaus Marek), whose stretcher it goes through (SGSingStretch.h).
#import <Foundation/Foundation.h>
#import "SGSingClip.h"
#import "SGSingPass.h"
#import "SGSingRecipe.h"

typedef struct {
    double rate, period;      // the engine's, and the frames of it from beat to beat of the song that plays
    double own, first;        // of the clip, at kSGSingRate: from beat to beat, as fast or half or twice; and a bar's first beat in it
    double shift;             // semitones `loop` is from the clip
    int bar, bars;            // the bars of it `loop` was made of, from `bar` on
    int turns[kSGSingMashParts], fades[kSGSingMashParts];   // beats from its beginning to where each part of it comes in, and those it takes
    int breaks;               // the beats before the end that are without its low end
    // Its music is there already, under the voice (a mashup by hand): the beat of `loop` it begins at.
    bool on;
    int phase;
    // Beats to where the tempo begins to go, and to where the next song comes in: up to there it is in the key that goes with the voice.
    int glide, join;
    // What each part does (SGSingRecipe.h). One that only lies over this song's is thin, its low end and most of its middle taken off; one that stays
    // out is silent, and this song's goes on, both to where the next song comes in; and one that leaves its place empty is silent while this song's goes.
    SGSingAction does[kSGSingMashParts];
    float layer[kSGSingMashParts];   // how loud a layer is, as a gain on what is left of it
    float evens[kSGSingMashParts];   // by how much each part is louder than in its song, for the same part of the song that plays to be followed by one like it; 0 for as it is
    bool slides;              // that song comes in in this key too and goes back to its own by itself (SGSingEngineSetKey), so what follows is in it as well
    float gain;               // the loop's, to be as loud as the song that plays
    float low;                // how loud the low end of the song that plays is, its drums' and its bass's
    float hands;              // beats this song's bass goes on for after the turn of the next one's: to where that is struck, and a moment over it
} SGSingBedPlan;

// How loud the low end of a clip's drums and bass is, sixteenth for sixteenth from its first bar on: a loud stretch can have bars without
// any, which its average does not tell.
enum { kSGSingLowBars = 32 };
typedef struct {
    float cells[16 * kSGSingLowBars];
    int bars;
    float strong;             // of the bars that have the most of it
    short from[4 * kSGSingLowBars];   // for each beat, the one its bass is taken from (SGSingLowsFill): itself, but for a hole
    float cell;               // a sixteenth, in seconds
    float hits[4 * kSGSingLowBars];   // for each beat, how much of it is its drums'
    bool filled;
} SGSingLows;
void SGSingLowsOf(SGSingClip *clip, double first, double own, SGSingLows *lows);
// Of `count` bars from `bar` on, how loud it is in the one that has the least, against `strong`; and the most sixteenths on end without, round
// and round.
float SGSingLowsWorst(const SGSingLows *lows, int bar, int count, int *gap);
// The halves of a bar that have no low end are given the bass of ones that do, the same half of the nearest bar at the same place of four where
// there is one: a loop of a song whose bass rests for some bars has it all the way so. Then a beat that is struck is put where it would still be without for a second or so. False with none anywhere.
bool SGSingLowsFill(SGSingLows *lows);
// That, laid into the clip's bass, `into`, by the same first bar and beat.
void SGSingLowsLay(const SGSingLows *lows, SGSingClip *clip, double first, double own, float *const into[2]);
// Whether that is a low end all the way.
static inline bool SGSingLowsWhole(float worst, int gap) { return worst >= 0.4f && gap <= 10; }

// The next song's own of the parts this one keeps, for where that one's run out before their end: from `from` on, and only what the bed
// itself has not of them.
typedef struct { int16_t *sound[2]; uint64_t from, frames; } SGSingBedSpare;
static inline bool SGSingBedStays(SGSingAction does) { return does == kSGSingLayers || does == kSGSingKeeps; }

// Where each part has its turn in a way of that many bars, and what it takes of the quarter it has: half of that is `share` 0.5, and four bars
// the most. `apart`, whether its drums and bass are told apart.
void SGSingBedTurns(SGSingBedPlan *plan, int bars, bool apart, double share);
// The next song's bass has its turn where that is struck, in the first bar from which on there is a low end to the end of the way, and its
// melody after it. With no such bar this song's bass stays to the end. After SGSingBedTurns. False where that is so.
bool SGSingBedHolds(SGSingBedPlan *plan, const SGSingLows *lows);
// The frames from the beginning of it to a beat, at the plan's rate; and the same beats of the song that plays to those frames.
double SGSingBedPlace(const SGSingBedPlan *plan, double beat);
double SGSingBedBeat(const SGSingBedPlan *plan, double frames);
// The last beats' little of a low end, on a part whichever song it is of, at a frame of the bed.
typedef struct { SGSingPass pass; double thins, drops; float rate; int part; bool begun; } SGSingBedBreath;
void SGSingBedBreathes(SGSingBedBreath *breath, const SGSingBedPlan *plan, int part, double entry);
static inline float SGSingBedBreathOf(SGSingBedBreath *breath, double at, float value) {
    if (at <= breath->thins || at >= breath->drops) return value;
    const float back = (float)fmin(1, (breath->drops - at) / (0.006 * breath->rate)), in = (float)fmin(1, (at - breath->thins) / (0.03 * breath->rate));
    if (breath->part == kSGSingMashBass) return value * (1 - 0.5f * in * back);
    if (!breath->begun) SGSingPassSet(&breath->pass, breath->part == kSGSingMashDrums ? 190 : 130, breath->rate), breath->begun = true;
    return value + 0.55f * (SGSingPassHigh(&breath->pass, value) - value) * in * back;
}
// Into `bed`, whose loops are malloc'd and the caller's: all but the vocals, those `loop` has. `loop` is the clip's bars at the song's
// tempo and in a key that goes with it. False without the memory. Any thread; it takes a phone some tenths of a second.
// `spare`, NULL or where what that is goes, malloc'd too: nothing where this song keeps no part.
bool SGSingBedMake(SGSingClip *clip, const SGSingBase *loop, const SGSingBedPlan *plan, SGSingBase *bed, SGSingBedSpare *spare);
