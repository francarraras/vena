#import "panel.h"
#import "controls.h"
#import "appearance.h"
#import "settings.h"
#import "shortcut.h"
#import "updates.h"
#import <Carbon/Carbon.h>
#import <QuartzCore/QuartzCore.h>

static const CGFloat width = 656, top = VenaHeaderHeight + 34, rowHeight = 44, stackHeight = 50;
static const CGFloat footer = VenaFooterHeight + 8;
static const NSInteger maxRows = 8;
static NSPanel *panel;
static NSStatusItem *status;
static NSTextField *field, *heading, *position, *empty, *hint;
static VenaKeyButton *files, *primary, *secondary, *guide, *stage;
static VenaStackBar *stackBar;
static VenaStackTips *tips;
static BOOL wantsTips, automaticTipsFinished;
static NSString *const tipsKey = @"VenaHasSeenStackTips";
static NSScrollView *scroll;
static NSTableView *table;
static NSDictionary *page;
static NSArray<NSDictionary *> *rows;
static NSMutableArray *events;
static BOOL showing;
static NSButton *gear;
static VenaSettings *settings;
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
    NSString *shortcut = shortcutTitle(currentKey());
    [status.menu itemAtIndex:0].title = [@"Show Vena      " stringByAppendingString:shortcut];
    guide.toolTip = [@"Show Vena: " stringByAppendingString:shortcut];
}

static VenaLook look;
static NSUserDefaults *preferences;
static NSString *const lookKey = @"VenaAppearance";

VenaLook launcherLook(void) { return look; }

void setLauncherLook(VenaLook choice) {
    if (look == choice) return;
    look = choice;
    [preferences setInteger:choice forKey:lookKey];
    // Redraw in place. Rebuilding the panel would lose the field editor, its
    // selection, and the scroll position in the current results.
    panel.contentView.needsDisplay = YES;
    if (table.selectedRow >= 0) [table rowViewAtRow:table.selectedRow makeIfNecessary:NO].needsDisplay = YES;
    for (NSView *v in panel.contentView.subviews) if ([v isKindOfClass:VenaKeyButton.class]) v.needsDisplay = YES;
    for (NSView *v in stackBar.subviews) v.needsDisplay = YES;
    stackBar.needsDisplay = YES;
    tips.needsDisplay = YES;
    for (NSView *v in tips.subviews) v.needsDisplay = YES;
    [panel displayIfNeeded];
    [panel invalidateShadow];
}

// Blood sends Unicode scalar positions. AppKit ranges count UTF-16 code units;
// color the complete composed character, even for marks and surrogate pairs.
static NSAttributedString *markedTitle(NSString *title, NSArray<NSNumber *> *positions, NSFont *font) {
    NSMutableAttributedString *styled = [[NSMutableAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName:font, NSForegroundColorAttributeName:ink(VenaPaper, 1)
    }];
    NSDictionary *mark = @{NSForegroundColorAttributeName:ink(VenaAccent, 1),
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
        _name = label(NSZeroRect, 15, NSFontWeightMedium, VenaPaper);
        _alias = label(NSZeroRect, 12, NSFontWeightMedium, VenaAccent);
        _detail = label(NSZeroRect, 12.5, NSFontWeightRegular, VenaTone);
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
        unsigned color = [kind isEqual:@"workspace"] ? VenaAccent : [kind isEqual:@"calculator"] ? 0x94e1cf : [kind isEqual:@"setting"] ? 0xb1c8ff : VenaWash;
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
    _name.textColor = ink(VenaPaper, 1);
    if (marks.count) _name.attributedStringValue = markedTitle(item[@"title"], marks, _name.font);
    else _name.stringValue = item[@"title"];
    _alias.stringValue = item[@"alias"];
    _detail.stringValue = note.length || [kind isEqual:@"action"] ? note : [kind isEqual:@"setting"] ? @"System Settings" : kind.capitalizedString;
    _detail.toolTip = symbol.length ? nil : item[@"target"];
    _flag.hidden = !staged && !pinned;
    if (!_flag.hidden) {
        _flag.image = [NSImage imageWithSystemSymbolName:staged ? @"checkmark.circle.fill" : @"pin.fill" accessibilityDescription:staged ? @"Staged" : @"Pinned"];
        _flag.contentTintColor = ink(staged ? 0x94e1cf : VenaAccent, 1);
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
    [secondary label:root ? @"Actions" : @"Back" key:root ? @"⌘ K" : @"Esc" accent:NO];
    [stage label:stacked ? @"Unstack" : @"Stack" key:@"Tab" accent:NO];
    CGFloat y = NSHeight(panel.contentView.bounds) - (VenaFooterHeight + 30) / 2;
    CGFloat right = [primary placeBefore:width - 14 at:y];
    right = [secondary placeBefore:right at:y];
    right = [stage placeBefore:right at:y];
    position.stringValue = rows.count > 1 ? [NSString stringWithFormat:@"%02ld / %02lu", (long)i + 1, (unsigned long)rows.count] : @"";
    hint.textColor = ink(message.length ? VenaWash : VenaTone, 1);
    if (!message.length) message = page[@"hint"];
    if (!message.length && root && field.stringValue.length && local) message = [item[@"target"] stringByAbbreviatingWithTildeInPath];
    if (!message.length && root && !item && ![page[@"file_search"] boolValue]) message = @"Try ⌘ F to search files";
    if (!message.length && root && stackBar) message = @"⌫  Remove last item";
    hint.frame = NSMakeRect(19, y + 7, right - 27, 19);
    hint.stringValue = message ?: @"";
    hint.toolTip = message;
    guide.hidden = message.length > 0 || !root;
    if (!guide.hidden) [guide setFrameOrigin:NSMakePoint(14, y)];
}

@interface VenaPanel : NSPanel
- (void)toggleStackTips:(id)sender;
@end

static BOOL canShowTips(void) {
    return [page[@"tool"] isEqual:@"Actions"] && ![page[@"building"] boolValue];
}

// Persist only the local choice to stop showing automatic tips, never a history
// of individual steps. An interrupted first attempt should still get help.
static void finishAutomaticTips(void) {
    automaticTipsFinished = YES;
    [preferences setBool:YES forKey:tipsKey];
}

// Tips occupy at most two result rows. Keep the search field fixed when the
// user hides them, including while its contents are selected for the next pick.
static BOOL layoutResults(void) {
    BOOL compact = rows.count <= 1 && [page[@"heading"] isEqual:@"Results"];
    BOOL coaching = wantsTips && canShowTips();
    BOOL announce = NO;
    BOOL hasStack = [page[@"stack"] count] > 0;
    CGFloat offset = coaching ? 66 : 0;
    CGFloat listTop = (compact ? VenaHeaderHeight + 8 : top) + offset;
    NSInteger limit = coaching ? maxRows - 2 : maxRows;
    CGFloat listHeight = rows.count ? MIN((NSInteger)rows.count, limit) * rowHeight : 60;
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
    if (coaching) {
        if (!tips) {
            tips = [[VenaStackTips alloc] initWithFrame:NSMakeRect(10, VenaHeaderHeight + 9, width - 20, 56)
                                                target:panel action:@selector(toggleStackTips:)];
            [panel.contentView addSubview:tips];
        }
        NSUInteger count = [page[@"count"] unsignedIntegerValue];
        BOOL changed = [tips showStepForCount:count];
        if (count >= 2 && !automaticTipsFinished) finishAutomaticTips();
        announce = changed || tips.hidden || !panel.visible;
        tips.hidden = NO;
    } else tips.hidden = YES;
    scroll.frame = NSMakeRect(10, listTop, width - 20, listHeight);
    if (hasStack) {
        NSRect band = NSMakeRect(1, h - VenaFooterHeight - stackHeight, width - 2, stackHeight);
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
    [heading setFrameOrigin:NSMakePoint(20, listTop - 24)];
    [position setFrameOrigin:NSMakePoint(width - 106, listTop - 24)];
    empty.hidden = rows.count > 0;
    if (!empty.hidden) {
        empty.frame = NSMakeRect(19, listTop + 20, width - 38, 23);
        empty.stringValue = page[@"empty"];
    }
    return announce;
}

@implementation VenaPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (void)toggleStackTips:(id)sender {
    if (!canShowTips()) return;
    wantsTips = !wantsTips;
    if (!wantsTips && !automaticTipsFinished) finishAutomaticTips();
    layoutResults();
    if (table.selectedRow >= 0) [table scrollRowToVisible:table.selectedRow];
    footerContent();
    [self displayIfNeeded];
    [tips announce];
}
- (void)sendEvent:(NSEvent *)e {
    if (e.type == NSEventTypeKeyDown && ![(NSTextView *)field.currentEditor hasMarkedText]) {
        BOOL cmd = (e.modifierFlags & NSEventModifierFlagCommand) != 0;
        NSString *ch = e.charactersIgnoringModifiers.lowercaseString, *op = nil;
        if (cmd && !(e.modifierFlags & (NSEventModifierFlagShift | NSEventModifierFlagOption | NSEventModifierFlagControl))) {
            if (e.keyCode == kVK_ANSI_1) { setLauncherLook(VenaOrbit); return; }
            if (e.keyCode == kVK_ANSI_2) { setLauncherLook(VenaAccelerate); return; }
            if (e.keyCode == kVK_ANSI_3) { setLauncherLook(VenaEclipse); return; }
        }
        // Some keyboards put slash on a shifted number. Also accept the
        // physical shortcut, like the three appearance shortcuts above.
        if (cmd && !(e.modifierFlags & (NSEventModifierFlagOption | NSEventModifierFlagControl)) &&
            ([ch isEqual:@"/"] || (e.keyCode == kVK_ANSI_Slash && !(e.modifierFlags & NSEventModifierFlagShift)))) {
            if (!e.isARepeat) [self toggleStackTips:nil];
            return;
        }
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
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (![item.representedObject isEqual:@"tips"]) return YES;
    // Reopening search here would discard a name, alias or workspace draft.
    return !settings.attachedSheet && (!showing || canShowTips());
}
- (void)menu:(NSMenuItem *)sender {
    NSString *op = sender.representedObject;
    if ([op isEqual:@"tips"]) {
        if (settings.attachedSheet) return;
        if (showing && !settings) {
            if (!wantsTips) [(VenaPanel *)panel toggleStackTips:nil];
            else [tips announce];
            return;
        }
        wantsTips = YES;
        requestPanel(@"show");
    } else if ([op isEqual:@"settings"] || [op isEqual:@"quit"]) enqueue(op);
    else requestPanel(op);
}
- (void)openProjectPage:(NSMenuItem *)sender {
    if (![NSWorkspace.sharedWorkspace openURL:sender.representedObject]) NSBeep();
}
@end

static void createPanel(void) {
    // Appearance is a local UI preference, not library data. An isolated
    // VENA_HOME (including UI tests) must neither read nor change the real one.
    if (!getenv("VENA_HOME")) preferences = NSUserDefaults.standardUserDefaults;
    automaticTipsFinished = [preferences boolForKey:tipsKey];
    wantsTips = !automaticTipsFinished;
    NSInteger saved = [preferences integerForKey:lookKey];
    look = saved >= VenaOrbit && saved <= VenaEclipse ? saved : VenaOrbit;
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
    field = [[NSTextField alloc] initWithFrame:NSMakeRect(61, 20, width - 210, 30)];
    field.delegate = host; field.bordered = NO; field.drawsBackground = NO;
    field.focusRingType = NSFocusRingTypeNone; field.usesSingleLineMode = YES;
    field.font = [NSFont systemFontOfSize:20 weight:NSFontWeightRegular];
    field.textColor = ink(VenaPaper, 1); field.accessibilityLabel = @"Search Vena";
    field.accessibilityHelp = @"In search, press Tab to stack a result or Command Slash for Stack Tips.";
    field.automaticTextCompletionEnabled = NO;
    [view addSubview:field];
    files = [VenaKeyButton on:view target:host action:@selector(button:)];
    gear = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:@"gearshape" accessibilityDescription:@"Vena Settings"] target:host action:@selector(button:)];
    gear.frame = NSMakeRect(width - 44, 18, 30, 30);
    gear.bordered = NO;
    gear.refusesFirstResponder = YES;
    gear.contentTintColor = ink(0xd1c9df, 1);
    gear.toolTip = @"Vena Settings (⌘,)";
    gear.accessibilityLabel = @"Vena Settings";
    [view addSubview:gear];
    heading = label(NSMakeRect(20, top - 24, width - 130, 18), 12, NSFontWeightMedium, VenaTone);
    position = label(NSMakeRect(width - 106, top - 24, 86, 18), 11, NSFontWeightRegular, 0xaba0c0);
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
    empty = label(NSMakeRect(24, top + 21, width - 48, 24), 15, NSFontWeightRegular, VenaPaper);
    empty.alignment = NSTextAlignmentCenter;
    [view addSubview:empty];
    hint = label(NSZeroRect, 12.5, NSFontWeightRegular, VenaTone);
    hint.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [view addSubview:hint];
    guide = [VenaKeyButton on:view target:host action:@selector(button:)];
    [guide label:@"Shortcuts" key:@"?" accent:NO];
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
        BOOL announce = layoutResults();
        if (![heading.stringValue isEqual:page[@"heading"]]) heading.stringValue = page[@"heading"];
        BOOL modeChanged = ![field.placeholderAttributedString.string isEqual:page[@"placeholder"]];
        if (modeChanged) {
            [field abortEditing];
            field.placeholderAttributedString = [[NSAttributedString alloc] initWithString:page[@"placeholder"] attributes:@{NSForegroundColorAttributeName:ink(VenaTone, 1), NSFontAttributeName:field.font}];
        }
        BOOL changed = modeChanged || ![field.stringValue isEqual:page[@"input"]];
        if (changed) field.stringValue = page[@"input"];
        files.hidden = ![page[@"tool"] isEqual:@"Actions"];
        if (!files.hidden) {
            BOOL inFiles = [page[@"file_search"] boolValue];
            [files label:inFiles ? @"Exit" : @"Files" key:inFiles ? @"Esc" : @"⌘ F" accent:NO];
            files.toolTip = inFiles ? @"Exit file search" : @"Search files with Spotlight";
            [files placeBefore:NSMinX(gear.frame) - 4 at:18];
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
            editor.insertionPointColor = ink(VenaAccent, 1);
            editor.selectedTextAttributes = @{NSBackgroundColorAttributeName:ink(0x614099, 1), NSForegroundColorAttributeName:NSColor.whiteColor};
            editor.selectedRange = NSMakeRange(field.stringValue.length, 0);
        }
        if (page[@"select_from"]) {
            NSUInteger from = [page[@"select_from"] unsignedIntegerValue];
            editor.selectedRange = NSMakeRange(from, field.stringValue.length - from);
        }
        [panel displayIfNeeded];
        [NSApp updateWindows];
        if (announce) [tips announce];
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
    wantsTips = !automaticTipsFinished;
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

static void addProjectLink(NSMenu *menu, NSString *title, NSString *path) {
    NSMenuItem *item = [menu addItemWithTitle:title action:@selector(openProjectPage:) keyEquivalent:@""];
    item.target = host;
    // Only fixed destinations: never include a query, a path from the Mac or a diagnostic.
    item.representedObject = [NSURL URLWithString:[@"https://github.com/francarraras/vena/" stringByAppendingString:path]];
}

static void addHelpMenu(void) {
    NSMenuItem *item = [status.menu addItemWithTitle:@"Help & Feedback" action:nil keyEquivalent:@""];
    NSMenu *help = [[NSMenu alloc] initWithTitle:item.title];
    [help addItem:[NSMenuItem sectionHeaderWithTitle:@"Open on GitHub"]];
    addProjectLink(help, @"Release Notes", @"blob/main/CHANGELOG.md");
    addProjectLink(help, @"Roadmap", @"blob/main/ROADMAP.md");
    addProjectLink(help, @"Privacy", @"blob/main/PRIVACY.md");
    [help addItem:NSMenuItem.separatorItem];
    addProjectLink(help, @"Share Feedback…", @"issues/new?template=feedback.yml");
    addProjectLink(help, @"Report a Bug…", @"issues/new?template=bug.yml");
    addProjectLink(help, @"Suggest a Feature…", @"issues/new?template=feature.yml");
    item.submenu = help;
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
    [status.menu addItem:NSMenuItem.separatorItem];
    addMenuItem(@"Stack Tips", @"tips");
    addMenuItem(@"Keyboard Shortcuts", @"help");
    addHelpMenu();
    [status.menu addItem:NSMenuItem.separatorItem];
    addMenuItem(@"Settings…", @"settings");
    addUpdateMenuItem(status.menu);
    [status.menu addItem:NSMenuItem.separatorItem];
    addMenuItem(@"Quit Vena", @"quit");
    startShortcuts(shortcut, onHotKey);
    updateMenuShortcut();
    enqueue(@"show");
    return YES;
}
