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
const input = @import("input.zig");
const player = @import("player.zig");
const surface = @import("surface.zig");

pub const App = struct {
    allocator: std.mem.Allocator,
    gtk_app: *gtk.Application,
    style: pearl.Style,
    player: player.Player = undefined,
    surface: surface.Surface = undefined,
    input: input.Input = undefined,
    window: ?*gtk.Window = null,
    pending: std.ArrayList([:0]u8) = .empty,
    context_ready: bool = false,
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
            self.player.deinit();
            self.style.deinit();
            self.gtk_app.unref();
        }
        try self.player.observeProperty(1, "fullscreen", mpv.MPV_FORMAT_FLAG);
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
        for (self.pending.items) |file| self.allocator.free(file);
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
            command_line.printLiteral("Usage: onda [FILES...]\n\n  --help, -h     Show this help\n  --version      Show version\n");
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
            self.reportCliError(command_line, "onda: unknown option: {s}\n", .{option});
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
        self.ui_initialized = true;
        window.present();
        window.setFocus(area.as(gtk.Widget));
        _ = area.as(gtk.Widget).grabFocus();
        const initial_fullscreen = self.player.getPropertyFlag("fullscreen") catch null;
        if (initial_fullscreen orelse false) window.fullscreen();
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
        const previous = pearl.widgets.iconButton("pearl-media-skip-backward-symbolic", "Previous");
        _ = gtk.Button.signals.clicked.connect(previous, *App, onPreviousClicked, self, .{});
        row.append(previous.as(gtk.Widget));

        const play_pause = pearl.widgets.iconButton("pearl-media-playback-start-symbolic", "Play/Pause");
        _ = gtk.Button.signals.clicked.connect(play_pause, *App, onPlayPauseClicked, self, .{});
        row.append(play_pause.as(gtk.Widget));

        const next = pearl.widgets.iconButton("pearl-media-skip-forward-symbolic", "Next");
        _ = gtk.Button.signals.clicked.connect(next, *App, onNextClicked, self, .{});
        row.append(next.as(gtk.Widget));

        const stop = pearl.widgets.iconButton("pearl-media-playback-stop-symbolic", "Stop");
        _ = gtk.Button.signals.clicked.connect(stop, *App, onStopClicked, self, .{});
        row.append(stop.as(gtk.Widget));

        bar.append(row.as(gtk.Widget));
        return bar_widget;
    }

    fn acceptFiles(self: *App, files: []const [:0]u8) !void {
        var first = true;
        for (files) |file| {
            if (self.context_ready) {
                self.loadFile(file, first);
            } else {
                const copy = try self.allocator.dupeSentinel(u8, file, 0);
                self.pending.append(self.allocator, copy) catch |err| {
                    self.allocator.free(copy);
                    return err;
                };
            }
            first = false;
        }
    }

    fn drainPending(self: *App) void {
        var first = true;
        for (self.pending.items) |file| {
            self.loadFile(file, first);
            self.allocator.free(file);
            first = false;
        }
        self.pending.clearRetainingCapacity();
    }

    fn loadFile(self: *App, file: [:0]const u8, replace: bool) void {
        const action: [:0]const u8 = if (replace) "replace" else "append";
        self.player.command(&.{ "loadfile", file, action }) catch |err| {
            std.log.err("loadfile failed for {s}: {s}", .{ file, @errorName(err) });
        };
    }

    fn runCommand(self: *App, args: []const [:0]const u8) void {
        self.player.command(args) catch |err| {
            std.log.err("command failed: {s}", .{@errorName(err)});
        };
    }

    fn reportCliError(self: *App, command_line: *gio.ApplicationCommandLine, comptime format: []const u8, args: anytype) void {
        const message = std.fmt.allocPrintSentinel(self.allocator, format, args, 0) catch return;
        defer self.allocator.free(message);
        command_line.printerrLiteral(message);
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
        if (id == mpv.MPV_EVENT_PROPERTY_CHANGE) {
            const prop: *const mpv.mpv_event_property = @ptrCast(@alignCast(event.*.data orelse return));
            if (prop.name == null) return;
            const name = std.mem.span(@as([*:0]const u8, @ptrCast(prop.name)));
            if (std.mem.eql(u8, name, "fullscreen") and
                prop.format == @as(mpv.mpv_format, @intCast(mpv.MPV_FORMAT_FLAG)) and
                prop.data != null)
            {
                const value: *const c_int = @ptrCast(@alignCast(prop.data.?));
                self.applyFullscreen(value.* != 0);
            }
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

    fn onSurfaceContext(context: ?*anyopaque, ready: bool) void {
        _ = ready;
        const self: *App = @ptrCast(@alignCast(context orelse return));
        if (self.context_ready) return;
        self.context_ready = true;
        self.drainPending();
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
