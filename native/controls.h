#pragma once
#import <AppKit/AppKit.h>

@interface VenaButton : NSButton
@property(nonatomic, readonly) BOOL hovered;
@end

// A real button with a drawn shortcut, not a second, inert control.
@interface VenaKeyButton : VenaButton
+ (instancetype)on:(NSView *)parent target:(id)target action:(SEL)action;
- (void)label:(NSString *)label key:(NSString *)key accent:(BOOL)accent;
- (CGFloat)placeBefore:(CGFloat)right at:(CGFloat)y;
@end

@interface VenaStackTips : NSView
- (instancetype)initWithFrame:(NSRect)frame target:(id)target action:(SEL)action;
- (BOOL)showStepForCount:(NSUInteger)count;
- (void)announce;
@end

@interface VenaStackBar : NSView
- (void)showPaths:(NSArray<NSString *> *)paths total:(NSUInteger)count;
@end
