// Where a song is best come into from another one: where its beat drops, as a rule on its first chorus, rather than at its first second.
// Told from Spotify's own analysis of it (SGSingDrop.h) and from its lyrics (Shared/LyricsSources/): the parts they name, or else the lines
// that come again.
#import <Foundation/Foundation.h>
@class SGKaraokeLine;

// Seconds into the song at which its first chorus is sung, NAN where nothing says; and its choruses where they are named, in seconds.
double SGSingChorusIn(NSArray<SGKaraokeLine *> *lines, NSArray<NSNumber *> **named);
// What is known of a song before any of it is heard, in seconds of it.
@interface SGSingOutline : NSObject
@property (nonatomic) double start;    // where it is come into: half a bar before that place, so the bar it begins on follows; 0 for its beginning
@property (nonatomic) double opens;    // some bars before that, for one that is begun by itself
@property (nonatomic) double drop;     // that place itself, a phrase's first beat; 0 for none known
@property (nonatomic, copy) NSArray<NSNumber *> *sections;   // where its parts begin, in order
@property (nonatomic) double bpm;      // 0 where not told
@property (nonatomic) int key;         // SGSingKeyOf's, -1 where not told
@end
// `done` on the main queue, again where it is told better a while later. Main thread.
void SGSingFindStart(NSString *trackURI, void (^done)(SGSingOutline *outline));
// Its tempo and key alone, as Spotify's analysis has them; not called where there is none. Main thread.
void SGSingFindFacts(NSString *trackURI, void (^done)(double bpm, int key));
