//! The window manager: what goes where, and who has focus. See README.md.
//!
//! The main thread owns the layout and never waits for an application. Every application
//! has a serial queue, and only code on that queue ("worker") talks to it. An application
//! that hangs therefore delays nothing but its own windows.
//!
//! Every notification does the same: read the application again (scan) and apply the
//! difference (take). No event has logic of its own that could miss or misorder it.
const std = @import("std");
const testing = @import("builtin").is_test;
const os = if (testing) @import("fake.zig") else @import("os.zig");
const gpa = if (testing) std.testing.allocator else std.heap.c_allocator;

pub const Point = extern struct { x: f64 = 0, y: f64 = 0 };
pub const Size = extern struct { w: f64 = 0, h: f64 = 0 };
pub const Rect = extern struct {
    x: f64 = 0,
    y: f64 = 0,
    w: f64 = 0,
    h: f64 = 0,

    pub fn overlaps(a: Rect, b: Rect) bool {
        return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h;
    }
    fn eql(a: Rect, b: Rect) bool {
        return near(a.x, b.x) and near(a.y, b.y) and near(a.w, b.w) and near(a.h, b.h);
    }
};

/// What an application says about a window.
pub const Info = struct {
    frame: Rect = .{},
    minimized: bool = false,
    full: bool = false,
    kind: enum { tile, float, ignore, unfinished } = .ignore,
};
pub const Answer = enum { ok, gone, failed };
pub const Display = struct { key: u128, full: Rect, area: Rect, main: bool };

pub const monitors_max = 8;
pub const desks = 9; // per monitor
const Desk = usize; // monitor * desks + n

const Axis = enum { x, y };
const Node = struct {
    up: ?*Node = null,
    kids: ?[2]*Node = null,
    win: ?*Win = null,
    axis: ?Axis = null, // chosen when the split is first shown
    percent: ?u8 = null, // first child's share, null until manually adjusted
};

pub const App = struct {
    pid: i32,
    psn: os.Psn,
    ax: os.Ref,
    queue: os.Queue,
    queued: std.atomic.Value(bool) = .init(false), // a scan is waiting to run
    // main
    next: ?*App = null,
    tries: u3 = 0,
    focus: u32 = 0, // the focused window it reported last
    front: bool = true, // it came to the front: its focus counts even if it is the same
    jump: bool = false, // go to where focus is once this application has been read
    adopt: bool, // it was running before us
    dead: bool = false,
    // worker
    observer: ?os.Ref = null,
    wins: ?*Win = null,
};

/// free: the user places it. The others we place, and put back when they move.
const Mode = enum { free, tiled, parked };

pub const Win = struct {
    id: u32,
    app: *App,
    ax: os.Ref,
    tiles: bool, // or else it floats
    // main
    next: ?*Win = null,
    desk: ?Desk = null,
    home: Desk = 0, // where it returns to when the monitor of that desktop does
    leaf: ?*Node = null,
    on: bool = false, // not minimized, nor hidden with its application
    mode: Mode = .free,
    frame: Rect, // where it was sent last
    saved: Rect, // floating: where to show it again
    width: f64, // what it really takes, which can be more than it was given
    stamp: u64 = 0, // when it had focus last
    // under os.lock
    want: Rect = .{},
    held: Mode = .free,
    queued: bool = false,
    // worker
    sibling: ?*Win = null,
    got: Rect, // where it ended up
    asked: ?Size = null, // null: it has to be sent again, whatever got says
    full: bool = false,
    listed: bool = true,
    dead: bool = false,
    fixes: u32 = 0,
    fixed_at: u64 = 0,
};

const Seen = struct { win: *Win, fresh: bool, dead: bool = false, listed: bool, on: ?bool, frame: Rect, swapped: bool = false };
const Report = struct { app: *App, ok: bool, again: bool, hidden: bool = false, focus: u32 = 0, count: usize = 0, seen: []Seen };

const Monitor = struct { key: u128 = 0, on: bool = false, full: Rect = .{}, area: Rect = .{}, desk: usize = 0 };

pub var apps: ?*App = null;
pub var wins: ?*Win = null;
pub var root: [monitors_max * desks]?*Node = @splat(null);
pub var zoom: [monitors_max * desks]?*Win = @splat(null); // the tile that covers the others
var dirty: [monitors_max * desks]bool = @splat(false);
pub var mons: [monitors_max]Monitor = @splat(.{});
pub var mon: usize = 0; // the monitor in use
pub var focused: ?*Win = null; // null on an empty desktop
var asked: ?*Win = null; // the window we last asked macOS to focus
pub var quiet_until: u64 = 0; // until then reports of another focus are echoes of older requests
pub var front_now: i32 = 0; // the application in front
pub var front_before: i32 = 0; // and the one before it
pub var idle: i32 = 0; // the Finder, while it is in front only because the desktop is empty
pub var lost_at: u64 = 0; // when the focused window last went away
var ticks: u64 = 0;
pub var only: i32 = 0; // not 0: manage this process only
/// Called when the monitor in use, its desktop or the monitors may have changed.
pub var onDesk: ?*const fn () void = null;

fn tell() void {
    if (onDesk) |f| f();
}

fn near(a: f64, b: f64) bool {
    return @abs(a - b) < 1;
}
fn create(comptime T: type, value: T) *T {
    const p = gpa.create(T) catch @panic("out of memory");
    p.* = value;
    return p;
}
fn appOf(pid: i32) ?*App {
    var it = apps;
    while (it) |a| : (it = a.next) if (a.pid == pid) return a;
    return null;
}
fn winOf(id: u32) ?*Win {
    var it = wins;
    while (it) |w| : (it = w.next) if (w.id == id) return w;
    return null;
}
pub fn deskNow() Desk {
    return mon * desks + mons[mon].desk;
}
pub fn shown(desk: Desk) bool {
    const m = &mons[desk / desks];
    return m.on and m.desk == desk % desks;
}

// ---- Worker: everything that waits for an application ----

fn later(ctx: ?*anyopaque) callconv(.c) void { // main; by pid, as the application may be gone
    const a = appOf(@intCast(@intFromPtr(ctx))) orelse return;
    if (a.tries >= 6) return;
    os.after(@as(u64, 150) << a.tries, ctx, scanPid);
    a.tries += 1;
}
fn scanPid(ctx: ?*anyopaque) callconv(.c) void {
    if (appOf(@intCast(@intFromPtr(ctx)))) |a| scan(a);
}
fn pidPtr(pid: i32) ?*anyopaque {
    return @ptrFromInt(@as(usize, @intCast(pid)));
}

fn sendWork(ctx: ?*anyopaque) callconv(.c) void {
    send(@ptrCast(@alignCast(ctx)));
}
/// Puts the window where it should be, unless it is there.
fn send(w: *Win) void {
    os.lock();
    const r = w.want;
    w.queued = false;
    os.unlock();
    if (w.dead) return;
    if (w.full) { // the scan that sees it leave fullscreen sends it
        w.asked = null;
        return;
    }
    const size_changed = w.asked == null or w.asked.?.w != r.w or w.asked.?.h != r.h;
    if (!size_changed and r.x == w.got.x and r.y == w.got.y) return;
    const at: Point = .{ .x = r.x, .y = r.y };
    if (size_changed) w.asked = null;
    if (os.setPosition(w.ax, at)) {
        if (!size_changed) { // a move alone, as in switching desktops, is a single call
            w.got.x = r.x;
            w.got.y = r.y;
            return;
        }
        var info: Info = .{};
        var answer: Answer = if (os.setSize(w.ax, .{ .w = r.w, .h = r.h })) os.look(w.ax, &info) else .failed;
        if (answer == .ok and (info.frame.x != r.x or info.frame.y != r.y)) {
            // It was too big for its new place and stopped short of it. Now it fits.
            _ = os.setPosition(w.ax, at);
            answer = os.look(w.ax, &info);
        }
        if (answer == .ok and info.full) return; // it just went there: see above
        if (answer == .ok) {
            w.got = info.frame;
            w.asked = .{ .w = r.w, .h = r.h };
            return;
        }
    }
    w.asked = null;
    os.async(null, pidPtr(w.app.pid), later);
}

/// Puts a window back that moved by itself or was dragged.
fn fix(w: *Win, frame: Rect) void {
    os.lock();
    const want = w.want;
    const held = w.held;
    const busy = w.queued;
    os.unlock();
    if (busy) return;
    if (held == .free and (w.asked != null or want.w == 0)) { // or it never got there
        w.got = frame;
        return;
    }
    // macOS lifts a parked window so that its title bar stays in reach: only x matters then.
    if (w.asked != null) {
        if (held == .parked and near(frame.x, w.got.x)) return;
        if (held == .tiled and (frame.eql(w.got) or frame.eql(want))) return;
    }
    if (os.mouseDown()) return;
    // Bounded, or a window that insists on its own place would be sent for ever.
    if (w.asked != null and os.now() - w.fixed_at > 1000) w.fixes = 0;
    w.fixes += 1;
    w.fixed_at = os.now();
    if (w.fixes > 4) {
        w.got = frame;
        return;
    }
    w.asked = null;
    send(w);
}

fn see(r: *Report, w: *Win, answer: Answer, info: *const Info, fresh: bool, hidden: bool) void {
    const s = &r.seen[r.count];
    r.count += 1;
    s.* = .{ .win = w, .fresh = fresh, .listed = w.listed, .on = null, .frame = w.got };
    if (answer == .gone and !w.listed) {
        // While the screen is locked every window reads as gone.
        if (os.locked()) {
            r.again = true;
        } else {
            s.dead = true;
            w.dead = true;
        }
    } else if (answer != .ok) {
        r.again = true;
    } else {
        w.full = info.full;
        // Not listed and on no other native space: a background tab, or closed but kept.
        s.on = !hidden and !info.minimized and (w.listed or os.elsewhere(w.id));
        s.frame = info.frame;
        if (s.on.? and w.listed and !w.full) fix(w, info.frame);
    }
}

fn read(a: *App) *Report {
    var known: usize = 0;
    var it = a.wins;
    while (it) |w| : (it = w.sibling) {
        w.listed = false;
        known += 1;
    }
    const r = create(Report, .{ .app = a, .ok = false, .again = true, .seen = &.{} });
    if (a.observer == null) a.observer = os.observe(a.pid, a.ax);
    const observer = a.observer orelse return r;
    const list = os.windows(a.ax) orelse return r;
    defer os.release(list);
    const n = os.count(list);
    r.ok = true;
    r.again = false;
    r.seen = gpa.alloc(Seen, known + n) catch @panic("out of memory");

    const hidden = os.isHidden(a.ax);
    r.hidden = hidden;
    for (0..n) |i| {
        const el = os.item(list, i);
        const id = os.windowId(el);
        if (id == 0) continue;
        var info: Info = .{};
        it = a.wins;
        while (it) |w| : (it = w.sibling) if (w.id == id and !w.dead) break;
        if (it) |w| {
            if (w.listed) continue;
            w.listed = true;
            see(r, w, os.look(w.ax, &info), &info, false, hidden);
            continue;
        }
        const answer = os.look(el, &info);
        // Electron and Java announce a window before it is one. Worth another look.
        if (answer == .failed or info.kind == .unfinished) r.again = true;
        if (answer != .ok or !(info.kind == .tile or info.kind == .float)) continue;
        const w = create(Win, .{
            .id = id,
            .app = a,
            .ax = os.retain(el),
            .tiles = info.kind == .tile and os.resizable(el),
            .frame = info.frame,
            .saved = info.frame,
            .width = info.frame.w,
            .got = info.frame,
            .sibling = a.wins,
        });
        a.wins = w;
        os.watch(observer, a.pid, el);
        see(r, w, .ok, &info, true, hidden);
    }
    // Not listed: closed, a background tab, or on another native space.
    it = a.wins;
    while (it) |w| : (it = w.sibling) {
        if (w.listed or w.dead) continue;
        var info: Info = .{};
        see(r, w, os.look(w.ax, &info), &info, false, hidden);
    }
    r.focus = os.focusedWindow(a.ax);
    return r;
}

fn scanWork(ctx: ?*anyopaque) callconv(.c) void {
    const a: *App = @ptrCast(@alignCast(ctx));
    a.queued.store(false, .seq_cst); // before reading: what changes from here on is read again
    os.async(null, read(a), takeWork);
}
fn scan(a: *App) void {
    if (!a.queued.swap(true, .seq_cst)) os.async(a.queue, a, scanWork);
}

// ---- Layout ----

fn put(w: *Win, r: Rect, mode: Mode) void {
    if (mode == w.mode and std.meta.eql(r, w.frame)) return;
    w.frame = r;
    w.mode = mode;
    os.lock();
    w.want = r;
    w.held = mode;
    const queued = w.queued;
    w.queued = true;
    os.unlock();
    if (!queued) os.async(w.app.queue, w, sendWork);
}

/// The window of the desktop that had focus last.
fn top(desk: Desk, tiled: bool) ?*Win {
    var best: ?*Win = null;
    var it = wins;
    while (it) |w| : (it = w.next) {
        if (!w.on or w.desk != desk or (if (w.tiles) w.leaf == null else tiled)) continue;
        if (best == null or w.stamp > best.?.stamp) best = w;
    }
    return best;
}

fn unplug(w: *Win) void {
    const n = w.leaf orelse return;
    const desk = w.desk.?;
    if (zoom[desk] == w) zoom[desk] = null;
    if (n.up) |up| { // the sibling takes the place of the split
        const kids = up.kids.?;
        const s = if (kids[0] == n) kids[1] else kids[0];
        const parent = up.up;
        up.* = s.*;
        up.up = parent;
        if (s.win) |x| x.leaf = up;
        if (s.kids) |k| for (k) |kid| {
            kid.up = up;
        };
        gpa.destroy(s);
    } else root[desk] = null;
    gpa.destroy(n);
    w.leaf = null;
    dirty[desk] = true;
}

/// Puts the window on the desktop. A tile splits the one that had focus last.
fn plug(w: *Win, desk: Desk) void {
    unplug(w);
    w.desk = desk;
    dirty[desk] = true;
    if (!w.tiles or !w.on) return;
    const at = top(desk, true);
    const n = create(Node, .{ .win = w });
    w.leaf = n;
    const t = at orelse {
        root[desk] = n;
        return;
    };
    const split = t.leaf.?;
    const old = create(Node, .{ .up = split, .win = t });
    t.leaf = old;
    n.up = split;
    split.win = null;
    split.kids = .{ old, n };
}

/// Split the longer side. Keep existing splits facing the same way while resizing
/// their part of the tree, even when the longer side changes.
fn layout(n: *Node, r: Rect, resized: bool) void {
    if (n.win) |w| {
        const desk = w.desk.?;
        return place(w, if (zoom[desk] == w) mons[desk / desks].area else r, .tiled);
    }
    const keep = resized or n.percent != null;
    if (!keep or n.axis == null) n.axis = if (r.w >= r.h) .x else .y;
    const percent: f64 = @floatFromInt(n.percent orelse 50);
    var a = r;
    var b = r;
    if (n.axis == .x) {
        a.w = @floor(r.w * percent / 100);
        b.w = r.w - a.w;
        b.x += a.w;
    } else {
        a.h = @floor(r.h * percent / 100);
        b.h = r.h - a.h;
        b.y += a.h;
    }
    layout(n.kids.?[0], a, keep);
    layout(n.kids.?[1], b, keep);
}

/// Hidden windows wait outside a bottom corner of their monitor with one pixel on it, as
/// far out as macOS lets a window go. Not on a monitor next to it, if there is one.
fn parking(m: usize, size: Size, width: f64) Rect {
    const f = mons[m].full;
    const y = f.y + f.h - 1;
    var last = f;
    for (&mons) |*o| if (o.on and o.full.x + o.full.w > last.x + last.w) {
        last = o.full;
    };
    for ([_]f64{ f.x + f.w - 1, f.x - width + 1 }) |x| {
        const spot: Rect = .{ .x = x, .y = y, .w = width, .h = size.h };
        for (&mons, 0..) |*o, i| {
            if (o.on and i != m and o.full.overlaps(spot)) break;
        } else return .{ .x = x, .y = y, .w = size.w, .h = size.h };
    }
    // Nothing is right of the rightmost monitor.
    return .{ .x = last.x + last.w - 1, .y = last.y + last.h - 1, .w = size.w, .h = size.h };
}

// Keep the logical desktop (and focus) unchanged until the fingers lift.
// Both trees use the same rounded displacement, one display width apart.
var offset: [monitors_max * desks]?f64 = @splat(null);

pub fn slide(progress: f64) void {
    clearSlide();
    if (progress != 0) {
        const width = mons[mon].area.w;
        const dx = -@round(progress * width);
        const other = mon * desks + (mons[mon].desk + (if (progress > 0) @as(usize, 1) else desks - 1)) % desks;
        offset[deskNow()] = dx;
        offset[other] = dx + (if (progress > 0) width else -width);
        dirty[deskNow()] = true;
        dirty[other] = true;
    }
    arrangeDirty();
}

fn clearSlide() void {
    for (&offset, 0..) |*x, d| {
        if (x.* != null) dirty[d] = true;
        x.* = null;
    }
}

fn place(w: *Win, frame: Rect, mode: Mode) void {
    const d = w.desk.?;
    const dx = offset[d] orelse return put(w, frame, mode);
    const m = d / desks;
    var r = frame;
    r.x += dx;
    if (!r.overlaps(mons[m].area)) {
        return put(w, parking(m, .{ .w = r.w, .h = r.h }, @max(w.width, r.w)), .parked);
    }
    // Ignore position reports for floating windows until their saved frames are restored.
    put(w, r, .tiled);
}

fn arrange(desk: Desk) void {
    const m = desk / desks;
    dirty[desk] = false;
    if (!mons[m].on) return;
    const visible = shown(desk) or offset[desk] != null;
    if (visible) if (root[desk]) |n| layout(n, mons[m].area, false);
    var it = wins;
    while (it) |w| : (it = w.next) {
        if (w.desk != desk or !w.on or (w.tiles and w.leaf == null)) continue;
        if (!visible) {
            put(w, parking(m, .{ .w = w.frame.w, .h = w.frame.h }, @max(w.width, w.frame.w)), .parked);
        } else if (!w.tiles and (w.mode != .free or offset[desk] != null)) place(w, w.saved, .free);
    }
}

fn arrangeDirty() void {
    // What shows goes first, so that it does not wait behind what goes away.
    for (0..dirty.len) |i| if (dirty[i] and shown(i)) arrange(i);
    for (0..dirty.len) |i| if (dirty[i]) arrange(i);
}

// ---- Focus ----

fn took(w: *Win) void {
    focused = w;
    ticks += 1;
    w.stamp = ticks;
    mon = w.desk.? / desks;
    tell();
    uncover(w);
}
/// The tile that has focus is not to be covered by another one.
fn uncover(w: *Win) void {
    const desk = w.desk.?;
    if (w.leaf == null or zoom[desk] == null or zoom[desk] == w) return;
    zoom[desk] = null;
    arrange(desk);
}

fn raiseWork(ctx: ?*anyopaque) callconv(.c) void {
    const w: *Win = @ptrCast(@alignCast(ctx));
    if (!w.dead) os.raise(w.ax);
}
fn focus(w: *Win) void {
    took(w);
    asked = w;
    w.app.focus = w.id; // so that only something else is news
    quiet_until = os.now() + 300;
    idle = 0;
    os.activate(&w.app.psn, w.id);
    os.async(w.app.queue, w, raiseWork);
}

/// The last focus of the desktop in use. On an empty one keys must not go on to a window
/// that is hidden, so the Finder comes to the front without its windows.
fn refocus() void {
    if (top(deskNow(), false)) |w| return focus(w);
    focused = null;
    asked = null;
    quiet_until = os.now() + 300;
    idle = os.activateNone();
}

fn show(desk: Desk) void {
    const m = desk / desks;
    const old = m * desks + mons[m].desk;
    mon = m;
    mons[m].desk = desk % desks;
    tell();
    if (old == desk) return;
    clearSlide();
    dirty[old] = true;
    dirty[desk] = true;
    arrangeDirty();
}

/// macOS says that this window has focus.
fn reported(w: *Win, fresh: bool, checked: bool) void {
    const desk = w.desk orelse return;
    if (!w.on) return;
    if (w == asked) asked = null else if (!fresh and os.now() < quiet_until) {
        // Or the user was that quick. The application is asked again when it is over.
        if (!rechecks) os.after(quiet_until - os.now(), null, recheck);
        rechecks = true;
        return;
    }
    if (w == focused) return;
    if (!shown(desk)) {
        // Either the user went to a hidden window (cmd-tab, the Dock) or macOS picked it
        // because the one before closed, or its application quit or was hidden. Only the
        // first may change the desktop, so the application before is asked about it first.
        if (os.now() - lost_at < 500) return refocus();
        if (!checked and front_now == w.app.pid) if (appOf(front_before)) |b| {
            b.jump = true;
            return scan(b);
        };
        show(desk);
    }
    took(w);
}

/// The user did go to a hidden window.
fn follow() void {
    const a = appOf(os.frontPid()) orelse return;
    if (winOf(a.focus)) |w| reported(w, true, true);
}

var rechecks = false;
fn recheck(_: ?*anyopaque) callconv(.c) void {
    rechecks = false;
    if (appOf(os.frontPid())) |a| {
        a.front = true;
        scan(a);
    }
}

/// The focused window closed, was minimized or hidden. next: what macOS focused instead.
fn lost(next: ?*Win) void {
    const desk = deskNow();
    focused = null;
    lost_at = os.now();
    if (next) |w| if (w.on and w.desk == desk) return took(w);
    if (top(desk, false)) |w| return focus(w);
    // The desktop is empty. The application stays in front, so that cmd-n still means it.
    const w = next orelse return;
    if (!w.on or w.desk == null) return;
    if (shown(w.desk.?)) took(w) else refocus();
}

// ---- Applying what a scan found ----

fn monitorAt(r: Rect) ?usize {
    const x = r.x + r.w / 2;
    const y = r.y + r.h / 2;
    for (&mons, 0..) |*m, i| {
        if (m.on and x >= m.full.x and x < m.full.x + m.full.w and y >= m.full.y and y < m.full.y + m.full.h) return i;
    }
    return null;
}

/// A native tab is a window of its own, and the one it covers goes off the list: the new
/// one takes over its tile.
fn swapTabs(seen: []Seen) void {
    for (seen) |*s| {
        if (!s.listed or s.on != true or !s.win.tiles or s.win.leaf != null) continue;
        for (seen) |*o| {
            const v = o.win;
            if (o.listed or v.leaf == null or !(o.dead or o.on == false)) continue;
            s.win.leaf = v.leaf;
            s.win.leaf.?.win = s.win;
            v.leaf = null;
            if (zoom[v.desk.?] == v) zoom[v.desk.?] = s.win;
            s.win.desk = v.desk;
            s.win.home = v.home;
            s.win.stamp = v.stamp;
            if (focused == v) focused = s.win;
            if (v.app.focus == v.id) v.app.focus = s.win.id; // no news
            dirty[v.desk.?] = true;
            o.swapped = true;
            break;
        }
    }
}

fn settle(r: *Report, s: *Seen) void {
    const w = s.win;
    const was = w.on;
    w.on = s.on orelse return;
    if (w.mode == .parked and !near(w.width, s.frame.w)) if (w.desk) |d| {
        dirty[d] = true; // it has to go further out than thought
    };
    w.width = s.frame.w;
    if (!w.on) {
        unplug(w);
        if (!s.listed) w.desk = null; // should it come back, then as a new one
        return;
    }
    if (!s.listed) return;
    const at = monitorAt(s.frame);
    if (!w.tiles) {
        if (w.desk == null or (shown(w.desk.?) and w.mode == .free and at != null)) {
            const m = at orelse mon;
            w.saved = s.frame;
            w.frame = s.frame;
            w.desk = m * desks + mons[m].desk;
            if (w == focused) {
                mon = m;
                tell();
            }
            w.home = w.desk.?;
        } else if (!was) dirty[w.desk.?] = true;
        return;
    }
    if (w.leaf != null) return;
    if (w.desk == null) {
        w.home = if (r.app.adopt and at != null) at.? * desks + mons[at.?].desk else deskNow();
        plug(w, w.home);
    } else plug(w, w.desk.?);
}

fn forget(w: *Win) void {
    unplug(w);
    if (asked == w) asked = null;
    if (focused == w) focused = null;
    var p = &wins;
    while (p.*) |x| : (p = &x.next) if (x == w) {
        p.* = w.next;
        break;
    };
}
fn free(w: *Win) void {
    os.release(w.ax);
    gpa.destroy(w);
}
fn dropWork(ctx: ?*anyopaque) callconv(.c) void { // behind everything queued for the window
    const w: *Win = @ptrCast(@alignCast(ctx));
    var p = &w.app.wins;
    while (p.*) |x| : (p = &x.sibling) if (x == w) {
        p.* = w.sibling;
        break;
    };
    free(w);
}

fn takeWork(ctx: ?*anyopaque) callconv(.c) void {
    const r: *Report = @ptrCast(@alignCast(ctx));
    if (!r.app.dead) take(r);
    gpa.free(r.seen);
    gpa.destroy(r);
}
fn take(r: *Report) void {
    const a = r.app;
    const seen = r.seen[0..r.count];
    if (!r.ok) {
        if (a.jump) {
            // It does not answer: it is about to quit, or hangs. Give it time to be gone.
            if (!os.alive(a.pid)) return remove(a);
            if (a.tries >= 3) {
                a.jump = false;
                follow();
            }
        }
        return later(pidPtr(a.pid));
    }
    if (r.again) later(pidPtr(a.pid)) else a.tries = 0;
    var fresh = false;
    for (seen) |*s| if (s.fresh) {
        s.win.next = wins;
        wins = s.win;
        if (s.win.id == r.focus) fresh = true;
    };
    swapTabs(seen);
    for (seen) |*s| if (!s.dead) settle(r, s);
    var gone = false;
    for (seen) |*s| {
        const w = s.win;
        const off = s.dead or !w.on or (!s.listed and r.focus != w.id);
        // Another window has focus because this one is gone, not because the user went there.
        if (off and !s.swapped and w.id == a.focus) lost_at = os.now();
        // A window leaves the list before it is reported destroyed.
        if (w == focused and off) gone = true;
        if (!s.dead) continue;
        forget(w);
        os.async(a.queue, w, dropWork);
    }
    a.adopt = false;
    arrangeDirty();

    const told = (a.front and a.pid != idle) or fresh or r.focus != a.focus;
    const jump = a.jump;
    const before = a.focus;
    const front = a.front;
    a.front = false;
    a.jump = false;
    a.focus = r.focus;
    const next = if (os.frontPid() == a.pid) winOf(r.focus) else null;
    if (jump and (gone or r.hidden)) {
        lost_at = os.now();
        return refocus();
    }
    if (gone) return lost(next);
    if (told) if (next) |w| {
        // Focus can be read just after the window was, when that was still minimized.
        if (w.on) return if (jump) follow() else reported(w, fresh or a.pid == idle, false);
        a.focus = before;
        a.front = front;
    };
    if (jump) follow();
}

// ---- Events ----

pub fn add(pid: i32, adopt: bool) void {
    if (pid <= 0 or (only != 0 and pid != only) or appOf(pid) != null) return;
    const psn = os.regular(pid) orelse return;
    if (front_now == 0) front_now = os.frontPid();
    const a = create(App, .{
        .pid = pid,
        .psn = psn,
        .ax = os.application(pid),
        .queue = os.queueCreate(),
        .adopt = adopt,
        .next = apps,
    });
    apps = a;
    scan(a);
}

fn remove(a: *App) void {
    const gone = focused != null and focused.?.app == a;
    // macOS picks another one to be in front, and may have said so already.
    if (front_now == a.pid or front_before == a.pid) lost_at = os.now();
    a.dead = true;
    var p = &apps;
    while (p.*) |x| : (p = &x.next) if (x == a) {
        p.* = a.next;
        break;
    };
    var it = wins;
    while (it) |w| {
        it = w.next;
        if (w.app == a) forget(w);
    }
    os.async(a.queue, a, freeLater);
    arrangeDirty();
    if (a.jump) return refocus();
    if (!gone) return;
    lost(null);
    if (focused == null) recheck(null);
}
// Behind everything that was queued for it, and then behind the reports of that.
fn freeLater(ctx: ?*anyopaque) callconv(.c) void {
    os.async(null, ctx, freeApp);
}
fn freeApp(ctx: ?*anyopaque) callconv(.c) void {
    const a: *App = @ptrCast(@alignCast(ctx));
    while (a.wins) |w| {
        a.wins = w.sibling;
        free(w);
    }
    if (a.observer) |o| os.release(o);
    os.release(a.ax);
    os.queueRelease(a.queue);
    gpa.destroy(a);
}

/// Some application quit. By then its pid is often unknown.
pub fn terminated(psn: os.Psn) void {
    var it = apps;
    while (it) |a| {
        it = a.next;
        if (std.meta.eql(a.psn, psn) or !os.alive(a.pid)) remove(a);
    }
}

pub fn fronted(pid: i32) void {
    if (pid <= 0) return;
    if (pid != front_now) front_before = front_now;
    front_now = pid;
    if (pid != idle) idle = 0;
    const a = appOf(pid) orelse return add(pid, false);
    a.front = true;
    a.tries = 0;
    scan(a);
}

/// Something about the windows of the application changed.
pub fn changed(pid: i32, created: bool) void {
    const a = appOf(pid) orelse return;
    if (created) a.tries = 0;
    scan(a);
}

pub fn readMonitors() void {
    var list: [monitors_max]Display = undefined;
    const found = list[0..os.displays(&list)];
    // With every display asleep there is none. Keep what we know until one is back.
    if (found.len == 0) return;
    for (&mons) |*m| m.on = false;
    var first: ?usize = null;
    for (found) |d| {
        const slot = for (&mons, 0..) |*m, i| {
            if (m.key == d.key) break i;
        } else for (&mons, 0..) |*m, i| {
            if (m.key == 0) break i;
        } else for (&mons, 0..) |*m, i| {
            if (!m.on) break i;
        } else continue;
        const m = &mons[slot];
        m.* = .{ .key = d.key, .on = true, .full = d.full, .area = d.area, .desk = m.desk };
        if (first == null or d.main) first = slot;
    }
    const main = first orelse return;
    if (!mons[mon].on) mon = main;
    tell();
    // Windows of a monitor that is gone move to the main one, and return when it does.
    var it = wins;
    while (it) |w| : (it = w.next) {
        const desk = w.desk orelse continue;
        const to = if (mons[w.home / desks].on) w.home else main * desks + w.home % desks;
        if (to == desk) continue;
        plug(w, to);
        if (w.tiles) continue;
        w.saved.x = mons[to / desks].area.x + 50;
        w.saved.y = mons[to / desks].area.y + 50;
        w.mode = .parked; // for arrange to place it even where it shows
    }
    @memset(&dirty, true);
    arrangeDirty();
    if (focused) |w| {
        if (shown(w.desk.?)) {
            mon = w.desk.? / desks;
            tell();
            uncover(w);
        } else refocus();
    }
    // macOS moved windows about in the meantime.
    var app = apps;
    while (app) |a| : (app = a.next) {
        a.tries = 0;
        scan(a);
    }
}

/// Brings the hidden windows back into view. The caller waits for the queues.
pub fn restore() void {
    var it = wins;
    while (it) |w| : (it = w.next) {
        if (w.mode != .parked or !w.on) continue;
        const area = mons[if (mons[w.desk.? / desks].on) w.desk.? / desks else mon].area;
        put(w, .{ .x = area.x, .y = area.y, .w = w.frame.w, .h = w.frame.h }, .tiled);
    }
}

// ---- Commands ----

pub const Command = union(enum) { desk: usize, desk_step: isize, monitor_step: isize, left, down, up, right, zoom };

/// Moves an edge of the focused tile, possibly shared with other tiles, the way of the key.
/// The nearest split owns it, so the opposite key undoes it. other: the edge across the tile.
pub fn resize(dir: Command, other: bool) void {
    const w = focused orelse return;
    var n = w.leaf orelse return;
    const desk = w.desk.?;
    if (zoom[desk] != null) return;
    const axis: Axis = switch (dir) {
        .left, .right => .x,
        .up, .down => .y,
        else => unreachable,
    };
    var skipped: ?bool = null; // the side of the nearest edge
    while (n.up) |up| : (n = up) {
        if (up.axis != axis) continue;
        const second = up.kids.?[1] == n;
        if (other and second == (skipped orelse second)) {
            skipped = second;
            continue;
        }
        const percent = up.percent orelse 50;
        if (dir == .left or dir == .up) {
            if (percent <= 10) return;
            up.percent = percent - 5;
        } else {
            if (percent >= 90) return;
            up.percent = percent + 5;
        }
        return arrange(desk);
    }
}

fn neighbour(from: *Win, dir: Command) ?*Win {
    const f = from.frame;
    var best: ?*Win = null;
    var gap: f64 = 0;
    var it = wins;
    while (it) |w| : (it = w.next) {
        if (w == from or w.leaf == null or w.desk != from.desk) continue;
        const r = w.frame;
        const d = switch (dir) {
            .left => f.x - (r.x + r.w),
            .right => r.x - (f.x + f.w),
            .up => f.y - (r.y + r.h),
            .down => r.y - (f.y + f.h),
            else => unreachable,
        };
        const beside = switch (dir) {
            .left, .right => r.y < f.y + f.h and f.y < r.y + r.h,
            else => r.x < f.x + f.w and f.x < r.x + r.w,
        };
        if (d < 0 or !beside) continue;
        // The nearest; of several, the one that had focus last.
        if (best == null or d < gap or (d == gap and w.stamp > best.?.stamp)) {
            best = w;
            gap = d;
        }
    }
    return best;
}

/// The next monitor from left to right, around the end.
fn monitorStep(by: isize) usize {
    var order: [monitors_max]usize = undefined;
    var n: usize = 0;
    for (&mons, 0..) |*m, i| {
        if (!m.on) continue;
        var k = n;
        while (k > 0) : (k -= 1) {
            const o = mons[order[k - 1]].full;
            if (o.x < m.full.x or (o.x == m.full.x and o.y < m.full.y)) break;
            order[k] = order[k - 1];
        }
        order[k] = i;
        n += 1;
    }
    const at = std.mem.indexOfScalar(usize, order[0..n], mon) orelse return mon;
    return order[@intCast(@mod(@as(isize, @intCast(at)) + by, @as(isize, @intCast(n))))];
}

/// Moves the focused window to the desktop, and stays here.
fn sendTo(desk: Desk) void {
    const w = focused orelse return;
    const from = w.desk.?;
    if (from == desk) return;
    if (!w.tiles) {
        const a = mons[from / desks].area;
        const b = mons[desk / desks].area;
        w.saved.x += b.x - a.x;
        w.saved.y += b.y - a.y;
        if (shown(desk)) w.mode = .parked; // for arrange to place it there
    }
    plug(w, desk);
    w.home = desk;
    arrangeDirty();
    refocus();
}

/// Goes to the window of the application that had focus last, on whatever desktop.
pub fn visit(a: *App) bool {
    var best: ?*Win = null;
    var it = wins;
    while (it) |w| : (it = w.next) {
        if (w.app != a or !w.on or w.desk == null or (w.tiles and w.leaf == null)) continue;
        if (best == null or w.stamp > best.?.stamp) best = w;
    }
    const w = best orelse return false;
    if (!mons[w.desk.? / desks].on) return false;
    show(w.desk.?);
    focus(w);
    return true;
}

fn reachable(w: *Win) bool {
    const desk = w.desk orelse return false;
    return w.on and mons[desk / desks].on and !(w.tiles and w.leaf == null);
}
/// The windows of all desktops, the one that had focus last first.
pub fn recent(out: []*Win) usize {
    var n: usize = 0;
    var it = wins;
    while (it) |w| : (it = w.next) {
        if (!reachable(w)) continue;
        var i = n;
        while (i > 0 and w.stamp > out[i - 1].stamp) i -= 1;
        if (i == out.len) continue;
        if (n < out.len) n += 1;
        var k = n - 1;
        while (k > i) : (k -= 1) out[k] = out[k - 1];
        out[i] = w;
    }
    return n;
}
/// Goes to a window of that list, if it is still there.
pub fn pick(id: u32) void {
    const w = winOf(id) orelse return;
    if (w == focused or !reachable(w)) return;
    show(w.desk.?);
    focus(w);
}

/// move: take the focused window along instead of changing what has focus.
pub fn run(cmd: Command, move: bool) void {
    if (cmd == .zoom) {
        const w = focused orelse return;
        if (w.leaf == null) return;
        const desk = w.desk.?;
        zoom[desk] = if (zoom[desk] == w) null else w;
        return arrange(desk);
    }
    const m = if (cmd == .monitor_step) monitorStep(cmd.monitor_step) else mon;
    const n = switch (cmd) {
        .desk => |n| n,
        .desk_step => |by| @as(usize, @intCast(@mod(@as(isize, @intCast(mons[m].desk)) + by, desks))),
        .monitor_step => mons[m].desk,
        else => {
            const from = blk: {
                if (focused) |w| if (w.leaf != null) break :blk w;
                // From a floating window to the tiles.
                if (!move) if (top(deskNow(), true)) |w| focus(w);
                return;
            };
            const to = neighbour(from, cmd) orelse return;
            if (!move) return focus(to);
            std.mem.swap(?*Node, &from.leaf, &to.leaf);
            from.leaf.?.win = from;
            to.leaf.?.win = to;
            return arrange(from.desk.?);
        },
    };
    const desk = m * desks + n;
    if (move) return sendTo(desk);
    if (desk == deskNow() and focused != null) return;
    show(desk);
    refocus();
}
