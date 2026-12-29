#import "mark.h"

int main(int argc, const char **argv) {
    if (argc != 2) return 1;
    for (int size = 16; size <= 512; size *= 2) {
        if (size == 64) continue;
        for (int scale = 1; scale <= 2; scale++) @autoreleasepool {
            int n = size * scale;
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:n pixelsHigh:n bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            [NSGraphicsContext saveGraphicsState];
            NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
            NSAffineTransform *t = [NSAffineTransform transform];
            [t scaleBy:n / 1024.0]; [t concat];
            NSBezierPath *tile = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(100, 100, 824, 824) xRadius:186 yRadius:186];
            [[[NSGradient alloc] initWithStartingColor:ink(0x101016, 1) endingColor:ink(0x353039, 1)] drawInBezierPath:tile angle:78];
            [ink(0x5c515b, 1) setStroke]; tile.lineWidth = 5; [tile stroke];
            drawMark(NSMakeRect(217, 206, 590, 590), NO);
            [NSGraphicsContext restoreGraphicsState];
            NSString *name = [NSString stringWithFormat:@"%s/icon_%dx%d%@.png", argv[1], size, size, scale == 1 ? @"" : @"@2x"];
            if (![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:name atomically:YES]) return 1;
        }
    }
    return 0;
}
