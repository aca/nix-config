//! Start, keys and system events. See README.md.
const std = @import("std");
const wm = @import("wm.zig");
const os = @import("os.zig");
const launch = @import("launch.zig");
const bar = @import("bar.zig");
const Panel = @import("panel.zig").Panel;
const swipe = @import("swipe.zig");
const switcher = @import("switch.zig");
const Ref = os.Ref;

pub const panic = std.debug.no_panic; // traps, without the code for stack traces

// ---- Settings ----

/// The left command key, as a device-dependent flag of <IOKit/hidsystem/IOLLEvent.h>.
/// Not the right one (0x10): keyremap makes caps lock that, for the shortcuts of
/// applications that the keys below take away.
const mod: u64 = 0x08;
const mod_code = 55; // the same key in key events
/// Unused for so many ms, the key is left to the applications until it is pressed again.
const patience = 3000;

const launch_code = 36; // return
const switch_code = 48; // tab
const resize_code = 6; // z
const escape_code = 53;

/// Go to an application, or start it.
const AppKey = struct { code: i64, app: launch.Target };
const app_keys = [_]AppKey{
    .{ .code = 7, .app = .{ .id = "local.zterm.terminal", .path = "/Users/rok/Applications/Home Manager Apps/ZTerm.app" } }, // x
    .{ .code = 8, .app = .{ .id = "com.vivaldi.Vivaldi", .path = "/Applications/Vivaldi.app" } }, // c
};

const Key = struct { code: i64, cmd: wm.Command };
const directions = [_]Key{ // places on an ANSI keyboard, whatever the input source
    .{ .code = 4, .cmd = .left }, // h
    .{ .code = 38, .cmd = .down }, // j
    .{ .code = 40, .cmd = .up }, // k
    .{ .code = 37, .cmd = .right }, // l
};
const keys = directions ++ [_]Key{
    .{ .code = 18, .cmd = .{ .desk = 0 } }, // 1
    .{ .code = 19, .cmd = .{ .desk = 1 } },
    .{ .code = 20, .cmd = .{ .desk = 2 } },
    .{ .code = 21, .cmd = .{ .desk = 3 } },
    .{ .code = 23, .cmd = .{ .desk = 4 } },
    .{ .code = 22, .cmd = .{ .desk = 5 } },
    .{ .code = 26, .cmd = .{ .desk = 6 } },
    .{ .code = 28, .cmd = .{ .desk = 7 } },
    .{ .code = 25, .cmd = .{ .desk = 8 } }, // 9
    .{ .code = 41, .cmd = .{ .desk_step = -1 } }, // ;
    .{ .code = 39, .cmd = .{ .desk_step = 1 } }, // '
    .{ .code = 33, .cmd = .{ .monitor_step = -1 } }, // [
    .{ .code = 30, .cmd = .{ .monitor_step = 1 } }, // ]
    .{ .code = 3, .cmd = .zoom }, // f
};

// ---- Keys ----

const shift: u64 = 0x20000;
const control: u64 = 0x40000;
const option: u64 = 0x80000;
const caps: u64 = 0x10; // right command, which is what keyremap makes of caps lock
const mouse_down = 1;
const mouse_up = 2;
const key_down = 10;
const key_up = 11;
const flags_changed = 12;
const timed_out = 0xfffffffe;

const TapCallback = *const fn (?*anyopaque, u32, Ref, ?*anyopaque) callconv(.c) ?Ref;
extern "c" fn CGEventTapCreate(u32, u32, u32, u64, TapCallback, ?*anyopaque) ?Ref;
extern "c" fn CFMachPortCreateRunLoopSource(?Ref, Ref, isize) Ref;
extern "c" fn CGEventGetFlags(Ref) u64;
extern "c" fn CGEventGetIntegerValueField(Ref, u32) i64;

extern "c" fn CFRunLoopGetCurrent() Ref;
extern "c" fn pthread_create(*Ref, ?*const anyopaque, *const fn (?*anyopaque) callconv(.c) ?*anyopaque, ?*anyopaque) c_int;
extern "c" fn pthread_set_qos_class_self_np(c_uint, c_int) c_int;
extern "c" fn dispatch_semaphore_create(isize) Ref;
extern "c" fn dispatch_semaphore_signal(Ref) isize;
extern "c" fn dispatch_semaphore_wait(Ref, u64) isize;

var ready: Ref = undefined;
var mod_tap: ?Ref = null;
var key_tap: ?Ref = null;
var click_tap: ?Ref = null;
var held = false; // the modifier is down and still in use
var taken: i64 = -1; // the key of the last command
var used_at: u64 = 0; // when the modifier was pressed, or used for a command, last
var resizing = false; // until escape, whether or not the modifier is down

// All input of the user waits until a tap has answered. So the taps have a thread that does
// nothing else, and the main thread, which can be busy, gets the commands afterwards.
fn listen(_: ?*anyopaque) callconv(.c) ?*anyopaque {
    _ = pthread_set_qos_class_self_np(0x21, 0); // user interactive
    key_tap = tap(1 << key_down | 1 << key_up, onKey, false);
    click_tap = tap(1 << mouse_down, onClick, false);
    os.mouse_tap = tap(1 << mouse_up, onMouseUp, false);
    mod_tap = tap(1 << flags_changed, onModifier, true);
    _ = dispatch_semaphore_signal(ready);
    CFRunLoopRun();
    return null;
}

// Outside the launcher and resize mode, keys are tapped only with the modifier down. Turning it on
// takes macOS a moment, so a key within some 3 ms of the modifier can slip through.
fn onModifier(_: ?*anyopaque, kind: u32, e: Ref, _: ?*anyopaque) callconv(.c) ?Ref {
    var flags: u64 = undefined;
    if (kind == flags_changed) flags = CGEventGetFlags(e) else {
        // macOS turned the tap off for being slow. What changed since went unseen.
        os.CGEventTapEnable(mod_tap.?, true);
        flags = os.CGEventSourceFlagsState(0);
    }
    const down = flags & mod != 0;
    const pressed = down and kind == flags_changed and CGEventGetIntegerValueField(e, 9) == mod_code;
    if (pressed) used_at = os.now();
    const on = down and (held or pressed);
    if (!down and switcher.switching.swap(false, .seq_cst)) os.async(null, null, switcher.goWork);
    if (pressed or on != held) os.CGEventTapEnable(key_tap.?, on or launch.typing.load(.seq_cst) or resizing);
    held = on;
    return e;
}
fn runWork(ctx: ?*anyopaque) callconv(.c) void {
    const n = @intFromPtr(ctx);
    wm.run(keys[n / 2].cmd, n % 2 != 0);
}
fn resizeWork(ctx: ?*anyopaque) callconv(.c) void {
    const n = @intFromPtr(ctx);
    wm.resize(directions[n / 2].cmd, n % 2 != 0);
}
/// A key for the launcher.
fn give(code: i64, flags: u64, e: Ref) ?Ref {
    used_at = os.now();
    taken = code;
    const key: launch.Key = .{
        .code = @truncate(@as(u64, @bitCast(code))),
        .control = flags & (control | caps) != 0,
        .command = flags & mod != 0,
        .shift = flags & shift != 0,
        .again = CGEventGetIntegerValueField(e, 8) != 0,
    };
    os.async(null, @ptrFromInt(@as(usize, @bitCast(key))), launch.keyWork);
    return null;
}
fn onKey(_: ?*anyopaque, kind: u32, e: Ref, _: ?*anyopaque) callconv(.c) ?Ref {
    const typing = launch.typing.load(.seq_cst);
    if (kind == timed_out and (held or typing or resizing)) os.CGEventTapEnable(key_tap.?, true);
    if (kind != key_down and kind != key_up) return e;
    const code = CGEventGetIntegerValueField(e, 9);
    const flags = CGEventGetFlags(e);
    if (typing) {
        if (kind == key_up) return null;
        if (os.now() - used_at <= launch.patience) return give(code, flags, e);
        launch.typing.store(false, .seq_cst); // the main thread hangs, or it would be closed
        os.async(null, null, launch.closeWork);
    }
    if (kind == key_up) { // no release without a press
        if (code != taken) return e;
        taken = -1;
        if (!held and !resizing) os.CGEventTapEnable(key_tap.?, false);
        return null;
    }
    if (switcher.switching.load(.seq_cst)) { // until the modifier is released
        used_at = os.now();
        taken = code;
        if (code == switch_code) {
            os.async(null, null, if (flags & shift != 0) switcher.backWork else switcher.nextWork);
        } else if (code == escape_code) {
            switcher.switching.store(false, .seq_cst);
            os.async(null, null, switcher.cancelWork);
        }
        return null;
    }
    const now = os.now();
    if (resizing) {
        if (code == escape_code) {
            resizing = false;
            taken = code;
            return null;
        }
        if (flags & (control | option | caps) == 0) {
            for (&directions, 0..) |k, i| if (code == k.code) {
                used_at = now;
                taken = code;
                os.async(null, @ptrFromInt(i * 2 + @intFromBool(flags & shift != 0)), resizeWork);
                return null;
            };
        }
        resizing = false; // handle any other key as usual
    }
    if (!held or now - used_at > patience) {
        held = false;
        os.CGEventTapEnable(key_tap.?, false);
        return e;
    }
    if (flags & mod == 0 or flags & (control | option) != 0) return e;
    if (code == resize_code and flags & (shift | caps) == 0) {
        used_at = now;
        resizing = true;
        taken = code;
        return null;
    }
    for (&app_keys) |*k| if (k.code == code and flags & shift == 0) {
        used_at = os.now();
        taken = code;
        if (CGEventGetIntegerValueField(e, 8) == 0) os.async(null, @constCast(&k.app), launch.goWork);
        return null;
    };
    if (code == switch_code) {
        used_at = os.now();
        taken = code;
        switcher.switching.store(true, .seq_cst);
        os.async(null, null, if (flags & shift != 0) switcher.backWork else switcher.nextWork);
        return null;
    }
    if (code == launch_code and flags & shift == 0) {
        launch.typing.store(true, .seq_cst);
        os.CGEventTapEnable(click_tap.?, true);
        return give(code, flags, e);
    }
    for (&keys, 0..) |*k, i| if (k.code == code) {
        const shifted = flags & shift != 0;
        used_at = os.now();
        if (k.cmd == .zoom) { // on and off: not with shift, nor again while the key is held
            if (shifted) return e;
            if (CGEventGetIntegerValueField(e, 8) != 0) return null;
        }
        taken = code;
        os.async(null, @ptrFromInt(i * 2 + @intFromBool(shifted)), runWork);
        return null;
    };
    return e;
}
fn swipeWork(ctx: ?*anyopaque) callconv(.c) void {
    swipe.move(ctx, launch.typing.load(.seq_cst) or switcher.switching.load(.seq_cst));
}

/// A click closes the launcher.
fn onClick(_: ?*anyopaque, kind: u32, e: Ref, _: ?*anyopaque) callconv(.c) ?Ref {
    if (kind != mouse_down) return e;
    os.CGEventTapEnable(click_tap.?, false);
    launch.typing.store(false, .seq_cst);
    os.async(null, null, launch.closeWork);
    return e;
}
fn onMouseUp(_: ?*anyopaque, kind: u32, e: Ref, _: ?*anyopaque) callconv(.c) ?Ref {
    if (kind != mouse_up) return e;
    os.CGEventTapEnable(os.mouse_tap.?, false);
    os.after(30, null, dropped); // once the application has it too
    return e;
}
fn dropped(_: ?*anyopaque) callconv(.c) void {
    wm.changed(os.dragged, false);
}

fn tap(kinds: u64, callback: TapCallback, on: bool) Ref {
    // Not listen-only: that would need the Input Monitoring permission as well.
    const t = CGEventTapCreate(1, 0, 0, kinds, callback, null) orelse {
        _ = printf("bspm: macOS refuses the event tap\n");
        exit(1);
    };
    os.CGEventTapEnable(t, on);
    const source = CFMachPortCreateRunLoopSource(null, t, 0);
    os.CFRunLoopAddSource(CFRunLoopGetCurrent(), source, os.kCFRunLoopCommonModes);
    os.CFRelease(source);
    return t;
}

// ---- System events ----

const EventType = extern struct { class: u32 = fourcc("appl"), kind: u32 };
extern "c" fn GetApplicationEventTarget() Ref;
extern "c" fn InstallEventHandler(Ref, *const fn (Ref, Ref, ?*anyopaque) callconv(.c) i32, usize, [*]const EventType, ?*anyopaque, ?*anyopaque) i32;
extern "c" fn GetEventKind(Ref) u32;
extern "c" fn GetEventParameter(Ref, u32, u32, ?*u32, usize, ?*usize, *anyopaque) i32;
extern "c" fn CGDisplayRegisterReconfigurationCallback(*const fn (u32, u32, ?*anyopaque) callconv(.c) void, ?*anyopaque) i32;
const Notice = *const fn (?Ref, ?*anyopaque, ?Ref, ?*const anyopaque, ?Ref) callconv(.c) void;
extern "c" fn CFNotificationCenterGetDistributedCenter() Ref;
extern "c" fn CFNotificationCenterAddObserver(Ref, ?*const anyopaque, Notice, Ref, ?*const anyopaque, isize) void;

fn fourcc(comptime s: *const [4]u8) u32 {
    return std.mem.readInt(u32, s, .big);
}

const launched = 5;
const quitted = 6;
const switched = 7;
fn onApp(_: Ref, e: Ref, _: ?*anyopaque) callconv(.c) i32 {
    var psn: os.Psn = .{};
    _ = GetEventParameter(e, fourcc("psn "), fourcc("psn "), null, @sizeOf(os.Psn), null, &psn);
    if (GetEventKind(e) == quitted) wm.terminated(psn) else wm.fronted(os.pidOf(&psn));
    return 0;
}

const Background = struct { panel: Panel, frame: wm.Rect };
var backgrounds: [wm.monitors_max]?Background = @splat(null);

fn readScreens() void {
    swipe.cancel();
    wm.readMonitors();
    if (wm.only != 0) return;
    for (&backgrounds, &wm.mons) |*bg, m| {
        if (bg.*) |old| {
            if (m.on and std.meta.eql(old.frame, m.full)) continue;
            old.panel.close();
            bg.* = null;
        }
        if (!m.on) continue;
        const p = Panel.blackDesktop(m.full) orelse continue;
        bg.* = .{ .panel = p, .frame = m.full };
    }
}

var pending: u32 = 0;
fn screensSoon() void { // changes come in bursts
    pending += 1;
    os.after(500, null, screens);
}
fn screens(_: ?*anyopaque) callconv(.c) void {
    pending -= 1;
    if (pending == 0) readScreens();
}
fn onDisplay(_: u32, _: u32, _: ?*anyopaque) callconv(.c) void {
    screensSoon();
}
fn onNotice(_: ?Ref, _: ?*anyopaque, _: ?Ref, _: ?*const anyopaque, _: ?Ref) callconv(.c) void {
    screensSoon();
}

// ---- Start and end ----

extern "c" fn AXIsProcessTrusted() u8;
extern "c" fn AXIsProcessTrustedWithOptions(Ref) u8;
extern "c" const kAXTrustedCheckOptionPrompt: Ref;
extern "c" const kCFBooleanTrue: Ref;
extern "c" const kCFTypeDictionaryKeyCallBacks: anyopaque;
extern "c" const kCFTypeDictionaryValueCallBacks: anyopaque;
extern "c" fn CFDictionaryCreate(?Ref, [*]const Ref, [*]const Ref, isize, *const anyopaque, *const anyopaque) Ref;
extern "c" fn CFRunLoopRun() void;
extern "c" const _dispatch_source_type_signal: anyopaque;
extern "c" fn dispatch_source_create(*const anyopaque, usize, usize, os.Queue) *anyopaque;
extern "c" fn dispatch_source_set_event_handler_f(*anyopaque, os.Work) void;
extern "c" fn dispatch_resume(*anyopaque) void;
extern "c" fn dispatch_group_create() *anyopaque;
extern "c" fn dispatch_group_async_f(*anyopaque, os.Queue, ?*anyopaque, os.Work) void;
extern "c" fn dispatch_group_wait(*anyopaque, u64) isize;
extern "c" fn dispatch_time(u64, i64) u64;
extern "c" fn signal(c_int, usize) usize;
extern "c" fn printf([*:0]const u8, ...) c_int;
extern "c" fn atoi([*:0]const u8) c_int;
extern "c" fn getenv([*:0]const u8) ?[*:0]const u8;
extern "c" fn setenv([*:0]const u8, [*:0]const u8, c_int) c_int;
extern "c" fn sleep(c_uint) c_uint;
extern "c" fn execv([*:0]const u8, [*]const ?[*:0]const u8) c_int;
extern "c" fn exit(c_int) noreturn;

fn nothing(_: ?*anyopaque) callconv(.c) void {}
fn quit(_: ?*anyopaque) callconv(.c) void {
    swipe.cancel();
    wm.restore();
    const g = dispatch_group_create();
    var it = wm.apps;
    while (it) |a| : (it = a.next) dispatch_group_async_f(g, a.queue, null, nothing);
    _ = dispatch_group_wait(g, dispatch_time(0, 2_000_000_000));
    exit(0);
}

/// bspm [pid]: with a pid, manage only the windows of that process.
pub export fn main(argc: c_int, argv: [*]const ?[*:0]const u8) c_int {
    if (argc > 1) wm.only = atoi(argv[1].?);
    if (AXIsProcessTrusted() == 0) {
        // The answer never changes within a process, so start over until it is yes.
        if (getenv("BSPM_WAITS") == null) {
            const k = [_]Ref{kAXTrustedCheckOptionPrompt};
            const v = [_]Ref{kCFBooleanTrue};
            _ = AXIsProcessTrustedWithOptions(CFDictionaryCreate(null, &k, &v, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks));
            _ = setenv("BSPM_WAITS", "1", 1);
        }
        _ = sleep(2);
        return execv(argv[0].?, argv);
    }
    os.init();
    os.setTimeout();
    ready = dispatch_semaphore_create(0);
    var thread: Ref = undefined;
    if (pthread_create(&thread, null, listen, null) != 0) return 1;
    _ = dispatch_semaphore_wait(ready, ~@as(u64, 0)); // the mouse tap has to be there

    const types = [_]EventType{ .{ .kind = launched }, .{ .kind = quitted }, .{ .kind = switched } };
    _ = InstallEventHandler(GetApplicationEventTarget(), onApp, types.len, &types, null, null);
    _ = CGDisplayRegisterReconfigurationCallback(onDisplay, null);
    inline for (.{ "com.apple.dock.prefchanged", "AppleInterfaceMenuBarHidingChangedNotification", "com.apple.screenIsUnlocked" }) |n| {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDistributedCenter(), null, onNotice, os.str(n), null, 4);
    }
    for ([_]c_int{ 1, 2, 15 }) |s| { // HUP, INT, TERM
        _ = signal(s, 1); // ignored, so that only the source below sees it
        const source = dispatch_source_create(&_dispatch_source_type_signal, @intCast(s), 0, os.mainQueue());
        dispatch_source_set_event_handler_f(source, quit);
        dispatch_resume(source);
    }

    if (!swipe.start(swipeWork)) _ = printf("bspm: trackpad swipes unavailable\n");
    wm.onDesk = bar.changed;
    readScreens();
    var psn: os.Psn = .{};
    while (os.GetNextProcess(&psn) == 0) {
        wm.add(os.pidOf(&psn), true);
    }
    CFRunLoopRun();
    return 0;
}
