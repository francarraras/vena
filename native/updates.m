#import "updates.h"
#import <Sparkle/SPUStandardUpdaterController.h>
#import <Sparkle/SPUUpdater.h>

static SPUStandardUpdaterController *controller;
static NSString *const checkTitle = @"Check for Updates…";

void addUpdateMenuItem(NSMenu *menu) {
    // Blood's linker accepts system frameworks, not a private framework search
    // path. Load only our embedded copy, and only for the bundled GUI app.
    NSBundle *app = NSBundle.mainBundle;
    if (app.bundleIdentifier) {
        NSURL *url = [app.privateFrameworksURL URLByAppendingPathComponent:@"Sparkle.framework"];
        Class updater = [[NSBundle bundleWithURL:url] classNamed:@"SPUStandardUpdaterController"];
        controller = [[updater alloc] initWithUpdaterDelegate:nil userDriverDelegate:nil];
    }
    NSMenuItem *item = [menu addItemWithTitle:checkTitle action:controller ? @selector(checkForUpdates:) : NULL keyEquivalent:@""];
    item.target = controller;
}

BOOL updateSessionInProgress(void) {
    return controller.updater.sessionInProgress;
}

NSButton *updateButton(void) {
    NSButton *button = [NSButton buttonWithTitle:checkTitle target:controller action:@selector(checkForUpdates:)];
    if (controller) {
        [button bind:NSEnabledBinding toObject:controller.updater withKeyPath:@"canCheckForUpdates" options:nil];
    } else {
        button.enabled = NO;
        button.toolTip = @"Open a complete copy of Vena.app to check for updates.";
    }
    return button;
}
