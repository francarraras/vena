#import "panel.h"
#import <sys/file.h>
#import <unistd.h>

static NSData *response;
static NSMetadataQuery *search;
static id finishedObserver;
static NSArray *matches;
static NSString *completedTerm;

static NSString *text(const uint8_t *p, size_t n) {
    return [[NSString alloc] initWithBytes:p length:n encoding:NSUTF8StringEncoding];
}

static NSString *kindOf(NSString *path) {
    BOOL directory = NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&directory]) return @"";
    if (!directory) return @"file";
    return [path.pathExtension.lowercaseString isEqual:@"app"] ? @"app" : @"folder";
}

static NSDictionary *location(NSString *path, NSString *kind) {
    NSString *name = path.lastPathComponent;
    if ([kind isEqual:@"app"]) name = name.stringByDeletingPathExtension;
    return @{@"title": name, @"target": path, @"kind": kind};
}

static NSArray *ordered(NSMutableArray *items) {
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSComparisonResult order = [a[@"title"] localizedStandardCompare:b[@"title"]];
        return order == NSOrderedSame ? [a[@"target"] compare:b[@"target"]] : order;
    }];
    return items;
}

static NSArray *applications(void) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSMutableArray *items = [NSMutableArray array];
    // Some system apps have only a hidden symlink in /Applications.
    NSArray *roots = @[@"/Applications", @"/System/Applications", @"/System/Cryptexes/App/System/Applications",
                       @"/System/Library/CoreServices/Applications", [@"~/Applications" stringByExpandingTildeInPath]];
    for (NSString *root in roots) {
        NSDirectoryEnumerator *it = [fm enumeratorAtURL:[NSURL fileURLWithPath:root isDirectory:YES] includingPropertiesForKeys:@[NSURLIsDirectoryKey] options:NSDirectoryEnumerationSkipsHiddenFiles | NSDirectoryEnumerationSkipsPackageDescendants errorHandler:nil];
        for (NSURL *url in it) {
            if (it.level >= 3) [it skipDescendants];
            if (![url.pathExtension.lowercaseString isEqual:@"app"]) continue;
            [it skipDescendants];
            [items addObject:location(url.path, @"app")];
        }
    }
    [items addObject:location(@"/System/Library/CoreServices/Finder.app", @"app")];
    [items addObject:@{@"title": @"Home", @"target": NSHomeDirectory(), @"kind": @"folder"}];
    for (NSString *path in @[@"~/Downloads", @"~/Desktop", @"~/Documents", @"~/Pictures", @"~/Movies", @"~/Music", @"/Applications", @"/System/Applications/Utilities"]) {
        [items addObject:location(path.stringByExpandingTildeInPath, @"folder")];
    }
    return ordered(items);
}

static NSArray *contents(NSString *dir) {
    NSMutableArray *items = [NSMutableArray array];
    NSArray *children = [NSFileManager.defaultManager contentsOfDirectoryAtURL:[NSURL fileURLWithPath:dir isDirectory:YES] includingPropertiesForKeys:@[NSURLIsDirectoryKey] options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
    for (NSURL *child in children) {
        NSNumber *folder;
        if (![child getResourceValue:&folder forKey:NSURLIsDirectoryKey error:nil]) continue;
        NSString *kind = !folder.boolValue ? @"file" : [child.pathExtension.lowercaseString isEqual:@"app"] ? @"app" : @"folder";
        [items addObject:location(child.path, kind)];
    }
    return ordered(items);
}

void stopSearch(void) {
    if (finishedObserver) [NSNotificationCenter.defaultCenter removeObserver:finishedObserver];
    finishedObserver = nil;
    [search stopQuery];
    search = nil;
    matches = nil;
    completedTerm = nil;
}

static BOOL findFiles(NSString *term) {
    stopSearch();
    if (!term.length) return YES;
    search = [NSMetadataQuery new];
    search.searchScopes = @[NSMetadataQueryUserHomeScope];
    search.sortDescriptors = @[[NSSortDescriptor sortDescriptorWithKey:NSMetadataItemFSContentChangeDateKey ascending:NO]];
    search.predicate = [NSPredicate predicateWithFormat:@"%K CONTAINS[cd] %@", NSMetadataItemFSNameKey, term];
    finishedObserver = [NSNotificationCenter.defaultCenter addObserverForName:NSMetadataQueryDidFinishGatheringNotification object:search queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        if (note.object != search) return;
        [search disableUpdates];
        NSMutableArray *found = [NSMutableArray array];
        NSString *library = [NSHomeDirectory() stringByAppendingString:@"/Library/"];
        for (NSUInteger i = 0; i < search.resultCount && found.count < 100; i++) {
            NSMetadataItem *entry = [search resultAtIndex:i];
            NSString *path = [entry valueForAttribute:NSMetadataItemPathKey];
            if (!path || [path hasPrefix:library] || [path containsString:@"/."]) continue;
            NSString *kind = kindOf(path);
            if (kind.length) [found addObject:location(path, kind)];
        }
        stopSearch();
        matches = found;
        completedTerm = term;
        if (NSApp) enqueue(@"found");
    }];
    if ([search startQuery]) return YES;
    stopSearch();
    return NO;
}

uint64_t vena_read(const uint8_t *p, size_t n, const uint8_t *v, size_t m) {
    @autoreleasepool {
        NSString *op = text(p, n), *arg = text(v, m);
        id value;
        if ([op isEqual:@"event"]) value = nextEvent();
        else if ([op isEqual:@"home"]) value = NSHomeDirectory();
        else if ([op isEqual:@"shortcut"]) value = currentKey();
        else if ([op isEqual:@"type"]) value = kindOf(arg);
        else if ([op isEqual:@"apps"]) value = applications();
        else if ([op isEqual:@"browse"]) value = contents(arg);
        else if ([op isEqual:@"results"]) {
            if (![arg isEqual:completedTerm]) return 0;
            value = matches;
            matches = nil;
            completedTerm = nil;
        }
        else if ([op isEqual:@"files"]) {
            // The CLI doesn't have the panel's event loop to deliver Spotlight notifications.
            if (!arg.length) value = @[];
            else {
                if (!findFiles(arg)) return 0;
                NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:3];
                while (search && limit.timeIntervalSinceNow > 0) {
                    [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:limit];
                }
                if (search) { stopSearch(); return 0; }
                value = matches;
                matches = nil;
            }
        }
        else return 0;
        response = [value isKindOfClass:NSString.class] ? [value dataUsingEncoding:NSUTF8StringEncoding] : [NSJSONSerialization dataWithJSONObject:value options:0 error:nil];
        return response.length;
    }
}

void vena_copy(uint8_t *dest, size_t length) {
    @autoreleasepool {
        [response getBytes:dest length:length];
        response = nil;
    }
}

uint64_t vena_run(const uint8_t *p, size_t n, const uint8_t *v, size_t m) {
    @autoreleasepool {
        NSString *op = text(p, n), *arg = text(v, m);
        if ([op isEqual:@"begin"]) return beginPanel(arg);
        else if ([op isEqual:@"bind"]) return bindKey(arg);
        else if ([op isEqual:@"hide"]) dismissPanel();
        else if ([op isEqual:@"spotlight"]) return findFiles(arg);
        else if ([op isEqual:@"open"]) return [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:arg]];
        else if ([op isEqual:@"setting"]) return [arg hasPrefix:@"x-apple.systempreferences:"] && [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:arg]];
        else if ([op isEqual:@"reveal"]) {
            if (!kindOf(arg).length) return 0;
            [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[[NSURL fileURLWithPath:arg]]];
        } else if ([op isEqual:@"copy"]) {
            NSPasteboard *board = NSPasteboard.generalPasteboard;
            [board clearContents];
            return [board setString:arg forType:NSPasteboardTypeString];
        } else if ([op isEqual:@"error"]) {
            [NSApplication sharedApplication];
            NSAlert *alert = [NSAlert new];
            alert.messageText = @"Vena could not open the library";
            alert.informativeText = arg;
            [alert runModal];
        } else return 0;
        return 1;
    }
}

// Serialize GUI and CLI updates on the parent directory, not the inode we replace.
uint64_t vena_save(const uint8_t *p, size_t n, const uint8_t *old, size_t oldLen, const uint8_t *data, size_t len) {
    @autoreleasepool {
        NSString *path = text(p, n), *dir = path.stringByDeletingLastPathComponent;
        NSFileManager *fm = NSFileManager.defaultManager;
        if (![fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:nil]) return 0;
        int fd = open(dir.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
        if (fd < 0) return 0;
        uint64_t result = 0;
        if (flock(fd, LOCK_EX) == 0) {
            NSData *current = [NSData dataWithContentsOfFile:path];
            BOOL same = oldLen ? (current.length == oldLen && memcmp(current.bytes, old, oldLen) == 0) : ![fm fileExistsAtPath:path];
            if (!same) result = 2;
            else result = [[NSData dataWithBytesNoCopy:(void *)data length:len freeWhenDone:NO] writeToFile:path options:NSDataWritingAtomic error:nil];
        }
        close(fd);
        return result;
    }
}
