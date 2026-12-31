//! A macOS for tests: os.zig's functions over windows that exist only here. A seed drives
//! users, applications and the order in which queues and notifications run. After every
//! quiet moment each window has to be where wm.zig thinks it is.
//!   zig test -lc fake.zig
const std = @import("std");
const wm = @import("wm.zig");
const gpa = std.testing.allocator;

const Obj = struct { kind: enum { app, win, list, observer }, refs: i32 = 1 };
pub const Ref = *Obj;
pub const Queue = u32;
pub const Psn = i32;
pub const Work = *const fn (?*anyopaque) callconv(.c) void;

const FApp = struct {
    obj: Obj = .{ .kind = .app },
    observer: Obj = .{ .kind = .observer },
    pid: i32,
    alive: bool = true,
    hidden: bool = false,
    hung_until: u64 = 0,
    ready_at: u64 = 0,
    focus: u32 = 0,
};
const FWin = struct {
    obj: Obj = .{ .kind = .win },
    id: u32,
    app: *FApp,
    frame: wm.Rect,
    before: wm.Rect = .{},
    min: wm.Size = .{},
    cell: f64 = 1, // terminals take only multiples of a character
    alive: bool = true,
    minimized: bool = false,
    full: bool = false,
    listed: bool = true,
    floats: bool = false,
    ready_at: u64 = 0,
    group: u32 = 0, // native tabs
};
const List = struct { obj: Obj = .{ .kind = .list }, n: usize = 0, items: [64]Ref = undefined };
const Task = struct { due: u64, queue: Queue, ctx: ?*anyopaque, work: Work };

var arena: std.heap.ArenaAllocator = undefined;
var apps: std.ArrayList(*FApp) = .empty;
var wins: std.ArrayList(*FWin) = .empty;
var tasks: std.ArrayList(Task) = .empty;
var clock: u64 = 10_000;
var queues: Queue = 0;
var ids: u32 = 1000;
var front: i32 = 0;
var none = false; // the Finder is in front without its windows
var screens: [3]wm.Display = undefined;
var screens_n: usize = 1;
var front_due: u64 = 0;
var moved_at: u64 = 0;
var is_locked = false;
var sent: u64 = 0;
var trace = false; // TRACE=1 SEED=n SEEDS=1
var prng: std.Random.DefaultPrng = undefined;

fn rnd(n: u64) u64 {
    return prng.random().uintLessThan(u64, n);
}
fn chance(percent: u64) bool {
    return rnd(100) < percent;
}
fn appBy(pid: i32) ?*FApp {
    for (apps.items) |a| if (a.pid == pid) return a;
    return null;
}
fn winBy(id: u32) ?*FWin {
    for (wins.items) |w| if (w.id == id) return w;
    return null;
}
fn appFrom(r: Ref) *FApp {
    return @alignCast(@fieldParentPtr("obj", r));
}
fn winFrom(r: Ref) *FWin {
    return @alignCast(@fieldParentPtr("obj", r));
}
fn hung(a: *FApp) bool {
    return clock < a.hung_until or clock < a.ready_at;
}

// ---- What os.zig offers ----

pub fn queueCreate() Queue {
    queues += 1;
    return queues;
}
pub fn queueRelease(_: Queue) void {}
pub fn async(q: ?Queue, ctx: ?*anyopaque, work: Work) void {
    tasks.append(gpa, .{ .due = clock, .queue = q orelse 0, .ctx = ctx, .work = work }) catch unreachable;
}
pub fn after(ms: u64, ctx: ?*anyopaque, work: Work) void {
    tasks.append(gpa, .{ .due = clock + ms, .queue = 0, .ctx = ctx, .work = work }) catch unreachable;
}
pub fn lock() void {}
pub fn unlock() void {}
pub fn now() u64 {
    return clock;
}
pub fn retain(r: Ref) Ref {
    r.refs += 1;
    return r;
}
pub fn release(r: Ref) void {
    r.refs -= 1;
    std.debug.assert(r.refs >= 0);
    if (r.kind == .list) gpa.destroy(@as(*List, @alignCast(@fieldParentPtr("obj", r))));
}
pub fn application(pid: i32) Ref {
    return retain(&appBy(pid).?.obj);
}
pub fn windows(app: Ref) ?Ref {
    const a = appFrom(app);
    if (hung(a) or !a.alive) return null;
    const l = gpa.create(List) catch unreachable;
    l.* = .{};
    if (!is_locked) for (wins.items) |w| if (w.app == a and w.alive and w.listed) {
        l.items[l.n] = &w.obj;
        l.n += 1;
    };
    return &l.obj;
}
pub fn count(l: Ref) usize {
    return @as(*List, @alignCast(@fieldParentPtr("obj", l))).n;
}
pub fn item(l: Ref, i: usize) Ref {
    return @as(*List, @alignCast(@fieldParentPtr("obj", l))).items[i];
}
pub fn windowId(el: Ref) u32 {
    return winFrom(el).id;
}
pub fn isHidden(app: Ref) bool {
    return appFrom(app).hidden;
}
pub fn focusedWindow(app: Ref) u32 {
    return appFrom(app).focus;
}
pub fn resizable(el: Ref) bool {
    return !winFrom(el).floats;
}
pub fn elsewhere(_: u32) bool {
    return false;
}
pub fn raise(_: Ref) void {}
pub fn look(el: Ref, info: *wm.Info) wm.Answer {
    const w = winFrom(el);
    clock += rnd(2);
    if (!w.alive or !w.app.alive or is_locked) return .gone;
    if (hung(w.app)) return .failed;
    info.* = .{
        .frame = w.frame,
        .minimized = w.minimized,
        .full = w.full,
        .kind = if (clock < w.ready_at) .unfinished else .tile,
    };
    return .ok;
}
fn answers(w: *FWin) bool {
    clock += rnd(2);
    sent += 1;
    return w.alive and w.app.alive and !is_locked and !hung(w.app);
}
pub fn setPosition(el: Ref, p: wm.Point) bool {
    const w = winFrom(el);
    if (!answers(w)) return false;
    if (w.full) return true;
    // The title bar has to stay in reach, on the display that the window begins on or reaches.
    var on: ?wm.Rect = null;
    for (screens[0..screens_n]) |d| {
        const corner = d.full.overlaps(.{ .x = p.x, .y = p.y, .w = 1, .h = 1 });
        if (corner or (on == null and d.full.overlaps(.{ .x = p.x, .y = p.y, .w = w.frame.w, .h = w.frame.h }))) on = d.full;
    }
    const y = if (on) |d| @min(p.y, d.y + d.h - 32) else p.y;
    if (p.x != w.frame.x or y != w.frame.y) notify(w.app, false);
    w.frame.x = p.x;
    w.frame.y = y;
    return true;
}
fn fit(w: *FWin, s: wm.Size) wm.Size {
    return .{ .w = @max(w.min.w, @floor(s.w / w.cell) * w.cell), .h = @max(w.min.h, @floor(s.h / w.cell) * w.cell) };
}
pub fn setSize(el: Ref, s: wm.Size) bool {
    const w = winFrom(el);
    if (!answers(w)) return false;
    if (w.full) return true;
    const z = fit(w, s);
    if (z.w != w.frame.w or z.h != w.frame.h) notify(w.app, false);
    w.frame.w = z.w;
    w.frame.h = z.h;
    return true;
}
pub fn observe(pid: i32, _: Ref) ?Ref {
    const a = appBy(pid).?;
    return if (hung(a) or !a.alive) null else retain(&a.observer);
}
pub fn watch(_: Ref, _: i32, _: Ref) void {}
pub fn alive(pid: i32) bool {
    return (appBy(pid) orelse return false).alive;
}
pub fn frontPid() i32 {
    return front;
}
pub fn regular(pid: i32) ?Psn {
    return if (alive(pid)) pid else null;
}
pub fn activate(psn: *const Psn, id: u32) void {
    const a = appBy(psn.*).?;
    const w = winBy(id).?;
    if (!a.alive) return;
    if (w.alive and !w.minimized) {
        if (!w.listed) for (wins.items) |t| if (t.group == w.group and t.listed and t.alive) { // selects the tab
            t.listed = false;
            w.listed = true;
            w.frame = t.frame;
        };
        a.focus = id;
        notify(a, false);
    }
    toFront(a);
}
pub fn activateNone() i32 {
    toFront(apps.items[0]);
    none = true;
    return apps.items[0].pid;
}
pub fn mouseDown() bool {
    return false;
}
pub fn locked() bool {
    return is_locked;
}
pub fn displays(out: *[wm.monitors_max]wm.Display) usize {
    @memcpy(out[0..screens_n], screens[0..screens_n]);
    return screens_n;
}

// ---- The world ----

fn pidPtr(a: *FApp) ?*anyopaque {
    return @ptrFromInt(@as(usize, @intCast(a.pid)));
}
fn pidOf(ctx: ?*anyopaque) i32 {
    return @intCast(@intFromPtr(ctx));
}
fn onChanged(ctx: ?*anyopaque) callconv(.c) void {
    wm.changed(pidOf(ctx), false);
}
fn onCreated(ctx: ?*anyopaque) callconv(.c) void {
    wm.changed(pidOf(ctx), true);
}
fn onFront(ctx: ?*anyopaque) callconv(.c) void {
    wm.fronted(pidOf(ctx));
}
fn onQuit(ctx: ?*anyopaque) callconv(.c) void {
    wm.terminated(pidOf(ctx));
}
fn onScreens(_: ?*anyopaque) callconv(.c) void {
    wm.readMonitors();
}
fn notify(a: *FApp, created: bool) void { // late, sometimes twice
    after(rnd(20), pidPtr(a), if (created) onCreated else onChanged);
    if (chance(20)) after(rnd(60), pidPtr(a), onChanged);
}
fn toFront(a: *FApp) void {
    if (trace) std.debug.print("    {d} front {d} -> {d}\n", .{ clock, front, a.pid });
    if (front == a.pid) return;
    none = false;
    front = a.pid;
    front_due = @max(front_due, clock + rnd(20)); // late, but in order
    after(front_due - clock, pidPtr(a), onFront);
}

/// Runs one task of a random queue, or lets time pass. False when nothing is left.
fn step() bool {
    var first: [64]?usize = @splat(null);
    var ready: [64]usize = undefined;
    var n: usize = 0;
    var next: ?u64 = null;
    for (tasks.items, 0..) |t, i| {
        if (t.due > clock) {
            if (next == null or t.due < next.?) next = t.due;
            continue;
        }
        const f = &first[t.queue % 64];
        if (f.* != null) continue;
        f.* = i;
        ready[n] = i;
        n += 1;
    }
    if (n == 0) {
        clock = next orelse return false;
        return true;
    }
    const t = tasks.orderedRemove(ready[rnd(n)]);
    t.work(t.ctx);
    return true;
}
fn settle() !void {
    var i: usize = 0;
    while (step()) : (i += 1) if (i > 100_000) return error.NeverQuiet;
}
fn pass(ms: u64) void {
    const end = clock + ms;
    while (tasks.items.len > 0 and clock < end) _ = step();
}

fn launch() *FApp {
    const a = arena.allocator().create(FApp) catch unreachable;
    ids += 1;
    a.* = .{ .pid = @intCast(ids), .ready_at = clock + rnd(400) };
    apps.append(gpa, a) catch unreachable;
    return a;
}
fn open(a: *FApp) *FWin {
    const w = arena.allocator().create(FWin) catch unreachable;
    ids += 1;
    const d = screens[rnd(screens_n)].full;
    w.* = .{
        .id = ids,
        .app = a,
        .frame = .{ .x = d.x + 40, .y = d.y + 40, .w = 500, .h = 400 },
        .floats = chance(10),
        .ready_at = clock + if (chance(20)) rnd(600) else 0,
    };
    if (chance(15)) w.min = .{ .w = 600, .h = 300 };
    if (chance(20)) w.cell = 7;
    const z = fit(w, .{ .w = 500, .h = 400 });
    w.frame.w = z.w;
    w.frame.h = z.h;
    wins.append(gpa, w) catch unreachable;
    a.focus = w.id;
    notify(a, true);
    return w;
}
fn pickWin(a: *FApp) u32 { // any window of it that can take focus, on whatever desktop
    var found: u32 = 0;
    var n: u64 = 0;
    for (wins.items) |w| if (w.app == a and w.alive and w.listed and !w.minimized) {
        n += 1;
        if (rnd(n) == 0) found = w.id;
    };
    return found;
}
fn someApp() ?*FApp {
    var found: ?*FApp = null;
    var n: u64 = 0;
    for (apps.items) |a| if (a.alive) {
        n += 1;
        if (rnd(n) == 0) found = a;
    };
    return found;
}
fn someWin() ?*FWin {
    var found: ?*FWin = null;
    var n: u64 = 0;
    for (wins.items) |w| if (w.alive and w.app.alive and w.listed) {
        n += 1;
        if (rnd(n) == 0) found = w;
    };
    return found;
}
fn away(a: *FApp) void { // another application comes to the front
    for (0..10) |_| {
        const b = someApp() orelse return;
        if (b == a or b.hidden) continue;
        b.focus = pickWin(b);
        return toFront(b);
    }
    toFront(apps.items[0]);
}
fn leave(w: *FWin) void { // it can no longer have focus
    if (w.app.focus == w.id) w.app.focus = pickWin(w.app);
    notify(w.app, false);
}
fn close(w: *FWin) void {
    w.alive = false;
    for (wins.items) |t| if (t.alive and w.group != 0 and t.group == w.group) { // the next tab shows
        t.listed = true;
        t.frame = w.frame;
        if (w.app.focus == w.id) w.app.focus = t.id;
        break;
    };
    leave(w);
}
fn quitApp(a: *FApp) void {
    a.alive = false;
    after(rnd(60), pidPtr(a), onQuit);
    if (front == a.pid) away(a);
}
fn plugScreens() void {
    const all = [_]wm.Display{
        .{ .key = 1, .full = .{ .x = 0, .y = 0, .w = 1512, .h = 982 }, .area = .{ .x = 0, .y = 34, .w = 1512, .h = 948 }, .main = true },
        .{ .key = 2, .full = .{ .x = 1512, .y = 0, .w = 2560, .h = 1440 }, .area = .{ .x = 1512, .y = 25, .w = 2560, .h = 1415 }, .main = false },
        .{ .key = 3, .full = .{ .x = -1080, .y = -200, .w = 1080, .h = 1920 }, .area = .{ .x = -1080, .y = -175, .w = 1080, .h = 1895 }, .main = false },
    };
    screens[0] = all[0];
    screens_n = 1;
    for (all[1..]) |d| if (chance(50)) {
        screens[screens_n] = d;
        screens_n += 1;
    };
    for (wins.items) |w| { // macOS brings in what is nowhere now
        for (screens[0..screens_n]) |d| {
            if (d.full.overlaps(w.frame)) break;
        } else if (w.alive) {
            w.frame.x = 60;
            w.frame.y = 60;
            notify(w.app, false);
        }
    }
    after(500, null, onScreens);
}

/// One thing that a user does. True when it must not change any desktop.
fn act() bool {
    const w = someWin();
    const a = someApp() orelse return false;
    const what = rnd(24);
    if (trace) std.debug.print("{d} act {d} win {d} app {d}\n", .{ clock, what, if (w) |x| x.id else 0, a.pid });
    switch (what) {
        0, 1, 2, 3 => if (wins.items.len < 60 and !a.hidden) {
            _ = open(a);
            toFront(a);
        },
        4, 5 => if (w) |x| {
            close(x);
            return true;
        },
        6 => if (w) |x| if (!x.full) {
            x.minimized = true;
            leave(x);
            return true;
        },
        7 => for (wins.items) |x| if (x.minimized and x.listed and x.alive and x.app.alive and !x.app.hidden) {
            x.minimized = false;
            x.app.focus = x.id;
            notify(x.app, false);
            toFront(x.app);
            break;
        },
        8 => if (a != apps.items[0]) {
            a.hidden = true;
            notify(a, false);
            if (front == a.pid) away(a);
            return true;
        },
        9, 10 => { // cmd-tab
            a.hidden = false;
            if (winBy(a.focus)) |x| {
                if (!x.alive or x.minimized) a.focus = pickWin(a);
            } else a.focus = pickWin(a);
            notify(a, false);
            toFront(a);
        },
        11 => if (chance(40) and a != apps.items[0]) {
            quitApp(a);
            return true;
        },
        12 => if (apps.items.len < 14) {
            const b = launch();
            _ = open(b);
            toFront(b);
        },
        13 => if (w) |x| if (clock > moved_at + 300) { // dragged, or moved by its application
            moved_at = clock;
            x.frame.x += 37;
            x.frame.y += 21;
            notify(x.app, false);
        },
        14 => if (w) |x| if (!x.minimized and !x.floats) {
            if (x.full) x.frame = x.before else {
                x.before = x.frame;
                x.frame = screens[0].full;
            }
            x.full = !x.full;
            notify(x.app, false);
        },
        15 => if (chance(30)) plugScreens(),
        16 => a.hung_until = clock + rnd(3000),
        17, 18 => if (w) |x| if (!x.floats and !x.minimized and !x.full and !x.app.hidden and x.ready_at < clock) { // a new tab
            if (x.group == 0) x.group = x.id;
            const t = open(x.app);
            t.* = .{ .id = t.id, .app = x.app, .frame = x.frame, .group = x.group };
            x.listed = false;
            toFront(x.app);
        },
        19 => if (w) |x| for (wins.items) |t| if (x.group != 0 and !x.minimized and t.group == x.group and t != x and t.alive) {
            t.listed = true;
            t.frame = x.frame;
            t.full = x.full;
            t.before = x.before;
            x.listed = false;
            if (x.app.focus == x.id) x.app.focus = t.id;
            notify(x.app, false);
            break;
        },
        else => for (0..1 + rnd(4)) |_| {
            if (chance(8)) {
                var it = wm.apps;
                const pid = someApp().?.pid;
                while (it) |x| : (it = x.next) if (x.pid == pid) {
                    const went = wm.visit(x);
                    if (trace) std.debug.print("{d}   visit {d} {}\n", .{ clock, pid, went });
                };
                pass(rnd(30));
                continue;
            }
            if (chance(8)) { // the switcher
                var list: [5]*wm.Win = undefined;
                const n = wm.recent(&list);
                for (1..@max(n, 1)) |i| if (list[i - 1].stamp < list[i].stamp) @panic("order");
                if (n == 0) continue;
                const id = list[rnd(n)].id;
                pass(rnd(30)); // it can be gone by now
                wm.pick(id);
                if (managed(id)) |x| if (x.on and x.leaf != null and wm.focused != x) @panic("not picked");
                if (trace) std.debug.print("{d}   pick {d}\n", .{ clock, id });
                pass(rnd(30));
                continue;
            }
            const cmd: wm.Command = switch (rnd(9)) {
                0, 1 => .{ .desk = rnd(4) },
                2 => .{ .desk_step = if (chance(50)) 1 else -1 },
                3 => .{ .monitor_step = if (chance(50)) 1 else -1 },
                4 => .left,
                5 => .right,
                6 => .up,
                7 => .zoom,
                else => .down,
            };
            const shifted = chance(35);
            const resize = switch (cmd) {
                .left, .right, .up, .down => chance(25),
                else => false,
            };
            if (resize) wm.resize(cmd, shifted) else wm.run(cmd, shifted);
            if (trace) std.debug.print("{d}   {any} {s} {} -> {d}\n", .{ clock, cmd, if (resize) "resize" else "move", shifted, if (wm.focused) |x| x.id else 0 });
            pass(rnd(30));
        },
    }
    return false;
}

// ---- What has to be true once all is quiet ----

fn managed(id: u32) ?*wm.Win {
    var it = wm.wins;
    while (it) |w| : (it = w.next) if (w.id == id) return w;
    return null;
}
fn eq(a: f64, b: f64) bool {
    return @abs(a - b) < 1;
}
fn area(n: anytype, up: anytype, total: *f64) !void {
    if (n.up != up) return error.TreeParent;
    if (n.win) |w| {
        if (w.leaf != n or n.kids != null) return error.TreeLeaf;
        total.* += w.frame.w * w.frame.h;
        return;
    }
    for (n.kids orelse return error.TreeEmpty) |kid| try area(kid, @as(@TypeOf(n.up), n), total);
}
/// What the menu bar shows: all that changes has to be told.
var told: struct { mon: usize, mons: @TypeOf(wm.mons) } = undefined;
fn onDesk() void {
    told = .{ .mon = wm.mon, .mons = wm.mons };
}
fn check() !void {
    if (told.mon != wm.mon or !std.meta.eql(told.mons, wm.mons)) return error.NotTold;
    for (wins.items) |f| {
        if (!f.alive or !f.app.alive or !f.listed) continue;
        const w = managed(f.id) orelse return error.NotManaged;
        errdefer if (trace) std.debug.print("  real {any}\n  want {any} {any} desk {?d} got {any} asked {any} fixes {d} saved {any}\n", .{ f.*, w.frame, w.mode, w.desk, w.got, w.asked, w.fixes, w.saved });
        const on = !f.minimized and !f.app.hidden;
        if (w.on != on) return error.On;
        if (f.floats) {
            if (w.leaf != null) return error.FloatTiled;
        } else if ((w.leaf != null) != on) return error.Leaf;
        if (!on or f.full) continue;
        if (wm.shown(w.desk.?)) {
            const mid: wm.Rect = .{ .x = f.frame.x + f.frame.w / 2, .y = f.frame.y + f.frame.h / 2, .w = 1, .h = 1 };
            if (f.floats) {
                for (screens[0..screens_n]) |d| {
                    if (d.full.overlaps(mid)) break;
                } else return error.FloatLost;
                continue;
            }
            const z = fit(f, .{ .w = w.frame.w, .h = w.frame.h });
            // A tile lower than 32 points is lifted by macOS.
            if (!eq(f.frame.x, w.frame.x) or f.frame.y > w.frame.y or f.frame.y < w.frame.y - @max(0, 32 - w.frame.h)) return error.TilePlace;
            const exact = eq(f.frame.w, w.frame.w) and eq(f.frame.h, w.frame.h);
            if (!exact and (!eq(f.frame.w, z.w) or !eq(f.frame.h, z.h))) return error.TileSize;
        } else for (screens[0..screens_n]) |d| if (d.full.overlaps(f.frame)) {
            const seen = @min(d.full.x + d.full.w, f.frame.x + f.frame.w) - @max(d.full.x, f.frame.x);
            if (seen > 1.5) return error.HiddenShows;
        };
    }
    var it = wm.wins;
    while (it) |w| : (it = w.next) {
        const f = winBy(w.id) orelse return error.Ghost;
        if (!f.alive or !f.app.alive) return error.Ghost;
        if (w.leaf != null and !f.listed) {
            if (trace) for (wins.items) |t| if (t.group == f.group) std.debug.print("  tab {any}\n", .{t.*});
            return error.TabTiled;
        }
    }
    for (&wm.mons, 0..) |*m, i| for (0..wm.desks) |n| {
        const root = wm.root[i * wm.desks + n] orelse continue;
        if (!m.on) return error.TilesOffscreen;
        var total: f64 = 0;
        try area(root, @as(@TypeOf(root.up), null), &total);
        const zoomed = wm.zoom[i * wm.desks + n];
        if (zoomed) |w| {
            if (w.leaf == null or w.desk != i * wm.desks + n) return error.ZoomLost;
            if (wm.focused) |x| if (x != w and x.leaf != null and x.desk == w.desk) return error.ZoomCovers;
            if (m.desk == n and !std.meta.eql(w.frame, m.area)) return error.ZoomSize;
        } else if (m.desk == n and !eq(total, m.area.w * m.area.h)) return error.Coverage;
    };
    const a = appBy(front).?;
    if (trace) std.debug.print("  quiet: front {d} focus {d} none {} | focused {d} desk {d}\n", .{ front, a.focus, none, if (wm.focused) |w| w.id else 0, wm.deskNow() });
    if (wm.focused) |w| {
        if (!wm.shown(w.desk.?) or w.desk.? / wm.desks != wm.mon) return error.FocusHidden;
        if (a.focus != 0 and (a.pid != w.app.pid or a.focus != w.id)) return error.FocusDiffers;
    } else if (!none and !a.hidden) if (managed(a.focus)) |w| {
        if (w.on and !wm.shown(w.desk.?)) return error.KeysToHidden;
        if (w.on) return error.FocusMissed;
    };
}

fn start(seed: u64) void {
    prng = .init(seed);
    clock = 10_000;
    ids = 1000;
    front_due = 0;
    moved_at = 0;
    wm.mons = @splat(.{});
    wm.mon = 0;
    wm.idle = 0;
    wm.front_now = 0;
    wm.front_before = 0;
    wm.quiet_until = 0;
    wm.lost_at = 0;
    arena = .init(gpa);
    plugScreens();
    wm.onDesk = onDesk;
    wm.readMonitors();
}

fn life(seed: u64, calm: bool) !void {
    start(seed);
    defer arena.deinit();
    for (0..4) |_| {
        const a = launch();
        for (0..rnd(4)) |_| _ = open(a);
        wm.add(a.pid, true);
    }
    front = apps.items[1].pid;
    try settle();
    for (0..60) |_| {
        // Calm: one thing at a time. Otherwise in the middle of what came before.
        if (calm) clock += 1000;
        const before = wm.mons;
        const answering = for (apps.items) |a| {
            if (a.alive and hung(a)) break false;
        } else true;
        const still = act() and answering;
        if (!calm and chance(70)) {
            pass(rnd(100));
            continue;
        }
        if (!calm) for (apps.items) |a| if (a.alive and !a.hidden) toFront(a);
        try settle();
        try check();
        if (calm and still) for (&before, &wm.mons) |b, m| if (b.desk != m.desk) return error.DesktopChanged;
    }
    // The lock screen makes every window read as gone for a while.
    is_locked = true;
    for (apps.items) |a| if (a.alive) notify(a, false);
    pass(2000);
    is_locked = false;
    after(500, null, onScreens);
    try settle();
    try check();
    try finish();
}

fn finish() !void {
    for (apps.items) |a| a.alive = false;
    wm.terminated(0);
    try settle();
    if (wm.apps != null or wm.wins != null or wm.focused != null) return error.LeftOver;
    for (wm.zoom) |w| if (w != null) return error.LeftOver;
    for (apps.items) |a| if (a.obj.refs != 1 or a.observer.refs != 1) return error.Leak;
    for (wins.items) |w| if (w.obj.refs != 1) return error.Leak;
    apps.clearAndFree(gpa);
    wins.clearAndFree(gpa);
    tasks.clearAndFree(gpa);
}

test "resize the focused tile across shared edges" {
    start(0);
    defer arena.deinit();
    const a = launch();
    a.ready_at = 0;
    front = a.pid;
    wm.add(a.pid, false);
    var tiles: [3]*FWin = undefined;
    for (&tiles) |*tile| {
        const w = open(a);
        w.* = .{ .id = w.id, .app = a, .frame = w.frame };
        tile.* = w;
        try settle();
    }
    const left, const upper, const lower = tiles;
    const expect = std.testing.expect;
    try expect(wm.focused.?.id == lower.id);
    const before = lower.frame;
    wm.resize(.right, true); // across the tile is the screen edge
    wm.resize(.down, true);
    try settle();
    try expect(std.meta.eql(before, lower.frame));

    // lll: the edge goes the way of the key, here into the focused tile.
    for (0..3) |_| wm.resize(.right, false);
    try settle();
    try expect(left.frame.w == @floor(screens[0].area.w * 0.65));
    try expect(lower.frame.x == left.frame.w and lower.frame.w < before.w);

    // And back, until the right column is wider than it is tall, but stays a column.
    for (0..6) |_| wm.resize(.left, false);
    try settle();
    try check();
    try expect(wm.focused.?.id == lower.id);
    try expect(left.frame.w == @floor(screens[0].area.w * 0.35));
    try expect(upper.frame.x == left.frame.w and lower.frame.x == left.frame.w);
    try expect(lower.frame.x + lower.frame.w == before.x + before.w);
    try expect(lower.frame.y == before.y and lower.frame.h == before.h);

    wm.resize(.up, false);
    try settle();
    try expect(lower.frame.y < before.y and lower.frame.h > before.h);
    wm.run(.up, false);
    wm.resize(.down, false);
    try settle();
    try expect(lower.frame.y == before.y);
    wm.resize(.up, false);
    try settle();
    const height = upper.frame.h;
    try expect(height < before.h);

    wm.run(.left, false);
    wm.resize(.right, false);
    try settle();
    const width = left.frame.w;
    try expect(width == @floor(screens[0].area.w * 0.40));
    wm.run(.zoom, false);
    wm.resize(.right, false);
    wm.run(.zoom, false);
    wm.run(.{ .desk = 1 }, false);
    wm.run(.{ .desk = 0 }, false);
    try settle();
    try expect(left.frame.w == width and upper.frame.h == height);
    for (0..50) |_| wm.resize(.right, false);
    try settle();
    try expect(left.frame.w == @floor(screens[0].area.w * 0.90));
    try check();
    close(left); // the surviving split keeps its orientation and share
    try settle();
    try expect(upper.frame.h == height and upper.frame.w == screens[0].area.w);
    wm.pick(upper.id);
    wm.resize(.down, false); // back to 50% without rotating the split
    try settle();
    try expect(upper.frame.h == before.h and upper.frame.w == screens[0].area.w);
    try check();

    // A tile between two others has an edge on either side.
    var more: [2]*FWin = undefined;
    for (&more) |*tile| {
        const w = open(a);
        w.* = .{ .id = w.id, .app = a, .frame = w.frame };
        tile.* = w;
        try settle();
    }
    const middle, const last = more;
    wm.run(.left, false);
    try settle();
    try expect(wm.focused.?.id == middle.id);
    const was = middle.frame;
    try expect(was.x == upper.frame.w and last.frame.x == was.x + was.w and last.frame.y == was.y);
    wm.resize(.left, false);
    try settle();
    try expect(middle.frame.x == was.x and last.frame.x < was.x + was.w);
    wm.resize(.right, false);
    try settle();
    try expect(std.meta.eql(was, middle.frame));
    wm.resize(.left, true);
    try settle();
    try expect(middle.frame.x < was.x and middle.frame.x == upper.frame.w);
    try check();
    try finish();
}

extern "c" fn getenv([*:0]const u8) ?[*:0]const u8;
extern "c" fn atoi([*:0]const u8) c_int;
test "random lives" {
    trace = getenv("TRACE") != null;
    const from: u64 = if (getenv("SEED")) |s| @intCast(atoi(s)) else 0;
    const n: u64 = if (getenv("SEEDS")) |s| @intCast(atoi(s)) else 300;
    for (from..from + n) |seed| life(seed, seed % 2 == 0) catch |e| {
        std.debug.print("seed {d} ({s}): {s}\n", .{ seed, if (seed % 2 == 0) "calm" else "busy", @errorName(e) });
        return e;
    };
}

test "adjacent desktops share an edge while dragging, cancel or commit" {
    start(0);
    defer arena.deinit();
    const a = launch();
    a.ready_at = 0;
    front = a.pid;
    wm.add(a.pid, false);
    var pair: [2]*FWin = undefined;
    for (&pair, 0..) |*tile, d| {
        wm.run(.{ .desk = d }, false);
        try settle();
        const w = open(a);
        w.* = .{ .id = w.id, .app = a, .frame = w.frame };
        tile.* = w;
        try settle();
    }
    const left, const right = pair;
    const before = right.frame;
    wm.slide(-0.4);
    try settle();
    try std.testing.expect(wm.deskNow() == 1);
    try std.testing.expect(right.frame.x > before.x);
    try std.testing.expect(left.frame.x + left.frame.w == right.frame.x);
    wm.slide(0);
    try settle();
    try std.testing.expect(std.meta.eql(before, right.frame));
    try check();
    wm.slide(-0.7);
    wm.run(.{ .desk_step = -1 }, false);
    try settle();
    try std.testing.expect(std.meta.eql(before, left.frame));
    try check();
    try finish();
}
