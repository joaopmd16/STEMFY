// The way over to the next song, made in advance out of its clip and laid under the voice of the song that plays (SGSingMashup.m). Its
// parts take the place of this song's one after another, each a quarter of the way after the last: its drums, from the cymbals down to the
// kick, which goes over on a bar; its bass, at once on a bar; its melody, up out of the highs as this song's closes; and the voice at the
// end, which is the next song itself (SGSingPass.h). The last two beats before that are without a low end: so its beat drops as it comes in. This song's voice is over all of it to there, while
// the tempo glides to the next song's own; and some bars of that song follow at that, for as long as it is late. After Passable's transitions
// (github.com/nikolaus018/passable, MIT License, Copyright (c) 2026 Nikolaus Marek), whose stretcher it goes through (SGSingStretch.h).
#import <Foundation/Foundation.h>
#import "SGSingClip.h"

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
    bool slides;              // that song comes in in this key too and goes back to its own by itself (SGSingEngineSetKey), so what follows is in it as well
    float gain;               // the loop's, to be as loud as the song that plays
    float level;              // and of the next song on the way to it, no louder than it goes on from as it comes in; 0 for the loop's
} SGSingBedPlan;

// Where each part has its turn in a way of that many bars, and what it takes of the quarter it has: half of that is `share` 0.5, and four bars
// the most. `apart`, whether its drums and bass are told apart.
void SGSingBedTurns(SGSingBedPlan *plan, int bars, bool apart, double share);
// The frames from the beginning of it to a beat, at the plan's rate; and the same beats of the song that plays to those frames.
double SGSingBedPlace(const SGSingBedPlan *plan, double beat);
double SGSingBedBeat(const SGSingBedPlan *plan, double frames);
// Into `bed`, whose loops are malloc'd and the caller's: all but the vocals, those `loop` has. `loop` is the clip's bars at the song's
// tempo and in a key that goes with it. False without the memory. Any thread; it takes a phone some tenths of a second.
bool SGSingBedMake(SGSingClip *clip, const SGSingBase *loop, const SGSingBedPlan *plan, SGSingBase *bed);
