//! The application launcher: left command + return, some letters, return.
//!
//! It costs nothing while closed: no process, no window, no index. Opening it lists the
//! directories below. It never takes focus: the keys come from the event tap of main.zig, so
//! that not one of them is lost to the application in front, whatever the input source.
const std = @import("std");
const wm = @import("wm.zig");
const os = @import("os.zig");
const panel = @import("panel.zig");
const Ref = os.Ref;

/// The tap gives every key to the launcher. Set there, cleared here.
pub var typing: std.atomic.Value(bool) = .init(false);
/// Closes after so many ms without a key.
pub const patience = 10_000;

const places = [_][:0]const u8{
    "/Applications",
    "/System/Applications",
    "~/Applications",
};
const finder = "/System/Library/CoreServices/Finder.app";

// ---- The applications ----

// Untouched pages of these take no memory.
var text: [128 * 1024]u8 = undefined; // paths, each with a 0 behind it
var used: usize = 0;
const App = struct { path: [:0]const u8, name: []const u8 };
var apps: [1024]App = undefined;
var count: usize = 0;

const Dirent = extern struct { ino: u64, seek: u64, reclen: u16, len: u16, kind: u8, name: [1024]u8 };
extern "c" fn opendir([*:0]const u8) ?*anyopaque;
extern "c" fn readdir(*anyopaque) ?*Dirent;
extern "c" fn closedir(*anyopaque) c_int;
extern "c" fn getenv([*:0]const u8) ?[*:0]const u8;

fn path(parts: []const []const u8) ?[:0]const u8 {
    const from = used;
    for (parts) |p| {
        if (used + p.len >= text.len) {
            used = from;
            return null;
        }
        @memcpy(text[used..][0..p.len], p);
        used += p.len;
    }
    text[used] = 0;
    used += 1;
    return text[from .. used - 1 :0];
}
fn add(p: [:0]const u8) void {
    if (count == apps.len) return;
    const slash = std.mem.lastIndexOfScalar(u8, p, '/').?;
    apps[count] = .{ .path = p, .name = p[slash + 1 .. p.len - 4] };
    count += 1;
}
fn list(dir: [:0]const u8, deeper: bool) void {
    const d = opendir(dir) orelse return;
    defer _ = closedir(d);
    while (readdir(d)) |e| {
        const name = e.name[0..e.len];
        if (name.len == 0 or name[0] == '.') continue;
        const from = used;
        const p = path(&.{ dir, "/", name }) orelse return;
        if (std.mem.endsWith(u8, name, ".app")) {
            add(p);
        } else if (deeper) list(p, false) else used = from;
    }
}

// ---- Finding ----

fn low(c: u8) u8 {
    return std.ascii.toLower(c);
}
fn begins(name: []const u8, what: []const u8) bool {
    return std.ascii.startsWithIgnoreCase(name, what);
}
/// Lower is better, null: no match. The name begins with it, then a word of the name does,
/// then it is somewhere inside, then only its letters are there in that order.
fn rank(name: []const u8, what: []const u8) ?usize {
    const class: usize = blk: {
        if (begins(name, what)) break :blk 0;
        var inside = false;
        for (1..name.len) |i| if (begins(name[i..], what)) {
            if (name[i - 1] == ' ') break :blk 1;
            inside = true;
        };
        if (inside) break :blk 2;
        var n: usize = 0;
        for (name) |c| if (n < what.len and low(c) == low(what[n])) {
            n += 1;
        };
        if (n < what.len) return null;
        break :blk 3;
    };
    return class * 4096 + if (what.len == 0) 0 else name.len;
}
fn before(a: App, ra: usize, b: App, rb: usize) bool {
    return if (ra != rb) ra < rb else std.ascii.lessThanIgnoreCase(a.name, b.name);
}

const rows = 8;
var query: [64]u8 = undefined;
var typed: usize = 0;
var found: [rows]struct { app: App, rank: usize } = undefined;
var hits: usize = 0;
var at: usize = 0; // the selected one

fn find() void {
    hits = 0;
    at = 0;
    for (apps[0..count]) |a| {
        const r = rank(a.name, query[0..typed]) orelse continue;
        var i = hits;
        while (i > 0 and before(a, r, found[i - 1].app, found[i - 1].rank)) i -= 1;
        if (i == rows) continue;
        if (hits < rows) hits += 1;
        var k = hits - 1;
        while (k > i) : (k -= 1) found[k] = found[k - 1];
        found[i] = .{ .app = a, .rank = r };
    }
}

// ---- The window ----

const width = 560;
const row = 34;
const height = row * (rows + 1);

extern "c" fn CGContextSetGrayFillColor(Ref, f64, f64) void;
extern "c" fn CGContextFillRect(Ref, wm.Rect) void;
extern "c" fn CGContextFlush(Ref) void;

var window: ?panel.Panel = null;
var style: ?Ref = null;

fn say(c: Ref, line: usize, words: []const u8) void {
    panel.say(c, style.?, words, .{ .x = 14, .y = height - @as(f64, @floatFromInt(line * row)) - 23 }, false);
}
fn draw() void {
    const c = (window orelse return).context;
    CGContextSetGrayFillColor(c, 0.07, 1);
    CGContextFillRect(c, .{ .w = width, .h = height });
    CGContextSetGrayFillColor(c, 0.25, 1);
    if (hits > 0) CGContextFillRect(c, .{ .y = @floatFromInt(height - (at + 2) * row), .w = width, .h = row });
    CGContextSetGrayFillColor(c, 1, 1);
    query[typed] = '|'; // there is always room for it
    say(c, 0, query[0 .. typed + 1]);
    CGContextSetGrayFillColor(c, 0.8, 1);
    for (found[0..hits], 1..) |*f, i| say(c, i, f.app.name);
    CGContextFlush(c);
}

fn open() void {
    used = 0;
    count = 0;
    typed = 0;
    for (places) |p| {
        if (p[0] != '~') list(p, true) else if (getenv("HOME")) |h| {
            if (path(&.{ std.mem.span(h), p[1..] })) |full| list(full, true);
        }
    }
    add(finder);
    find();

    const area = wm.mons[wm.mon].area;
    window = panel.Panel.open(.{
        .x = @floor(area.x + (area.w - width) / 2),
        .y = @floor(area.y + (area.h - height) / 3),
        .w = width,
        .h = height,
    }, 101) orelse return close(); // the level of menus
    style = panel.listFont(17) orelse return close();
    draw();
    window.?.show();
    key_at = os.now();
    os.after(patience, null, expire);
}
pub fn close() void {
    typing.store(false, .seq_cst);
    if (window) |w| w.close();
    if (style) |s| os.CFRelease(s);
    window = null;
    style = null;
}
pub fn closeWork(_: ?*anyopaque) callconv(.c) void {
    close();
}
var key_at: u64 = 0;
fn expire(_: ?*anyopaque) callconv(.c) void {
    if (window == null) return;
    const idle = os.now() - key_at;
    if (idle >= patience) close() else os.after(patience - idle, null, expire);
}

// ---- Starting ----

extern "c" fn CFURLCreateFromFileSystemRepresentation(?Ref, [*]const u8, isize, u8) ?Ref;
extern "c" fn LSOpenCFURLRef(Ref, ?*?Ref) i32;
extern "c" fn dispatch_get_global_queue(isize, usize) os.Queue;

fn startWork(ctx: ?*anyopaque) callconv(.c) void { // can take a while
    const url: Ref = ctx.?;
    _ = LSOpenCFURLRef(url, null);
    os.CFRelease(url);
}
extern "c" fn access([*:0]const u8, c_int) c_int;

/// Vivaldi gets its own extension and flags from the launcher home-manager makes; started
/// directly it comes up without them.
const vivaldi = "/Applications/Vivaldi.app";
const vivaldi_launcher = "/Applications/Home Manager Apps/Vivaldi Launcher.app"; // in the home directory

fn start(a: App) void {
    var buf: [1024]u8 = undefined;
    var p: []const u8 = a.path;
    if (std.mem.eql(u8, p, vivaldi)) if (getenv("HOME")) |h| {
        if (std.fmt.bufPrintSentinel(&buf, "{s}" ++ vivaldi_launcher, .{std.mem.span(h)}, 0)) |l| {
            if (access(l.ptr, 0) == 0) p = l;
        } else |_| {}
    };
    if (p[0] == '~') p = std.fmt.bufPrint(&buf, "{s}{s}", .{ std.mem.span(getenv("HOME") orelse return), p[1..] }) catch return;
    const url = CFURLCreateFromFileSystemRepresentation(null, p.ptr, @intCast(p.len), 1) orelse return;
    os.async(dispatch_get_global_queue(0x21, 0), @constCast(url), startWork);
}

pub const Target = struct { id: [:0]const u8, path: [:0]const u8 };

/// To the window of the application that had focus last. Without one, start or reopen it.
pub fn goWork(ctx: ?*anyopaque) callconv(.c) void {
    const t: *const Target = @ptrCast(@alignCast(ctx));
    var it = wm.apps;
    while (it) |a| : (it = a.next) if (os.isBundle(&a.psn, t.id) and wm.visit(a)) return;
    start(.{ .path = t.path, .name = "" });
}

// ---- Keys ----

pub const Key = packed struct(usize) { code: u16, control: bool, command: bool, shift: bool, again: bool, _: u44 = 0 };

/// By place on an ANSI keyboard, as with the Korean input source a key has no letter.
const letters = "asdfhgzxcv\x00bqweryt123465=97-80\x00ou\x00ip\x00lj\x00k\x00\x00,/nm.\x00 ";

fn letter(code: u16) u8 {
    return if (code < letters.len) letters[code] else 0;
}

/// A key while typing is set, or the one that set it.
pub fn keyWork(ctx: ?*anyopaque) callconv(.c) void {
    const k: Key = @bitCast(@intFromPtr(ctx));
    if (!typing.load(.seq_cst)) return;
    if (window == null) return open();
    key_at = os.now();
    switch (k.code) {
        36, 76 => { // return, enter
            if (k.again) return;
            if (!k.command and hits > 0) start(found[at].app);
            return close();
        },
        53 => return close(), // escape
        51 => typed -|= 1, // backspace
        125 => return move(1),
        126 => return move(-1),
        48 => return move(if (k.shift) -1 else 1), // tab
        else => {
            const c = letter(k.code);
            if (k.control) switch (c) {
                'n', 'j' => return move(1),
                'p', 'k' => return move(-1),
                'u' => typed = 0,
                else => return,
            } else {
                if (c == 0 or typed + 1 == query.len) return;
                query[typed] = c;
                typed += 1;
            }
        },
    }
    find();
    draw();
}
fn move(by: isize) void {
    if (hits == 0) return;
    at = @intCast(@mod(@as(isize, @intCast(at)) + by, @as(isize, @intCast(hits))));
    draw();
}

// ---- Tests ----

fn first(what: []const u8) []const u8 {
    typed = what.len;
    @memcpy(query[0..typed], what);
    find();
    return if (hits == 0) "" else found[0].app.name;
}
test "finding" {
    const t = std.testing;
    count = 0;
    used = 0;
    for ([_][:0]const u8{ "/A/Visual Studio Code.app", "/A/Safari.app", "/A/System Settings.app", "/A/Vivaldi.app", "/A/Notes.app", "/A/TextEdit.app", "/A/Terminal.app", "/A/Activity Monitor.app", "/A/VoiceMemos.app", "/A/Stickies.app" }) |p| add(p);
    try t.expectEqualStrings("Vivaldi", first("vi"));
    try t.expectEqualStrings("Visual Studio Code", first("vsc"));
    try t.expectEqualStrings("Visual Studio Code", first("code"));
    try t.expectEqualStrings("System Settings", first("set"));
    try t.expectEqualStrings("Activity Monitor", first("mon"));
    try t.expectEqualStrings("TextEdit", first("edit"));
    try t.expectEqualStrings("", first("xyz"));
    try t.expectEqual(rows, (try all()));
}
fn all() !usize {
    _ = first("");
    for (1..hits) |i| try std.testing.expect(std.ascii.lessThanIgnoreCase(found[i - 1].app.name, found[i].app.name));
    return hits;
}
test "letters" {
    const t = std.testing;
    const want = [_]struct { u16, u8 }{ .{ 0, 'a' }, .{ 4, 'h' }, .{ 11, 'b' }, .{ 12, 'q' }, .{ 17, 't' }, .{ 18, '1' }, .{ 23, '5' }, .{ 25, '9' }, .{ 29, '0' }, .{ 31, 'o' }, .{ 32, 'u' }, .{ 34, 'i' }, .{ 35, 'p' }, .{ 37, 'l' }, .{ 38, 'j' }, .{ 40, 'k' }, .{ 45, 'n' }, .{ 46, 'm' }, .{ 47, '.' }, .{ 49, ' ' }, .{ 36, 0 }, .{ 48, 0 }, .{ 200, 0 } };
    for (want) |w| try t.expectEqual(w[1], letter(w[0]));
}
