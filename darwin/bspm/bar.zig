//! The number of the desktop, in the menu bar of every monitor. Bright on the monitor in use.
//!
//! A small window over the menu bar, left of where a notch is. Clicks go through it. It is
//! drawn only when the number, the monitor in use or the place changes.
const std = @import("std");
const wm = @import("wm.zig");
const os = @import("os.zig");
const panel = @import("panel.zig");
const Ref = os.Ref;

const width = 22;
const height = 18;
/// Its right edge, as a part of the width of the monitor. A notch begins at 0.439.
const place = 0.43;

extern "c" fn CGContextClearRect(Ref, wm.Rect) void;
extern "c" fn CGContextSetGrayFillColor(Ref, f64, f64) void;
extern "c" fn CGContextFlush(Ref) void;

const Look = struct { at: wm.Rect, desk: usize, used: bool };
const Badge = struct { panel: panel.Panel, look: Look };
var badges: [wm.monitors_max]?Badge = @splat(null);
var style: ?Ref = null;
var waiting = false;

/// Main thread. Several changes at once are drawn once, after the windows were sent.
pub fn changed() void {
    if (waiting) return;
    waiting = true;
    os.async(null, null, update);
}
fn update(_: ?*anyopaque) callconv(.c) void {
    waiting = false;
    for (&badges, &wm.mons, 0..) |*b, *m, i| {
        const bar = m.area.y - m.full.y;
        if (!m.on or bar < height) { // no menu bar, or one that hides
            if (b.*) |old| old.panel.close();
            b.* = null;
            continue;
        }
        const look: Look = .{
            .at = .{
                .x = @floor(m.full.x + m.full.w * place) - width,
                .y = m.full.y + @floor((bar - height) / 2),
                .w = width,
                .h = height,
            },
            .desk = m.desk,
            .used = i == wm.mon,
        };
        const old = b.*;
        if (old) |o| {
            if (std.meta.eql(o.look, look)) continue;
            if (std.meta.eql(o.look.at, look.at)) {
                draw(o.panel.context, look);
                b.*.?.look = look;
                continue;
            }
            o.panel.close();
            b.* = null;
        }
        const p = panel.Panel.open(look.at, 25) orelse continue; // the menu bar is 24
        draw(p.context, look);
        p.show();
        b.* = .{ .panel = p, .look = look };
    }
}
fn draw(c: Ref, look: Look) void {
    const all: wm.Rect = .{ .w = width, .h = height };
    CGContextClearRect(c, all);
    CGContextSetGrayFillColor(c, 1, if (look.used) 1 else 0.6);
    if (style == null) style = panel.font(3, 13);
    const digit = [_]u8{'1' + @as(u8, @intCast(look.desk))};
    if (style) |s| panel.say(c, s, &digit, .{ .x = width / 2, .y = 4.5 }, true);
    CGContextFlush(c);
}
