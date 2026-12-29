#import "shortcut.h"
#include <stdio.h>

typedef struct { UInt32 code, modifiers; } Chord;
static const struct { NSString * __unsafe_unretained token; Chord chord; } presets[] = {
    { @"command", { kVK_Space, cmdKey } },
    { @"option",  { kVK_Space, optionKey } },
    { @"control", { kVK_Space, controlKey | optionKey } },
    { @"v",       { kVK_ANSI_V, controlKey | optionKey } },
    { nil, { 0, 0 } }
};

// Store physical keys, not the characters produced by Option, Shift or a particular input source.
#define CAP(k) [kVK_ANSI_##k] = @#k
static NSString *const keyCaps[] = {
    CAP(A), CAP(B), CAP(C), CAP(D), CAP(E), CAP(F), CAP(G), CAP(H), CAP(I), CAP(J),
    CAP(K), CAP(L), CAP(M), CAP(N), CAP(O), CAP(P), CAP(Q), CAP(R), CAP(S), CAP(T),
    CAP(U), CAP(V), CAP(W), CAP(X), CAP(Y), CAP(Z),
    CAP(0), CAP(1), CAP(2), CAP(3), CAP(4), CAP(5), CAP(6), CAP(7), CAP(8), CAP(9),
    [kVK_Space] = @"Space"
};
#undef CAP

static NSString *tokenFor(Chord chord) {
    if (chord.code >= sizeof(keyCaps) / sizeof(*keyCaps) || !keyCaps[chord.code]) return nil;
    const UInt32 primary = cmdKey | controlKey | optionKey;
    if (chord.modifiers & ~(primary | shiftKey)) return nil;
    // Leave typing and single-modifier editing shortcuts (including Shift-Command) alone.
    if (__builtin_popcount(chord.modifiers & primary) < (chord.code == kVK_Space ? 1 : 2)) return nil;
    for (NSUInteger i = 0; presets[i].token; i++) {
        Chord p = presets[i].chord;
        if (p.code == chord.code && p.modifiers == chord.modifiers) return presets[i].token;
    }
    return [NSString stringWithFormat:@"custom:%04x:%02x", chord.modifiers, chord.code];
}

static BOOL decodeShortcut(NSString *key, Chord *chord) {
    for (NSUInteger i = 0; presets[i].token; i++) {
        if ([key isEqualToString:presets[i].token]) {
            *chord = presets[i].chord;
            return YES;
        }
    }
    if (key.length != sizeof("custom:0000:00") - 1) return NO;
    const char *text = key.UTF8String;
    if (!text || sscanf(text, "custom:%4x:%2x", &chord->modifiers, &chord->code) != 2) return NO;
    // Apply the recorder's rules to saved values too, rejecting aliases and partial parses.
    return [tokenFor(*chord) isEqualToString:key];
}

NSString *recordedShortcut(NSEvent *event) {
    if (event.type != NSEventTypeKeyDown || event.isARepeat) return nil;
    NSEventModifierFlags flags = event.modifierFlags;
    if (flags & (NSEventModifierFlagFunction | NSEventModifierFlagNumericPad | NSEventModifierFlagHelp)) return nil;
    UInt32 modifiers = 0;
    if (flags & NSEventModifierFlagControl) modifiers |= controlKey;
    if (flags & NSEventModifierFlagOption) modifiers |= optionKey;
    if (flags & NSEventModifierFlagShift) modifiers |= shiftKey;
    if (flags & NSEventModifierFlagCommand) modifiers |= cmdKey; // Both Command keys.
    return tokenFor((Chord){ event.keyCode, modifiers });
}

static NSString *keyLabel(UInt32 code) {
    if (code == kVK_Space) return @"Space";
    TISInputSourceRef source = TISCopyCurrentKeyboardLayoutInputSource();
    if (!source) return keyCaps[code];
    CFDataRef data = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData);
    UInt32 dead = 0;
    UniChar ch;
    UniCharCount length;
    BOOL translated = data && UCKeyTranslate((const UCKeyboardLayout *)CFDataGetBytePtr(data),
        (UInt16)code, kUCKeyActionDisplay, 0, LMGetKbdType(), kUCKeyTranslateNoDeadKeysMask,
        &dead, 1, &length, &ch) == noErr && length == 1;
    CFRelease(source);
    if (translated && [NSCharacterSet.alphanumericCharacterSet characterIsMember:ch])
        return [NSString stringWithCharacters:&ch length:1].uppercaseString;
    return keyCaps[code];
}

static NSString *shortcutText(NSString *key, BOOL compact) {
    if (!key.length) return @"Menu bar only";
    Chord chord;
    if (!decodeShortcut(key, &chord)) return @"Unknown shortcut";
    NSMutableString *text = [NSMutableString string];
    if (chord.modifiers & controlKey) [text appendString:compact ? @"⌃ " : @"Control + "];
    if (chord.modifiers & optionKey) [text appendString:compact ? @"⌥ " : @"Option + "];
    if (chord.modifiers & shiftKey) [text appendString:compact ? @"⇧ " : @"Shift + "];
    if (chord.modifiers & cmdKey) [text appendString:compact ? @"⌘ " : @"Command + "];
    [text appendString:keyLabel(chord.code)];
    return text;
}

NSString *shortcutTitle(NSString *key) { return shortcutText(key, YES); }
NSString *shortcutName(NSString *key) { return shortcutText(key, NO); }

static BOOL listening;
static EventHotKeyRef active, pending;
static NSString *activeKey = @"", *pendingKey;

NSString *currentKey(void) { return activeKey; }

static NSString *conflict(NSString *key, BOOL system) {
    if (system && [key isEqualToString:@"command"])
        return @"macOS uses ⌘ Space. In Keyboard Shortcuts → Spotlight, change “Show Spotlight search” if it matches, then try again.";
    return [NSString stringWithFormat:system ? @"macOS uses %@. Change it in Keyboard Shortcuts or choose another."
                                             : @"%@ isn’t available. Check other apps or choose another shortcut.",
                                      shortcutTitle(key)];
}

NSString *prepareShortcut(NSString *key) {
    if ([key isEqualToString:@""]) {
        pendingKey = @"";
        return nil;
    }
    Chord chord;
    if (!decodeShortcut(key, &chord)) return @"Choose a shortcut or record a new one.";
    if (!listening) return @"Vena couldn’t start global shortcuts. Quit and reopen Vena to try again.";

    // Exclusive registration alone doesn't catch every system shortcut. Recheck after each settings change.
    CFArrayRef list;
    if (CopySymbolicHotKeys(&list) != noErr) return @"Vena couldn’t check macOS keyboard shortcuts. Try again.";
    NSArray *shortcuts = CFBridgingRelease(list);
    for (NSDictionary *item in shortcuts) {
        if ([item[(__bridge NSString *)kHISymbolicHotKeyEnabled] boolValue] &&
            [item[(__bridge NSString *)kHISymbolicHotKeyCode] unsignedIntValue] == chord.code &&
            [item[(__bridge NSString *)kHISymbolicHotKeyModifiers] unsignedIntValue] == chord.modifiers)
            return conflict(key, YES);
    }
    if ([key isEqualToString:activeKey]) return nil;
    static UInt32 nextID;
    EventHotKeyID identifier = { 'Vena', ++nextID };
    EventHotKeyRef reservation;
    if (RegisterEventHotKey(chord.code, chord.modifiers, identifier, GetApplicationEventTarget(),
                            kEventHotKeyExclusive, &reservation) != noErr) return conflict(key, NO);
    pending = reservation;
    pendingKey = [key copy];
    return nil;
}

void finishShortcut(BOOL commit) {
    if (!pendingKey) return;
    EventHotKeyRef release = commit ? active : pending;
    if (commit) {
        active = pending;
        activeKey = pendingKey;
    }
    if (release) UnregisterEventHotKey(release);
    pending = NULL;
    pendingKey = nil;
}

void startShortcuts(NSString *preferred, EventHandlerUPP handler) {
    EventTypeSpec spec = { kEventClassKeyboard, kEventHotKeyPressed };
    listening = InstallApplicationEventHandler(handler, 1, &spec, NULL, NULL) == noErr;
    if (!listening) return;
    for (NSString *key in [NSOrderedSet orderedSetWithArray:@[preferred, @"option", @"control", @"v"]]) {
        if (!prepareShortcut(key)) {
            finishShortcut(YES);
            break;
        }
    }
}
