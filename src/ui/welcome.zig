// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const cairo = @import("cairo1");
const gdk = @import("gdk4");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const waterline = @import("../controller/waterline.zig");
const seek_line = @import("seek_line.zig");

const curl_scale: f64 = 1.9;
const curl_height: f64 = 72 * curl_scale;
const text_gap: f64 = 36;
const bottom_gap: f64 = 16;

pub const Handlers = struct {
    context: *anyopaque,
    open_file: *const fn (context: *anyopaque) void,
    /// The tide has gone out and the seek line can take over.
    settled: *const fn (context: *anyopaque) void,
    /// `hidesVideo` changed while the line moves.
    video_hidden_changed: *const fn (context: *anyopaque) void,
};

/// Shown while nothing plays. The seek line stands at high tide with the app
/// icon's wave on it, and falls to the control strip when a file starts.
pub const Welcome = struct {
    handlers: Handlers = undefined,
    overlay: ?*gtk.Overlay = null,
    area: ?*gtk.DrawingArea = null,
    content: ?*gtk.Widget = null,
    /// GTK measures hidden widgets as empty, so this outlives hiding the content.
    content_height: c_int = 0,
    title: ?*gtk.Label = null,
    colors: ?seek_line.Colors = null,
    /// Of the control strip the tide falls to.
    strip_opacity: f64 = 1,
    shown: bool = false,
    queued: ?bool = null,
    reduced_motion: bool = false,
    /// 1 is the idle level, 0 the control strip.
    level: f64 = 0,
    tick_id: c_uint = 0,
    last_frame_us: ?i64 = null,
    shutting_down: bool = false,

    pub fn init(self: *Welcome, overlay: *gtk.Overlay, handlers: Handlers) void {
        self.* = .{ .handlers = handlers, .overlay = overlay };

        const area = gtk.DrawingArea.new();
        const area_widget = area.as(gtk.Widget);
        area_widget.setCanTarget(0);
        area_widget.setCanFocus(0);
        area_widget.setVisible(0);
        area.setDrawFunc(draw, self, null);
        overlay.addOverlay(area_widget);

        const content = pearl.widgets.column(18);
        const content_widget = content.as(gtk.Widget);
        content_widget.addCssClass("onda-welcome");
        content_widget.setVisible(0);
        const title = pearl.widgets.label("", null);
        title.setXalign(0.5);
        title.setJustify(.center);
        title.as(gtk.Widget).addCssClass("onda-welcome-title");
        content.append(title.as(gtk.Widget));
        const open = pearl.widgets.wrappingButton(i18n.tr("Open files").ptr);
        const open_widget = open.as(gtk.Widget);
        open_widget.addCssClass("pearl-primary");
        open_widget.addCssClass("onda-welcome-open");
        open_widget.setHalign(.center);
        open_widget.setHexpand(0);
        _ = gtk.Button.signals.clicked.connect(open, *Welcome, onOpenClicked, self, .{});
        content.append(open_widget);
        _ = gtk.Overlay.signals.get_child_position.connect(overlay, *Welcome, onChildPosition, self, .{});
        overlay.addOverlay(content_widget);

        self.area = area;
        self.content = content_widget;
        self.title = title;
        self.setQueued(false);
    }

    pub fn shutdown(self: *Welcome) void {
        self.shutting_down = true;
        self.stopTick();
        if (self.area) |area| area.setDrawFunc(null, null, null);
        self.area = null;
        self.content = null;
        self.title = null;
    }

    pub fn setColors(self: *Welcome, colors: seek_line.Colors) void {
        self.colors = colors;
        if (self.area) |area| area.as(gtk.Widget).queueDraw();
    }

    pub fn setStripOpacity(self: *Welcome, opacity: f64) void {
        if (self.strip_opacity == opacity) return;
        self.strip_opacity = opacity;
        if (self.area) |area| area.as(gtk.Widget).queueDraw();
    }

    pub fn setReducedMotion(self: *Welcome, reduced: bool) void {
        self.reduced_motion = reduced;
    }

    /// Whether the playlist holds something Play can start.
    pub fn setQueued(self: *Welcome, queued: bool) void {
        if (self.queued == queued) return;
        self.queued = queued;
        const title = self.title orelse return;
        title.setText(if (queued)
            i18n.tr("Press play, or open another video").ptr
        else
            i18n.tr("Open a video, or drop one here").ptr);
    }

    /// Whether the screen or its falling tide still covers the video.
    pub fn covering(self: *const Welcome) bool {
        return self.shown or self.level > 0;
    }

    /// Whether the welcome screen is more solid than the video behind it.
    pub fn hidesVideo(self: *const Welcome) bool {
        return self.level >= 0.5;
    }

    pub fn setShown(self: *Welcome, shown: bool, animate: bool) void {
        if (self.shutting_down or self.shown == shown) return;
        const area = self.area orelse return;
        self.shown = shown;
        if (shown) area.as(gtk.Widget).setVisible(1);
        if (self.content) |content| {
            // Invisible but measured while the line rises to it.
            content.setOpacity(0);
            content.setCanTarget(0);
            content.setVisible(@intFromBool(shown));
        }
        if (!animate or self.reduced_motion) {
            self.level = self.target();
            self.stopTick();
            self.finish();
        } else if (self.tick_id == 0) {
            self.tick_id = area.as(gtk.Widget).addTickCallback(onTick, self, null);
        }
        area.as(gtk.Widget).queueDraw();
    }

    fn target(self: *const Welcome) f64 {
        return if (self.shown) 1 else 0;
    }

    fn finish(self: *Welcome) void {
        if (self.shown) {
            if (self.content) |content| {
                content.setOpacity(1);
                content.setCanTarget(1);
            }
            return;
        }
        if (self.area) |area| area.as(gtk.Widget).setVisible(0);
        self.handlers.settled(self.handlers.context);
    }

    fn stopTick(self: *Welcome) void {
        self.last_frame_us = null;
        if (self.tick_id == 0) return;
        if (self.area) |area| area.as(gtk.Widget).removeTickCallback(self.tick_id);
        self.tick_id = 0;
    }

    fn onTick(widget: *gtk.Widget, clock: *gdk.FrameClock, data: ?*anyopaque) callconv(.c) c_int {
        const self: *Welcome = @ptrCast(@alignCast(data orelse return 0));
        const hid_video = self.hidesVideo();
        self.level = waterline.ease(self.level, self.target(), seek_line.frameSeconds(clock, &self.last_frame_us), 9);
        widget.queueDraw();
        if (self.hidesVideo() != hid_video) self.handlers.video_hidden_changed(self.handlers.context);
        if (self.level != self.target()) return 1;
        self.tick_id = 0;
        self.last_frame_us = null;
        self.finish();
        return 0;
    }

    fn onOpenClicked(_: *gtk.Button, self: *Welcome) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.open_file(self.handlers.context);
    }

    fn contentSize(self: *const Welcome) struct { width: c_int, height: c_int } {
        const content = self.content orelse return .{ .width = 0, .height = 0 };
        var width: c_int = 0;
        var height: c_int = 0;
        content.measure(.horizontal, -1, null, &width, null, null);
        content.measure(.vertical, width, null, &height, null, null);
        return .{ .width = width, .height = height };
    }

    fn idleLine(self: *Welcome, height: f64) f64 {
        const measured = self.contentSize().height;
        if (measured > 0) self.content_height = measured;
        const content: f64 = @floatFromInt(self.content_height);
        return waterline.idleLine(height, content + text_gap + bottom_gap + seek_line.strip_height);
    }

    fn onChildPosition(overlay: *gtk.Overlay, widget: *gtk.Widget, allocation: *gdk.Rectangle, self: *Welcome) callconv(.c) c_int {
        if (self.shutting_down or widget != self.content) return 0;
        const parent = overlay.as(gtk.Widget);
        const size = self.contentSize();
        const line = self.idleLine(@floatFromInt(parent.getHeight()));
        allocation.f_width = size.width;
        allocation.f_height = size.height;
        allocation.f_x = @divTrunc(parent.getWidth() - size.width, 2);
        allocation.f_y = @intFromFloat(line + text_gap);
        return 1;
    }

    fn draw(_: *gtk.DrawingArea, cr: *cairo.Context, width: c_int, height: c_int, data: ?*anyopaque) callconv(.c) void {
        const self: *Welcome = @ptrCast(@alignCast(data orelse return));
        const colors = self.colors orelse return;
        const w: f64 = @floatFromInt(width);
        const h: f64 = @floatFromInt(height);
        const rest = h - seek_line.strip_height;
        const line = rest + (self.idleLine(h) - rest) * self.level;

        cr.rectangle(0, 0, w, line);
        seek_line.setSource(cr, colors.surface, self.level);
        cr.fill();
        cr.rectangle(0, line, w, h - line);
        seek_line.setSource(cr, colors.container, 1 - (1 - self.strip_opacity) * (1 - self.level));
        cr.fill();

        const curl = line >= curl_height + 24;
        const foot = if (curl) w / 2 - 60 * curl_scale else w / 2;
        cr.setLineWidth(3);
        seek_line.setSource(cr, colors.muted(0.3), 1);
        cr.moveTo(foot, line);
        cr.lineTo(w, line);
        cr.stroke();
        cr.setLineWidth(4);
        seek_line.setSource(cr, colors.primary, self.level);
        cr.moveTo(0, line);
        cr.lineTo(foot, line);
        if (curl) appendCurl(cr, w / 2 - 66 * curl_scale, line - 102 * curl_scale);
        cr.stroke();
    }

    /// The app icon's wave, resources/org.aqueous.Onda.svg, led in from the line.
    fn appendCurl(cr: *cairo.Context, x: f64, y: f64) void {
        const curves = [_][6]f64{
            .{ 20, 102, 28, 99.5, 30, 88 },
            .{ 36, 54, 58, 34, 82, 32 },
            .{ 98, 31, 108, 42, 108, 55 },
            .{ 108, 69, 97, 80, 83, 80 },
            .{ 73, 80, 65, 73, 65, 63 },
            .{ 65, 55, 71, 49, 79, 49 },
        };
        const k = curl_scale;
        for (curves) |c| {
            cr.curveTo(x + c[0] * k, y + c[1] * k, x + c[2] * k, y + c[3] * k, x + c[4] * k, y + c[5] * k);
        }
    }
};

test "welcome declarations compile" {
    std.testing.refAllDecls(@This());
}
