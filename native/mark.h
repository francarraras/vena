#pragma once
#import <AppKit/AppKit.h>

static inline NSColor *ink(unsigned rgb, CGFloat alpha) {
    return [NSColor colorWithSRGBRed:(rgb >> 16) / 255.0 green:((rgb >> 8) & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:alpha];
}

// Bottom-up unit space. The rear ribbon tucks under the rising blade at (35, 15).
static inline void drawMark(NSRect rect, BOOL monochrome) {
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *t = [NSAffineTransform transform];
    [t translateXBy:rect.origin.x yBy:rect.origin.y];
    [t scaleBy:rect.size.width / 100];
    [t concat];
    NSBezierPath *left = [NSBezierPath bezierPath];
    [left moveToPoint:NSMakePoint(0, 78)];
    [left lineToPoint:NSMakePoint(22, 78)];
    [left curveToPoint:NSMakePoint(33, 71) controlPoint1:NSMakePoint(28, 78) controlPoint2:NSMakePoint(30, 76)];
    [left lineToPoint:NSMakePoint(55, 30)];
    [left lineToPoint:NSMakePoint(44, 11)];
    [left curveToPoint:NSMakePoint(35, 15) controlPoint1:NSMakePoint(39, 11) controlPoint2:NSMakePoint(37, 11.4)];
    [left closePath];
    NSBezierPath *right = [NSBezierPath bezierPath];
    [right moveToPoint:NSMakePoint(35, 15)];
    [right lineToPoint:NSMakePoint(68, 81)];
    [right curveToPoint:NSMakePoint(82, 90) controlPoint1:NSMakePoint(71, 87) controlPoint2:NSMakePoint(75, 90)];
    [right lineToPoint:NSMakePoint(100, 90)];
    [right lineToPoint:NSMakePoint(64, 18)];
    [right curveToPoint:NSMakePoint(52, 10) controlPoint1:NSMakePoint(61, 12) controlPoint2:NSMakePoint(58, 10)];
    [right lineToPoint:NSMakePoint(44, 10)];
    [right curveToPoint:NSMakePoint(35, 15) controlPoint1:NSMakePoint(39, 10) controlPoint2:NSMakePoint(37, 11.4)];
    [right closePath];
    if (monochrome) {
        [left appendBezierPath:right];
        [NSColor.blackColor setFill];
        [left fill];
    } else {
        NSGradient *rear = [[NSGradient alloc] initWithColors:@[
            ink(0x4a1c7f, 1), ink(0x8042d5, 1), ink(0xc48aff, 1), ink(0xe2c6ff, 1)
        ]];
        [rear drawInBezierPath:left angle:130];
        NSGradient *blade = [[NSGradient alloc] initWithColors:@[
            ink(0x995be9, 1), ink(0xddc5ff, 1), ink(0xfffdff, 1)
        ]];
        [blade drawInBezierPath:right angle:62];

        // One long crease catches the light from the fold to the leading point.
        [right addClip];
        NSBezierPath *facet = [NSBezierPath bezierPath];
        [facet moveToPoint:NSMakePoint(35, 15)];
        [facet lineToPoint:NSMakePoint(100, 90)];
        [facet lineToPoint:NSMakePoint(100, 10)];
        [facet lineToPoint:NSMakePoint(35, 10)];
        [facet closePath];
        [[[NSGradient alloc] initWithColors:@[
            ink(0xf2e4ff, 0.32), ink(0xffffff, 0.8), ink(0xffffff, 1)
        ]] drawInBezierPath:facet angle:62];
    }
    [NSGraphicsContext restoreGraphicsState];
}
