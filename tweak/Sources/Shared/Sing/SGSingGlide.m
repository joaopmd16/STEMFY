#import "SGSingGlide.h"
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
static const float kMost = 0.80f, kRoom = 0.84f;
static float sg_room = 1;
static struct { float held[2][kLook], gain, to, step; int at, stays; } sg_limit = {.gain = 1, .to = 1};

static void limit(float *left, float *right, UInt32 frames, float rate) {
    const float back = 1 / (0.2f * rate);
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
        left[i] = fmaxf(-kMost, fminf(l * limit->gain, kMost));
        right[i] = fmaxf(-kMost, fminf(r * limit->gain, kMost));
    }
}

// The last thing done to the sound: nothing at all once the mode is off and its room is given back.
static void finish(bool on, float *left, float *right, UInt32 frames, float rate) {
    if (!on && sg_room >= 1) return;
    const float to = on ? kRoom : 1, by = (1 - kRoom) / (0.6f * rate);
    for (UInt32 i = 0; i < frames; i++) {
        sg_room += fmaxf(-by, fminf(to - sg_room, by));
        left[i] *= sg_room, right[i] *= sg_room;
    }
    if (on) limit(left, right, frames, rate);
}

static OSStatus source(void *context, UInt32 frames, AudioBufferList *data) {
    if (!sg_pulls.engine || data->mNumberBuffers < 2) return kAudioUnitErr_NoConnection;
    return SGSingEngineRender(sg_pulls.engine, frames, data->mBuffers[0].mData, data->mBuffers[1].mData, sg_pulls.pull, sg_pulls.context);
}

void SGSingGlideOn(SGSingEngine *engine, BOOL on) {
    atomic_store(&sg_on, false);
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

OSStatus SGSingGlideRender(SGSingEngine *engine, UInt32 frames, AudioBufferList *data, SGSingPull pull, void *context) {
    SGTimePitch *unit = atomic_load_explicit(&sg_on, memory_order_acquire) ? atomic_load(&sg_unit) : NULL;
    if (!unit || frames > kSGTimePitchMaxFrames || SGTimePitchSampleRate(unit) != SGSingEngineRate(engine)) {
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
