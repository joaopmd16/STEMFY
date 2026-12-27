// What each part of the next song does on the way over: takes the place of this song's, lies over it as a thin layer, stays out while this
// one's plays on, or leaves its place empty. Told from a sheet of each song's parts (how low and how high they lie, how busy they are, what
// notes they have, where in a bar they strike) and from how the two go together. One rule is over all: one owner for each stretch of the
// spectrum, so one bass has the low end, one drum kit the kick, and one voice the middle, which goes last. Plain C, any thread; one
// SGSingSheet is one thread's at a time.
#include <stdbool.h>
#include <stdint.h>
#include "SGSingTones.h"

// SGSingEngine.h's kSGSingMash… parts, in that order.
enum { kSGSingSheetVocals, kSGSingSheetDrums, kSGSingSheetBass, kSGSingSheetRest, kSGSingSheetParts };
enum { kSGSingSheetHops = 2800 };   // hundredths of a second

typedef enum { kSGSingSwaps, kSGSingLayers, kSGSingKeeps, kSGSingLeaves } SGSingAction;
typedef enum { kSGSingRecipeAuto, kSGSingRecipeFull, kSGSingRecipeGroove, kSGSingRecipeTexture } SGSingStrategy;   // SGKeyStemRecipe

typedef struct {
    SGSingTones tones;
    float passes[4];                  // on their way: what is under 200 Hz, and under 2.5 kHz
    double power[3], hop;             // its low end, its middle and its top, the older the less; and of the hundredth of a second under way
    float level[kSGSingSheetHops];    // how loud each of the last hundredths was, a ring
} SGSingPartHeard;

typedef struct {
    SGSingPartHeard parts[kSGSingSheetParts];
    uint64_t from, hops;              // the frame the ring's count begins at, and how many were counted
    uint64_t next;                    // the frame that is to come
    double into, weight;              // frames of the hundredth under way; and of what `power` is the sum of
} SGSingSheet;

// The parts in mono from the frame `at` on; what does not follow on the last begins the ring anew, and keeps the rest.
void SGSingSheetAdd(SGSingSheet *sheet, const float *const parts[kSGSingSheetParts], uint64_t at, uint64_t frames, double rate);

// What a part is like, for the bars that `beat` (the frame of a bar's first beat) and `period` count.
typedef struct {
    bool heard;            // it is there at all
    double loud;           // RMS
    double strong;         // the same while it sounds: a bass struck twice a bar is as loud then as one that is held
    double share[3];       // of its power, what lies low, in the middle and at the top
    double density;        // strikes in a bar
    double full;           // 0 to 1: how little room it leaves, struck often or held
    double tonal;          // 0 to 1: whether it has a pitch, as a bass and an 808 do and a hi-hat does not
    float notes[12];       // SGSingTonesNotes'
    float hits[16];        // where in a bar it is struck, of length 1
} SGSingStemFacts;
void SGSingStemFactsOf(const SGSingSheet *sheet, int part, double beat, double period, double rate, SGSingStemFacts *facts);

typedef struct {
    SGSingAction does[kSGSingSheetParts];    // the voice's is always to take over, at the end
    double score;                            // of all it could be, the best; and of the parts taking over one and all
    double full;
} SGSingRecipe;
// `shift`, the semitones the next song's music is shifted by to go with this one's; `hours`, between the two keys then (SGSingHoursApart), -1
// for not known.
SGSingRecipe SGSingRecipeOf(SGSingStrategy strategy, const SGSingStemFacts mine[kSGSingSheetParts], const SGSingStemFacts other[kSGSingSheetParts], double shift, int hours);
// For the log.
const char *SGSingActionText(SGSingAction action);

// How loud a sound is to the ear, as a gain (1 for full scale): weighted as ITU-R BS.1770 has it, and without its quiet stretches.
double SGSingLoudness(const float *mono, uint64_t frames, double rate);
