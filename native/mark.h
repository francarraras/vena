#pragma once
#import <AppKit/AppKit.h>

static inline NSColor *ink(unsigned rgb, CGFloat alpha) {
    return [NSColor colorWithSRGBRed:(rgb >> 16) / 255.0 green:((rgb >> 8) & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:alpha];
}

// Unit coordinates are bottom-up. The two faces meet in a single folded tip.
static inline void drawMark(NSRect rect, BOOL monochrome) {
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *t = [NSAffineTransform transform];
    [t translateXBy:rect.origin.x yBy:rect.origin.y];
    [t scaleBy:rect.size.width / 100];
    [t concat];
    NSBezierPath *left = [NSBezierPath bezierPath];
    [left moveToPoint:NSMakePoint(1, 78)];
    [left lineToPoint:NSMakePoint(22, 78)];
    [left curveToPoint:NSMakePoint(35, 70) controlPoint1:NSMakePoint(29, 78) controlPoint2:NSMakePoint(32, 76)];
    [left lineToPoint:NSMakePoint(59, 23)];
    [left lineToPoint:NSMakePoint(43, 10)];
    [left curveToPoint:NSMakePoint(34, 16) controlPoint1:NSMakePoint(39, 10) controlPoint2:NSMakePoint(36, 12)];
    [left closePath];
    NSBezierPath *right = [NSBezierPath bezierPath];
    [right moveToPoint:NSMakePoint(35, 15)];
    [right lineToPoint:NSMakePoint(66, 81)];
    [right curveToPoint:NSMakePoint(80, 90) controlPoint1:NSMakePoint(69, 88) controlPoint2:NSMakePoint(73, 90)];
    [right lineToPoint:NSMakePoint(100, 90)];
    [right lineToPoint:NSMakePoint(64, 17)];
    [right curveToPoint:NSMakePoint(53, 10) controlPoint1:NSMakePoint(62, 12) controlPoint2:NSMakePoint(58, 10)];
    [right lineToPoint:NSMakePoint(43, 10)];
    [right curveToPoint:NSMakePoint(35, 15) controlPoint1:NSMakePoint(39, 10) controlPoint2:NSMakePoint(36, 12)];
    [right closePath];
    if (monochrome) {
        [NSColor.blackColor setFill]; [left fill]; [right fill];
    } else {
        [[[NSGradient alloc] initWithStartingColor:ink(0xc02f50, 1) endingColor:ink(0xff8d81, 1)] drawInBezierPath:left angle:110];
        [[[NSGradient alloc] initWithStartingColor:ink(0xff4462, 1) endingColor:ink(0xffab72, 1)] drawInBezierPath:right angle:62];
    }
    [NSGraphicsContext restoreGraphicsState];
}
