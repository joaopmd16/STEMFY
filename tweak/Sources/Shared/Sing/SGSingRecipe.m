#include <math.h>
#include <string.h>
#include "SGSingRecipe.h"

enum { V = kSGSingSheetVocals, D = kSGSingSheetDrums, B = kSGSingSheetBass, R = kSGSingSheetRest, kParts = kSGSingSheetParts, kHops = kSGSingSheetHops };
static const double kHalfGone = 14;      // seconds after which a sound counts half

static double held(double x) { return fmax(0, fmin(x, 1)); }

void SGSingSheetAdd(SGSingSheet *sheet, const float *const parts[kParts], uint64_t at, uint64_t frames, double rate) {
    if (at != sheet->next || !sheet->next) {
        sheet->from = at, sheet->hops = 0, sheet->into = 0;
        for (int p = 0; p < kParts; p++) sheet->parts[p].hop = 0;
    }
    sheet->next = at + frames;
    const double hop = rate / 100, fades = exp(-M_LN2 / (kHalfGone * 100));
    const float under = (float)(1 - exp(-2 * M_PI * 200 / rate)), over = (float)(1 - exp(-2 * M_PI * 2500 / rate));
    float low[512];
    for (uint64_t done = 0; done < frames;) {
        const uint64_t count = frames - done < 512 ? frames - done : 512;
        const double into = sheet->into;
        double left = into;
        for (int p = 0; p < kParts; p++) {
            SGSingPartHeard *part = &sheet->parts[p];
            const float *x = parts[p] + done;
            float *s = part->passes;
            uint64_t hops = sheet->hops;
            double sums[3] = {0};
            left = into;
            for (uint64_t i = 0; i < count; i++) {
                s[0] += (x[i] - s[0]) * under, s[1] += (s[0] - s[1]) * under;
                s[2] += (x[i] - s[2]) * over, s[3] += (s[2] - s[3]) * over;
                low[i] = s[1];
                const float middle = s[3] - s[1], top = x[i] - s[3];
                sums[0] += s[1] * s[1], sums[1] += middle * middle, sums[2] += top * top;
                // A kit's strikes are counted by its top: an 808 that rings on hides them.
                const float counts = p == D ? top + 0.1f * middle : x[i];
                part->hop += counts * counts;
                if (++left < hop) continue;
                left -= hop;
                part->level[hops++ % kHops] = (float)sqrt(part->hop / hop);
                part->hop = 0;
                for (int b = 0; b < 3; b++) part->power[b] *= fades;
            }
            for (int b = 0; b < 3; b++) part->power[b] += sums[b];
            // A bass and a kick are heard an octave up, which is the same note: the tones are looked for from 60 Hz on.
            SGSingTonesAdd(&part->tones, p == D || p == B ? low : x, count, p == D || p == B ? 2 * rate : rate);
        }
        // All of them count the same hundredths.
        for (double k = into + (double)count; k >= hop; k -= hop) sheet->hops++, sheet->weight = sheet->weight * fades + hop;
        sheet->into = left;
        done += count;
    }
}

void SGSingStemFactsOf(const SGSingSheet *sheet, int part, double beat, double period, double rate, SGSingStemFacts *facts) {
    memset(facts, 0, sizeof *facts);
    const SGSingPartHeard *heard = &sheet->parts[part];
    const double all = heard->power[0] + heard->power[1] + heard->power[2];
    if (sheet->weight <= 0 || all <= 0) return;
    facts->loud = facts->strong = sqrt(all / sheet->weight);
    for (int b = 0; b < 3; b++) facts->share[b] = heard->power[b] / all;
    facts->heard = facts->loud > 0.004;
    SGSingTonesNotes(&heard->tones, facts->notes);
    // How strong its tones are for as loud as it is: some six for chords, one or two for a bass, next to nothing for a hi-hat.
    double strong = 0;
    for (int i = 0; i < kSGSingFine; i++) strong += heard->tones.fine[i];
    const double pieces = heard->tones.heard * (part == D || part == B ? 2 : 1) * rate / (kSGSingTonesPiece / 2 * 8);
    if (pieces >= 1 && facts->loud > 0) facts->tonal = held((strong / pieces / sqrt(facts->loud * 1448) - 0.25) / 0.6);
    const uint64_t kept = sheet->hops < kHops ? sheet->hops : kHops;
    const double hop = rate / 100, bar = 4 * period, seconds = (double)kept / 100;
    if (kept < 100 || period < 1 || !facts->heard) return;
    double strikes = 0, sounds = 0, size = 0, last = -1, usual = 0;
    for (uint64_t k = sheet->hops - kept; k < sheet->hops; k++) usual += heard->level[k % kHops] * heard->level[k % kHops];
    usual = sqrt(usual / (double)kept);
    float before = heard->level[(sheet->hops - kept) % kHops], rose = 0;
    for (uint64_t k = sheet->hops - kept + 1; k < sheet->hops; k++) {
        const float now = heard->level[k % kHops], after = k + 1 < sheet->hops ? heard->level[(k + 1) % kHops] : now;
        const float rise = fmaxf(0, now - before), next = fmaxf(0, after - now);
        sounds += now > 0.3 * usual;
        // Struck where it rises the most, by a good part of how loud it is.
        if (rise > 0.35f * (float)usual && rise >= next && rise >= rose && (double)k - last >= 6) {
            strikes++, last = (double)k;
            double place = fmod((double)sheet->from + ((double)k + 0.5) * hop - beat, bar);
            if (place < 0) place += bar;
            facts->hits[(int)floor(place / period * 4 + 0.5) % 16] += rise;
        }
        before = now, rose = rise;
    }
    for (int i = 0; i < 16; i++) size += facts->hits[i] * facts->hits[i];
    for (int i = 0; i < 16 && size > 0; i++) facts->hits[i] /= (float)sqrt(size);
    if (part != D) facts->strong = facts->loud / sqrt(fmax(0.12, fmin(sounds / (double)kept, 1)));
    facts->density = strikes * (bar / rate) / seconds;
    facts->full = held(0.6 * facts->density / 12 + 0.4 * sounds / (double)kept);
}

// How well two parts' notes go together, 0 to 1: a part without a pitch goes with all.
static double fits(const SGSingStemFacts *one, const float notes[12], int turn, double clock, double tonal) {
    double both = 0;
    for (int n = 0; n < 12; n++) both += one->notes[n] * notes[((n + turn) % 12 + 12) % 12];
    const double fit = 0.45 * clock + 0.55 * held((both + 0.15) / 0.75);
    return tonal * fit + (1 - tonal) * 0.75;
}

static double alike(const float one[16], const float other[16]) {
    double sum = 0;
    for (int i = 0; i < 16; i++) sum += one[i] * other[i];
    return held(sum);
}

SGSingRecipe SGSingRecipeOf(SGSingStrategy strategy, const SGSingStemFacts mine[kParts], const SGSingStemFacts other[kParts], double shift, int hours) {
    SGSingRecipe recipe = {{kSGSingSwaps, kSGSingSwaps, kSGSingSwaps, kSGSingSwaps}, 0, 0};
    if (strategy == kSGSingRecipeFull) return recipe;
    if (strategy == kSGSingRecipeGroove) {
        recipe.does[R] = kSGSingKeeps;
        return recipe;
    }
    if (strategy == kSGSingRecipeTexture) {
        recipe.does[D] = recipe.does[R] = kSGSingLayers, recipe.does[B] = kSGSingKeeps;
        return recipe;
    }
    if (!mine[D].heard && !mine[B].heard && !mine[R].heard) return recipe;
    static const double kClock[] = {1, 0.9, 0.45, 0.25, 0.12, 0.05, 0, 0};
    const double clock = hours < 0 ? 0.6 : kClock[hours > 7 ? 7 : hours];
    const int turn = (int)lround(shift);
    // What this song's voice is sung to: its melody's notes, its own and its bass's.
    float sung[12], size = 0, back[12];
    for (int n = 0; n < 12; n++) sung[n] = 0.5f * mine[V].notes[n] + mine[R].notes[n] + 0.4f * mine[B].notes[n], size += sung[n] * sung[n];
    for (int n = 0; n < 12 && size > 0; n++) sung[n] /= sqrtf(size);
    // An 808 is a drum with the low end of a bass.
    const double theirs808 = other[D].tonal * held(2 * other[D].share[0] - 0.4), mine808 = mine[D].tonal * held(2 * mine[D].share[0] - 0.4);
    const double beats = alike(mine[D].hits, other[D].hits), busy = held((other[D].density - 8) / 8);
    double score[kParts][4] = {{0}};
    const double clash = theirs808 * held(1.25 * (1 - fits(&other[D], sung, turn, clock, 1)));
    score[D][kSGSingSwaps] = other[D].heard ? 0.68 + 0.1 * beats - 0.6 * clash - 0.25 * clash * busy : 0.1;
    score[D][kSGSingKeeps] = 0.44 + 0.14 * clash;
    score[D][kSGSingLayers] = other[D].heard ? 0.4 + 0.1 * beats + 0.14 * held(1 - mine[D].density / 14) + 0.1 * clash - 0.25 * held((other[D].density - 10) / 8) : 0;
    // One without a low end of its own would leave none, and does as a color over the one there is.
    const double low = fits(&other[B], sung, turn, clock, other[B].tonal), thin = held((0.3 - other[B].share[0]) / 0.2);
    score[B][kSGSingSwaps] = other[B].heard ? 0.2 + 0.58 * low - 0.35 * thin : 0.1;
    score[B][kSGSingKeeps] = mine[B].heard ? 0.43 : 0.2;
    score[B][kSGSingLayers] = other[B].heard && mine[B].heard ? 0.2 + 0.25 * low + 0.35 * thin : 0;
    score[B][kSGSingLeaves] = 0.12;
    const double tune = fits(&other[R], sung, turn, clock, other[R].tonal), both = mine[R].full + other[R].full;
    score[R][kSGSingSwaps] = other[R].heard ? 0.16 + 0.58 * tune : 0.1;
    score[R][kSGSingKeeps] = mine[R].heard ? 0.46 : 0.2;
    score[R][kSGSingLayers] = other[R].heard && mine[R].heard ? 0.1 + 0.46 * tune + 0.32 * (1 - other[R].full) - 0.35 * held(both - 1.1) : 0;
    score[R][kSGSingLeaves] = 0.15;
    // The two that are heard together where one of them stays: the next bass under this melody, and the other way round.
    const double under = fits(&other[B], mine[R].notes, turn, clock, other[B].tonal * mine[R].tonal);
    for (int n = 0; n < 12; n++) back[n] = other[R].notes[((n - turn) % 12 + 12) % 12];
    const double onto = fits(&mine[B], back, 0, clock, mine[B].tonal * other[R].tonal);
    double most = -INFINITY;
    for (int d = 0; d < 3; d++) {
        for (int b = 0; b < 4; b++) {
            for (int r = 0; r < 4; r++) {
                double sum = score[D][d] + score[B][b] + score[R][r];
                const bool theirDrums = d == kSGSingSwaps, theirBass = b == kSGSingSwaps, myBass = b == kSGSingKeeps || b == kSGSingLayers;
                if (theirBass && (r == kSGSingKeeps || r == kSGSingLayers)) sum += 0.3 * (under - 0.6);
                if (myBass && r == kSGSingSwaps) sum += 0.3 * (onto - 0.6);
                if (theirBass && r == kSGSingSwaps) sum += 0.05;
                if (theirBass && theirDrums) sum += 0.05;
                // One low end: an 808 of the one song and the bass of the other are two.
                if (theirDrums && myBass) sum -= 0.4 * theirs808;
                if (!theirDrums && theirBass) sum -= 0.4 * mine808;
                if (theirDrums && b == kSGSingLeaves) sum += 0.45 * theirs808 * (other[B].loud < 0.3 * other[D].loud);
                // Something of the next song is to be there, and something to be heard.
                if (d != kSGSingSwaps && b != kSGSingSwaps && r != kSGSingSwaps) sum -= d == kSGSingKeeps && b != kSGSingLayers && r != kSGSingLayers ? 1 : 0.12;
                if (b == kSGSingLeaves && r == kSGSingLeaves) sum -= 0.5;
                if (d == kSGSingSwaps && b == kSGSingSwaps && r == kSGSingSwaps) recipe.full = sum;
                if (sum <= most) continue;
                most = sum;
                recipe.does[D] = (SGSingAction)d, recipe.does[B] = (SGSingAction)b, recipe.does[R] = (SGSingAction)r;
            }
        }
    }
    recipe.score = most;
    return recipe;
}

const char *SGSingActionText(SGSingAction action) {
    static const char *const kTexts[] = {"takes over", "lies over this one's", "stays out", "leaves its place empty"};
    return kTexts[action];
}

double SGSingLoudness(const float *mono, uint64_t frames, double rate) {
    enum { kMost = 256 };
    double b[2][3], a[2][2], z[2][2] = {{0}}, blocks[kMost];
    {
        const double k = tan(M_PI * 1681.974450955533 / rate), q = 0.7071752369554196, high = pow(10, 3.999843853973347 / 20), middle = pow(high, 0.4996667741545416), all = 1 + k / q + k * k;
        b[0][0] = (high + middle * k / q + k * k) / all, b[0][1] = 2 * (k * k - high) / all, b[0][2] = (high - middle * k / q + k * k) / all;
        a[0][0] = 2 * (k * k - 1) / all, a[0][1] = (1 - k / q + k * k) / all;
    }
    {
        const double k = tan(M_PI * 38.13547087602444 / rate), q = 0.5003270373238773, all = 1 + k / q + k * k;
        b[1][0] = 1, b[1][1] = -2, b[1][2] = 1;
        a[1][0] = 2 * (k * k - 1) / all, a[1][1] = (1 - k / q + k * k) / all;
    }
    const uint64_t block = (uint64_t)(0.4 * rate);
    int count = 0;
    double sum = 0;
    for (uint64_t i = 0; i < frames && count < kMost; i++) {
        double x = mono[i];
        for (int s = 0; s < 2; s++) {
            const double y = b[s][0] * x + z[s][0];
            z[s][0] = b[s][1] * x - a[s][0] * y + z[s][1];
            z[s][1] = b[s][2] * x - a[s][1] * y;
            x = y;
        }
        sum += x * x;
        if ((i + 1) % block) continue;
        blocks[count++] = sum / (double)block;
        sum = 0;
    }
    double gate = 1e-7;
    for (int pass = 0; pass < 2; pass++) {
        double total = 0;
        int over = 0;
        for (int i = 0; i < count; i++) if (blocks[i] > gate) total += blocks[i], over++;
        if (!over) return 0;
        if (pass) return sqrt(total / over);
        gate = fmax(gate, 0.1 * total / over);
    }
    return 0;
}
