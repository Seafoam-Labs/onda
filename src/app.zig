// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const gio = @import("gio2");
const glib = @import("glib2");
const glibunix = @import("glibunix2");
const gtk = @import("gtk4");
const mpv = @import("mpv");
const pearl = @import("pearl");
const cli = @import("cli.zig");
const events = @import("events.zig");
const i18n = @import("i18n.zig");
const input = @import("input.zig");
const pending = @import("pending.zig");
const player = @import("player.zig");
const state = @import("state.zig");
const surface = @import("surface.zig");

pub const App = struct {
    allocator: std.mem.Allocator,
    gtk_app: *gtk.Application,
    style: pearl.Style,
    player: player.Player = undefined,
    surface: surface.Surface = undefined,
    input: input.Input = undefined,
    window: ?*gtk.Window = null,
    overlay: ?*gtk.Overlay = null,
    status_widget: ?*gtk.Widget = null,
    status_title: ?*gtk.Label = null,
    status_detail: ?*gtk.Label = null,
    cache: state.State = .{},
    pending: pending.Pending = .{},
    ui_initialized: bool = false,
    shutting_down: bool = false,
    signal_source_id: c_uint = 0,

    pub fn init(self: *App, display: *gdk.Display) player.InitError!void {
        self.* = .{
            .allocator = std.heap.c_allocator,
            .gtk_app = gtk.Application.new("org.aqueous.Onda", .{ .handles_command_line = true }),
            .style = pearl.Style.init(display),
        };
        self.gtk_app.as(gio.Application).setVersion("0.0.0");
        self.player.init(self.allocator, .{ .context = self, .callback = onPlayerEvent }) catch |err| {
            self.style.deinit();
            self.gtk_app.unref();
            return err;
        };
        errdefer {
            self.cache.deinit(self.allocator);
            self.player.deinit();
            self.style.deinit();
            self.gtk_app.unref();
        }
        try state.observeAll(&self.player);
        self.cache.seed(self.allocator, &self.player);
        _ = gio.Application.signals.activate.connect(self.gtk_app.as(gio.Application), *App, onActivate, self, .{});
        _ = gio.Application.signals.command_line.connect(self.gtk_app.as(gio.Application), *App, onCommandLine, self, .{});
        self.signal_source_id = glibunix.signalAdd(@intCast(@backingInt(std.posix.SIG.TERM)), onSigterm, @ptrCast(self));
    }

    pub fn run(self: *App, argc: c_int, argv: [*][*:0]u8) c_int {
        return self.gtk_app.as(gio.Application).run(argc, argv);
    }

    pub fn deinit(self: *App) void {
        self.beginTeardown();

        self.player.clearWakeupCallback();
        if (self.ui_initialized) self.surface.clearUpdateCallback();
        self.player.invalidateIdles();
        if (self.ui_initialized) self.surface.deinit();
        self.player.terminate();

        if (self.signal_source_id != 0) {
            _ = glib.Source.remove(self.signal_source_id);
            self.signal_source_id = 0;
        }
        if (self.ui_initialized) self.input.deinit();
        if (self.window) |window| window.destroy();
        self.window = null;
        self.cache.deinit(self.allocator);
        self.pending.deinit(self.allocator);
        self.style.deinit();
        self.gtk_app.unref();
    }

    fn beginTeardown(self: *App) void {
        if (self.shutting_down) return;
        self.shutting_down = true;
        if (self.ui_initialized) {
            self.input.shutdown();
            self.surface.beginShutdown();
        }
        self.player.beginShutdown();
    }

    fn requestShutdown(self: *App) void {
        self.beginTeardown();
        self.gtk_app.as(gio.Application).quit();
    }

    fn onActivate(_: *gio.Application, self: *App) callconv(.c) void {
        self.showWindow();
    }

    fn onCommandLine(_: *gio.Application, command_line: *gio.ApplicationCommandLine, self: *App) callconv(.c) c_int {
        var argc: c_int = 0;
        const raw_args = command_line.getArguments(&argc);
        defer glib.strfreev(@ptrCast(raw_args));

        const arg_count: usize = @intCast(argc);
        const args = self.allocator.alloc([]const u8, arg_count) catch return 1;
        defer self.allocator.free(args);
        for (raw_args[0..arg_count], 0..) |arg, index| {
            args[index] = std.mem.span(arg);
        }

        if (cli.wantsHelp(args)) {
            command_line.printLiteral(i18n.tr("Usage: onda [FILES...]\n\n  --help, -h     Show this help\n  --version      Show version\n").ptr);
            return 0;
        }

        self.showWindow();
        if (arg_count == 0) return 0;

        const cwd_ptr = command_line.getCwd();
        const cwd = if (cwd_ptr) |path| std.mem.span(path) else "";
        var parsed = cli.parse(self.allocator, args, cwd) catch |err| {
            std.log.err("command line parse failed: {s}", .{@errorName(err)});
            return 1;
        };
        defer parsed.deinit(self.allocator);

        for (parsed.unknown_options) |option| {
            reportUnknownOption(command_line, option);
        }
        self.acceptFiles(parsed.files) catch |err| {
            std.log.err("failed to queue files: {s}", .{@errorName(err)});
            return 1;
        };
        return 0;
    }

    fn showWindow(self: *App) void {
        if (self.window) |window| {
            window.present();
            return;
        }

        const window = gtk.ApplicationWindow.new(self.gtk_app).as(gtk.Window);
        window.setTitle("onda");
        window.setDefaultSize(800, 450);
        self.style.apply(window.as(gtk.Widget));
        _ = gtk.Widget.signals.destroy.connect(window.as(gtk.Widget), *App, onWindowDestroy, self, .{});
        _ = gtk.Window.signals.close_request.connect(window, *App, onCloseRequest, self, .{});

        const overlay = gtk.Overlay.new();
        const area = self.surface.init(&self.player, .{ .context = self, .callback = onSurfaceContext });
        self.input.init(self.allocator, &self.player, window, area);
        overlay.setChild(area.as(gtk.Widget));
        overlay.addOverlay(self.buildControlBar());
        window.setChild(overlay.as(gtk.Widget));

        self.window = window;
        self.overlay = overlay;
        self.ui_initialized = true;
        window.present();
        window.setFocus(area.as(gtk.Widget));
        _ = area.as(gtk.Widget).grabFocus();
        if (self.cache.fullscreen) window.fullscreen();
    }

    fn buildControlBar(self: *App) *gtk.Widget {
        const bar = pearl.widgets.card();
        const bar_widget = bar.as(gtk.Widget);
        bar_widget.setHalign(.fill);
        bar_widget.setValign(.end);
        bar_widget.setMarginStart(16);
        bar_widget.setMarginEnd(16);
        bar_widget.setMarginTop(16);
        bar_widget.setMarginBottom(16);

        const row = pearl.widgets.row(8);
        const previous = pearl.widgets.iconButton("pearl-media-skip-backward-symbolic", i18n.tr("Previous").ptr);
        _ = gtk.Button.signals.clicked.connect(previous, *App, onPreviousClicked, self, .{});
        row.append(previous.as(gtk.Widget));

        const play_pause = pearl.widgets.iconButton("pearl-media-playback-start-symbolic", i18n.tr("Play/Pause").ptr);
        _ = gtk.Button.signals.clicked.connect(play_pause, *App, onPlayPauseClicked, self, .{});
        row.append(play_pause.as(gtk.Widget));

        const next = pearl.widgets.iconButton("pearl-media-skip-forward-symbolic", i18n.tr("Next").ptr);
        _ = gtk.Button.signals.clicked.connect(next, *App, onNextClicked, self, .{});
        row.append(next.as(gtk.Widget));

        const stop = pearl.widgets.iconButton("pearl-media-playback-stop-symbolic", i18n.tr("Stop").ptr);
        _ = gtk.Button.signals.clicked.connect(stop, *App, onStopClicked, self, .{});
        row.append(stop.as(gtk.Widget));

        bar.append(row.as(gtk.Widget));
        return bar_widget;
    }

    fn acceptFiles(self: *App, files: []const [:0]u8) !void {
        try self.pending.accept(self.allocator, files, self.pendingLoader());
    }

    fn pendingLoader(self: *App) pending.Loader {
        return .{ .context = @ptrCast(self), .callback = onPendingLoad };
    }

    fn onPendingLoad(context: ?*anyopaque, file: [:0]const u8, replace: bool) void {
        const self: *App = @ptrCast(@alignCast(context orelse return));
        self.loadFile(file, replace);
    }

    fn loadFile(self: *App, file: [:0]const u8, replace: bool) void {
        const action: [:0]const u8 = if (replace) "replace" else "append";
        self.player.command(&.{ "loadfile", file, action }) catch |err| {
            std.log.err("loadfile failed for {s}: {s}", .{ file, @errorName(err) });
            self.showFailureFormatted(i18n.tr("Load failed"), "Load failed: {error}", @errorName(err));
        };
    }

    fn runCommand(self: *App, args: []const [:0]const u8) void {
        self.player.command(args) catch |err| {
            std.log.err("command failed: {s}", .{@errorName(err)});
            self.showFailureFormatted(i18n.tr("Command failed"), "Command failed: {error}", @errorName(err));
        };
    }

    fn reportUnknownOption(command_line: *gio.ApplicationCommandLine, option: []const u8) void {
        var buffer: [512]u8 = undefined;
        const message = i18n.format(&buffer, "onda: unknown option: {option}\n", &.{.{ .name = "option", .value = option }}) catch return;
        command_line.printerrLiteral(message.ptr);
    }

    fn onPlayerEvent(context: ?*anyopaque, owner: *player.Player, event: *const mpv.mpv_event) void {
        _ = owner;
        const self: *App = @ptrCast(@alignCast(context orelse return));
        const id: c_int = @intCast(event.*.event_id);
        if (id == mpv.MPV_EVENT_SHUTDOWN) {
            self.requestShutdown();
            return;
        }
        if (self.shutting_down) return;

        self.cache.applyEvent(self.allocator, event) catch |err| {
            std.log.err("state update failed: {s}", .{@errorName(err)});
        };

        if (events.propertyChange(event)) |change| {
            if (std.mem.eql(u8, change.name, "fullscreen")) self.applyFullscreen(self.cache.fullscreen);
            return;
        }
        if (events.endFile(event)) |end| {
            if (@as(c_int, @intCast(end.reason)) == mpv.MPV_END_FILE_REASON_ERROR) {
                const detail = player.errorString(end.error_code);
                std.log.err("playback error: {s}", .{detail});
                self.showFailureFormatted(i18n.tr("Playback failed"), "Playback failed: {error}", detail);
            }
            return;
        }
        if (events.logMessage(event)) |log| {
            const text = std.mem.trimEnd(u8, log.text, "\r\n");
            const level: c_int = @intCast(log.log_level);
            if (level <= mpv.MPV_LOG_LEVEL_ERROR) {
                std.log.err("{s}: {s}", .{ log.prefix, text });
            } else if (level <= mpv.MPV_LOG_LEVEL_WARN) {
                std.log.warn("{s}: {s}", .{ log.prefix, text });
            }
            return;
        }
        if (id == mpv.MPV_EVENT_QUEUE_OVERFLOW) {
            std.log.warn("mpv event queue overflow", .{});
        }
    }

    fn onCloseRequest(_: *gtk.Window, self: *App) callconv(.c) c_int {
        self.requestShutdown();
        return 1;
    }

    fn onWindowDestroy(_: *gtk.Widget, self: *App) callconv(.c) void {
        self.window = null;
    }

    fn onSigterm(data: ?*anyopaque) callconv(.c) c_int {
        const self: *App = @ptrCast(@alignCast(data orelse return 0));
        self.requestShutdown();
        return @intFromBool(glib.SOURCE_CONTINUE);
    }

    fn applyFullscreen(self: *App, fullscreen: bool) void {
        const window = self.window orelse return;
        if (fullscreen) window.fullscreen() else window.unfullscreen();
    }

    fn onSurfaceContext(context: ?*anyopaque, ready: bool, detail: []const u8) void {
        const self: *App = @ptrCast(@alignCast(context orelse return));
        self.pending.release(self.allocator, self.pendingLoader());
        if (ready) {
            if (self.status_widget) |widget| widget.setVisible(0);
        } else {
            self.showContextFailure(detail);
        }
    }

    fn showContextFailure(self: *App, detail: []const u8) void {
        if (detail.len > 0) {
            self.showFailureFormatted(i18n.tr("Video output unavailable"), "Render context failed: {error}", detail);
        } else {
            self.showFailure(i18n.tr("Video output unavailable"), i18n.tr("The render context could not be created; audio playback continues."));
        }
    }

    fn showFailureFormatted(self: *App, title: [:0]const u8, template: [:0]const u8, detail: []const u8) void {
        var buffer: [512]u8 = undefined;
        const text = i18n.format(&buffer, template, &.{.{ .name = "error", .value = detail }}) catch i18n.tr("The operation failed.");
        self.showFailure(title, text);
    }

    fn showFailure(self: *App, title: [:0]const u8, detail: [:0]const u8) void {
        const overlay = self.overlay orelse return;
        if (self.status_detail) |label| {
            if (self.status_title) |title_label| title_label.setText(title.ptr);
            label.setText(detail.ptr);
            if (self.status_widget) |widget| widget.setVisible(1);
            return;
        }

        const title_label = pearl.widgets.label(title.ptr, "pearl-card-title");
        const detail_label = pearl.widgets.label(detail.ptr, "pearl-secondary");
        const status = pearl.widgets.status(.failure, title_label, detail_label);
        const status_widget = status.as(gtk.Widget);
        status_widget.setHalign(.center);
        status_widget.setValign(.center);
        status_widget.setMarginStart(16);
        status_widget.setMarginEnd(16);
        status_widget.setMarginTop(16);
        status_widget.setMarginBottom(16);
        overlay.addOverlay(status_widget);
        self.status_widget = status_widget;
        self.status_title = title_label;
        self.status_detail = detail_label;
    }

    fn onPreviousClicked(_: *gtk.Button, self: *App) callconv(.c) void {
        self.runCommand(&.{"playlist-prev"});
    }

    fn onPlayPauseClicked(_: *gtk.Button, self: *App) callconv(.c) void {
        self.runCommand(&.{ "cycle", "pause" });
    }

    fn onNextClicked(_: *gtk.Button, self: *App) callconv(.c) void {
        self.runCommand(&.{"playlist-next"});
    }

    fn onStopClicked(_: *gtk.Button, self: *App) callconv(.c) void {
        self.runCommand(&.{"stop"});
    }
};
