#pragma once
#import <AppKit/AppKit.h>

// A real button with a drawn shortcut, not a second, inert control.
@interface VenaKeyButton : NSButton
+ (instancetype)on:(NSView *)parent target:(id)target action:(SEL)action;
- (void)label:(NSString *)label key:(NSString *)key accent:(BOOL)accent;
- (CGFloat)placeBefore:(CGFloat)right at:(CGFloat)y;
@end

@interface VenaStackBar : NSView
- (void)showPaths:(NSArray<NSString *> *)paths total:(NSUInteger)count;
@end
