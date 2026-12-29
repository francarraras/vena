#import "mark.h"

static void drawIcon(CGFloat scale) {
    NSAffineTransform *t = [NSAffineTransform transform];
    [t scaleBy:scale];
    [t concat];

    // Ease the corners into the long flats of the macOS tile.
    NSBezierPath *tile = [NSBezierPath bezierPath];
    [tile moveToPoint:NSMakePoint(340, 100)];
    [tile lineToPoint:NSMakePoint(684, 100)];
    [tile curveToPoint:NSMakePoint(924, 340) controlPoint1:NSMakePoint(859, 100) controlPoint2:NSMakePoint(924, 165)];
    [tile lineToPoint:NSMakePoint(924, 684)];
    [tile curveToPoint:NSMakePoint(684, 924) controlPoint1:NSMakePoint(924, 859) controlPoint2:NSMakePoint(859, 924)];
    [tile lineToPoint:NSMakePoint(340, 924)];
    [tile curveToPoint:NSMakePoint(100, 684) controlPoint1:NSMakePoint(165, 924) controlPoint2:NSMakePoint(100, 859)];
    [tile lineToPoint:NSMakePoint(100, 340)];
    [tile curveToPoint:NSMakePoint(340, 100) controlPoint1:NSMakePoint(100, 165) controlPoint2:NSMakePoint(165, 100)];
    [tile closePath];

    [NSGraphicsContext saveGraphicsState];
    NSShadow *shadow = [NSShadow new];
    shadow.shadowColor = ink(0x000000, 0.32);
    shadow.shadowBlurRadius = 24 * scale;
    shadow.shadowOffset = NSMakeSize(0, -12 * scale);
    [shadow set];
    [ink(0x0c0815, 1) setFill];
    [tile fill];
    [NSGraphicsContext restoreGraphicsState];

    [NSGraphicsContext saveGraphicsState];
    [tile addClip];
    [[[NSGradient alloc] initWithStartingColor:ink(0x0a0712, 1) endingColor:ink(0x2e1f45, 1)]
        drawFromPoint:NSMakePoint(430, 100) toPoint:NSMakePoint(690, 924) options:NSGradientDrawsBeforeStartingLocation | NSGradientDrawsAfterEndingLocation];
    NSPoint fold = NSMakePoint(445, 295);
    [[[NSGradient alloc] initWithColors:@[ink(0x993bff, 0.34), ink(0x7a26d9, 0.13), ink(0x7a26d9, 0)]]
        drawFromCenter:fold radius:0 toCenter:fold radius:420 options:0];
    NSPoint tip = NSMakePoint(743, 740);
    [[[NSGradient alloc] initWithStartingColor:ink(0xd9b9ff, 0.18) endingColor:ink(0xc79bff, 0)]
        drawFromCenter:tip radius:0 toCenter:tip radius:365 options:0];
    [ink(0xe2c6ff, 0.23) setStroke];
    tile.lineWidth = 8;
    [tile stroke];
    [NSGraphicsContext restoreGraphicsState];

    drawMark(NSMakeRect(212, 202, 600, 600), NO);
}

static NSBitmapImageRep *bitmap(int n, int bits) {
    return [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:n pixelsHigh:n
        bitsPerSample:bits samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace
        bitmapFormat:bits == 16 ? NSBitmapFormatSixteenBitLittleEndian : 0 bytesPerRow:0 bitsPerPixel:0];
}

int main(int argc, const char **argv) {
    if (argc != 2) return 1;
    for (int size = 16; size <= 512; size *= 2) {
        if (size == 64) continue;
        for (int scale = 1; scale <= 2; scale++) @autoreleasepool {
            int n = size * scale;
            // Composite before rounding to 8 bits. Dithering every gradient
            // separately adds noise that dominates the size of the icon file.
            NSBitmapImageRep *canvas = bitmap(n, 16);
            [NSGraphicsContext saveGraphicsState];
            NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:canvas];
            drawIcon(n / 1024.0);
            NSBitmapImageRep *rep = bitmap(n, 8);
            NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
            [canvas drawInRect:NSMakeRect(0, 0, n, n)];
            [NSGraphicsContext restoreGraphicsState];
            NSString *name = [NSString stringWithFormat:@"%s/icon_%dx%d%@.png", argv[1], size, size, scale == 1 ? @"" : @"@2x"];
            if (![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:name atomically:YES]) return 1;
        }
    }
    return 0;
}
