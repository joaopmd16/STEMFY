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
    CAShapeLayer *_spikes;
    NSInteger _count, _low, _high;
    float _lengths[128], _loud;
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
    _spikes = [CAShapeLayer layer];
    _spikes.fillColor = nil;
    _spikes.lineCap = kCALineCapRound;
    [self.layer addSublayer:_spikes];
    self.color = nil;
    return self;
}

- (void)setColor:(UIColor *)color {
    color = color ?: [UIColor colorWithWhite:0.7 alpha:1];
    if ([color isEqual:_color]) return;
    _color = color;
    _halo.tintColor = color;
    _spikes.strokeColor = color.CGColor;
}

- (void)setRadius:(CGFloat)radius {
    if (fabs(radius - _radius) < 0.05) return;
    _radius = radius;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    const CGFloat side = radius * 3.3;
    _halo.bounds = CGRectMake(0, 0, side, side);
    _spikes.lineWidth = fmax(1.2, radius * 0.022);
    [self drawSpikes];
    [CATransaction commit];
}

- (void)drawSpikes {
    if (_radius < 4) {
        _spikes.path = NULL;
        return;
    }
    CGMutablePathRef path = CGPathCreateMutable();
    const CGFloat from = _radius * 1.035;
    for (NSInteger i = 0; i < _count; i++) {
        const CGFloat to = from + _radius * (0.012 + 0.34 * _lengths[i]), angle = 2 * M_PI * (CGFloat)i / (CGFloat)_count + M_PI_2, x = cos(angle), y = sin(angle);
        CGPathMoveToPoint(path, NULL, x * from, y * from);
        CGPathAddLineToPoint(path, NULL, x * to, y * to);
    }
    _spikes.path = path;
    CGPathRelease(path);
}

- (float)showBands:(const float *)bands loud:(float)loud strength:(float)strength seconds:(double)seconds {
    // Up with the sound, and down at leisure.
    const float up = 1 - expf(-(float)seconds / 0.03f), down = 1 - expf(-(float)seconds / 0.24f);
    _loud += (loud - _loud) * (loud > _loud ? up : down);
    const NSInteger half = _count / 2;
    for (NSInteger i = 0; i <= half; i++) {
        // The lowest band at the foot, and the same up both sides.
        const float place = _low + (_high - _low) * (float)i / (float)half;
        const NSInteger one = (NSInteger)place, two = MIN(one + 1, _high);
        const float part = place - (float)one, level = bands ? bands[one] * (1 - part) + bands[two] * part : 0;
        // Every other one stands back a little, so that they are spikes rather than a rim.
        const float to = fminf(1.3f, level * strength * (i % 2 ? 0.62f : 1));
        float *length = &_lengths[i];
        *length += (to - *length) * (to > *length ? up : down);
        if (i > 0 && i < half) _lengths[_count - i] = *length;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self drawSpikes];
    _halo.alpha = fmin(1, 0.38 + 0.62 * _loud * strength);
    [CATransaction commit];
    return _loud;
}

@end

float SGRStemBands(float bands[]) {
    float levels[SGRSpectrumBands], most = 0;
    SGRSpectrumRead(levels);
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
    CAGradientLayer *_lights[2];
    UIColor *_colors[2];
    CGPoint _center;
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
    return self;
}

static NSArray *lightOf(UIColor *color) {
    CGFloat h = 0, s = 0, b = 0, a = 0;
    if (![color getHue:&h saturation:&s brightness:&b alpha:&a]) h = s = 0, b = 0.5;
    UIColor *(^at)(CGFloat, CGFloat) = ^(CGFloat bright, CGFloat alpha) { return [UIColor colorWithHue:h saturation:MIN(1, s * 1.05) brightness:bright alpha:alpha]; };
    return @[(id)at(MIN(b, 0.62), 0.9).CGColor, (id)at(MIN(b, 0.62) * 0.62, 0.9).CGColor, (id)at(0.13, 0.92).CGColor, (id)[UIColor colorWithWhite:0.012 alpha:0.96].CGColor];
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
    }
    const float over = next ? (float)fmax(0, fmin(1 - share, 1)) : 0;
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
    for (int i = 0; i < 2; i++) {
        _lights[i].frame = self.bounds;
        _lights[i].startPoint = CGPointMake(_center.x / size.width, _center.y / size.height);
        _lights[i].endPoint = CGPointMake((_center.x + reach) / size.width, (_center.y + reach) / size.height);
    }
    [CATransaction commit];
}

@end
