// The stem mode's own player (PlayerMix.h), over the cover and the controls with no sheet: the song that plays is a disc alone in the
// middle, its name under it, five glyphs, its bar (PlayerStemBar.m) and the three buttons that play it. Spotify's own controls are
// faded meanwhile (SGRPlayerStemsFade in PlayerLyrics.x) and still do the work; what has no place here is in the ⋯.
//
//     Two songs         as the next comes in its disc grows at the first one's side, each as large as how much of what is heard is
//                       its own, the one running into the other; the one left at the end takes the middle
//     The middle        the arrows that go round: a mix of this song and the next now, and then another mix of the two
//     A finger that     on one of two discs: that song alone and whole, the other small, until it lifts
//     rests
//     The four parts    in place of the discs, each wearing the cover of the song it comes from: the vocals above, the drums below,
//                       the bass at the left, the melody at the right. With two songs a tap gives a part to the other one; with one
//                       it takes the part out. A finger that rests on one hears it alone
//
// A disc is a picture already round, lit from above and soft at its edge, and round it lies its cover blurred, already fading out: nothing is
// masked but the drop both run together in. The four parts are drawn out of it: they leave its middle one after the other, still held to it by
// what is between them, and run together into it again. All of them are moved by springs of their own on a display link that runs only while
// they move; the rings round them (PlayerStemRing.m) by another, only while the song plays. Threading: main thread only, but for the pictures
// made on a queue.
#import <CoreImage/CoreImage.h>
#import "Core/SGCore.h"
#import "Core/SGGlass.h"
#import "Core/SGLanguage.h"
#import "Redesigned/ContextMenu/ContextMenu.h"
#import "Redesigned/Kit/SGRAccent.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Kit/SGRPalette.h"
#import "Redesigned/Theme/PlayerSkin.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Navigation/Links.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Sing/Sing.h"
#import "Shared/Sing/SGSingMix.h"
#import "Player.h"
#import "PlayerMix.h"
#import "SGRSpectrum.h"

static const CGFloat kLabel = 16, kDim = 0.4, kMiddle = 46, kButton = 44;
static const NSTimeInterval kHold = 0.22, kLook = 0.1;
static const NSUInteger kMostComing = 4;
// The discs' radii as shares of the stage: alone, one of two at least and how much its share adds, held, and the third's.
static const CGFloat kAlone = 0.225, kLeast = 0.128, kGrows = 0.098, kHeld = 0.24, kLet = 0.09, kThird = 0.105;
// How long after another each of the parts leaves the disc, and how near its place it is as its name comes up.
static const double kAfterEach = 0.035, kNamed = 0.94;
enum { kSteps = 9 };   // the fader's
// Where the rows are, as shares of the player's height.
static const CGFloat kNameRow = 0.660, kGlyphRow = 0.746, kBarRow = 0.806, kPlayRow = 0.925;
static char kDeckKey, kSlotGlassKey, kMiddleGlassKey, kMoreGlassKey, kMoreDimKey, kAddKey, kQueueKey, kSpotifyMoreKey;
static __weak UIView *sg_host;

#pragma mark - the songs

@interface SGRStemSong : NSObject
@property (nonatomic, copy) NSString *uri, *title, *artist;
@property (nonatomic, strong) UIImage *cover;           // as Spotify has it
@property (nonatomic, strong) UIImage *disc, *haze;   // round and soft at the edge, and blurred and fading out
@property (nonatomic, copy) NSArray<UIImage *> *rays;   // what lies round it
@property (nonatomic, copy) NSArray<UIColor *> *colors;   // the cover's main ones
@property (nonatomic, strong) UIColor *tint;
@end
@implementation SGRStemSong {
    UIImage *_made;   // the cover the two are of
}

// Lit from above and dark at its foot, as a ball is: over a picture that is made a disc of.
static void lightBall(CGContextRef into, CGFloat side) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    NSArray *shine = @[(id)[UIColor colorWithWhite:1 alpha:0.34].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.1].CGColor, (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
    NSArray *shade = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.1].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.36].CGColor];
    const CGFloat shines[] = {0, 0.45, 1}, shades[] = {0.58, 0.8, 1};
    CGGradientRef light = CGGradientCreateWithColors(space, (__bridge CFArrayRef)shine, shines), dark = CGGradientCreateWithColors(space, (__bridge CFArrayRef)shade, shades);
    CGContextDrawRadialGradient(into, light, CGPointMake(side * 0.42, side * 0.16), 0, CGPointMake(side * 0.45, side * 0.24), side * 0.46, 0);
    CGContextDrawRadialGradient(into, dark, CGPointMake(side / 2, side * 0.42), 0, CGPointMake(side / 2, side * 0.42), side * 0.6, kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(light);
    CGGradientRelease(dark);
    CGColorSpaceRelease(space);
}

// The picture times a circle that fades out from `solid` of its radius on.
static UIImage *faded(UIImage *image, CGFloat side, CGFloat solid, BOOL ball) {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 1;
    format.opaque = NO;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef into = context.CGContext;
        CGContextSetInterpolationQuality(into, kCGInterpolationHigh);
        CGFloat least = MAX(1, MIN(image.size.width, image.size.height)), scale = side / least;
        CGSize size = CGSizeMake(image.size.width * scale, image.size.height * scale);
        [image drawInRect:CGRectMake((side - size.width) / 2, (side - size.height) / 2, size.width, size.height)];
        if (ball) lightBall(into, side);
        // Eased, so neither end of the fade shows as a ring.
        NSArray *colors = @[(id)[UIColor colorWithWhite:0 alpha:1].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.85].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.5].CGColor,
                            (id)[UIColor colorWithWhite:0 alpha:0.15].CGColor, (id)[UIColor colorWithWhite:0 alpha:0].CGColor];
        CGFloat rest = 1 - solid, at[] = {solid, solid + rest * 0.25, solid + rest * 0.5, solid + rest * 0.75, 1};
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, at);
        CGContextSetBlendMode(into, kCGBlendModeDestinationIn);
        CGContextDrawRadialGradient(into, gradient, CGPointMake(side / 2, side / 2), 0, CGPointMake(side / 2, side / 2), side / 2,
                                    kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
    }];
}

static UIImage *blurred(UIImage *image) {
    const CGFloat side = 160;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 1;
    format.opaque = YES;
    UIImage *small = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [image drawInRect:CGRectMake(0, 0, side, side)];
    }];
    static CIContext *context;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ context = [CIContext contextWithOptions:nil]; });
    CIImage *from = small.CGImage ? [CIImage imageWithCGImage:small.CGImage] : nil;
    if (!from) return small;
    CIImage *soft = [[from imageByClampingToExtent] imageByApplyingGaussianBlurWithSigma:22];
    CGImageRef made = [context createCGImage:soft fromRect:from.extent];
    if (!made) return small;
    UIImage *haze = [UIImage imageWithCGImage:made];
    CGImageRelease(made);
    return haze;
}

// What lies round a disc: the cover itself drawn out of its edge along every radius, as a zoom does, so that the disc has no line where it ends. All
// the way round it goes about as far, and it fades evenly: what is seen in it are the cover's own lines and colors, and no points. `far`, for
// the longer one, which comes with the sound. It lies over the disc and begins a little inside it; the disc is the middle of it, one part
// in SGRStemReach of its side.
static UIImage *raysOf(UIImage *image, BOOL far) {
    enum { kFrom = 256, kSide = 640, kRound = 1440, kDeep = 32, kOver = 8, kWaves = 12 };
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    uint8_t *cover = calloc(kFrom * kFrom, 4), *rays = calloc(kSide * kSide, 4);
    // The cover from its edge in, added up along each radius: the mean of any stretch of one is two looks at it.
    float (*sums)[kDeep + 1][3] = calloc(kRound, sizeof *sums), *streak = calloc(kRound, sizeof *streak);
    CGContextRef in = cover ? CGBitmapContextCreate(cover, kFrom, kFrom, 8, kFrom * 4, space, kCGImageAlphaNoneSkipLast | (uint32_t)kCGBitmapByteOrder32Big) : NULL;
    UIImage *made = nil;
    if (in && rays && sums && streak && image.CGImage) {
        CGContextSetInterpolationQuality(in, kCGInterpolationHigh);
        CGContextDrawImage(in, CGRectMake(0, 0, kFrom, kFrom), image.CGImage);
        // In the light the disc is in, for the one to go on in the other.
        CGContextTranslateCTM(in, 0, kFrom);
        CGContextScaleCTM(in, 1, -1);
        lightBall(in, kFrom);
        for (int a = 0; a < kRound; a++) {
            const float angle = a * 2 * (float)M_PI / kRound, c = cosf(angle), d = sinf(angle);
            for (int k = 0; k < kDeep; k++) {
                const float at = (0.985f - 0.38f * k / kDeep) * kFrom / 2;
                const uint8_t *pixel = cover + 4 * ((int)fminf(kFrom - 1, kFrom / 2 + d * at) * kFrom + (int)fminf(kFrom - 1, kFrom / 2 + c * at));
                for (int i = 0; i < 3; i++) sums[a][k + 1][i] = sums[a][k][i] + pixel[i];
            }
        }
        // Of a cover in one color they are seen by a little more and less of it, from one to the next.
        uint32_t chance = far ? 77 : 7;
        float raw[kRound / 4], waves[kWaves];
        for (int k = 0; k < kRound / 4; k++) chance = chance * 1664525u + 1013904223u, raw[k] = (float)(chance >> 8 & 0xffff) / 65535.0f;
        for (int k = 0; k < kWaves; k++) chance = chance * 1664525u + 1013904223u, waves[k] = (float)(chance >> 8 & 0xffff) / 65535.0f;
        for (int a = 0; a < kRound; a++) {
            const float part = (a % 4) / 4.0f;
            streak[a] = raw[a / 4] * (1 - part) + raw[(a / 4 + 1) % (kRound / 4)] * part;
        }
        for (int y = 0; y < kSide; y++) {
            for (int x = 0; x < kSide; x++) {
                const float dx = x + 0.5f - kSide / 2, dy = y + 0.5f - kSide / 2, away = hypotf(dx, dy) / (kSide / 2 / (float)SGRStemReach);
                if (away >= (float)SGRStemReach || away <= 0.85f) continue;
                const float angle = atan2f(dy, dx), place = (angle < 0 ? angle + 2 * (float)M_PI : angle) * kRound / (2 * (float)M_PI);
                const int a = (int)place % kRound, wave = a / (kRound / kWaves);
                const float turn = (float)(a % (kRound / kWaves)) / (kRound / kWaves), swell = waves[wave] + (waves[(wave + 1) % kWaves] - waves[wave]) * turn * turn * (3 - 2 * turn);
                const float out = fmaxf(0, away - 0.97f) / ((far ? 0.40f : 0.24f) * (0.85f + 0.3f * swell));
                if (out >= 1) continue;
                const float left = 1 - out, begins = fminf(1, (away - 0.85f) / 0.12f);
                const float shows = left * left * (3 - 2 * left) * (1 - (0.1f + 0.5f * out) * streak[a]) * begins * begins * (3 - 2 * begins);
                // The farther out, the farther in the cover it is from.
                const float from = fminf(out * 10, kDeep - kOver - 1), part = from - floorf(from);
                const int k = (int)from;
                uint8_t *pixel = rays + 4 * (y * kSide + x);
                for (int i = 0; i < 3; i++) {
                    const float low = sums[a][k][i] * (1 - part) + sums[a][k + 1][i] * part, high = sums[a][k + kOver][i] * (1 - part) + sums[a][k + kOver + 1][i] * part;
                    pixel[i] = (uint8_t)(shows * (high - low) / kOver);
                }
                pixel[3] = (uint8_t)(255 * shows);
            }
        }
        CGContextRef out = CGBitmapContextCreate(rays, kSide, kSide, 8, kSide * 4, space, kCGImageAlphaPremultipliedLast | (uint32_t)kCGBitmapByteOrder32Big);
        CGImageRef picture = out ? CGBitmapContextCreateImage(out) : NULL;
        if (picture) made = [UIImage imageWithCGImage:picture];
        CGImageRelease(picture);
        CGContextRelease(out);
    }
    CGContextRelease(in);
    CGColorSpaceRelease(space);
    free(cover);
    free(rays);
    free(sums);
    free(streak);
    return made;
}

// The three colors a cover has the most of, the strongest first: the ones that are nearly gray count for little, and no two are of a kind. Of a
// cover in one color they are that one, a darker and a warmer.
static NSArray<UIColor *> *colorsOf(UIImage *image) {
    enum { kSide = 40, kHues = 18 };
    uint8_t pixels[kSide * kSide * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef into = CGBitmapContextCreate(pixels, kSide, kSide, 8, kSide * 4, space, kCGImageAlphaNoneSkipLast | (uint32_t)kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (!into || !image.CGImage) {
        CGContextRelease(into);
        return nil;
    }
    CGContextSetInterpolationQuality(into, kCGInterpolationMedium);
    CGContextDrawImage(into, CGRectMake(0, 0, kSide, kSide), image.CGImage);
    CGContextRelease(into);
    double weights[kHues] = {0}, sums[kHues][3] = {{0}}, gray = 0;
    for (int i = 0; i < kSide * kSide; i++) {
        const double c[3] = {pixels[4 * i] / 255.0, pixels[4 * i + 1] / 255.0, pixels[4 * i + 2] / 255.0};
        const double most = fmax(c[0], fmax(c[1], c[2])), least = fmin(c[0], fmin(c[1], c[2])), range = most - least;
        gray += most;
        if (range < 0.06) continue;
        double hue = most == c[0] ? (c[1] - c[2]) / range : most == c[1] ? 2 + (c[2] - c[0]) / range : 4 + (c[0] - c[1]) / range;
        if (hue < 0) hue += 6;
        const int k = (int)(hue / 6 * kHues) % kHues;
        const double weight = range * (0.3 + range / fmax(most, 0.01));
        weights[k] += weight;
        for (int j = 0; j < 3; j++) sums[k][j] += weight * c[j];
    }
    double all = 0;
    for (int k = 0; k < kHues; k++) all += weights[k];
    NSMutableArray<UIColor *> *colors = [NSMutableArray array];
    for (int n = 0; n < 3 && all > 8; n++) {
        int best = -1;
        for (int k = 0; k < kHues; k++) if (weights[k] > 0 && (best < 0 || weights[k] > weights[best])) best = k;
        if (best < 0 || weights[best] < (n ? 0.05 : 0) * all) break;
        [colors addObject:[UIColor colorWithRed:sums[best][0] / weights[best] green:sums[best][1] / weights[best] blue:sums[best][2] / weights[best] alpha:1]];
        for (int k = -1; k <= 1; k++) weights[(best + k + kHues) % kHues] = 0;
    }
    if (!colors.count) [colors addObject:[UIColor colorWithWhite:fmax(0.3, fmin(gray / (kSide * kSide), 0.6)) alpha:1]];
    CGFloat h = 0, s = 0, b = 0, a = 0;
    [colors[0] getHue:&h saturation:&s brightness:&b alpha:&a];
    if (colors.count < 2) [colors addObject:[UIColor colorWithHue:h saturation:s brightness:MAX(0.34, b * 0.5) alpha:1]];
    if (colors.count < 3) [colors addObject:[UIColor colorWithHue:fmod(h + 0.06, 1) saturation:s brightness:MIN(1, b * 1.1) alpha:1]];
    return colors;
}

- (void)setCover:(UIImage *)cover {
    // One already here is not given up for a smaller one.
    if (cover == _cover || !cover || cover.size.width * cover.scale < _cover.size.width * _cover.scale) return;
    _cover = cover;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        // The disc as soon as there is one: what lies round it takes longer.
        UIImage *disc = faded(cover, 720, 0.97, YES);
        dispatch_async(dispatch_get_main_queue(), ^{
            SGRStemSong *song = weakSelf;
            if (!song || song->_cover != cover) return;
            song.disc = disc;
            SGRPlayerStemsRefresh();
        });
        NSArray<UIColor *> *colors = colorsOf(cover);
        UIImage *haze = faded(blurred(cover), 256, 0, NO), *near = raysOf(cover, NO), *far = raysOf(cover, YES);
        NSArray<UIImage *> *rays = near && far ? @[near, far] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            SGRStemSong *song = weakSelf;
            if (!song || song->_cover != cover) return;
            song.haze = haze;
            song.rays = rays;
            song.colors = colors;
            SGRPlayerStemsRefresh();
        });
    });
    [SGRPalette tintForImage:cover surface:SGRNeutralField() strong:YES completion:^(UIColor *tint) {
        SGRStemSong *song = weakSelf;
        if (!song || !tint) return;
        song.tint = SGRBrightTint(tint) ?: tint;
        SGRPlayerStemsRefresh();
    }];
}

@end

static NSMutableDictionary<NSString *, SGRStemSong *> *sg_songs;   // the ones shown lately

static SGRStemSong *songOf(SPTPlayerTrack *track) {
    if (![track isKindOfClass:objc_getClass("SPTPlayerTrack")]) return nil;
    NSString *uri = SGURIString(track.URI);
    if (!uri) return nil;
    if (!sg_songs) sg_songs = [NSMutableDictionary dictionary];
    SGRStemSong *song = sg_songs[uri];
    if (!song) {
        if (sg_songs.count > 12) [sg_songs removeAllObjects];   // the discs keep the ones they show
        song = [SGRStemSong new];
        song.uri = uri;
        sg_songs[uri] = song;
        SGRTrackArtwork(track, ^(UIImage *image) { song.cover = image; });
    }
    if (track.trackTitle.length) song.title = track.trackTitle;
    if (track.artistName.length) {
        // Every credited artist, as Spotify names them under a title.
        NSMutableArray<NSString *> *names = [NSMutableArray arrayWithObject:track.artistName];
        NSDictionary *metadata = track.metadata;
        for (int i = 1; i < 6 && [metadata isKindOfClass:NSDictionary.class]; i++) {
            NSString *name = metadata[[NSString stringWithFormat:@"artist_name:%d", i]];
            if (![name isKindOfClass:NSString.class] || !name.length) break;
            [names addObject:name];
        }
        NSString *all = [names componentsJoinedByString:@", "];
        if (![song.artist isEqualToString:all]) song.artist = all;
    }
    return song;
}

// The queue's songs, nearest first: not its dividers, and not podcasts.
static NSArray<SPTPlayerTrack *> *coming(void) {
    SPTPlayerState *state = SGPlayerState();
    id future = [state respondsToSelector:@selector(future)] ? state.future : nil;
    NSMutableArray *tracks = [NSMutableArray array];
    if (![future isKindOfClass:NSArray.class]) return tracks;
    for (id item in (NSArray *)future) {
        if (tracks.count >= kMostComing) break;
        if (![item isKindOfClass:objc_getClass("SPTPlayerTrack")]) continue;
        NSString *uri = SGURIString([(SPTPlayerTrack *)item URI]);
        if ([uri hasPrefix:@"spotify:track:"] || [uri hasPrefix:@"spotify:local:"]) [tracks addObject:item];
    }
    // The one picked to be next, wherever in the queue it is.
    NSString *picked = SGSingMashupPicked();
    for (id item in picked ? (NSArray *)future : @[]) {
        if (![item isKindOfClass:objc_getClass("SPTPlayerTrack")] || ![SGURIString([(SPTPlayerTrack *)item URI]) isEqualToString:picked]) continue;
        [tracks removeObject:item];
        [tracks insertObject:item atIndex:0];
        break;
    }
    return tracks;
}

#pragma mark - what is drawn out between two discs

// After Paper.js's metaballs; nil where they are too far apart, or one is in the other.
static UIBezierPath *neckOf(CGPoint a, CGFloat ra, CGPoint b, CGFloat rb) {
    CGFloat apart = hypot(b.x - a.x, b.y - a.y);
    if (ra < 4 || rb < 4 || apart <= fabs(ra - rb) || apart > (ra + rb) * 1.35) return nil;
    const CGFloat spread = 0.5, reach = 2.4;
    CGFloat ua = 0, ub = 0;
    if (apart < ra + rb) {
        ua = acos((ra * ra + apart * apart - rb * rb) / (2 * ra * apart));
        ub = acos((rb * rb + apart * apart - ra * ra) / (2 * rb * apart));
    }
    CGFloat along = atan2(b.y - a.y, b.x - a.x), most = acos(MAX(-1, MIN((ra - rb) / apart, 1)));
    CGFloat a1 = along + ua + (most - ua) * spread, a2 = along - ua - (most - ua) * spread;
    CGFloat b1 = along + M_PI - ub - (M_PI - ub - most) * spread, b2 = along - M_PI + ub + (M_PI - ub - most) * spread;
    CGPoint pa1 = CGPointMake(a.x + ra * cos(a1), a.y + ra * sin(a1)), pa2 = CGPointMake(a.x + ra * cos(a2), a.y + ra * sin(a2));
    CGPoint pb1 = CGPointMake(b.x + rb * cos(b1), b.y + rb * sin(b1)), pb2 = CGPointMake(b.x + rb * cos(b2), b.y + rb * sin(b2));
    CGFloat total = ra + rb, pull = MIN(spread * reach, hypot(pa1.x - pb1.x, pa1.y - pb1.y) / total) * MIN(1, apart * 2 / total);
    CGFloat ha = ra * pull, hb = rb * pull;
    UIBezierPath *neck = [UIBezierPath bezierPath];
    [neck moveToPoint:pa1];
    [neck addCurveToPoint:pb1 controlPoint1:CGPointMake(pa1.x + ha * cos(a1 - M_PI_2), pa1.y + ha * sin(a1 - M_PI_2))
            controlPoint2:CGPointMake(pb1.x + hb * cos(b1 + M_PI_2), pb1.y + hb * sin(b1 + M_PI_2))];
    [neck addLineToPoint:pb2];
    [neck addCurveToPoint:pa2 controlPoint1:CGPointMake(pb2.x + hb * cos(b2 - M_PI_2), pb2.y + hb * sin(b2 - M_PI_2))
            controlPoint2:CGPointMake(pa2.x + ha * cos(a2 + M_PI_2), pa2.y + ha * sin(a2 + M_PI_2))];
    [neck closePath];
    return neck;
}

#pragma mark - a disc

@interface SGRStemDisc : UIImageView
@property (nonatomic, strong) SGRStemSong *song;
@end

@implementation SGRStemDisc

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.contentMode = UIViewContentModeScaleAspectFill;
    self.userInteractionEnabled = YES;
    self.isAccessibilityElement = YES;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat round = self.image ? 0 : self.bounds.size.width / 2;
    if (fabs(self.layer.cornerRadius - round) > 0.1) self.layer.cornerRadius = round;
}

- (void)setSong:(SGRStemSong *)song {
    BOOL another = song != _song;
    _song = song;
    UIImage *image = song.disc;
    if (image == self.image && (image || !another)) return;
    self.image = image;
    self.backgroundColor = image || !song ? UIColor.clearColor : SGRSolidGlassFill();
    [self setNeedsLayout];
}

@end

// One of the four: a disc with a rim, the part's symbol and its name, and touches of its own.
@interface SGRStemPart : UIView
@property (nonatomic, readonly) SGRStemDisc *disc;
@property (nonatomic, copy) void (^tapped)(void);
@property (nonatomic, copy) void (^holds)(BOOL down);
@property (nonatomic, copy) void (^turns)(float volume);   // dragged up or down while it is held
@property (nonatomic) float volume;                         // 0 to 1, which its name says where it is not 1
- (instancetype)initWithPart:(SGSingMixPart)part;
// `half`, the color of its other half, nil for all of it in one.
- (void)setRim:(UIColor *)color half:(UIColor *)half settled:(BOOL)settled;
// Its rim, its symbol and its name, which are not there while it flies.
- (void)setTold:(BOOL)told animated:(BOOL)animated;
@property (nonatomic, readonly) BOOL told;
@property (nonatomic, readonly) SGRStemRing *ring;
// As the part sounds, 0 to 1: a little larger, and what is round it longer and brighter.
- (void)soundLoud:(float)loud seconds:(double)seconds;
// One song's cover goes over into the other's, in `seconds`, as the part itself does.
- (void)showSong:(SGRStemSong *)song in:(NSTimeInterval)seconds;
@end

@implementation SGRStemPart {
    UIView *_badge, *_rim;
    UIView *_over;         // on the rim, whose border would hide a layer of its own:
    CAShapeLayer *_half;   // the half of it that is of the other song
    UIImageView *_glyph;
    UILabel *_name;
    BOOL _held, _turning;
    CGFloat _beats;
    CGFloat _from;       // where the finger was, and how loud it was, as it began to turn it
    float _was;
    NSString *_called;
}

- (instancetype)initWithPart:(SGSingMixPart)part {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _disc = [SGRStemDisc new];
    _disc.userInteractionEnabled = NO;
    [self addSubview:_disc];
    // Over the disc, which goes over into it.
    _ring = [SGRStemRing new];
    [self addSubview:_ring];
    _rim = [UIView new];
    _rim.userInteractionEnabled = NO;
    _rim.layer.borderWidth = 2.5;
    _half = [CAShapeLayer layer];
    _half.fillColor = nil;
    _half.lineWidth = 2.5;
    _half.hidden = YES;
    [self addSubview:_rim];
    _over = [UIView new];
    _over.userInteractionEnabled = NO;
    [_over.layer addSublayer:_half];
    [self addSubview:_over];
    _badge = [UIView new];
    _badge.userInteractionEnabled = NO;
    _badge.backgroundColor = [UIColor colorWithWhite:0 alpha:0.62];
    [self addSubview:_badge];
    _glyph = SGSymbolView(SGSingMixPartSymbol(part), 13, UIImageSymbolWeightSemibold, 18);
    _glyph.tintColor = UIColor.whiteColor;
    [_badge addSubview:_glyph];
    _name = [UILabel new];
    _called = SGSingMixPartName(part);
    _volume = 1;
    _name.text = _called;
    _name.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryExtraExtraLarge);
    _name.textColor = SGRSecondary();
    _name.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_name];
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)];
    hold.minimumPressDuration = kHold;
    [self addGestureRecognizer:hold];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(wasTapped)]];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = _name.text;
    self.accessibilityTraits = UIAccessibilityTraitButton | UIAccessibilityTraitAdjustable;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = self.bounds.size.width;
    _disc.bounds = CGRectMake(0, 0, side, side);
    _disc.center = CGPointMake(side / 2, side / 2);
    // Neither is moved while it is larger with the sound.
    _rim.bounds = _over.bounds = _disc.bounds;
    _rim.center = _over.center = CGPointMake(side / 2, side / 2);
    _rim.layer.cornerRadius = side / 2;
    _half.path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(side / 2, side / 2) radius:side / 2 - 1.25 startAngle:-M_PI_2 endAngle:M_PI_2 clockwise:YES].CGPath;
    _ring.center = CGPointMake(side / 2, side / 2);
    _ring.radius = side / 2;
    _badge.frame = CGRectMake((side - 28) / 2, side - 20, 28, 28);
    _badge.layer.cornerRadius = 14;
    _glyph.center = CGPointMake(14, 14);
    _name.frame = CGRectMake(-20, side + 9, side + 40, kLabel);
}

- (void)showSong:(SGRStemSong *)song in:(NSTimeInterval)seconds {
    if (song == _disc.song || !_disc.image || !self.window || self.hidden || self.alpha < 0.01) {
        _disc.song = song;
        return;
    }
    [UIView transitionWithView:_disc duration:seconds options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:^{ self->_disc.song = song; } completion:nil];
    if (SGRReduceMotion()) return;
    // And a small beat of it, for the eye to see which one went.
    CASpringAnimation *beat = [CASpringAnimation animationWithKeyPath:@"transform.scale"];
    beat.fromValue = @1.07;
    beat.toValue = @1;
    beat.damping = 12;
    beat.stiffness = 180;
    beat.duration = beat.settlingDuration;
    [self.layer addAnimation:beat forKey:@"turned"];
}

- (void)setRim:(UIColor *)color half:(UIColor *)half settled:(BOOL)settled {
    UIColor *rim = [color colorWithAlphaComponent:settled ? 0.95 : 0.3], *other = [half colorWithAlphaComponent:settled ? 0.95 : 0.3];
    if (!CGColorEqualToColor(_rim.layer.borderColor, rim.CGColor)) _rim.layer.borderColor = rim.CGColor;
    if (_half.hidden != (half == nil)) _half.hidden = half == nil;
    if (other && !CGColorEqualToColor(_half.strokeColor, other.CGColor)) _half.strokeColor = other.CGColor;
}

- (void)setTold:(BOOL)told animated:(BOOL)animated {
    if (told == _told && animated) return;
    _told = told;
    void (^change)(void) = ^{
        self->_name.alpha = told ? 1 : 0;
        self->_rim.alpha = self->_over.alpha = self->_badge.alpha = told ? 0.35 + 0.65 * self->_volume : 0;
    };
    if (animated) SGRAnimate(SGRMotionFade, change, nil);
    else change();
}

- (void)soundLoud:(float)loud seconds:(double)seconds {
    const CGFloat scale = 1 + 0.08 * fminf(1, [_ring showLoud:loud seconds:seconds]);
    if (fabs(scale - _beats) < 0.001) return;
    _beats = scale;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _disc.transform = _rim.transform = _over.transform = CGAffineTransformMakeScale(scale, scale);
    _ring.radius = self.bounds.size.width / 2 * scale;
    [CATransaction commit];
}

- (void)wasTapped {
    if (self.tapped) self.tapped();
}

- (void)setVolume:(float)volume {
    if (volume == _volume) return;
    _volume = volume;
    _name.text = volume == 1 ? _called : [NSString stringWithFormat:@"%@ · %.0f%%", _called, volume * 100];
    if (_told) _rim.alpha = _over.alpha = _badge.alpha = 0.35 + 0.65 * volume;
    _disc.alpha = _ring.alpha = 0.3 + 0.7 * volume;
}

// Held still it is heard alone; dragged up or down from there it is as loud as the finger says, the whole way in a hundred points and
// a half, and all the others are heard with it.
- (void)turnTo:(CGFloat)y {
    if (!_turning) {
        if (fabs(y - _from) < 10) return;
        _turning = YES;
        _from = y;
        _was = _volume;
        if (self.holds) self.holds(NO);
    }
    float volume = fmaxf(0, fminf(_was + (float)((_from - y) / 150), 1));
    if (volume > 0.97f) volume = 1;
    if (volume == _volume) return;
    if (volume == 0 || volume == 1) [[UISelectionFeedbackGenerator new] selectionChanged];
    self.volume = volume;
    if (self.turns) self.turns(volume);
}

- (void)accessibilityIncrement { self.volume = fminf(1, _volume + 0.1f); if (self.turns) self.turns(_volume); }
- (void)accessibilityDecrement { self.volume = fmaxf(0, _volume - 0.1f); if (self.turns) self.turns(_volume); }

- (void)held:(UILongPressGestureRecognizer *)hold {
    BOOL down = hold.state == UIGestureRecognizerStateBegan || hold.state == UIGestureRecognizerStateChanged;
    CGFloat y = [hold locationInView:self.superview].y;
    if (hold.state == UIGestureRecognizerStateBegan) _from = y, _turning = NO;
    if (hold.state == UIGestureRecognizerStateChanged) [self turnTo:y];
    if (down == _held) return;
    _held = down;
    SGRAnimate(SGRMotionPress, ^{ self.transform = down ? CGAffineTransformMakeScale(1.08, 1.08) : CGAffineTransformIdentity; }, nil);
    if (self.holds && !(_turning && !down)) self.holds(down);
}

- (BOOL)accessibilityActivate {
    [self wasTapped];
    return YES;
}

@end

#pragma mark - the deck

typedef struct { double at, speed, to; } Spring;

// On its way for `seconds`, a little short of bouncing. Whether it still moves.
static BOOL springOn(Spring *s, double seconds) {
    const double stiffness = 130, damping = 19;
    for (double left = seconds; left > 0; left -= 1 / 240.0) {
        double step = MIN(left, 1 / 240.0);
        s->speed += ((s->to - s->at) * stiffness - s->speed * damping) * step;
        s->at += s->speed * step;
    }
    if (fabs(s->to - s->at) > 0.15 || fabs(s->speed) > 2) return YES;
    s->at = s->to;
    s->speed = 0;
    return NO;
}

// A name over its artists, beside a disc: cut short with dots where they are longer than the room, as nothing is to run into a disc.
@interface SGRStemNames : UIView
@property (nonatomic, readonly) UILabel *title, *artist;
@property (nonatomic) BOOL trailing;   // against the right edge
@end

@implementation SGRStemNames

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    _title = [UILabel new];
    _title.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryExtraExtraLarge);
    _title.textColor = SGRPrimary();
    _artist = [UILabel new];
    _artist.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryExtraExtraLarge);
    _artist.textColor = SGRSecondary();
    [self addSubview:_title];
    [self addSubview:_artist];
    return self;
}

- (void)showSong:(SGRStemSong *)song {
    NSString *title = song.title ?: @"", *artist = song.artist ?: @"";
    if ([_title.text isEqualToString:title] && [_artist.text isEqualToString:artist]) return;
    _title.text = title;
    _artist.text = artist;
    [self setNeedsLayout];
}

- (CGFloat)height { return ceil(_title.font.lineHeight) + ceil(_artist.font.lineHeight) + 1; }

// As wide as its words, so that against the right edge they end there.
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, y = 0;
    for (UILabel *label in @[_title, _artist]) {
        CGFloat height = ceil(label.font.lineHeight), words = ceil([label.text ?: @"" sizeWithAttributes:@{NSFontAttributeName: label.font}].width) + 1;
        CGFloat takes = MIN(width, words);
        CGRect frame = CGRectMake(_trailing ? width - takes : 0, y, takes, height);
        if (!CGRectEqualToRect(label.frame, frame)) label.frame = frame;
        y += height + 1;
    }
}

@end

@interface SGRStemDeck : UIView <UIGestureRecognizerDelegate>
@property (nonatomic) CGFloat top;      // where the header's row ends
@property (nonatomic) CGRect header;    // that row
- (void)refresh;
- (void)setBare:(BOOL)bare;
- (void)toggleParts;
- (CGRect)mainFrame;
- (void)setMainHidden:(BOOL)hidden;
- (void)comeFrom:(CGRect)cover;
@property (nonatomic, weak) SGRStemField *field;   // the light behind it
@end

static BOOL shown(void);

// A hold on next: the ring fills; full, the way over is asked for as soon as there is enough of the song ahead; and it is on its way.
typedef NS_ENUM(NSInteger, Force) { ForceNone, ForceFills, ForceWaits, ForceSent };
static const NSTimeInterval kFills = 0.7, kForceMost = 14;

static BOOL touches(CGRect rect, CGPoint center, CGFloat radius);

@implementation SGRStemDeck {
    UIView *_drop;                      // the two discs and what is between them, masked to their outline
    CAShapeLayer *_shapes[3];
    UIImageView *_wash[2];
    SGRStemDisc *_discs[2], *_third;
    struct { Spring x, y, r; } _where[3];   // the third disc's is the last
    NSInteger _main;                    // which of the two is the song that plays alone, or the one gone over from
    BOOL _two;                          // both are shown
    NSInteger _heldSong;                // 0 the first, 1 the second, -1 for none
    NSArray<SGRStemPart *> *_parts;     // in SGSingMixPart's order
    SGRStemNames *_names[2];
    UILabel *_title, *_artist, *_note;  // _note: what the models still keep it from, for as long as they do
    SGRGlyphButton *_middle, *_fold, *_add, *_share, *_queue, *_previous, *_play, *_next, *_more, *_type;
    SGRStemBar *_bar;
    CADisplayLink *_link;
    NSTimer *_look;
    UISelectionFeedbackGenerator *_feedback;
    CGFloat _stage;                     // what the discs' measures are shares of
    CGPoint _center;
    BOOL _open, _bare, _placed, _away;   // _away: a stand-in flies in the discs' place
    Spring _split[kSGSingMixParts];     // how far each part is from the disc it comes out of to its place, 0 to 1,
    double _waits[kSGSingMixParts];     // and the seconds until it goes
    CGPoint _homes[kSGSingMixParts];    // that place
    BOOL _splits;                       // they are on their way
    CAShapeLayer *_goo[2];              // what they are held to either disc by meanwhile
    SGRStemRing *_rings[2];
    CADisplayLink *_beats;              // moves what is round the discs and behind them while the song plays
    BOOL _hears;                        // the sound is asked for (SGRPlayerSoundWanted)
    CFTimeInterval _beatAt;
    float _rate;                        // times a second they are drawn
    NSArray<UILabel *> *_captions;      // under the glyphs
    UIView *_slot, *_dots;              // the fader's way between two discs
    BOOL _fading;
    NSUInteger _faded;                  // counts the fader's uses, for the last of them to put it away
    NSMutableDictionary<NSString *, NSNumber *> *_saved;   // of the songs Spotify was at: whether each is saved
    unsigned _soloed;                   // the parts under a finger, a bit each
    SGSingStemPhase _phase;
    CAShapeLayer *_ring;                // round next, while a hold on it asks for the way over
    Force _force;
    NSUInteger _pick;                   // which of the songs to come the mashup is with
    NSString *_over;                    // that one's URI while it is asked for or heard
    CAShapeLayer *_load;                // round the button in the middle until it is
    UIPanGestureRecognizer *_fades;     // on that button: from the one song to the other
    double _fadedFrom;
    SGSingLeave _forcedAs;              // what the hold, or a tap on the disc's button, asked for
    CFAbsoluteTime _forcedAt;
    NSUInteger _holds, _looks;
    CFAbsoluteTime _tappedPlay;
}

- (SGRGlyphButton *)button:(NSString *)symbol size:(CGFloat)size title:(NSString *)title tap:(void (^)(SGRStemDeck *deck))tap {
    SGRGlyphButton *button = [SGRGlyphButton buttonWithSymbol:symbol pointSize:size title:title];
    button.glyph.tintColor = SGRPrimary();
    __weak typeof(self) weakSelf = self;
    button.onTap = ^{ if (weakSelf) tap(weakSelf); };
    [self addSubview:button];
    return button;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _heldSong = -1;
    _feedback = [UISelectionFeedbackGenerator new];
    _saved = [NSMutableDictionary dictionary];
    _drop = [UIView new];
    CALayer *mask = [CALayer layer];
    for (int i = 0; i < 3; i++) {
        _shapes[i] = [CAShapeLayer layer];
        // Its shadow is the soft edge.
        _shapes[i].fillColor = UIColor.blackColor.CGColor;
        _shapes[i].shadowColor = UIColor.blackColor.CGColor;
        _shapes[i].shadowOffset = CGSizeZero;
        _shapes[i].shadowOpacity = 1;
        _shapes[i].shadowRadius = 2.5;
        [mask addSublayer:_shapes[i]];
    }
    _drop.layer.mask = mask;
    [self addSubview:_drop];
    for (int i = 0; i < 2; i++) {
        _wash[i] = [UIImageView new];
        [_drop addSubview:_wash[i]];
    }
    for (int i = 0; i < 2; i++) {
        _discs[i] = [SGRStemDisc new];
        [_drop addSubview:_discs[i]];
        UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(discHeld:)];
        hold.minimumPressDuration = kHold;
        [_discs[i] addGestureRecognizer:hold];
    }
    // Over the discs, which go over into them.
    for (int i = 0; i < 2; i++) {
        _rings[i] = [SGRStemRing new];
        [self addSubview:_rings[i]];
    }
    _third = [SGRStemDisc new];
    _third.userInteractionEnabled = NO;
    _third.isAccessibilityElement = NO;
    _third.alpha = 0;
    [self addSubview:_third];
    for (int i = 0; i < 2; i++) {
        _goo[i] = [CAShapeLayer layer];
        _goo[i].hidden = YES;
        [self.layer addSublayer:_goo[i]];
    }

    __weak typeof(self) weakSelf = self;
    NSMutableArray<SGRStemPart *> *parts = [NSMutableArray array];
    for (NSInteger i = 0; i < kSGSingMixParts; i++) {
        SGSingMixPart part = (SGSingMixPart)i;
        SGRStemPart *view = [[SGRStemPart alloc] initWithPart:part];
        view.tapped = ^{ [weakSelf turn:part]; };
        view.holds = ^(BOOL down) { [weakSelf solo:part down:down]; };
        view.turns = ^(float volume) { [weakSelf turn:part to:volume]; };
        view.hidden = YES;
        [view setTold:NO animated:NO];
        [self addSubview:view];
        [parts addObject:view];
    }
    _parts = parts;
    for (int i = 0; i < 2; i++) {
        _names[i] = [SGRStemNames new];
        _names[i].trailing = i == 1;
        _names[i].alpha = 0;
        [self addSubview:_names[i]];
    }
    _title = [UILabel new];
    _title.font = SGRPlayerTitleFont(UIContentSizeCategoryExtraExtraLarge);
    _title.textColor = SGRPrimary();
    _artist = [UILabel new];
    _artist.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryExtraExtraLarge);
    _artist.textColor = SGRSecondary();
    _note = [UILabel new];
    _note.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightMedium, UIContentSizeCategoryLarge);
    _note.textColor = SGRSecondary();
    _note.adjustsFontSizeToFitWidth = YES;
    _note.minimumScaleFactor = 0.7;
    for (UILabel *label in @[_title, _artist, _note]) {
        label.textAlignment = NSTextAlignmentCenter;
        [self addSubview:label];
    }

    _slot = [UIView new];
    _slot.userInteractionEnabled = NO;
    _dots = [UIView new];
    _dots.alpha = 0;
    for (int i = 0; i < kSteps; i++) {
        CALayer *dot = [CALayer layer];
        const CGFloat side = i == kSteps / 2 ? 6 : 4;
        dot.bounds = CGRectMake(0, 0, side, side);
        dot.cornerRadius = side / 2;
        dot.backgroundColor = [UIColor colorWithWhite:1 alpha:i == kSteps / 2 ? 0.95 : 0.6].CGColor;
        [_dots.layer addSublayer:dot];
    }
    [_slot addSubview:_dots];
    [self addSubview:_slot];
    _middle = [self button:@"arrow.triangle.2.circlepath" size:17 title:SGL(@"Mix with the next song") tap:^(SGRStemDeck *deck) { [deck mix]; }];
    _fold = [self button:@"circle.grid.cross.fill" size:20 title:SGL(@"Parts") tap:^(SGRStemDeck *deck) { [deck toggleParts]; }];
    _type = [self button:@"slider.horizontal.3" size:19 title:SGL(@"Mix options") tap:^(SGRStemDeck *deck) { SGRPlayerStemOptionsPresent(deck); }];
    _add = [self button:@"plus.circle" size:20 title:SGL(@"Add to playlist") tap:^(SGRStemDeck *deck) { [deck save]; }];
    _share = [self button:@"square.and.arrow.up" size:19 title:SGL(@"Share") tap:^(SGRStemDeck *deck) { SGRPlayerShare(); }];
    _queue = [self button:@"list.bullet" size:19 title:SGL(@"Queue") tap:^(SGRStemDeck *deck) {
        UIView *queue = SGRFindByIdentifier(SGRPlayerSpotifyView(), @"QueueButtonNowPlaying", &kQueueKey);
        if (queue) SGRActivate(queue);
        else SGOpenSpotifyURI([NSURL URLWithString:@"spotify:now-playing:queue"]);
    }];
    NSMutableArray<UILabel *> *captions = [NSMutableArray array];
    for (NSString *name in @[SGL(@"Parts"), SGL(@"Mix"), SGL(@"Save"), SGL(@"Share"), SGL(@"Queue")]) {
        UILabel *caption = [UILabel new];
        caption.text = name;
        caption.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
        caption.textColor = SGRSecondary();
        caption.textAlignment = NSTextAlignmentCenter;
        caption.adjustsFontSizeToFitWidth = YES;
        caption.minimumScaleFactor = 0.8;
        caption.isAccessibilityElement = NO;   // the button says it
        [self addSubview:caption];
        [captions addObject:caption];
    }
    _captions = captions;
    _bar = [SGRStemBar new];
    _bar.onJump = ^{
        SGRStemDeck *deck = weakSelf;
        if (!deck || ![deck stays] || deck->_force != ForceNone) return;
        [deck ringOn:deck->_next as:SGSingLeaveSkip];
        [deck force:ForceWaits];
    };
    _bar.onStay = ^{ [weakSelf stayHere]; };
    [self addSubview:_bar];
    _previous = [self button:@"backward.fill" size:26 title:SGL(@"Previous track") tap:^(SGRStemDeck *deck) { [deck skip:-1]; }];
    _play = [self button:@"pause.fill" size:38 title:SGL(@"Pause") tap:^(SGRStemDeck *deck) { [deck togglePlay]; }];
    _next = [self button:@"forward.fill" size:26 title:SGL(@"Next track") tap:^(SGRStemDeck *deck) { [deck skip:1]; }];
    UILongPressGestureRecognizer *force = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(nextHeld:)];
    force.minimumPressDuration = 0.2;
    [_next addGestureRecognizer:force];
    _next.accessibilityCustomActions = @[[[UIAccessibilityCustomAction alloc] initWithName:SGL(@"Go over with a transition") actionHandler:^BOOL(UIAccessibilityCustomAction *action) {
        [weakSelf force:ForceWaits];
        return YES;
    }]];
    _load = [CAShapeLayer layer];
    _load.fillColor = nil;
    _load.strokeColor = UIColor.whiteColor.CGColor;
    _load.lineWidth = 2.5;
    _load.lineCap = kCALineCapRound;
    _load.opacity = 0;
    _load.path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(kMiddle / 2, kMiddle / 2) radius:kMiddle / 2 + 3 startAngle:-M_PI_2 endAngle:1.5 * M_PI clockwise:YES].CGPath;
    [_middle.layer addSublayer:_load];
    // Between two songs a finger mixed it is a fader too: dragged toward one of them, that one takes over.
    _fades = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(faded:)];
    _fades.delegate = self;
    [_middle addGestureRecognizer:_fades];
    [_third addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(nextPick)]];
    for (int i = 0; i < 2; i++) {
        for (int way = 0; way < 2; way++) {
            UISwipeGestureRecognizer *swipe = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swiped:)];
            swipe.direction = way ? UISwipeGestureRecognizerDirectionRight : UISwipeGestureRecognizerDirectionLeft;
            [_discs[i] addGestureRecognizer:swipe];
        }
    }
    _forcedAs = SGSingLeaveSkip;
    _ring = [CAShapeLayer layer];
    _ring.fillColor = nil;
    _ring.strokeColor = UIColor.whiteColor.CGColor;
    _ring.lineWidth = 3;
    _ring.lineCap = kCALineCapRound;
    _ring.opacity = 0;
    [_next.layer addSublayer:_ring];
    // Spotify's own ⋯, which is faded with the title row it is in.
    _more = [self button:@"ellipsis" size:20 title:SGL(@"More") tap:^(SGRStemDeck *deck) {
        SGRActivate(SGRFindByIdentifier(sg_host, @"Context menu", &kSpotifyMoreKey));
    }];

    for (NSNotificationName name in @[SGSingMashupDidChangeNotification, SGRNowPlayingArtworkDidChangeNotification]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed) name:name object:nil];
    }
    return self;
}

- (void)dealloc {
    if (_hears) SGRPlayerSoundWanted(NO);
    [_look invalidate];
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        [self refresh];
        [self lookOn:YES];
        return;
    }
    // They went from under the finger.
    [self soloNone];
    [self hearSong:-1];
    [_link invalidate];
    _link = nil;
    if (_splits || (_open != (_split[0].at > 0.5))) [self settleParts];
    [self beatOn:NO];
    [self lookOn:NO];
}

// Where the song is, and how much of what is heard is whose, is told by the sound alone.
- (void)lookOn:(BOOL)on {
    on = on && self.window;
    if (on == (_look != nil)) return;
    [_look invalidate];
    _look = nil;
    if (!on) return;
    __weak typeof(self) weakSelf = self;
    // repeats: the bar follows the sound, which tells nobody how far it is; ends when the deck leaves its window
    _look = [NSTimer timerWithTimeInterval:kLook repeats:YES block:^(NSTimer *timer) {
        if (UIApplication.sharedApplication.applicationState != UIApplicationStateBackground) [weakSelf look];
    }];
    _look.tolerance = kLook / 10;
    [NSRunLoop.mainRunLoop addTimer:_look forMode:NSRunLoopCommonModes];
}

- (void)look {
    SPTPlayerState *state = SGPlayerState();
    SGSingStemBar bar = SGSingMashupBar();
    [_bar showBar:bar paused:state.isPaused];
    [self showPlay:state];
    [self showAdd];
    // The next song is at the mark: its disc comes in with its sound.
    BOOL two = [self wantsTwo:bar];
    if (two != _two) [self refresh];
    else if (_two) [self aim:YES];
    BOOL can = _phase == SGSingStemMixed || _phase == SGSingStemOver || (_phase == SGSingStemAlone && _bar.nextName);
    CGFloat alpha = _bare ? 0 : can ? 1 : 0.45;
    if (fabs(_middle.alpha - alpha) > 0.01) _middle.alpha = alpha;
    if (_force > ForceFills) [self pushOn];
    [self showLoad];
    // Spotify adds views of its own with a song, a while after it began (Switch to video): faded as the rest, looked for once a second.
    if (++_looks % 10 == 0 && self.superview && shown()) SGRPlayerStemsFade(YES);
    if (_looks % 10 == 1) [self showNote];
    [self showRims];
    [self beatOn:!state.isPaused && state.isPlaying && !_bare];
    [self.field showColors:_discs[_main].song.colors next:_two ? _discs[1 - _main].song.colors : nil share:_two ? SGSingMashupShare() : 1];
    if (!_beats) [self.field flow:kLook loud:0 two:NO];   // nothing else moves it, and its colors are to be right all the same
}

// The rings, drawn from the sound while there is any.
- (void)beatOn:(BOOL)on {
    // On a hot phone or a saving one, whose power the models need, they are drawn less often, but still from the sound: at Serious, which the
    // models alone bring with a charger or a recording, they once stood still for whole songs.
    NSProcessInfo *phone = NSProcessInfo.processInfo;
    const NSProcessInfoThermalState heat = phone.thermalState;
    const float rate = heat >= NSProcessInfoThermalStateCritical ? 15 : heat >= NSProcessInfoThermalStateSerious || phone.lowPowerModeEnabled ? 30 : 60;
    if (rate != _rate) {
        _rate = rate;
        if (_beats) _beats.preferredFrameRateRange = CAFrameRateRangeMake(MIN(rate, 30), 120, rate);
        SGLog(@"stems: the rings are drawn %.0f times a second (thermal state %ld, low power %d)", rate, (long)heat, phone.lowPowerModeEnabled);
    }
    on = on && self.window && !SGRReduceMotion() && UIApplication.sharedApplication.applicationState != UIApplicationStateBackground;
    if (on != _hears) SGRPlayerSoundWanted(_hears = on);
    if (on == (_beats != nil)) return;
    if (!on) {
        [_beats invalidate];
        _beats = nil;
        for (int i = 0; i < 2; i++) [_rings[i] showLoud:0 seconds:9];
        for (SGRStemPart *part in _parts) [part soundLoud:0 seconds:9];
        return;
    }
    // repeats: the rings follow the sound, which changes with every frame; ends when the song is paused, or the deck leaves its window
    _beats = [CADisplayLink displayLinkWithTarget:self selector:@selector(beat:)];
    _beats.preferredFrameRateRange = CAFrameRateRangeMake(MIN(rate, 30), 120, rate);
    [_beats addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

// How loud a part is, from 0 to 1: a voice at a tenth of full scale is nearly all there is to be of one.
static float seenLoud(float level) { return fminf(1, powf(fmaxf(0, level) / 0.2f, 0.6f)); }

- (void)beat:(CADisplayLink *)link {
    const double seconds = MIN(0.1, MAX(0.004, link.targetTimestamp - _beatAt));
    if (seconds < 0.72 / _rate) return;   // no more often than that, whatever else the screen does
    _beatAt = link.targetTimestamp;
    float bands[SGRSpectrumBands], song[kSGSingMixParts] = {0}, other[kSGSingMixParts] = {0};
    const float most = fmaxf(0, SGRStemBands(bands));
    const BOOL told = SGSingMashupHeard(song, other);
    if (_open || _splits) {
        for (NSInteger i = 0; i < kSGSingMixParts; i++) {
            const float level = told ? MAX(song[i], other[i]) : most * 0.1f;
            [_parts[i] soundLoud:_parts[i].alpha < 0.6 ? 0 : seenLoud(level) seconds:seconds];
        }
    }
    float louds[2] = {0};
    for (NSInteger i = 0; told && i < kSGSingMixParts; i++) louds[0] = fmaxf(louds[0], song[i]), louds[1] = fmaxf(louds[1], other[i]);
    [self.field flow:seconds loud:told ? seenLoud(fmaxf(louds[0], louds[1])) : most two:_two];
    if (_open) return;
    const float share = _two ? (float)SGSingMashupShare() : 1;
    for (int i = 0; i < 2; i++) {
        const BOOL first = i == _main;
        if (!first && !_two) continue;
        // One song alone is all of what is heard; of two, each by what is its own.
        const float has = !_two ? 1 : 0.4f + 0.6f * (first ? share : 1 - share), loud = !told ? most : !_two ? fmaxf(louds[0], louds[1]) : louds[first ? 0 : 1];
        [_rings[i] showLoud:has * (told ? seenLoud(loud) : loud) seconds:seconds];
    }
}

- (void)stayHere {
    [self force:ForceNone];
    if (_phase == SGSingStemOver && !_over) SGSingMashupOver(nil);
    else SGSingMashupStay();
}

- (void)showNote {
    NSString *note = _two || _open || _bare ? nil : SGSingMashupNote();
    if (note == _note.text || [note isEqualToString:_note.text]) return;
    _note.text = note;
}

- (BOOL)wantsTwo:(SGSingStemBar)bar {
    return _over || _phase == SGSingStemOver || _phase == SGSingStemMixed || (_phase == SGSingStemCrossing && bar.known && bar.mark >= 0 && bar.at >= bar.mark - 0.05);
}

// What is between the discs and the buttons is the player's: a pull there still closes it.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self || hit == _drop ? nil : hit;
}

#pragma mark where everything is

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat width = MIN(size.width, 460), left = round((size.width - width) / 2), margin = 28, tall = size.height;
    BOOL mirrored = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    void (^put)(UIView *, CGFloat, CGFloat, CGFloat) = ^(UIView *button, CGFloat x, CGFloat y, CGFloat side) {
        button.bounds = CGRectMake(0, 0, side, side);
        button.center = CGPointMake(round(x), round(y));
    };
    CGFloat titleHeight = ceil(_title.font.lineHeight), artistHeight = ceil(_artist.font.lineHeight), nameTop = round(tall * kNameRow - titleHeight / 2);
    CGFloat stage = MIN(width, (nameTop - _top) * 0.95);
    CGPoint center = CGPointMake(size.width / 2, round((_top + nameTop) / 2));
    BOOL moved = fabs(stage - _stage) > 0.5 || fabs(center.y - _center.y) > 0.5 || fabs(center.x - _center.x) > 0.5;
    _stage = stage;
    _center = center;
    _drop.frame = self.bounds;
    _drop.layer.mask.frame = _drop.bounds;
    _title.frame = CGRectMake(left + margin, nameTop, width - 2 * margin, titleHeight);
    _artist.frame = CGRectMake(left + margin, nameTop + titleHeight + 2, width - 2 * margin, artistHeight);
    _note.frame = CGRectMake(left + margin, CGRectGetMaxY(_artist.frame) + 1, width - 2 * margin, ceil(_note.font.lineHeight));

    NSArray<UIView *> *row = @[_fold, _type, _add, _share, _queue];
    CGFloat step = MIN(62, (width - 2 * margin) / row.count), first = size.width / 2 - step * (row.count - 1) / 2;
    [row enumerateObjectsUsingBlock:^(UIView *button, NSUInteger i, BOOL *stop) {
        const CGFloat x = first + step * (mirrored ? row.count - 1 - i : i);
        put(button, x, tall * kGlyphRow - 4, kButton);
        self->_captions[i].frame = CGRectMake(x - step / 2 + 1, round(tall * kGlyphRow - 4) + 14, step - 2, 13);
    }];
    _bar.frame = CGRectMake(left + margin, round(tall * kBarRow) - 22, width - 2 * margin, 92);
    CGFloat play = MIN(tall * kPlayRow, tall - self.safeAreaInsets.bottom - 36);
    put(_previous, size.width / 2 - width * 0.24, play, 64);
    put(_play, size.width / 2, play, 72);
    put(_next, size.width / 2 + width * 0.24, play, 64);
    if (!_ring.path) [self ringOn:_next as:_forcedAs];

    // Over against the stem mode's own button (PlayerHeader.x).
    CGFloat side = SGRGlassCircleSize;
    put(_more, mirrored ? SGRSideMargin + side / 2 : size.width - SGRSideMargin - side / 2, CGRectGetMidY(_header), side);
    SGRDarkenGlass(SGRGlassInside(_more, &kMoreGlassKey, side), &kMoreDimKey, side / 2, SGRBarDim);
    SGRPlayerMenuWatch(_more);
    SGRGlassInside(_middle, &kMiddleGlassKey, kMiddle);

    CGFloat part = round(stage * 0.27), off = stage * 0.315;
    static const CGPoint kSide[kSGSingMixParts] = {{0, -1}, {0, 1}, {-1, 0}, {1, 0}};
    for (NSInteger i = 0; i < kSGSingMixParts; i++) {
        _parts[i].bounds = CGRectMake(0, 0, part, part);
        _homes[i] = CGPointMake(center.x + kSide[i].x * off, center.y + kSide[i].y * off);
        if (!_splits) _parts[i].center = _homes[i];
    }
    [self.field lightFrom:[self convertPoint:center toView:self.field]];
    if (moved) [self aim:_placed];
    _placed = YES;
}

static BOOL sg_reading;

// Where each disc goes for what plays now.
- (void)aim:(BOOL)moving {
    if (_stage < 1) return;
    NSInteger other = 1 - _main;
    double s = _stage, x[3] = {0}, y[3] = {0}, r[3] = {0};
    x[2] = 0.60, y[2] = 0.09, r[2] = _two && _third.song ? kThird : 0;
    if (!_two) {
        r[_main] = kAlone;
        // The one that goes leaves toward where it stood.
        x[other] = _where[other].r.at > 0.5 ? -0.2 : 0.24, y[other] = _where[other].r.at > 0.5 ? -0.2 : 0.24;
    } else {
        // As large as how much of what is heard is of each: with its voice alone a song is still a third of it.
        double share = SGSingMashupShare();
        r[_main] = kLeast + kGrows * share;
        r[other] = kLeast + kGrows * (1 - share);
        if (_heldSong >= 0) {
            r[_heldSong ? other : _main] = kHeld;
            r[_heldSong ? _main : other] = kLet;
        }
        // On the diagonal, just touching, the two together in the middle.
        double apart = (r[_main] + r[other]) * 1.03 / M_SQRT2, before = -apart / 2 - (r[other] - r[_main]) * 0.3;
        x[_main] = y[_main] = before;
        x[other] = y[other] = before + apart;
    }
    BOOL jumps = !moving || SGRReduceMotion() || !self.window, moves = NO;
    for (int i = 0; i < 3; i++) {
        double to[3] = {_center.x + x[i] * s, _center.y + y[i] * s, r[i] * s};
        Spring *springs[3] = {&_where[i].x, &_where[i].y, &_where[i].r};
        for (int k = 0; k < 3; k++) {
            moves |= fabs(springs[k]->to - to[k]) > 0.05 || springs[k]->at != springs[k]->to;
            springs[k]->to = to[k];
            if (jumps) springs[k]->at = to[k], springs[k]->speed = 0;
        }
    }
    if (jumps) [self draw];
    if (jumps || _link || !moves) return;
    // repeats: the discs are drawn by hand from their springs; ends when they are at rest, or the deck leaves its window
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)step:(CADisplayLink *)link {
    double seconds = MIN(0.05, MAX(0.001, link.targetTimestamp - link.timestamp));
    BOOL moves = _splits && [self splitOn:seconds];
    for (int i = 0; i < 3; i++) {
        moves = springOn(&_where[i].x, seconds) || moves;
        moves = springOn(&_where[i].y, seconds) || moves;
        moves = springOn(&_where[i].r, seconds) || moves;
    }
    [self draw];
    if (moves) return;
    [_link invalidate];
    _link = nil;
}

- (void)draw {
    CGPoint at[3];
    CGFloat r[3];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (int i = 0; i < 3; i++) {
        at[i] = CGPointMake(_where[i].x.at, _where[i].y.at);
        r[i] = MAX(0, _where[i].r.at);
        SGRStemDisc *disc = i < 2 ? _discs[i] : _third;
        disc.bounds = CGRectMake(0, 0, r[i] * 2, r[i] * 2);
        disc.center = at[i];
        if (i == 2) break;
        // The picture ends a little inside its circle, and its own colors go on from there.
        _wash[i].bounds = CGRectMake(0, 0, r[i] * 3.6, r[i] * 3.6);
        _wash[i].center = _rings[i].center = at[i];
        _rings[i].radius = r[i];
        CGPathRef circle = CGPathCreateWithEllipseInRect(CGRectMake(at[i].x - r[i], at[i].y - r[i], 2 * r[i], 2 * r[i]), NULL);
        _shapes[i].path = _shapes[i].shadowPath = circle;
        CGPathRelease(circle);
    }
    UIBezierPath *neck = neckOf(at[0], r[0], at[1], r[1]);
    _shapes[2].path = neck.CGPath;
    _shapes[2].shadowPath = neck.CGPath;
    [CATransaction commit];

    // The arrows on the one disc, between two, in the middle of the four.
    NSInteger other = 1 - _main;
    CGPoint cross = _center;
    if (!_open && r[0] + r[1] > 1) {
        CGFloat share = r[other] < 1 ? 0 : r[_main] / (r[0] + r[1]), in = MIN(1, r[other] / (_stage * kLeast));
        // By the fader it stands nearer the one that is heard more.
        share = MAX(0.04, MIN(share + 0.42 * SGSingMashupFader(), 0.96));
        cross = CGPointMake(at[_main].x + (at[other].x - at[_main].x) * share * in, at[_main].y + (at[other].y - at[_main].y) * share * in);
    }
    _middle.bounds = CGRectMake(0, 0, kMiddle, kMiddle);
    _middle.center = cross;

    // The first song's name at the right of its disc, the second's at the left of its own.
    CGFloat edge = SGRSideMargin, width = self.bounds.size.width, gap = 16;
    CGFloat height = [_names[0] height], from = at[_main].x + r[_main] + gap, to = at[other].x - r[other] - gap;
    CGRect names[2] = {CGRectMake(from, round(at[_main].y - r[_main] * 0.35 - height / 2), MAX(0, width - edge - from), height),
                       CGRectMake(edge, round(at[other].y + r[other] * 0.35 - height / 2), MAX(0, to - edge), height)};
    // Neither over the other's disc: out of its way, up for the first and down for the second.
    for (int i = 0; i < 2; i++) {
        const NSInteger by = i ? _main : other;
        for (int k = 0; k < 30 && touches(names[i], at[by], r[by] * 1.12 + 6); k++) names[i].origin.y += i ? 4 : -4;
    }
    // Nor over each other; and with hardly any room for one, none of it rather than two letters and dots.
    const CGFloat into = CGRectGetMaxY(names[0]) + 6 - CGRectGetMinY(names[1]);
    if (into > 0 && CGRectGetMaxX(names[1]) > CGRectGetMinX(names[0])) names[0].origin.y -= into / 2, names[1].origin.y += into / 2;
    for (int i = 0; i < 2; i++) {
        _names[i].frame = names[i];
        _names[i].title.alpha = _names[i].artist.alpha = MAX(0, MIN((names[i].size.width - 48) / 24, 1));
    }
    [self layoutSlot];
}

static BOOL touches(CGRect rect, CGPoint center, CGFloat radius) {
    const CGFloat x = MAX(CGRectGetMinX(rect), MIN(center.x, CGRectGetMaxX(rect))), y = MAX(CGRectGetMinY(rect), MIN(center.y, CGRectGetMaxY(rect)));
    return hypot(center.x - x, center.y - y) < radius;
}

// The fader's way: from the middle of the one disc to that of the other, a dot for each step of it.
- (void)layoutSlot {
    if (!_fading) return;
    const NSInteger other = 1 - _main;
    const CGPoint from = CGPointMake(_where[_main].x.at, _where[_main].y.at), to = CGPointMake(_where[other].x.at, _where[other].y.at);
    const CGFloat far = hypot(to.x - from.x, to.y - from.y), length = MAX(far + kMiddle * 0.6, 2 * kMiddle), high = 34;
    _slot.bounds = CGRectMake(0, 0, length, high);
    _slot.center = CGPointMake((from.x + to.x) / 2, (from.y + to.y) / 2);
    _slot.transform = CGAffineTransformMakeRotation(atan2(to.y - from.y, to.x - from.x));
    SGRGlassCapsuleInside(_slot, &kSlotGlassKey, CGSizeMake(length, high), NO);
    _dots.frame = _slot.bounds;
    [_slot bringSubviewToFront:_dots];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [_dots.layer.sublayers enumerateObjectsUsingBlock:^(CALayer *dot, NSUInteger i, BOOL *stop) {
        dot.position = CGPointMake(high / 2 + (length - high) * (CGFloat)i / (kSteps - 1), high / 2);
    }];
    [CATransaction commit];
}

- (void)showSlot:(BOOL)shown {
    if (shown == _fading) return;
    if (shown) {
        _fading = YES;
        [UIView performWithoutAnimation:^{
            [self layoutSlot];
            SGRShowGlass(SGRGlassCapsuleInside(self->_slot, &kSlotGlassKey, self->_slot.bounds.size, NO), NO);
        }];
    }
    _fading = shown;
    UIView *glass = SGRGlassCapsuleInside(_slot, &kSlotGlassKey, _slot.bounds.size, NO);
    SGRAnimate(SGRMotionFade, ^{
        SGRShowGlass(glass, shown);
        self->_dots.alpha = shown ? 1 : 0;
    }, nil);
    [self showControls];
    [self showTitle];
}

- (CGRect)mainFrame {
    // Where it is on its way to: the player opens on it.
    CGFloat r = _where[_main].r.to;
    return r < 1 ? CGRectNull : CGRectMake(_where[_main].x.to - r, _where[_main].y.to - r, 2 * r, 2 * r);
}

- (void)setMainHidden:(BOOL)hidden {
    // The player opens and closes on the one disc.
    if (hidden && _open) {
        [self openParts:NO];
        [self settleParts];
    }
    _away = hidden;
    [self showDiscs:NO];
}

// The discs, unless the parts are there in their place or a stand-in is: what is round them comes and goes slowly, but they do at once, as
// what takes their place is there already.
- (void)showDiscs:(BOOL)animated {
    const CGFloat alpha = _open || _splits || _away ? 0 : 1;
    _drop.alpha = alpha;
    void (^round)(void) = ^{
        for (int i = 0; i < 2; i++) self->_rings[i].alpha = alpha * (i == self->_main || self->_two ? 1 : 0);
    };
    if (animated) SGRAnimate(SGRMotionFade, round, nil);
    else round();
}

// The cover becomes the disc: it starts where that was.
- (void)comeFrom:(CGRect)cover {
    if (CGRectIsNull(cover) || cover.size.width < 1 || _stage < 1) return;
    _where[_main].x.at = CGRectGetMidX(cover);
    _where[_main].y.at = CGRectGetMidY(cover);
    _where[_main].r.at = cover.size.width / 2;
    _where[1 - _main].r.at = _where[2].r.at = 0;
    [self aim:YES];
    [self draw];
}

#pragma mark what it shows

// The sound's news come on main, the covers' too; put off a turn, so nothing here runs inside whoever posts them.
- (void)changed {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf refresh]; });
}

- (void)refresh {
    if (SGSingMashupNow() == SGSingMashupOff || sg_reading) return;
    sg_reading = YES;
    SGRStemSong *playing = songOf(SGPlayerState().track);
    NSString *artOf = nil;
    UIImage *art = SGRNowPlayingArtwork(&artOf, NULL);
    if (art && !playing.cover && [artOf isEqualToString:playing.uri]) playing.cover = art;
    SGSingStemPhase was = _phase;
    _phase = SGSingMashupPhase();
    NSString *base = SGSingMashupBaseTrack();
    NSArray<SPTPlayerTrack *> *queue = coming();
    if (_phase == SGSingStemAlone ? was == SGSingStemOver : _phase != SGSingStemOver) _over = nil;
    // One song is the one that plays, alone or with another's music under its voice.
    BOOL one = _phase == SGSingStemAlone || _phase == SGSingStemOver, before = _two;
    if (!_over && one) _pick = 0;
    if (_over) {
        // Where the queue has it now; one that left it (it plays, or was taken out) takes the mashup with it.
        NSUInteger at = [queue indexOfObjectPassingTest:^BOOL(SPTPlayerTrack *track, NSUInteger i, BOOL *stop) { return [SGURIString(track.URI) isEqualToString:self->_over]; }];
        if (at == NSNotFound) _over = nil, SGSingMashupOver(nil);
        else _pick = at;
    }
    if (_pick >= queue.count) _pick = 0;
    if (one) {
        NSMutableArray<NSString *> *likely = [NSMutableArray array];
        for (NSUInteger i = _pick; i < MIN(queue.count, _pick + 2); i++) [likely addObject:SGURIString(queue[i].URI)];
        SGSingMashupClips(likely);
    }
    _two = [self wantsTwo:SGSingMashupBar()];
    // Spotify is at the next song already as this one goes on to the mark (Sing.h): what is heard is what is shown.
    SGRStemSong *first = one ? playing : (base ? sg_songs[base] : nil) ?: _discs[_main].song ?: playing;
    // On the way over it is the song that goes to, wherever in the queue that is.
    NSString *going = SGSingMashupGoingTo();
    SGRStemSong *coming1 = (going ? sg_songs[going] : nil) ?: songOf(queue.firstObject), *next = !one ? (base && [playing.uri isEqualToString:base] ? coming1 : playing) : _over ? songOf(queue.count ? queue[_pick] : nil) : (_phase == SGSingStemOver && base ? sg_songs[base] : nil) ?: coming1;
    SGRStemSong *after = !one ? coming1 : _over && queue.count > 1 ? songOf(queue[(_pick + 1) % queue.count]) : nil;

    if (_discs[_main].song != first && _discs[_main].song) {
        // Skipped to, forward or back, it starts as one disc, not as the parts of the last one.
        if (was == SGSingStemAlone && _phase == SGSingStemAlone) [self openParts:NO], [self force:ForceNone];
        // Another song is the first now: its disc takes over, from where it is as the second, or grown from nothing.
        NSInteger other = 1 - _main;
        if (_discs[other].song != first) {
            _discs[other].song = first;
            _where[other].r.at = 0;
            _where[other].x.at = _center.x + 0.24 * _stage;
            _where[other].y.at = _center.y + 0.24 * _stage;
        }
        _main = other;
    } else {
        _discs[_main].song = first;
    }
    NSInteger other = 1 - _main;
    if (_two && _discs[other].song != next) {
        _discs[other].song = next;
        if (!before) {
            _where[other].r.at = 0;
            _where[other].x.at = _center.x + 0.24 * _stage;
            _where[other].y.at = _center.y + 0.24 * _stage;
        }
    }
    if (_two) _third.song = after;
    if (_heldSong >= 0 && !_two) _heldSong = -1;
    if (_fading && !SGSingMashupFades()) [self showSlot:NO];
    for (int i = 0; i < 2; i++) {
        SGRStemDisc *disc = _discs[i];
        disc.song = disc.song;   // its picture may be made by now
        if (_wash[i].image != disc.song.haze) _wash[i].image = disc.song.haze;
        _rings[i].rays = disc.song.rays;
        _rings[i].color = disc.song.tint;
        disc.accessibilityLabel = disc.song.title;
        disc.isAccessibilityElement = i == _main || _two;
        disc.accessibilityHint = _two ? SGL(@"Hold to hear only this song") : nil;
    }
    _third.song = _third.song;
    _third.userInteractionEnabled = _over != nil;
    // The second over the first.
    if ([_drop.subviews indexOfObject:_discs[_main]] > [_drop.subviews indexOfObject:_discs[other]]) [_drop bringSubviewToFront:_discs[other]];

    [self showTitle];
    if (_two) [_names[0] showSong:first];   // on their way out they stay what they were
    if (_two) [_names[1] showSong:next];
    // The way the bar shows is to the song under this one's voice, or else to the queue's next.
    SGRStemSong *due = one ? (_over ? next : coming1) : next;
    _bar.nextCover = due.cover;
    _bar.nextName = due.title;
    [_parts enumerateObjectsUsingBlock:^(SGRStemPart *view, NSUInteger i, BOOL *stop) {
        // On the way over each part's cover goes as the part does: the drums, the bass, the melody, and the voice last.
        [view showSong:SGSingMashupIsNext((SGSingMixPart)i) ? next : first in:self->_splits ? 0.35 : i == SGSingMixMelody ? 1.6 : 0.5];
        view.accessibilityValue = view.disc.song.title;
        view.ring.color = view.disc.song.tint, view.ring.rays = view.disc.song.rays;
    }];
    // The field behind is of the song that is heard, which Spotify's own news run ahead of.
    if (first.cover) SGRPlayerFieldHoldArtwork(first.cover, first.uri);
    _middle.accessibilityLabel = _phase == SGSingStemMixed ? SGL(@"Another mix") : SGL(@"Mix with the next song");
    [self showControls];
    [self showRims];
    [self lookOn:YES];
    [self aim:YES];
    sg_reading = NO;
}

// The song that plays; and while a finger is on the fader, the one it is nearer to.
- (void)showTitle {
    SGRStemSong *told = _discs[_fading && SGSingMashupFader() > 0 ? 1 - _main : _main].song;
    NSString *title = told.title ?: @"", *artist = told.artist ?: @"";
    if ([_title.text isEqualToString:title] && [_artist.text isEqualToString:artist]) return;
    if (!_fading) {
        _title.text = title, _artist.text = artist;
        return;
    }
    for (UILabel *label in @[_title, _artist]) {
        [UIView transitionWithView:label duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:^{
            label.text = label == self->_title ? title : artist;
        } completion:nil];
    }
}

- (void)showControls {
    BOOL bare = _bare, two = _two, open = _open, fading = _fading;
    [self showDiscs:YES];
    SGRAnimate(SGRMotionFade, ^{
        for (UILabel *caption in self->_captions) caption.alpha = bare ? 0 : 1;
        for (UIView *view in @[self->_fold, self->_type, self->_add, self->_share, self->_queue, self->_bar, self->_previous, self->_play, self->_next, self->_more]) view.alpha = bare ? 0 : 1;
        if (bare) self->_middle.alpha = 0;
        self->_title.alpha = self->_artist.alpha = two && !fading && (!open || !self->_over) ? 0 : 1;   // in between two songs it is neither's
        self->_names[0].alpha = self->_names[1].alpha = two && !open && !fading ? 1 : 0;
        self->_third.alpha = two && !open && !bare && self->_phase == SGSingStemOver && self->_over ? 1 : 0;
    }, nil);
}

- (void)setBare:(BOOL)bare {
    if (bare == _bare) return;
    _bare = bare;
    [self showControls];
}

- (void)showPlay:(SPTPlayerState *)state {
    // A tap is answered at once, and Spotify's word taken again a moment later.
    if (CFAbsoluteTimeGetCurrent() - _tappedPlay < 0.8) return;
    BOOL paused = state.isPaused || !state.isPlaying;
    [_play.glyph setSymbol:paused ? @"play.fill" : @"pause.fill" animated:YES];
    _play.accessibilityLabel = paused ? SGL(@"Play") : SGL(@"Pause");
}

static UIControl *addControl(void) {
    UIView *view = SGRFindByIdentifier(SGRPlayerSpotifyView(), @"Components.UI.AddToButton", &kAddKey);
    return [view isKindOfClass:UIControl.class] ? (UIControl *)view : nil;
}

// As Spotify's own button shows it, which says nothing as it changes. That is of the song Spotify is at, which on the way over is the next one
// already: until that is the one shown here, this one's is what it was, and is not to be changed.
- (void)showAdd {
    UIControl *add = addControl();
    NSString *at = SGURIString(SGPlayerState().track.URI), *shown = _discs[_main].song.uri;
    const BOOL same = add && at && (!shown || [at isEqualToString:shown]);
    if (add && at) {
        if (_saved.count > 60) [_saved removeAllObjects];
        _saved[at] = @(add.selected);
    }
    BOOL saved = same ? add.selected : shown && _saved[shown].boolValue, plain = SGRPlainCheckOn();
    NSString *caption = saved ? SGL(@"Saved") : SGL(@"Save");
    if (![_captions[2].text isEqualToString:caption]) _captions[2].text = caption;
    NSString *symbol = saved ? (plain ? @"checkmark" : @"checkmark.circle.fill") : plain ? @"plus" : @"plus.circle";
    if (![_add.glyph.symbol isEqualToString:symbol]) [_add.glyph setSymbol:symbol animated:YES];
    UIColor *tint = saved ? SGRPlayerLitColor() : SGRPrimary();
    if (![_add.glyph.tintColor isEqual:tint]) _add.glyph.tintColor = tint;
    if (add.accessibilityLabel.length && ![add.accessibilityLabel isEqualToString:_add.accessibilityLabel]) _add.accessibilityLabel = add.accessibilityLabel;
    if (_add.userInteractionEnabled != same) _add.userInteractionEnabled = same, _add.glyph.alpha = same ? 1 : 0.45;
}

- (void)showRims {
    if (!_open) return;
    UIColor *lit = SGRPlayerLitColor();
    BOOL mixed = _phase != SGSingStemAlone;
    for (NSInteger i = 0; i < kSGSingMixParts; i++) {
        SGSingMixPart part = (SGSingMixPart)i;
        BOOL on = (mixed && !SGSingMashupGone(part)) || SGSingMashupPartOn(part);
        if (mixed && SGSingMashupGone(part)) on = NO;   // it left its place empty
        [_parts[i] setRim:mixed && (_phase == SGSingStemMixed ? SGSingMashupFromBase(part) : SGSingMashupIsNext(part)) ? UIColor.whiteColor : lit
                     half:mixed && SGSingMashupLies(part) ? UIColor.whiteColor : nil settled:on && SGSingMashupSettled(part)];
        _parts[i].volume = SGSingMashupVolume(part);
        CGFloat alpha = !SGSingMashupHasPart(part) || !on || (_soloed && !(_soloed >> i & 1)) ? kDim : 1;
        if (!_splits && fabs(_parts[i].alpha - alpha) > 0.01) _parts[i].alpha = alpha;
    }
}

- (void)toggleParts {
    [_feedback selectionChanged];
    [self openParts:!_open];
}

// The disc comes apart: each part starts as the disc itself, over it and with its cover, and flies to its place, its cover going over into
// that of the song it is of; and the four run together into it again.
- (void)openParts:(BOOL)open {
    if (open == _open) return;
    _open = open;
    if (!open) [self soloNone];
    _fold.glyph.tintColor = open ? SGRPlayerLitColor() : SGRPrimary();
    const BOOL fresh = open && !_splits;
    if (fresh) {
        for (SGRStemPart *part in _parts) {
            // By how it was left the last time: seen from the next frame on as the disc it comes out of.
            part.disc.song = _discs[SGSingMashupIsNext((SGSingMixPart)[_parts indexOfObject:part]) && _two ? 1 - _main : _main].song;
            part.ring.color = part.disc.song.tint, part.ring.rays = part.disc.song.rays;
            [part setTold:NO animated:NO];
            part.alpha = 1;
        }
    }
    for (NSInteger i = 0; i < kSGSingMixParts; i++) {
        if (fresh) _split[i] = (Spring){0};
        _split[i].to = open ? 1 : 0;
        _waits[i] = kAfterEach * (open ? i : kSGSingMixParts - 1 - i);
        _parts[i].hidden = NO;
        if (!open) [_parts[i] setTold:NO animated:YES];   // the names first
    }
    _splits = YES;
    if (SGRReduceMotion() || !self.window || _stage < 1) {
        [self settleParts];
        [self showControls];
        return;
    }
    [self drawSplit];
    [self showControls];
    [self showRims];
    if (_link) return;
    // repeats: the parts are drawn by hand from their springs, as the discs are; ends when they are at rest, or the deck leaves its window
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

// On their way for so many seconds; whether they still move.
- (BOOL)splitOn:(double)seconds {
    BOOL moves = NO;
    for (NSInteger i = 0; i < kSGSingMixParts; i++) {
        double left = seconds;
        if (_waits[i] > 0) {
            const double waits = MIN(_waits[i], left);
            _waits[i] -= waits, left -= waits;
            moves = YES;
            if (left <= 0) continue;
        }
        // In hundredths of a point, for the spring to come to rest as one of points does.
        Spring scaled = {_split[i].at * 200, _split[i].speed * 200, _split[i].to * 200};
        moves = springOn(&scaled, left) || moves;
        _split[i].at = scaled.at / 200, _split[i].speed = scaled.speed / 200;
    }
    if (moves) [self drawSplit];
    else [self settleParts];
    return moves;
}

// Where they were going to, at once.
- (void)settleParts {
    _splits = NO;
    _goo[0].hidden = _goo[1].hidden = YES;
    for (NSInteger i = 0; i < kSGSingMixParts; i++) {
        _split[i] = (Spring){_open ? 1 : 0, 0, _open ? 1 : 0};
        _waits[i] = 0;
        SGRStemPart *part = _parts[i];
        part.transform = CGAffineTransformIdentity;
        part.center = _homes[i];
        part.hidden = !_open;
        part.ring.alpha = 0.3 + 0.7 * part.volume;
        [part setTold:_open animated:_open];
    }
    [self showDiscs:!_open];
    [self showRims];
}

- (void)drawSplit {
    const NSInteger other = 1 - _main;
    const CGFloat side = MAX(1, _parts[0].bounds.size.width);
    CGMutablePathRef held[2] = {CGPathCreateMutable(), CGPathCreateMutable()};
    double most = 0;
    for (NSInteger i = 0; i < kSGSingMixParts; i++) most = MAX(most, _split[i].at);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSInteger i = 0; i < kSGSingMixParts; i++) {
        SGRStemPart *part = _parts[i];
        const double t = _split[i].at;
        const NSInteger from = _two && part.disc.song == _discs[other].song ? other : _main;
        const CGPoint out = CGPointMake(_where[from].x.at, _where[from].y.at);
        const CGFloat radius = MAX(2, _where[from].r.at), scale = MAX(0.05, (2 * radius / side) * (1 - t) + t);
        const CGPoint at = CGPointMake(out.x + (_homes[i].x - out.x) * t, out.y + (_homes[i].y - out.y) * t);
        part.center = at;
        part.transform = CGAffineTransformMakeScale(scale, scale);
        // Four rings in one place would be a tangle: each has its own once it is by itself.
        part.ring.alpha = MAX(0, MIN((t - 0.4) / 0.4, 1)) * (0.3 + 0.7 * part.volume);
        if (_open && t > kNamed && !part.told) [part setTold:YES animated:YES];
        // What it leaves behind shrinks as it goes, and holds on to it for a while.
        const CGFloat left = radius * MAX(0, 1 - 1.5 * t);
        UIBezierPath *neck = left > 3 ? neckOf(out, left, at, side / 2 * scale) : nil;
        // Twice, for what runs the other way round than the circle not to cut a gap out of it.
        for (int k = 0; neck && k < 2; k++) CGPathAddPath(held[from], NULL, neck.CGPath);
        if (left > 1) CGPathAddEllipseInRect(held[from], NULL, CGRectMake(out.x - left, out.y - left, 2 * left, 2 * left));
    }
    for (int i = 0; i < 2; i++) {
        _goo[i].path = held[i];
        _goo[i].fillColor = (_discs[i].song.tint ?: SGRSolidGlassFill()).CGColor;
        _goo[i].hidden = most > 0.95;
    }
    [CATransaction commit];
    CGPathRelease(held[0]);
    CGPathRelease(held[1]);
}

#pragma mark what it does

static id<SPTPlayer> player(void) {
    id player = SGKaraokePlayer();
    return [player respondsToSelector:@selector(pause:)] ? player : nil;
}

- (void)togglePlay {
    BOOL paused = SGPlayerState().isPaused;
    if (paused) [player() resume:nil];
    else [player() pause:nil];
    _tappedPlay = CFAbsoluteTimeGetCurrent();
    [_play.glyph setSymbol:paused ? @"pause.fill" : @"play.fill" animated:YES];
    [_feedback selectionChanged];
}

// A tap goes there at once. With both songs there, on is to the one that came in, at its next bar; on the way to it Spotify is at
// that song already, and it begins.
- (void)skip:(int)by {
    [_feedback selectionChanged];
    [self force:ForceNone];
    [self openParts:NO];
    // With a mashup up, on is to its song.
    NSString *to = by > 0 ? _over : nil;
    if (_over) _over = nil, SGSingMashupOver(nil);
    if (by > 0 && _phase == SGSingStemMixed) SGSingMashupFinish();
    else if (by > 0 && _phase == SGSingStemCrossing) SGKaraokeSeek(0);
    else if (by > 0) SGSingMashupGoTo(to, SGSingLeaveNow);
    else [player() skipToPreviousTrackWithOptions:nil];
}

- (void)nextHeld:(UILongPressGestureRecognizer *)hold {
    if (hold.state == UIGestureRecognizerStateBegan) {
        if (![self stays] || !_bar.nextName || _force != ForceNone) return;
        [self ringOn:_next as:SGSingLeaveSkip];
        [self force:ForceFills];
        NSUInteger holds = ++_holds;
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kFills * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SGRStemDeck *deck = weakSelf;
            if (deck && deck->_force == ForceFills && deck->_holds == holds) [deck force:ForceWaits];
        });
    } else if (hold.state != UIGestureRecognizerStateChanged && _force == ForceFills) {
        [self force:ForceNone];   // let go too soon
    }
}

// Round next or the button on the disc, whichever asked.
- (void)ringOn:(UIView *)button as:(SGSingLeave)how {
    _forcedAs = how;
    CGFloat side = button.bounds.size.width;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (_ring.superlayer != button.layer) [button.layer addSublayer:_ring];
    _ring.path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(side / 2, side / 2) radius:side / 2 - 2 startAngle:-M_PI_2 endAngle:1.5 * M_PI clockwise:YES].CGPath;
    [CATransaction commit];
}

// One song that goes on by itself, alone or with another's music under its voice by hand.
- (BOOL)stays {
    return _phase == SGSingStemAlone || (_phase == SGSingStemOver && SGSingMashupByHand());
}

- (void)force:(Force)force {
    if (force == _force) return;
    if (force == ForceWaits && ![self stays]) force = ForceNone;
    if ((force == ForceWaits) != (_force == ForceWaits)) SGSingMashupHurry(force == ForceWaits);
    _force = force;
    _forcedAt = CFAbsoluteTimeGetCurrent();
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (force != ForceSent) [_ring removeAllAnimations];
    _ring.opacity = force == ForceNone ? 0 : 1;
    _ring.strokeEnd = force == ForceWaits ? MAX(0.04, SGSingMashupNear()) : 1;
    [CATransaction commit];
    if (force == ForceFills) {
        CABasicAnimation *fills = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        fills.fromValue = @0;
        fills.duration = kFills;
        [_ring addAnimation:fills forKey:@"fills"];
    } else if (force == ForceWaits) {
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        CABasicAnimation *waits = [CABasicAnimation animationWithKeyPath:@"opacity"];
        waits.toValue = @0.3;
        waits.duration = 0.5;
        waits.autoreverses = YES;
        waits.repeatCount = HUGE_VALF;
        if (!SGRReduceMotion()) [_ring addAnimation:waits forKey:@"waits"];
        [self pushOn];
    }
}

// Asked by the look ten times a second while a way over is wanted: it goes out once it can, and the ring goes as the next song is in.
- (void)pushOn {
    double since = CFAbsoluteTimeGetCurrent() - _forcedAt;
    // The mix begins by itself, on the bar after the next song's music is in hand (SGSingMashupHurry), and the ring is how near that is.
    // A song with none anywhere is gone over to as this one's own sound ahead allows.
    double near = _force == ForceWaits ? SGSingMashupOverNear(_over ?: SGURIString(coming().firstObject.URI)) : 0;
    if (_force == ForceWaits) _ring.strokeEnd = MAX(0.04, near < 0 ? SGSingMashupNear() : near);
    if (_force == ForceWaits && [self stays] && near < 0 && SGSingMashupCanCross()) {
        [self force:ForceSent];
        SGSingMashupGoTo(_over, _forcedAs);
    } else if (_force == ForceWaits && [self stays] && since > kForceMost) {
        // Asked for, it goes there: with this one's own sound for the way, or as a tap does.
        SGLog(@"stems: next was held for %.0f s with no music of the next song to go over with (%.0f%% of it)", since, near * 100);
        [self force:ForceSent];
        SGSingMashupGoTo(_over, SGSingMashupCanCross() ? _forcedAs : SGSingLeaveNow);
    } else if (_force == ForceSent ? since > 1.5 && _phase != SGSingStemCrossing : ![self stays]) {
        [self force:ForceNone];
    }
}

- (void)save {
    UIControl *add = addControl();
    if (add) SGRActivate(add);
}

- (void)mix {
    if (_phase == SGSingStemMixed) {
        [_feedback selectionChanged];
        SGSingMashupShuffle();
        [self refresh];
        return;
    }
    if (_phase == SGSingStemCrossing) return;
    if (_over || _phase == SGSingStemOver) {
        // The one that plays whole again.
        [_feedback selectionChanged];
        _over = nil;
        SGSingMashupOver(nil);
        [self refresh];
        return;
    }
    NSArray<SPTPlayerTrack *> *queue = coming();
    if (!queue.count) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    if (!SGRReduceMotion()) {
        // Once round, as an answer.
        CABasicAnimation *turn = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        turn.byValue = @(M_PI);
        turn.duration = 0.45;
        turn.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [_middle.glyph.layer addAnimation:turn forKey:@"turn"];
    }
    [self force:ForceNone];
    [self overWith:0];
}

// The mashup with another of the songs to come; the one heard goes on until that one's music is ready.
- (void)overWith:(NSInteger)pick {
    NSArray<SPTPlayerTrack *> *queue = coming();
    if (!queue.count) return;
    NSInteger count = (NSInteger)queue.count;
    _pick = (NSUInteger)(((pick % count) + count) % count);
    _over = SGURIString(queue[_pick].URI);
    [self refresh];   // which says whose clips are wanted
    SGSingMashupOver(_over);
    [self showLoad];
}

#pragma mark the fader

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    return recognizer != _fades || SGSingMashupFades();
}

// The player's own pans wait to hear whether this one begins.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return recognizer == _fades && [other isKindOfClass:UIPanGestureRecognizer.class];
}

- (void)faded:(UIPanGestureRecognizer *)pan {
    const NSInteger other = 1 - _main;
    if (pan.state == UIGestureRecognizerStateBegan) {
        _fadedFrom = SGSingMashupFader();
        _faded++;
        if (!_open) [self showSlot:YES];
    }
    if (pan.state != UIGestureRecognizerStateBegan && pan.state != UIGestureRecognizerStateChanged) {
        const NSUInteger faded = _faded;
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SGRStemDeck *deck = weakSelf;
            if (deck && deck->_faded == faded) [deck showSlot:NO];
        });
        return;
    }
    // Along the line from the one disc to the other.
    const double x = _where[other].x.to - _where[_main].x.to, y = _where[other].y.to - _where[_main].y.to, far = fmax(1, hypot(x, y));
    const CGPoint by = [pan translationInView:self];
    double place = fmax(-1, fmin(_fadedFrom + (by.x * x + by.y * y) / far / (0.6 * far), 1));
    if (fabs(place) < 0.08) place = 0;
    const double was = SGSingMashupFader();
    if (place == was) return;
    // A tick at each of its dots.
    const double steps = (kSteps - 1) / 2.0;
    if (lround(place * steps) != lround(was * steps)) [_feedback selectionChanged];
    SGSingMashupSetFader(place);
    [self showTitle];
    [self aim:YES];
    [self draw];
}

- (void)nextPick {
    if (!_over) return;
    [_feedback selectionChanged];
    [self overWith:(NSInteger)_pick + 1];
}

- (void)swiped:(UISwipeGestureRecognizer *)swipe {
    if (!_over) return;
    [_feedback selectionChanged];
    [self overWith:(NSInteger)_pick + (swipe.direction == UISwipeGestureRecognizerDirectionLeft ? 1 : -1)];
}

- (void)showLoad {
    BOOL loads = _over && !(_phase == SGSingStemOver && [SGSingMashupBaseTrack() isEqualToString:_over]);
    double near = loads ? SGSingMashupOverNear(_over) : 0;
    if (near < 0) {
        // No clip of that one anywhere: back to the song as it is.
        SGLog(@"stems: the song chosen has no clip for a mashup");
        [_feedback selectionChanged];
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
        _over = nil;
        SGSingMashupOver(nil);
        [self changed];
        loads = NO;
    }
    if (loads) SGSingMashupOver(_over);   // a seek meanwhile forgot it
    if (!loads && _load.opacity == 0) return;
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.2];
    _load.opacity = loads ? 1 : 0;
    if (loads) _load.strokeEnd = MAX(0.05, near);
    [CATransaction commit];
}

- (void)hearSong:(NSInteger)which {
    if (which == _heldSong) return;
    _heldSong = which;
    SGSingMashupHearSong(_phase == SGSingStemOver && which >= 0 ? 1 - which : which);
    if (self.window) [self aim:YES];
}

- (void)discHeld:(UILongPressGestureRecognizer *)hold {
    BOOL down = hold.state == UIGestureRecognizerStateBegan || hold.state == UIGestureRecognizerStateChanged;
    BOOL both = _phase == SGSingStemMixed || _phase == SGSingStemOver;
    if (hold.state == UIGestureRecognizerStateBegan && both) [_feedback selectionChanged];
    if (!both) down = NO;
    [self hearSong:down ? (hold.view == _discs[_main] ? 0 : 1) : -1];
}

- (void)turn:(SGSingMixPart)part {
    if (_soloed) return;   // a finger that came and went too soon beside one that holds: not a part turned off
    if (!SGSingMashupHasPart(part) && SGSingMashupPartOn(part)) {
        // Chosen but not told apart yet: their model loads after the vocals', for a while after each install. Which is where, is said.
        NSString *where = SGSingMixBeta() ? SGSingWhereText() : nil;
        if (where) SGShowNotice(SGTopController(), SGL(@"Runs on"), where);
        else [self offerParts];
        return;
    }
    // On its way over by itself, a part goes at its own bar.
    if (_phase == SGSingStemCrossing || (_phase == SGSingStemOver && SGSingMashupFromBase(part) != SGSingMashupIsNext(part))) return;
    [_feedback selectionChanged];
    if (_phase == SGSingStemAlone) SGSingMashupSetPartOn(part, !SGSingMashupPartOn(part));
    else SGSingMashupSetFromBase(part, !SGSingMashupFromBase(part));
    [self refresh];
}

- (void)turn:(SGSingMixPart)part to:(float)volume {
    SGSingMashupSetVolume(part, volume);
}

// Only the parts with a finger on them are heard, however many, and all again as the last one lifts.
- (void)solo:(SGSingMixPart)part down:(BOOL)down {
    unsigned parts = down ? _soloed | 1u << part : _soloed & ~(1u << part);
    if (parts == _soloed || (down && !SGSingMashupHasPart(part))) return;
    _soloed = parts;
    if (down) [_feedback selectionChanged];
    SGSingMashupSolo(parts);
    [self showRims];
}

- (void)soloNone {
    if (!_soloed) return;
    _soloed = 0;
    SGSingMashupSolo(0);
    [self showRims];
}

// The voice model alone tells no drums from the bass: the four parts are Feature Beta's, whose card has its download.
- (void)offerParts {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:SGL(@"Feature Beta")
        message:SGL(@"Drums and bass on their own need Feature Beta. It is turned on in the mix, and the stem mode starts over.") preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:SGL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:SGL(@"Turn on") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIView *under = weakSelf.superview;
        SGRPlayerStemsTurn(NO);
        SGSingMixSetBeta(YES);
        if (under) SGRPlayerMixPresent(under);
    }]];
    SGPresentDark(alert);
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}


@end

#pragma mark - in the player

static SGRStemDeck *deckIn(UIView *host) {
    return host ? objc_getAssociatedObject(host, &kDeckKey) : nil;
}

static BOOL shown(void) {
    return SGSingMashupNow() != SGSingMashupOff && !SGRPlayerLyricsOpen() && !SGRPlayerSkinShowing();
}

// The list of covers under the discs, gone while they are there. One that was hidden comes back whatever the list is by then.
static __weak UIView *sg_hidden;

static void hideCovers(BOOL hide) {
    UIView *list = hide ? SGRPlayerCoverList() : nil;
    if (sg_hidden && sg_hidden != list) sg_hidden.alpha = 1;
    if (hide && !list) return;
    sg_hidden = list;
    if (list && list.alpha != 0) list.alpha = 0;
}

// The light behind, over the colors that drift there; under the header, which it leaves as it is.
static SGRStemField *sg_light;

static void light(BOOL on) {
    if (!on) {
        [sg_light removeFromSuperview];
        return;
    }
    if (!sg_light) sg_light = [[SGRStemField alloc] initWithFrame:CGRectZero];
    if (sg_light.superview != sg_host) [sg_host insertSubview:sg_light atIndex:0];
    CGRect all = CGRectInset(sg_host.bounds, 0, -200);
    if (!CGRectEqualToRect(sg_light.frame, all)) sg_light.frame = all;
}

NSString *SGRPlayerStemsNext(void) {
    return SGSingMashupGoingTo() ?: SGSingMashupBaseTrack() ?: SGURIString(coming().firstObject.URI);
}

void SGRPlayerStemsLayout(UIView *host) {
    if (host) sg_host = host;
    if (!sg_host) return;
    SGRStemDeck *deck = deckIn(sg_host);
    if (!shown()) {
        if (deck.superview) {
            hideCovers(NO);
            [deck removeFromSuperview];
            light(NO);
            SGRPlayerStemsFade(NO);
        }
        if (SGSingMashupNow() == SGSingMashupOff) SGRPlayerFieldHoldArtwork(nil, nil);
        return;
    }
    if (sg_host.bounds.size.height < 480) return;
    if (!deck) {
        deck = [[SGRStemDeck alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(sg_host, &kDeckKey, deck, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL enters = deck.superview != sg_host;
    CGRect cover = enters ? SGRPlayerCoverFrameIn(sg_host) : CGRectNull, header = SGRPlayerStemsFade(YES);
    if (CGRectIsNull(header)) header = CGRectMake(0, sg_host.safeAreaInsets.top, sg_host.bounds.size.width, 48);
    if (!CGRectEqualToRect(deck.header, header)) {
        deck.header = header;
        deck.top = CGRectGetMaxY(header);
        [deck setNeedsLayout];
    }
    CGRect frame = sg_host.bounds;
    if (enters) {
        [UIView performWithoutAnimation:^{
            deck.frame = frame;
            [sg_host addSubview:deck];
            [deck layoutIfNeeded];
        }];
        if (!SGRPlayerIsTransitioning()) [deck comeFrom:cover];
    } else {
        if (!CGRectEqualToRect(deck.frame, frame)) deck.frame = frame;
        // Spotify adds its own later, a video's chip among them; the clean screen's shield stays over all.
        if (!SGRPlayerClean() && sg_host.subviews.lastObject != deck) [sg_host bringSubviewToFront:deck];
    }
    hideCovers(YES);
    light(YES);
    if (deck.field != sg_light) deck.field = sg_light, [deck setNeedsLayout];
    [deck setBare:SGRPlayerClean()];
}

void SGRPlayerStemsRefresh(void) {
    SGRStemDeck *deck = deckIn(sg_host);
    if (deck.window) [deck refresh];
}

CGRect SGRPlayerStemsDiscIn(UIView *view) {
    SGRStemDeck *deck = deckIn(sg_host);
    CGRect disc = shown() && deck.superview ? [deck mainFrame] : CGRectNull;
    return CGRectIsNull(disc) ? disc : [view convertRect:disc fromView:deck];
}

void SGRPlayerStemsSetDiscHidden(BOOL hidden) {
    [deckIn(sg_host) setMainHidden:hidden];
}

void SGRPlayerStemsToggleParts(void) {
    SGRStemDeck *deck = deckIn(sg_host);
    if (deck.window) [deck toggleParts];
}

void SGRPlayerStemsTurn(BOOL on) {
    if (on == (SGSingMashupNow() != SGSingMashupOff)) return;
    SGSingMashupTurn(on);
    if (!on) SGSingMixSetBeta(NO);
    // The background is the cover's colors, drifting, while the discs are there, and the one chosen before and after.
    SGRPlayerMotionFollowBackground();
    SGRPlayerVisualiserUpdate();
    SGRPlayerFieldApplyBackground();
    SGRPlayerLandscapeBackgroundChanged();
    SGRPlayerLyricLineUpdate();
    SGRPlayerStemsLayout(nil);
    [sg_host setNeedsLayout];   // the slider in the title row comes and goes with it
}
