#pragma once
#import <AppKit/AppKit.h>

BOOL beginPanel(NSString *shortcut);
NSScreen *launcherScreen(void);
void enqueuePreference(NSString *value);
void dismissPanel(void);
void enqueue(NSString *name);
void enqueueRemoval(NSUInteger index);
NSDictionary *nextEvent(void);
void stopSearch(void);
