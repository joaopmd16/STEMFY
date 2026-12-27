// What the stem mode's discs have round them (PlayerStems.m), and the field behind them.
//
//     The edge     the cover drawn out of its edge along every radius, as a zoom does: two pictures of that (PlayerStems.m makes them), a
//                  short one that is always there and a long one that comes with the sound, each a little larger the louder it is. They lie
//                  over the disc, which has no line where it ends
//     The field    three soft patches of the cover's main colors that drift and change their shape, over a dark one of the first; those of
//                  the next song come through in their place, one after the other, as that song takes over
//
// Both are pictures the render server lays together: all that is done for a frame is to move them. Their owner tells them each frame, and only
// while the song plays. Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "PlayerMix.h"
#import "SGRSpectrum.h"

// White in the middle and gone at its edge, for the halo's color to be laid on.
static UIImage *lightImage(void) {
    static UIImage *light;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const CGFloat side = 160;
        UIImage *drawn = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)] imageWithActions:^(UIGraphicsImageRendererContext *context) {
            NSArray *colors = @[(id)[UIColor colorWithWhite:1 alpha:1].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.75].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.32].CGColor,
                                (id)[UIColor colorWithWhite:1 alpha:0.09].CGColor, (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
            const CGFloat at[] = {0, 0.45, 0.66, 0.84, 1};
            CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
            CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, at);
            CGContextDrawRadialGradient(context.CGContext, gradient, CGPointMake(side / 2, side / 2), 0, CGPointMake(side / 2, side / 2), side / 2, 0);
            CGGradientRelease(gradient);
            CGColorSpaceRelease(space);
        }];
        light = [drawn imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    });
    return light;
}

// The halo: nothing over the disc, whose edge is at two thirds of it, and from there out as the light above.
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
    float _loud;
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
    // Up with the sound, and down at leisure.
    _loud += (loud - _loud) * (1 - expf(-(float)seconds / (loud > _loud ? 0.03f : 0.3f)));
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

enum { kPatches = 3 };

@implementation SGRStemField {
    UIImageView *_patches[2][kPatches];   // of two songs, in the same places
    NSArray<UIColor *> *_colors[2];
    int _front;                           // which of the two is the song that plays
    float _shows[2][kPatches], _goes, _loud;
    double _drifts;
    CGPoint _center;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = YES;
    self.backgroundColor = [UIColor colorWithWhite:0.03 alpha:0.96];
    for (int s = 0; s < 2; s++) {
        for (int i = 0; i < kPatches; i++) {
            _patches[s][i] = [[UIImageView alloc] initWithImage:lightImage()];
            _patches[s][i].alpha = 0;
            [self addSubview:_patches[s][i]];
        }
    }
    return self;
}

// A cover's color as the field has it: fuller than it is there, but a gray one stays gray; and never so light that white words are lost on it.
static UIColor *full(UIColor *color, CGFloat bright, CGFloat alpha) {
    CGFloat h = 0, s = 0, b = 0, a = 0;
    if (![color getHue:&h saturation:&s brightness:&b alpha:&a]) h = s = 0, b = 0.5;
    return [UIColor colorWithHue:h saturation:s < 0.12 ? s : MIN(1, s * 1.25 + 0.12) brightness:MIN(0.7, MAX(b, 0.34)) * bright alpha:alpha];
}

static UIColor *between(UIColor *one, UIColor *other, CGFloat part) {
    CGFloat a[4] = {0}, b[4] = {0};
    [one getRed:&a[0] green:&a[1] blue:&a[2] alpha:&a[3]];
    [other getRed:&b[0] green:&b[1] blue:&b[2] alpha:&b[3]];
    for (int i = 0; i < 4; i++) a[i] += (b[i] - a[i]) * part;
    return [UIColor colorWithRed:a[0] green:a[1] blue:a[2] alpha:a[3]];
}

- (void)setColors:(NSArray<UIColor *> *)colors of:(int)which {
    _colors[which] = colors;
    for (int i = 0; i < kPatches && colors.count; i++) _patches[which][i].tintColor = full(colors[(NSUInteger)i % colors.count], 1, 1);
}

- (void)showColors:(NSArray<UIColor *> *)colors next:(NSArray<UIColor *> *)next share:(double)share {
    // The one that was coming is the one there is by now, and what is seen of it goes on from there.
    if (colors.count && ![colors isEqualToArray:_colors[_front]]) {
        if ([colors isEqualToArray:_colors[1 - _front]]) _front = 1 - _front;
        else [self setColors:colors of:_front];
    }
    if (next.count && ![next isEqualToArray:_colors[1 - _front]]) [self setColors:next of:1 - _front];
    _goes = next.count ? (float)fmax(0, fmin(1 - share, 1)) : 0;
    if (!_colors[1 - _front].count) _goes = 0;
}

- (void)lightFrom:(CGPoint)center {
    if (fabs(center.x - _center.x) < 0.5 && fabs(center.y - _center.y) < 0.5) return;
    _center = center;
    [self flow:0 loud:_loud two:NO];
}

- (void)flow:(double)seconds loud:(float)loud two:(BOOL)two {
    const CGSize size = self.bounds.size;
    if (size.width < 1) return;
    _loud += (loud - _loud) * (1 - expf(-(float)seconds / (loud > _loud ? 0.06f : 0.45f)));
    _drifts += fmin(seconds, 0.1) * (two ? 1.5 : 1);
    // Round the disc, at one side and low on the other: where each of them is about, as shares of the screen, and how it wanders.
    static const float kAt[kPatches][2] = {{-0.18f, -0.10f}, {0.42f, 0.16f}, {-0.22f, 0.40f}}, kWay[kPatches][2] = {{0.34f, 0.17f}, {0.38f, 0.24f}, {0.40f, 0.18f}};
    static const float kSpeed[kPatches][2] = {{0.41f, 0.29f}, {0.31f, 0.47f}, {0.37f, 0.23f}}, kSide[kPatches] = {1.75f, 1.5f, 1.6f};
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    float next = 0;
    for (int i = 0; i < kPatches; i++) {
        const double t = _drifts, slow = 0.5 * sin(t * 0.17 + 2.1 * i);
        const CGFloat x = _center.x + size.width * (kAt[i][0] + kWay[i][0] * sin(t * kSpeed[i][0] + 1.9 * i + slow)), y = _center.y + size.height * (kAt[i][1] + kWay[i][1] * sin(t * kSpeed[i][1] + 2.7 * i - slow));
        const CGFloat side = size.width * kSide[i], wide = 1 + 0.3 * sin(t * 0.33 + 1.3 * i), tall = 1.15 + 0.35 * sin(t * 0.27 + 2.2 * i + 1), swells = 1 + 0.07 * _loud;
        const CGAffineTransform shape = CGAffineTransformScale(CGAffineTransformMakeRotation(0.6 * sin(t * 0.19 + i)), wide * swells, tall * swells);
        // One after the other goes over into the next song's.
        const float over = fmaxf(0, fminf(1.7f * _goes - 0.35f * (float)i, 1));
        for (int s = 0; s < 2; s++) {
            const float to = s == _front ? 1 - over : over;
            _shows[s][i] += seconds > 0 ? (to - _shows[s][i]) * (1 - expf(-(float)seconds / 0.9f)) : _shows[s][i] == 0 && to == 1 ? 1 : 0;
            UIImageView *patch = _patches[s][i];
            const CGFloat alpha = _shows[s][i] < 0.004f || !_colors[s].count ? 0 : _shows[s][i] * (0.74 + 0.22 * _loud);
            if (patch.alpha != alpha) patch.alpha = alpha;
            if (alpha == 0) continue;
            if (patch.bounds.size.width != side) patch.bounds = CGRectMake(0, 0, side, side);
            patch.center = CGPointMake(x, y);
            patch.transform = shape;
        }
        next += _shows[1 - _front][i] / kPatches;
    }
    UIColor *own = _colors[_front].firstObject, *other = _colors[1 - _front].firstObject;
    if (own) self.backgroundColor = other && next > 0.01f ? between(full(own, 0.34, 0.97), full(other, 0.34, 0.97), next) : full(own, 0.34, 0.97);
    [CATransaction commit];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self flow:0 loud:_loud two:NO];
}

@end
