//! The window switcher: left command + tab, released to go there.
//!
//! The windows come in the order they had focus last, so a short press goes back to the one
//! before. Like the launcher it costs nothing while closed and never takes focus.
const std = @import("std");
const wm = @import("wm.zig");
const os = @import("os.zig");
const panel = @import("panel.zig");
const Ref = os.Ref;

/// The tap keeps every key from the applications. Set there, cleared there or here.
pub var switching: std.atomic.Value(bool) = .init(false);

const delay = 120; // ms before the list shows: a short press needs none
const mod: u64 = 0x08; // left command, as in main.zig

const Entry = struct {
    id: u32,
    name: [64]u8 = undefined,
    name_len: usize = 0,
    title: [160]u8 = undefined,
    title_len: usize = 0,
};
var entries: [64]Entry = undefined;
var count: usize = 0;
var at: usize = 0; // the selected one
var opened = false;
var serial: usize = 0; // of the list, for what arrives late

// ---- Titles: only the application knows them, so its queue asks ----

const Title = struct { serial: usize, id: u32, len: usize, text: [160]u8 };
const Ask = struct { serial: usize, win: *wm.Win };

fn askWork(ctx: ?*anyopaque) callconv(.c) void { // worker; the window is freed behind this
    const ask: *Ask = @ptrCast(@alignCast(ctx));
    defer std.heap.c_allocator.destroy(ask);
    if (ask.win.dead) return;
    const t = std.heap.c_allocator.create(Title) catch return;
    t.serial = ask.serial;
    t.id = ask.win.id;
    t.len = os.title(ask.win.ax, &t.text);
    os.async(null, t, titleWork);
}
fn titleWork(ctx: ?*anyopaque) callconv(.c) void {
    const t: *Title = @ptrCast(@alignCast(ctx));
    defer std.heap.c_allocator.destroy(t);
    if (!opened or t.serial != serial) return;
    for (entries[0..count]) |*e| if (e.id == t.id) {
        e.title = t.text;
        e.title_len = t.len;
    };
    draw();
}

// ---- The window ----

const width = 720;
const row = 34;
const rows_max = 14;
const split = 200; // where the titles begin

extern "c" fn CGContextSetGrayFillColor(Ref, f64, f64) void;
extern "c" fn CGContextFillRect(Ref, wm.Rect) void;
extern "c" fn CGContextFlush(Ref) void;

var window: ?panel.Panel = null;
var style: ?Ref = null;

fn draw() void {
    const c = (window orelse return).context;
    const rows: usize = @min(count, rows_max);
    const top = if (at < rows) 0 else at + 1 - rows;
    for (entries[top..][0..rows], 0..) |*e, i| {
        const y: f64 = @floatFromInt((rows - 1 - i) * row);
        const back: f64 = if (top + i == at) 0.25 else 0.07;
        CGContextSetGrayFillColor(c, back, 1);
        CGContextFillRect(c, .{ .y = y, .w = width, .h = row });
        CGContextSetGrayFillColor(c, 1, 1);
        panel.say(c, style.?, e.name[0..e.name_len], .{ .x = 14, .y = y + 11 }, false);
        CGContextSetGrayFillColor(c, back, 1); // ends a long name
        CGContextFillRect(c, .{ .x = split - 10, .y = y, .w = width - split + 10, .h = row });
        CGContextSetGrayFillColor(c, 0.75, 1);
        panel.say(c, style.?, e.title[0..e.title_len], .{ .x = split, .y = y + 11 }, false);
    }
    CGContextFlush(c);
}
fn showWork(ctx: ?*anyopaque) callconv(.c) void {
    if (!opened or @intFromPtr(ctx) != serial or count == 0) return;
    const area = wm.mons[wm.mon].area;
    const height: f64 = @floatFromInt(@as(usize, @min(count, rows_max)) * row);
    style = panel.listFont(17) orelse return;
    window = panel.Panel.open(.{
        .x = @floor(area.x + (area.w - width) / 2),
        .y = @floor(area.y + (area.h - height) / 3),
        .w = width,
        .h = height,
    }, 101) orelse return; // the level of menus; without it the keys still work
    draw();
    window.?.show();
}

// ---- Open and close ----

/// The next window to select. null: nothing is yet.
fn next(from: ?usize, n: usize, back: bool, on_first: bool) usize {
    const i = from orelse return if (back) n - 1 else if (on_first and n > 1) 1 else 0;
    return if (back) (i + n - 1) % n else (i + 1) % n;
}

fn open(back: bool) void {
    var list: [entries.len]*wm.Win = undefined;
    count = wm.recent(&list);
    serial += 1;
    opened = true;
    for (list[0..count], entries[0..count]) |w, *e| {
        e.* = .{ .id = w.id };
        e.name_len = os.appName(&w.app.psn, &e.name);
        const ask = std.heap.c_allocator.create(Ask) catch continue;
        ask.* = .{ .serial = serial, .win = w };
        os.async(w.app.queue, ask, askWork);
    }
    if (count > 0) at = next(null, count, back, list[0] == wm.focused);
    os.after(delay, @ptrFromInt(serial), showWork);
    os.after(1000, @ptrFromInt(serial), watch);
}
fn close() void {
    opened = false;
    if (window) |w| w.close();
    if (style) |s| os.CFRelease(s);
    window = null;
    style = null;
}
/// The release can go unseen, as while a password is typed. Then nothing else would close it.
fn watch(ctx: ?*anyopaque) callconv(.c) void {
    if (!opened or @intFromPtr(ctx) != serial) return;
    if (os.CGEventSourceFlagsState(0) & mod != 0) return os.after(1000, ctx, watch);
    if (switching.swap(false, .seq_cst)) close();
}

// ---- Keys ----

pub fn nextWork(_: ?*anyopaque) callconv(.c) void {
    step(false);
}
pub fn backWork(_: ?*anyopaque) callconv(.c) void {
    step(true);
}
fn step(back: bool) void {
    if (!opened) return open(back);
    if (count == 0) return;
    at = next(at, count, back, true);
    draw();
}
pub fn goWork(_: ?*anyopaque) callconv(.c) void {
    if (!opened) return;
    close();
    if (count > 0) wm.pick(entries[at].id);
}
pub fn cancelWork(_: ?*anyopaque) callconv(.c) void {
    close();
}

test "next" {
    const t = std.testing;
    try t.expectEqual(1, next(null, 3, false, true)); // the one before
    try t.expectEqual(0, next(null, 3, false, false)); // from an empty desktop
    try t.expectEqual(0, next(null, 1, false, true));
    try t.expectEqual(2, next(null, 3, true, true));
    try t.expectEqual(0, next(2, 3, false, true));
    try t.expectEqual(2, next(0, 3, true, true));
}
