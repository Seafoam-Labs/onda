// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const cairo = @import("cairo1");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const seek_line = @import("seek_line.zig");

const sample_height: c_int = 200;
const position: f64 = 0.35;

/// A cut-out of the player over a drawn picture, at the chosen opacity.
pub const OpacitySample = struct {
    picture: ?*gtk.DrawingArea = null,
    line: seek_line.SeekLine = .{},

    pub fn init(self: *OpacitySample) *gtk.Widget {
        self.* = .{};
        const picture = gtk.DrawingArea.new();
        picture.setContentHeight(sample_height);
        picture.setDrawFunc(drawPicture, null, null);
        self.picture = picture;

        const root = gtk.Overlay.new();
        const widget = root.as(gtk.Widget);
        widget.addCssClass("onda-opacity-sample");
        widget.setHexpand(1);
        widget.setOverflow(.hidden);
        widget.setCanTarget(0);
        widget.setCanFocus(0);
        widget.as(gtk.Accessible).updateState(.hidden, @as(c_int, 1), @as(c_int, -1));
        root.setChild(picture.as(gtk.Widget));

        root.addOverlay(buildTopBar());
        root.addOverlay(self.buildStrip());
        return widget;
    }

    fn buildTopBar() *gtk.Widget {
        const bar = pearl.widgets.row(4);
        const widget = bar.as(gtk.Widget);
        widget.addCssClass("onda-top-bar");
        widget.addCssClass("onda-top-bar-overlay");
        widget.setValign(.start);
        const title = pearl.widgets.label(i18n.tr("Your video").ptr, "onda-top-bar-title");
        title.as(gtk.Widget).setHexpand(1);
        bar.append(title.as(gtk.Widget));
        appendButtons(bar, &.{ "pearl-document-open-symbolic", "pearl-media-playlist-symbolic", "pearl-emblem-system-symbolic" });
        return widget;
    }

    fn buildStrip(self: *OpacitySample) *gtk.Widget {
        const strip = gtk.Overlay.new();
        const widget = strip.as(gtk.Widget);
        widget.addCssClass("pearl-media-card");
        widget.setValign(.end);
        strip.setChild(self.line.init().as(gtk.Widget));
        self.line.setPosition(position, null, false);

        const row = pearl.widgets.row(4);
        row.as(gtk.Widget).addCssClass("onda-control-row");
        row.as(gtk.Widget).setValign(.end);
        row.as(gtk.Widget).setSizeRequest(-1, seek_line.strip_height);
        appendButtons(row, &.{ "pearl-media-skip-backward-symbolic", "pearl-media-playback-start-symbolic", "pearl-media-skip-forward-symbolic" });
        const time = pearl.widgets.label("0:42 / 2:00", "onda-time");
        time.as(gtk.Widget).setHexpand(1);
        row.append(time.as(gtk.Widget));
        appendButtons(row, &.{ "pearl-audio-volume-high-symbolic", "pearl-media-subtitles-symbolic", "pearl-view-fullscreen-symbolic" });
        if (row.as(gtk.Widget).getFirstChild()) |first| {
            if (first.getNextSibling()) |play| play.addCssClass("pearl-media-primary");
        }
        strip.addOverlay(row.as(gtk.Widget));
        return widget;
    }

    fn appendButtons(row: *gtk.Box, comptime icons: []const [:0]const u8) void {
        inline for (icons) |icon| {
            const button = gtk.Button.new();
            button.setChild(pearl.widgets.icon(icon.ptr).as(gtk.Widget));
            button.as(gtk.Widget).addCssClass("pearl-icon");
            button.as(gtk.Widget).setValign(.center);
            row.append(button.as(gtk.Widget));
        }
    }

    pub fn shutdown(self: *OpacitySample) void {
        self.line.shutdown();
        const picture = self.picture orelse return;
        picture.setDrawFunc(null, null, null);
        self.picture = null;
    }

    pub fn setColors(self: *OpacitySample, colors: seek_line.Colors) void {
        self.line.setColors(colors);
    }

    /// The top bar follows the sample's `--onda-opacity`.
    pub fn setOpacity(self: *OpacitySample, opacity: f64) void {
        self.line.setOpacity(opacity);
    }

    /// A bay at sunset. The sun's reflection runs behind the controls, so it shows
    /// how much gets through.
    fn drawPicture(_: *gtk.DrawingArea, cr: *cairo.Context, width: c_int, height: c_int, _: ?*anyopaque) callconv(.c) void {
        const w: f64 = @floatFromInt(width);
        const h: f64 = @floatFromInt(height);
        const horizon = @round(h * 0.6);
        const sun = @round(w * 0.7);

        fillGradient(cr, 0, horizon, w, &.{ .{ 0.12, 0.17, 0.37 }, .{ 0.49, 0.29, 0.53 }, .{ 0.96, 0.60, 0.41 } });
        cr.setSourceRgb(1.0, 0.91, 0.70);
        cr.arc(sun, horizon - 6, 34, 0, std.math.tau);
        cr.fill();

        cr.setSourceRgb(0.36, 0.25, 0.44);
        cr.moveTo(0, horizon);
        cr.lineTo(0, horizon - 58);
        cr.curveTo(w * 0.12, horizon - 92, w * 0.22, horizon - 40, w * 0.33, horizon - 30);
        cr.curveTo(w * 0.42, horizon - 22, w * 0.46, horizon - 4, w * 0.52, horizon);
        cr.closePath();
        cr.fill();

        fillGradient(cr, horizon, h, w, &.{ .{ 0.72, 0.41, 0.46 }, .{ 0.30, 0.24, 0.45 }, .{ 0.13, 0.16, 0.34 } });
        cr.setSourceRgb(1.0, 0.82, 0.60);
        var row: f64 = 0;
        while (horizon + 6 + row * 9 < h) : (row += 1) {
            const half = 40 - row * 2 + @mod(row, 2) * 10;
            cr.rectangle(sun - half, horizon + 6 + row * 9, half * 2, 2);
        }
        cr.fill();
    }

    fn fillGradient(cr: *cairo.Context, top: f64, bottom: f64, width: f64, comptime stops: []const [3]f64) void {
        const gradient = cairo.Pattern.linearCreate(0, top, 0, bottom);
        defer gradient.destroy();
        inline for (stops, 0..) |stop, index| {
            gradient.gradientAddColorStopRgb(@as(f64, index) / (stops.len - 1), stop[0], stop[1], stop[2]);
        }
        cr.setSource(gradient);
        cr.rectangle(0, top, width, bottom - top);
        cr.fill();
    }
};

test "opacity sample declarations compile" {
    std.testing.refAllDecls(@This());
}
