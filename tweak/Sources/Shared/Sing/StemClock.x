// The stem mode's clock on the lock screen, in Control Center and in the car: there too the song is as long as its stretch, and as far in it as
// the player's bar says (SGSingMashupBar), so the two never tell two times. A place picked there is one of the stretch, and is made one of the
// song before Spotify hears of it. With the mode off, all of it is Spotify's again.
//
// The lyrics on the lock screen, and all else that hooks the same setter, go by Spotify's own times, and what the getter hands out: this hook is
// put in before theirs, so it is the last to see what is set. Threading: the setter's, any; the rest main.
#import <MediaPlayer/MediaPlayer.h>
#import <os/lock.h>
#import "Core/SGCore.h"
#import "Shared/Player/NowPlayingExtras.h"
#import "Sing.h"
#import "SGSingMashup.h"

static os_unfair_lock sg_lock = OS_UNFAIR_LOCK_INIT;
static struct { BOOL on; double at, to; CFAbsoluteTime when; } sg_told;
static NSString *sg_title;     // of the song it was told for, and how long that is
static NSNumber *sg_own;

static NSDictionary *withStretch(NSDictionary *info) {
    NSNumber *elapsed = info[MPNowPlayingInfoPropertyElapsedPlaybackTime], *lasts = info[MPMediaItemPropertyPlaybackDuration];
    NSString *title = info[MPMediaItemPropertyTitle];
    if (![elapsed isKindOfClass:NSNumber.class] || ![lasts isKindOfClass:NSNumber.class]) return info;
    const SGSingStemBar bar = SGSingMashupNow() != SGSingMashupOff ? SGSingMashupBar() : (SGSingStemBar){0};
    const BOOL on = bar.known && bar.to > 1;
    NSMutableDictionary *shown = nil;
    os_unfair_lock_lock(&sg_lock);
    // What comes back from the getter can be what was put there from here.
    const BOOL mine = sg_told.on && [title isEqual:sg_title] && fabs(lasts.doubleValue - sg_told.to) < 0.01;
    if (on) {
        if (!mine) sg_title = [title copy], sg_own = lasts;
        shown = [info mutableCopy];
        shown[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(bar.at);
        shown[MPMediaItemPropertyPlaybackDuration] = @(bar.to);
        sg_told = (__typeof__(sg_told)){YES, bar.at, bar.to, CFAbsoluteTimeGetCurrent()};
    } else {
        if (mine) shown = [info mutableCopy], shown[MPMediaItemPropertyPlaybackDuration] = sg_own;
        sg_told.on = NO;
    }
    os_unfair_lock_unlock(&sg_lock);
    return shown ?: info;
}

void SGStemClockLook(BOOL plays) {
    static CFAbsoluteTime sent;
    const CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    const SGSingStemBar bar = SGSingMashupNow() != SGSingMashupOff ? SGSingMashupBar() : (SGSingStemBar){0};
    const BOOL on = bar.known && bar.to > 1;
    os_unfair_lock_lock(&sg_lock);
    __typeof__(sg_told) told = sg_told;
    os_unfair_lock_unlock(&sg_lock);
    // The stretch is another, or the clock there runs off this one: at the tempo two songs share it does, slowly, and where the bar waits for
    // the next song. The system draws the song anew each time, its title with it, which is the button that opens the app: every second, a tap on
    // it can be lost (João, 2026-12-28). So the clock alone is put right seldom, and never for less than is seen.
    const BOOL other = on != told.on || (on && fabs(told.to - bar.to) > 0.5), off = on && fabs(told.at + (plays ? now - told.when : 0) - bar.at) > 2.5;
    if ((!other && !off) || (on && now - sent < (other ? 1 : 10))) return;
    sent = now;
    SGLog(@"stems: the lock screen is told %@", other ? @"another stretch" : @"the time again");
    SGNowPlayingResend();
}

%group SGStemClock
%hook MPNowPlayingInfoCenter
- (void)setNowPlayingInfo:(NSDictionary *)info {
    %orig(info ? withStretch(info) : info);
}
%end

%hook MPChangePlaybackPositionCommandEvent
- (NSTimeInterval)positionTime {
    const NSTimeInterval at = %orig;
    if (SGSingMashupNow() == SGSingMashupOff) return at;
    const SGSingStemPhase phase = SGSingMashupPhase();
    const SGSingStemBar bar = SGSingMashupBar();
    // Between two songs Spotify is at the next one already, whose times these are not.
    return bar.known && (phase == SGSingStemAlone || phase == SGSingStemOver) ? bar.from + at : at;
}
%end
%end

// Before every %ctor of the tweak, whose hooks on the setter go round this one.
__attribute__((constructor(101))) static void hookFirst(void) {
    %init(SGStemClock);
}
