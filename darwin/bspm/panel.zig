//! Windows of our own, straight from the window server, as AppKit would take 10 MB.
//! They never take focus nor clicks, and belong to no native space, so they show on all.
const wm = @import("wm.zig");
const os = @import("os.zig");
const Ref = os.Ref;

extern "c" fn CGSMainConnectionID() i32;
extern "c" fn CGSNewRegionWithRect(*const wm.Rect, *?Ref) i32;
extern "c" fn CGRegionCreateEmptyRegion() Ref;
extern "c" fn SLSNewWindowWithOpaqueShapeAndContext(i32, i32, Ref, Ref, i32, *const u64, f32, f32, i32, *u32, ?*anyopaque) i32;
extern "c" fn SLSReleaseWindow(i32, u32) i32;
extern "c" fn SLSSetWindowAlpha(i32, u32, f32) i32;
extern "c" fn SLSSetWindowResolution(i32, u32, f64) i32;
extern "c" fn SLSSetWindowOpacity(i32, u32, bool) i32;
extern "c" fn SLSSetWindowLevel(i32, u32, i32) i32;
extern "c" fn SLSOrderWindow(i32, u32, i32, u32) i32;
extern "c" fn SLWindowContextCreate(i32, u32, ?Ref) ?Ref;
extern "c" fn CGWindowLevelForKey(i32) i32;
extern "c" fn CGContextSetGrayFillColor(Ref, f64, f64) void;
extern "c" fn CGContextFillRect(Ref, wm.Rect) void;
extern "c" fn CGContextFlush(Ref) void;
extern "c" fn CGContextSetTextPosition(Ref, f64, f64) void;
extern "c" fn CFEqual(Ref, Ref) u8;
extern "c" fn CTFontCreateWithName(Ref, f64, ?Ref) ?Ref;
extern "c" fn CTFontCopyPostScriptName(Ref) Ref;
extern "c" fn CTFontCreateUIFontForLanguage(u32, f64, ?Ref) ?Ref;
extern "c" fn CTLineCreateWithAttributedString(Ref) Ref;
extern "c" fn CTLineGetTypographicBounds(Ref, ?*f64, ?*f64, ?*f64) f64;
extern "c" fn CTLineDraw(Ref, Ref) void;
extern "c" const kCTFontAttributeName: Ref;
extern "c" const kCTForegroundColorFromContextAttributeName: Ref;
extern "c" const kCFBooleanTrue: Ref;
extern "c" const kCFTypeDictionaryKeyCallBacks: anyopaque;
extern "c" const kCFTypeDictionaryValueCallBacks: anyopaque;
extern "c" fn CFDictionaryCreate(?Ref, [*]const Ref, [*]const Ref, isize, *const anyopaque, *const anyopaque) Ref;
extern "c" fn CFStringCreateWithBytes(?Ref, [*]const u8, isize, u32, u8) ?Ref;
extern "c" fn CFAttributedStringCreate(?Ref, Ref, Ref) Ref;

pub const Panel = struct {
    window: u32,
    context: Ref,

    /// Not visible before show.
    pub fn open(r: wm.Rect, level: i32) ?Panel {
        return create(r, level, 2);
    }

    /// Below the wallpaper, so it can take over if WallpaperAgent starts again.
    pub fn blackDesktop(r: wm.Rect) ?Panel {
        const desktop = CGWindowLevelForKey(2); // kCGDesktopWindowLevelKey
        const p = create(r, desktop - 1, 1) orelse return null; // no need for Retina at a solid color
        CGContextSetGrayFillColor(p.context, 0, 1);
        CGContextFillRect(p.context, .{ .w = r.w, .h = r.h });
        CGContextFlush(p.context);
        p.show();
        return p;
    }

    fn create(r: wm.Rect, level: i32, scale: f64) ?Panel {
        const cid = CGSMainConnectionID();
        var region: ?Ref = null;
        if (CGSNewRegionWithRect(&.{ .w = r.w, .h = r.h }, &region) != 0) return null;
        defer os.CFRelease(region.?);
        // Not SLSNewWindow: its windows stay invisible once os.displays has asked HIToolbox for
        // the usable area.
        const solid = CGRegionCreateEmptyRegion();
        defer os.CFRelease(solid);
        const tags: u64 = 1 << 1 | 1 << 9;
        var window: u32 = 0;
        if (SLSNewWindowWithOpaqueShapeAndContext(cid, 2, region.?, solid, 13 | 1 << 18, &tags, @floatCast(r.x), @floatCast(r.y), 64, &window, null) != 0) return null;
        _ = SLSSetWindowAlpha(cid, window, 1);
        _ = SLSSetWindowResolution(cid, window, scale);
        _ = SLSSetWindowOpacity(cid, window, false);
        if (SLSSetWindowLevel(cid, window, level) != 0) {
            _ = SLSReleaseWindow(cid, window);
            return null;
        }
        const context = SLWindowContextCreate(cid, window, null) orelse {
            _ = SLSReleaseWindow(cid, window);
            return null;
        };
        return .{ .window = window, .context = context };
    }
    pub fn show(p: Panel) void {
        _ = SLSOrderWindow(CGSMainConnectionID(), p.window, 1, 0);
    }
    pub fn close(p: Panel) void {
        os.CFRelease(p.context);
        _ = SLSReleaseWindow(CGSMainConnectionID(), p.window);
    }
};

pub fn listFont(size: f64) ?Ref {
    const name = os.str("IosevkaTermSlabNF");
    if (CTFontCreateWithName(name, size, null)) |f| {
        defer os.CFRelease(f);
        // Core Text can silently substitute another face for a missing font.
        const actual = CTFontCopyPostScriptName(f);
        defer os.CFRelease(actual);
        if (CFEqual(name, actual) != 0) return attributes(f);
    }
    return font(2, size);
}

/// The system font, in the fill color of the context. kind: 2 is regular, 3 bold.
pub fn font(kind: u32, size: f64) ?Ref {
    const f = CTFontCreateUIFontForLanguage(kind, size, null) orelse return null;
    defer os.CFRelease(f);
    return attributes(f);
}

fn attributes(f: Ref) Ref {
    const k = [_]Ref{ kCTFontAttributeName, kCTForegroundColorFromContextAttributeName };
    const v = [_]Ref{ f, kCFBooleanTrue };
    return CFDictionaryCreate(null, &k, &v, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
}

/// at.x is where the words begin, or their middle.
pub fn say(c: Ref, style: Ref, words: []const u8, at: wm.Point, middle: bool) void {
    const s = CFStringCreateWithBytes(null, words.ptr, @intCast(words.len), 0x08000100, 0) orelse return; // UTF-8
    defer os.CFRelease(s);
    const a = CFAttributedStringCreate(null, s, style);
    defer os.CFRelease(a);
    const l = CTLineCreateWithAttributedString(a);
    defer os.CFRelease(l);
    const x = if (middle) at.x - CTLineGetTypographicBounds(l, null, null, null) / 2 else at.x;
    CGContextSetTextPosition(c, x, at.y);
    CTLineDraw(l, c);
}
