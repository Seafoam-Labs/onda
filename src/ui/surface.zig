// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const gdkwayland = @import("gdkwayland4");
const gdkx11 = @import("gdkx114");
const glib = @import("glib2");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const mpv = @import("mpv");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const player = @import("../player/player.zig");

extern var epoxy_eglGetProcAddress: *const fn (name: [*:0]const u8) callconv(.c) ?*anyopaque;
extern var epoxy_glGetIntegerv: *const fn (pname: c_uint, data: [*c]c_int) callconv(.c) void;
extern var epoxy_glClear: *const fn (mask: c_uint) callconv(.c) void;
extern var epoxy_glClearColor: *const fn (red: f32, green: f32, blue: f32, alpha: f32) callconv(.c) void;

const GL_FRAMEBUFFER_BINDING: c_uint = 0x8CA6;
const GL_COLOR_BUFFER_BIT: c_uint = 0x4000;
const GL_RGBA8: c_int = 0x8058;

pub const ContextHandler = struct {
    context: ?*anyopaque = null,
    callback: *const fn (context: ?*anyopaque, ready: bool, detail: []const u8) void,
};

pub const FrameHandler = struct {
    context: ?*anyopaque = null,
    callback: *const fn (context: ?*anyopaque) void,
};

pub const Surface = struct {
    player: *player.Player,
    area: *gtk.GLArea,
    context_handler: ?ContextHandler = null,
    frame_handler: ?FrameHandler = null,
    rc: ?*mpv.mpv_render_context = null,
    tick_id: c_uint = 0,
    active: bool = false,
    shutting_down: std.atomic.Value(bool) = .init(false),
    has_frame: bool = false,
    blank: bool = false,
    resize_serial: u32 = 0,

    pub fn init(self: *Surface, owner: *player.Player, context_handler: ?ContextHandler) *gtk.GLArea {
        self.* = .{
            .player = owner,
            .area = gtk.GLArea.new(),
            .context_handler = context_handler,
        };
        self.area.setAllowedApis(.{ .gl = true, .gles = true });
        self.area.setAutoRender(0);
        const widget = self.area.as(gtk.Widget);
        // The default role takes no name.
        widget.as(gobject.Object).set("accessible-role", @as(c_int, @backingInt(gtk.AccessibleRole.group)), @as(?*anyopaque, null));
        pearl.widgets.name(widget, i18n.tr("Video").ptr);
        widget.setHexpand(1);
        widget.setVexpand(1);
        _ = gtk.Widget.signals.realize.connect(widget, *Surface, widgetRealize, self, .{});
        _ = gtk.Widget.signals.unrealize.connect(widget, *Surface, widgetUnrealize, self, .{});
        _ = gtk.GLArea.signals.render.connect(self.area, *Surface, areaRender, self, .{});
        _ = gtk.GLArea.signals.resize.connect(self.area, *Surface, areaResize, self, .{});
        return self.area;
    }

    pub fn beginShutdown(self: *Surface) void {
        self.shutting_down.store(true, .release);
    }

    fn removeTick(self: *Surface) void {
        if (self.tick_id == 0) return;
        gtk.Widget.removeTickCallback(self.area.as(gtk.Widget), self.tick_id);
        self.tick_id = 0;
    }

    pub fn setActive(self: *Surface, active: bool) void {
        if (self.active == active) return;
        self.active = active;
        if (active and self.rc != null and !self.shutting_down.load(.acquire)) self.area.queueRender();
    }

    fn makeCurrent(self: *Surface) bool {
        self.area.makeCurrent();
        return self.area.getError() == null and self.area.getContext() != null;
    }

    pub fn setBlank(self: *Surface, blank: bool) void {
        if (self.blank == blank) return;
        self.blank = blank;
        if (self.rc != null and !self.shutting_down.load(.acquire)) self.area.queueRender();
    }

    /// mpv drops the announcement of a frame that waits over 200 ms to be drawn,
    /// and while paused it sends no other.
    pub fn drawMissedFrame(self: *Surface) void {
        if (self.has_frame or self.blank) return;
        if (self.rc == null or self.shutting_down.load(.acquire)) return;
        self.has_frame = true;
        self.area.queueRender();
    }

    pub fn releaseRenderContext(self: *Surface) void {
        self.has_frame = false;
        const rc = self.rc orelse return;
        self.rc = null;
        if (!self.makeCurrent()) std.log.warn("freeing render context without current GL context", .{});
        mpv.mpv_render_context_free(rc);
    }

    pub fn deinit(self: *Surface) void {
        self.beginShutdown();
        self.removeTick();
        self.releaseRenderContext();
    }

    fn createRenderContext(self: *Surface) void {
        if (self.rc != null or self.shutting_down.load(.acquire)) return;
        const handle = self.player.handle orelse return;

        const widget = self.area.as(gtk.Widget);
        const display = widget.getDisplay();
        var display_param: ?mpv.mpv_render_param = null;
        if (gobject.ext.cast(gdkwayland.WaylandDisplay, display)) |wayland| {
            if (wayland.getWlDisplay()) |wl_display| {
                display_param = renderParam(mpv.MPV_RENDER_PARAM_WL_DISPLAY, wl_display);
            }
        } else if (gobject.ext.cast(gdkx11.X11Display, display)) |x11| {
            display_param = renderParam(mpv.MPV_RENDER_PARAM_X11_DISPLAY, @ptrCast(x11.getXdisplay()));
        }

        var init_params = mpv.mpv_opengl_init_params{
            .get_proc_address = getProcAddress,
            .get_proc_address_ctx = null,
        };
        const api_type: [*:0]const u8 = mpv.MPV_RENDER_API_TYPE_OPENGL;
        var params: [5]mpv.mpv_render_param = undefined;
        var n: usize = 0;
        params[n] = renderParam(mpv.MPV_RENDER_PARAM_API_TYPE, @ptrCast(@constCast(api_type)));
        n += 1;
        params[n] = renderParam(mpv.MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, @ptrCast(&init_params));
        n += 1;
        if (display_param) |param| {
            params[n] = param;
            n += 1;
        }
        params[n] = .{ .type = 0, .data = null };

        var rc: ?*mpv.mpv_render_context = null;
        const code = mpv.mpv_render_context_create(&rc, handle, &params);
        if (code < 0) {
            std.log.err("mpv render context creation failed: {s}", .{player.errorString(code)});
            self.notifyContext(false, player.errorString(code));
            return;
        }
        const context = rc orelse {
            self.notifyContext(false, "mpv returned no render context");
            return;
        };
        self.rc = context;
        self.area.queueRender();
        self.notifyContext(true, "");
    }

    fn notifyContext(self: *Surface, ready: bool, detail: []const u8) void {
        if (self.context_handler) |handler| {
            handler.callback(handler.context, ready, detail);
        }
    }

    fn widgetRealize(_: *gtk.Widget, self: *Surface) callconv(.c) void {
        if (self.shutting_down.load(.acquire)) return;
        self.area.makeCurrent();
        if (self.area.getError()) |err| {
            const message = if (err.f_message) |m| std.mem.span(m) else "unknown";
            std.log.err("GtkGLArea context error: {s}", .{message});
            self.notifyContext(false, message);
            return;
        }
        self.createRenderContext();
        if (self.tick_id == 0)
            self.tick_id = gtk.Widget.addTickCallback(self.area.as(gtk.Widget), onTick, @ptrCast(self), null);
    }

    fn widgetUnrealize(_: *gtk.Widget, self: *Surface) callconv(.c) void {
        self.removeTick();
        self.releaseRenderContext();
    }

    fn areaResize(_: *gtk.GLArea, _: c_int, _: c_int, self: *Surface) callconv(.c) void {
        if (self.rc == null or self.shutting_down.load(.acquire)) return;
        self.resize_serial +%= 1;
        self.area.queueRender();
    }

    pub fn resizeSerial(self: *const Surface) u32 {
        return self.resize_serial;
    }

    fn areaRender(_: *gtk.GLArea, _: *gdk.GLContext, self: *Surface) callconv(.c) c_int {
        if (self.shutting_down.load(.acquire)) return 0;
        if (self.player.shutting_down.load(.acquire)) return 0;
        const rc = self.rc orelse return 0;

        if (self.blank) {
            epoxy_glClearColor(0, 0, 0, 1);
            epoxy_glClear(GL_COLOR_BUFFER_BIT);
            self.has_frame = false;
            return 1;
        }

        const flags = mpv.mpv_render_context_update(rc);
        const update_frame: u64 = @intCast(mpv.MPV_RENDER_UPDATE_FRAME);
        if ((flags & update_frame) == 0 and !self.has_frame and !self.active) return 1;

        var fbo: c_int = 0;
        epoxy_glGetIntegerv(GL_FRAMEBUFFER_BINDING, &fbo);

        const widget = self.area.as(gtk.Widget);
        const scale = widget.getScaleFactor();
        const width = widget.getAllocatedWidth() * scale;
        const height = widget.getAllocatedHeight() * scale;
        if (width <= 0 or height <= 0) return 1;

        var frame = mpv.mpv_opengl_fbo{
            .fbo = fbo,
            .w = width,
            .h = height,
            .internal_format = GL_RGBA8,
        };
        var flip_y: c_int = 1;
        // Rendering happens on the GTK main thread inside GtkGLArea::render.
        // mpv's default target-time wait blocks this thread until the next
        // display time (up to --video-timing-offset, 50 ms by default), which
        // stalls GTK frame-clock work such as CSS transitions during playback.
        var block_for_target_time: c_int = 0;
        var params = [_]mpv.mpv_render_param{
            renderParam(mpv.MPV_RENDER_PARAM_OPENGL_FBO, @ptrCast(&frame)),
            renderParam(mpv.MPV_RENDER_PARAM_FLIP_Y, @ptrCast(&flip_y)),
            renderParam(mpv.MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME, @ptrCast(&block_for_target_time)),
            .{ .type = 0, .data = null },
        };
        const code = mpv.mpv_render_context_render(rc, &params);
        if (code < 0) {
            std.log.err("mpv render failed: {s}", .{player.errorString(code)});
            return 1;
        }
        self.has_frame = true;
        if (self.frame_handler) |handler| handler.callback(handler.context);
        return 1;
    }

    fn onTick(_: *gtk.Widget, _: *gdk.FrameClock, data: ?*anyopaque) callconv(.c) c_int {
        const self: *Surface = @ptrCast(@alignCast(data orelse return @intFromBool(glib.SOURCE_REMOVE)));
        if (self.shutting_down.load(.acquire)) return @intFromBool(glib.SOURCE_REMOVE);
        if (self.player.shutting_down.load(.acquire)) return @intFromBool(glib.SOURCE_REMOVE);
        const rc = self.rc orelse return @intFromBool(glib.SOURCE_CONTINUE);
        const flags = mpv.mpv_render_context_update(rc);
        const update_frame: u64 = @intCast(mpv.MPV_RENDER_UPDATE_FRAME);
        if (self.active or (flags & update_frame) != 0) self.area.queueRender();
        return @intFromBool(glib.SOURCE_CONTINUE);
    }

    fn getProcAddress(_: ?*anyopaque, name: [*c]const u8) callconv(.c) ?*anyopaque {
        const raw = name orelse return null;
        const proc_name: [*:0]const u8 = @ptrCast(raw);
        const proc = epoxy_eglGetProcAddress(proc_name);
        if (proc == null) {
            std.log.err("unresolved GL proc: {s}", .{std.mem.span(proc_name)});
        }
        return proc;
    }

    fn renderParam(kind: c_int, data: ?*anyopaque) mpv.mpv_render_param {
        return .{ .type = @intCast(kind), .data = data };
    }
};

test "surface declarations compile" {
    std.testing.refAllDecls(@This());
}
