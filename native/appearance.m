#import "appearance.h"

NSBezierPath *launcherShape(NSRect r, CGFloat radius) {
    if (launcherLook() == VenaAccelerate) {
        CGFloat x = NSMinX(r), y = NSMinY(r), right = NSMaxX(r), bottom = NSMaxY(r);
        NSPoint points[] = {{x, y}, {right - radius, y}, {right, y + radius},
                            {right, bottom}, {x + radius, bottom}, {x, bottom - radius}};
        NSBezierPath *path = [NSBezierPath bezierPath];
        [path appendBezierPathWithPoints:points count:6];
        [path closePath];
        return path;
    }
    if (launcherLook() == VenaEclipse) radius *= .7;
    return [NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius];
}

static void glow(CGFloat x, CGFloat y, CGFloat width, CGFloat height, unsigned rgb, CGFloat strength) {
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *transform = [NSAffineTransform transform];
    [transform translateXBy:x yBy:y];
    [transform scaleXBy:width yBy:height];
    [transform concat];
    NSGradient *gradient = [[NSGradient alloc] initWithStartingColor:ink(rgb, strength) endingColor:ink(rgb, 0)];
    [gradient drawFromCenter:NSZeroPoint radius:0 toCenter:NSZeroPoint radius:1 options:0];
    [NSGraphicsContext restoreGraphicsState];
}

static void orbit(void) {
    // Keep the luminous edge below the field, including for long paths.
    glow(397, 68, 263, 84, 0x753bde, .31);
    glow(413, 65, 121, 36, 0xa05cff, .33);
    static const NSPoint sky[] = {
        {75, 12}, {157, 53}, {206, 9}, {256, 49}, {291, 15}, {317, 57}, {335, 32},
        {351, 16}, {364, 43}, {374, 36}, {386, 8}, {405, 25}, {415, 12}, {427, 41},
        {442, 19}, {447, 45}, {468, 30}, {477, 15}, {493, 49}, {511, 23}, {534, 9}, {566, 54}
    };
    for (NSUInteger i = 0; i < sizeof(sky) / sizeof(*sky); i++) {
        CGFloat d = i % 4 == 0 ? 1.4 : .9;
        CGFloat brightness = .25 + .1 * (i % 5);
        if (sky[i].y >= 19 && sky[i].y <= 49) brightness *= .55;
        [ink(VenaWash, brightness) setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(sky[i].x, sky[i].y, d, d)] fill];
    }
    NSBezierPath *arc = [NSBezierPath bezierPath];
    [arc moveToPoint:NSMakePoint(112, 70)];
    [arc curveToPoint:NSMakePoint(702, 70) controlPoint1:NSMakePoint(310, 56) controlPoint2:NSMakePoint(504, 56)];
    [ink(0xb576ff, .13) setStroke]; arc.lineWidth = 4; [arc stroke];
    [ink(0xd2a9ff, .72) setStroke]; arc.lineWidth = .7; [arc stroke];
    glow(411, 59.5, 81, 6, 0xb787ff, .7);
    glow(411, 59.5, 29, 1.5, 0xfff0ff, 1);
    glow(411, 59.5, 3.5, 3.5, 0xfff0ff, .93);
}

static void accelerate(void) {
    // Put the site's chevron at the prompt, never underneath a long query.
    glow(36, 33, 157, 88, 0x8539ee, .29);
    for (int i = 0; i < 3; i++) {
        CGFloat x = 19 + 4 * i;
        NSPoint points[] = {{x, 20}, {x + 9, 20}, {x + 22, 33},
                            {x + 9, 46}, {x, 46}, {x + 13, 33}};
        NSBezierPath *beam = [NSBezierPath bezierPath];
        [beam appendBezierPathWithPoints:points count:6];
        [beam closePath];
        CGFloat alpha = .2 + i * i * .2;
        [[[NSGradient alloc] initWithStartingColor:ink(0xc79bff, alpha)
                                    endingColor:ink(0xfff6ff, alpha)] drawInBezierPath:beam angle:0];
    }
}

@implementation VenaBackdrop {
    NSImage *_header;
    VenaLook _headerLook;
}
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirty {
    NSRect b = self.bounds;
    NSBezierPath *shape = launcherShape(NSInsetRect(b, .5, .5), 17);
    BOOL quiet = launcherLook() == VenaEclipse;
    [ink(quiet ? 0x111017 : 0x0e0b17, 1) setFill]; [shape fill];
    [NSGraphicsContext saveGraphicsState];
    [shape addClip];
    NSRect header = NSMakeRect(0, 0, NSWidth(b), VenaHeaderHeight);
    if (!_header || _headerLook != launcherLook()) {
        // The panel changes height as you type, but its header never resizes.
        VenaLook look = _headerLook = launcherLook();
        _header = [NSImage imageWithSize:header.size flipped:YES drawingHandler:^BOOL(NSRect rect) {
            [ink(look == VenaEclipse ? 0x16151d : 0x151025, 1) setFill]; NSRectFill(rect);
            if (look == VenaAccelerate) {
                accelerate();
                return YES;
            }
            if (look == VenaOrbit) orbit();
            NSAffineTransform *flip = [NSAffineTransform transform];
            [flip translateXBy:0 yBy:NSHeight(rect)]; [flip scaleXBy:1 yBy:-1]; [flip concat];
            drawMark(NSMakeRect(20, 18, 30, 30), NO);
            return YES;
        }];
    }
    [_header drawInRect:header fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    CGFloat footerY = NSHeight(b) - VenaFooterHeight;
    [ink(quiet ? 0x16151d : 0x141020, 1) setFill]; NSRectFill(NSMakeRect(0, footerY, NSWidth(b), VenaFooterHeight));
    [ink(VenaLine, 1) setFill];
    NSRectFill(NSMakeRect(0, VenaHeaderHeight, NSWidth(b), .5));
    NSRectFill(NSMakeRect(0, footerY, NSWidth(b), .5));
    [NSGraphicsContext restoreGraphicsState];
    [ink(quiet ? 0x45414e : 0x55446e, 1) setStroke]; [shape stroke];
}
@end

@implementation VenaSelection
- (void)drawSelectionInRect:(NSRect)dirty {
    NSBezierPath *shape = launcherShape(NSInsetRect(self.bounds, .5, 1.5), 9);
    VenaLook look = launcherLook();
    if (look == VenaEclipse) {
        [ink(0x292633, 1) setFill]; [shape fill];
    } else {
        [[[NSGradient alloc] initWithStartingColor:ink(look == VenaOrbit ? 0x372455 : 0x442b68, 1)
                                    endingColor:ink(0x241b38, 1)] drawInBezierPath:shape angle:0];
        [ink(0xc79bff, .26) setStroke]; shape.lineWidth = .75; [shape stroke];
    }
    [ink(VenaAccent, 1) setFill];
    if (look == VenaAccelerate) {
        NSPoint tip[] = {{3, 18}, {5.5, 18}, {9.5, 22}, {5.5, 26}, {3, 26}, {7, 22}};
        NSBezierPath *arrow = [NSBezierPath bezierPath];
        [arrow appendBezierPathWithPoints:tip count:6]; [arrow fill];
    } else {
        NSRect light = NSMakeRect(3, 13, 2.5, NSHeight(self.bounds) - 26);
        [[NSBezierPath bezierPathWithRoundedRect:light xRadius:1.25 yRadius:1.25] fill];
    }
}
@end
