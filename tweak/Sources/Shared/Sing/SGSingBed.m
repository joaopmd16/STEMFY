#import <stdatomic.h>
#import "SGSingBed.h"
#import "SGSingStretch.h"

static const double kPre = 0.05;            // seconds made ahead of the first beat, and of each place where one sound goes over into another
static const double kEarly = 0.022;         // and what comes in on a beat is there this much before it
static const double kGlides = 7;            // seconds the tempo takes from the one song's to the other's, at the most
static const double kHands = 0.07;          // seconds two basses are heard together as the one hands over to the other
static const int kAfter = 16;               // beats of the next song's own tempo, and as many again for as long as it is late

static double ownPeriod(const SGSingBedPlan *plan) {
    return plan->own * plan->rate / kSGSingRate;
}

// The tempo goes evenly from the one to the other: the frames it takes to a beat of the glide, and the beat after so many frames.
static double glideTo(double period, double to, int beats, double beat) {
    double begins = 1 / period, lasts = 2 * beats / (1 / period + 1 / to), by = (1 / to - 1 / period) / (2 * lasts);
    return fabs(by) < 1e-15 ? beat / begins : 2 * beat / (begins + sqrt(begins * begins + 4 * by * beat));
}

static double glideAt(double period, double to, int beats, double frames) {
    double lasts = 2 * beats / (1 / period + 1 / to);
    return frames / period + frames * frames * (1 / to - 1 / period) / (2 * lasts);
}

double SGSingBedPlace(const SGSingBedPlan *plan, double beat) {
    const double to = ownPeriod(plan);
    if (beat <= plan->glide) return beat * plan->period;
    double place = plan->glide * plan->period;
    if (beat <= plan->join) return place + glideTo(plan->period, to, plan->join - plan->glide, beat - plan->glide);
    return place + glideTo(plan->period, to, plan->join - plan->glide, plan->join - plan->glide) + (beat - plan->join) * to;
}

double SGSingBedBeat(const SGSingBedPlan *plan, double frames) {
    const double begins = plan->glide * plan->period, joins = SGSingBedPlace(plan, plan->join);
    if (frames <= begins) return frames / plan->period;
    if (frames <= joins) return plan->glide + glideAt(plan->period, ownPeriod(plan), plan->join - plan->glide, frames - begins);
    return plan->join + (frames - joins) / ownPeriod(plan);
}

void SGSingBedTurns(SGSingBedPlan *plan, int bars, bool apart, double share) {
    const double to = ownPeriod(plan), off = fabs(to / plan->period - 1);
    memset(plan->turns, 0, sizeof plan->turns);
    memset(plan->fades, 0, sizeof plan->fades);
    plan->join = 4 * bars;
    // There already, it has no more turns. Without a drum and a bass of its own its music comes in as one, over twice the time.
    if (!plan->on) {
        // Whole bars of the quarter of the way it has, as what goes at the end of them goes on a bar.
        const int takes = share > 0 ? 4 * MAX(1, MIN(4, (int)lround(share * bars / 4))) : 0;
        if (apart) {
            // The drums at once, within a bar; the bass a quarter of the way on; and the melody about the middle of it, half of what it takes before.
            plan->turns[kSGSingMashBass] = 4 * MAX(1, (int)lround(bars * 0.25));
            plan->turns[kSGSingMashRest] = MAX(plan->turns[kSGSingMashBass] + 4, 4 * (int)lround(bars * 0.5 - takes / 8.0));
            plan->fades[kSGSingMashDrums] = MIN(takes, 4), plan->fades[kSGSingMashRest] = takes;
        } else {
            plan->fades[kSGSingMashRest] = MIN(16, 2 * takes);
        }
    }
    plan->breaks = 2;
    // This song's melody is gone before the tempo goes: only its voice goes along with that.
    const int least = plan->turns[kSGSingMashRest] + plan->fades[kSGSingMashRest];
    // Too far for the voice to go along with, it is a short one, as that is over by then.
    int glides = off < 0.02 ? 4 : off < 0.06 || off > 0.26 ? 8 : 12;
    while (glides > 4 && (glides * (plan->period + to) / 2 > kGlides * plan->rate || plan->join - glides < least)) glides -= 4;
    plan->glide = MAX(0, plan->join - glides);
}

void SGSingLowsOf(SGSingClip *clip, double first, double own, SGSingLows *lows) {
    memset(lows, 0, sizeof *lows);
    if (own < 1) return;
    lows->bars = MAX(0, MIN(kSGSingLowBars, (int)floor(((double)clip->frames - first) / (4 * own))));
    const float by = (float)(1 - exp(-2 * M_PI * 150 / kSGSingRate));
    float a = 0, b = 0, d = 0, e = 0, bars[kSGSingLowBars] = {0};
    for (int k = 0; k < 16 * lows->bars; k++) {
        const uint64_t from = (uint64_t)(first + k * own / 4), to = MIN(clip->frames, (uint64_t)(first + (k + 1) * own / 4));
        double sum = 0, hits = 0;
        for (uint64_t i = from; i < to; i++) {
            d += (clip->parts[kSGSingMashDrums][0][i] * (1.0f / kSGSingLoopScale) - d) * by, e += (d - e) * by;
            hits += e * e;
            a += ((clip->parts[kSGSingMashDrums][0][i] + clip->parts[kSGSingMashBass][0][i]) * (1.0f / kSGSingLoopScale) - a) * by, b += (a - b) * by;
            sum += b * b;
        }
        lows->cells[k] = to > from ? (float)sqrt(sum / (double)(to - from)) : 0;
        if (to > from) lows->hits[k / 4] = fmaxf(lows->hits[k / 4], (float)sqrt(hits / (double)(to - from)));
        bars[k / 16] += lows->cells[k] * lows->cells[k] / 16;
    }
    // The loudest quarter of them.
    const int most = MAX(1, lows->bars / 4);
    double strong = 0;
    for (int n = 0; n < most && lows->bars; n++) {
        int best = 0;
        for (int k = 1; k < lows->bars; k++) if (bars[k] > bars[best]) best = k;
        strong += bars[best] / most, bars[best] = -1;
    }
    lows->strong = (float)sqrt(fmax(strong, 0));
    for (int k = 0; k < 4 * lows->bars; k++) lows->from[k] = (short)k;
    lows->cell = (float)(own / 4 / kSGSingRate);
}

bool SGSingLowsFill(SGSingLows *lows) {
    const int halves = 2 * lows->bars;
    bool has[2 * kSGSingLowBars] = {false};
    int some = 0;
    for (int k = 0; k < halves; k++) {
        float sum = 0;
        int rests = 0;
        for (int i = 0; i < 8; i++) sum += lows->cells[8 * k + i] * lows->cells[8 * k + i] / 8, rests += lows->cells[8 * k + i] < 0.15f * lows->strong;
        has[k] = lows->strong > 1e-3f && sqrtf(sum) >= 0.4f * lows->strong && rests <= 5;
        some += has[k];
    }
    if (!some) return false;
    float cells[16 * kSGSingLowBars];
    memcpy(cells, lows->cells, sizeof cells);
    // How long each bar is without, played over and over: one struck once and let go is no better than none for the next bar.
    int rest[kSGSingLowBars], shortest = 16;
    for (int bar = 0; bar < lows->bars; bar++) {
        int run = 0;
        rest[bar] = 0;
        for (int i = 0; i < 32; i++) run = cells[16 * bar + i % 16] < 0.15f * lows->strong ? run + 1 : 0, rest[bar] = MAX(rest[bar], MIN(run, 16));
        if (has[2 * bar] && has[2 * bar + 1]) shortest = MIN(shortest, rest[bar]);
    }
    const int most = MAX(4, shortest + 1);
    for (int bar = 0; bar < lows->bars; bar++) {
        if (has[2 * bar] && has[2 * bar + 1] && rest[bar] <= MAX(6, most)) continue;
        // A whole bar of it first, for what is played in it to stay together; else each half by itself.
        int best = -1, least = INT32_MAX;
        for (int k = 0; k < lows->bars; k++) {
            const int far = abs(k - bar), apart = far + (far % 4 ? 40 : 0) + (far % 2 ? 40 : 0);
            if (has[2 * k] && has[2 * k + 1] && rest[k] <= most && apart < least) least = apart, best = k;
        }
        for (int h = 0; h < 2; h++) {
            const int half = 2 * bar + h;
            int from = best >= 0 ? 2 * best + h : has[half] ? half : -1;
            least = INT32_MAX;
            for (int k = 0; from < 0 && k < halves; k++) {
                const int apart = abs(k - half) + (k % 2 != h ? 100 : 0);
                if (has[k] && apart < least) least = apart;
            }
            for (int k = 0; from < 0 && k < halves; k++) if (has[k] && abs(k - half) + (k % 2 != h ? 100 : 0) == least) from = k;
            for (int k = 0; k < 2; k++) lows->from[2 * half + k] = (short)(2 * from + k);
            memcpy(lows->cells + 8 * half, cells + 8 * from, 8 * sizeof(float));
            lows->filled |= from != half;
        }
    }
    // A bass struck now and then has long rests of its own, longer still in a slow song: the beat in the middle of one gets a beat that is struck.
    const float quiet = 0.15f * lows->strong;
    int struck = -1;
    float best = 0;
    for (int k = 0; k < 4 * lows->bars; k++) {
        float sum = 0;
        for (int i = 0; i < 4; i++) sum += cells[4 * k + i];
        // On the beat, or a hair after it.
        if (cells[4 * k] >= 0.4f * lows->strong && sum > best) best = sum, struck = k;
    }
    const int longest = MAX(4, (int)floorf(0.95f / fmaxf(lows->cell, 0.01f)));
    for (int turn = 0, seen = 0; struck >= 0 && turn < 16 * lows->bars; turn++) {
        int run = 0, ends = -1;
        for (int k = seen; k <= 16 * lows->bars && ends < 0; k++) {
            if (k < 16 * lows->bars && lows->cells[k] < quiet) run++;
            else if (run > longest) ends = k;
            else run = 0;
        }
        if (ends < 0) break;
        // The beat nearest to the middle of the rest that is all in it, or else the one that begins in it.
        const int begins = ends - run, first = (begins + 3) / 4, last = ends / 4 - 1, beat = MAX(first, MIN((int)lroundf((begins + run / 2.0f) / 4 - 0.5f), last));
        if (4 * beat >= ends || beat >= 4 * lows->bars) {
            seen = ends;
            continue;
        }
        lows->from[beat] = (short)struck;
        memcpy(lows->cells + 4 * beat, cells + 4 * struck, 4 * sizeof(float));
        lows->filled = true;
    }
    return true;
}

void SGSingLowsLay(const SGSingLows *lows, SGSingClip *clip, double first, double own, float *const into[2]) {
    if (!lows->filled) return;
    // From a moment before the beat, for a note struck on it to be whole, one going over into the other there.
    const int64_t early = (int64_t)(0.012 * kSGSingRate), over = (int64_t)(0.008 * kSGSingRate), frames = (int64_t)clip->frames;
    // An 808 is often told to be the drums: what is under 150 Hz of those comes along, to where the drums have none of their own.
    float *kicks[2] = {malloc((size_t)frames * sizeof(float)), malloc((size_t)frames * sizeof(float))};
    const float by150 = (float)(1 - exp(-2 * M_PI * 150 / kSGSingRate));
    for (int c = 0; c < 2 && kicks[0] && kicks[1]; c++) {
        float a = 0, b = 0;
        for (int64_t i = 0; i < frames; i++) a += (clip->parts[kSGSingMashDrums][c][i] - a) * by150, b += (a - b) * by150, kicks[c][i] = b;
    }
    for (int k = 0; k < 4 * lows->bars; k++) {
        const int64_t by = llround((lows->from[k] - k) * own), last = k ? llround((lows->from[k - 1] - (k - 1)) * own) : 0;
        const int64_t begins = llround(first + k * own) - early, ends = llround(first + (k + 1) * own) - early;
        if (!by && !last) continue;
        const bool along = kicks[0] && kicks[1] && by && lows->hits[k] < 0.25f * lows->strong, came = kicks[0] && kicks[1] && last && lows->hits[k - 1] < 0.25f * lows->strong;
        for (int64_t i = MAX(0, begins); i < ends && i < frames; i++) {
            const float in = by == last ? 1 : fminf(1, (float)(i - begins) / (float)over);
            for (int c = 0; c < 2; c++) {
                const int16_t *bass = clip->parts[kSGSingMashBass][c];
                float now = i + by >= 0 && i + by < frames ? bass[i + by] : 0, was = in < 1 && i + last >= 0 && i + last < frames ? bass[i + last] : 0;
                if (along && i + by >= 0 && i + by < frames) now += kicks[c][i + by];
                if (came && in < 1 && i + last >= 0 && i + last < frames) was += kicks[c][i + last];
                into[c][i] = (now * in + was * (1 - in)) * (1.0f / kSGSingLoopScale);
            }
        }
    }
    // Out of the last of them into what the clip goes on with.
    const int last = 4 * lows->bars - 1;
    const int64_t by = llround((lows->from[last] - last) * own), ends = llround(first + 4 * lows->bars * own) - early;
    for (int64_t i = 0; by && i < over && ends + i < frames; i++) {
        const float in = (float)i / (float)over;
        for (int c = 0; c < 2; c++) if (ends + i >= 0 && ends + i + by >= 0 && ends + i + by < frames) into[c][ends + i] = into[c][ends + i] * in + clip->parts[kSGSingMashBass][c][ends + i + by] * (1 - in) * (1.0f / kSGSingLoopScale);
    }
    free(kicks[0]), free(kicks[1]);
}

static float barOf(const float cells[16]) {
    float sum = 0;
    for (int k = 0; k < 16; k++) sum += cells[k] * cells[k];
    return sqrtf(sum / 16);
}

float SGSingLowsWorst(const SGSingLows *lows, int bar, int count, int *gap) {
    float worst = INFINITY;
    int run = 0, longest = 0;
    if (bar < 0 || count < 1 || bar + count > lows->bars || lows->strong < 1e-4f) return *gap = 16 * MAX(count, 1), 0;
    for (int k = 0; k < count; k++) worst = fminf(worst, barOf(lows->cells + 16 * (bar + k)));
    for (int k = 0; k < 32 * count; k++) {
        run = lows->cells[16 * bar + k % (16 * count)] < 0.15f * lows->strong ? run + 1 : 0;
        longest = MAX(longest, run);
    }
    *gap = MIN(longest, 16 * count);
    return worst / lows->strong;
}

// The bar of the clip that goes on from where the tempo goes.
static int follows(const SGSingBedPlan *plan, int all, int after) {
    return MAX(0, MIN(plan->bar + (plan->phase + plan->glide) / 4 % MAX(plan->bars, 1), all - (plan->join - plan->glide + after) / 4));
}

bool SGSingBedHolds(SGSingBedPlan *plan, const SGSingLows *lows) {
    enum { kMost = 64 };
    const int bars = MIN(plan->join / 4, kMost), glide = plan->glide / 4, after = MAX(4, MIN(kAfter, 4 * lows->bars - (plan->join - plan->glide)) / 4 * 4), from = follows(plan, lows->bars, after);
    plan->hands = 0;
    if (plan->on || !plan->turns[kSGSingMashBass] || plan->does[kSGSingMashBass] != kSGSingSwaps) return true;
    static const float kNone[16] = {0};
    const float *cells[kMost];
    for (int k = 0; k < bars; k++) {
        const int bar = k < glide ? plan->bar + k % MAX(plan->bars, 1) : from + k - glide;
        cells[k] = bar < lows->bars ? lows->cells + 16 * bar : kNone;
    }
    // As loud as nearly a third of what this song has of it, and as four tenths of what the next one has where it has the most.
    const float least = lows->filled ? 0.33f * lows->strong : fmaxf(0.4f * lows->strong, 0.3f * plan->low / fmaxf(plan->gain, 0.1f)), quiet = 0.15f * lows->strong;
    int turn = -1;
    for (int k = bars - 1, run = 0; k >= plan->turns[kSGSingMashBass] / 4 && lows->strong > 1e-4f; k--) {
        bool whole = barOf(cells[k]) >= least;
        for (int i = 15; i >= 0 && whole; i--) run = cells[k][i] < quiet ? run + 1 : 0, whole = run <= 10;
        if (!whole) break;
        turn = k;
    }
    const bool follow = plan->does[kSGSingMashRest] == kSGSingSwaps || plan->does[kSGSingMashRest] == kSGSingLayers;
    if (turn >= 0) {
        // Where it is struck: the first sixteenth of that bar that is well over the one before it, or there from the bar's beginning on.
        const int soonest = turn == plan->turns[kSGSingMashBass] / 4 ? 4 * (plan->turns[kSGSingMashBass] % 4) : 0;
        int struck = soonest;
        while (struck < 15 && (cells[turn][struck] < 0.5f * least || (struck && cells[turn][struck] < 1.3f * cells[turn][struck - 1]))) struck++;
        if (cells[turn][struck] < 0.5f * least) for (struck = soonest; struck < 15 && cells[turn][struck] < 0.5f * least;) struck++;
        const int beat = 4 * turn + struck / 4, melody = MAX(plan->turns[kSGSingMashRest], 4 * turn + 4);
        int fades = plan->fades[kSGSingMashRest];
        while (fades > 4 && melody + fades > plan->glide) fades -= 4;
        // No sooner is this song's bass gone than its melody, which is gone as the tempo goes.
        if (beat + 1 <= plan->glide && (!follow || melody + fades <= plan->glide)) {
            plan->turns[kSGSingMashBass] = beat;
            if (follow) plan->turns[kSGSingMashRest] = melody, plan->fades[kSGSingMashRest] = fades;
            plan->hands = (float)(struck % 4) / 4 + (float)(kHands * plan->rate / plan->period);
            // With little of a low end in the last beats there is none to be taken down.
            double last = 0;
            for (int i = 8; i < 16; i++) last += cells[bars - 1][i] * cells[bars - 1][i] / 8;
            if (sqrt(last) < 0.6 * lows->strong) plan->breaks = 0;
            return true;
        }
    }
    plan->does[kSGSingMashBass] = kSGSingKeeps;
    return false;
}

void SGSingBedBreathes(SGSingBedBreath *breath, const SGSingBedPlan *plan, int part, double entry) {
    memset(breath, 0, sizeof *breath);
    const double early = kEarly * plan->rate;
    breath->part = part;
    breath->rate = (float)plan->rate;
    breath->thins = entry + SGSingBedPlace(plan, plan->join - plan->breaks) - early;
    breath->drops = entry + SGSingBedPlace(plan, plan->join) - early;
}

static float loopAt(const int16_t *loop, uint64_t frames, double place) {
    place = fmod(place, (double)frames);
    if (place < 0) place += (double)frames;
    uint64_t i = MIN((uint64_t)place, frames - 1), next = i + 1 < frames ? i + 1 : 0, before = i ? i - 1 : frames - 1, last = next + 1 < frames ? next + 1 : 0;
    float t = (float)(place - (double)i), a = loop[before], b = loop[i], c = loop[next], d = loop[last];
    if (t < 1e-4f) return b;
    return b + 0.5f * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)));
}

static inline float ramp(double at, double from, double over) {
    return (float)fmax(0, fmin((at - from) / over, 1));
}

bool SGSingBedMake(SGSingClip *clip, const SGSingBase *loop, const SGSingBedPlan *asked, SGSingBase *bed, SGSingBedSpare *spare) {
    SGSingBedPlan plan = *asked;
    if (plan.on) memset(plan.does, 0, sizeof plan.does);   // all of it is the next song's already
    bool stays = false;
    for (int p = kSGSingMashDrums; p < kSGSingMashParts; p++) stays |= loop->loop[p][0] && SGSingBedStays(plan.does[p]);
    const double ratio = plan.rate / kSGSingRate, to = ownPeriod(&plan), pre = round(kPre * plan.rate);
    const int glides = plan.join - plan.glide, all = (int)floor(((double)clip->frames - plan.first) / (4 * plan.own));
    int after = MIN(kAfter, 4 * all - glides) / 4 * 4;
    if (after < 4) after = 4;
    const double turns = pre + plan.glide * plan.period, joins = pre + SGSingBedPlace(&plan, plan.join), lasts = joins - turns;
    const uint64_t frames = (uint64_t)llround(joins + after * to);
    // The bars of the clip from there on: the ones that follow in the loop, unless the clip is over too soon.
    const int from = follows(&plan, all, after);
    const double start = plan.first + 4 * from * plan.own, own = plan.own, period = plan.period / ratio, glide = lasts / ratio;
    const int64_t lead = llround(kPre * kSGSingRate);
    const uint64_t count = (uint64_t)llround((double)(frames - (uint64_t)llround(turns)) / ratio) + (uint64_t)lead + 2, bends = plan.slides ? count : MIN(count, (uint64_t)(lead + llround(glide) + lead));
    const bool shifts = fabs(plan.shift) > 0.01;
    memset(bed, 0, sizeof *bed);
    // Three bars before the tempo goes and to a little past the end of it.
    const uint64_t spareFrom = (uint64_t)fmax(0, turns - 12 * plan.period), spareTo = MIN(frames, (uint64_t)llround(joins + 0.05 * plan.rate)), spareFrames = spareTo - spareFrom;
    if (spare) memset(spare, 0, sizeof *spare);
    float *rests[kSGSingMashParts] = {NULL};
    for (int p = kSGSingMashDrums; spare && stays && p < kSGSingMashParts; p++) if (loop->loop[p][0] && SGSingBedStays(plan.does[p])) rests[p] = calloc(2 * (size_t)spareFrames, sizeof(float));
    float *const *const others = rests;
    __block atomic_bool failed = false;
    static const int kParts[] = {kSGSingMashRest, kSGSingMashDrums, kSGSingMashBass};
    dispatch_apply(3, DISPATCH_APPLY_AUTO, ^(size_t k) {
        const int p = kParts[k];
        if (!loop->loop[p][0]) return;
        const bool drums = p == kSGSingMashDrums, slid = !drums && shifts && plan.slides;
        float *room = calloc((size_t)(4 * count), sizeof(float)), *in = malloc(2 * (size_t)clip->frames * sizeof(float)), *other = ratio != 1 ? calloc(2 * (size_t)((double)count * ratio + 64), sizeof(float)) : NULL;
        for (int c = 0; c < 2; c++) bed->loop[p][c] = malloc((size_t)frames * sizeof(int16_t));
        if (!room || !in || (ratio != 1 && !other) || !bed->loop[p][0] || !bed->loop[p][1]) {
            failed = true;
        } else {
            const float *const parts[2] = {in, in + clip->frames};
            float *const bent[2] = {room, room + count}, *const made[2] = {room + 2 * count, room + 3 * count};
            for (int c = 0; c < 2; c++) for (uint64_t i = 0; i < clip->frames; i++) in[(uint64_t)c * clip->frames + i] = clip->parts[p][c][i] * (1.0f / kSGSingLoopScale);
            if (p == kSGSingMashBass) {
                SGSingLows lows;
                SGSingLowsOf(clip, plan.first, plan.own, &lows);
                if (SGSingLowsFill(&lows)) SGSingLowsLay(&lows, clip, plan.first, plan.own, (float *const[2]){in, in + clip->frames});
            }
            // Beats on from `start` at a frame, the tempo going evenly over; and the frame of one.
            SGSingMap source = ^double(double frame) {
                double t = frame - (double)lead;
                return start + own * (t <= 0 ? t / period : t < glide ? glideAt(period, own, glides, t) : glides + (t - glide) / own);
            };
            SGSingMap output = ^double(double frame) {
                double beats = (frame - start) / own;
                return (double)lead + (beats <= 0 ? beats * period : beats >= glides ? glide + (beats - glides) * own : glideTo(period, own, glides, beats));
            };
            if (!(drums ? SGSingStretchDrums(parts, clip->frames, source, output, bent, bends, kSGSingRate) : SGSingStretchMelody(parts, clip->frames, source, shifts ? plan.shift : 0, bent, bends, kSGSingRate))) failed = true;
            // From the next song's own tempo on, the clip as it is, unless that song comes in in this key.
            const double turn = (double)lead + glide;
            const int64_t as = llround(source(turn) - turn);
            for (int c = 0; c < 2; c++) {
                for (uint64_t i = 0; i < count; i++) {
                    float straight = slid ? 0 : ramp((double)i, turn - 0.03 * kSGSingRate, 0.025 * kSGSingRate);
                    int64_t at = (int64_t)i + as;
                    float value = straight > 0 && at >= 0 && at < (int64_t)clip->frames ? parts[c][at] : 0, way = i < bends ? bent[c][i] : 0;
                    made[c][i] = way * (1 - straight) + value * straight;
                }
            }
            const float *next[2] = {made[0], made[1]};
            uint64_t has = count;
            if (ratio != 1) {
                has = (uint64_t)((double)count * ratio);
                for (int c = 0; c < 2; c++) {
                    if (!SGSingResample(made[c], count, 1 / ratio, other + (uint64_t)c * has, has)) failed = true;
                    next[c] = other + (uint64_t)c * has;
                }
            }
            const int64_t offset = llround(turns) - llround((double)lead * ratio);
            const double perBeat = (double)loop->frames / loop->beats, pace = perBeat / plan.period, phase = pre * pace - plan.phase * perBeat;
            const double early = kEarly * plan.rate, comes = pre + plan.turns[p] * plan.period - early, takes = plan.fades[p] ? plan.fades[p] * plan.period : 0.015 * plan.rate;
            const SGSingAction does = plan.does[p];
            const float even = plan.evens[p] > 0 ? plan.evens[p] : 1, layer = plan.layer[p];
            // What is left of a layer: a kit's cymbals, a bass's strings, a melody's air.
            static const double kOver[kSGSingMashParts] = {0, 6000, 350, 800};
            const double drops = joins - early;
            for (int c = 0; c < 2 && !failed; c++) {
                SGSingPass opens = {0}, over800[2] = {{0}};
                SGSingBedBreath breath;
                SGSingBedBreathes(&breath, &plan, p, pre);
                for (int k = 0; k < 2; k++) SGSingPassSet(&over800[k], kOver[p], plan.rate);
                for (uint64_t i = 0; i < frames; i++) {
                    double at = (double)i;
                    float up = plan.on ? 1 : ramp(at, comes, takes), over = ramp(at, turns - 0.03 * plan.rate, 0.025 * plan.rate), value = 0;
                    if (up > 0 || does != kSGSingSwaps) {
                        if (over < 1) value = (1 - over) * plan.gain * loopAt(loop->loop[p][c], loop->frames, at * pace - phase) * (1.0f / kSGSingLoopScale);
                        int64_t place = (int64_t)i - offset;
                        if (over > 0 && place >= 0 && place < (int64_t)has) value += over * plan.gain * next[c][place];
                        // Each part as loud as this song's own was, and as its own song has it by the time that comes in.
                        value *= even + (1 - even) * ramp(at, turns, lasts);
                        if (does != kSGSingSwaps) {
                            // By itself below.
                        } else if (plan.fades[p] && at < comes + takes + 0.015 * plan.rate) {
                            // From the top down, as this song's own closes to there; what is left below that comes on the beat it ends on.
                            if (i % 32 == 0) SGSingPassSet(&opens, SGSingCorner(drums, up), plan.rate);
                            value += (SGSingPassHigh(&opens, value) - value) * (1 - ramp(at, drums ? comes + takes : comes + 0.8 * takes, drums ? 0.015 * plan.rate : 0.2 * takes));
                            value *= drums ? ramp(at, comes, 0.02 * plan.rate) : sinf(fminf(1, 1.6f * up) * (float)M_PI_2);
                        } else if (up < 1) {
                            value *= sinf(up * (float)M_PI_2);
                        }
                    }
                    value = SGSingBedBreathOf(&breath, at, value);
                    if (does != kSGSingSwaps) {
                        const float whole = value, all = ramp(at, drops - 0.006 * plan.rate, 0.012 * plan.rate);
                        float lies = 0;
                        // Twice through, so that nothing of a kick or a low end is left in it.
                        if (does == kSGSingLayers) lies = layer * SGSingPassHigh(&over800[1], SGSingPassHigh(&over800[0], whole)) * sinf(ramp(at, comes, fmax(takes, 8 * plan.period)) * (float)M_PI_2);
                        value = lies * (1 - all) + whole * all;
                        if (others[p] && i >= spareFrom && i < spareTo) others[p][(uint64_t)c * spareFrames + i - spareFrom] = whole - value;
                    }
                    bed->loop[p][c][i] = (int16_t)(fmaxf(-1.99f, fminf(value, 1.99f)) * kSGSingLoopScale);
                }
            }
        }
        free(room);
        free(in);
        free(other);
    });
    if (spare && stays && !failed) {
        for (int c = 0; c < 2; c++) {
            if (!(spare->sound[c] = calloc((size_t)spareFrames, sizeof(int16_t)))) failed = true;
            for (uint64_t i = 0; i < spareFrames && spare->sound[c]; i++) {
                float sum = 0;
                for (int p = 0; p < kSGSingMashParts; p++) if (rests[p]) sum += rests[p][(uint64_t)c * spareFrames + i];
                spare->sound[c][i] = (int16_t)(fmaxf(-1.99f, fminf(sum, 1.99f)) * kSGSingLoopScale);
            }
        }
        spare->from = spareFrom, spare->frames = spareFrames;
    }
    for (int p = 0; p < kSGSingMashParts; p++) free(rests[p]);
    if (failed) {
        for (int p = 0; p < kSGSingMashParts; p++) for (int c = 0; c < 2; c++) free(bed->loop[p][c]), bed->loop[p][c] = NULL;
        if (spare) free(spare->sound[0]), free(spare->sound[1]), memset(spare, 0, sizeof *spare);
        return false;
    }
    // At its end, where it goes round, the bars just before where it goes on lead into it.
    const uint64_t again = (uint64_t)llround(after * to), over = (uint64_t)(0.02 * plan.rate);
    for (int p = 0; p < kSGSingMashParts; p++) {
        for (int c = 0; c < 2 && bed->loop[p][0]; c++) {
            int16_t *sound = bed->loop[p][c];
            for (uint64_t i = 0; i < over; i++) {
                float in = (float)(i + 1) / (float)over;
                uint64_t at = frames - over + i;
                sound[at] = (int16_t)(sound[at] * (1 - in) + sound[at - again] * in);
            }
        }
    }
    bed->frames = frames;
    bed->period = plan.period;
    bed->beats = (double)frames / plan.period;
    bed->entry = pre;
    bed->again = (double)again;
    bed->gain = 1;
    bed->headroom = loop->headroom;
    bed->baked = true;
    bed->carries = plan.on;
    for (int p = 0; p < kSGSingMashParts; p++) {
        // This song's drums go as the kick does, at the end of the time they take; its bass at once; its melody over that time.
        const bool drums = p == kSGSingMashDrums;
        bed->closes[p] = plan.turns[p], bed->closed[p] = plan.turns[p] + plan.fades[p];
        bed->turns[p] = drums ? bed->closed[p] : plan.turns[p];
        if (p == kSGSingMashBass && plan.turns[p]) bed->turns[p] += plan.hands;
        if (SGSingBedStays(plan.does[p])) bed->turns[p] = bed->closes[p] = bed->closed[p] = plan.join;
    }
    return true;
}
