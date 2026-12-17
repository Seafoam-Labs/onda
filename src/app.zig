// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const gio = @import("gio2");
const glib = @import("glib2");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const cli = @import("cli.zig");
const player = @import("player.zig");
const surface = @import("surface.zig");

pub const App = struct {
    allocator: std.mem.Allocator,
    gtk_app: *gtk.Application,
    style: pearl.Style,
    player: player.Player = undefined,
    surface: surface.Surface = undefined,
    window: ?*gtk.Window = null,
    pending: std.ArrayList([:0]u8) = .empty,
    context_ready: bool = false,

    pub fn init(self: *App, display: *gdk.Display) player.InitError!void {
        self.* = .{
            .allocator = std.heap.c_allocator,
            .gtk_app = gtk.Application.new("org.aqueous.Onda", .{ .handles_command_line = true }),
            .style = pearl.Style.init(display),
        };
        self.gtk_app.as(gio.Application).setVersion("0.0.0");
        self.player.init(self.allocator, null) catch |err| {
            self.style.deinit();
            self.gtk_app.unref();
            return err;
        };
        _ = gio.Application.signals.activate.connect(self.gtk_app.as(gio.Application), *App, onActivate, self, .{});
        _ = gio.Application.signals.command_line.connect(self.gtk_app.as(gio.Application), *App, onCommandLine, self, .{});
    }

    pub fn run(self: *App, argc: c_int, argv: [*][*:0]u8) c_int {
        return self.gtk_app.as(gio.Application).run(argc, argv);
    }

    pub fn deinit(self: *App) void {
        if (self.window != null) self.surface.deinit();
        self.player.deinit();
        for (self.pending.items) |file| self.allocator.free(file);
        self.pending.deinit(self.allocator);
        self.style.deinit();
        self.gtk_app.unref();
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

        const overlay = gtk.Overlay.new();
        const area = self.surface.init(&self.player, .{ .context = self, .callback = onSurfaceContext });
        overlay.setChild(area.as(gtk.Widget));
        overlay.addOverlay(self.buildControlBar());
        window.setChild(overlay.as(gtk.Widget));

        self.window = window;
        window.present();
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
