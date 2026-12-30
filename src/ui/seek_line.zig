// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const cairo = @import("cairo1");
const gdk = @import("gdk4");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const overlay_style = @import("overlay_style.zig");
const waterline = @import("../controller/waterline.zig");

/// Height of the control strip below the line.
pub const strip_height: c_int = 62;
/// Room above the line for the wave and the handle.
pub const headroom: c_int = 12;
/// Distance past the position at which the wave is flat to within 0.01 px.
const tail: f64 = 160;

pub const Colors = struct {
    surface: gdk.RGBA,
    container: gdk.RGBA,
    text: gdk.RGBA,
    primary: gdk.RGBA,

    pub fn fromPalette(palette: pearl.theme.Palette) Colors {
        return .{
            .surface = parse(palette.surface, pearl.theme.dark.surface),
            .container = parse(palette.container, pearl.theme.dark.container),
            .text = parse(palette.text, pearl.theme.dark.text),
            .primary = parse(palette.primary, pearl.theme.dark.primary),
        };
    }

    fn parse(value: []const u8, fallback: []const u8) gdk.RGBA {
        var buffer: [64]u8 = undefined;
        for ([_][]const u8{ value, fallback }) |text| {
            const spec = std.mem.printSentinel(&buffer, "{s}", .{text}, 0) catch continue;
            var color: gdk.RGBA = undefined;
            if (color.parse(spec.ptr) != 0) return color;
        }
        return .{ .f_red = 0, .f_green = 0, .f_blue = 0, .f_alpha = 1 };
    }

    /// The text color faded into the strip.
    pub fn muted(self: Colors, amount: f32) gdk.RGBA {
        return mix(self.container, self.text, amount);
    }
};

pub fn setSource(cr: *cairo.Context, color: gdk.RGBA, alpha: f64) void {
    cr.setSourceRgba(color.f_red, color.f_green, color.f_blue, alpha);
}

/// Seconds since the previous frame, capped so a stall does not jump.
pub fn frameSeconds(clock: *gdk.FrameClock, last_us: *?i64) f64 {
    const now = clock.getFrameTime();
    defer last_us.* = now;
    const last = last_us.* orelse return 0;
    return @min(0.05, @as(f64, @floatFromInt(@max(0, now - last))) / 1_000_000);
}

fn mix(from: gdk.RGBA, to: gdk.RGBA, amount: f32) gdk.RGBA {
    return .{
        .f_red = from.f_red + (to.f_red - from.f_red) * amount,
        .f_green = from.f_green + (to.f_green - from.f_green) * amount,
        .f_blue = from.f_blue + (to.f_blue - from.f_blue) * amount,
        .f_alpha = 1,
    };
}

/// Fills the path with the strip's background, in one color because the wave
/// redraws it on every frame. The top bar and the playlist do the same in CSS.
pub fn fillStrip(cr: *cairo.Context, colors: Colors, opacity: f64) void {
    const amount: f32 = @floatCast(overlay_style.shade(opacity));
    setSource(cr, mix(colors.container, colors.surface, amount), overlay_style.coverage(opacity));
    cr.fill();
}

/// Draws the control strip with the seek position as its top edge.
pub const SeekLine = struct {
    area: ?*gtk.DrawingArea = null,
    colors: ?Colors = null,
    /// Of the strip behind the controls; the line stays solid.
    opacity: f64 = 1,
    wave: waterline.Wave = .{},
    position: ?f64 = null,
    hover: ?f64 = null,
    dragging: bool = false,
    submerged: bool = false,
    wave_enabled: bool = false,
    playing: bool = false,
    shown: bool = true,
    tick_id: c_uint = 0,
    last_frame_us: ?i64 = null,

    pub fn init(self: *SeekLine) *gtk.DrawingArea {
        self.* = .{};
        const area = gtk.DrawingArea.new();
        area.setContentHeight(headroom + strip_height);
        area.as(gtk.Widget).setHexpand(1);
        area.setDrawFunc(draw, self, null);
        self.area = area;
        return area;
    }

    pub fn shutdown(self: *SeekLine) void {
        const area = self.area orelse return;
        self.stopTick();
        area.setDrawFunc(null, null, null);
        self.area = null;
    }

    pub fn setColors(self: *SeekLine, colors: Colors) void {
        if (std.meta.eql(self.colors, @as(?Colors, colors))) return;
        self.colors = colors;
        self.redraw();
    }

    pub fn setOpacity(self: *SeekLine, opacity: f64) void {
        if (self.opacity == opacity) return;
        self.opacity = opacity;
        self.redraw();
    }

    pub fn setPosition(self: *SeekLine, position: ?f64, hover: ?f64, dragging: bool) void {
        if (self.position == position and self.hover == hover and self.dragging == dragging) return;
        self.position = position;
        self.hover = hover;
        self.dragging = dragging;
        self.redraw();
        self.syncTick();
    }

    pub fn setSubmerged(self: *SeekLine, submerged: bool) void {
        if (self.submerged == submerged) return;
        self.submerged = submerged;
        self.redraw();
        self.syncTick();
    }

    pub fn setWaveEnabled(self: *SeekLine, enabled: bool) void {
        self.wave_enabled = enabled;
        self.syncTick();
    }

    pub fn setPlaying(self: *SeekLine, playing: bool) void {
        self.playing = playing;
        self.syncTick();
    }

    pub fn setShown(self: *SeekLine, shown: bool) void {
        self.shown = shown;
        self.syncTick();
    }

    fn target(self: *const SeekLine) f64 {
        const waving = self.wave_enabled and self.playing and self.position != null and !self.dragging and !self.submerged;
        return if (waving) 1 else 0;
    }

    /// Frames run only while the wave is visible.
    fn syncTick(self: *SeekLine) void {
        const area = self.area orelse return;
        if (!self.shown or (self.target() == 0 and self.wave.amount == 0)) {
            self.stopTick();
        } else if (self.tick_id == 0) {
            self.tick_id = area.as(gtk.Widget).addTickCallback(onTick, self, null);
        }
    }

    fn stopTick(self: *SeekLine) void {
        self.last_frame_us = null;
        if (self.tick_id == 0) return;
        if (self.area) |area| area.as(gtk.Widget).removeTickCallback(self.tick_id);
        self.tick_id = 0;
    }

    fn onTick(_: *gtk.Widget, clock: *gdk.FrameClock, data: ?*anyopaque) callconv(.c) c_int {
        const self: *SeekLine = @ptrCast(@alignCast(data orelse return 0));
        const goal = self.target();
        self.wave.step(goal, frameSeconds(clock, &self.last_frame_us));
        self.redraw();
        if (goal != 0 or self.wave.amount != 0) return 1;
        self.tick_id = 0;
        self.last_frame_us = null;
        return 0;
    }

    fn redraw(self: *SeekLine) void {
        if (self.area) |area| area.as(gtk.Widget).queueDraw();
    }

    fn trace(self: *const SeekLine, cr: *cairo.Context, from: f64, to: f64, head: f64) void {
        const line: f64 = headroom;
        if (self.wave.amount != 0) {
            const end = @max(from, @min(to, head + tail));
            var x = from;
            while (x < end) : (x += 2) cr.lineTo(x, line + self.wave.offset(x, head));
            cr.lineTo(end, line + self.wave.offset(end, head));
        } else {
            cr.lineTo(from, line);
        }
        cr.lineTo(to, line + self.wave.offset(to, head));
    }

    /// Top or bottom edge at `x` of a line `thickness` wide, taller on slopes.
    fn edge(self: *const SeekLine, x: f64, head: f64, thickness: f64, side: f64) f64 {
        const slope = self.wave.offset(x + 0.5, head) - self.wave.offset(x - 0.5, head);
        return headroom + self.wave.offset(x, head) + side * thickness / 2 * @sqrt(1 + slope * slope);
    }

    /// Fills the line as a band. Stroking the same curve costs cairo far more.
    fn fillLine(self: *const SeekLine, cr: *cairo.Context, from: f64, to: f64, head: f64, thickness: f64) void {
        const step = 3;
        const end = if (self.wave.amount == 0) from else @max(from, @min(to, head + tail));
        var x = from;
        while (x < end) : (x += step) cr.lineTo(x, self.edge(x, head, thickness, -1));
        cr.lineTo(end, self.edge(end, head, thickness, -1));
        cr.lineTo(to, self.edge(to, head, thickness, -1));
        cr.lineTo(to, self.edge(to, head, thickness, 1));
        x = end;
        while (x > from) : (x -= step) cr.lineTo(x, self.edge(x, head, thickness, 1));
        cr.lineTo(from, self.edge(from, head, thickness, 1));
        cr.closePath();
        cr.fill();
    }

    fn draw(_: *gtk.DrawingArea, cr: *cairo.Context, width: c_int, height: c_int, data: ?*anyopaque) callconv(.c) void {
        const self: *const SeekLine = @ptrCast(@alignCast(data orelse return));
        // The welcome screen draws the strip while it covers the video.
        if (self.submerged) return;
        const colors = self.colors orelse return;
        const w: f64 = @floatFromInt(width);
        const h: f64 = @floatFromInt(height);
        const head = (self.position orelse 0) * w;

        cr.moveTo(0, h);
        self.trace(cr, 0, w, head);
        cr.lineTo(w, h);
        cr.closePath();
        fillStrip(cr, colors, self.opacity);

        const active = self.position != null and (self.hover != null or self.dragging);
        const thickness: f64 = if (active) 5 else 3;
        const radius: f64 = if (active) 9 else 7;
        setSource(cr, colors.muted(@floatCast(overlay_style.trackAmount(0.3, self.opacity))), 1);
        self.fillLine(cr, head, w, head, thickness);
        if (self.position == null) return;

        if (self.hover) |hover| {
            if (hover * w > head) {
                setSource(cr, colors.muted(@floatCast(overlay_style.trackAmount(0.62, self.opacity))), 1);
                self.fillLine(cr, head, hover * w, head, thickness);
            }
        }
        setSource(cr, colors.primary, 1);
        self.fillLine(cr, 0, head, head, thickness);
        cr.arc(head, headroom + self.wave.offset(head, head), radius, 0, std.math.tau);
        cr.fill();
    }
};

test "colors fall back when a palette value cannot be parsed" {
    var palette = pearl.theme.light;
    palette.primary = "var(--missing)";
    const colors = Colors.fromPalette(palette);
    const dark = Colors.fromPalette(pearl.theme.dark);
    try std.testing.expectEqual(dark.primary.f_red, colors.primary.f_red);
    try std.testing.expect(colors.surface.f_red != dark.surface.f_red);
}

test "seek line declarations compile" {
    std.testing.refAllDecls(@This());
}
