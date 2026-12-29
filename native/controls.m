#import "controls.h"
#import "appearance.h"
#import "panel.h"

static void fillControl(NSBezierPath *path, NSColor *color, NSColor *edge) {
    [color setFill]; [path fill];
    if (edge) { [edge setStroke]; path.lineWidth = .75; [path stroke]; }
}

@implementation VenaButton
- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.bordered = NO;
        self.refusesFirstResponder = YES;
        [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
            options:NSTrackingMouseEnteredAndExited | NSTrackingInVisibleRect | NSTrackingActiveInKeyWindow
            owner:self userInfo:nil]];
    }
    return self;
}
- (BOOL)isFlipped { return YES; }
- (NSBezierPath *)buttonShape { return launcherShape(NSInsetRect(self.bounds, .5, .5), 7); }
- (void)mouseEntered:(NSEvent *)event { _hovered = YES; self.needsDisplay = YES; }
- (void)mouseExited:(NSEvent *)event { _hovered = NO; self.needsDisplay = YES; }
@end

static NSAttributedString *textRun(NSString *text, NSFont *font, unsigned color) {
    return [[NSAttributedString alloc] initWithString:text attributes:@{
        NSFontAttributeName:font, NSForegroundColorAttributeName:ink(color, 1)
    }];
}

static void centerText(NSAttributedString *text, NSRect rect) {
    [text drawAtPoint:NSMakePoint(round(NSMidX(rect) - text.size.width / 2), round(NSMidY(rect) - text.size.height / 2))];
}

@implementation VenaKeyButton {
    NSAttributedString *_label, *_key;
    BOOL _accent;
    CGFloat _keyWidth;
}
+ (instancetype)on:(NSView *)parent target:(id)target action:(SEL)action {
    VenaKeyButton *b = [[self alloc] initWithFrame:NSZeroRect];
    b.target = target;
    b.action = action;
    [parent addSubview:b];
    return b;
}
- (void)label:(NSString *)label key:(NSString *)key accent:(BOOL)accent {
    if (accent == _accent && [_label.string isEqual:label] && [_key.string isEqual:key]) return;
    _accent = accent;
    _label = textRun(label, [NSFont systemFontOfSize:12.5 weight:accent ? NSFontWeightSemibold : NSFontWeightMedium], accent ? VenaInk : 0xd1c9df);
    _key = textRun(key, [NSFont systemFontOfSize:accent ? 13 : 12 weight:NSFontWeightMedium], accent ? VenaInk : VenaPaper);
    _keyWidth = accent ? ceil(_key.size.width) : MAX(21, ceil(_key.size.width) + 10);
    self.title = [NSString stringWithFormat:@"%@   %@", label, key];
    self.accessibilityLabel = self.title;
    [self setFrameSize:NSMakeSize(ceil(_label.size.width) + (accent ? 31 : 20) + _keyWidth, 30)];
    self.needsDisplay = YES;
}
- (CGFloat)placeBefore:(CGFloat)right at:(CGFloat)y {
    if (self.hidden) return right;
    [self setFrameOrigin:NSMakePoint(right - NSWidth(self.frame), y)];
    return NSMinX(self.frame) - 6;
}
- (void)drawRect:(NSRect)dirty {
    BOOL down = self.cell.isHighlighted;
    CGFloat inset = _accent ? 11 : 6;
    NSRect key = NSMakeRect(NSWidth(self.bounds) - _keyWidth - inset, 5, _keyWidth, 20);
    if (_accent) {
        unsigned tint = launcherLook() == VenaEclipse ? 0xe0d7f1 : VenaAccent;
        fillControl(self.buttonShape, ink(down ? 0xba8ae3 : self.hovered ? 0xefd5ff : tint, 1), ink(0xffffff, .4));
    } else {
        if (down || self.hovered) fillControl(self.buttonShape, ink(VenaWash, down ? .16 : .08), nil);
        NSBezierPath *cap = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(key, .5, .5) xRadius:4.5 yRadius:4.5];
        fillControl(cap, ink(0x282337, 1), ink(self.hovered ? 0x73618d : 0x494059, 1));
    }
    centerText(_label, NSMakeRect(inset, 0, ceil(_label.size.width), NSHeight(self.bounds)));
    centerText(_key, key);
}
@end

// The entire chip removes its own member. Its accessible name and tooltip
// stay unabridged even when three long names share the strip.
@interface VenaChip : VenaButton @end
@implementation VenaChip
- (void)drawRect:(NSRect)dirty {
    BOOL more = self.tag < 0;
    NSRect b = self.bounds;
    fillControl(self.buttonShape, ink(self.cell.isHighlighted ? 0x49375f : self.hovered ? 0x352947 : 0x262135, 1),
                ink(self.hovered ? 0x886ca9 : 0x463a5c, 1));
    if (more) {
        centerText(textRun(self.title, [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightMedium], VenaWash), b);
        return;
    }
    [self.image drawInRect:NSMakeRect(6, 5, 18, 18) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self.title drawInRect:NSMakeRect(28, 6, NSWidth(b) - 48, 17) withAttributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: ink(VenaPaper, 1), NSParagraphStyleAttributeName:style
    }];
    NSBezierPath *x = [NSBezierPath bezierPath];
    CGFloat cx = NSWidth(b) - 11;
    [x moveToPoint:NSMakePoint(cx - 3, 11)]; [x lineToPoint:NSMakePoint(cx + 3, 17)];
    [x moveToPoint:NSMakePoint(cx - 3, 17)]; [x lineToPoint:NSMakePoint(cx + 3, 11)];
    [ink(self.hovered ? VenaPaper : VenaTone, 1) setStroke]; x.lineWidth = 1.25; x.lineCapStyle = NSLineCapStyleRound; [x stroke];
}
@end

@implementation VenaStackBar {
    VenaKeyButton *_open, *_save;
    NSMutableArray<VenaChip *> *_chips;
    NSArray<NSString *> *_paths;
    NSUInteger _total;
}
- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _chips = [NSMutableArray array];
        _open = [VenaKeyButton on:self target:self action:@selector(openStack:)];
        _save = [VenaKeyButton on:self target:self action:@selector(saveStack:)];
        [_open label:@"Open all" key:@"⇧ ↩" accent:YES];
        [_save label:@"Save" key:@"⌘ S" accent:NO];
        _open.toolTip = @"Open the stack once, without saving it";
        _save.toolTip = @"Review the stack and save it as a workspace";
    }
    return self;
}
- (BOOL)isFlipped { return YES; }
- (void)openStack:(id)sender { enqueue(@"open-stack"); }
- (void)saveStack:(id)sender { enqueue(@"save"); }
- (void)removeMember:(VenaChip *)sender { enqueueRemoval(sender.tag); }
- (void)drawRect:(NSRect)dirty {
    [ink(launcherLook() == VenaEclipse ? 0x1a1822 : 0x1a1429, 1) setFill]; NSRectFill(self.bounds);
    [ink(VenaLine, 1) setFill]; NSRectFill(NSMakeRect(0, 0, NSWidth(self.bounds), .5));
    NSAttributedString *tag = textRun(@"STACK", [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightSemibold], VenaAccent);
    centerText(tag, NSMakeRect(19, 0, 38, NSHeight(self.bounds)));
}
- (void)showPaths:(NSArray<NSString *> *)paths total:(NSUInteger)count {
    if (_total == count && [_paths isEqualToArray:paths]) return;
    _paths = paths;
    _total = count;
    _open.accessibilityLabel = [NSString stringWithFormat:@"Open all %lu stacked items once, Shift Return", (unsigned long)count];
    for (VenaChip *chip in _chips) [chip removeFromSuperview];
    [_chips removeAllObjects];
    CGFloat right = [_save placeBefore:[_open placeBefore:NSWidth(self.bounds) - 14 at:10] at:10];
    CGFloat x = 66;
    BOOL overflow = count > paths.count;
    NSString *extra = [NSString stringWithFormat:@"+%lu", (unsigned long)(count - paths.count)];
    CGFloat moreWidth = overflow ? 14 + ceil([extra sizeWithAttributes:@{NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightMedium]}].width) : 0;
    CGFloat available = right - x - moreWidth - 5 * paths.count;
    for (NSUInteger i = 0; i < paths.count + overflow; i++) {
        BOOL more = i == paths.count;
        NSString *path = more ? nil : paths[i];
        NSString *name = [path.pathExtension.lowercaseString isEqual:@"app"] ? path.lastPathComponent.stringByDeletingPathExtension : path.lastPathComponent;
        CGFloat size = moreWidth;
        if (!more) {
            CGFloat preferred = 50 + ceil([name sizeWithAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:12 weight:NSFontWeightMedium]}].width);
            size = MIN(floor(available / (paths.count - i)), preferred);
            available -= size;
        }
        VenaChip *chip = [[VenaChip alloc] initWithFrame:NSMakeRect(x, 11, size, 28)];
        chip.target = self;
        chip.tag = more ? -1 : (NSInteger)i;
        chip.action = more ? @selector(saveStack:) : @selector(removeMember:);
        chip.title = more ? extra : name;
        if (!more) chip.image = [NSWorkspace.sharedWorkspace iconForFile:path];
        chip.toolTip = more ? @"Review all items" : [NSString stringWithFormat:@"Remove %@ from stack\n%@", name, path];
        chip.accessibilityLabel = more ? @"Review all stacked items" : [NSString stringWithFormat:@"Remove %@ from stack", name];
        if (!more) chip.accessibilityHelp = [path stringByAbbreviatingWithTildeInPath];
        [_chips addObject:chip];
        [self addSubview:chip];
        x += size + 5;
    }
}
@end
