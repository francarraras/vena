#import "panel.h"
#import "mark.h"
#import <Carbon/Carbon.h>
#import <QuartzCore/QuartzCore.h>

static const CGFloat width = 680, top = 99, rowHeight = 50, footer = 55;
static const NSInteger maxRows = 7;
static NSPanel *panel;
static NSStatusItem *status;
static NSTextField *field, *heading, *position, *empty, *hint;
static NSButton *files, *primary, *secondary, *guide, *save;
static NSScrollView *scroll;
static NSTableView *table;
static NSDictionary *page;
static NSArray<NSDictionary *> *rows;
static NSMutableArray *events;
static BOOL showing;
static EventHotKeyRef hotKey;
static NSString *binding;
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

static NSString *shortcutTitle(void) {
    if ([binding isEqual:@"option"]) return @"⌥ Space";
    if ([binding isEqual:@"control"]) return @"⌃ ⌥ Space";
    if ([binding isEqual:@"v"]) return @"⌃ ⌥ V";
    return @"Menu bar only";
}

@interface VenaBackdrop : NSView @end
@implementation VenaBackdrop
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirty {
    NSRect b = self.bounds;
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(b, .5, .5) xRadius:22 yRadius:22];
    [[[NSGradient alloc] initWithStartingColor:ink(0x232329, 1) endingColor:ink(0x19191e, 1)] drawInBezierPath:shape angle:85];
    [NSGraphicsContext saveGraphicsState];
    [shape addClip];
    [[[NSGradient alloc] initWithStartingColor:ink(0xff775c, .085) endingColor:ink(0xff775c, 0)] drawFromCenter:NSMakePoint(12, 0) radius:0 toCenter:NSMakePoint(12, 0) radius:285 options:0];
    [ink(0xffffff, .09) setFill];
    NSRectFillUsingOperation(NSMakeRect(0, 66, width, 1), NSCompositingOperationSourceOver);
    NSRectFillUsingOperation(NSMakeRect(0, b.size.height - 47, width, 1), NSCompositingOperationSourceOver);
    [NSGraphicsContext restoreGraphicsState];
    [ink(0xffffff, .16) setStroke]; [shape stroke];
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *flip = [NSAffineTransform transform];
    [flip translateXBy:22 yBy:48]; [flip scaleXBy:1 yBy:-1]; [flip concat];
    drawMark(NSMakeRect(0, 0, 30, 30), NO);
    [NSGraphicsContext restoreGraphicsState];
}
@end

@interface VenaSelection : NSTableRowView @end
@implementation VenaSelection
- (void)drawSelectionInRect:(NSRect)dirty {
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 1, 1) xRadius:11 yRadius:11];
    [[[NSGradient alloc] initWithStartingColor:ink(0x49363b, 1) endingColor:ink(0x393239, 1)] drawInBezierPath:shape angle:0];
    [ink(0xffab97, .13) setStroke]; [shape stroke];
}
@end

@interface VenaCell : NSTableCellView
@property(nonatomic) NSImageView *icon, *flag;
@property(nonatomic) NSTextField *name, *detail, *alias;
@end
@implementation VenaCell
- (BOOL)isFlipped { return YES; }
- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _icon = [[NSImageView alloc] initWithFrame:NSMakeRect(13, 9, 32, 32)];
        _icon.wantsLayer = YES;
        _icon.layer.cornerRadius = 8;
        _flag = [[NSImageView alloc] initWithFrame:NSMakeRect(0, 16, 17, 17)];
        _name = label(NSZeroRect, 15, NSFontWeightMedium, 0xf6f4f6);
        _alias = label(NSZeroRect, 12, NSFontWeightMedium, 0xffac99);
        _detail = label(NSZeroRect, 13, NSFontWeightRegular, 0xb2aeb9);
        _detail.alignment = NSTextAlignmentRight;
        for (NSView *v in @[_icon, _flag, _name, _alias, _detail]) [self addSubview:v];
    }
    return self;
}
- (void)configure:(NSDictionary *)item {
    if ([self.objectValue isEqual:item]) return;
    self.objectValue = item;
    NSString *kind = item[@"kind"], *symbol = item[@"symbol"], *note = item[@"note"];
    BOOL staged = [item[@"staged"] boolValue], pinned = [item[@"pinned"] boolValue];
    if (symbol.length) {
        unsigned color = [kind isEqual:@"workspace"] ? 0xc0a8ff : [kind isEqual:@"calculator"] ? 0x87e2c1 : [kind isEqual:@"setting"] ? 0x9fc5fc : 0xff9c87;
        NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil] ?: [NSImage imageWithSystemSymbolName:@"command" accessibilityDescription:nil];
        _icon.image = [image imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:16 weight:NSFontWeightMedium]];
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
    _name.stringValue = item[@"title"];
    _alias.stringValue = item[@"alias"];
    _detail.stringValue = note.length || [kind isEqual:@"action"] ? note : [kind isEqual:@"app"] ? @"Application" : [kind isEqual:@"setting"] ? @"System Settings" : kind.capitalizedString;
    _detail.toolTip = symbol.length ? nil : item[@"target"];
    _flag.hidden = !staged && !pinned;
    if (!_flag.hidden) {
        _flag.image = [NSImage imageWithSystemSymbolName:staged ? @"checkmark.circle.fill" : @"pin.fill" accessibilityDescription:staged ? @"Staged" : @"Pinned"];
        _flag.contentTintColor = ink(staged ? 0x86dfbb : 0xff9c87, 1);
    }
    CGFloat w = MIN(200, _detail.fittingSize.width + 4), end = width - 39 - w;
    _detail.frame = NSMakeRect(end, 16, w, 19);
    _flag.frame = NSMakeRect(end - 27, 16, 17, 17);
    CGFloat n = end - 81 - (_flag.hidden ? 0 : 27);
    _alias.hidden = !_alias.stringValue.length;
    if (!_alias.hidden) {
        CGFloat a = MIN(110, _alias.fittingSize.width + 5);
        n = MIN(n - a, _name.fittingSize.width + 4);
        _alias.frame = NSMakeRect(63 + n, 17, a, 17);
    }
    _name.frame = NSMakeRect(55, 15, n, 21);
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@%@", _name.stringValue, _detail.stringValue, staged ? @", staged" : pinned ? @", pinned" : @""];
}
@end

static void choose(NSInteger i) {
    if (!rows.count) return;
    NSInteger n = (NSInteger)rows.count;
    i = (i % n + n) % n;
    if (table.selectedRow != i) [table selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];
    [table scrollRowToVisible:i];
}

static void caption(NSButton *b, NSString *title, BOOL accent) {
    if ([b.title isEqual:title]) return;
    b.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightMedium], NSForegroundColorAttributeName:ink(accent ? 0xffb09e : 0xd5d1da, 1)}];
    b.accessibilityLabel = title;
}

static void footerContent(void) {
    NSInteger i = table.selectedRow;
    NSDictionary *item = i >= 0 && i < (NSInteger)rows.count ? rows[i] : nil;
    NSString *kind = item[@"kind"], *tool = page[@"tool"], *message = page[@"notice"];
    BOOL root = [tool isEqual:@"Actions"], editor = [tool hasPrefix:@"Save"];
    NSString *verb = editor ? tool : !root ? @"Select" : [page[@"building"] boolValue] ? ([item[@"staged"] boolValue] ? @"Remove" : @"Add") : [kind isEqual:@"calculator"] ? @"Copy" : [kind isEqual:@"command"] ? @"Run" : @"Open";
    primary.hidden = !item && !editor;
    caption(primary, [verb stringByAppendingString:@"   ↩"], YES);
    secondary.hidden = root && !item;
    caption(secondary, root ? @"Actions   ⌘ K" : @"Back   esc", NO);
    position.stringValue = rows.count > maxRows ? [NSString stringWithFormat:@"%ld / %lu", (long)i + 1, (unsigned long)rows.count] : @"";
    hint.textColor = ink(message.length ? 0xffb09e : 0xbbb6c1, 1);
    if (!message.length && root && [page[@"count"] integerValue] > 0) message = page[@"hint"];
    if (!message.length && [page[@"building"] boolValue]) message = @"Return to add items";
    if (!message.length) message = page[@"hint"];
    if (!message.length && root && field.stringValue.length && [item[@"target"] hasPrefix:@"/"]) message = [item[@"target"] stringByAbbreviatingWithTildeInPath];
    if (!message.length && root && !item) message = @"Try ⌘ F to search files";
    hint.stringValue = message ?: @"";
    hint.toolTip = message;
    guide.hidden = message.length > 0 || !root;
    caption(guide, [NSString stringWithFormat:@"?   Shortcuts     ·     %@", shortcutTitle()], NO);
    save.hidden = !root || ![page[@"count"] integerValue] || [page[@"notice"] length];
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
        else if (e.keyCode == kVK_Return || e.keyCode == kVK_ANSI_KeypadEnter) op = cmd ? @"reveal" : @"open";
        else if (e.keyCode == kVK_Tab && !cmd) op = @"stage";
        else if (cmd && e.keyCode == kVK_RightArrow && [page[@"tool"] isEqual:@"Actions"] && table.selectedRow >= 0 && [rows[table.selectedRow][@"kind"] isEqual:@"folder"]) op = @"browse";
        else if (cmd && [ch isEqual:@"c"] && (e.modifierFlags & NSEventModifierFlagShift)) op = @"copy";
        else if (cmd) op = @{@"k":@"actions", @"p":@"pin", @"s":@"save", @"f":@"files", @"q":@"quit", @"w":@"back"}[ch];
        if (op) { enqueue(op); return; }
    }
    [super sendEvent:e];
}
@end

@interface VenaHost : NSObject <NSApplicationDelegate, NSWindowDelegate, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate>
@end
static VenaHost *host;
@implementation VenaHost
- (NSInteger)numberOfRowsInTableView:(NSTableView *)view { return (NSInteger)rows.count; }
- (NSView *)tableView:(NSTableView *)view viewForTableColumn:(NSTableColumn *)column row:(NSInteger)i {
    VenaCell *cell = [view makeViewWithIdentifier:@"item" owner:self];
    if (!cell) {
        cell = [[VenaCell alloc] initWithFrame:NSMakeRect(0, 0, width - 22, rowHeight)];
        cell.identifier = @"item";
    }
    [cell configure:rows[i]];
    return cell;
}
- (NSTableRowView *)tableView:(NSTableView *)view rowViewForRow:(NSInteger)i {
    return [VenaSelection new];
}
- (void)tableViewSelectionDidChange:(NSNotification *)note { if (!rendering) footerContent(); }
- (void)controlTextDidChange:(NSNotification *)note { enqueue(@"input"); }
- (void)windowDidResignKey:(NSNotification *)note { dismissPanel(); }
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible {
    if (!showing || !panel.visible) enqueue(@"show");
    else [panel makeKeyAndOrderFront:nil];
    return YES;
}
- (void)button:(id)sender {
    if (sender == secondary) enqueue([page[@"tool"] isEqual:@"Actions"] ? @"actions" : @"back");
    else if (sender == save) enqueue(@"save");
    else if (sender == files) enqueue([page[@"file_search"] boolValue] ? @"back" : @"files");
    else if (sender == guide) enqueue(@"guide");
    else if (sender == table && table.clickedRow < 0) return;
    else enqueue(@"open");
}
- (void)menu:(NSMenuItem *)sender { enqueue(sender.representedObject); }
@end

static NSButton *button(NSView *view, NSRect rect, NSString *title, BOOL fill) {
    NSButton *b = [NSButton buttonWithTitle:@"" target:host action:@selector(button:)];
    b.bordered = NO; b.frame = rect; b.focusRingType = NSFocusRingTypeNone;
    b.wantsLayer = YES;
    b.layer.cornerRadius = 7;
    if (fill) b.layer.backgroundColor = ink(0xffffff, .055).CGColor;
    caption(b, title, NO);
    [view addSubview:b];
    return b;
}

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
    field = [[NSTextField alloc] initWithFrame:NSMakeRect(64, 19, width - 200, 31)];
    field.delegate = host; field.bordered = NO; field.drawsBackground = NO;
    field.focusRingType = NSFocusRingTypeNone; field.usesSingleLineMode = YES;
    field.font = [NSFont systemFontOfSize:21 weight:NSFontWeightRegular];
    field.textColor = ink(0xfffcff, 1); field.accessibilityLabel = @"Search Vena";
    field.automaticTextCompletionEnabled = NO;
    [view addSubview:field];
    files = button(view, NSMakeRect(width - 113, 19, 91, 28), @"Files   ⌘ F", YES);
    files.toolTip = @"Search files with Spotlight";
    heading = label(NSMakeRect(23, 75, width - 140, 19), 12.5, NSFontWeightSemibold, 0xbab5c0);
    position = label(NSMakeRect(width - 106, 75, 82, 19), 12, NSFontWeightRegular, 0xaca7b3);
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
    guide = button(view, NSZeroRect, @"Shortcuts", NO);
    primary = button(view, NSZeroRect, @"Open", NO);
    secondary = button(view, NSZeroRect, @"Actions", YES);
    save = button(view, NSZeroRect, @"Save    ⌘ S", YES);
}

void vena_present(const uint8_t *p, size_t n) {
    @autoreleasepool {
        if (!showing) return;
        NSData *data = [NSData dataWithBytesNoCopy:(void *)p length:n freeWhenDone:NO];
        rendering = YES;
        NSArray *previous = rows;
        page = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        rows = page[@"rows"];
        CGFloat h = top + footer + (rows.count ? MIN((NSInteger)rows.count, maxRows) * rowHeight : 74);
        NSRect frame = panel.frame;
        CGFloat y = NSMaxY(frame);
        if (!panel.visible) {
            NSScreen *screen = NSScreen.mainScreen;
            for (NSScreen *s in NSScreen.screens) if (NSPointInRect(NSEvent.mouseLocation, s.frame)) screen = s;
            NSRect visible = screen.visibleFrame;
            frame.origin.x = round(NSMidX(visible) - width / 2);
            y = round(NSMaxY(visible) - MAX(8, (visible.size.height - (top + maxRows * rowHeight + footer)) * .38));
        }
        frame.origin.y = y - h; frame.size.height = h;
        BOOL resized = !previous || panel.frame.size.height != h;
        if (!NSEqualRects(panel.frame, frame)) [panel setFrame:frame display:NO];
        if (resized) {
            scroll.frame = NSMakeRect(10, top, width - 20, h - top - footer);
            hint.frame = NSMakeRect(23, h - 32, width - 316, 20);
            guide.frame = NSMakeRect(12, h - 37, 222, 27);
            save.frame = NSMakeRect(107, h - 37, 90, 27);
            primary.frame = NSMakeRect(width - 267, h - 37, 133, 27);
            secondary.frame = NSMakeRect(width - 130, h - 37, 109, 27);
            [panel.contentView setNeedsDisplay:YES];
        }
        if (![heading.stringValue isEqual:page[@"heading"]]) heading.stringValue = page[@"heading"];
        BOOL modeChanged = ![field.placeholderAttributedString.string isEqual:page[@"placeholder"]];
        if (modeChanged) {
            [field abortEditing];
            field.placeholderAttributedString = [[NSAttributedString alloc] initWithString:page[@"placeholder"] attributes:@{NSForegroundColorAttributeName:ink(0xb0abb6, 1), NSFontAttributeName:field.font}];
        }
        BOOL changed = modeChanged || ![field.stringValue isEqual:page[@"input"]];
        if (changed) field.stringValue = page[@"input"];
        files.hidden = ![page[@"tool"] isEqual:@"Actions"];
        caption(files, [page[@"file_search"] boolValue] ? @"Exit   esc" : @"Files   ⌘ F", NO);
        empty.hidden = rows.count > 0;
        if (!empty.hidden) empty.stringValue = page[@"empty"];
        if (![previous isEqualToArray:rows]) [table reloadData];
        if (rows.count) choose(MIN([page[@"index"] integerValue], (NSInteger)rows.count - 1));
        rendering = NO;
        footerContent();
        if (NSApp.hidden) [NSApp unhideWithoutActivation];
        if (!panel.visible) [panel makeKeyAndOrderFront:nil];
        if (!field.currentEditor) {
            [panel makeFirstResponder:field];
            changed = YES;
        }
        if (changed) field.currentEditor.selectedRange = NSMakeRange(field.stringValue.length, 0);
        [panel displayIfNeeded];
        [NSApp updateWindows];
    }
}

void enqueue(NSString *name) {
    // One edit can produce multiple text-service notifications. Never coalesce
    // across an action: Return must apply to the results for the preceding edit.
    BOOL wake = !events.count;
    BOOL afterEdit = [events.lastObject[@"name"] isEqual:@"input"];
    if (afterEdit && [name isEqual:@"input"]) [events removeLastObject];
    NSInteger index = afterEdit ? 0 : MAX(table.selectedRow, 0);
    [events addObject:@{@"name":name, @"input":field.stringValue ?: @"", @"index":@(index)}];
    if (!wake) return;
    // Text services, metadata notifications and global hotkeys may arrive inside nextEvent.
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:YES];
}

void dismissPanel(void) {
    if (!showing) return;
    showing = NO;
    stopSearch();
    [panel orderOut:nil];
    if (NSApp.active) [NSApp hide:nil];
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
    if (showing) dismissPanel();
    else enqueue(@"show");
    return noErr;
}

NSString *currentKey(void) { return binding ?: @""; }

BOOL bindKey(NSString *key) {
    if ([key isEqual:binding]) return YES;
    EventHotKeyRef newKey = NULL;
    if (key.length) {
        UInt32 modifiers = [key isEqual:@"option"] ? optionKey : controlKey | optionKey;
        UInt32 code = [key isEqual:@"v"] ? kVK_ANSI_V : kVK_Space;
        EventHotKeyID identifier = { 'Vena', 1 };
        if (RegisterEventHotKey(code, modifiers, identifier, GetApplicationEventTarget(), kEventHotKeyExclusive, &newKey) != noErr) return NO;
    }
    if (hotKey) UnregisterEventHotKey(hotKey);
    hotKey = newKey;
    binding = key;
    [status.menu itemAtIndex:0].title = [@"Show Vena      " stringByAppendingString:shortcutTitle()];
    return YES;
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
    [status.menu addItem:NSMenuItem.separatorItem];
    addMenuItem(@"Quit Vena", @"quit");
    EventTypeSpec spec = {kEventClassKeyboard, kEventHotKeyPressed};
    if (InstallApplicationEventHandler(onHotKey, 1, &spec, NULL, NULL) == noErr) {
        for (NSString *key in [NSOrderedSet orderedSetWithArray:@[shortcut, @"option", @"control", @"v"]]) {
            if (bindKey(key)) break;
        }
    }
    enqueue(@"show");
    return YES;
}
