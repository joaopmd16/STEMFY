// What the stem mode's discs have round them (PlayerStems.m), drawn from the sound that is heard: a halo in the cover's color, and a ring of
// spikes, as long as each band of the sound is loud (SGRSpectrum.h). And the field behind them: the cover's color as a light from where the
// disc is, dark at the edges, one song's going over into the next one's.
//
// A ring is one path of a shape layer, made anew for each frame it is told of; its owner tells it, and only while the song plays.
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "PlayerMix.h"
#import "SGRSpectrum.h"

@implementation SGRStemRing {
    UIImageView *_halo;
    CAShapeLayer *_spikes, *_shine;     // the shine: the same path, wide and faint under it
    NSInteger _count, _low, _high;
    float _lengths[128], _loud, _seen;
    double _drifts;
}

// How long a spike is against the others for the same sound, by its place: no two beside each other alike, and not the same on both sides.
static float shareOf(NSInteger i, double drifts) {
    const float x = (float)i, slow = (float)drifts;
    const float wild = sinf(x * 12.9898f) * 43758.547f, own = wild - floorf(wild);
    return 0.42f + 0.38f * own + 0.34f * (0.5f + 0.5f * sinf(x * 0.61f + slow * 0.9f + 1.7f * sinf(x * 0.13f - slow * 0.37f)));
}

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

- (instancetype)initWithSpikes:(NSInteger)count low:(NSInteger)low high:(NSInteger)high {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.userInteractionEnabled = NO;
    _count = MIN(count, 128), _low = low, _high = MIN(high, SGRSpectrumBands - 1);
    _halo = [[UIImageView alloc] initWithImage:lightImage()];
    _halo.alpha = 0.5;
    _halo.center = CGPointZero;   // the view has no size: all of it lies about its own center
    [self addSubview:_halo];
    _shine = [CAShapeLayer layer];
    _spikes = [CAShapeLayer layer];
    for (CAShapeLayer *layer in @[_shine, _spikes]) {
        layer.fillColor = nil;
        layer.lineCap = kCALineCapRound;
        layer.opacity = 0;   // no sound, no ring
        [self.layer addSublayer:layer];
    }
    self.color = nil;
    return self;
}

- (void)setColor:(UIColor *)color {
    color = color ?: [UIColor colorWithWhite:0.7 alpha:1];
    if ([color isEqual:_color]) return;
    _color = color;
    _halo.tintColor = color;
    // The spikes lighter than what they shine with.
    CGFloat h = 0, s = 0, b = 0, a = 0;
    UIColor *light = [color getHue:&h saturation:&s brightness:&b alpha:&a] ? [UIColor colorWithHue:h saturation:s * 0.72 brightness:MIN(1, b * 0.6 + 0.45) alpha:1] : color;
    _spikes.strokeColor = light.CGColor;
    _shine.strokeColor = [color colorWithAlphaComponent:0.3].CGColor;
}

- (void)setRadius:(CGFloat)radius {
    if (fabs(radius - _radius) < 0.05) return;
    _radius = radius;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    const CGFloat side = radius * 3.3;
    _halo.bounds = CGRectMake(0, 0, side, side);
    _spikes.lineWidth = fmax(1.1, radius * 0.02);
    _shine.lineWidth = _spikes.lineWidth * 3.6;
    [self drawSpikes];
    [CATransaction commit];
}

- (void)drawSpikes {
    if (_radius < 4) {
        _spikes.path = _shine.path = NULL;
        return;
    }
    CGMutablePathRef path = CGPathCreateMutable();
    const CGFloat from = _radius * 1.035;
    for (NSInteger i = 0; i < _count; i++) {
        const float length = _lengths[i] * shareOf(i, _drifts);
        if (length < 0.012f) continue;   // nothing rather than a dot
        const CGFloat to = from + _radius * 0.52 * length, angle = 2 * M_PI * (CGFloat)i / (CGFloat)_count + M_PI_2, x = cos(angle), y = sin(angle);
        CGPathMoveToPoint(path, NULL, x * from, y * from);
        CGPathAddLineToPoint(path, NULL, x * to, y * to);
    }
    _spikes.path = _shine.path = path;
    CGPathRelease(path);
}

- (float)showBands:(const float *)bands loud:(float)loud strength:(float)strength seconds:(double)seconds {
    // Up with the sound, and down at leisure.
    const float up = 1 - expf(-(float)seconds / 0.03f), down = 1 - expf(-(float)seconds / 0.24f);
    _loud += (loud - _loud) * (loud > _loud ? up : down);
    _drifts += fmin(seconds, 0.1);
    float most = 0;
    const NSInteger half = _count / 2;
    for (NSInteger i = 0; i <= half; i++) {
        // The lowest band at the foot, and the same up both sides.
        const float place = _low + (_high - _low) * (float)i / (float)half;
        const NSInteger one = (NSInteger)place, two = MIN(one + 1, _high);
        const float part = place - (float)one, level = bands ? bands[one] * (1 - part) + bands[two] * part : 0;
        // What is loud stands out from what is nearly so.
        const float to = fminf(1.35f, powf(level, 1.35f) * strength);
        most = fmaxf(most, to);
        float *length = &_lengths[i];
        *length += (to - *length) * (to > *length ? up : down);
        if (i > 0 && i < half) _lengths[_count - i] = *length;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _seen += (fminf(1, most * 8) - _seen) * (most > 0.02f ? up : down);
    [self drawSpikes];
    _spikes.opacity = _shine.opacity = _seen < 0.02f ? 0 : _seen;
    _halo.alpha = fmin(1, 0.3 + 0.7 * _loud * strength);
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

@implementation SGRStemField {
    CAGradientLayer *_lights[2], *_bloom;   // the bloom: what swells with the sound, over both
    UIColor *_colors[2];
    CGPoint _center;
    float _loud, _over;
    double _drifts;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.backgroundColor = [UIColor colorWithWhite:0.03 alpha:0.55];
    for (int i = 0; i < 2; i++) {
        _lights[i] = [CAGradientLayer layer];
        _lights[i].type = kCAGradientLayerRadial;
        _lights[i].locations = @[@0, @0.28, @0.62, @1];
        _lights[i].opacity = i ? 0 : 1;
        [self.layer addSublayer:_lights[i]];
    }
    _bloom = [CAGradientLayer layer];
    _bloom.type = kCAGradientLayerRadial;
    _bloom.startPoint = CGPointMake(0.5, 0.5), _bloom.endPoint = CGPointMake(1, 1);
    _bloom.locations = @[@0, @0.35, @0.7, @1];
    _bloom.opacity = 0;
    [self.layer addSublayer:_bloom];
    return self;
}

// The cover's color, fuller than it is there; a gray one stays gray.
static UIColor *full(UIColor *color, CGFloat bright, CGFloat alpha) {
    CGFloat h = 0, s = 0, b = 0, a = 0;
    if (![color getHue:&h saturation:&s brightness:&b alpha:&a]) h = s = 0, b = 0.5;
    return [UIColor colorWithHue:h saturation:s < 0.1 ? s : MIN(1, s * 1.35 + 0.16) brightness:MIN(0.78, MAX(b, 0.55)) * bright alpha:alpha];
}

static NSArray *lightOf(UIColor *color) {
    return @[(id)full(color, 0.86, 0.94).CGColor, (id)full(color, 0.52, 0.93).CGColor, (id)full(color, 0.17, 0.94).CGColor, (id)[UIColor colorWithWhite:0.008 alpha:0.97].CGColor];
}

- (void)soundLoud:(float)loud two:(BOOL)two seconds:(double)seconds {
    const float up = 1 - expf(-(float)seconds / 0.05f), down = 1 - expf(-(float)seconds / 0.38f);
    _loud += (loud - _loud) * (loud > _loud ? up : down);
    _drifts += fmin(seconds, 0.1);
    // More of it while two songs are there; and it wanders a little, slowly.
    const float swells = two ? 1.5f : 1;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _bloom.opacity = fminf(0.85f, _loud * 0.55f * swells);
    const CGFloat scale = 1 + 0.2 * _loud * swells;
    _bloom.transform = CATransform3DTranslate(CATransform3DMakeScale(scale, scale, 1), 16 * sin(_drifts * 0.43), 20 * sin(_drifts * 0.31 + 1), 0);
    [CATransaction commit];
}

- (void)showColor:(UIColor *)color next:(UIColor *)next share:(double)share {
    UIColor *to[2] = {color, next};
    for (int i = 0; i < 2; i++) {
        if (!to[i] || [to[i] isEqual:_colors[i]]) continue;
        // The one that was coming is the one there is by now: nothing is to be seen of that.
        const BOOL took = i == 0 && _colors[1] && [to[0] isEqual:_colors[1]];
        _colors[i] = to[i];
        [CATransaction begin];
        [CATransaction setAnimationDuration:took ? 0 : 0.9];
        [CATransaction setDisableActions:took];
        _lights[i].colors = lightOf(to[i]);
        if (took) _lights[1].opacity = 0;
        [CATransaction commit];
        _over = -1;
    }
    const float over = next ? (float)fmax(0, fmin(1 - share, 1)) : 0;
    // The bloom is of the song that is heard the most of the two.
    const float most = over > 0.5f;
    if (most != _over && _colors[(int)most]) {
        _over = most;
        UIColor *of = _colors[(int)most];
        [CATransaction begin];
        [CATransaction setAnimationDuration:0.9];
        _bloom.colors = @[(id)full(of, 1.25, 0.8).CGColor, (id)full(of, 1.1, 0.36).CGColor, (id)full(of, 1, 0.1).CGColor, (id)full(of, 1, 0).CGColor];
        [CATransaction commit];
    }
    if (fabsf(_lights[1].opacity - over) < 0.01f) return;
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.8];
    _lights[1].opacity = over;
    [CATransaction commit];
}

- (void)lightFrom:(CGPoint)center {
    if (fabs(center.x - _center.x) < 0.5 && fabs(center.y - _center.y) < 0.5) return;
    _center = center;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    const CGSize size = self.bounds.size;
    if (size.width < 1 || size.height < 1) return;
    const CGFloat reach = MIN(size.height * 0.62, 620);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    const CGFloat blooms = MIN(size.width, size.height) * 1.25;
    _bloom.bounds = CGRectMake(0, 0, blooms, blooms);
    _bloom.position = _center;
    for (int i = 0; i < 2; i++) {
        _lights[i].frame = self.bounds;
        _lights[i].startPoint = CGPointMake(_center.x / size.width, _center.y / size.height);
        _lights[i].endPoint = CGPointMake((_center.x + reach) / size.width, (_center.y + reach) / size.height);
    }
    [CATransaction commit];
}

@end
