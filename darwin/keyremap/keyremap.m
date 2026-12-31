// Caps lock is left control in apps with "terminal" in their bundle ID and in the
// apps listed below. It is right command elsewhere.
// Right, not left, so that an app can tell caps lock from the real left command key.
// Right command and right option swap roles in every app.
// macOS itself remaps the key (same mechanism as hidutil); this process never sees typing,
// it only swaps the mapping when the frontmost app changes.
#import <AppKit/AppKit.h>
#import <IOKit/hid/IOHIDProperties.h>
#import <IOKit/hidsystem/IOHIDEventSystemClient.h>

enum : uint64_t { // HID usage page 7 (keyboard) << 32 | usage
    kCaps = 0x700000039, kLCtrl = 0x7000000E0, kROpt = 0x7000000E6, kRCmd = 0x7000000E7,
};

static IOHIDEventSystemClientRef client;
static NSArray *ctrlMap, *cmdMap;

static NSDictionary *pair(uint64_t from, uint64_t to) {
    return @{ @"HIDKeyboardModifierMappingSrc" : @(from), @"HIDKeyboardModifierMappingDst" : @(to) };
}

static BOOL setMap(NSArray *map) {
    return IOHIDEventSystemClientSetProperty(client, CFSTR(kIOHIDUserKeyUsageMapKey), (__bridge CFArrayRef)map);
}

static BOOL wantsControl(NSString *bundleID) {
    if (!bundleID) return NO;
    if ([bundleID rangeOfString:@"terminal" options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;

    static NSSet *apps;
    if (!apps) apps = [NSSet setWithObjects:
        @"com.superlogical.rex",
        @"com.googlecode.iterm2",
        @"net.kovidgoyal.kitty",
        @"io.alacritty",
        @"org.alacritty",
        @"com.microsoft.VSCode",
        @"com.jetbrains.datagrip",
        @"com.utmapp.UTM",
        @"com.vmware.fusion",
        @"com.omnissa.horizon.client.mac",
        nil];
    return [apps containsObject:bundleID];
}

static void appActivated(NSRunningApplication *app) {
    static int current = -1;
    int ctrl = wantsControl(app.bundleIdentifier);
    if (ctrl == current) return;
    if (setMap(ctrl ? ctrlMap : cmdMap)) current = ctrl;
    else fprintf(stderr, "keyremap: could not set the key mapping\n");
}

int main(void) {
    client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault);
    if (!client) return 1;

    NSDictionary *rightCommand = pair(kRCmd, kROpt);
    NSDictionary *rightOption = pair(kROpt, kRCmd);
    ctrlMap = @[ pair(kCaps, kLCtrl), rightCommand, rightOption ];
    cmdMap = @[ pair(kCaps, kRCmd), rightCommand, rightOption ];

    // Put the keys back to normal on exit. Not possible after kill -9; then run:
    //   hidutil property --set '{"UserKeyMapping":[]}'
    static dispatch_source_t sources[3];
    int signals[] = { SIGINT, SIGTERM, SIGHUP };
    for (int i = 0; i < 3; i++) {
        signal(signals[i], SIG_IGN);
        sources[i] = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, signals[i], 0, dispatch_get_main_queue());
        dispatch_source_set_event_handler(sources[i], ^{ setMap(@[]); exit(0); });
        dispatch_resume(sources[i]);
    }

    NSWorkspace *ws = NSWorkspace.sharedWorkspace;
    [ws.notificationCenter addObserverForName:NSWorkspaceDidActivateApplicationNotification object:nil queue:nil
        usingBlock:^(NSNotification *n) { appActivated(n.userInfo[NSWorkspaceApplicationKey]); }];
    appActivated(ws.frontmostApplication);
    CFRunLoopRun();
}
