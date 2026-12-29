#pragma once
#import <AppKit/AppKit.h>

@interface VenaSettings : NSWindow
@property(nonatomic, readonly) BOOL recording;
- (void)displaySettings:(NSDictionary *)model;
- (void)recordCurrentShortcut;
@end
