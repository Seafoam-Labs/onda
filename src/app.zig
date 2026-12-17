// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const gio = @import("gio2");
const glib = @import("glib2");
const glibunix = @import("glibunix2");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const mpv = @import("mpv");
const pearl = @import("pearl");
const cli = @import("bootstrap/cli.zig");
const i18n = @import("bootstrap/i18n.zig");
const pending = @import("bootstrap/pending.zig");
const state = @import("controller/state.zig");
const seekbar = @import("controller/seekbar.zig");
const window_bridge = @import("controller/window_bridge.zig");
const events = @import("player/events.zig");
const player = @import("player/player.zig");
const input = @import("ui/input.zig");
const surface = @import("ui/surface.zig");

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
    seek_scale: ?*gtk.Scale = null,
    seek_hit: ?*gtk.Widget = null,
    seek_elapsed_label: ?*gtk.Label = null,
    seek_duration_label: ?*gtk.Label = null,
    seek_target_row: ?*gtk.Widget = null,
    seek_target_label: ?*gtk.Label = null,
    seekbar: seekbar.Seekbar = .{},
    seek_hover_fraction: ?f64 = null,
    seek_display_time: ?f64 = null,
    seek_latched: bool = false,
    seek_restarted: bool = false,
    seek_tick_source: c_uint = 0,
    play_pause_icon: ?*gtk.Image = null,
    volume_icon: ?*gtk.Image = null,
    volume_scale: ?*gtk.Scale = null,
    updating_volume: bool = false,
    cache: state.State = .{},
    applied_window_scale: ?f64 = null,
    window_scale_event_seen: bool = false,
    applied_window_minimized: bool = false,
    applied_window_maximized: bool = false,
    last_playing: ?bool = null,
    last_volume_value: ?f64 = null,
    last_volume_enabled: ?bool = null,
    last_volume_icon_mute: ?bool = null,
    last_volume_icon_percent: ?u8 = null,
    surface_ready: bool = false,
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
        self.applied_window_scale = self.cache.window_scale;
        self.applied_window_minimized = self.cache.window_minimized;
        self.applied_window_maximized = self.cache.window_maximized;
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
        if (self.seek_tick_source != 0) {
            _ = glib.Source.remove(self.seek_tick_source);
            self.seek_tick_source = 0;
        }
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
        self.seek_tick_source = glib.timeoutAdd(@intCast(seekbar.throttle_ms), onSeekTick, @ptrCast(self));
        window.present();
        window.setFocus(area.as(gtk.Widget));
        _ = area.as(gtk.Widget).grabFocus();
        self.updateControls();
        if (self.cache.fullscreen) window.fullscreen();
        if (self.cache.window_maximized) window.maximize();
        if (self.cache.window_minimized) window.minimize();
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

        const target_row = pearl.widgets.row(0);
        const target_row_widget = target_row.as(gtk.Widget);
        target_row_widget.setHexpand(1);
        target_row_widget.setSizeRequest(-1, 20);
        const target_label = pearl.widgets.label("", "pearl-secondary");
        target_label.setWrap(0);
        const target_label_widget = target_label.as(gtk.Widget);
        target_label_widget.setHexpand(0);
        target_label_widget.setHalign(.start);
        target_row.append(target_label_widget);

        const seek_row = pearl.widgets.row(8);
        const seek_row_widget = seek_row.as(gtk.Widget);
        seek_row_widget.setHexpand(1);

        const elapsed = pearl.widgets.label("--:--", "pearl-secondary");
        const elapsed_widget = elapsed.as(gtk.Widget);
        elapsed_widget.setHexpand(0);
        elapsed_widget.setSizeRequest(72, -1);
        seek_row.append(elapsed_widget);

        const seek_wrap = gtk.Box.new(.horizontal, 0);
        const seek_wrap_widget = seek_wrap.as(gtk.Widget);
        seek_wrap_widget.setHexpand(1);
        const scale = gtk.Scale.newWithRange(.horizontal, 0, 1, 0.001);
        scale.setDrawValue(0);
        const scale_widget = scale.as(gtk.Widget);
        scale_widget.setHexpand(1);
        scale_widget.setFocusable(0);
        seek_wrap.append(scale_widget);

        const click = gtk.GestureClick.new();
        click.as(gtk.GestureSingle).setButton(1);
        click.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.GestureClick.signals.pressed.connect(click, *App, onSeekPressed, self, .{});
        _ = gtk.GestureClick.signals.released.connect(click, *App, onSeekReleased, self, .{});
        scale_widget.addController(click.as(gtk.EventController));
        const motion = gtk.EventControllerMotion.new();
        _ = gtk.EventControllerMotion.signals.motion.connect(motion, *App, onSeekMotion, self, .{});
        _ = gtk.EventControllerMotion.signals.leave.connect(motion, *App, onSeekLeave, self, .{});
        scale_widget.addController(motion.as(gtk.EventController));
        seek_row.append(seek_wrap_widget);

        const duration = pearl.widgets.label("--:--", "pearl-secondary");
        const duration_widget = duration.as(gtk.Widget);
        duration_widget.setHexpand(0);
        duration_widget.setSizeRequest(72, -1);
        duration.setXalign(1);
        seek_row.append(duration_widget);

        const seek_column = pearl.widgets.column(2);
        const seek_column_widget = seek_column.as(gtk.Widget);
        seek_column_widget.setHexpand(1);
        seek_column.append(target_row_widget);
        seek_column.append(seek_row_widget);
        bar.append(seek_column_widget);

        const controls = pearl.widgets.row(8);
        const controls_widget = controls.as(gtk.Widget);
        controls_widget.setHexpand(1);

        const previous = pearl.widgets.iconButton("pearl-media-skip-backward-symbolic", i18n.tr("Previous").ptr);
        _ = gtk.Button.signals.clicked.connect(previous, *App, onPreviousClicked, self, .{});
        controls.append(previous.as(gtk.Widget));

        const play_pause = pearl.widgets.iconButton("pearl-media-playback-start-symbolic", i18n.tr("Play/Pause").ptr);
        self.play_pause_icon = iconButtonImage(play_pause);
        _ = gtk.Button.signals.clicked.connect(play_pause, *App, onPlayPauseClicked, self, .{});
        controls.append(play_pause.as(gtk.Widget));

        const next = pearl.widgets.iconButton("pearl-media-skip-forward-symbolic", i18n.tr("Next").ptr);
        _ = gtk.Button.signals.clicked.connect(next, *App, onNextClicked, self, .{});
        controls.append(next.as(gtk.Widget));

        const stop = pearl.widgets.iconButton("pearl-media-playback-stop-symbolic", i18n.tr("Stop").ptr);
        _ = gtk.Button.signals.clicked.connect(stop, *App, onStopClicked, self, .{});
        controls.append(stop.as(gtk.Widget));

        const spacer = gtk.Box.new(.horizontal, 0);
        spacer.as(gtk.Widget).setHexpand(1);
        controls.append(spacer.as(gtk.Widget));

        const volume_row = pearl.widgets.row(6);
        const volume_row_widget = volume_row.as(gtk.Widget);
        volume_row_widget.setHexpand(0);
        const mute = pearl.widgets.iconButton("pearl-audio-volume-high-symbolic", i18n.tr("Mute").ptr);
        self.volume_icon = iconButtonImage(mute);
        _ = gtk.Button.signals.clicked.connect(mute, *App, onMuteClicked, self, .{});
        volume_row.append(mute.as(gtk.Widget));

        const volume = gtk.Scale.newWithRange(.horizontal, 0, 100, 1);
        volume.setDrawValue(0);
        volume.as(gtk.Range).setRoundDigits(0);
        const volume_widget = volume.as(gtk.Widget);
        volume_widget.setHexpand(0);
        volume_widget.setSizeRequest(96, -1);
        _ = gtk.Range.signals.value_changed.connect(volume.as(gtk.Range), *App, onVolumeChanged, self, .{});
        volume_row.append(volume_widget);
        controls.append(volume_row_widget);
        bar.append(controls_widget);

        self.seek_scale = scale;
        self.seek_hit = scale_widget;
        self.seek_elapsed_label = elapsed;
        self.seek_duration_label = duration;
        self.seek_target_row = target_row_widget;
        self.seek_target_label = target_label;
        self.volume_scale = volume;
        return bar_widget;
    }

    fn iconButtonImage(button: *gtk.Button) ?*gtk.Image {
        const child = button.getChild() orelse return null;
        return gobject.ext.cast(gtk.Image, child);
    }

    fn monotonicMs() i64 {
        return @divTrunc(glib.getMonotonicTime(), 1000);
    }

    fn onSeekTick(data: ?*anyopaque) callconv(.c) c_int {
        const self: *App = @ptrCast(@alignCast(data orelse return 0));
        if (self.shutting_down) return @intFromBool(glib.SOURCE_REMOVE);
        if (!self.seek_latched and self.seekbar.tick(monotonicMs())) self.applySeekView();
        return @intFromBool(glib.SOURCE_CONTINUE);
    }

    fn updateControls(self: *App) void {
        if (!self.ui_initialized) return;
        if (!self.seek_latched) {
            if (self.seekbar.sync(self.cache.time_pos, self.cache.duration, self.cache.seekable, self.cache.eof_reached, monotonicMs())) {
                self.applySeekView();
            }
        }
        self.updateTransport();
        self.updateVolume();
    }

    fn updateTransport(self: *App) void {
        const playing = !self.cache.pause and !self.cache.idle_active;
        if (self.last_playing == playing) return;
        self.last_playing = playing;
        if (self.play_pause_icon) |icon| {
            icon.setFromIconName(if (playing) "pearl-media-playback-pause-symbolic" else "pearl-media-playback-start-symbolic");
        }
    }

    fn updateVolume(self: *App) void {
        const volume = self.cache.volume;
        const has_volume = volume != null;
        const value = if (volume) |v| if (std.math.isFinite(v)) @max(0, @min(100, v)) else 0 else 0;
        if (self.volume_scale) |scale| {
            if (self.last_volume_value == null or
                self.last_volume_enabled == null or
                self.last_volume_value.? != value or
                self.last_volume_enabled.? != has_volume)
            {
                self.last_volume_value = value;
                self.last_volume_enabled = has_volume;
                self.updating_volume = true;
                scale.as(gtk.Range).setValue(value);
                self.updating_volume = false;
                scale.as(gtk.Widget).setSensitive(@intFromBool(has_volume));
            }
        }
        const percent: u8 = if (has_volume) @intFromFloat(value) else 0;
        if (self.last_volume_icon_mute == null or
            self.last_volume_icon_percent == null or
            self.last_volume_icon_mute.? != self.cache.mute or
            self.last_volume_icon_percent.? != percent)
        {
            self.last_volume_icon_mute = self.cache.mute;
            self.last_volume_icon_percent = percent;
            if (self.volume_icon) |icon| {
                icon.setFromIconName(pearl.widgets.volumeSymbol(self.cache.mute, percent));
            }
        }
    }

    fn applySeekView(self: *App) void {
        const view = self.seekbar.view();
        const scale = self.seek_scale orelse return;
        const scale_widget = scale.as(gtk.Widget);
        if (view.enabled) {
            scale_widget.setSensitive(1);
            scale.as(gtk.Range).setValue(view.fraction);
        } else {
            scale_widget.setSensitive(0);
            scale.as(gtk.Range).setValue(0);
        }

        if (!view.enabled) {
            self.seek_display_time = null;
        } else if (!view.dragging) {
            self.seek_display_time = view.time_pos;
        }

        if (self.seek_elapsed_label) |label| {
            var buffer: [16]u8 = undefined;
            var text: [:0]const u8 = "--:--";
            if (view.enabled) {
                if (self.seek_display_time) |time| text = seekbar.formatTime(&buffer, time) orelse "--:--";
            }
            label.setText(text.ptr);
        }
        if (self.seek_duration_label) |label| {
            var time_buffer: [16]u8 = undefined;
            var label_buffer: [17]u8 = undefined;
            var text: [:0]const u8 = "--:--";
            if (view.enabled) if (view.duration) |duration| {
                const elapsed = self.seek_display_time orelse 0;
                const remaining = @max(0, duration - elapsed);
                if (seekbar.formatTime(&time_buffer, remaining)) |formatted| {
                    text = formatZ(&label_buffer, "-{s}", .{formatted}) orelse "--:--";
                }
            };
            label.setText(text.ptr);
        }
        self.updateSeekTarget();
    }

    fn seekFraction(self: *App, x: f64) ?f64 {
        const hit = self.seek_hit orelse return null;
        if (!std.math.isFinite(x)) return null;
        const width = hit.getWidth();
        if (width <= 0) return null;
        return @max(0, @min(1, x / @as(f64, @floatFromInt(width))));
    }

    fn updateSeekTarget(self: *App) void {
        const label = self.seek_target_label orelse return;
        const label_widget = label.as(gtk.Widget);
        const view = self.seekbar.view();
        var target_time: ?f64 = null;
        var fraction: ?f64 = null;
        if (view.enabled) {
            if (view.dragging) {
                fraction = view.fraction;
                target_time = view.time_pos orelse self.seekbar.timeForFraction(view.fraction);
            } else if (self.seek_hover_fraction) |hover| {
                fraction = hover;
                target_time = self.seekbar.timeForFraction(hover);
            }
        }
        if (target_time == null or fraction == null) {
            label.setText("");
            return;
        }
        var buffer: [16]u8 = undefined;
        const formatted = seekbar.formatTime(&buffer, target_time.?) orelse {
            label.setText("");
            return;
        };
        label.setText(formatted.ptr);

        const row = self.seek_target_row orelse return;
        const hit = self.seek_hit orelse return;
        const elapsed_widget = if (self.seek_elapsed_label) |elapsed| elapsed.as(gtk.Widget) else null;
        const row_width = row.getWidth();
        const hit_width = hit.getWidth();
        const elapsed_width = if (elapsed_widget) |widget| widget.getWidth() else 0;
        if (row_width <= 0 or hit_width <= 0) return;

        label_widget.setMarginStart(0);
        var min_width: c_int = 0;
        var natural_width: c_int = 0;
        label_widget.measure(.horizontal, -1, &min_width, &natural_width, null, null);
        const label_width: f64 = @floatFromInt(@max(min_width, natural_width));
        const left = @as(f64, @floatFromInt(elapsed_width + 8)) +
            fraction.? * @as(f64, @floatFromInt(hit_width)) - label_width / 2;
        const max_left = @max(0, @as(f64, @floatFromInt(row_width)) - label_width);
        const margin = @max(0, @min(max_left, left));
        label_widget.setMarginStart(@intFromFloat(margin));
    }

    fn onSeekPressed(gesture: *gtk.GestureClick, _: c_int, x: f64, _: f64, self: *App) callconv(.c) void {
        if (self.shutting_down) return;
        const fraction = self.seekFraction(x) orelse return;
        if (!self.seekbar.beginDrag()) return;
        _ = gesture.as(gtk.Gesture).setState(.claimed);
        self.seek_latched = false;
        self.seek_restarted = false;
        self.seekbar.dragTo(fraction);
        self.seek_hover_fraction = fraction;
        self.applySeekView();
    }

    fn onSeekMotion(_: *gtk.EventControllerMotion, x: f64, _: f64, self: *App) callconv(.c) void {
        if (self.shutting_down) return;
        const fraction = self.seekFraction(x) orelse return;
        if (self.seekbar.dragging) {
            self.seekbar.dragTo(fraction);
            self.seek_hover_fraction = fraction;
            self.applySeekView();
        } else if (self.seekbar.isEnabled()) {
            self.seek_hover_fraction = fraction;
            self.updateSeekTarget();
        } else if (self.seek_hover_fraction != null) {
            self.seek_hover_fraction = null;
            self.updateSeekTarget();
        }
    }

    fn onSeekLeave(_: *gtk.EventControllerMotion, self: *App) callconv(.c) void {
        if (self.shutting_down) return;
        if (self.seekbar.dragging) return;
        if (self.seek_hover_fraction == null) return;
        self.seek_hover_fraction = null;
        self.updateSeekTarget();
    }

    fn onSeekReleased(_: *gtk.GestureClick, _: c_int, _: f64, _: f64, self: *App) callconv(.c) void {
        if (self.shutting_down) return;
        if (!self.seekbar.dragging) return;
        const fraction = self.seekbar.endDrag();
        self.seek_hover_fraction = null;
        self.applySeekView();
        if (fraction) |value| {
            const seconds = self.seekbar.timeForFraction(value) orelse return;
            var buffer: [32]u8 = undefined;
            const target = formatZ(&buffer, "{d:.6}", .{seconds}) orelse return;
            self.seek_latched = true;
            self.seek_restarted = false;
            self.player.command(&.{ "seek", target, "absolute" }) catch |err| {
                self.seek_latched = false;
                self.reportCommandFailure(err);
            };
        }
    }

    fn formatZ(buffer: []u8, comptime fmt: []const u8, args: anytype) ?[:0]const u8 {
        if (buffer.len == 0) return null;
        const writable = buffer[0 .. buffer.len - 1];
        const written = std.fmt.bufPrint(writable, fmt, args) catch return null;
        writable[written.len] = 0;
        return writable[0..written.len :0];
    }

    fn onVolumeChanged(range: *gtk.Range, self: *App) callconv(.c) void {
        if (self.updating_volume or self.shutting_down) return;
        const value = @max(0, @min(100, range.getValue()));
        var buffer: [32]u8 = undefined;
        const text = formatZ(&buffer, "{d:.0}", .{value}) orelse return;
        self.runCommand(&.{ "set", "volume", text });
    }

    fn onMuteClicked(_: *gtk.Button, self: *App) callconv(.c) void {
        self.runCommand(&.{ "cycle", "mute" });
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

    fn reportCommandFailure(self: *App, err: player.MpvError) void {
        std.log.err("command failed: {s}", .{@errorName(err)});
        self.showFailureFormatted(i18n.tr("Command failed"), "Command failed: {error}", @errorName(err));
    }

    fn runCommand(self: *App, args: []const [:0]const u8) void {
        self.player.command(args) catch |err| self.reportCommandFailure(err);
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

        const change = events.propertyChange(event);
        if (id == mpv.MPV_EVENT_SEEK) self.seek_restarted = false;
        if (id == mpv.MPV_EVENT_PLAYBACK_RESTART and self.seek_latched) self.seek_restarted = true;
        if (id == mpv.MPV_EVENT_START_FILE or id == mpv.MPV_EVENT_END_FILE or id == mpv.MPV_EVENT_IDLE) {
            self.seek_latched = false;
            self.seek_restarted = false;
        }
        if (self.ui_initialized) {
            if (id == mpv.MPV_EVENT_START_FILE) {
                self.surface.setBlank(false);
            } else if (id == mpv.MPV_EVENT_END_FILE or id == mpv.MPV_EVENT_IDLE) {
                self.surface.setBlank(true);
            }
        }
        if (id == mpv.MPV_EVENT_FILE_LOADED and self.surface_ready) self.clearFailure();
        if (change) |prop| {
            if (self.seek_latched and self.seek_restarted and std.mem.eql(u8, prop.name, "time-pos")) {
                self.seek_latched = false;
                self.seek_restarted = false;
            }
        }
        if (self.seek_latched and (!self.cache.seekable or self.cache.duration == null)) {
            self.seek_latched = false;
            self.seek_restarted = false;
        }
        self.updateControls();

        if (change) |prop| {
            if (std.mem.eql(u8, prop.name, "fullscreen")) {
                self.applyFullscreen(self.cache.fullscreen);
            } else if (std.mem.eql(u8, prop.name, "window-scale")) {
                self.applyWindowScale();
            } else if (std.mem.eql(u8, prop.name, "window-minimized")) {
                self.applyWindowMinimized(self.cache.window_minimized);
            } else if (std.mem.eql(u8, prop.name, "window-maximized")) {
                self.applyWindowMaximized(self.cache.window_maximized);
            }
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

    fn applyWindowScale(self: *App) void {
        const scale = self.cache.window_scale orelse {
            self.applied_window_scale = null;
            self.window_scale_event_seen = true;
            return;
        };
        if (!self.window_scale_event_seen) {
            self.window_scale_event_seen = true;
            if (self.applied_window_scale == scale) return;
        }
        const window = self.window orelse return;
        const video_width = self.player.getPropertyInt64("dwidth") catch return orelse return;
        const video_height = self.player.getPropertyInt64("dheight") catch return orelse return;
        const size = window_bridge.scaledSize(video_width, video_height, scale) orelse return;
        window.setDefaultSize(size.width, size.height);
        self.applied_window_scale = scale;
    }

    fn applyWindowMinimized(self: *App, minimized: bool) void {
        if (self.applied_window_minimized == minimized) return;
        self.applied_window_minimized = minimized;
        const window = self.window orelse return;
        if (minimized) window.minimize() else window.unminimize();
    }

    fn applyWindowMaximized(self: *App, maximized: bool) void {
        if (self.applied_window_maximized == maximized) return;
        self.applied_window_maximized = maximized;
        const window = self.window orelse return;
        if (maximized) window.maximize() else window.unmaximize();
    }

    fn onSurfaceContext(context: ?*anyopaque, ready: bool, detail: []const u8) void {
        const self: *App = @ptrCast(@alignCast(context orelse return));
        self.surface_ready = ready;
        self.pending.release(self.allocator, self.pendingLoader());
        if (ready) {
            self.clearFailure();
        } else {
            self.showContextFailure(detail);
        }
    }

    fn clearFailure(self: *App) void {
        if (self.status_widget) |widget| widget.setVisible(0);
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
