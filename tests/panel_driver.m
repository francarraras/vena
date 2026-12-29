// Compiled into the isolated UI test executable only. Observe each completed
// frame, then send the next input to this panel, never to the system keyboard.
#define vena_present renderPage
#import "../native/panel.m"
#undef vena_present
#import <mach/mach_time.h>

static uint64_t start, typedAt, recallAt;
static NSMutableArray<NSNumber *> *latencies;
static NSString *captureDir;
static NSString *launchCheck;
static NSUInteger step;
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

static void key(unsigned short code, NSString *chars, NSEventModifierFlags mods) {
    [panel sendEvent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:mods
        timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:panel.windowNumber context:nil
        characters:chars charactersIgnoringModifiers:chars isARepeat:NO keyCode:code]];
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
static void capture(NSString *name) {
    if (!captureDir.length) return;
    NSView *view = panel.contentView;
    NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:rep];
    NSString *path = [captureDir stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"png"]];
    check([[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path atomically:YES], @"write UI capture");
}
static BOOL firstIs(NSString *title) { return [rows.firstObject[@"title"] isEqual:title]; }
static void drive(void) {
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
    if (rows.count) {
        VenaCell *cell = [table viewAtColumn:0 row:table.selectedRow makeIfNecessary:NO];
        check(cell && [cell.name.stringValue isEqual:rows[table.selectedRow][@"title"]], @"selected result actually displayed");
    }
    switch (step++) {
        case 0:
            check(panel.visible && field.currentEditor && rows.count, @"launch into search");
            capture(@"home"); input(@"txed"); break;
        case 1:
            check(firstIs(@"TextEdit"), @"fuzzy search");
            capture(@"match"); actionsKey(); break;
        case 2:
            check(firstIs(@"Open"), @"actions for TextEdit");
            capture(@"actions"); escapeKey(); break;
        case 3:
            check([field.stringValue isEqual:@"txed"] && firstIs(@"TextEdit"), @"back restores query");
            stageKey(); break;
        case 4:
            check([page[@"count"] intValue] == 1, @"stage an app");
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
            capture(@"staged"); saveKey(); break;
        case 9:
            check([page[@"tool"] isEqual:@"Save Workspace"] && rows.count == 2 && firstIs(@"TextEdit"), @"ordered workspace preview");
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
        case 41: input(@">resume recent"); break;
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
        case 58:
            check(firstIs(@"TextEdit"), @"back after rapid action restores selection");
            latencies = [NSMutableArray array];
            // Fall through to timed native events, including the real field, Blood and AppKit display.
            __attribute__((fallthrough));
        default: {
            if (latencies.count == repetitions) {
                [latencies sortUsingSelector:@selector(compare:)];
                fprintf(stderr,"UI: passed launch, actions, workspace create/edit/remove, aliases, pin, paths, math, Spotlight, privacy, rapid input and recall\n");
                fprintf(stderr,"Field edit through displayIfNeeded, n=%lu: median %.2f ms, p95 %.2f ms\n",
                    (unsigned long)repetitions, latencies[repetitions / 2].doubleValue, latencies[repetitions * 95 / 100 - 1].doubleValue);
                enqueue(@"quit"); break;
            }
            NSArray *queries = @[@"t", @"tx", @"txe", @"txed", @"12 km to mi"];
            NSString *q = queries[latencies.count % queries.count];
            typedAt = nanos(); input(q); break;
        }
    }
}

void vena_present(const uint8_t *p, size_t n) {
    if (!step) {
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
    if (!step) {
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
