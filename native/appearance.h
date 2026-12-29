#pragma once
#import "mark.h"

typedef NS_ENUM(NSInteger, VenaLook) { VenaOrbit, VenaAccelerate, VenaEclipse };
VenaLook launcherLook(void);
void setLauncherLook(VenaLook look);

enum {
    VenaHeaderHeight = 66, VenaFooterHeight = 48,
    VenaInk = 0x08060f, VenaPaper = 0xf3f0f9, VenaTone = 0xb9add0,
    VenaAccent = 0xd9a6ff, VenaWash = 0xe2c6ff, VenaLine = 0x332d43
};

// Panel and controls use flipped coordinates (top left origin).
NSBezierPath *launcherShape(NSRect rect, CGFloat radius);

@interface VenaBackdrop : NSView @end
@interface VenaSelection : NSTableRowView @end
