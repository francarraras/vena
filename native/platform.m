#import "panel.h"
#import "shortcut.h"
#import <sys/file.h>
#import <sys/stat.h>
#import <errno.h>
#import <unistd.h>

static NSData *response;
static NSMetadataQuery *search;
static id finishedObserver;
static NSArray *matches;
static NSString *completedTerm;
static NSTimer *deadline;
static NSData *initialApps;
static NSProgress *reading;
static NSData *listing;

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

static NSArray *contents(NSString *dir, NSProgress *progress) {
    NSMutableArray *items = [NSMutableArray array];
    NSURL *folderURL = [NSURL fileURLWithPath:dir.stringByExpandingTildeInPath isDirectory:YES];
    NSArray *children = [NSFileManager.defaultManager contentsOfDirectoryAtURL:folderURL includingPropertiesForKeys:@[NSURLIsDirectoryKey] options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
    if (!children) return nil;
    for (NSURL *child in children) {
        if (progress.cancelled) return nil;
        NSNumber *folder;
        if (![child getResourceValue:&folder forKey:NSURLIsDirectoryKey error:nil]) continue;
        NSString *kind = !folder.boolValue ? @"file" : [child.pathExtension.lowercaseString isEqual:@"app"] ? @"app" : @"folder";
        [items addObject:location(child.path, kind)];
    }
    return ordered(items);
}

void stopSearch(void) {
    [deadline invalidate];
    deadline = nil;
    [reading cancel];
    reading = nil;
    listing = nil;
    if (finishedObserver) [NSNotificationCenter.defaultCenter removeObserver:finishedObserver];
    finishedObserver = nil;
    [search stopQuery];
    search = nil;
    matches = nil;
    completedTerm = nil;
}

static void finishListing(NSString *term, NSData *data) {
    stopSearch();
    listing = data ?: [@"null" dataUsingEncoding:NSUTF8StringEncoding];
    completedTerm = term;
    enqueue(@"found");
}

static void limitSearch(NSString *term) {
    deadline = [NSTimer scheduledTimerWithTimeInterval:5 repeats:NO block:^(NSTimer *timer) {
        if (timer == deadline) finishListing(term, nil);
    }];
}

// A cancelled read can still be blocked inside the filesystem. Let the OS
// schedule later requests independently; only the newest token may publish.
static void readDirectory(NSString *dir) {
    stopSearch();
    limitSearch(dir);
    NSProgress *token = [NSProgress progressWithTotalUnitCount:1];
    reading = token;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            if (token.cancelled) return;
            NSArray *files = contents(dir, token);
            if (token.cancelled) return;
            NSData *data = files ? [NSJSONSerialization dataWithJSONObject:files options:0 error:nil] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (token == reading) finishListing(dir, data);
            });
        }
    });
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
    if ([search startQuery]) {
        if (NSApp && search) limitSearch(term);
        return YES;
    }
    stopSearch();
    return NO;
}

uint64_t vena_read(const uint8_t *p, size_t n, const uint8_t *v, size_t m) {
    @autoreleasepool {
        NSString *op = text(p, n), *arg = text(v, m);
        id value;
        if ([op isEqual:@"event"]) value = nextEvent();
        else if ([op isEqual:@"home"]) value = NSHomeDirectory();
        else if ([op isEqual:@"prepare-shortcut"]) value = prepareShortcut(arg) ?: @"";
        else if ([op isEqual:@"type"]) value = kindOf(arg);
        else if ([op isEqual:@"apps"]) {
            if (initialApps) {
                response = initialApps;
                initialApps = nil;
                return response.length;
            }
            value = applications();
        }
        else if ([op isEqual:@"browse"]) {
            value = contents(arg, nil);
            if (!value) return 0;
        }
        else if ([op isEqual:@"results"]) {
            if (![arg isEqual:completedTerm]) return 0;
            completedTerm = nil;
            if (listing) {
                response = listing;
                listing = nil;
                return response.length;
            }
            value = matches;
            matches = nil;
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
        if ([op isEqual:@"begin"]) {
            // Discover applications while AppKit connects to the window server.
            dispatch_group_t ready = dispatch_group_create();
            dispatch_group_async(ready, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                @autoreleasepool {
                    initialApps = [NSJSONSerialization dataWithJSONObject:applications() options:0 error:nil];
                }
            });
            BOOL opened = beginPanel(arg);
            dispatch_group_wait(ready, DISPATCH_TIME_FOREVER);
            return opened;
        }
        else if ([op isEqual:@"commit-shortcut"]) finishShortcut(YES);
        else if ([op isEqual:@"cancel-shortcut"]) finishShortcut(NO);
        else if ([op isEqual:@"hide"]) dismissPanel();
        else if ([op isEqual:@"spotlight"]) return findFiles(arg);
        else if ([op isEqual:@"directory"]) readDirectory(arg);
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

// Keep absolute paths private even when VENA_HOME points to a shared directory.
static BOOL replaceLibrary(int directory, const char *name, const uint8_t *data, size_t len) {
    NSString *temp = [@".vena-" stringByAppendingString:NSUUID.UUID.UUIDString];
    const char *file = temp.fileSystemRepresentation;
    int fd = openat(directory, file, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC, 0600);
    if (fd < 0) return NO;
    while (len) {
        ssize_t written = write(fd, data, len);
        if (written < 0 && errno == EINTR) continue;
        if (written <= 0) break;
        len -= written;
        data += written;
    }
    BOOL ok = !len && fsync(fd) == 0;
    if (close(fd) == 0 && ok && renameat(directory, file, directory, name) == 0) return YES;
    unlinkat(directory, file, 0);
    return NO;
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
        if (flock(fd, LOCK_EX | LOCK_NB) == 0) {
            const char *name = path.lastPathComponent.fileSystemRepresentation;
            struct stat st;
            BOOL exists = fstatat(fd, name, &st, AT_SYMLINK_NOFOLLOW) == 0;
            BOOL same = !oldLen && !exists && errno == ENOENT;
            if (oldLen && exists && S_ISREG(st.st_mode) && st.st_size == (off_t)oldLen) {
                NSData *current = [NSData dataWithContentsOfFile:path];
                same = current.length == oldLen && memcmp(current.bytes, old, oldLen) == 0;
            }
            if (exists && S_ISLNK(st.st_mode)) result = 4;
            else if (!same) result = 2;
            else result = replaceLibrary(fd, name, data, len);
        } else if (errno == EWOULDBLOCK) result = 3;
        close(fd);
        return result;
    }
}
