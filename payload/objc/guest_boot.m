
// ---- LiveContainer Plus: runs inside every app that is opened in a window ----
#include <notify.h>
#include <unistd.h>

static BOOL lcpLogging;

// Diagnostics, off unless enabled in settings: Documents/LCPlus.log in the app's own container
static void lcpLog(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);
static void lcpLog(NSString *fmt, ...) {
    if (!lcpLogging) return;
    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSString *path = [[NSHomeDirectory() stringByAppendingPathComponent:@"Documents"] stringByAppendingPathComponent:@"LCPlus.log"];
    NSData *line = [[NSString stringWithFormat:@"%@ [%d] %@\n", [NSDate date], getpid(), msg] dataUsingEncoding:NSUTF8StringEncoding];
    if (![NSFileManager.defaultManager fileExistsAtPath:path]) {
        [NSFileManager.defaultManager createFileAtPath:path contents:line attributes:nil];
        return;
    }
    NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!h) return;
    if ([h seekToEndOfFile] > 200000) [h truncateFileAtOffset:0];
    [h writeData:line];
    [h closeFile];
}

#pragma mark Touches and keyboard

// Touches and the keyboard belong to this process; the window manager in the host never sees them. A Darwin
// notification named after our pid lets it bring the touched window to the front and lift it above the keyboard.
static char lcpTouchName[80];
static int lcpKeyboardToken = NOTIFY_TOKEN_INVALID;
static IMP lcpOrigSendEvent;

static void lcpSendEvent(id self, SEL _cmd, UIEvent *event) {
    static NSTimeInterval last;
    if (event.type == UIEventTypeTouches && event.timestamp - last > 0.2) {
        for (UITouch *touch in event.allTouches) {
            if (touch.phase != UITouchPhaseBegan) continue;
            last = event.timestamp;
            notify_post(lcpTouchName);
            break;
        }
    }
    ((void (*)(id, SEL, UIEvent *))lcpOrigSendEvent)(self, _cmd, event);
}

static void lcpPostKeyboard(NSNotification *note, BOOL hidden) {
    // Every visible app hears about every keyboard; only the one that owns it may report it
    NSNumber *local = note.userInfo[@"UIKeyboardIsLocalUserInfoKey"];
    if (local && !local.boolValue) return;
    CGRect end = [note.userInfo[@"UIKeyboardFrameEndUserInfoKey"] CGRectValue];
    UIScreen *screen = [NSClassFromString(@"UIScreen") mainScreen];
    CGFloat bottom = screen.bounds.size.height;
    BOOL docked = !hidden && end.origin.y < bottom - 1 && end.origin.y + end.size.height >= bottom - 1;
    notify_set_state(lcpKeyboardToken, docked ? (uint64_t)MAX(0, end.size.height) : 0);
    notify_post([NSString stringWithFormat:@"com.kdt.livecontainer.plus.%d.keyboard", getpid()].UTF8String);
}

static void lcpInstallWindowEvents(void) {
    snprintf(lcpTouchName, sizeof(lcpTouchName), "com.kdt.livecontainer.plus.%d.touch", getpid());
    NSString *keyboard = [NSString stringWithFormat:@"com.kdt.livecontainer.plus.%d.keyboard", getpid()];
    notify_register_check(keyboard.UTF8String, &lcpKeyboardToken);
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    // UIKit is loaded by the app itself, so wait for it
    [center addObserverForName:@"UIApplicationDidFinishLaunchingNotification" object:nil queue:nil usingBlock:^(NSNotification *note) {
        Method m = class_getInstanceMethod(NSClassFromString(@"UIWindow"), @selector(sendEvent:));
        if (m && !lcpOrigSendEvent) lcpOrigSendEvent = method_setImplementation(m, (IMP)lcpSendEvent);
    }];
    [center addObserverForName:@"UIKeyboardWillChangeFrameNotification" object:nil queue:nil usingBlock:^(NSNotification *note) { lcpPostKeyboard(note, NO); }];
    [center addObserverForName:@"UIKeyboardWillHideNotification" object:nil queue:nil usingBlock:^(NSNotification *note) { lcpPostKeyboard(note, YES); }];
}

#pragma mark Audio

// iOS pauses one process when another activates a non-mixable audio session, and every window is its own process.
// Categories that allow it get the "mix with others" option.
static IMP lcpOrigCatErr, lcpOrigCatOpt, lcpOrigCatModeOpt, lcpOrigCatModePolicyOpt;

static BOOL lcpMixable(NSString *category) {
    return [category isEqualToString:@"AVAudioSessionCategoryPlayback"]
        || [category isEqualToString:@"AVAudioSessionCategoryPlayAndRecord"]
        || [category isEqualToString:@"AVAudioSessionCategoryMultiRoute"];
}

static BOOL lcpCatErr(id self, SEL _cmd, NSString *category, NSError **error) {
    lcpLog(@"setCategory:%@", category);
    if (lcpMixable(category) && lcpOrigCatOpt) {
        return ((BOOL (*)(id, SEL, NSString *, NSUInteger, NSError **))lcpOrigCatOpt)(self, sel_registerName("setCategory:withOptions:error:"), category, 1, error);
    }
    return ((BOOL (*)(id, SEL, NSString *, NSError **))lcpOrigCatErr)(self, _cmd, category, error);
}

static BOOL lcpCatOpt(id self, SEL _cmd, NSString *category, NSUInteger options, NSError **error) {
    lcpLog(@"setCategory:%@ options:%lu", category, (unsigned long)options);
    if (lcpMixable(category)) options |= 1; // AVAudioSessionCategoryOptionMixWithOthers
    return ((BOOL (*)(id, SEL, NSString *, NSUInteger, NSError **))lcpOrigCatOpt)(self, _cmd, category, options, error);
}

static BOOL lcpCatModeOpt(id self, SEL _cmd, NSString *category, NSString *mode, NSUInteger options, NSError **error) {
    lcpLog(@"setCategory:%@ mode:%@ options:%lu", category, mode, (unsigned long)options);
    if (lcpMixable(category)) options |= 1;
    return ((BOOL (*)(id, SEL, NSString *, NSString *, NSUInteger, NSError **))lcpOrigCatModeOpt)(self, _cmd, category, mode, options, error);
}

static BOOL lcpCatModePolicyOpt(id self, SEL _cmd, NSString *category, NSString *mode, NSUInteger policy, NSUInteger options, NSError **error) {
    lcpLog(@"setCategory:%@ mode:%@ policy:%lu options:%lu", category, mode, (unsigned long)policy, (unsigned long)options);
    if (lcpMixable(category)) {
        options |= 1;
        policy = 0; // long-form routing can't be mixed
    }
    return ((BOOL (*)(id, SEL, NSString *, NSString *, NSUInteger, NSUInteger, NSError **))lcpOrigCatModePolicyOpt)(self, _cmd, category, mode, policy, options, error);
}

static void lcpInstallAudioMixing(void) {
    dlopen("/System/Library/Frameworks/AVFAudio.framework/AVFAudio", RTLD_NOW);
    Class c = NSClassFromString(@"AVAudioSession");
    if (!c) return;
    struct { const char *sel; IMP imp; IMP *orig; } hooks[] = {
        { "setCategory:error:", (IMP)lcpCatErr, &lcpOrigCatErr },
        { "setCategory:withOptions:error:", (IMP)lcpCatOpt, &lcpOrigCatOpt },
        { "setCategory:mode:options:error:", (IMP)lcpCatModeOpt, &lcpOrigCatModeOpt },
        { "setCategory:mode:routeSharingPolicy:options:error:", (IMP)lcpCatModePolicyOpt, &lcpOrigCatModePolicyOpt },
    };
    for (size_t i = 0; i < sizeof(hooks) / sizeof(hooks[0]); i++) {
        Method m = class_getInstanceMethod(c, sel_registerName(hooks[i].sel));
        if (m) *hooks[i].orig = method_setImplementation(m, hooks[i].imp);
    }
    [NSNotificationCenter.defaultCenter addObserverForName:@"AVAudioSessionInterruptionNotification" object:nil queue:nil usingBlock:^(NSNotification *note) {
        lcpLog(@"interruption %@", note.userInfo);
    }];
}

static void LCPlusGuestInstall(NSDictionary *options) {
    if (!options) return;
    lcpLogging = [options[@"log"] boolValue];
    if ([options[@"windowEvents"] boolValue]) lcpInstallWindowEvents();
    if ([options[@"mixAudio"] boolValue]) lcpInstallAudioMixing();
}
// ---- end of LiveContainer Plus ----

