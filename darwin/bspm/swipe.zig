//! Three-finger horizontal swipes on the default trackpad.
const std = @import("std");
const wm = @import("wm.zig");
const os = @import("os.zig");
const Ref = os.Ref;

// MultitouchSupport is private. Resolve it at startup so missing symbols
// leave keyboard navigation intact. Keep the device for the process lifetime.
extern "c" fn dlopen([*:0]const u8, c_int) ?Ref;
extern "c" fn dlsym(Ref, [*:0]const u8) ?*anyopaque;
const Callback = *const fn (Ref, [*c]const Touch, usize, f64, usize) callconv(.c) void;
const Point = extern struct { x: f32, y: f32 };
const Touch = extern struct {
    frame: i32,
    time: f64,
    path: i32,
    state: i32,
    finger: i32,
    hand: i32,
    pos: Point, // normalized, bottom left is (0, 0)
    rest: [56]u8,
};
comptime {
    std.debug.assert(@sizeOf(Touch) == 96 and @offsetOf(Touch, "pos") == 32);
}

var gesture: Gesture = .{};
var onStep: os.Work = undefined;

pub fn start(step: os.Work) bool {
    const lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", 1) orelse return false;
    const create: *const fn () callconv(.c) ?Ref = @ptrCast(@alignCast(dlsym(lib, "MTDeviceCreateDefault") orelse return false));
    const register: *const fn (Ref, Callback) callconv(.c) void = @ptrCast(@alignCast(dlsym(lib, "MTRegisterContactFrameCallback") orelse return false));
    const run: *const fn (Ref, c_int) callconv(.c) c_int = @ptrCast(@alignCast(dlsym(lib, "MTDeviceStart") orelse return false));
    const device = create() orelse return false;
    onStep = step;
    register(device, frame);
    return run(device, 0) == 0;
}

fn frame(_: Ref, touches: [*c]const Touch, count: usize, _: f64, _: usize) callconv(.c) void {
    const event = gesture.update(if (count == 0) &.{} else touches[0..count]) orelse return;
    os.async(null, @ptrFromInt(@as(u32, @bitCast(event))), onStep);
}

// Send normalized displacement, or a value outside [-1, 1] on release.
const release = 2.0;
const abort = 3.0;
const Gesture = struct {
    origin: ?Point = null,
    dragging: bool = false,
    locked: bool = false,

    fn update(self: *Gesture, touches: []const Touch) ?f32 {
        var n: usize = 0;
        var center = Point{ .x = 0, .y = 0 };
        for (touches) |t| {
            if (t.state != 3 and t.state != 4) continue; // make touch / touching
            n += 1;
            center.x += t.pos.x / 3;
            center.y += t.pos.y / 3;
        }
        if (n != 3) {
            const active = self.dragging;
            if (n == 0) self.* = .{} else if (n > 3 or self.origin != null) {
                self.* = .{ .locked = true };
            }
            if (!active) return null;
            return if (n > 3) abort else release;
        }
        if (self.locked) return null;
        const origin = self.origin orelse {
            self.origin = center;
            return null;
        };
        const dx = origin.x - center.x;
        const dy = origin.y - center.y;
        if (!self.dragging) {
            if (@max(@abs(dx), @abs(dy)) < 0.015) return null;
            if (@abs(dx) < 1.5 * @abs(dy)) {
                self.locked = true;
                return null;
            }
            self.dragging = true;
        }
        return std.math.clamp(dx / 0.36, -1, 1);
    }
};

// Main thread. The gesture owns the displacement until release, then the
// remaining distance eases out. A new drag invalidates any pending frame.
var desk: ?usize = null;
var position: f64 = 0;
var from: f64 = 0;
var target: isize = 0;
var started: u64 = 0;
var generation: usize = 0;
var lastFrame: u64 = 0;
var watching = false;

// A disconnected trackpad may never send the final frame.
fn watch(_: ?*anyopaque) callconv(.c) void {
    const elapsed = os.now() - lastFrame;
    if (desk != null and elapsed < 1500) return os.after(1500 - elapsed, null, watch);
    watching = false;
    cancel();
}

pub fn cancel() void {
    if (desk == null) return;
    desk = null;
    generation +%= 1;
    wm.slide(0);
}

pub fn move(ctx: ?*anyopaque, blocked: bool) void {
    const value: f32 = @bitCast(@as(u32, @truncate(@intFromPtr(ctx))));
    if (blocked or (desk != null and desk != wm.deskNow())) return cancel();
    generation +%= 1;
    if (value == release or value == abort) {
        if (desk == null) return;
        lastFrame = os.now();
        from = position;
        target = if (value == abort) 0 else releaseStep(position);
        started = os.now();
        return tick(@ptrFromInt(generation));
    }
    lastFrame = os.now();
    if (!watching) {
        watching = true;
        os.after(1500, null, watch);
    }
    desk = wm.deskNow();
    position = value;
    wm.slide(position);
}

fn releaseStep(progress: f64) isize {
    if (@abs(progress) < 0.2) return 0;
    return if (progress > 0) 1 else -1;
}

test "release switches at one fifth of the screen in either direction" {
    try std.testing.expect(releaseStep(0.199) == 0);
    try std.testing.expect(releaseStep(-0.199) == 0);
    try std.testing.expect(releaseStep(0.2) == 1);
    try std.testing.expect(releaseStep(-0.2) == -1);
}

fn tick(ctx: ?*anyopaque) callconv(.c) void {
    if (@intFromPtr(ctx) != generation) return;
    if (desk != wm.deskNow()) return cancel();
    const elapsed = os.now() - started;
    if (elapsed >= 145) {
        if (target == 0) return cancel();
        desk = null;
        wm.run(.{ .desk_step = target }, false);
        return;
    }
    const remaining = 1 - @as(f64, @floatFromInt(elapsed)) / 145;
    const end: f64 = @floatFromInt(target);
    position = end + (from - end) * remaining * remaining * remaining;
    wm.slide(position);
    os.after(8, ctx, tick);
}

fn sample(x: f32, y: f32) [4]Touch {
    var t = std.mem.zeroes(Touch);
    t.state = 4;
    t.pos = .{ .x = x, .y = y };
    return .{ t, t, t, t };
}

test "drag follows fingers in both directions and releases once" {
    var g = Gesture{};
    const expect = std.testing.expect;
    try expect(g.update(sample(0.5, 0.5)[0..3]) == null);
    try expect(g.update(sample(0.45, 0.5)[0..3]).? > 0);
    try expect(g.update(sample(0.1, 0.5)[0..3]).? == 1);
    try expect(g.update(sample(0.7, 0.5)[0..3]).? < 0);
    try expect(g.update(sample(0.7, 0.5)[0..2]) == release);
    try expect(g.update(&.{}) == null);
}

test "ignore vertical movement and changes in finger count" {
    for (2..5) |count| {
        var g = Gesture{};
        try std.testing.expect(g.update(sample(0.5, 0.5)[0..3]) == null);
        try std.testing.expect(g.update(sample(0.5, 0.8)[0..count]) == null);
        try std.testing.expect(g.update(sample(0.7, 0.5)[0..3]) == null);
    }
}
