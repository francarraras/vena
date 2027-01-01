// Compiled into the isolated UI test executable only. Observe each completed
// frame, then send the next input to this panel, never to the system keyboard.
#define vena_present renderPage
#import "../native/panel.m"
 #undef vena_present
 #import <IOKit/hidsystem/ev_keymap.h>
 #import <mach/mach_time.h>
#import <sys/file.h>
#import <unistd.h>

static uint64_t start, typedAt, recallAt;
static NSMutableArray<NSNumber *> *latencies;
static NSString *captureDir;
static NSString *launchCheck;
static NSUInteger step;
static BOOL interruptedFirstTips;
static const NSUInteger repetitions = 40;

static uint64_t nanos(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }

__attribute__((constructor)) static void startClock(void) { start = nanos(); }

static void check(BOOL ok, NSString *message) {
    if (ok) return;
    fprintf(stderr, "UI step %lu failed: %s; heading=%s, results=%lu, input length=%lu, pending=%lu\n",
        (unsigned long)step, message.UTF8String, heading.stringValue.UTF8String,
        (unsigned long)rows.count, (unsigned long)field.stringValue.length, (unsigned long)events.count);
    exit(2);
}

static NSEvent *testKeyEvent(NSWindow *window, unsigned short code, NSString *chars, NSEventModifierFlags mods) {
    return [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:mods
        timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:window.windowNumber context:nil
        characters:chars charactersIgnoringModifiers:chars isARepeat:NO keyCode:code];
}
static void key(unsigned short code, NSString *chars, NSEventModifierFlags mods) {
    [panel sendEvent:testKeyEvent(panel, code, chars, mods)];
}
static void enterKey(void) { key(kVK_Return, @"\r", 0); }
static void escapeKey(void) { key(kVK_Escape, @"\033", 0); }
static void stageKey(void) { key(kVK_Tab, @"\t", 0); }
static void actionsKey(void) { key(kVK_ANSI_K, @"k", NSEventModifierFlagCommand); }
static void saveKey(void) { key(kVK_ANSI_S, @"s", NSEventModifierFlagCommand); }
static void input(NSString *query) {
    NSTextView *editor = (NSTextView *)field.currentEditor;
    check(editor != nil, @"query field lost focus");
    [editor insertText:query replacementRange:NSMakeRange(0, editor.string.length)];
}
static void writeCapture(NSBitmapImageRep *rep, NSString *name) {
    NSString *path = [captureDir stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"png"]];
    check([[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path atomically:YES], @"write UI capture");
}
static void captureMark(void) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:512 pixelsHigh:512
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    drawMark(NSMakeRect(0, 0, 512, 512), NO);
    [NSGraphicsContext restoreGraphicsState];
    writeCapture(rep, @"mark");
}
static NSBitmapImageRep *snapshot(NSWindow *window, NSString *name) {
    NSView *view = window == panel ? window.contentView : window.contentView.superview;
    NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:rep];
    if (name && captureDir.length) writeCapture(rep, name);
    return rep;
}
static void capture(NSString *name) {
    if (captureDir.length) snapshot(panel, name);
}

// Sample the rendered panel, allowing a blinking caret or a late icon to change.
static BOOL sameAppearance(NSBitmapImageRep *a, NSBitmapImageRep *b) {
    NSInteger w = a.pixelsWide, h = a.pixelsHigh, samples = a.samplesPerPixel;
    if (w != b.pixelsWide || h != b.pixelsHigh || samples != b.samplesPerPixel) return NO;
    const NSInteger grid = 64;
    NSInteger changed = 0;
    NSUInteger p[5], q[5];
    for (NSInteger y = 0; y < grid; y++) for (NSInteger x = 0; x < grid; x++) {
        [a getPixel:p atX:x * w / grid y:y * h / grid];
        [b getPixel:q atX:x * w / grid y:y * h / grid];
        if (memcmp(p, q, samples * sizeof(*p)) && ++changed > grid * grid / 100) return NO;
    }
    return YES;
}
static BOOL firstIs(NSString *title) { return [rows.firstObject[@"title"] isEqual:title]; }
static void typeNext(NSString *query) {
    NSTextView *editor = (NSTextView *)field.currentEditor;
    check(editor && NSEqualRanges(editor.selectedRange, NSMakeRange(0, editor.string.length)), @"next search should not require Command-A");
    [editor insertText:query replacementRange:editor.selectedRange];
}

static NSButton *stackButton(NSString *title) {
    for (NSView *v in stackBar.subviews) {
        if ([v isKindOfClass:NSButton.class] && [((NSButton *)v).title isEqual:title]) return (NSButton *)v;
    }
    check(NO, @"missing stack control");
    return nil;
}

static void appearanceKey(unsigned short code, NSString *digit) {
    NSPanel *original = panel;
    // A nonactivating panel can host the field editor without owning the
    // desktop's key window. Neither kind of focus should change on a redraw.
    BOOL wasKey = panel.isKeyWindow;
    NSText *editor = field.currentEditor;
    check(editor && panel.firstResponder == editor, @"search owns keyboard focus before switching");
    NSString *query = field.stringValue;
    NSRange selection = editor.selectedRange;
    NSInteger row = table.selectedRow;
    NSString *result = rows[row][@"title"];
    NSArray *stack = page[@"stack"];
    key(code, digit, NSEventModifierFlagCommand);
    [panel displayIfNeeded];
    check(!events.count && panel == original && panel.visible && panel.isKeyWindow == wasKey,
          @"appearance shortcut keeps the same visible panel and key state without a controller event");
    check(field.currentEditor == editor && panel.firstResponder == editor &&
          [field.stringValue isEqual:query] && NSEqualRanges(selection, editor.selectedRange),
          @"appearance shortcut keeps the live search, field editor and selection");
    check(table.selectedRow == row, @"appearance keeps the selected row");
    VenaCell *cell = [table viewAtColumn:0 row:row makeIfNecessary:NO];
    check([cell.name.stringValue isEqual:result], @"appearance keeps the selected result on screen");
    if (stack.count) check([stack isEqual:page[@"stack"]] && stackBar.window == panel &&
                           !stackBar.hiddenOrHasHiddenAncestor && stackButton(@"TextEdit"), @"appearance keeps staged items");
}

static void captureAppearances(NSString *name) {
    NSBitmapImageRep *orbit = snapshot(panel, name);
    appearanceKey(kVK_ANSI_2, @"2");
    NSBitmapImageRep *accelerate = snapshot(panel, [name stringByAppendingString:@"-accelerate"]);
    appearanceKey(kVK_ANSI_3, @"3");
    NSBitmapImageRep *eclipse = snapshot(panel, [name stringByAppendingString:@"-eclipse"]);
    check(!sameAppearance(orbit, accelerate) && !sameAppearance(orbit, eclipse) && !sameAppearance(accelerate, eclipse),
          [@"three visually distinct appearances on " stringByAppendingString:name]);
    appearanceKey(kVK_ANSI_1, @"1");
    check(sameAppearance(orbit, snapshot(panel, nil)), @"Command-1 restores Orbit");
}

static NSView *findSetting(NSView *view, NSString *identifier) {
    if ([view.identifier isEqual:identifier]) return view;
    for (NSView *child in view.subviews) {
        NSView *match = findSetting(child, identifier);
        if (match) return match;
    }
    return nil;
}

static NSControl *setting(NSString *identifier) {
    NSView *view = findSetting(settings.contentView, identifier);
    check(settings.visible && !panel.visible && [view isKindOfClass:NSControl.class] && !view.hiddenOrHasHiddenAncestor,
          [@"expected visible setting: " stringByAppendingString:identifier]);
    return (NSControl *)view;
}

static NSSegmentedControl *appearancePicker(NSInteger selected) {
    NSSegmentedControl *picker = (NSSegmentedControl *)setting(@"appearance");
    check([picker isKindOfClass:NSSegmentedControl.class] && picker.enabled && picker.segmentCount == 3 &&
          [[picker labelForSegment:0] isEqual:@"Orbit"] && [[picker labelForSegment:1] isEqual:@"Accelerate"] &&
          [[picker labelForSegment:2] isEqual:@"Eclipse"] && picker.selectedSegment == selected,
          @"Settings shows the current appearance and its alternatives in shortcut order");
    return picker;
}

static void recordKey(NSEvent *event) {
    [setting(@"record") performClick:nil];
    [settings sendEvent:event];
}

static EventHotKeyRef reserveKey(UInt32 code, UInt32 modifiers) {
    EventHotKeyRef ref = NULL;
    EventHotKeyID identifier = { 'VnQA', code };
    return RegisterEventHotKey(code, modifiers, identifier, GetApplicationEventTarget(),
                               kEventHotKeyExclusive, &ref) == noErr ? ref : NULL;
}

// Spotlight or another service may own Command-Space even if Carbon accepts it.
static BOOL systemUsesKey(UInt32 code, UInt32 modifiers) {
    CFArrayRef keys = NULL;
    check(CopySymbolicHotKeys(&keys) == noErr, @"read system shortcuts");
    for (NSDictionary *key in CFBridgingRelease(keys)) {
        if ([key[(__bridge NSString *)kHISymbolicHotKeyEnabled] boolValue] &&
            [key[(__bridge NSString *)kHISymbolicHotKeyCode] unsignedIntValue] == code &&
            [key[(__bridge NSString *)kHISymbolicHotKeyModifiers] unsignedIntValue] == modifiers) return YES;
    }
    return NO;
}

static BOOL availableKey(UInt32 code, UInt32 modifiers) {
    if (systemUsesKey(code, modifiers)) return NO;
    EventHotKeyRef ref = reserveKey(code, modifiers);
    if (!ref) return NO;
    check(UnregisterEventHotKey(ref) == noErr, @"release availability probe");
    return YES;
}

static const UInt32 customMods = cmdKey | controlKey | optionKey;

static NSEvent *unusedChord(void) {
    const unsigned short codes[] = { kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_U, kVK_ANSI_I, kVK_ANSI_O };
    NSString *letters = @"jkluio";
    for (NSUInteger i = 0; i < letters.length; i++) {
        if (availableKey(codes[i], customMods)) {
            return testKeyEvent(settings, codes[i], [letters substringWithRange:NSMakeRange(i, 1)],
                           NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption);
        }
    }
    check(NO, @"need two free custom shortcuts");
    return nil;
}

static NSData *libraryData(void) {
    NSString *root = NSProcessInfo.processInfo.environment[@"VENA_HOME"];
    return [NSData dataWithContentsOfFile:[root stringByAppendingPathComponent:@"library.json"]];
}

static void checkBinding(NSString *expected, UInt32 code, UInt32 modifiers) {
    NSData *data = libraryData();
    NSDictionary *library = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    check([currentKey() isEqual:expected] && [setting(@"active").stringValue isEqual:shortcutName(expected)] &&
          [library[@"shortcut"] isEqual:expected], @"active and saved shortcut agree with the selection");
    check(!availableKey(code, modifiers), @"working shortcut is still registered");
}

static void checkConflict(NSEvent *working, NSString *rejected) {
    NSString *notice = setting(@"notice").stringValue;
    check([notice containsString:shortcutTitle(rejected)] &&
          ([notice containsString:@"isn’t available"] || [notice containsString:@"macOS uses"]), @"identify the unavailable shortcut");
    checkBinding(recordedShortcut(working), working.keyCode, customMods);
}

static void recordCommandSpace(NSEventModifierFlags side) {
    NSEvent *event = testKeyEvent(settings, kVK_Space, @" ", NSEventModifierFlagCommand | side);
    check([recordedShortcut(event) isEqual:@"command"], @"both Command keys map to the Command-Space preset");
    recordKey(event);
}

static void checkCommand(BOOL available, NSEvent *previous) {
    if (available) checkBinding(@"command", kVK_Space, cmdKey);
    else checkConflict(previous, @"command");
}

static void checkReturnToSearch(void) {
    check(!settings.visible && panel.visible && field.currentEditor && [field.stringValue isEqual:@"Downloads"] &&
          [page[@"count"] intValue] == 1 && stackButton(@"TextEdit"), @"Done restores search and the staged app");
}

static BOOL driveSettings(void) {
    static NSUInteger phase;
    static NSEvent *first, *second, *systemKey;
    static EventHotKeyRef occupied;
    static int directory;
    static CGFloat topEdge;
    static BOOL commandAvailable;
    static NSBitmapImageRep *accelerate;
    switch (phase++) {
        case 0: key(kVK_ANSI_Comma, @",", NSEventModifierFlagCommand); break;
        case 1: {
            appearancePicker(0);
            if (captureDir.length) snapshot(settings, @"settings");
            NSString *before = currentKey();
            topEdge = NSMaxY(settings.frame);
            recordKey(testKeyEvent(settings, kVK_ANSI_B, @"b", 0));
            check(settings.recording && NSMaxY(settings.frame) == topEdge && !events.count, @"invalid chord keeps the choices still and continues recording");
            [settings sendEvent:testKeyEvent(settings, kVK_Escape, @"\033", 0)];
            check(!events.count && [currentKey() isEqual:before] && [setting(@"active").stringValue isEqual:shortcutName(before)],
                  @"Escape cancels recording without closing settings");
            [settings sendEvent:testKeyEvent(settings, kVK_ANSI_W, @"W", NSEventModifierFlagCommand | NSEventModifierFlagCapsLock)];
            break;
        }
        case 2:
            checkReturnToSearch();
            appearanceKey(kVK_ANSI_2, @"2");
            accelerate = snapshot(panel, nil);
            appearanceKey(kVK_ANSI_3, @"3");
            check(!sameAppearance(accelerate, snapshot(panel, nil)), @"Eclipse replaces Accelerate before Settings opens");
            check(gear.window == panel && !gear.hiddenOrHasHiddenAncestor && gear.enabled, @"accessible settings button");
            [gear performClick:nil]; break;
        case 3:
            first = unusedChord();
            recordKey(first); break;
        case 4: {
            checkBinding(recordedShortcut(first), first.keyCode, customMods);
            second = unusedChord();
            NSString *root = NSProcessInfo.processInfo.environment[@"VENA_HOME"];
            directory = open(root.fileSystemRepresentation, O_RDONLY | O_DIRECTORY);
            check(directory >= 0 && flock(directory, LOCK_EX | LOCK_NB) == 0, @"hold the library for a concurrent writer");
            recordKey(second); break;
        }
        case 5:
            close(directory);
            check([setting(@"notice").stringValue containsString:@"busy"], @"explain why the shortcut could not be saved");
            checkBinding(recordedShortcut(first), first.keyCode, customMods);
            occupied = reserveKey(second.keyCode, customMods);
            check(occupied != NULL, @"failed save released the provisional shortcut");
            recordKey(second); break;
        case 6:
            checkConflict(first, recordedShortcut(second));
            check(UnregisterEventHotKey(occupied) == noErr, @"release conflicting shortcut");
            if (systemUsesKey(kVK_Space, cmdKey | shiftKey))
                systemKey = testKeyEvent(settings, kVK_Space, @" ", NSEventModifierFlagCommand | NSEventModifierFlagShift);
            else if (systemUsesKey(kVK_Space, cmdKey | controlKey))
                systemKey = testKeyEvent(settings, kVK_Space, @" ", NSEventModifierFlagCommand | NSEventModifierFlagControl);
            if (systemKey) { recordKey(systemKey); break; }
            phase++; // Neither system shortcut is enabled on this Mac.
            [[fallthrough]];
        case 7:
            if (systemKey) {
                checkConflict(first, recordedShortcut(systemKey));
                check([setting(@"notice").stringValue containsString:@"Keyboard Shortcuts"], @"show where to change the macOS shortcut");
            }
            commandAvailable = availableKey(kVK_Space, cmdKey);
            [setting(@"command") performClick:nil]; break;
        // Start each recording from a different working binding, even if Command-Space is taken.
        case 8: checkCommand(commandAvailable, first); recordKey(second); break;
        case 9:
            checkBinding(recordedShortcut(second), second.keyCode, customMods);
            recordCommandSpace(NX_DEVICELCMDKEYMASK); break;
        case 10: checkCommand(commandAvailable, second); recordKey(first); break;
        case 11:
            checkBinding(recordedShortcut(first), first.keyCode, customMods);
            recordCommandSpace(NX_DEVICERCMDKEYMASK); break;
        case 12: {
            checkCommand(commandAvailable, first);
            fprintf(stderr, "Settings: both Command keys, rollback, conflicts (macOS: %s), ⌘ Space %s\n",
                    systemKey ? "tested" : "not configured", commandAvailable ? "active" : "already in use");
            NSSegmentedControl *picker = appearancePicker(2);
            NSDictionary *defaults = NSUserDefaults.standardUserDefaults.dictionaryRepresentation;
            NSData *library = libraryData();
            picker.selectedSegment = 1;
            check([picker sendAction:picker.action to:picker.target] && !events.count && settings.visible,
                  @"select Accelerate without closing Settings or sending a controller event");
            check([defaults isEqual:NSUserDefaults.standardUserDefaults.dictionaryRepresentation] && [library isEqual:libraryData()],
                  @"isolated appearance changes leave defaults and the library untouched");
            [setting(@"done") performClick:nil]; break;
        }
        default:
            checkReturnToSearch();
            check(sameAppearance(accelerate, snapshot(panel, nil)), @"Done shows the same Accelerate as Command-2");
            accelerate = nil;
            appearanceKey(kVK_ANSI_1, @"1");
            return NO;
    }
    return YES;
}

static void launchStack(void) {
    NSString *root = NSProcessInfo.processInfo.environment[@"VENA_HOME"];
    switch (step++) {
        case 0: input(@"venafirst"); break;
        case 1:
            check([rows.firstObject[@"target"] isEqual:[root stringByAppendingPathComponent:@"First.app"]], @"first isolated target");
            stageKey(); break;
        case 2: typeNext(@"venasecond"); break;
        case 3:
            check([rows.firstObject[@"target"] isEqual:[root stringByAppendingPathComponent:@"Second.app"]], @"second isolated target");
            stageKey(); break;
        case 4:
            check(automaticTipsFinished && [page[@"count"] intValue] == 2,
                  @"reaching the final tip stops automatic tips on later searches");
            typeNext(@"vena-no-result-cd3932b3"); break;
        case 5:
            check(!rows.count && [page[@"count"] intValue] == 2, @"stack available even with no result");
            key(kVK_Return, @"\r", NSEventModifierFlagShift);
            if ([launchCheck isEqual:@"stack-ready"]) enqueue(@"quit");
            break;
        default:
            check([launchCheck isEqual:@"stack-missing"] && [page[@"notice"] hasPrefix:@"Missing:"] && [page[@"count"] intValue] == 2, @"missing member keeps the whole stack");
            enqueue(@"quit");
    }
}

static void checkTip(NSString *instruction) {
    check(tips.window == panel && !tips.hiddenOrHasHiddenAncestor &&
          NSMaxY(tips.frame) <= NSMinY(scroll.frame), @"tips are visible and do not cover results");
    for (NSView *view in tips.subviews) {
        if (![view isKindOfClass:NSTextField.class]) continue;
        NSTextField *text = (NSTextField *)view;
        if (![text.stringValue containsString:instruction]) continue;
        check(text.fittingSize.width <= NSWidth(text.bounds) + 1, @"the complete next step fits");
        return;
    }
    check(NO, @"the tip follows actual Stack membership");
}

static void checkTipToggle(void) {
    NSText *editor = field.currentEditor;
    NSRange selection = editor.selectedRange;
    NSInteger row = table.selectedRow;
    NSRect before = [panel convertRectToScreen:[field convertRect:field.bounds toView:nil]];
    NSButton *hide = nil;
    for (NSView *view in tips.subviews) if ([view isKindOfClass:NSButton.class]) hide = (NSButton *)view;
    [hide performClick:nil];
    check(tips.hidden && automaticTipsFinished && stackButton(@"TextEdit") && field.currentEditor == editor &&
          NSEqualRanges(editor.selectedRange, selection) && table.selectedRow == row &&
          NSEqualRects(before, [panel convertRectToScreen:[field convertRect:field.bounds toView:nil]]),
          @"hiding tips keeps the next edit, search location, result and Stack");
    key(kVK_ANSI_Slash, @"-", NSEventModifierFlagCommand);
    checkTip(@"another");
    key(kVK_ANSI_7, @"/", NSEventModifierFlagCommand | NSEventModifierFlagShift);
    check(tips.hidden, @"Command Slash on a layout where slash is Shift–7");
    key(kVK_ANSI_Slash, @"/", NSEventModifierFlagCommand);
    checkTip(@"another");
    check(!events.count && field.currentEditor == editor && NSEqualRanges(editor.selectedRange, selection),
          @"replaying a tip leaves the query selected and queues no action");
}

static void drive(void) {
    if ([launchCheck hasPrefix:@"stack-"]) { launchStack(); return; }
    if (launchCheck) {
        switch (step++) {
            case 0: input(@"@Launch check"); break;
            case 1:
                check(firstIs(@"Launch check"), @"select launch fixture");
                enterKey();
                if ([launchCheck isEqual:@"ready"]) enqueue(@"quit");
                break;
            default:
                check([launchCheck isEqual:@"missing"] && [page[@"notice"] hasPrefix:@"Missing:"], @"preflight missing workspace member");
                enqueue(@"quit");
        }
        return;
    }
    if (step == 60 && driveSettings()) return;
    if (rows.count) {
        VenaCell *cell = [table viewAtColumn:0 row:table.selectedRow makeIfNecessary:NO];
        check(cell && [cell.name.stringValue isEqual:rows[table.selectedRow][@"title"]], @"selected result actually displayed");
    }
    switch (step++) {
        case 0:
            check(panel.visible && field.currentEditor && rows.count, @"launch into search");
            checkTip(@"Tab");
            if (!interruptedFirstTips) {
                check(!automaticTipsFinished, @"showing the first tip is not completion");
                interruptedFirstTips = YES;
                onHotKey(NULL, NULL, NULL);
                check(!panel.visible, @"interrupt the first search before adding anything");
                onHotKey(NULL, NULL, NULL);
                step--;
                break;
            }
            check(!automaticTipsFinished, @"tips return after an interrupted first search");
            capture(@"first-stack");
            input(@"txed"); break;
        case 1:
            check(firstIs(@"TextEdit"), @"fuzzy search");
            actionsKey(); break;
        case 2:
            check(firstIs(@"Open"), @"actions for TextEdit");
            check(tips.hidden, @"tips yield to the action drawer");
            capture(@"actions"); escapeKey(); break;
        case 3:
            check([field.stringValue isEqual:@"txed"] && firstIs(@"TextEdit"), @"back restores query");
            stageKey(); break;
        case 4:
            check([page[@"count"] intValue] == 1, @"stage an app");
            checkTip(@"another");
            checkTipToggle();
            capture(@"first-stack-next");
            key(kVK_ANSI_F, @"f", NSEventModifierFlagCommand); break;
        case 5:
            check([field.stringValue isEqual:@"file "], @"enter file search");
            escapeKey(); break;
        case 6:
            check([page[@"count"] intValue] == 1, @"cancel file search without dropping draft");
            input(@"Downloads"); break;
        case 7:
            check(firstIs(@"Downloads") && [rows.firstObject[@"kind"] isEqual:@"folder"], @"find a folder");
            stageKey(); break;
        case 8:
            check([page[@"count"] intValue] == 2 && [rows.firstObject[@"staged"] boolValue], @"stage a folder");
            checkTip(@"Shift");
            captureAppearances(@"first-stack-ready");
            capture(@"staged"); saveKey(); break;
        case 9:
            check([page[@"tool"] isEqual:@"Save Workspace"] && rows.count == 2 && firstIs(@"TextEdit"), @"ordered workspace preview");
            check(tips.hidden, @"no open-once suggestion while naming a workspace");
            [status.menu update];
            check(![status.menu itemWithTitle:@"Stack Tips"].enabled, @"replaying tips cannot reset an unfinished workspace");
            input(@"Deep work"); break;
        case 10:
            capture(@"name"); enterKey(); break;
        case 11:
            check(firstIs(@"Deep work") && [rows.firstObject[@"kind"] isEqual:@"workspace"], @"workspace saved and found");
            capture(@"saved"); actionsKey(); break;
        case 12: input(@"alias"); break;
        case 13:
            check(firstIs(@"Set Alias"), @"filter actions"); enterKey(); break;
        case 14: input(@"desk"); break;
        case 15: enterKey(); break;
        case 16: input(@"DESK"); break;
        case 17:
            check(firstIs(@"Deep work") && [rows.firstObject[@"alias"] isEqual:@"desk"], @"alias search");
            key(kVK_ANSI_P, @"p", NSEventModifierFlagCommand); break;
        case 18:
            check([rows.firstObject[@"pinned"] boolValue], @"pin workspace"); input(@"12 km to mi"); break;
        case 19:
            check([rows.firstObject[@"target"] hasPrefix:@"7.456"], @"unit conversion");
            capture(@"answer"); input(@"/System/Applications/TextEd"); break;
        case 20:
            if ([page[@"empty"] isEqual:@"Loading folder…"]) { step--; break; }
            check(firstIs(@"TextEdit"), @"absolute path completion"); input(@"?"); break;
        case 21:
            check([heading.stringValue isEqual:@"Keyboard Shortcuts"], @"keyboard guide");
            capture(@"help"); escapeKey(); break;
        case 22:
            check(firstIs(@"Deep work"), @"pinned item on home");
            onHotKey(NULL, NULL, NULL);
            check(!panel.visible, @"dismiss completely");
            recallAt = nanos();
            onHotKey(NULL, NULL, NULL); break;
        case 23:
            check(panel.visible && field.currentEditor && firstIs(@"Deep work"), @"reopen and restore");
            actionsKey(); break;
        case 24: input(@"edit work"); break;
        case 25:
            check(firstIs(@"Edit Workspace"), @"edit saved workspace"); enterKey(); break;
        case 26:
            check([page[@"count"] intValue] == 2, @"restore both staged targets"); saveKey(); break;
        case 27:
            check([field.stringValue isEqual:@"Deep work"], @"restore workspace name"); stageKey(); break;
        case 28:
            check(rows.count == 1 && firstIs(@"Downloads"), @"remove only one staged target"); input(@"Writing"); break;
        case 29: enterKey(); break;
        case 30: input(@"desk"); break;
        case 31:
            check(firstIs(@"Writing") && [rows.firstObject[@"pinned"] boolValue], @"renaming keeps pin and alias");
            actionsKey(); break;
        case 32: input(@"remove work"); break;
        case 33: enterKey(); break;
        case 34:
            check(firstIs(@"Cancel"), @"removal defaults to cancel");
            key(kVK_DownArrow, @"\uf701", 0); enterKey(); break;
        case 35:
            check(!firstIs(@"Writing") && [hint.stringValue containsString:@"removed"], @"remove only the workspace");
            input(@"@"); break;
        case 36:
            check(!rows.count, @"no orphaned workspace");
            input(@"file VenaEmpty-53b14e70d8b5"); break;
        case 37:
            if ([page[@"empty"] isEqual:@"Searching…"]) { step--; break; }
            check(!rows.count && [empty.stringValue isEqual:@"No matching files"], @"Spotlight completes empty query");
            input(@"app st"); break;
        case 38:
            check(firstIs(@"App Store"), @"prefix matches the whole app name");
            input(@">pause recent"); break;
        case 39:
            check(firstIs(@"Pause Recent Launches"), @"history pause discoverable"); enterKey(); break;
        case 40:
            check([hint.stringValue containsString:@"paused"], @"pause confirmed");
            onHotKey(NULL, NULL, NULL); onHotKey(NULL, NULL, NULL); break;
        case 41:
            check(tips.hidden, @"tips do not return on the next hotkey invocation");
            [status.menu update];
            check([status.menu itemWithTitle:@"Stack Tips"].enabled, @"tips can be replayed in normal search");
            [host menu:[status.menu itemWithTitle:@"Stack Tips"]];
            checkTip(@"Tab");
            key(kVK_ANSI_Slash, @"/", NSEventModifierFlagCommand);
            check(tips.hidden && !events.count, @"dismiss replayed tips without a search or launch");
            input(@">resume recent"); break;
        case 42:
            check(firstIs(@"Resume Recent Launches"), @"pause persisted across recall"); enterKey(); break;
        case 43:
            check([hint.stringValue containsString:@"resumed"], @"resume confirmed");
            input(@"/System/Applications/"); break;
        case 44: input(@"/System/Applications/Calc"); break;
        case 45:
            if ([page[@"empty"] isEqual:@"Loading folder…"]) { step--; break; }
            check(firstIs(@"Calculator"), @"latest query wins during directory load");
            input(@"/System/Applications/NotAVenaFolder/"); break;
        case 46:
            if ([page[@"empty"] isEqual:@"Loading folder…"]) { step--; break; }
            check(!rows.count && [empty.stringValue containsString:@"Cannot read"], @"inaccessible folder has a distinct state");
            escapeKey(); break;
        case 47:
            check(!guide.hidden && !field.stringValue.length, @"escape from a path returns to suggestions");
            // The app icons are loaded, and the shortcut recorder hasn't changed the binding yet.
            captureAppearances(@"home");
            if (captureDir.length) captureMark();
            [guide performClick:nil]; break;
        case 48:
            check([heading.stringValue isEqual:@"Keyboard Shortcuts"], @"open shortcuts with button"); escapeKey(); break;
        case 49: input(@"/System/Applications/"); break;
        case 50: input(@"/System/Applications/Utilities/"); break;
        case 51: input(@"/System/Applications/TextEdit"); break;
        case 52:
            if ([page[@"empty"] isEqual:@"Loading folder…"]) { step--; break; }
            check(firstIs(@"TextEdit"), @"revisiting a directory ignores superseded loads");
            input(@"Sys"); input(@"txed"); break;
        case 53:
            check(firstIs(@"TextEdit"), @"two edits in one event leave the latest result");
            input(@"   file "); break;
        case 54:
            check([heading.stringValue isEqual:@"Files"] && [files.title hasPrefix:@"Exit"], @"leading whitespace does not change file mode");
            [files performClick:nil]; break;
        case 55:
            check([heading.stringValue isEqual:@"Suggestions"], @"exit file mode with the mouse");
            key(kVK_DownArrow, @"\uf701", 0);
            input(@"txed"); actionsKey(); break;
        case 56: check(firstIs(@"TextEdit"), @"new edit resets selection"); break;
        case 57:
            check([heading.stringValue isEqual:@"TextEdit"] && firstIs(@"Open"), @"queued action uses the new selection");
            escapeKey(); break;
        case 58: {
            check(firstIs(@"TextEdit"), @"back after rapid action restores selection");
            VenaCell *cell = [table viewAtColumn:0 row:0 makeIfNecessary:NO];
            NSAttributedString *title = cell.name.attributedStringValue;
            NSColor *lit = [title attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
            check(![lit isEqual:[title attribute:NSForegroundColorAttributeName atIndex:1 effectiveRange:NULL]] &&
                  [lit isEqual:[title attribute:NSForegroundColorAttributeName atIndex:4 effectiveRange:NULL]], @"show why txed matches TextEdit");
            check(!stage.hidden, @"discoverable stack action");
            capture(@"match");
            [stage performClick:nil]; break;
        }
        case 59: typeNext(@"Downloads"); break;
        case 60:
            check(firstIs(@"Downloads"), @"typing replaced the selected query");
            stageKey(); break;
        case 61:
            appearanceKey(kVK_ANSI_3, @"3");
            appearanceKey(kVK_ANSI_1, @"1");
            typeNext(@"trml"); break;
        case 62:
            check(firstIs(@"Terminal") && ![rows.firstObject[@"staged"] boolValue], @"only prior selections are stacked");
            captureAppearances(@"stack"); stageKey(); break;
        case 63: typeNext(@"Calculator"); break;
        case 64: stageKey(); break;
        case 65: {
            check([page[@"count"] intValue] == 4 && [page[@"stack"] count] == 3, @"overflow counts every item");
            NSButton *more = stackButton(@"+1");
            capture(@"overflow"); [more performClick:nil]; break;
        }
        case 66:
            check(rows.count == 4 && firstIs(@"TextEdit") && [rows.lastObject[@"title"] isEqual:@"Calculator"], @"review all collected items in order");
            escapeKey(); break;
        case 67: [stackButton(@"Downloads") performClick:nil]; break;
        case 68:
            check([page[@"count"] intValue] == 3 && [page[@"stack"][1] hasSuffix:@"/Terminal.app"], @"remove only the clicked member");
            input(@""); break;
        case 69: key(kVK_Delete, @"\177", 0); break;
        case 70:
            check([page[@"count"] intValue] == 2 && [page[@"stack"][1] hasSuffix:@"/Terminal.app"], @"Backspace undoes last pick");
            capture(@"stack-home");
            key(kVK_DownArrow, @"\uf701", 0);
            check(table.selectedRow > 0, @"choose a suggestion below the first");
            appearanceKey(kVK_ANSI_2, @"2");
            appearanceKey(kVK_ANSI_1, @"1");
            escapeKey(); break;
        case 71:
            check(!stackBar && ![page[@"count"] intValue] && field.currentEditor, @"Escape discards the stack without losing focus");
            input(@">new workspace"); break;
        case 72:
            check(firstIs(@"New Workspace"), @"find the workspace builder"); enterKey(); break;
        case 73: input(@"txed"); break;
        case 74: actionsKey(); break;
        case 75:
            check(firstIs(@"Add to Stack"), @"builder offers adding, not launching"); stageKey(); break;
        case 76:
            check([page[@"count"] intValue] == 1 && field.stringValue.length == 0, @"Tab in the action drawer stacks its subject");
            escapeKey(); break;
        case 77:
            check(!stackBar && firstIs(@"Finder"), @"return to search after leaving a draft");
            input(@"/System/Applications/TextEd"); break;
        case 78:
            if ([page[@"empty"] isEqual:@"Loading folder…"]) { step--; break; }
            check(firstIs(@"TextEdit"), @"choose first sibling in a folder"); stageKey(); break;
        case 79: {
            NSTextView *editor = (NSTextView *)field.currentEditor;
            check([[editor.string substringWithRange:editor.selectedRange] isEqual:@"TextEd"], @"Tab preserves folder prefix");
            [editor insertText:@"Calculator" replacementRange:editor.selectedRange]; break;
        }
        case 80:
            check(firstIs(@"Calculator") && [field.stringValue isEqual:@"/System/Applications/Calculator"], @"typing filters the same folder");
            stageKey(); break;
        case 81: escapeKey(); break;
        case 82:
            check([page[@"count"] intValue] == 2 && [heading.stringValue isEqual:@"Suggestions"], @"exit scope with both siblings");
            escapeKey(); break;
        case 83:
            check(!stackBar, @"discard sibling stack");
            latencies = [NSMutableArray array];
            // Fall through to timed native events, including the real field, Blood and AppKit display.
            __attribute__((fallthrough));
        default: {
            if (latencies.count == repetitions) {
                [latencies sortUsingSelector:@selector(compare:)];
                fprintf(stderr,"UI: passed Stack, matches, launch, actions, workspace create/edit/remove, aliases, pin, paths, math, Spotlight, privacy, rapid input and recall\n");
                fprintf(stderr,"Field edit through displayIfNeeded, n=%lu: median %.2f ms, p95 %.2f ms\n",
                    (unsigned long)repetitions, latencies[repetitions / 2].doubleValue, latencies[repetitions * 95 / 100 - 1].doubleValue);
                enqueue(@"quit"); break;
            }
            NSArray *queries = @[@"t", @"tx", @"txe", @"txed", @"12 km to mi"];
            // Film the first search between timed edits, never inside a sample.
            if (captureDir.length && latencies.count > 0 && latencies.count < queries.count)
                capture([@"type-" stringByAppendingString:field.stringValue]);
            NSString *q = queries[latencies.count % queries.count];
            typedAt = nanos(); input(q); break;
        }
    }
}

void vena_present(const uint8_t *p, size_t n) {
    if (!step && !interruptedFirstTips) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            check(NO, panel.visible ? @"no response before UI deadline" : @"test panel lost focus");
        });
        // Do not let physical input into a live test. The driver sends keys
        // straight to this panel and never forwards keys to other applications.
        [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown | NSEventMaskLeftMouseDown
                                             handler:^NSEvent *(NSEvent *event) { (void)event; return nil; }];
    }
    renderPage(p, n);
    uint64_t now = nanos();
    if (!step && !interruptedFirstTips) {
        fprintf(stderr,"Executable initialization through first panel: %.2f ms\n", (now - start) / 1e6);
        captureDir = NSProcessInfo.processInfo.environment[@"VENA_CAPTURES"];
        launchCheck = NSProcessInfo.processInfo.environment[@"VENA_TEST_LAUNCH"];
    }
    if (recallAt) {
        fprintf(stderr,"Warm shortcut handler through panel display: %.2f ms\n", (now - recallAt) / 1e6);
        recallAt = 0;
    }
    if (typedAt) {
        [latencies addObject:@((now - typedAt) / 1e6)];
        typedAt = 0;
    }
    // Queue the next operation immediately after display. Returning without
    // input on a loading frame lets AppKit wait for the real completion.
    @autoreleasepool { drive(); }
}
