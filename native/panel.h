#pragma once
#import <AppKit/AppKit.h>

BOOL beginPanel(NSString *shortcut);
BOOL bindKey(NSString *key);
NSString *currentKey(void);
void dismissPanel(void);
void enqueue(NSString *name);
NSDictionary *nextEvent(void);
void stopSearch(void);
