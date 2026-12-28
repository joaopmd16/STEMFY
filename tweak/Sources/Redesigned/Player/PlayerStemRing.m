// What the stem mode's discs have round them (PlayerStems.m), and the field behind them.
//
//     The edge     the cover drawn out of its edge along every radius, as a zoom does: two pictures of that (PlayerStems.m makes them), a
//                  short one that is always there and a long one that comes with the sound, each a little larger the louder it is. They lie
//                  over the disc, which has no line where it ends
//     The field    dark, in the cover's color, and each part lights its own side of it: what it plays runs outward from it to the screen's
//                  edge, so a kick is a wave that goes down and a held note a light that stays. In the colors of the song the part is of
//
// The edge is pictures the render server lays together, which are only moved; the field a small picture drawn as often as the screen is. Their
// owner tells them each frame, and only while the song plays. Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "PlayerMix.h"
#import "Shared/Sing/SGSingMix.h"
#import "SGRSpectrum.h"

// The halo: nothing over the disc, whose edge is at two thirds of it, and from there out a light that is soon gone.
static UIImage *haloImage(void) {
    static UIImage *halo;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const CGFloat side = 240;
        UIImage *drawn = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)] imageWithActions:^(UIGraphicsImageRendererContext *context) {
            NSArray *colors = @[(id)[UIColor colorWithWhite:1 alpha:0].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.42].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.32].CGColor,
                                (id)[UIColor colorWithWhite:1 alpha:0.09].CGColor, (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
            const CGFloat at[] = {0.58, 0.67, 0.72, 0.86, 1};
            CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
            CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, at);
            CGContextDrawRadialGradient(context.CGContext, gradient, CGPointMake(side / 2, side / 2), 0, CGPointMake(side / 2, side / 2), side / 2, 0);
            CGGradientRelease(gradient);
            CGColorSpaceRelease(space);
        }];
        halo = [drawn imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    });
    return halo;
}

@implementation SGRStemRing {
    UIImageView *_halo, *_edges[2];
    float _aims, _loud;
    double _drifts;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    _halo = [[UIImageView alloc] initWithImage:haloImage()];
    _halo.center = CGPointZero;   // the view has no size: all of it lies about its own center
    [self addSubview:_halo];
    for (int i = 0; i < 2; i++) {
        _edges[i] = [UIImageView new];
        _edges[i].center = CGPointZero;
        // The long one lies under the short one.
        [self insertSubview:_edges[i] aboveSubview:_halo];
    }
    self.color = nil;
    [self draw];
    return self;
}

- (void)setColor:(UIColor *)color {
    color = color ?: [UIColor colorWithWhite:0.7 alpha:1];
    if ([color isEqual:_color]) return;
    _color = color;
    _halo.tintColor = color;
}

- (void)setRays:(NSArray<UIImage *> *)rays {
    if (rays == _rays) return;
    _rays = rays;
    for (NSUInteger i = 0; i < 2; i++) _edges[i].image = i < rays.count ? rays[i] : nil;
}

- (void)setRadius:(CGFloat)radius {
    if (fabs(radius - _radius) < 0.05) return;
    _radius = radius;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _halo.bounds = CGRectMake(0, 0, radius * 3, radius * 3);
    for (int i = 0; i < 2; i++) _edges[i].bounds = CGRectMake(0, 0, radius * 2 * SGRStemReach, radius * 2 * SGRStemReach);
    [CATransaction commit];
}

- (void)draw {
    // The long ones never all at once: they come and go a little by themselves as well.
    const float breathes = 0.8f + 0.2f * sinf((float)_drifts * 2.3f);
    _halo.alpha = 0.16 + 0.34 * _loud;
    _edges[0].alpha = 0.8 + 0.2 * _loud;
    _edges[1].alpha = fminf(1, 0.12f + 1.15f * _loud * breathes);
    const CGFloat near = 1 + 0.03 * _loud, far = 0.98 + 0.11 * _loud;
    _edges[0].transform = CGAffineTransformMakeScale(near, near);
    _edges[1].transform = CGAffineTransformMakeScale(far, far);
}

- (float)showLoud:(float)loud seconds:(double)seconds {
    // Up with the sound, and down at leisure; in two steps, as the sound is told of some forty times a second and the screen drawn three times as often.
    _aims += (loud - _aims) * (1 - expf(-(float)seconds / (loud > _aims ? 0.016f : 0.28f)));
    _loud += (_aims - _loud) * (1 - expf(-(float)seconds / 0.022f));
    _drifts += fmin(seconds, 0.1);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self draw];
    [CATransaction commit];
    return _loud;
}

@end

float SGRStemBands(float bands[]) {
    static uint64_t last;
    static CFTimeInterval came;
    float levels[SGRSpectrumBands], most = 0;
    const uint64_t analysis = SGRSpectrumRead(levels);
    const CFTimeInterval now = CACurrentMediaTime();
    if (analysis != last) last = analysis, came = now;
    if (now - came > 0.4) return -1;   // the sound does not get here
    for (int i = 0; i < SGRSpectrumBands; i++) {
        // A song's top is some 25 dB under its low end, and to be seen as well as that.
        const float level = levels[i] + 25.0f * (float)i / (SGRSpectrumBands - 1);
        bands[i] = fmaxf(0, fminf((level + 46) / 38, 1));
        most = fmaxf(most, bands[i]);
    }
    return most;
}

#pragma mark - the field

// It is worked out small and laid out large by the render server, which makes it soft. For each of its points it is known ahead which
// parts' light falls there, how much of it, and how long that takes from the part to there.
enum { kWide = 80, kMostTall = 220, kPast = 128 };
static const double kPastRate = 100;                     // the moments kept in a second; a picture is drawn from between two of them
static const float kCrosses = 1.25f;                     // of the screen's width, how far the light gets in a second
static const float kRests = 0.13f;                       // how much of it there is with nothing heard

typedef struct { float weight[2]; uint8_t part[2], late; } Spot;
typedef struct { float r, g, b; } Light;

@implementation SGRStemField {
    NSArray<UIColor *> *_colors[2];
    int _front;                           // which of the two is the song that plays
    unsigned _next;                       // the parts that are the other's, a bit each
    float _goes;
    CGPoint _center;
    CGFloat _out, _outTo;                 // from there to where the light begins
    float _past[kSGSingMixParts][kPast], _fast[kSGSingMixParts], _usual[kSGSingMixParts], _comes[kSGSingMixParts], _over[kSGSingMixParts], _dark;
    int _now;                             // the latest moment in _past
    double _left, _since, _runs;
    Spot *_points;
    int _tall;
    CGSize _mapOf;
    CGPoint _mapFrom;
    CGFloat _mapOut;
    BOOL _stale;
    CGContextRef _picture;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = YES;
    self.backgroundColor = [UIColor colorWithWhite:0.04 alpha:1];
    self.layer.contentsGravity = kCAGravityResize;
    self.layer.magnificationFilter = kCAFilterLinear;
    _rate = 60;
    _stale = YES;
    return self;
}

- (void)dealloc {
    free(_points);
    if (_picture) CGContextRelease(_picture);
}

// A cover's color as the field has it: fuller than it is there, but a gray one stays gray; and never so light that white words are lost on it.
static Light lit(UIColor *color, CGFloat most, CGFloat bright) {
    CGFloat h = 0, s = 0, b = 0, a = 0, rgb[3] = {0};
    if (![color getHue:&h saturation:&s brightness:&b alpha:&a]) h = s = 0, b = 0.4;
    UIColor *full = [UIColor colorWithHue:h saturation:s < 0.12 ? s : MIN(1, s * 1.2 + 0.1) brightness:MIN(most, MAX(b, 0.36)) * bright alpha:1];
    [full getRed:&rgb[0] green:&rgb[1] blue:&rgb[2] alpha:&a];
    return (Light){(float)rgb[0], (float)rgb[1], (float)rgb[2]};
}

static Light between(Light one, Light other, float part) {
    return (Light){one.r + (other.r - one.r) * part, one.g + (other.g - one.g) * part, one.b + (other.b - one.b) * part};
}

static float smooth(float x) {
    x = fmaxf(0, fminf(x, 1));
    return x * x * (3 - 2 * x);
}

- (void)showColors:(NSArray<UIColor *> *)colors next:(NSArray<UIColor *> *)next share:(double)share parts:(unsigned)parts {
    // The one that was coming is the one there is by now, and what is seen of it goes on from there.
    if (colors.count && ![colors isEqualToArray:_colors[_front]]) {
        if ([colors isEqualToArray:_colors[1 - _front]]) {
            _front = 1 - _front;
            for (int p = 0; p < kSGSingMixParts; p++) _over[p] = 1 - _over[p];
            _dark = 1 - _dark;
            _next = ~_next & ((1u << kSGSingMixParts) - 1);
        } else {
            _colors[_front] = colors;
        }
        _stale = YES;
    }
    if (next.count && ![next isEqualToArray:_colors[1 - _front]]) _colors[1 - _front] = next, _stale = YES;
    if (!next.count || !_colors[1 - _front].count) parts = 0, share = 1;
    _goes = (float)fmax(0, fmin(1 - share, 1));
    // What is new there is seen to come: more of its light for a while, and that light trembles.
    for (int p = 0; p < kSGSingMixParts; p++) if ((parts & ~_next) >> p & 1) _comes[p] = 1;
    _next = parts;
}

- (void)lightFrom:(CGPoint)center out:(CGFloat)out {
    if (fabs(center.x - _center.x) >= 0.5 || fabs(center.y - _center.y) >= 0.5) _center = center, _stale = YES;
    if (_out <= 0) _out = out;
    if (fabs(out - _outTo) >= 0.5) _outTo = out, _stale = YES;
}

// Up lies the voice, down the drums, on the left the bass and on the right the melody, as the parts do.
- (BOOL)map {
    const CGSize size = self.bounds.size;
    if (size.width < 1 || size.height < 1) return NO;
    const int tall = (int)MAX(8, MIN(kMostTall, round(size.height / size.width * kWide)));
    if (_points && tall == _tall && CGSizeEqualToSize(size, _mapOf) && CGPointEqualToPoint(_center, _mapFrom) && fabs(_out - _mapOut) < 1.5) return YES;
    if (!_points || tall != _tall) {
        free(_points);
        _points = malloc((size_t)(kWide * tall) * sizeof(Spot));
        if (_picture) CGContextRelease(_picture);
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        _picture = CGBitmapContextCreate(NULL, kWide, (size_t)tall, 8, 0, space, (CGBitmapInfo)kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
        CGColorSpaceRelease(space);
        _tall = tall;
        if (!_points || !_picture) {
            free(_points);
            _points = NULL;
            return NO;
        }
    }
    _mapOf = size, _mapFrom = _center, _mapOut = _out;
    const float wide = (float)size.width, step = kCrosses * wide / (float)kPastRate;
    for (int y = 0; y < tall; y++) {
        for (int x = 0; x < kWide; x++) {
            const float dx = ((float)x + 0.5f) / kWide * wide - (float)_center.x, dy = ((float)y + 0.5f) / (float)tall * (float)size.height - (float)_center.y;
            const float far = sqrtf(dx * dx + dy * dy), past = far - (float)_out;
            const float along[kSGSingMixParts] = {-dy, dy, -dx, dx};
            // Fainter the farther it got, and from nothing at the middle.
            const float shines = (1 - 0.5f * smooth(past / (1.5f * wide))) * smooth(1 + past / (0.2f * wide));
            Spot *point = &_points[y * kWide + x];
            *point = (Spot){{0, 0}, {0, 0}, (uint8_t)fmaxf(0, fminf(past / step, kPast - 2))};
            for (int p = 0; p < kSGSingMixParts; p++) {
                const float weight = far > 1 ? shines * smooth((along[p] / far - 0.6f) / 0.34f) : 0;
                if (weight > point->weight[0]) {
                    point->weight[1] = point->weight[0], point->part[1] = point->part[0];
                    point->weight[0] = weight, point->part[0] = (uint8_t)p;
                } else if (weight > point->weight[1]) {
                    point->weight[1] = weight, point->part[1] = (uint8_t)p;
                }
            }
        }
    }
    _stale = YES;
    return YES;
}

- (void)draw {
    if (![self map]) return;
    NSArray<UIColor *> *own = _colors[_front], *other = _colors[1 - _front];
    UIColor *none = [UIColor colorWithWhite:0.4 alpha:1];
    Light lights[kSGSingMixParts];
    for (int p = 0; p < kSGSingMixParts; p++) {
        // The beat in the cover's first color, and what is played and sung over it in its second.
        const NSUInteger which = p == SGSingMixDrums || p == SGSingMixBass ? 0 : 1;
        const Light mine = lit(own.count ? own[which % own.count] : none, 0.6, 1);
        lights[p] = other.count && _over[p] > 0.004f ? between(mine, lit(other[which % other.count], 0.6, 1), _over[p]) : mine;
    }
    Light dark = lit(own.firstObject ?: none, 0.5, 0.2);
    if (other.count && _dark > 0.004f) dark = between(dark, lit(other.firstObject, 0.5, 0.2), _dark);
    // By how late the light is there: between two of the moments kept, or it would go outward in steps.
    float then[kSGSingMixParts][kPast];
    const float part = (float)_left;
    for (int p = 0; p < kSGSingMixParts; p++) {
        for (int k = 0; k < kPast - 1; k++) {
            const float late = _past[p][(_now - k + kPast) % kPast], later = _past[p][(_now - k - 1 + kPast) % kPast];
            then[p][k] = later + (late - later) * part;
        }
        then[p][kPast - 1] = then[p][kPast - 2];
    }
    uint8_t *rows = CGBitmapContextGetData(_picture);
    const size_t row = CGBitmapContextGetBytesPerRow(_picture);
    for (int y = 0; y < _tall; y++) {
        uint8_t *to = rows + (size_t)y * row;
        for (int x = 0; x < kWide; x++, to += 4) {
            const Spot *point = &_points[y * kWide + x];
            float r = dark.r, g = dark.g, b = dark.b;
            for (int k = 0; k < 2 && point->weight[k] > 0.004f; k++) {
                const int p = point->part[k];
                const float is = point->weight[k] * fminf(1, kRests + (1 - kRests) * then[p][point->late]);
                r += (lights[p].r - dark.r) * is, g += (lights[p].g - dark.g) * is, b += (lights[p].b - dark.b) * is;
            }
            // Half a step this way or that by turns, for the dark not to show its steps.
            const float by = ((x + y) & 1) ? 0.75f : 0.25f;
            to[0] = (uint8_t)fmaxf(0, fminf(b * 255 + by, 255)), to[1] = (uint8_t)fmaxf(0, fminf(g * 255 + by, 255)), to[2] = (uint8_t)fmaxf(0, fminf(r * 255 + by, 255)), to[3] = 255;
        }
    }
    CGImageRef image = CGBitmapContextCreateImage(_picture);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.layer.contents = (__bridge id)image;
    [CATransaction commit];
    CGImageRelease(image);
    _stale = NO;
}

- (void)flow:(double)seconds levels:(const float *)levels {
    const float took = (float)fmin(seconds, 0.1);
    _runs += took;
    BOOL moves = NO;
    for (int p = 0; p < kSGSingMixParts; p++) {
        const float level = levels ? levels[p] : 0;
        _fast[p] += (level - _fast[p]) * (1 - expf(-took / (level > _fast[p] ? 0.02f : 0.14f)));
        _usual[p] += (level - _usual[p]) * (1 - expf(-took / 1.1f));
        const float to = _next >> p & 1 ? 1 : 0;
        if (fabsf(to - _over[p]) > 0.004f) _over[p] += (to - _over[p]) * (1 - expf(-took / 0.35f)), moves = YES;
        _comes[p] = fmaxf(0, _comes[p] - took / 3);
    }
    if (fabsf(_goes - _dark) > 0.004f) _dark += (_goes - _dark) * (1 - expf(-took / 0.9f)), moves = YES;
    if (fabs(_outTo - _out) > 0.5) _out += (_outTo - _out) * (1 - exp(-took / 0.12)), moves = YES;
    // What each part did in the last moment goes on outward from it: how loud it is, and much more how much louder than it was.
    for (_left += took * kPastRate; _left >= 1; _left -= 1) {
        _now = (_now + 1) % kPast;
        for (int p = 0; p < kSGSingMixParts; p++) {
            const float trembles = _comes[p] * _fast[p] * (0.3f + 0.3f * sinf((float)fmod((_runs - _left / kPastRate) * 2 * M_PI * 4, 2 * M_PI)));
            const float is = (0.3f * _fast[p] + 1.7f * fmaxf(0, _fast[p] - 0.85f * _usual[p])) * (1 + 0.5f * _comes[p]) + trembles, was = _past[p][(_now + kPast - 1) % kPast];
            _past[p][_now] = was + (fminf(1, is) - was) * 0.35f;
        }
    }
    for (int p = 0; p < kSGSingMixParts && !moves; p++) for (int k = 0; k < kPast && !moves; k += 4) moves = _past[p][k] > 0.004f;
    _since += took;
    if (_since < 0.8 / _rate || (!moves && !_stale)) return;
    _since = 0;
    [self draw];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self draw];
}

@end
