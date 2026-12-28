#import "SGSingGlide.h"
#import <mach/mach_time.h>
#import <stdatomic.h>
#import "Core/SGLog.h"
#import "Shared/Player/SGTimePitch.h"

static _Atomic(SGTimePitch *) sg_unit;
static atomic_bool sg_on;
// The audio thread's: what the unit's source pulls from, set around each render, and the rate the unit has.
static struct { SGSingEngine *engine; SGSingPull pull; void *context; } sg_pulls;
static float sg_rate = 1, sg_key;
static int64_t sg_keyIn;   // frames until a key that is new all at once is taken up: what is in the unit still is of before

// In the stem mode all of it is a little under full scale, one song alone as well: most are mastered to the very top of it, and a stretched or
// shifted one, or two of them, go past that. What still comes near is turned down for that moment, from kLook frames before it on, and up again
// within a fifth of a second, rather than cut off by the output, which is heard as a crackle.
enum { kLook = 128 };
// To four fifths of it and no more: what is made of the sound after this, for a recording or a Bluetooth speaker, goes over its peaks by a tenth.
static const float kMost = 0.80f, kRoom = 0.95f;
static float sg_room = 1, sg_limits;   // sg_limits: how much of what is heard went through the limiter, which is late by kLook
static struct { float held[2][kLook], gain, to, step; int at, stays; } sg_limit = {.gain = 1, .to = 1};

static void limit(bool on, float *left, float *right, UInt32 frames, float rate) {
    // Gone over to in a moment, and back: what is in it from the last time the mode was on is not heard.
    if (on && sg_limits <= 0) memset(&sg_limit, 0, sizeof sg_limit), sg_limit.gain = sg_limit.to = 1;
    const float back = 1 / (0.2f * rate), goes = (on ? 1 : -1) / (0.01f * rate);
    __typeof__(sg_limit) *limit = &sg_limit;
    for (UInt32 i = 0; i < frames; i++) {
        const float loud = fmaxf(fabsf(left[i]), fabsf(right[i]));
        if (loud > kMost) {
            limit->stays = kLook + (int)(0.02f * rate);
            if (kMost / loud < limit->to) {
                limit->to = kMost / loud;
                limit->step = fmaxf(limit->step, (limit->gain - limit->to) / kLook);
            }
        } else if (limit->stays && !--limit->stays) {
            limit->to = 1;
        }
        if (limit->gain > limit->to) limit->gain = fmaxf(limit->to, limit->gain - limit->step);
        else limit->gain = fminf(limit->to, limit->gain + back), limit->step = 0;
        const float l = limit->held[0][limit->at], r = limit->held[1][limit->at];
        limit->held[0][limit->at] = left[i];
        limit->held[1][limit->at] = right[i];
        limit->at = (limit->at + 1) % kLook;
        sg_limits = fmaxf(0, fminf(sg_limits + goes, 1));
        left[i] += sg_limits * (fmaxf(-kMost, fminf(l * limit->gain, kMost)) - left[i]);
        right[i] += sg_limits * (fmaxf(-kMost, fminf(r * limit->gain, kMost)) - right[i]);
    }
}

// The last thing done to the sound: nothing at all once the mode is off and its room is given back.
static void finish(bool on, float *left, float *right, UInt32 frames, float rate) {
    if (!on && sg_room >= 1 && sg_limits <= 0) return;
    const float to = on ? kRoom : 1, by = (1 - kRoom) / (0.6f * rate);
    for (UInt32 i = 0; i < frames; i++) {
        sg_room += fmaxf(-by, fminf(to - sg_room, by));
        left[i] *= sg_room, right[i] *= sg_room;
    }
    if (on || sg_limits > 0) limit(on, left, right, frames, rate);
}

static OSStatus source(void *context, UInt32 frames, AudioBufferList *data) {
    if (!sg_pulls.engine || data->mNumberBuffers < 2) return kAudioUnitErr_NoConnection;
    return SGSingEngineRender(sg_pulls.engine, frames, data->mBuffers[0].mData, data->mBuffers[1].mData, sg_pulls.pull, sg_pulls.context);
}

static atomic_uint sg_late, sg_gaps, sg_around, sg_busiest;   // the last, in thousandths of the time there was

SGSingGlideStats SGSingGlideReadStats(void) {
    return (SGSingGlideStats){atomic_load(&sg_late), atomic_load(&sg_gaps), atomic_load(&sg_around), atomic_load(&sg_busiest) / 1000.0f};
}

// Whether the output was served in time, by the clock: `began` and now, around a render of `frames`.
static void keepTime(uint64_t began, UInt32 frames, double rate) {
    static double ticks;       // in a second
    static uint64_t before;    // when the last one began
    static UInt32 was;         // and how long it was
    if (!ticks) {
        mach_timebase_info_data_t base;
        mach_timebase_info(&base);
        ticks = 1e9 * base.denom / base.numer;
    }
    const double lasts = frames / rate, took = (double)(mach_absolute_time() - began) / ticks, since = before ? (double)(began - before) / ticks : 0;
    const unsigned busy = (unsigned)fmin(1000 * took / lasts, 99999);
    if (busy > atomic_load_explicit(&sg_busiest, memory_order_relaxed)) atomic_store_explicit(&sg_busiest, busy, memory_order_relaxed);
    if (took > 0.8 * lasts) atomic_fetch_add_explicit(&sg_late, 1, memory_order_relaxed);
    // An output that stopped for a second was paused, not late.
    if (was == frames && since > 2.5 * lasts + 0.005 && since < 1) atomic_fetch_add_explicit(&sg_gaps, 1, memory_order_relaxed);
    before = began, was = frames;
}

void SGSingGlideOn(SGSingEngine *engine, BOOL on) {
    atomic_store(&sg_on, false);
    if (on) atomic_store(&sg_late, 0), atomic_store(&sg_gaps, 0), atomic_store(&sg_around, 0), atomic_store(&sg_busiest, 0);
    sg_key = 0, sg_keyIn = 0;
    if (!on || !engine) {
        if (engine) SGSingEngineSetGlides(engine, false);
        return;
    }
    double rate = SGSingEngineRate(engine);
    SGTimePitch *unit = atomic_load(&sg_unit);
    if (!unit || SGTimePitchSampleRate(unit) != rate) {
        // One of another rate is let go of, not freed: the audio thread may be in it. An output's rate changes a few times a day.
        unit = SGTimePitchCreate(rate, 2, source, NULL);
        atomic_store(&sg_unit, unit);
    }
    if (unit) {
        SGTimePitchSetFollows(unit, false);   // the key is kept
        SGTimePitchSetRate(unit, 1);
        SGTimePitchSetSemitones(unit, 0);
        SGTimePitchReset(unit);
    }
    SGSingEngineSetGlides(engine, unit != NULL);
    atomic_store(&sg_on, unit != NULL);
    SGLog(@"stems: %@", unit ? @"the two songs share a tempo as one goes over into the other" : @"no unit for a shared tempo, so the old song is brought to the new one's");
}

static OSStatus render(SGSingEngine *engine, UInt32 frames, AudioBufferList *data, SGSingPull pull, void *context) {
    SGTimePitch *unit = atomic_load_explicit(&sg_on, memory_order_acquire) ? atomic_load(&sg_unit) : NULL;
    if (!unit || frames > kSGTimePitchMaxFrames || SGTimePitchSampleRate(unit) != SGSingEngineRate(engine)) {
        if (unit) atomic_fetch_add_explicit(&sg_around, 1, memory_order_relaxed);
        OSStatus plain = SGSingEngineRender(engine, frames, data->mBuffers[0].mData, data->mBuffers[1].mData, pull, context);
        if (plain == noErr) finish(unit != NULL, data->mBuffers[0].mData, data->mBuffers[1].mData, frames, (float)SGSingEngineRate(engine));
        return plain;
    }
    float rate = SGSingEnginePace(engine);
    if (rate != sg_rate) SGTimePitchSetRate(unit, sg_rate = rate);
    float key = SGSingEngineKey(engine);
    if (key != sg_key) {
        if (fabsf(key - sg_key) < 0.05f) {
            sg_keyIn = 0;
        } else if (sg_keyIn <= 0) {
            sg_keyIn = (int64_t)(SGTimePitchLatency(unit) * SGTimePitchSampleRate(unit));
        } else {
            sg_keyIn -= frames;
        }
        if (sg_keyIn <= 0) SGTimePitchSetSemitones(unit, sg_key = key);
    }
    sg_pulls.engine = engine, sg_pulls.pull = pull, sg_pulls.context = context;
    OSStatus status = SGTimePitchRender(unit, frames, data);
    sg_pulls.engine = NULL;
    if (status == noErr) finish(true, data->mBuffers[0].mData, data->mBuffers[1].mData, frames, (float)SGTimePitchSampleRate(unit));
    return status;
}

OSStatus SGSingGlideRender(SGSingEngine *engine, UInt32 frames, AudioBufferList *data, SGSingPull pull, void *context) {
    if (!atomic_load_explicit(&sg_on, memory_order_acquire)) return render(engine, frames, data, pull, context);
    const uint64_t began = mach_absolute_time();
    OSStatus status = noErr;
    // More at once than the stretch takes, as with the screen locked, goes through it in pieces: around it the sound would jump by its delay.
    for (UInt32 done = 0; done < frames && status == noErr;) {
        const UInt32 count = MIN(frames - done, (UInt32)kSGTimePitchMaxFrames);
        struct { AudioBufferList list; AudioBuffer second; } part = {{2, {{1, count * (UInt32)sizeof(float), (float *)data->mBuffers[0].mData + done}}}, {1, count * (UInt32)sizeof(float), (float *)data->mBuffers[1].mData + done}};
        status = render(engine, count, &part.list, pull, context);
        done += count;
    }
    keepTime(began, frames, SGSingEngineRate(engine));
    return status;
}
