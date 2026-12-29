#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>

NS_ASSUME_NONNULL_BEGIN

NSString *currentKey(void);
NSString *shortcutTitle(NSString *key);
NSString *shortcutName(NSString *key);
NSString * _Nullable recordedShortcut(NSEvent *event);

// On success (nil), finish with the result of saving the preference.
NSString * _Nullable prepareShortcut(NSString *key);
void finishShortcut(BOOL commit);
void startShortcuts(NSString *preferred, EventHandlerUPP handler);

NS_ASSUME_NONNULL_END
