//! macOS as wm.zig needs it: Accessibility, processes, displays and queues. No decisions.
//! No AppKit, which would more than double the memory. fake.zig stands in for it in tests.
const std = @import("std");
const wm = @import("wm.zig");

pub const Ref = *const anyopaque; // any CoreFoundation object
pub const Queue = *anyopaque;
pub const Psn = extern struct { high: u32 = 0, low: u32 = 0 };
pub const Work = *const fn (?*anyopaque) callconv(.c) void;
const AXError = i32;

pub extern "c" fn CFRelease(Ref) void;
extern "c" fn CFRetain(Ref) Ref;
extern "c" fn CFEqual(Ref, Ref) u8;
extern "c" fn CFGetTypeID(Ref) usize;
extern "c" fn CFStringGetTypeID() usize;
extern "c" fn CFBooleanGetTypeID() usize;
extern "c" fn CFBooleanGetValue(Ref) u8;
extern "c" fn __CFStringMakeConstantString([*:0]const u8) Ref;
extern "c" fn CFStringCreateWithCString(?Ref, [*:0]const u8, u32) ?Ref;
const Range = extern struct { at: isize = 0, len: isize };
extern "c" fn CFStringGetLength(Ref) isize;
extern "c" fn CFStringGetBytes(Ref, Range, u32, u8, u8, [*]u8, isize, *isize) isize;
extern "c" fn CFArrayCreate(?Ref, [*]const Ref, isize, ?*const anyopaque) Ref;
extern "c" fn CFArrayGetCount(Ref) isize;
extern "c" fn CFArrayGetValueAtIndex(Ref, isize) Ref;
extern "c" fn CFDictionaryGetValue(Ref, Ref) ?Ref;
const Uuid = extern struct { bytes: [16]u8 };
extern "c" fn CFUUIDGetUUIDBytes(Ref) Uuid;
pub extern "c" fn CFRunLoopGetMain() Ref;
pub extern "c" fn CFRunLoopAddSource(Ref, Ref, Ref) void;
pub extern "c" const kCFRunLoopCommonModes: Ref;

extern "c" fn AXUIElementCreateApplication(i32) Ref;
extern "c" fn AXUIElementCreateSystemWide() Ref;
extern "c" fn AXUIElementSetMessagingTimeout(Ref, f32) AXError;
extern "c" fn AXUIElementCopyAttributeValue(Ref, Ref, *?Ref) AXError;
extern "c" fn AXUIElementCopyMultipleAttributeValues(Ref, Ref, u32, *?Ref) AXError;
extern "c" fn AXUIElementSetAttributeValue(Ref, Ref, Ref) AXError;
extern "c" fn AXUIElementIsAttributeSettable(Ref, Ref, *u8) AXError;
extern "c" fn AXUIElementPerformAction(Ref, Ref) AXError;
extern "c" fn _AXUIElementGetWindow(Ref, *u32) AXError;
extern "c" fn AXValueCreate(u32, *const anyopaque) Ref;
extern "c" fn AXValueGetValue(Ref, u32, *anyopaque) u8;
extern "c" fn AXValueGetTypeID() usize;
const Notify = *const fn (Ref, Ref, Ref, ?*anyopaque) callconv(.c) void;
extern "c" fn AXObserverCreate(i32, Notify, *?Ref) AXError;
extern "c" fn AXObserverAddNotification(Ref, Ref, Ref, ?*anyopaque) AXError;
extern "c" fn AXObserverGetRunLoopSource(Ref) Ref;

extern "c" fn GetProcessPID(*const Psn, *i32) i32;
pub extern "c" fn GetNextProcess(*Psn) i32;
extern "c" fn GetProcessForPID(i32, *Psn) i32;
extern "c" fn GetFrontProcess(*Psn) i32;
extern "c" fn ProcessInformationCopyDictionary(*const Psn, u32) ?Ref;
extern "c" fn _SLPSSetFrontProcessWithOptions(*const Psn, u32, u32) i32;
extern "c" fn SLPSPostEventRecordTo(*const Psn, *const [0xf8]u8) i32;

extern "c" fn CGGetActiveDisplayList(u32, [*]u32, *u32) i32;
extern "c" fn CGDisplayBounds(u32) wm.Rect;
extern "c" fn CGDisplayIsMain(u32) u32;
extern "c" fn CGDisplayMirrorsDisplay(u32) u32;
extern "c" fn CGDisplayCreateUUIDFromDisplayID(u32) ?Ref;
extern "c" fn HIWindowGetAvailablePositioningBounds(u32, u32, *wm.Rect) i32;
extern "c" fn CGSMainConnectionID() i32;
extern "c" fn CGSCopySpacesForWindows(i32, i32, Ref) ?Ref;
extern "c" fn CFNumberCreate(?Ref, isize, *const anyopaque) Ref;
extern "c" const kCFTypeArrayCallBacks: anyopaque;
extern "c" fn CGSessionCopyCurrentDictionary() ?Ref;
extern "c" fn CGEventSourceButtonState(i32, u32) bool;
pub extern "c" fn CGEventTapEnable(Ref, bool) void;
pub extern "c" fn CGEventSourceFlagsState(i32) u64;
extern "c" fn CGEventCreateKeyboardEvent(?Ref, u16, bool) ?Ref;
extern "c" fn CGEventSetFlags(Ref, u64) void;
extern "c" fn CGEventPostToPid(i32, Ref) void;

extern "c" var _dispatch_main_q: anyopaque;
extern "c" fn dispatch_queue_create([*:0]const u8, ?*anyopaque) Queue;
extern "c" fn dispatch_queue_attr_make_with_qos_class(?*anyopaque, u32, i32) ?*anyopaque;
extern "c" fn dispatch_release(*anyopaque) void;
extern "c" fn dispatch_async_f(Queue, ?*anyopaque, Work) void;
extern "c" fn dispatch_after_f(u64, Queue, ?*anyopaque, Work) void;
extern "c" fn dispatch_time(u64, i64) u64;
extern "c" fn os_unfair_lock_lock(*u32) void;
extern "c" fn os_unfair_lock_unlock(*u32) void;
extern "c" fn clock_gettime_nsec_np(u32) u64;

/// A constant CFString, made once.
pub fn str(comptime text: [:0]const u8) Ref {
    const made = struct {
        const chars = text;
        var ref: ?Ref = null;
    };
    if (@atomicLoad(?Ref, &made.ref, .acquire)) |r| return r;
    const r = __CFStringMakeConstantString(made.chars); // the same one on every thread
    @atomicStore(?Ref, &made.ref, r, .release);
    return r;
}

// ---- Queues, lock, time ----

pub fn mainQueue() Queue {
    return @ptrCast(&_dispatch_main_q);
}
pub fn queueCreate() Queue {
    return dispatch_queue_create("bspm.app", dispatch_queue_attr_make_with_qos_class(null, 0x21, 0)); // user interactive
}
pub fn queueRelease(q: Queue) void {
    dispatch_release(q);
}
pub fn async(q: ?Queue, ctx: ?*anyopaque, work: Work) void { // null: the main thread
    dispatch_async_f(q orelse mainQueue(), ctx, work);
}
pub fn after(ms: u64, ctx: ?*anyopaque, work: Work) void {
    dispatch_after_f(dispatch_time(0, @intCast(ms * 1_000_000)), mainQueue(), ctx, work);
}
var mutex: u32 = 0;
pub fn lock() void {
    os_unfair_lock_lock(&mutex);
}
pub fn unlock() void {
    os_unfair_lock_unlock(&mutex);
}
pub fn now() u64 { // ms
    return clock_gettime_nsec_np(8) / 1_000_000;
}

// ---- Accessibility. Each call waits for the application. ----

pub fn retain(r: Ref) Ref {
    return CFRetain(r);
}
pub fn release(r: Ref) void {
    CFRelease(r);
}
pub fn setTimeout() void { // for every call of this process; the default is 6 s
    const all = AXUIElementCreateSystemWide();
    _ = AXUIElementSetMessagingTimeout(all, 1);
    CFRelease(all);
}
pub fn application(pid: i32) Ref {
    return AXUIElementCreateApplication(pid);
}
fn copy(el: Ref, name: Ref) ?Ref {
    var v: ?Ref = null;
    return if (AXUIElementCopyAttributeValue(el, name, &v) == 0) v else null;
}
fn isTrue(v: ?Ref) bool {
    const b = v orelse return false;
    return CFGetTypeID(b) == CFBooleanGetTypeID() and CFBooleanGetValue(b) != 0;
}

pub fn windows(app: Ref) ?Ref {
    return copy(app, str("AXWindows"));
}
pub fn count(list: Ref) usize {
    return @intCast(CFArrayGetCount(list));
}
pub fn item(list: Ref, i: usize) Ref {
    return CFArrayGetValueAtIndex(list, @intCast(i));
}
pub fn windowId(el: Ref) u32 {
    var id: u32 = 0;
    return if (_AXUIElementGetWindow(el, &id) == 0) id else 0;
}
pub fn isHidden(app: Ref) bool {
    const v = copy(app, str("AXHidden")) orelse return false;
    defer CFRelease(v);
    return isTrue(v);
}
pub fn focusedWindow(app: Ref) u32 {
    const v = copy(app, str("AXFocusedWindow")) orelse return 0;
    defer CFRelease(v);
    return windowId(v);
}
/// As much of it as fits, in whole characters.
fn utf8(s: ?Ref, out: []u8) usize {
    const v = s orelse return 0;
    if (CFGetTypeID(v) != CFStringGetTypeID()) return 0;
    var used: isize = 0;
    _ = CFStringGetBytes(v, .{ .len = CFStringGetLength(v) }, 0x08000100, '?', 0, out.ptr, @intCast(out.len), &used);
    return @intCast(used);
}
pub fn title(el: Ref, out: []u8) usize {
    const v = copy(el, str("AXTitle")) orelse return 0;
    defer CFRelease(v);
    return utf8(v, out);
}
/// The name of the application. macOS knows it, so nothing waits for the application.
pub fn appName(psn: *const Psn, out: []u8) usize {
    const d = ProcessInformationCopyDictionary(psn, 0xffffffff) orelse return 0;
    defer CFRelease(d);
    return utf8(CFDictionaryGetValue(d, str("CFBundleName")), out);
}
pub fn resizable(el: Ref) bool {
    var yes: u8 = 0;
    return AXUIElementIsAttributeSettable(el, str("AXSize"), &yes) == 0 and yes != 0;
}
/// Whether the window is on a native space that does not show, or that of a window in
/// fullscreen. Asked of the window server, not of the application.
pub fn elsewhere(id: u32) bool {
    const number = CFNumberCreate(null, 3, &id); // SInt32
    defer CFRelease(number);
    const list = CFArrayCreate(null, &.{number}, 1, &kCFTypeArrayCallBacks);
    defer CFRelease(list);
    const spaces = CGSCopySpacesForWindows(CGSMainConnectionID(), 2 | 4, list) orelse return false;
    defer CFRelease(spaces);
    return CFArrayGetCount(spaces) > 0;
}
pub fn raise(el: Ref) void {
    _ = AXUIElementPerformAction(el, str("AXRaise"));
}
pub fn setPosition(el: Ref, p: wm.Point) bool {
    const v = AXValueCreate(1, &p);
    defer CFRelease(v);
    return AXUIElementSetAttributeValue(el, str("AXPosition"), v) == 0;
}
pub fn setSize(el: Ref, s: wm.Size) bool {
    const v = AXValueCreate(2, &s);
    defer CFRelease(v);
    return AXUIElementSetAttributeValue(el, str("AXSize"), v) == 0;
}

var attributes: ?Ref = null;
pub fn init() void {
    const names = [_]Ref{
        str("AXPosition"), str("AXSize"),    str("AXMinimized"), str("AXFullScreen"),
        str("AXModal"),    str("AXSubrole"), str("AXRole"),
    };
    attributes = CFArrayCreate(null, &names, names.len, null);
}

/// Everything about a window in one round trip.
pub fn look(el: Ref, info: *wm.Info) wm.Answer {
    var list: ?Ref = null;
    const invalid = -25202; // kAXErrorInvalidUIElement
    const err = AXUIElementCopyMultipleAttributeValues(el, attributes.?, 0, &list);
    if (err != 0) return if (err == invalid) .gone else .failed;
    const l = list orelse return .failed;
    defer CFRelease(l);
    // An attribute that could not be read is an AXValue that holds the error instead.
    var at: wm.Point = .{};
    var size: wm.Size = .{};
    const first = item(l, 0);
    const second = item(l, 1);
    const values = AXValueGetTypeID();
    if (CFGetTypeID(first) != values or CFGetTypeID(second) != values) return .failed;
    if (AXValueGetValue(first, 1, &at) == 0 or AXValueGetValue(second, 2, &size) == 0) {
        var code: AXError = 0;
        return if (AXValueGetValue(first, 5, &code) != 0 and code == invalid) .gone else .failed;
    }
    const subrole = item(l, 5);
    const named = CFGetTypeID(subrole) == CFStringGetTypeID() and CFEqual(subrole, str("AXUnknown")) == 0;
    info.* = .{
        .frame = .{ .x = at.x, .y = at.y, .w = size.w, .h = size.h },
        .minimized = isTrue(item(l, 2)),
        .full = isTrue(item(l, 3)),
        .kind = if (CFEqual(item(l, 6), str("AXWindow")) == 0)
            .ignore
        else if (!named)
            .unfinished
        else if (CFEqual(subrole, str("AXStandardWindow")) != 0)
            (if (isTrue(item(l, 4))) .float else .tile)
        else if (CFEqual(subrole, str("AXDialog")) != 0) .float else .ignore,
    };
    return .ok;
}

pub var mouse_tap: ?Ref = null;
pub var dragged: i32 = 0;

fn notified(_: Ref, _: Ref, name: Ref, ctx: ?*anyopaque) callconv(.c) void {
    const pid: i32 = @intCast(@intFromPtr(ctx));
    const moved = CFEqual(name, str("AXWindowMoved")) != 0 or CFEqual(name, str("AXWindowResized")) != 0;
    if (moved and mouseDown()) { // look when the button comes up, not at every step on the way
        dragged = pid;
        if (mouse_tap) |t| return CGEventTapEnable(t, true);
    }
    wm.changed(pid, CFEqual(name, str("AXWindowCreated")) != 0);
}

/// Null when the application is not ready yet.
pub fn observe(pid: i32, app: Ref) ?Ref {
    var made: ?Ref = null;
    if (AXObserverCreate(pid, notified, &made) != 0) return null;
    const o = made orelse return null;
    const ctx: ?*anyopaque = @ptrFromInt(@as(usize, @intCast(pid)));
    if (AXObserverAddNotification(o, app, str("AXWindowCreated"), ctx) != 0) {
        CFRelease(o);
        return null;
    }
    inline for (.{ "AXFocusedWindowChanged", "AXApplicationHidden", "AXApplicationShown", "AXWindowMoved", "AXWindowResized" }) |n| {
        _ = AXObserverAddNotification(o, app, str(n), ctx);
    }
    CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(o), kCFRunLoopCommonModes);
    return o;
}
pub fn watch(o: Ref, pid: i32, el: Ref) void {
    inline for (.{ "AXUIElementDestroyed", "AXWindowMiniaturized", "AXWindowDeminiaturized" }) |n| {
        _ = AXObserverAddNotification(o, el, str(n), @ptrFromInt(@as(usize, @intCast(pid))));
    }
}

// ---- Processes and focus ----

extern "c" fn kill(i32, c_int) c_int;
extern "c" fn usleep(u32) c_int;

/// While some process ends, macOS denies for a moment that it knows others, which run on
/// (seen live: error -600 for 0.5 % of the calls). Only a refusal that lasts is one.
fn insist(function: anytype, args: anytype) bool {
    for (0..10) |_| {
        if (@call(.auto, function, args) == 0) return true;
        _ = usleep(500);
    }
    return false;
}
pub fn alive(pid: i32) bool {
    return kill(pid, 0) == 0;
}
pub fn pidOf(psn: *const Psn) i32 { // 0: gone
    var pid: i32 = 0;
    return if (insist(GetProcessPID, .{ psn, &pid })) pid else 0;
}
pub fn frontPid() i32 {
    var psn: Psn = .{};
    return if (insist(GetFrontProcess, .{&psn})) pidOf(&psn) else 0;
}
/// Only applications with a Dock icon; the others have no windows worth a tile.
pub fn regular(pid: i32) ?Psn {
    var psn: Psn = .{};
    if (!insist(GetProcessForPID, .{ pid, &psn })) return null;
    const d = ProcessInformationCopyDictionary(&psn, 0xffffffff) orelse return null;
    defer CFRelease(d);
    if (isTrue(CFDictionaryGetValue(d, str("LSUIElement")))) return null;
    if (isTrue(CFDictionaryGetValue(d, str("LSBackgroundOnly")))) return null;
    return psn;
}

/// Through the window server, as yabai does: this one window comes forward, not all of its
/// application. The two records make it the key window.
/// The keys of the shortcut are still down, and once another application is in front that one
/// gets their release. Without it the one before would take them for held, as virtual
/// machines do that keep track themselves. So it is told now.
fn letGo(next: *const Psn) void {
    var psn: Psn = .{};
    if (GetFrontProcess(&psn) != 0 or (psn.high == next.high and psn.low == next.low)) return;
    const pid = pidOf(&psn);
    if (pid == 0) return;
    const command = 0x100000;
    const shift = 0x20000;
    var flags = CGEventSourceFlagsState(0);
    // Left command, left and right shift: key code, flag of the key, flag of the kind.
    for ([_][3]u64{ .{ 55, 0x08, command }, .{ 56, 0x02, shift }, .{ 60, 0x04, shift } }) |k| {
        if (flags & k[1] == 0) continue;
        flags &= ~(k[1] | k[2]);
        const e = CGEventCreateKeyboardEvent(null, @intCast(k[0]), false) orelse return;
        CGEventSetFlags(e, flags);
        CGEventPostToPid(pid, e);
        CFRelease(e);
    }
}

pub fn activate(psn: *const Psn, id: u32) void {
    letGo(psn);
    var rec: [0xf8]u8 = @splat(0);
    rec[0x04] = 0xf8;
    rec[0x3a] = 0x10;
    @memset(rec[0x20..0x30], 0xff);
    std.mem.writeInt(u32, rec[0x3c..0x40], id, .little);
    _ = _SLPSSetFrontProcessWithOptions(psn, id, 0x200); // as if the user did it
    rec[0x08] = 1;
    _ = SLPSPostEventRecordTo(psn, &rec);
    rec[0x08] = 2;
    _ = SLPSPostEventRecordTo(psn, &rec);
}
var finder: Psn = .{};
pub fn isBundle(psn: *const Psn, bundle: [:0]const u8) bool {
    const d = ProcessInformationCopyDictionary(psn, 0xffffffff) orelse return false;
    defer CFRelease(d);
    const id = CFDictionaryGetValue(d, str("CFBundleIdentifier")) orelse return false;
    const want = CFStringCreateWithCString(null, bundle, 0x08000100) orelse return false; // UTF-8
    defer CFRelease(want);
    return CFEqual(id, want) != 0;
}
pub fn activateNone() i32 {
    var pid: i32 = if (finder.low == 0) 0 else pidOf(&finder);
    if (pid == 0) { // not looked for yet, or it was restarted
        var psn: Psn = .{};
        while (GetNextProcess(&psn) == 0) if (isBundle(&psn, "com.apple.finder")) {
            finder = psn;
        };
        pid = pidOf(&finder);
    }
    letGo(&finder);
    _ = _SLPSSetFrontProcessWithOptions(&finder, 0, 0x400); // without its windows
    return pid;
}

// ---- Session and displays ----

pub fn mouseDown() bool {
    return CGEventSourceButtonState(0, 0);
}
pub fn locked() bool {
    const d = CGSessionCopyCurrentDictionary() orelse return true;
    defer CFRelease(d);
    return isTrue(CFDictionaryGetValue(d, str("CGSSessionScreenIsLocked")));
}
pub fn displays(out: *[wm.monitors_max]wm.Display) usize {
    var ids: [wm.monitors_max]u32 = undefined;
    var n: u32 = 0;
    var used: usize = 0;
    if (CGGetActiveDisplayList(ids.len, &ids, &n) != 0) return 0;
    for (ids[0..n]) |id| {
        if (CGDisplayMirrorsDisplay(id) != 0) continue;
        // The number of a display changes with the port. Its UUID does not.
        const uuid = CGDisplayCreateUUIDFromDisplayID(id) orelse continue;
        defer CFRelease(uuid);
        const full = CGDisplayBounds(id);
        var area = full;
        _ = HIWindowGetAvailablePositioningBounds(id, 1, &area); // without menu bar and Dock
        out[used] = .{
            .key = @bitCast(CFUUIDGetUUIDBytes(uuid).bytes),
            .full = full,
            .area = area,
            .main = CGDisplayIsMain(id) != 0,
        };
        used += 1;
    }
    return used;
}
