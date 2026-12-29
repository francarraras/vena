#import "panel.h"
#import "controls.h"
#import "mark.h"
#import "settings.h"
#import "shortcut.h"
#import "updates.h"
#import <Carbon/Carbon.h>
#import <QuartzCore/QuartzCore.h>

static const CGFloat width = 656, top = 94, rowHeight = 44, footer = 52, stackHeight = 50;
static const NSInteger maxRows = 8;
static NSPanel *panel;
static NSStatusItem *status;
static NSTextField *field, *heading, *position, *empty, *hint;
static VenaKeyButton *files, *primary, *secondary, *guide, *stage;
static VenaStackBar *stackBar;
static NSScrollView *scroll;
static NSTableView *table;
static NSDictionary *page;
static NSArray<NSDictionary *> *rows;
static NSMutableArray *events;
static BOOL showing;
static NSButton *gear;
static VenaSettings *settings;
static NSString *shortcutLabel;
static NSCache<NSString *, NSImage *> *appIcons;
static BOOL rendering;

static NSTextField *label(NSRect frame, CGFloat size, NSFontWeight weight, unsigned color) {
    NSTextField *l = [NSTextField labelWithString:@""];
    l.frame = frame;
    l.font = [NSFont systemFontOfSize:size weight:weight];
    l.textColor = ink(color, 1);
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    l.maximumNumberOfLines = 1;
    return l;
}

static void updateMenuShortcut(void) {
    shortcutLabel = shortcutTitle(currentKey());
    [status.menu itemAtIndex:0].title = [@"Show Vena      " stringByAppendingString:shortcutLabel];
}

@interface VenaBackdrop : NSView @end
@implementation VenaBackdrop
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirty {
    NSRect b = self.bounds;
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(b, .5, .5) xRadius:17 yRadius:17];
    [ink(0x161617, 1) setFill]; [shape fill];
    [NSGraphicsContext saveGraphicsState];
    [shape addClip];
    [ink(0x1b1b1d, 1) setFill]; NSRectFill(NSMakeRect(0, 0, width, 62));
    [ink(0x353537, 1) setFill];
    NSRectFill(NSMakeRect(0, 62, width, .5));
    NSRectFill(NSMakeRect(0, NSHeight(b) - 45, width, .5));
    [NSGraphicsContext restoreGraphicsState];
    [ink(0xffffff, .18) setStroke]; [shape stroke];

    // Two staggered banks of dots, a pocket-size rendering of the folded V.
    NSBezierPath *dots = [NSBezierPath bezierPath];
    for (int row = 0; row < 10; row++) {
        int left = row / 2, right = 10 - (row + 1) / 2;
        for (int x = 0; x < 13; x++) {
            if ((row && x >= left && x < left + 3) || (x >= right && x < right + 3)) {
                [dots appendBezierPathWithOvalInRect:NSMakeRect(19 + x * 2.5, 19 + row * 2.5, 2, 2)];
            }
        }
    }
    [[[NSGradient alloc] initWithStartingColor:ink(0xff5264, 1) endingColor:ink(0xffac77, 1)] drawInBezierPath:dots angle:-32];
}
@end

@interface VenaSelection : NSTableRowView @end
@implementation VenaSelection
- (void)drawSelectionInRect:(NSRect)dirty {
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0, 1) xRadius:9 yRadius:9];
    [ink(0x2c2b2e, 1) setFill]; [shape fill];
    [ink(0xff896f, 1) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(0, 12, 3, NSHeight(self.bounds) - 24) xRadius:1.5 yRadius:1.5] fill];
}
@end

// Blood sends Unicode scalar positions. AppKit ranges count UTF-16 code units;
// color the complete composed character, even for marks and surrogate pairs.
static NSAttributedString *markedTitle(NSString *title, NSArray<NSNumber *> *positions, NSFont *font) {
    NSMutableAttributedString *styled = [[NSMutableAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName:font, NSForegroundColorAttributeName:ink(0xf4f3f2, 1)
    }];
    NSDictionary *mark = @{NSForegroundColorAttributeName:ink(0xff9b81, 1),
                            NSFontAttributeName:[NSFont systemFontOfSize:font.pointSize weight:NSFontWeightSemibold]};
    NSUInteger character = 0, next = 0;
    for (NSUInteger i = 0; i < title.length && next < positions.count; character++) {
        if (character == positions[next].unsignedIntegerValue) {
            [styled addAttributes:mark range:[title rangeOfComposedCharacterSequenceAtIndex:i]];
            next++;
        }
        i += CFStringIsSurrogateHighCharacter([title characterAtIndex:i]) ? 2 : 1;
    }
    return styled;
}

@interface VenaCell : NSTableCellView
@property(nonatomic) NSImageView *icon, *flag;
@property(nonatomic) NSTextField *name, *detail, *alias;
@property(nonatomic) NSArray<NSNumber *> *marks;
@end
@implementation VenaCell
- (BOOL)isFlipped { return YES; }
- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _icon = [[NSImageView alloc] initWithFrame:NSMakeRect(12, 8, 28, 28)];
        _icon.wantsLayer = YES;
        _icon.layer.cornerRadius = 7;
        _flag = [[NSImageView alloc] initWithFrame:NSZeroRect];
        _name = label(NSZeroRect, 15, NSFontWeightMedium, 0xf4f3f2);
        _alias = label(NSZeroRect, 12, NSFontWeightMedium, 0xffa58f);
        _detail = label(NSZeroRect, 12.5, NSFontWeightRegular, 0xaaa9ae);
        _detail.alignment = NSTextAlignmentRight;
        for (NSView *v in @[_icon, _flag, _name, _alias, _detail]) [self addSubview:v];
    }
    return self;
}
- (void)configure:(NSDictionary *)item marks:(NSArray<NSNumber *> *)marks {
    if ([self.objectValue isEqual:item] && [_marks isEqualToArray:marks]) return;
    self.objectValue = item;
    _marks = marks;
    NSString *kind = item[@"kind"], *symbol = item[@"symbol"], *note = item[@"note"];
    BOOL staged = [item[@"staged"] boolValue], pinned = [item[@"pinned"] boolValue];
    if (symbol.length) {
        unsigned color = [kind isEqual:@"workspace"] ? 0xff9c84 : [kind isEqual:@"calculator"] ? 0x87e2c1 : [kind isEqual:@"setting"] ? 0xaac8eb : 0xd6d4d6;
        NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil] ?: [NSImage imageWithSystemSymbolName:@"command" accessibilityDescription:nil];
        _icon.image = [image imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:14 weight:NSFontWeightMedium]];
        _icon.imageScaling = NSImageScaleNone;
        _icon.contentTintColor = ink(color, 1);
        _icon.layer.backgroundColor = ink(color, .13).CGColor;
    } else {
        _icon.imageScaling = NSImageScaleProportionallyUpOrDown;
        _icon.contentTintColor = nil;
        _icon.layer.backgroundColor = nil;
        NSString *path = item[@"target"];
        if ([kind isEqual:@"app"]) {
            NSImage *image = [appIcons objectForKey:path];
            if (!image) {
                image = [NSWorkspace.sharedWorkspace iconForFile:path];
                [appIcons setObject:image forKey:path];
            }
            _icon.image = image;
        } else {
            _icon.image = [NSWorkspace.sharedWorkspace iconForFile:path];
        }
    }
    BOOL answer = [kind isEqual:@"calculator"];
    _name.font = answer ? [NSFont monospacedDigitSystemFontOfSize:18 weight:NSFontWeightMedium] : [NSFont systemFontOfSize:15 weight:NSFontWeightMedium];
    _name.textColor = ink(0xf4f3f2, 1);
    if (marks.count) _name.attributedStringValue = markedTitle(item[@"title"], marks, _name.font);
    else _name.stringValue = item[@"title"];
    _alias.stringValue = item[@"alias"];
    _detail.stringValue = note.length || [kind isEqual:@"action"] ? note : [kind isEqual:@"setting"] ? @"System Settings" : kind.capitalizedString;
    _detail.toolTip = symbol.length ? nil : item[@"target"];
    _flag.hidden = !staged && !pinned;
    if (!_flag.hidden) {
        _flag.image = [NSImage imageWithSystemSymbolName:staged ? @"checkmark.circle.fill" : @"pin.fill" accessibilityDescription:staged ? @"Staged" : @"Pinned"];
        _flag.contentTintColor = ink(staged ? 0x86dfbb : 0xff9c87, 1);
    }
    CGFloat w = MIN(180, _detail.fittingSize.width + 4), end = NSWidth(self.bounds) - 15 - w;
    _detail.frame = NSMakeRect(end, 14, w, 18);
    _flag.frame = NSMakeRect(end - 25, 14, 16, 16);
    CGFloat n = end - 69 - (_flag.hidden ? 0 : 25);
    _alias.hidden = !_alias.stringValue.length;
    if (!_alias.hidden) {
        CGFloat a = MIN(110, _alias.fittingSize.width + 5);
        n = MIN(n - a, _name.fittingSize.width + 4);
        _alias.frame = NSMakeRect(59 + n, 14, a, 17);
    }
    _name.frame = NSMakeRect(51, answer ? 10.5 : 12, n, answer ? 24 : 21);
    _name.toolTip = _name.stringValue;
    NSString *flag = staged ? ([kind isEqual:@"action"] ? @", active" : @", in stack") : pinned ? @", pinned" : @"";
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@%@", _name.stringValue, _detail.stringValue, flag];
}
@end

static void choose(NSInteger i) {
    if (!rows.count) return;
    NSInteger n = (NSInteger)rows.count;
    i = (i % n + n) % n;
    if (table.selectedRow != i) [table selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];
    [table scrollRowToVisible:i];
}

static void footerContent(void) {
    NSInteger i = table.selectedRow;
    NSDictionary *item = i >= 0 && i < (NSInteger)rows.count ? rows[i] : nil;
    NSString *kind = item[@"kind"], *tool = page[@"tool"], *message = page[@"notice"];
    BOOL root = [tool isEqual:@"Actions"], editor = [tool hasPrefix:@"Save"];
    BOOL building = [page[@"building"] boolValue], stacked = [item[@"staged"] boolValue];
    BOOL local = [item[@"target"] hasPrefix:@"/"];
    NSString *verb = editor ? tool : !root ? @"Select" : building ? (stacked ? @"Remove" : @"Add") :
        [kind isEqual:@"calculator"] ? @"Copy" : [kind isEqual:@"command"] ? @"Run" : @"Open";
    primary.hidden = !item && !editor;
    secondary.hidden = root && (!item || [kind isEqual:@"calculator"]);
    stage.hidden = !root || !local || building;
    [primary label:verb key:@"↩" accent:!stackBar];
    [secondary label:root ? @"Actions" : @"Back" key:root ? @"⌘ K" : @"esc" accent:NO];
    [stage label:stacked ? @"Unstack" : @"Stack" key:@"tab" accent:NO];
    CGFloat y = NSHeight(panel.contentView.bounds) - 37;
    CGFloat right = [primary placeBefore:width - 14 at:y];
    right = [secondary placeBefore:right at:y];
    right = [stage placeBefore:right at:y];
    position.stringValue = rows.count > 1 ? [NSString stringWithFormat:@"%02ld / %02lu", (long)i + 1, (unsigned long)rows.count] : @"";
    hint.textColor = ink(message.length ? 0xffaa90 : 0xbab8bd, 1);
    if (!message.length) message = page[@"hint"];
    if (!message.length && root && field.stringValue.length && local) message = [item[@"target"] stringByAbbreviatingWithTildeInPath];
    if (!message.length && root && !item && ![page[@"file_search"] boolValue]) message = @"Try ⌘ F to search files";
    if (!message.length && root && stackBar) message = @"⌫  Remove last item";
    hint.frame = NSMakeRect(19, y + 7, right - 27, 19);
    hint.stringValue = message ?: @"";
    hint.toolTip = message;
    guide.hidden = message.length > 0 || !root;
    if (!guide.hidden) {
        [guide label:[NSString stringWithFormat:@"%@   ·   Shortcuts", shortcutLabel] key:@"?" accent:NO];
        [guide setFrameOrigin:NSMakePoint(14, y)];
    }
}

@interface VenaPanel : NSPanel @end
@implementation VenaPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (void)sendEvent:(NSEvent *)e {
    if (e.type == NSEventTypeKeyDown && ![(NSTextView *)field.currentEditor hasMarkedText]) {
        BOOL cmd = (e.modifierFlags & NSEventModifierFlagCommand) != 0;
        NSString *ch = e.charactersIgnoringModifiers.lowercaseString, *op = nil;
        if (e.keyCode == kVK_UpArrow || e.keyCode == kVK_DownArrow) {
            choose(table.selectedRow + (e.keyCode == kVK_UpArrow ? -1 : 1)); return;
        }
        if (e.keyCode == kVK_Escape) op = @"back";
        else if (e.keyCode == kVK_Return || e.keyCode == kVK_ANSI_KeypadEnter) {
            if (e.isARepeat) return;
            op = cmd ? @"reveal" : (e.modifierFlags & NSEventModifierFlagShift) && [page[@"tool"] isEqual:@"Actions"] ? @"open-stack" : @"open";
        } else if (e.keyCode == kVK_Delete && !field.stringValue.length && stackBar && !cmd) {
            if (e.isARepeat) return;
            op = @"unstack";
        } else if (e.keyCode == kVK_Tab && !cmd) {
            if (e.isARepeat) return;
            op = @"stage";
        }
        else if (cmd && e.keyCode == kVK_RightArrow && [page[@"tool"] isEqual:@"Actions"] && table.selectedRow >= 0 && [rows[table.selectedRow][@"kind"] isEqual:@"folder"]) op = @"browse";
        else if (cmd && [ch isEqual:@"c"] && (e.modifierFlags & NSEventModifierFlagShift)) op = @"copy";
        else if (cmd) op = @{@",":@"settings", @"k":@"actions", @"p":@"pin", @"s":@"save", @"f":@"files", @"q":@"quit", @"w":@"back"}[ch];
        if (op) { enqueue(op); return; }
    }
    [super sendEvent:e];
}
@end

static void requestPanel(NSString *op) {
    if (settings) {
        if (settings.attachedSheet) return;
        [settings close];
        if (showing && [op isEqual:@"show"]) return; // Closing Settings resumes the suspended search.
    }
    enqueue(op);
}

@interface VenaHost : NSObject <NSApplicationDelegate, NSWindowDelegate, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate>
@end
static VenaHost *host;
static void hideIfIdle(void) {
    // Hiding this menu-bar app would also hide Sparkle's offer or progress window.
    if (NSApp.active && !updateSessionInProgress()) [NSApp hide:nil];
}

@implementation VenaHost
- (NSInteger)numberOfRowsInTableView:(NSTableView *)view { return (NSInteger)rows.count; }
- (NSView *)tableView:(NSTableView *)view viewForTableColumn:(NSTableColumn *)column row:(NSInteger)i {
    VenaCell *cell = [view makeViewWithIdentifier:@"item" owner:self];
    if (!cell) {
        cell = [[VenaCell alloc] initWithFrame:NSMakeRect(0, 0, column.width, rowHeight)];
        cell.identifier = @"item";
    }
    NSArray *marks = page[@"matches"];
    [cell configure:rows[i] marks:marks.count ? marks[i] : @[]];
    return cell;
}
- (NSTableRowView *)tableView:(NSTableView *)view rowViewForRow:(NSInteger)i {
    return [VenaSelection new];
}
- (void)tableViewSelectionDidChange:(NSNotification *)note { if (!rendering) footerContent(); }
- (void)controlTextDidChange:(NSNotification *)note { enqueue(@"input"); }
- (void)windowDidResignKey:(NSNotification *)note {
    if (note.object == panel && !settings) dismissPanel();
}
- (void)windowWillClose:(NSNotification *)note {
    if (note.object != settings) return;
    settings = nil;
    if (showing) enqueue(@"settings-closed");
    else hideIfIdle();
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible {
    if (!showing || !panel.visible) requestPanel(@"show");
    else [panel makeKeyAndOrderFront:nil];
    return YES;
}
- (void)button:(id)sender {
    if (sender == secondary) enqueue([page[@"tool"] isEqual:@"Actions"] ? @"actions" : @"back");
    else if (sender == stage) enqueue(@"stage");
    else if (sender == files) enqueue([page[@"file_search"] boolValue] ? @"back" : @"files");
    else if (sender == guide) enqueue(@"guide");
    else if (sender == gear) enqueue(@"settings");
    else if (sender == table && table.clickedRow < 0) return;
    else enqueue(@"open");
}
- (void)menu:(NSMenuItem *)sender {
    NSString *op = sender.representedObject;
    if ([op isEqual:@"settings"] || [op isEqual:@"quit"]) enqueue(op);
    else requestPanel(op);
}
@end

static void createPanel(void) {
    NSRect frame = NSMakeRect(0, 0, width, top + maxRows * rowHeight + footer);
    panel = [[VenaPanel alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    panel.title = @"Vena"; panel.delegate = host;
    panel.opaque = NO; panel.backgroundColor = NSColor.clearColor;
    panel.hasShadow = YES; panel.hidesOnDeactivate = NO; panel.releasedWhenClosed = NO;
    panel.level = NSFloatingWindowLevel;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorTransient;
    panel.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    VenaBackdrop *view = [[VenaBackdrop alloc] initWithFrame:frame];
    view.wantsLayer = YES;
    appIcons = [NSCache new];
    appIcons.countLimit = 128;
    panel.contentView = view;
    field = [[NSTextField alloc] initWithFrame:NSMakeRect(61, 17, width - 210, 30)];
    field.delegate = host; field.bordered = NO; field.drawsBackground = NO;
    field.focusRingType = NSFocusRingTypeNone; field.usesSingleLineMode = YES;
    field.font = [NSFont systemFontOfSize:20 weight:NSFontWeightRegular];
    field.textColor = ink(0xfffcff, 1); field.accessibilityLabel = @"Search Vena";
    field.automaticTextCompletionEnabled = NO;
    [view addSubview:field];
    files = [VenaKeyButton on:view target:host action:@selector(button:)];
    gear = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:@"gearshape" accessibilityDescription:@"Vena Settings"] target:host action:@selector(button:)];
    gear.frame = NSMakeRect(width - 44, 16, 30, 30);
    gear.bordered = NO;
    gear.refusesFirstResponder = YES;
    gear.contentTintColor = ink(0xc7c6c5, 1);
    gear.toolTip = @"Vena Settings (⌘,)";
    gear.accessibilityLabel = @"Vena Settings";
    [view addSubview:gear];
    heading = label(NSMakeRect(20, 71, width - 130, 18), 12, NSFontWeightMedium, 0xb5b2b6);
    position = label(NSMakeRect(width - 106, 71, 86, 18), 11, NSFontWeightRegular, 0xa9a6ac);
    position.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular];
    position.alignment = NSTextAlignmentRight;
    [view addSubview:heading]; [view addSubview:position];
    scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(10, top, width - 20, maxRows * rowHeight)];
    scroll.drawsBackground = NO; scroll.borderType = NSNoBorder; scroll.hasVerticalScroller = YES;
    scroll.scrollerStyle = NSScrollerStyleOverlay; scroll.autohidesScrollers = YES;
    table = [[NSTableView alloc] initWithFrame:scroll.bounds];
    table.headerView = nil; table.style = NSTableViewStylePlain;
    table.rowHeight = rowHeight; table.intercellSpacing = NSZeroSize; table.backgroundColor = NSColor.clearColor;
    table.focusRingType = NSFocusRingTypeNone; table.allowsEmptySelection = NO;
    table.refusesFirstResponder = YES;
    table.target = host; table.doubleAction = @selector(button:);
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"results"];
    column.width = width - 20; column.editable = NO; [table addTableColumn:column];
    table.delegate = host; table.dataSource = host;
    scroll.documentView = table;
    [view addSubview:scroll];
    empty = label(NSMakeRect(24, top + 21, width - 48, 24), 15, NSFontWeightRegular, 0xd4cfd8);
    empty.alignment = NSTextAlignmentCenter;
    [view addSubview:empty];
    hint = label(NSZeroRect, 12.5, NSFontWeightRegular, 0xbbb6c1);
    hint.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [view addSubview:hint];
    guide = [VenaKeyButton on:view target:host action:@selector(button:)];
    primary = [VenaKeyButton on:view target:host action:@selector(button:)];
    secondary = [VenaKeyButton on:view target:host action:@selector(button:)];
    stage = [VenaKeyButton on:view target:host action:@selector(button:)];
    stage.toolTip = @"Toggle this item in the stack. Shift Return opens the stack once.";
    table.accessibilityLabel = @"Vena results";
}

NSScreen *launcherScreen(void) {
    NSPoint mouse = NSEvent.mouseLocation;
    for (NSScreen *screen in NSScreen.screens) if (NSPointInRect(mouse, screen.frame)) return screen;
    return NSScreen.mainScreen;
}

void vena_present(const uint8_t *p, size_t n) {
    @autoreleasepool {
        NSData *data = [NSData dataWithBytesNoCopy:(void *)p length:n freeWhenDone:NO];
        NSDictionary *model = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (model[@"shortcut"]) {
            if (!settings) {
                settings = [VenaSettings new];
                settings.delegate = host;
                [panel orderOut:nil];
            }
            [settings displaySettings:model];
            updateMenuShortcut();
            return;
        }
        if (!showing || settings) return;
        rendering = YES;
        NSArray *previous = rows, *oldMarks = page[@"matches"];
        page = model;
        rows = page[@"rows"];
        BOOL compact = rows.count <= 1 && [page[@"heading"] isEqual:@"Results"];
        CGFloat listTop = compact ? 70 : top;
        CGFloat listHeight = rows.count ? MIN((NSInteger)rows.count, maxRows) * rowHeight : 60;
        BOOL hasStack = [page[@"stack"] count] > 0;
        CGFloat h = listTop + listHeight + footer + (hasStack ? stackHeight : 0);
        NSRect frame = panel.frame;
        CGFloat y = NSMaxY(frame);
        if (!panel.visible) {
            NSRect visible = launcherScreen().visibleFrame;
            frame.origin.x = round(NSMidX(visible) - width / 2);
            y = round(NSMaxY(visible) - MAX(8, (visible.size.height - (top + maxRows * rowHeight + footer + stackHeight)) * .38));
        }
        frame.origin.y = y - h; frame.size.height = h;
        if (!NSEqualRects(panel.frame, frame)) {
            [panel setFrame:frame display:NO];
            [panel.contentView setNeedsDisplay:YES];
        }
        scroll.frame = NSMakeRect(10, listTop, width - 20, listHeight);
        if (hasStack) {
            NSRect band = NSMakeRect(1, h - 45 - stackHeight, width - 2, stackHeight);
            if (!stackBar) {
                stackBar = [[VenaStackBar alloc] initWithFrame:band];
                [panel.contentView addSubview:stackBar];
            } else stackBar.frame = band;
            [stackBar showPaths:page[@"stack"] total:[page[@"count"] unsignedIntegerValue]];
        } else if (stackBar) {
            [stackBar removeFromSuperview];
            stackBar = nil;
        }
        heading.hidden = compact;
        if (![heading.stringValue isEqual:page[@"heading"]]) heading.stringValue = page[@"heading"];
        BOOL modeChanged = ![field.placeholderAttributedString.string isEqual:page[@"placeholder"]];
        if (modeChanged) {
            [field abortEditing];
            field.placeholderAttributedString = [[NSAttributedString alloc] initWithString:page[@"placeholder"] attributes:@{NSForegroundColorAttributeName:ink(0xb0abb6, 1), NSFontAttributeName:field.font}];
        }
        BOOL changed = modeChanged || ![field.stringValue isEqual:page[@"input"]];
        if (changed) field.stringValue = page[@"input"];
        files.hidden = ![page[@"tool"] isEqual:@"Actions"];
        if (!files.hidden) {
            BOOL inFiles = [page[@"file_search"] boolValue];
            [files label:inFiles ? @"Exit" : @"Files" key:inFiles ? @"esc" : @"⌘ F" accent:NO];
            files.toolTip = inFiles ? @"Exit file search" : @"Search files with Spotlight";
            [files placeBefore:NSMinX(gear.frame) - 4 at:16];
        }
        empty.hidden = rows.count > 0;
        if (!empty.hidden) {
            empty.frame = NSMakeRect(19, listTop + 20, width - 38, 23);
            empty.stringValue = page[@"empty"];
        }
        if (![previous isEqualToArray:rows] || ![oldMarks isEqualToArray:page[@"matches"]]) [table reloadData];
        if (rows.count) choose(MIN([page[@"index"] integerValue], (NSInteger)rows.count - 1));
        rendering = NO;
        footerContent();
        if (NSApp.hidden) [NSApp unhideWithoutActivation];
        if (!panel.visible) [panel makeKeyAndOrderFront:nil];
        if (!field.currentEditor) {
            [panel makeFirstResponder:field];
            changed = YES;
        }
        NSTextView *editor = (NSTextView *)field.currentEditor;
        if (changed) {
            editor.insertionPointColor = ink(0xff8a74, 1);
            editor.selectedTextAttributes = @{NSBackgroundColorAttributeName:ink(0x744439, 1), NSForegroundColorAttributeName:NSColor.whiteColor};
            editor.selectedRange = NSMakeRange(field.stringValue.length, 0);
        }
        if (page[@"select_from"]) {
            NSUInteger from = [page[@"select_from"] unsignedIntegerValue];
            editor.selectedRange = NSMakeRange(from, field.stringValue.length - from);
        }
        [panel displayIfNeeded];
        [NSApp updateWindows];
    }
}

static void queueEvent(NSString *name, NSInteger chip, NSString *input) {
    // One edit can produce multiple text-service notifications. Never coalesce
    // across an action: Return must apply to the results for the preceding edit.
    BOOL wake = !events.count;
    BOOL afterEdit = [events.lastObject[@"name"] isEqual:@"input"];
    if (afterEdit && [name isEqual:@"input"]) [events removeLastObject];
    NSInteger index = afterEdit ? 0 : MAX(table.selectedRow, 0);
    if (chip >= 0) {
        [events addObject:@{@"name":name, @"input":@"", @"index":@(chip), @"selection":@(index)}];
    } else {
        [events addObject:@{@"name":name, @"input":input ?: field.stringValue ?: @"", @"index":@(index)}];
    }
    if (!wake) return;
    // Text services, metadata notifications and global hotkeys may arrive inside nextEvent.
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:YES];
}

void enqueue(NSString *name) { queueEvent(name, -1, nil); }
void enqueueRemoval(NSUInteger index) { queueEvent(@"remove-stack", (NSInteger)index, nil); }
void enqueuePreference(NSString *value) { queueEvent(@"preference", -1, value); }

void dismissPanel(void) {
    if (!showing) return;
    showing = NO;
    stopSearch();
    [panel orderOut:nil];
    [stackBar removeFromSuperview];
    stackBar = nil;
    hideIfIdle();
    enqueue(@"closed");
}

NSDictionary *nextEvent(void) {
    for (;;) @autoreleasepool {
        if (events.count) {
            NSDictionary *event = events.firstObject;
            [events removeObjectAtIndex:0];
            NSString *op = event[@"name"];
            if ([op isEqual:@"show"] || [op isEqual:@"help"] || [op isEqual:@"new"]) showing = YES;
            return event;
        }
        NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:NSDate.distantFuture inMode:NSDefaultRunLoopMode dequeue:YES];
        if (event) [NSApp sendEvent:event];
        if (!events.count && event.type != NSEventTypeApplicationDefined) [NSApp updateWindows];
    }
}

static OSStatus onHotKey(EventHandlerCallRef call, EventRef event, void *context) {
    (void)call; (void)event; (void)context;
    if (settings.recording && settings.keyWindow) [settings recordCurrentShortcut];
    else if (showing && !settings) dismissPanel();
    else requestPanel(@"show");
    return noErr;
}

static void addMenuItem(NSString *title, NSString *op) {
    NSMenuItem *item = [status.menu addItemWithTitle:title action:@selector(menu:) keyEquivalent:@""];
    item.target = host;
    item.representedObject = op;
}

BOOL beginPanel(NSString *shortcut) {
    // Directly invoking Contents/MacOS/Vena bypasses Launch Services' single-instance check.
    NSString *identifier = NSBundle.mainBundle.bundleIdentifier;
    if (identifier.length) {
        for (NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:identifier]) {
            if (app.processIdentifier == NSProcessInfo.processInfo.processIdentifier || !app.bundleURL || app.terminated) continue;
            if ([NSWorkspace.sharedWorkspace openURL:app.bundleURL]) return NO;
        }
    }
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    host = [VenaHost new];
    NSApp.delegate = host;
    events = [NSMutableArray array];
    NSMenu *main = [NSMenu new];
    NSMenuItem *edit = [main addItemWithTitle:@"Edit" action:NULL keyEquivalent:@""];
    edit.submenu = [NSMenu new];
    [edit.submenu addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    [edit.submenu addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [edit.submenu addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [edit.submenu addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [edit.submenu addItemWithTitle:@"Undo" action:NSSelectorFromString(@"undo:") keyEquivalent:@"z"];
    NSApp.mainMenu = main;
    [NSApp finishLaunching];
    createPanel();
    status = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    NSImage *logo = [NSImage imageWithSize:NSMakeSize(18, 18) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        drawMark(rect, YES);
        return YES;
    }];
    logo.template = YES;
    status.button.image = logo;
    status.button.toolTip = @"Vena";
    status.menu = [NSMenu new];
    addMenuItem(@"Show Vena", @"show");
    addMenuItem(@"New Workspace…", @"new");
    addMenuItem(@"Keyboard Shortcuts", @"help");
    addMenuItem(@"Settings…", @"settings");
    addUpdateMenuItem(status.menu);
    [status.menu addItem:NSMenuItem.separatorItem];
    addMenuItem(@"Quit Vena", @"quit");
    startShortcuts(shortcut, onHotKey);
    updateMenuShortcut();
    enqueue(@"show");
    return YES;
}
