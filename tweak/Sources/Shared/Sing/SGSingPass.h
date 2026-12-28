// A second-order filter (Simper's state variable one) whose corner is set now and then: what is over that, or under it. And where the
// corner is as a part of one song goes over into the same part of another: the one that comes is heard above it and the one that goes
// below it, so there are never two drum kits, or two melodies, in one place. Plain C, any thread.
#include <math.h>
#include <stdbool.h>

typedef struct { float one, two, a1, a2, a3, k; } SGSingPass;

static inline void SGSingPassSet(SGSingPass *pass, double hertz, double rate) {
    double g = tan(M_PI * fmin(hertz, 0.45 * rate) / rate);
    pass->k = (float)M_SQRT2;
    pass->a1 = (float)(1 / (1 + g * (g + pass->k))), pass->a2 = (float)g * pass->a1, pass->a3 = (float)g * pass->a2;
}

static inline float SGSingPassLow(SGSingPass *pass, float x) {
    float v3 = x - pass->two, v1 = pass->a1 * pass->one + pass->a2 * v3, v2 = pass->two + pass->a2 * pass->one + pass->a3 * v3;
    pass->one = 2 * v1 - pass->one, pass->two = 2 * v2 - pass->two;
    return v2;
}

static inline float SGSingPassHigh(SGSingPass *pass, float x) {
    float v3 = x - pass->two, v1 = pass->a1 * pass->one + pass->a2 * v3, v2 = pass->two + pass->a2 * pass->one + pass->a3 * v3;
    pass->one = 2 * v1 - pass->one, pass->two = 2 * v2 - pass->two;
    return x - pass->k * v1 - v2;
}

// The corner at `way`, 0 to 1, of the time a part takes: the drums from their cymbals down to the kick, which goes over by itself on the
// beat after; a melody from its air down to its lowest notes.
static inline double SGSingCorner(bool drums, double way) {
    way = fmax(0, fmin(way, 1));
    return drums ? 9000 * pow(150 / 9000.0, way) : 9000 * pow(200 / 9000.0, way);
}

// How loud the two are on the way over, `x` of it gone by, 0 to 1: this song goes down all the way, and the next one comes up from well under it to
// kSGSingBedEnters, as loud as which it comes in itself, to go up from there (SGSingBase's enters).
static const float kSGSingBedEnters = 0.82f;
static inline float SGSingBedEven(double x) { return x <= 0 ? 0 : x >= 1 ? 1 : (float)(x * x * (3 - 2 * x)); }
static inline float SGSingBedLeaves(double x) { return 1 - 0.65f * SGSingBedEven(x); }
static inline float SGSingBedComes(double x) { return 0.6f + (kSGSingBedEnters - 0.6f) * SGSingBedEven(x / 0.8); }
