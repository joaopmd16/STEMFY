// How long the next song's way in is, in bars rather than seconds, as a bar is what is counted by ear: by the length chosen, by how fast the
// song is, and by how well the two go together. Two in neighbouring keys at nearly one tempo go over in half of it, two far apart take
// longer. And how well another song goes after this one, told as a number of our own. Plain C, any thread.
#include <stdbool.h>

typedef struct {
    int key, otherKey;        // SGSingKeyOf's, -1 where not known
    double bpm, otherBpm;     // 0 where not known
    bool half;                // the song that plays is felt at half its beats, as a fast hip-hop beat is
} SGSingPair;

typedef struct {
    int alone, shared;        // bars, as the song's beats are counted: the song by itself, and the two together
    int phrase;               // the bars a phrase of it has, which a way over ends on
    double times;             // what the bars two songs share were multiplied by, for how they go together
} SGSingWindow;

// The hours from one key to another on the Camelot clock, 0 to 7: one round it, or across from minor to major, counts one. -1 for not known.
int SGSingHoursApart(int one, int other);
// How far another tempo is off this one, as a share of it, half and double counting as the same; -1 for not known.
double SGSingTempoOff(double bpm, double other);
// `length`, the setting's: balanced (0), short (1), the whole song (2). `least`, the seconds a way over cannot be shorter than.
SGSingWindow SGSingWindowOf(int length, SGSingPair pair, double least);
// 0 to 100, -1 where neither its tempo nor its key is known: tempo and key alone, as nothing here knows a mood.
int SGSingMatch(SGSingPair pair);
