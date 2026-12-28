// The key page of the stem mode's options (PlayerStemOptions.m): the Camelot clock with the two songs that play on it, each at the hour of its
// key, the other song's where it is shifted to, and whether the two are in key; and the page of the queue's songs by how well each goes after
// the one that plays (Shared/Sing/SGSingWindow.h). Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Sing/Sing.h"
#import "Shared/Sing/SGSingBeat.h"
#import "Player.h"
#import "PlayerMix.h"

#pragma mark - the clock

// The other song's key as it is heard, -1 for none: with the semitones it is shifted by.
static int heardKey(int key) {
    if (key < 0) return -1;
    int by = (int)lround(SGSingMashupShifted());
    return ((key % 12 + by) % 12 + 12) % 12 + key / 12 * 12;
}

@interface SGRCamelotClock : UIView
@property (nonatomic) int lead, other;   // SGSingBeat.h's keys, -1 for none
@end

@implementation SGRCamelotClock

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.contentMode = UIViewContentModeRedraw;
    self.isAccessibilityElement = YES;
    _lead = _other = -1;
    return self;
}

- (CGSize)sizeThatFits:(CGSize)size {
    return CGSizeMake(size.width, MIN(size.width - 40, 300));
}

- (void)refresh {
    NSString *base = SGRPlayerStemsNext();
    int lead = SGSingFactsOf(SGURIString(SGPlayerState().track.URI)).key, other = base ? heardKey(SGSingFactsOf(base).key) : -1;
    if (lead == _lead && other == _other) return;
    _lead = lead, _other = other;
    [self setNeedsDisplay];
    NSString *one = SGSingKeyText(lead), *another = SGSingKeyText(other);
    self.accessibilityLabel = another ? [NSString stringWithFormat:@"%@, %@, %@", one ?: @"–", another, SGSingKeysAgree(lead, other) ? SGL(@"In key") : SGL(@"Not in key")] : one ?: @"–";
}

- (void)drawRect:(CGRect)rect {
    const CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height) - 12, outer = side / 2, middle = outer * 0.74, inner = outer * 0.48;
    const CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    UIColor *lit = SGRPlayerLitColor(), *second = UIColor.whiteColor;
    // The majors outside, the minors inside; twelve at the top, as the hours of a clock.
    for (int hour = 1; hour <= 12; hour++) {
        for (int ring = 0; ring < 2; ring++) {
            int key = -1;
            for (int k = ring * 12; k < ring * 12 + 12; k++) if (SGSingCamelot(k) == hour) key = k;
            const CGFloat from = (hour - 3.5) * M_PI / 6 + 0.012, to = (hour - 2.5) * M_PI / 6 - 0.012, out = ring ? middle - 2 : outer, in = ring ? inner : middle;
            UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:center radius:out startAngle:from endAngle:to clockwise:YES];
            [path addArcWithCenter:center radius:in startAngle:to endAngle:from clockwise:NO];
            [path closePath];
            const BOOL isLead = key == _lead, isOther = key == _other, goes = _lead >= 0 && SGSingKeysAgree(_lead, key);
            [(isLead ? lit : isOther ? second : [UIColor colorWithWhite:1 alpha:goes ? 0.22 : 0.08]) setFill];
            [path fill];
            if (isLead && isOther) {
                [second setStroke];
                path.lineWidth = 3;
                [path stroke];
            }
            NSString *code = SGSingKeyText(key);
            UIFont *font = [UIFont systemFontOfSize:side * 0.045 weight:isLead || isOther ? UIFontWeightBold : UIFontWeightMedium];
            NSDictionary *look = @{NSFontAttributeName: font, NSForegroundColorAttributeName: isLead || isOther ? UIColor.blackColor : [UIColor colorWithWhite:1 alpha:goes ? 0.95 : 0.55]};
            CGSize size = [code sizeWithAttributes:look];
            const CGFloat angle = (hour - 3) * M_PI / 6, far = (out + in) / 2;
            [code drawAtPoint:CGPointMake(center.x + cos(angle) * far - size.width / 2, center.y + sin(angle) * far - size.height / 2) withAttributes:look];
        }
    }
    NSMutableParagraphStyle *lines = [NSMutableParagraphStyle new];
    lines.alignment = NSTextAlignmentCenter;
    NSString *one = SGSingKeyText(_lead), *two = SGSingKeyText(_other);
    const BOOL agree = SGSingKeysAgree(_lead, _other);
    NSString *said = two ? (agree ? SGL(@"In key") : SGL(@"Not in key")) : one ?: @"–";
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:said attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:side * 0.065 weight:UIFontWeightBold], NSForegroundColorAttributeName: two && agree ? lit : UIColor.whiteColor, NSParagraphStyleAttributeName: lines}];
    if (two) {
        [text appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"\n%@ · %@", one ?: @"–", two] attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:side * 0.05 weight:UIFontWeightMedium], NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.7], NSParagraphStyleAttributeName: lines}]];
    }
    CGRect needs = [text boundingRectWithSize:CGSizeMake(inner * 1.7, inner * 2) options:NSStringDrawingUsesLineFragmentOrigin context:nil];
    [text drawWithRect:CGRectMake(center.x - inner * 0.85, center.y - needs.size.height / 2, inner * 1.7, needs.size.height) options:NSStringDrawingUsesLineFragmentOrigin context:nil];
}

@end

@interface SGRStemKeyPage : SGModPage
@end

@implementation SGRStemKeyPage {
    SGRCamelotClock *_clock;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _clock = [[SGRCamelotClock alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 0)];
    [_clock refresh];
    [self leadWithPreview:_clock below:nil];
    // It lies on the sheet's glass: what a page has behind its preview is black there, and is only for one that stays as the rows go under it.
    for (UIView *view in _clock.superview.subviews) if (view != _clock) view.hidden = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed) name:SGSingMashupDidChangeNotification object:nil];
}

// SGModPage's: the clock goes with the rows.
- (BOOL)previewStays { return NO; }

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [_clock refresh];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)changed {
    __weak SGRStemKeyPage *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        SGRStemKeyPage *page = weakSelf;
        if (page) [page->_clock refresh];
    });
}

@end

static NSString *factsText(NSString *uri, BOOL shifted) {
    SGSingSongFacts facts = SGSingFactsOf(uri);
    if (facts.bpm <= 0) return @"–";
    NSString *key = SGSingKeyText(facts.key), *heard = shifted ? SGSingKeyText(heardKey(facts.key)) : nil, *bpm = [NSString stringWithFormat:@"%.0f BPM", facts.bpm];
    if (!key) return bpm;
    return heard && ![heard isEqualToString:key] ? [NSString stringWithFormat:@"%@ · %@ → %@", bpm, key, heard] : [NSString stringWithFormat:@"%@ · %@", bpm, key];
}

UIViewController *SGRPlayerStemKeyPage(SGModRow *choice) {
    SGModRow *lead = SGStatRow(@"This song", ^NSString * { return factsText(SGURIString(SGPlayerState().track.URI), NO); });
    SGModRow *other = SGStatRow(@"The other", ^NSString * {
        NSString *base = SGRPlayerStemsNext();
        return base ? factsText(base, YES) : @"–";
    });
    return [[SGRStemKeyPage alloc] initWithTitle:@"Key strategy" intro:nil sections:@[
        SGSection(nil, @[lead, other]),
        SGNotedSection(@"Key", @[choice], @"This song's key and the next one's. The hours beside this song's go with it, and the other song is brought to the nearest of them."),
    ] footer:nil];
}

#pragma mark - the queue by how well it goes

enum { kListed = 15 };

static NSArray<SPTPlayerTrack *> *queued(void) {
    SPTPlayerState *state = SGPlayerState();
    id future = [state respondsToSelector:@selector(future)] ? state.future : nil;
    NSMutableArray *tracks = [NSMutableArray array];
    for (id item in [future isKindOfClass:NSArray.class] ? (NSArray *)future : @[]) {
        if (tracks.count >= kListed) break;
        if ([item isKindOfClass:objc_getClass("SPTPlayerTrack")] && [SGURIString([(SPTPlayerTrack *)item URI]) hasPrefix:@"spotify:track:"]) [tracks addObject:item];
    }
    return tracks;
}

@interface SGRStemNextPage : SGModPage
@end

@implementation SGRStemNextPage {
    BOOL _asked, _late;
}

static NSArray<SGModSection *> *nextSections(__weak SGRStemNextPage *page) {
    NSMutableArray<SPTPlayerTrack *> *tracks = [queued() mutableCopy];
    // The best first, and as the queue has them where two are as good; those nothing is known of last.
    NSArray *sorted = [tracks sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(SPTPlayerTrack *a, SPTPlayerTrack *b) {
        int one = SGSingMashupMatch(SGURIString(a.URI)), two = SGSingMashupMatch(SGURIString(b.URI));
        return one > two ? NSOrderedAscending : one < two ? NSOrderedDescending : NSOrderedSame;
    }];
    NSMutableArray<SGModRow *> *rows = [NSMutableArray array];
    for (SPTPlayerTrack *track in sorted) {
        NSString *uri = SGURIString(track.URI), *facts = factsText(uri, NO), *artist = track.artistName ?: @"";
        SGModRow *row = SGStatActionRow(track.trackTitle.length ? track.trackTitle : @"–", [facts isEqualToString:@"–"] ? artist : [NSString stringWithFormat:@"%@ · %@", artist, facts], ^NSString * {
            int match = SGSingMashupMatch(uri);
            NSString *said = match < 0 ? @"–" : [NSString stringWithFormat:@"%d%%", match];
            return [SGSingMashupPicked() isEqualToString:uri] ? [@"✓ " stringByAppendingString:said] : said;
        }, ^{
            SGSingMashupPick(uri);
            [page.navigationController dismissViewControllerAnimated:YES completion:nil];
        });
        row.subtitleTranslated = YES;
        [rows addObject:row];
    }
    return @[SGNotedSection(nil, rows, @"The songs of your queue by how well they go after this one, by tempo and key. A tap makes one the next, and the ones before it are skipped.")];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (_asked) return;
    _asked = YES;
    // What Spotify's analysis says of the ones nothing is known of yet; the list is drawn again once, as the answers are in.
    __weak SGRStemNextPage *weakSelf = self;
    for (SPTPlayerTrack *track in queued()) {
        NSString *uri = SGURIString(track.URI);
        if (SGSingFactsOf(uri).bpm > 0) continue;
        SGSingMashupLearn(uri, ^{ [weakSelf learned]; });
    }
}

- (void)learned {
    if (_late) return;
    _late = YES;
    __weak SGRStemNextPage *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SGRStemNextPage *page = weakSelf;
        if (!page) return;
        page->_late = NO;
        [page replaceSettingsSections:nextSections(page)];
    });
}

@end

UIViewController *SGRPlayerStemNextPage(void) {
    SGRStemNextPage *page = [[SGRStemNextPage alloc] initWithTitle:@"Suggested next" intro:nil sections:@[] footer:nil];
    [page replaceSettingsSections:nextSections(page)];
    return page;
}
