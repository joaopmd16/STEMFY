#include <math.h>
#include <stdlib.h>
#include "SGSingBeat.h"
#include "SGSingWindow.h"

static const int kBars[] = {16, 8, 32};
// Of what the two share at the most, by the length: bars, as they are felt, and seconds, 49.5 being 16 bars at 78 beats a minute. A short one is
// short however ill the two go together: it is for going on to the next song soon.
static const int kMostBars[] = {24, 8, 32};
static const double kMost[] = {49.5, 18, 49.5};
static const double kMostAlone[] = {68, 33, 68};     // and the song is by itself: sixteen bars even of a slow one, eight in a short stretch
// Two songs that go well together go over in half the bars, but no sooner than this: under it the four parts change one upon the other.
static const double kLeastShared[] = {24, 0, 24};
static const double kUsual = 120;        // beats a minute, where not known

int SGSingHoursApart(int one, int other) {
    if (one < 0 || other < 0) return -1;
    int apart = abs(SGSingCamelot(one) - SGSingCamelot(other));
    if (apart > 6) apart = 12 - apart;
    return apart + ((one < 12) != (other < 12));
}

double SGSingTempoOff(double bpm, double other) {
    return bpm > 0 && other > 0 ? fabs(SGSingFoldPeriod(other, bpm) / bpm - 1) : -1;
}

SGSingWindow SGSingWindowOf(int length, SGSingPair pair, double least) {
    if (length < 0 || length > 2) length = 0;
    const int base = kBars[length], felt = pair.half ? 2 : 1;
    const double bar = 240 / (pair.bpm > 0 ? pair.bpm : kUsual), off = SGSingTempoOff(pair.bpm, pair.otherBpm);
    const int hours = SGSingHoursApart(pair.key, pair.otherKey);
    SGSingWindow window = {.phrase = 8 * felt, .times = 1};
    // What is not known counts as neither near nor far.
    if (hours >= 0 && hours <= 1 && off >= 0 && off <= 0.03) {
        window.times = 0.5;
    } else {
        const int far = (hours >= 3) + (off > 0.06);
        window.times = far == 2 ? 2 : far ? 1.5 : 1;
    }
    const int most = (int)(floor(kMost[length] / bar / 4 + 1e-6)) * 4;
    int shared = (int)lround(fmin(base * window.times, kMostBars[length]) * felt / 4) * 4;
    if (shared > most) shared = most;
    if (shared < 4) shared = 4;
    while (shared * bar < kLeastShared[length] - 0.01 && shared + 4 <= most) shared += 4;
    while (shared * bar < least) shared += 2;
    window.shared = shared;
    window.alone = base * felt;
    while (window.alone > 8 * felt && window.alone * bar > kMostAlone[length]) window.alone -= 8 * felt;
    return window;
}

int SGSingMatch(SGSingPair pair) {
    static const double kKeys[] = {1, 0.92, 0.6, 0.35, 0.2, 0.1, 0.05, 0};
    const int hours = SGSingHoursApart(pair.key, pair.otherKey);
    const double off = SGSingTempoOff(pair.bpm, pair.otherBpm);
    if (hours < 0 && off < 0) return -1;
    const double key = hours < 0 ? 0.5 : kKeys[hours > 7 ? 7 : hours], tempo = off < 0 ? 0.5 : fmax(0, fmin(1, 1 - (off - 0.02) / 0.18));
    return (int)lround(100 * (0.6 * key + 0.4 * tempo));
}
