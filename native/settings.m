#import "settings.h"
#import "appearance.h"
#import "panel.h"
#import "shortcut.h"
#import "updates.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat width = 504, inset = 24, rowHeight = 43;

@interface SettingsView : NSView @end
@implementation SettingsView
- (BOOL)isFlipped { return YES; }
@end

// Each row is a single button. Keyboard focus never changes the active mark.
@interface ShortcutChoice : NSButton
@property(nonatomic, copy) NSArray<NSString *> *caps;
@end
@implementation ShortcutChoice
- (void)drawRect:(NSRect)dirty {
    BOOL active = [self.identifier isEqual:currentKey()];
    NSRect b = self.bounds;
    [ink(active ? 0x352550 : 0x201a2e, 1) setFill]; NSRectFill(b);
    if (self.cell.isHighlighted) { [ink(0xffffff, .08) setFill]; NSRectFillUsingOperation(b, NSCompositingOperationSourceOver); }
    NSColor *accent = ink(VenaAccent, 1);
    NSBezierPath *circle = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(15, 14, 15, 15)];
    [(active ? accent : ink(0x85858b, 1)) setStroke]; circle.lineWidth = 1.5; [circle stroke];
    if (active) {
        [accent setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(18.5, 17.5, 8, 8)] fill];
    }
    [self.title drawAtPoint:NSMakePoint(42, 13) withAttributes:@{
        NSFontAttributeName:[NSFont systemFontOfSize:14 weight:NSFontWeightMedium], NSForegroundColorAttributeName:ink(VenaPaper, 1)
    }];
    CGFloat right = NSWidth(b) - 13;
    for (NSString *key in self.caps.reverseObjectEnumerator) {
        NSDictionary *style = @{NSFontAttributeName:[NSFont systemFontOfSize:13 weight:NSFontWeightMedium],
                                NSForegroundColorAttributeName:active ? accent : ink(VenaPaper, 1)};
        NSSize size = [key sizeWithAttributes:style];
        CGFloat w = MAX(25, ceil(size.width) + 14);
        NSRect cap = NSMakeRect(right - w, 10, w, 23);
        [ink(0xffffff, .09) setFill]; [[NSBezierPath bezierPathWithRoundedRect:cap xRadius:5 yRadius:5] fill];
        [key drawAtPoint:NSMakePoint(round(NSMidX(cap) - size.width / 2), round(NSMidY(cap) - size.height / 2)) withAttributes:style];
        right -= w + 4;
    }
    if (self.tag) {
        [ink(0xffffff, .08) setFill]; NSRectFillUsingOperation(NSMakeRect(14, 0, NSWidth(b) - 28, .5), NSCompositingOperationSourceOver);
    }
}
@end

@implementation VenaSettings {
    NSTextField *_active, *_notice, *_historyDetail;
    NSButton *_record, *_keyboard, *_clear, *_done;
    NSSwitch *_remember;
    NSView *_choices, *_appearance, *_updates, *_history;
    NSString *_message;
    BOOL _warning, _showKeyboard;
}

- (NSTextField *)label:(NSString *)text in:(NSView *)parent frame:(NSRect)frame size:(CGFloat)size secondary:(BOOL)secondary {
    NSTextField *label = [NSTextField labelWithString:text];
    label.frame = frame;
    label.font = [NSFont systemFontOfSize:size weight:secondary ? NSFontWeightRegular : NSFontWeightSemibold];
    label.textColor = ink(secondary ? VenaTone : VenaPaper, 1);
    [parent addSubview:label];
    return label;
}

- (NSButton *)button:(NSString *)title action:(SEL)action in:(NSView *)parent frame:(NSRect)frame {
    NSButton *button = [NSButton buttonWithTitle:title target:self action:action];
    button.frame = frame;
    [parent addSubview:button];
    return button;
}

- (NSView *)section:(CGFloat)height {
    SettingsView *section = [[SettingsView alloc] initWithFrame:NSMakeRect(0, 0, width, height)];
    NSBox *line = [[NSBox alloc] initWithFrame:NSMakeRect(inset, 0, width - 2 * inset, 1)];
    line.boxType = NSBoxSeparator;
    [section addSubview:line];
    [self.contentView addSubview:section];
    return section;
}

- (instancetype)init {
    NSRect bounds = NSMakeRect(0, 0, width, 494);
    if (!(self = [super initWithContentRect:bounds styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO])) return nil;
    self.title = @"Vena Settings";
    self.releasedWhenClosed = NO;
    self.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.titlebarAppearsTransparent = YES;
    self.backgroundColor = ink(0x141020, 1);
    SettingsView *view = [[SettingsView alloc] initWithFrame:bounds];
    self.contentView = view;
    NSImageView *logo = [NSImageView imageViewWithImage:[NSImage imageWithSize:NSMakeSize(40, 40) flipped:NO drawingHandler:^BOOL(NSRect r) {
        drawMark(r, NO); return YES;
    }]];
    logo.frame = NSMakeRect(inset, 20, 40, 40);
    [view addSubview:logo];
    [self label:@"Active shortcut" in:view frame:NSMakeRect(76, 16, 220, 17) size:12 secondary:YES];
    _active = [self label:@"" in:view frame:NSMakeRect(76, 33, 258, 27) size:19 secondary:NO];
    _active.identifier = @"active";
    _record = [self button:@"Record Shortcut…" action:@selector(record:) in:view frame:NSMakeRect(339, 23, 146, 32)];
    _record.identifier = @"record";

    NSArray *keys = @[@"command", @"option", @"control", @"v"];
    _choices = [[SettingsView alloc] initWithFrame:NSMakeRect(inset, 78, width - 2 * inset, keys.count * rowHeight)];
    _choices.wantsLayer = YES;
    _choices.layer.cornerRadius = 12;
    _choices.layer.masksToBounds = YES;
    [view addSubview:_choices];
    for (NSString *key in keys) {
        NSInteger i = _choices.subviews.count;
        ShortcutChoice *choice = [[ShortcutChoice alloc] initWithFrame:NSMakeRect(0, i * rowHeight, NSWidth(_choices.bounds), rowHeight)];
        choice.bordered = NO; choice.tag = i;
        choice.identifier = key;
        choice.title = shortcutName(key);
        choice.caps = [shortcutTitle(key) componentsSeparatedByString:@" "];
        choice.target = self; choice.action = @selector(choose:);
        [_choices addSubview:choice];
    }
    _notice = [NSTextField wrappingLabelWithString:@""];
    _notice.identifier = @"notice";
    _notice.font = [NSFont systemFontOfSize:12.5];
    [view addSubview:_notice];
    _keyboard = [self button:@"Open Keyboard Settings…" action:@selector(openKeyboard:) in:view frame:NSMakeRect(inset - 5, 0, 192, 31)];

    _appearance = [self section:54];
    [self label:@"Appearance" in:_appearance frame:NSMakeRect(inset, 18, 130, 19) size:14 secondary:NO];
    NSSegmentedControl *looks = [NSSegmentedControl segmentedControlWithLabels:@[@"Orbit", @"Accelerate", @"Eclipse"]
        trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(chooseLook:)];
    looks.identifier = @"appearance";
    looks.accessibilityLabel = @"Appearance";
    looks.toolTip = @"In the launcher, use ⌘1 for Orbit, ⌘2 for Accelerate or ⌘3 for Eclipse.";
    looks.frame = NSMakeRect(width - inset - 288, 12, 288, 30);
    looks.selectedSegmentBezelColor = ink(0x7941bf, 1);
    looks.selectedSegment = launcherLook();
    [_appearance addSubview:looks];

    _updates = [self section:70];
    [self label:@"Software Updates" in:_updates frame:NSMakeRect(inset, 17, 250, 19) size:14 secondary:NO];
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    NSString *version = info[@"CFBundleShortVersionString"];
    NSString *detail = version ? [NSString stringWithFormat:@"Vena %@ (build %@)", version, info[@"CFBundleVersion"]] : @"Updates require Vena.app";
    [self label:detail in:_updates frame:NSMakeRect(inset, 38, 250, 18) size:12.5 secondary:YES];
    NSButton *check = updateButton();
    check.frame = NSMakeRect(width - inset - 161, 20, 166, 32);
    [_updates addSubview:check];

    _history = [self section:121];
    [self label:@"Remember recent launches" in:_history frame:NSMakeRect(inset, 17, 360, 19) size:14 secondary:NO];
    _historyDetail = [self label:@"" in:_history frame:NSMakeRect(inset, 38, 396, 18) size:12.5 secondary:YES];
    _remember = [[NSSwitch alloc] initWithFrame:NSMakeRect(width - inset - 40, 21, 40, 26)];
    _remember.accessibilityLabel = @"Remember recent launches";
    _remember.target = self; _remember.action = @selector(history:);
    [_history addSubview:_remember];
    _clear = [self button:@"Clear History…" action:@selector(history:) in:_history frame:NSMakeRect(inset - 5, 69, 124, 32)];
    _done = [self button:@"Done" action:@selector(performClose:) in:_history frame:NSMakeRect(width - inset - 80, 69, 85, 32)];
    _done.identifier = @"done";
    _done.bezelColor = ink(0x7941bf, 1);
    _done.keyEquivalent = @"\r";
    return self;
}

- (void)showMessage:(NSString *)message warning:(BOOL)warning keyboard:(BOOL)keyboard {
    _notice.stringValue = message;
    _notice.textColor = ink(warning ? 0xffbcaa : VenaTone, 1);
    CGFloat w = width - 2 * inset;
    CGFloat h = ceil([_notice.cell cellSizeForBounds:NSMakeRect(0, 0, w, CGFLOAT_MAX)].height);
    _notice.frame = NSMakeRect(inset, NSMaxY(_choices.frame) + 12, w, h);
    CGFloat y = NSMaxY(_notice.frame);
    _keyboard.hidden = !keyboard;
    if (keyboard) {
        [_keyboard setFrameOrigin:NSMakePoint(inset - 5, y + 6)];
        y = NSMaxY(_keyboard.frame);
    }
    [_appearance setFrameOrigin:NSMakePoint(0, y + 18)];
    [_updates setFrameOrigin:NSMakePoint(0, NSMaxY(_appearance.frame))];
    [_history setFrameOrigin:NSMakePoint(0, NSMaxY(_updates.frame))];
    // A longer warning must not move a different shortcut under the pointer.
    NSRect frame = [self frameRectForContentRect:NSMakeRect(0, 0, width, NSMaxY(_history.frame))];
    frame.origin = NSMakePoint(NSMinX(self.frame), NSMaxY(self.frame) - NSHeight(frame));
    if (!NSEqualRects(frame, self.frame)) [self setFrame:frame display:self.visible];
    if (warning && self.visible) {
        NSAccessibilityPostNotificationWithUserInfo(self, NSAccessibilityAnnouncementRequestedNotification,
            @{NSAccessibilityAnnouncementKey:message, NSAccessibilityPriorityKey:@(NSAccessibilityPriorityHigh)});
    }
}

- (void)stopRecording {
    _recording = NO;
    _record.title = @"Record Shortcut…";
    [self showMessage:_message warning:_warning keyboard:_showKeyboard];
}

- (void)displaySettings:(NSDictionary *)model {
    NSString *current = currentKey(), *saved = model[@"shortcut"];
    _active.stringValue = shortcutName(current);
    _active.font = [NSFont systemFontOfSize:19 weight:NSFontWeightSemibold];
    if (_active.fittingSize.width > NSWidth(_active.frame)) _active.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
    _active.toolTip = _active.stringValue;
    for (ShortcutChoice *choice in _choices.subviews) {
        choice.accessibilityLabel = [choice.identifier isEqual:current] ? [choice.title stringByAppendingString:@", active"] : choice.title;
        choice.needsDisplay = YES;
    }
    _message = model[@"notice"];
    if (!_message.length && ![current isEqual:saved]) {
        _message = [NSString stringWithFormat:@"Your saved shortcut (%@) is unavailable. Choose another or try it again.", shortcutTitle(saved)];
    }
    _warning = _message.length > 0;
    _showKeyboard = [_message containsString:@"Keyboard Shortcuts"];
    if (!_warning) _message = [current isEqual:@"command"] ? @"Press either Command key with Space to show or hide Vena." : @"Choose a shortcut to show or hide Vena from any app.";
    [self stopRecording];
    BOOL paused = [model[@"paused"] boolValue];
    _remember.state = paused ? NSControlStateValueOff : NSControlStateValueOn;
    _historyDetail.stringValue = paused ? @"Vena isn’t saving new launches." : @"Keep up to 12 recent apps and workspaces on this Mac.";
    _clear.enabled = [model[@"recent"] integerValue] > 0;
    if (!self.visible) {
        NSRect visible = launcherScreen().visibleFrame;
        [self setFrameOrigin:NSMakePoint(round(NSMidX(visible) - NSWidth(self.frame) / 2),
                                         round(NSMidY(visible) - NSHeight(self.frame) / 2))];
    }
    if (NSApp.hidden) [NSApp unhideWithoutActivation];
    [NSApp activate];
    [self makeKeyAndOrderFront:nil];
    [self displayIfNeeded];
}

- (void)chooseLook:(NSSegmentedControl *)sender {
    if (_recording) [self stopRecording];
    setLauncherLook(sender.selectedSegment);
}
- (void)choose:(NSButton *)button { enqueuePreference(button.identifier); }
- (void)recordCurrentShortcut { enqueuePreference(currentKey()); }
- (void)record:(id)sender {
    if (_recording) { [self stopRecording]; return; }
    _recording = YES;
    _record.title = @"Cancel";
    [self showMessage:@"Press a shortcut like ⌃ ⌥ B, or Esc to cancel. For ⌘ Space, choose Command + Space above." warning:NO keyboard:NO];
}
- (void)sendEvent:(NSEvent *)event {
    if (event.type == NSEventTypeKeyDown && !self.attachedSheet) {
        if (event.keyCode == kVK_Escape) {
            if (_recording) [self stopRecording]; else [self close];
            return;
        }
        if (_recording) {
            if (event.isARepeat) return;
            NSString *key = recordedShortcut(event);
            if (key) enqueuePreference(key);
            else [self showMessage:@"Use Space with Command, Control or Option. For a letter or number, hold at least two of those keys. Esc cancels." warning:YES keyboard:NO];
            return;
        }
        NSEventModifierFlags mask = NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift;
        if ((event.modifierFlags & mask) == NSEventModifierFlagCommand) {
            NSString *key = event.charactersIgnoringModifiers.lowercaseString;
            if ([key isEqual:@"w"]) { [self close]; return; }
            if ([key isEqual:@"q"]) { enqueue(@"quit"); return; }
        }
    }
    [super sendEvent:event];
}
- (void)openKeyboard:(id)sender {
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.Keyboard-Settings.extension?Shortcuts"]];
}
- (void)history:(id)sender {
    if (_recording) [self stopRecording];
    BOOL toggle = sender == _remember;
    NSString *op = toggle ? @"history" : @"clear";
    if (toggle) _remember.state = _remember.state == NSControlStateValueOn ? NSControlStateValueOff : NSControlStateValueOn;
    if (!_clear.enabled) { enqueuePreference(op); return; }
    NSAlert *alert = [NSAlert new];
    alert.messageText = toggle ? @"Stop remembering launches and clear history?" : @"Clear recent launches?";
    alert.informativeText = @"This removes the list of recent launches. Your files, pins and workspaces won’t change.";
    [alert addButtonWithTitle:@"Cancel"];
    [alert addButtonWithTitle:toggle ? @"Clear and Stop" : @"Clear History"].hasDestructiveAction = YES;
    [alert beginSheetModalForWindow:self completionHandler:^(NSModalResponse result) {
        if (result == NSAlertSecondButtonReturn) enqueuePreference(op);
    }];
}
@end
