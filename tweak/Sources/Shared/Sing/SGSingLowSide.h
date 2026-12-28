// The low end of an 808 that the model gives to the drums, handed over to the bass: solo, volume, and the way from one song over to the
// next then treat it as the bass it is. What is taken from the one is given to the other, so the two together are what they were, and a
// song that is told apart well is left as it is: its bass has a low end of its own, or its kick is over as soon as it is struck.
// Plain C, any thread.
#include <math.h>
#include <stdint.h>
#include "SGSingPass.h"

static const double kSGSingLowSide = 120;   // hertz

// How much of it goes over, 0 to 0.85, by both in one channel, over two seconds or more.
static inline float SGSingLowShare(const float *drums, const float *bass, uint64_t frames, double rate) {
    enum { kMost = 4096 };
    float levels[kMost], top = 0;
    SGSingPass one = {0}, other = {0};
    SGSingPassSet(&one, kSGSingLowSide, rate);
    other = one;
    const uint64_t hop = (uint64_t)(rate / 100);
    double mine = 0, theirs = 0, sum = 0;
    int count = 0;
    for (uint64_t i = 0; i < frames && count < kMost; i++) {
        const float d = SGSingPassLow(&one, drums[i]), b = SGSingPassLow(&other, bass[i]);
        mine += d * d, theirs += b * b, sum += d * d;
        if ((i + 1) % hop) continue;
        levels[count] = (float)sqrt(sum / (double)hop);
        top = fmaxf(top, levels[count++]);
        sum = 0;
    }
    if (count < 50 || top < 0.02f) return 0;
    // A kick is gone within a tenth of a second; an 808 rings on up to the next.
    int rings = 0, struck = 0;
    for (int i = 0, since = 1000; i < count; i++) {
        since = levels[i] > 0.6f * top ? 0 : since + 1;
        struck += since < 40;
        rings += since < 40 && levels[i] > 0.3f * top;
    }
    const double rung = struck ? (double)rings / struck : 0, weak = sqrt(theirs / fmax(mine, 1e-12));
    double a = fmax(0, fmin((0.6 - weak) / 0.35, 1)), b = fmax(0, fmin((rung - 0.4) / 0.2, 1));
    a *= a * (3 - 2 * a), b *= b * (3 - 2 * b);
    return (float)(0.85 * a * b);
}
