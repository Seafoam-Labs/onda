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
const appearance = @import("controller/appearance.zig");
const cursor_autohide = @import("controller/cursor_autohide.zig");
const feedback = @import("controller/feedback.zig");
const media_filter = @import("controller/media_filter.zig");
const overlay_visibility = @import("controller/overlay_visibility.zig");
const playlist = @import("controller/playlist.zig");
const preferences = @import("controller/preferences.zig");
const settings_model = @import("controller/settings.zig");
const state = @import("controller/state.zig");
const seekbar = @import("controller/seekbar.zig");
const theme_observer = @import("controller/theme_observer.zig");
const tracks = @import("controller/tracks.zig");
const waterline = @import("controller/waterline.zig");
const window_bridge = @import("controller/window_bridge.zig");
const window_sizing = @import("controller/window_sizing.zig");
const events = @import("player/events.zig");
const mpris = @import("mpris.zig");
const player = @import("player/player.zig");
const control_bar = @import("ui/control_bar.zig");
const input = @import("ui/input.zig");
const overlay_style = @import("ui/overlay_style.zig");
const playlist_panel = @import("ui/playlist_panel.zig");
const settings_screen = @import("ui/settings_screen.zig");
const status_overlay = @import("ui/status_overlay.zig");
const seek_line = @import("ui/seek_line.zig");
const surface = @import("ui/surface.zig");
const toast = @import("ui/toast.zig");
const top_bar = @import("ui/top_bar.zig");
const welcome = @import("ui/welcome.zig");
const window_controls = @import("ui/window_controls.zig");

const app_name = "Onda";
/// Lets a file given at launch start before the welcome screen would show.
const welcome_delay_ms: i64 = 300;

const FileChooserMode = enum { open, append };

const AppliedOption = struct {
    name: [:0]const u8,
    previous: ?[:0]u8,
};

pub const App = struct {
    allocator: std.mem.Allocator,
    gtk_app: *gtk.Application,
    style: pearl.Style,
    overlay_style: overlay_style.OverlayStyle,
    gtk_settings: ?*gtk.Settings = null,
    prefer_dark_handler: c_ulong = 0,
    appearance: appearance.Variant = .dark,
    appearance_mode: appearance.ThemeMode = .follow_pearl,
    appearance_palette: ?appearance.Palette = null,
    appearance_reduced_motion: bool = false,
    appearance_native_gtk: bool = false,
    appearance_applied: bool = false,
    theme_observer: theme_observer.ThemeObserver = .{},
    player: player.Player = undefined,
    surface: surface.Surface = undefined,
    offload: ?*gtk.GraphicsOffload = null,
    input: input.Input = undefined,
    top_bar: top_bar.TopBar = .{},
    control_bar: control_bar.ControlBar = .{},
    playlist_panel: playlist_panel.PlaylistPanel = .{},
    playlist_visible: bool = false,
    welcome: welcome.Welcome = .{},
    welcome_after_ms: i64 = 0,
    playback_started: bool = false,
    subtitle_offset: i64 = 0,
    /// Which of `subtitle_visibility` the settings screen turned off.
    hidden_subtitles: [subtitle_visibility.len]bool = @splat(false),
    subtitle_shift: f64 = 0,
    subtitle_pos: f64 = 0,
    resume_options: ?[:0]u8 = null,
    controls_hovered: bool = false,
    panel_hovered: bool = false,
    top_bar_hovered: bool = false,
    compositor_decorates: bool = false,
    /// The buttons the compositor supports, once known.
    window_buttons: ?[*:0]const u8 = null,
    suppressed_press_fullscreen: bool = false,
    visibility: overlay_visibility.Visibility = .{},
    cursor: cursor_autohide.CursorAutohide = .{},
    window: ?*gtk.Window = null,
    window_surface: ?*gdk.Surface = null,
    window_capabilities_handler: c_ulong = 0,
    window_layout_handler: c_ulong = 0,
    window_enter_monitor_handler: c_ulong = 0,
    window_leave_monitor_handler: c_ulong = 0,
    monitor: ?*gdk.Monitor = null,
    monitor_invalidate_handler: c_ulong = 0,
    /// The rate this app wrote to display-fps-override, and whether the
    /// value came from the user instead. The user's value always wins.
    display_fps_applied: ?f64 = null,
    display_fps_from_user: bool = false,
    overlay: ?*gtk.Overlay = null,
    file_chooser: ?*gtk.FileChooserNative = null,
    file_chooser_mode: FileChooserMode = .open,
    status_overlay: status_overlay.StatusOverlay = .{},
    toast: toast.Toast = .{},
    feedback: feedback.Feedback = .{},
    preferences: preferences.Preferences = .{},
    preferences_paths: ?preferences.Paths = null,
    preferences_recovered: bool = false,
    preferences_reset: bool = false,
    preferences_unreadable: bool = false,
    option_issues: std.ArrayList(player.OptionIssue) = .empty,
    option_issues_reported: bool = false,
    settings_screen: settings_screen.SettingsScreen = .{},
    settings_visible: bool = false,
    settings_resume_playback: bool = false,
    stop_resume_id: ?i64 = null,
    stop_resume_index: ?usize = null,
    suppress_pause_feedback_events: u8 = 0,
    context_failed: bool = false,
    awaiting_playback_restart: bool = false,
    seekbar: seekbar.Seekbar = .{},
    seek_latched: bool = false,
    seek_restarted: bool = false,
    seek_tick_source: c_uint = 0,
    mpris: mpris.Mpris = .{},
    cache: state.State = .{},
    applied_window_scale: ?f64 = null,
    window_scale_event_seen: bool = false,
    window_scale_delayed: bool = false,
    fullscreen_layout: bool = false,
    applied_window_minimized: bool = false,
    applied_window_maximized: bool = false,
    min_window_size: window_sizing.Size = .{ .width = 0, .height = 0 },
    applied_video_width: ?i64 = null,
    applied_video_height: ?i64 = null,
    surface_ready: bool = false,
    video_frame_presented: bool = false,
    settling: bool = false,
    settle_resume: bool = false,
    settle_resume_pending: bool = false,
    settle_reconfig_seen: bool = false,
    settle_resize_serial: u32 = 0,
    settle_timeout_source: c_uint = 0,
    settle_idle_source: c_uint = 0,
    pending: pending.Pending = .{},
    ui_initialized: bool = false,
    shutting_down: bool = false,
    idle_inhibit_cookie: c_uint = 0,
    idle_inhibit_unavailable: bool = false,
    remote: bool = false,
    signal_source_id: c_uint = 0,

    pub fn init(self: *App, display: *gdk.Display) !void {
        self.* = .{
            .allocator = std.heap.c_allocator,
            .gtk_app = gtk.Application.new("org.aqueous.Onda", .{ .handles_command_line = true }),
            .style = undefined,
            .overlay_style = undefined,
        };

        // Register before creating the player, theme observer or MPRIS owner.
        // A remote second instance must only forward its command line; it must
        // not create another libmpv client or temporarily own the MPRIS name.
        var register_error: ?*glib.Error = null;
        if (self.gtk_app.as(gio.Application).register(null, &register_error) == 0) {
            if (register_error) |e| e.free();
            self.gtk_app.unref();
            return error.ApplicationRegisterFailed;
        }
        if (register_error) |e| e.free();
        if (self.gtk_app.as(gio.Application).getIsRemote() != 0) {
            self.remote = true;
            return;
        }

        self.style = pearl.Style.init(display);
        self.overlay_style = overlay_style.OverlayStyle.init(display);

        const paths = preferences.Paths.initDefault(self.allocator) catch |err| {
            self.overlay_style.deinit();
            self.style.deinit();
            self.gtk_app.unref();
            return err;
        };
        self.preferences_paths = paths;
        const loaded = preferences.load(self.allocator, paths) catch |err| {
            var cleanup_paths = paths;
            cleanup_paths.deinit(self.allocator);
            self.preferences_paths = null;
            self.overlay_style.deinit();
            self.style.deinit();
            self.gtk_app.unref();
            return err;
        };
        self.preferences = loaded.preferences;
        self.preferences_recovered = loaded.source == .last_good;
        self.preferences_reset = loaded.source == .defaults and loaded.replaced_invalid;
        self.preferences_unreadable = loaded.read_problem != null;
        i18n.initWithLanguage(self.allocator, if (self.preferences.interface.language) |code| code else "");

        var typed_pairs: std.ArrayList(settings_model.MpvOption) = .empty;
        defer settings_model.deinitMpvOptions(self.allocator, &typed_pairs);
        self.preferences.playback.appendOptions(self.allocator, &typed_pairs) catch |err| {
            self.preferences.deinit(self.allocator);
            var cleanup_paths = paths;
            cleanup_paths.deinit(self.allocator);
            self.preferences_paths = null;
            self.overlay_style.deinit();
            self.style.deinit();
            self.gtk_app.unref();
            return err;
        };
        self.preferences.video.appendOptions(self.allocator, &typed_pairs) catch |err| {
            self.preferences.deinit(self.allocator);
            var cleanup_paths = paths;
            cleanup_paths.deinit(self.allocator);
            self.preferences_paths = null;
            self.overlay_style.deinit();
            self.style.deinit();
            self.gtk_app.unref();
            return err;
        };
        self.preferences.audio.appendOptions(self.allocator, &typed_pairs) catch |err| {
            self.preferences.deinit(self.allocator);
            var cleanup_paths = paths;
            cleanup_paths.deinit(self.allocator);
            self.preferences_paths = null;
            self.overlay_style.deinit();
            self.style.deinit();
            self.gtk_app.unref();
            return err;
        };
        self.preferences.subtitles.appendOptions(self.allocator, &typed_pairs) catch |err| {
            self.preferences.deinit(self.allocator);
            var cleanup_paths = paths;
            cleanup_paths.deinit(self.allocator);
            self.preferences_paths = null;
            self.overlay_style.deinit();
            self.style.deinit();
            self.gtk_app.unref();
            return err;
        };
        self.preferences.interface.appendOptions(self.allocator, &typed_pairs) catch |err| {
            self.preferences.deinit(self.allocator);
            var cleanup_paths = paths;
            cleanup_paths.deinit(self.allocator);
            self.preferences_paths = null;
            self.overlay_style.deinit();
            self.style.deinit();
            self.gtk_app.unref();
            return err;
        };

        const extra_count = typed_pairs.items.len + self.preferences.mpv_options.items.len;
        const extra_options = self.allocator.alloc(player.ExtraOption, extra_count) catch |err| {
            self.preferences.deinit(self.allocator);
            var cleanup_paths = paths;
            cleanup_paths.deinit(self.allocator);
            self.preferences_paths = null;
            self.overlay_style.deinit();
            self.style.deinit();
            self.gtk_app.unref();
            return err;
        };
        defer self.allocator.free(extra_options);
        var extra_index: usize = 0;
        for (typed_pairs.items) |pair| {
            extra_options[extra_index] = .{ .name = pair.name, .value = pair.value };
            extra_index += 1;
        }
        for (self.preferences.mpv_options.items) |option| {
            extra_options[extra_index] = .{ .name = option.name, .value = option.value };
            extra_index += 1;
        }

        self.player.init(self.allocator, .{ .context = self, .callback = onPlayerEvent }, paths.mpv_config, extra_options, &self.option_issues) catch |err| {
            self.preferences.deinit(self.allocator);
            var cleanup_paths = paths;
            cleanup_paths.deinit(self.allocator);
            self.preferences_paths = null;
            self.clearOptionIssues();
            self.overlay_style.deinit();
            self.style.deinit();
            self.gtk_app.unref();
            return err;
        };
        errdefer {
            self.cache.deinit(self.allocator);
            self.theme_observer.deinit();
            self.clearOptionIssues();
            self.preferences.deinit(self.allocator);
            if (self.preferences_paths) |*prefs_paths| prefs_paths.deinit(self.allocator);
            self.preferences_paths = null;
            self.player.deinit();
            self.overlay_style.deinit();
            self.style.deinit();
            self.gtk_app.unref();
        }
        try state.observeAll(&self.player);
        self.cache.seed(self.allocator, &self.player);
        self.applied_window_scale = self.cache.window_scale;
        self.applied_window_minimized = self.cache.window_minimized;
        self.applied_window_maximized = self.cache.window_maximized;
        self.gtk_settings = gtk.Settings.getForDisplay(display);
        self.prefer_dark_handler = gobject.Object.signals.notify.connect(
            self.gtk_settings.?.as(gobject.Object),
            *App,
            onSettingsNotify,
            self,
            .{},
        );
        self.theme_observer.init(self.allocator, .{ .context = @ptrCast(self), .changed = onThemeChanged });
        self.syncAppearance();
        _ = gio.Application.signals.activate.connect(self.gtk_app.as(gio.Application), *App, onActivate, self, .{});
        _ = gio.Application.signals.command_line.connect(self.gtk_app.as(gio.Application), *App, onCommandLine, self, .{});
        self.signal_source_id = glibunix.signalAdd(@intCast(@backingInt(std.posix.SIG.TERM)), onSigterm, @ptrCast(self));
        self.mpris.init(self.allocator, &self.cache, self.mprisHandlers());
    }

    pub fn run(self: *App, argc: c_int, argv: [*][*:0]u8) c_int {
        return self.gtk_app.as(gio.Application).run(argc, argv);
    }

    fn clearOptionIssues(self: *App) void {
        for (self.option_issues.items) |*issue| issue.deinit(self.allocator);
        self.option_issues.deinit(self.allocator);
        self.option_issues = .empty;
    }

    pub fn deinit(self: *App) void {
        if (self.remote) {
            self.gtk_app.unref();
            return;
        }
        self.beginTeardown();

        self.mpris.deinit();
        self.player.clearWakeupCallback();
        self.player.invalidateIdles();
        if (self.ui_initialized) self.surface.deinit();
        self.player.terminate();

        if (self.signal_source_id != 0) {
            _ = glib.Source.remove(self.signal_source_id);
            self.signal_source_id = 0;
        }
        if (self.gtk_settings) |settings| {
            if (self.prefer_dark_handler != 0) {
                gobject.signalHandlerDisconnect(settings.as(gobject.Object), self.prefer_dark_handler);
                self.prefer_dark_handler = 0;
            }
            self.gtk_settings = null;
        }
        if (self.ui_initialized) self.input.deinit();
        self.settings_screen.shutdown();
        self.clearWindowControls();
        if (self.window) |window| window.destroy();
        self.window = null;
        self.cache.deinit(self.allocator);
        self.pending.deinit(self.allocator);
        self.clearOptionIssues();
        self.preferences.deinit(self.allocator);
        if (self.preferences_paths) |*paths| paths.deinit(self.allocator);
        self.preferences_paths = null;
        self.overlay_style.deinit();
        self.style.deinit();
        self.gtk_app.unref();
    }

    fn beginTeardown(self: *App) void {
        if (self.shutting_down) return;
        self.shutting_down = true;
        self.cancelSettle();
        self.syncIdleInhibit();
        self.mpris.deinit();
        self.theme_observer.deinit();
        if (self.seek_tick_source != 0) {
            _ = glib.Source.remove(self.seek_tick_source);
            self.seek_tick_source = 0;
        }
        if (self.file_chooser) |dialog| {
            dialog.as(gtk.NativeDialog).hide();
            dialog.unref();
            self.file_chooser = null;
        }
        if (self.ui_initialized) {
            self.restoreSubtitlePos();
            self.hideSubtitles(false);
            self.savePosition();
            self.settings_screen.shutdown();
            self.top_bar.shutdown();
            self.control_bar.shutdown();
            self.playlist_panel.shutdown();
            self.welcome.shutdown();
            self.status_overlay.shutdown();
            self.toast.shutdown();
            self.input.shutdown();
            self.surface.beginShutdown();
        }
        self.player.beginShutdown();
    }

    /// Closing the video output ends a file without sound, and mpv then has no position left to save.
    fn savePosition(self: *App) void {
        const wanted = (self.player.getPropertyFlag("save-position-on-quit") catch null) orelse false;
        if (!wanted) return;
        self.player.command(&.{"write-watch-later-config"}) catch |err| {
            std.log.warn("could not save the position: {s}", .{@errorName(err)});
            return;
        };
        self.player.setPropertyFlag("save-position-on-quit", false) catch {};
    }

    fn requestShutdown(self: *App) void {
        self.beginTeardown();
        self.gtk_app.as(gio.Application).quit();
    }

    fn onActivate(_: *gio.Application, self: *App) callconv(.c) void {
        if (self.shutting_down) return;
        self.showWindow();
    }

    /// Goes by the text color, since a dark theme does not have to set GTK's dark preference.
    fn gtkVariant() appearance.Variant {
        const probe = gtk.Window.new();
        defer probe.destroy();
        var text: gdk.RGBA = undefined;
        probe.as(gtk.Widget).getColor(&text);
        return appearance.fromTextColor(text.f_red, text.f_green, text.f_blue);
    }

    fn syncAppearance(self: *App) void {
        const gtk_variant = gtkVariant();
        const observed_variant = self.theme_observer.variant(gtk_variant);
        const mode = self.preferences.interface.theme;
        const resolved = appearance.resolveTheme(
            mode,
            observed_variant,
            gtk_variant,
            self.theme_observer.publishedPalette(),
            self.theme_observer.reducedMotion(),
        );
        if (self.appearance_applied and
            mode == self.appearance_mode and
            resolved.variant == self.appearance and
            resolved.reduced_motion == self.appearance_reduced_motion and
            resolved.native_gtk == self.appearance_native_gtk and
            appearance.paletteEql(self.appearance_palette, resolved.palette))
        {
            return;
        }
        self.applyAppearance(mode, resolved);
    }

    fn applyAppearance(self: *App, mode: appearance.ThemeMode, resolved: appearance.Resolved) void {
        self.appearance_mode = mode;
        self.appearance_palette = resolved.palette;
        self.appearance_native_gtk = resolved.native_gtk;
        const scope: [:0]const u8 = if (self.appearance_palette != null) "pearl-custom" else appearance.scope(resolved.variant);
        const pearl_palette: pearl.theme.Palette = if (self.appearance_palette) |*stored|
            stored.toPearl()
        else switch (resolved.variant) {
            .dark => pearl.theme.dark,
            .light => pearl.theme.light,
        };
        self.style.setWidgets(!resolved.native_gtk);
        self.style.setPalette(scope, pearl_palette);
        if (self.window) |window| {
            const widget = window.as(gtk.Widget);
            widget.removeCssClass("pearl-dark");
            widget.removeCssClass("pearl-light");
            widget.removeCssClass("pearl-custom");
            if (resolved.reduced_motion) {
                widget.addCssClass("pearl-reduced-motion");
            } else {
                widget.removeCssClass("pearl-reduced-motion");
            }
            self.style.apply(widget);
        }
        self.appearance = resolved.variant;
        self.appearance_reduced_motion = resolved.reduced_motion;
        self.appearance_applied = true;
        self.syncChromeAppearance();
    }

    /// Hands the palette, motion and opacity settings to the parts Onda draws itself.
    fn syncChromeAppearance(self: *App) void {
        if (self.window == null) return;
        const palette = self.currentPalette();
        const colors = seek_line.Colors.fromPalette(palette);
        self.overlay_style.setPalette(self.allocator, palette);
        self.control_bar.setWaveEnabled(self.preferences.interface.seek_wave and !self.appearance_reduced_motion);
        self.syncOpacity();
        self.welcome.setColors(colors);
        self.welcome.setReducedMotion(self.appearance_reduced_motion);
        self.settings_screen.setReducedMotion(self.appearance_reduced_motion);
        self.syncSampleColors();
    }

    fn currentPalette(self: *const App) pearl.theme.Palette {
        return if (self.appearance_palette) |*stored|
            stored.toPearl()
        else switch (self.appearance) {
            .dark => pearl.theme.dark,
            .light => pearl.theme.light,
        };
    }

    /// The settings screen's sample follows the slider before the value is saved.
    fn syncSampleColors(self: *App) void {
        const palette = self.currentPalette();
        const over_video = overlay_style.needsOverVideo(palette, self.overlay_style.sample_opacity);
        const shown = if (over_video) overlay_style.overVideo(palette) else palette;
        self.settings_screen.setSampleColors(seek_line.Colors.fromPalette(shown), over_video);
    }

    /// The welcome screen has its own background instead of the video.
    fn syncOverVideo(self: *App) void {
        const palette = self.currentPalette();
        const percent = self.preferences.interface.controls_opacity;
        const over_video = overlay_style.needsOverVideo(palette, percent) and !self.welcome.hidesVideo();
        const header = if (self.top_bar.header) |bar| bar.as(gtk.Widget) else null;
        const bubble = if (self.control_bar.seek_bubble) |label| label.as(gtk.Widget) else null;
        for ([_]?*gtk.Widget{ header, self.control_bar.root, bubble } ++ self.control_bar.menuPanels()) |widget| {
            if (widget) |bar| overlay_style.setOverVideo(bar, over_video);
        }
        if (self.playlist_panel.root) |panel| overlay_style.setOverVideo(panel, over_video);
        const shown = if (over_video) overlay_style.overVideo(palette) else palette;
        self.control_bar.setColors(seek_line.Colors.fromPalette(shown));
    }

    fn syncOpacity(self: *App) void {
        const percent = self.preferences.interface.controls_opacity;
        self.overlay_style.setOpacity(percent);
        self.syncOverVideo();
        const strip_opacity = @as(f64, @floatFromInt(percent)) / 100;
        self.control_bar.setOpacity(strip_opacity);
        self.welcome.setStripOpacity(strip_opacity);
        // Compositors may blend in linear light, which changes how see-through controls look.
        if (self.offload) |offload| offload.setEnabled(if (percent >= 100) .enabled else .disabled);
        const translucent = percent < 100;
        self.playlist_panel.setInsets(
            .{ .size = self.top_bar.height(), .ends_there = translucent and self.top_bar.shown },
            .{ .size = control_bar.strip_height, .ends_there = translucent and self.control_bar.line.shown },
        );
    }

    fn isFullscreen(self: *const App) bool {
        return if (self.window) |window| window.isFullscreen() != 0 else self.cache.fullscreen;
    }

    fn syncBars(self: *App) void {
        self.syncWindowButtons();
        self.toast.setTopMargin(24 + self.top_bar.height());
    }

    fn onThemeChanged(context: *anyopaque) void {
        const self: *App = @ptrCast(@alignCast(context));
        if (self.shutting_down) return;
        self.syncAppearance();
    }

    fn onSettingsNotify(_: *gobject.Object, pspec: *gobject.ParamSpec, self: *App) callconv(.c) void {
        if (self.shutting_down) return;
        const name = std.mem.span(pspec.f_name orelse return);
        const theme_settings = [_][]const u8{ "gtk-theme-name", "gtk-application-prefer-dark-theme", "gtk-interface-color-scheme" };
        for (theme_settings) |setting| {
            if (std.mem.eql(u8, name, setting)) return self.syncAppearance();
        }
    }

    fn onCommandLine(_: *gio.Application, command_line: *gio.ApplicationCommandLine, self: *App) callconv(.c) c_int {
        if (self.shutting_down) return 1;
        var argc: c_int = 0;
        const raw_args = command_line.getArguments(&argc);
        defer glib.strfreev(@ptrCast(raw_args));

        const arg_count: usize = @intCast(argc);
        const args = self.allocator.alloc([]const u8, arg_count) catch return 1;
        defer self.allocator.free(args);
        for (raw_args[0..arg_count], 0..) |arg, index| {
            args[index] = std.mem.span(arg);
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
        if (self.shutting_down) return;
        if (self.window) |window| {
            window.present();
            return;
        }

        const window = gtk.ApplicationWindow.new(self.gtk_app).as(gtk.Window);
        window.setTitle(app_name);
        window.setDefaultSize(800, 450);
        self.style.apply(window.as(gtk.Widget));
        if (self.appearance_reduced_motion) window.as(gtk.Widget).addCssClass("pearl-reduced-motion");
        self.compositor_decorates = window_controls.compositorDecorates(window.as(gtk.Widget).getDisplay());
        if (!self.compositor_decorates) {
            // Keeps GTK from adding a title bar above the video.
            const placeholder = gtk.Box.new(.horizontal, 0).as(gtk.Widget);
            placeholder.setVisible(0);
            window.setTitlebar(placeholder);
        }
        _ = gobject.Object.signals.notify.connect(window.as(gobject.Object), *App, onWindowNotify, self, .{});
        _ = gtk.Widget.signals.realize.connect(window.as(gtk.Widget), *App, onWindowRealize, self, .{});
        _ = gtk.Widget.signals.unrealize.connect(window.as(gtk.Widget), *App, onWindowUnrealize, self, .{});
        _ = gtk.Widget.signals.destroy.connect(window.as(gtk.Widget), *App, onWindowDestroy, self, .{});
        _ = gtk.Window.signals.close_request.connect(window, *App, onCloseRequest, self, .{});

        const overlay = gtk.Overlay.new();
        overlay.as(gtk.Widget).addCssClass("onda-overlay");
        // The hidden bars slide out of the window, not over its shadow.
        overlay.as(gtk.Widget).setOverflow(.hidden);
        const area = self.surface.init(&self.player, .{ .context = self, .callback = onSurfaceContext });
        self.surface.frame_handler = .{ .context = @ptrCast(self), .callback = onSurfaceFrame };
        self.video_frame_presented = false;
        self.input.init(self.allocator, &self.player, window, area);
        self.input.setActivityHandler(.{ .context = @ptrCast(self), .callback = onInputActivity });
        self.input.setPointerActivityHandler(.{ .context = @ptrCast(self), .callback = onInputPointerActivity });
        self.input.setReservedHandler(.{ .context = @ptrCast(self), .callback = onReservedAction });
        // Settings consumes Escape through its own focus subtree; the window
        // controller keeps Escape working when focus moves to the video or the
        // fullscreen top bar.
        const settings_escape = gtk.EventControllerKey.new();
        settings_escape.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.EventControllerKey.signals.key_pressed.connect(settings_escape, *App, onWindowKeyPressed, self, .{});
        window.as(gtk.Widget).addController(settings_escape.as(gtk.EventController));
        // Lets the compositor show the video without GTK drawing it again.
        const offload = gtk.GraphicsOffload.new(area.as(gtk.Widget));
        offload.setBlackBackground(1);
        self.offload = offload;
        overlay.setChild(offload.as(gtk.Widget));
        self.welcome.init(overlay, .{
            .context = @ptrCast(self),
            .open_file = onOpenFileAction,
            .settled = onWelcomeSettled,
            .video_hidden_changed = onWelcomeVideoHiddenChanged,
        });
        const bar_widget = self.control_bar.init(self.allocator, self.controlBarHandlers());
        const bar_motion = gtk.EventControllerMotion.new();
        bar_motion.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.EventControllerMotion.signals.enter.connect(bar_motion, *App, onControlsEnter, self, .{});
        _ = gtk.EventControllerMotion.signals.motion.connect(bar_motion, *App, onControlsMotion, self, .{});
        _ = gtk.EventControllerMotion.signals.leave.connect(bar_motion, *App, onControlsLeave, self, .{});
        bar_widget.addController(bar_motion.as(gtk.EventController));
        const panel_widget = self.playlist_panel.init(self.allocator, self.playlistPanelHandlers());
        const panel_motion = gtk.EventControllerMotion.new();
        panel_motion.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.EventControllerMotion.signals.enter.connect(panel_motion, *App, onPanelEnter, self, .{});
        _ = gtk.EventControllerMotion.signals.motion.connect(panel_motion, *App, onPanelMotion, self, .{});
        _ = gtk.EventControllerMotion.signals.leave.connect(panel_motion, *App, onPanelLeave, self, .{});
        panel_widget.addController(panel_motion.as(gtk.EventController));
        overlay.addOverlay(panel_widget);
        overlay.setMeasureOverlay(panel_widget, 0);
        overlay.addOverlay(bar_widget);
        if (self.control_bar.seek_bubble) |bubble| overlay.addOverlay(bubble.as(gtk.Widget));
        for (self.control_bar.menuPanels()) |panel| overlay.addOverlay(panel.?);
        var initial_effective = settings_model.loadEffective(self.allocator, &self.player, .{
            .start_paused = self.preferences.playback.start_paused,
            .start_fullscreen = self.preferences.interface.start_fullscreen,
        });
        defer initial_effective.deinit(self.allocator);
        self.settings_screen.init(
            self.allocator,
            self.settingsScreenHandlers(),
            &self.preferences,
            &initial_effective,
        );
        self.settings_screen.offerWindowButtons(self.compositor_decorates);
        if (self.settings_screen.root) |settings_widget| {
            overlay.addOverlay(settings_widget);
            overlay.setMeasureOverlay(settings_widget, 0);
        }
        const top_bar_widget = self.top_bar.init(self.topBarHandlers());
        self.attachTopBarHover(top_bar_widget);
        overlay.addOverlay(top_bar_widget);
        overlay.setMeasureOverlay(top_bar_widget, 0);
        self.status_overlay.init(overlay);
        self.toast.init(overlay);
        const pointer_motion = gtk.EventControllerMotion.new();
        pointer_motion.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.EventControllerMotion.signals.motion.connect(pointer_motion, *App, onOverlayPointerMotion, self, .{});
        overlay.as(gtk.Widget).addController(pointer_motion.as(gtk.EventController));
        const pointer_click = gtk.GestureClick.new();
        pointer_click.as(gtk.GestureSingle).setButton(0);
        pointer_click.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.GestureClick.signals.pressed.connect(pointer_click, *App, onOverlayPointerPressed, self, .{});
        _ = gtk.GestureClick.signals.released.connect(pointer_click, *App, onOverlayPointerReleased, self, .{});
        overlay.as(gtk.Widget).addController(pointer_click.as(gtk.EventController));
        const drop = gtk.DropTarget.new(0, gdk.DragAction.flags_copy);
        var drop_types = [_]usize{ gio.File.getGObjectType(), gdk.FileList.getGObjectType() };
        drop.setGtypes(&drop_types, drop_types.len);
        _ = gtk.DropTarget.signals.drop.connect(drop, *App, onDrop, self, .{});
        overlay.as(gtk.Widget).addController(drop.as(gtk.EventController));
        window.setChild(overlay.as(gtk.Widget));

        self.window = window;
        self.overlay = overlay;
        self.syncChromeAppearance();
        self.welcome_after_ms = monotonicMs() + welcome_delay_ms;
        self.visibility = overlay_visibility.Visibility.init(monotonicMs(), overlay_visibility.default_idle_timeout_ms);
        self.cursor = cursor_autohide.CursorAutohide.init(
            monotonicMs(),
            cursor_autohide.parsePolicy(self.cache.cursor_autohide),
            self.cache.cursor_autohide_fs_only,
        );
        self.applyControlsVisibility();
        self.ui_initialized = true;
        self.top_bar.setTitle(app_name);
        self.playlist_panel.setCount(self.cache.playlist.count);
        self.playlist_panel.setEntries(&self.cache.playlist);
        self.playlist_panel.setVisible(self.playlist_visible);
        self.top_bar.setPlaylistOpen(self.playlist_visible);
        self.control_bar.updateTracks(&self.cache.tracks);
        self.feedback.resetBaseline(self.feedbackSnapshot());
        self.seek_tick_source = glib.timeoutAdd(@intCast(seekbar.tick_poll_ms), onSeekTick, @ptrCast(self));
        window.present();
        window.setFocus(area.as(gtk.Widget));
        _ = area.as(gtk.Widget).grabFocus();
        self.updateMinimumWindowSize();
        self.applyVideoSizing();
        self.updateControls();
        self.syncCursor(monotonicMs());
        if (self.cache.fullscreen) window.fullscreen();
        if (self.cache.window_maximized) window.maximize();
        if (self.cache.window_minimized) window.minimize();
        self.reportPreferencesNotices();
    }

    fn reportPreferencesNotices(self: *App) void {
        if (!self.ui_initialized) return;
        const reset = self.preferences_reset;
        const recovered = self.preferences_recovered;
        const unreadable = self.preferences_unreadable;
        self.preferences_reset = false;
        self.preferences_recovered = false;
        self.preferences_unreadable = false;
        if (self.option_issues.items.len > 0 and !self.option_issues_reported) {
            self.option_issues_reported = true;
            const issue = self.option_issues.items[0];
            var buffer: [768]u8 = undefined;
            const template: [:0]const u8 = if (unreadable)
                i18n.tr("Preferences could not be read; option '{option}' rejected: {error}")
            else if (reset)
                i18n.tr("Preferences reset; option '{option}' rejected: {error}")
            else if (recovered)
                i18n.tr("Preferences recovered; option '{option}' rejected: {error}")
            else
                i18n.tr("Option '{option}' rejected: {error}");
            const text = i18n.render(
                &buffer,
                template,
                &.{ .{ .name = "option", .value = issue.name }, .{ .name = "error", .value = issue.detail } },
            ) catch i18n.tr("An option was rejected.");
            self.toast.show(text, monotonicMs());
            return;
        }
        if (reset) {
            self.toast.show(
                if (unreadable)
                    i18n.tr("Preferences could not be read; using defaults")
                else
                    i18n.tr("Preferences reset to defaults due to invalid configuration"),
                monotonicMs(),
            );
            return;
        }
        if (recovered) {
            self.toast.show(
                if (unreadable)
                    i18n.tr("Preferences could not be read; using the last saved copy")
                else
                    i18n.tr("Preferences recovered from last saved copy"),
                monotonicMs(),
            );
        }
    }

    fn monotonicMs() i64 {
        return @divTrunc(glib.getMonotonicTime(), 1000);
    }

    fn onSeekTick(data: ?*anyopaque) callconv(.c) c_int {
        const self: *App = @ptrCast(@alignCast(data orelse return 0));
        if (self.shutting_down) return @intFromBool(glib.SOURCE_REMOVE);
        const now_ms = monotonicMs();
        if (!self.seek_latched and self.seekbar.tick(now_ms)) {
            self.control_bar.updateSeekView(self.seekbar.view());
        }
        if (self.visibility.tick(now_ms, self.seekbar.dragging or self.control_bar.menuOpen() or self.tabInBars())) self.applyControlsVisibility();
        self.toast.tick(now_ms);
        self.control_bar.tick(now_ms);
        self.syncWelcome(now_ms);
        if (self.overlay) |overlay| {
            const widget = overlay.as(gtk.Widget);
            self.control_bar.fitWidth(widget.getWidth());
            self.control_bar.fitMenus(widget.getHeight());
            self.settings_screen.fit(widget.getWidth(), widget.getHeight());
        }
        self.syncSubtitleShift();
        self.applyDelayedSize();
        self.syncCursor(now_ms);
        return @intFromBool(glib.SOURCE_CONTINUE);
    }

    /// Keeps subtitles clear of the visible controls. The margin moves plain text at
    /// the top as well; styled and image subtitles only follow `sub-pos`.
    fn syncSubtitleShift(self: *App) void {
        // mpv redraws for this, which would hold up the first frame.
        if (!self.playback_started or self.awaiting_playback_restart) return;
        const height: f64 = @floatFromInt(self.surface.area.as(gtk.Widget).getHeight());
        const covered = self.control_bar.line.shown and !self.settings_visible;
        const kind = if (covered) self.cache.tracks.shownSubtitle() else null;
        const strip: f64 = control_bar.strip_height;
        self.setSubtitleOffset(if (kind == .plain) waterline.subtitleOffset(strip, height) else 0);
        self.setSubtitleShift(if (kind == .styled or kind == .image) waterline.subtitleShift(strip, height) else 0);
    }

    /// The user can set the offset too, so this adds to their value instead of replacing it.
    fn setSubtitleOffset(self: *App, offset: i64) void {
        if (offset == self.subtitle_offset) return;
        self.player.addToProperty("sub-margin-y-offset", @floatFromInt(offset - self.subtitle_offset)) catch |err| {
            std.log.warn("could not move subtitles: {s}", .{@errorName(err)});
            return;
        };
        self.subtitle_offset = offset;
    }

    const subtitle_visibility = [_][:0]const u8{ "sub-visibility", "secondary-sub-visibility" };

    /// Subtitles would show through the settings screen, behind its text.
    fn hideSubtitles(self: *App, hide: bool) void {
        for (subtitle_visibility, &self.hidden_subtitles) |name, *hidden| {
            if (hidden.* == hide) continue;
            if (hide and !((self.player.getPropertyFlag(name) catch null) orelse false)) continue;
            self.player.setPropertyFlag(name, !hide) catch |err| {
                std.log.warn("could not change subtitle visibility: {s}", .{@errorName(err)});
                continue;
            };
            hidden.* = hide;
        }
    }

    /// Adds to the user's value as well.
    fn setSubtitleShift(self: *App, wanted: f64) void {
        if (wanted == self.subtitle_shift) return;
        // Read only at the start, as reading waits for mpv.
        const current = if (self.subtitle_shift != 0) self.subtitle_pos else self.readSubtitlePos() orelse return;
        const own = current + self.subtitle_shift;
        const shift = @min(wanted, own);
        if (shift == self.subtitle_shift) return;
        self.keepShiftOutOfResume(shift != 0);
        self.player.addToProperty("sub-pos", self.subtitle_shift - shift) catch |err| {
            std.log.warn("could not move subtitles: {s}", .{@errorName(err)});
            self.keepShiftOutOfResume(self.subtitle_shift != 0);
            return;
        };
        self.subtitle_shift = shift;
        self.subtitle_pos = own - shift;
    }

    fn readSubtitlePos(self: *App) ?f64 {
        self.player.finishCommands();
        return self.player.getPropertyDouble("sub-pos") catch null;
    }

    /// For when mpv can read or save the position next.
    fn restoreSubtitlePos(self: *App) void {
        self.setSubtitleShift(0);
        self.player.finishCommands();
    }

    /// mpv saves `sub-pos` with the position to resume a file from.
    fn keepShiftOutOfResume(self: *App, shifted: bool) void {
        if (shifted) {
            if (self.resume_options != null) return;
            self.resume_options = self.player.getPropertyString("watch-later-options") catch null;
            if (self.resume_options == null) return;
            self.player.command(&.{ "change-list", "watch-later-options", "remove", "sub-pos" }) catch {};
        } else if (self.resume_options) |options| {
            self.player.setPropertyString("watch-later-options", options) catch {};
            self.allocator.free(options);
            self.resume_options = null;
        }
    }

    /// A resumed file can bring its own `sub-pos`, which replaces the shifted one.
    fn adoptResumedSubtitlePos(self: *App) void {
        if (self.subtitle_shift == 0) return;
        const current = self.readSubtitlePos() orelse return;
        if (@abs(current - self.subtitle_pos) < 0.001) return;
        self.keepShiftOutOfResume(false);
        self.subtitle_shift = 0;
    }

    fn syncWelcome(self: *App, now_ms: i64) void {
        const idle = self.cache.idle_active and !self.cache.loading and !self.status_overlay.failed();
        if (idle and !self.welcome.shown and now_ms < self.welcome_after_ms) return;
        const queued = self.cache.playlist.entries.items.len > 0;
        if (self.welcome.shown == idle and self.welcome.queued == queued) return;
        self.welcome.setQueued(queued);
        // The first screen is there at once; later ones rise from the strip.
        self.welcome.setShown(idle, self.playback_started);
        if (self.welcome.covering()) self.control_bar.setSubmerged(true);
        self.showControlsActivity();
        self.applyControlsVisibility();
    }

    fn onWelcomeVideoHiddenChanged(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.syncOverVideo();
    }

    fn onWelcomeSettled(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.control_bar.setSubmerged(false);
        self.syncOverVideo();
    }

    fn syncTitle(self: *App) void {
        const window = self.window orelse return;
        // Between files the title is unset; keep the last one until the next loads.
        const raw: [:0]const u8 = if (self.cache.idle_active) app_name else self.cache.media_title orelse return;
        const text = glib.utf8MakeValid(raw.ptr, @intCast(raw.len));
        defer glib.free(@ptrCast(text));
        window.setTitle(text);
        self.top_bar.setTitle(text);
    }

    fn onInputActivity(context: ?*anyopaque) void {
        const self: *App = @ptrCast(@alignCast(context orelse return));
        self.showControlsActivity();
    }

    fn onInputPointerActivity(context: ?*anyopaque) void {
        const self: *App = @ptrCast(@alignCast(context orelse return));
        self.showPointerActivity();
    }

    fn onControlsEnter(_: *gtk.EventControllerMotion, _: f64, _: f64, self: *App) callconv(.c) void {
        self.setControlsHovered(true);
    }

    fn onControlsMotion(_: *gtk.EventControllerMotion, _: f64, _: f64, self: *App) callconv(.c) void {
        self.setControlsHovered(true);
    }

    fn onOverlayPointerMotion(controller: *gtk.EventControllerMotion, _: f64, _: f64, self: *App) callconv(.c) void {
        if (!self.control_bar.pointerSuppressed()) return;
        // GTK's post-layout motion event is synthesized with GDK_CURRENT_TIME
        // (0) to refresh pointer focus after widget geometry changes. Only a
        // real pointer event (nonzero timestamp) should re-arm the controls.
        if (controller.as(gtk.EventController).getCurrentEventTime() == 0) return;
        self.setPointerSuppressed(false);
    }

    fn setPointerSuppressed(self: *App, suppressed: bool) void {
        self.control_bar.setPointerSuppressed(suppressed);
        self.playlist_panel.setPointerSuppressed(suppressed);
        self.top_bar.setPointerSuppressed(suppressed);
    }

    fn onOverlayPointerPressed(gesture: *gtk.GestureClick, _: c_int, x: f64, y: f64, self: *App) callconv(.c) void {
        self.suppressed_press_fullscreen = false;
        const overlay_widget = if (self.overlay) |overlay| overlay.as(gtk.Widget) else return;
        if (!self.control_bar.pointerSuppressed()) {
            if (self.control_bar.menuOpen()) self.closeMenusFrom(gesture, overlay_widget.pick(x, y, .{}));
            return;
        }
        const button = gesture.as(gtk.GestureSingle).getCurrentButton();
        self.suppressed_press_fullscreen = button == 1 and self.control_bar.fullscreenContains(overlay_widget, x, y);
        _ = gesture.as(gtk.Gesture).setState(.claimed);
    }

    /// A press outside an open menu closes it, and does nothing else on the video.
    fn closeMenusFrom(self: *App, gesture: *gtk.GestureClick, target: ?*gtk.Widget) void {
        if (target) |widget| if (self.control_bar.menuContains(widget)) return;
        self.control_bar.closeMenus();
        if (target == null or target == self.surface.area.as(gtk.Widget)) _ = gesture.as(gtk.Gesture).setState(.claimed);
    }

    fn onOverlayPointerReleased(_: *gtk.GestureClick, _: c_int, x: f64, y: f64, self: *App) callconv(.c) void {
        if (!self.suppressed_press_fullscreen) return;
        self.suppressed_press_fullscreen = false;
        if (self.shutting_down or !self.ui_initialized) return;
        const overlay_widget = if (self.overlay) |overlay| overlay.as(gtk.Widget) else return;
        if (self.control_bar.fullscreenContains(overlay_widget, x, y)) {
            self.runCommand(&.{ "cycle", "fullscreen" });
        }
    }

    fn onControlsLeave(_: *gtk.EventControllerMotion, self: *App) callconv(.c) void {
        self.setControlsHovered(false);
    }

    fn onPanelEnter(_: *gtk.EventControllerMotion, _: f64, _: f64, self: *App) callconv(.c) void {
        self.setPanelHovered(true);
    }

    fn onPanelMotion(_: *gtk.EventControllerMotion, _: f64, _: f64, self: *App) callconv(.c) void {
        self.setPanelHovered(true);
    }

    fn onPanelLeave(_: *gtk.EventControllerMotion, self: *App) callconv(.c) void {
        self.setPanelHovered(false);
    }

    fn attachTopBarHover(self: *App, widget: *gtk.Widget) void {
        const motion = gtk.EventControllerMotion.new();
        motion.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.EventControllerMotion.signals.enter.connect(motion, *App, onTopBarEnter, self, .{});
        _ = gtk.EventControllerMotion.signals.motion.connect(motion, *App, onTopBarMotion, self, .{});
        _ = gtk.EventControllerMotion.signals.leave.connect(motion, *App, onTopBarLeave, self, .{});
        widget.addController(motion.as(gtk.EventController));
    }

    fn onTopBarEnter(_: *gtk.EventControllerMotion, _: f64, _: f64, self: *App) callconv(.c) void {
        self.setTopBarHovered(true);
    }

    fn onTopBarMotion(_: *gtk.EventControllerMotion, _: f64, _: f64, self: *App) callconv(.c) void {
        self.setTopBarHovered(true);
    }

    fn onTopBarLeave(_: *gtk.EventControllerMotion, self: *App) callconv(.c) void {
        self.setTopBarHovered(false);
    }

    fn setTopBarHovered(self: *App, over: bool) void {
        self.top_bar_hovered = over;
        self.refreshPointerOverControls();
    }

    fn setControlsHovered(self: *App, over: bool) void {
        self.controls_hovered = over;
        self.refreshPointerOverControls();
    }

    fn setPanelHovered(self: *App, over: bool) void {
        self.panel_hovered = over;
        self.refreshPointerOverControls();
    }

    fn refreshPointerOverControls(self: *App) void {
        if (self.shutting_down) return;
        const now_ms = monotonicMs();
        self.cursor.pointerActivity(now_ms);
        const over = self.controls_hovered or self.panel_hovered or self.top_bar_hovered;
        if (self.visibility.setPointerOverControls(over, now_ms)) self.applyControlsVisibility();
        self.syncCursor(now_ms);
    }

    fn showControlsActivity(self: *App) void {
        if (self.shutting_down) return;
        if (self.visibility.activity(monotonicMs())) self.applyControlsVisibility();
    }

    fn showPointerActivity(self: *App) void {
        if (self.shutting_down) return;
        const now_ms = monotonicMs();
        self.cursor.pointerActivity(now_ms);
        self.syncCursor(now_ms);
    }

    fn syncCursor(self: *App, now_ms: i64) void {
        if (self.shutting_down or self.window == null or !self.ui_initialized) return;
        const context: cursor_autohide.Context = .{
            .fullscreen = self.cache.fullscreen,
            .hold_visible = self.visibility.pointer_over_controls or self.seekbar.dragging or self.control_bar.menuOpen() or self.settings_visible or self.welcome.shown,
        };
        if (self.cursor.sync(now_ms, context)) self.applyCursorVisibility();
    }

    fn applyCursorVisibility(self: *App) void {
        if (self.shutting_down or self.window == null or !self.ui_initialized) return;
        const area = self.surface.area.as(gtk.Widget);
        if (self.cursor.visible) {
            area.setCursorFromName(null);
        } else {
            area.setCursorFromName("none");
        }
    }

    fn applyControlsVisibility(self: *App) void {
        const root = self.control_bar.root orelse return;
        self.syncBars();
        const awake = !self.settings_visible and (self.visibility.visible or self.welcome.shown);
        self.top_bar.setShown(awake);
        // With an empty playlist the controls have nothing to act on.
        const visible = awake and !(self.welcome.shown and self.welcome.queued != true);
        self.control_bar.setShown(visible);
        self.syncOpacity();
        if (visible) {
            root.removeCssClass("onda-controls-hidden");
            root.setCanTarget(1);
            root.setCanFocus(1);
        } else {
            self.control_bar.closeMenus();
            root.addCssClass("onda-controls-hidden");
            root.setCanTarget(0);
            root.setCanFocus(0);
            // The welcome screen and the playlist keep their own keyboard focus.
            const in_playlist = if (self.playlist_panel.root) |panel| self.playlist_visible and self.focusWithin(panel) else false;
            if (!self.settings_visible and !in_playlist and (!self.welcome.shown or self.focusWithin(root))) {
                const area = self.surface.area.as(gtk.Widget);
                if (area.hasFocus() == 0) _ = area.grabFocus();
            }
        }
    }

    fn tabInBars(self: *App) bool {
        if (!self.input.tab_browsing) return false;
        const header = if (self.top_bar.header) |bar| bar.as(gtk.Widget) else null;
        for ([_]?*gtk.Widget{ header, self.control_bar.root }) |bar| {
            if (self.focusWithin(bar orelse continue)) return true;
        }
        return false;
    }

    fn focusWithin(self: *App, ancestor: *gtk.Widget) bool {
        const window = self.window orelse return false;
        const focused = window.as(gtk.Root).getFocus() orelse return false;
        return focused.isAncestor(ancestor) != 0;
    }

    fn playbackWantsAwake(self: *const App) bool {
        return !self.shutting_down and
            self.cache.filename != null and
            !self.cache.pause and
            !self.cache.idle_active and
            !self.cache.eof_reached;
    }

    fn syncIdleInhibit(self: *App) void {
        if (self.playbackWantsAwake()) {
            if (self.idle_inhibit_cookie == 0 and !self.idle_inhibit_unavailable) {
                self.idle_inhibit_cookie = gtk.Application.inhibit(
                    self.gtk_app,
                    self.window,
                    .{ .idle = true },
                    i18n.tr("Playing video").ptr,
                );
                if (self.idle_inhibit_cookie == 0) {
                    self.idle_inhibit_unavailable = true;
                    std.log.info("could not inhibit the session idle timer", .{});
                }
            }
        } else {
            if (self.idle_inhibit_cookie != 0) {
                gtk.Application.uninhibit(self.gtk_app, self.idle_inhibit_cookie);
                self.idle_inhibit_cookie = 0;
            }
            self.idle_inhibit_unavailable = false;
        }
    }

    fn updateControls(self: *App) void {
        if (!self.ui_initialized) return;
        if (!self.seek_latched) {
            if (self.seekbar.sync(self.cache.time_pos, self.cache.duration, self.cache.seekable, self.cache.eof_reached, monotonicMs())) {
                self.control_bar.updateSeekView(self.seekbar.view());
            }
        }
        self.control_bar.setTransport(!self.cache.pause and !self.cache.idle_active);
        self.surface.setActive(!self.cache.pause and
            !self.cache.idle_active and
            !self.cache.eof_reached and
            self.cache.video_display_width != null);
        self.control_bar.setVolume(self.cache.volume, self.cache.mute);
        self.control_bar.setFullscreen(self.cache.fullscreen);
        self.syncIdleInhibit();
    }

    fn controlBarHandlers(self: *App) control_bar.Handlers {
        return .{
            .context = @ptrCast(self),
            .previous = onPreviousAction,
            .play_pause = onPlayPauseAction,
            .next = onNextAction,
            .stop = onStopAction,
            .mute = onMuteAction,
            .fullscreen = onFullscreenAction,
            .track_selected = onTrackSelectedAction,
            .menu_toggled = onMenuToggledAction,
            .volume_changed = onVolumeChangedAction,
            .seek_pressed = onSeekPressedAction,
            .seek_dragged = onSeekDraggedAction,
            .seek_released = onSeekReleasedAction,
            .seek_cancelled = onSeekCancelledAction,
        };
    }

    fn actionApp(context: *anyopaque) ?*App {
        const self: *App = @ptrCast(@alignCast(context));
        if (self.shutting_down) return null;
        return self;
    }

    /// An open menu takes the keys, so the arrows move in it instead of seeking.
    fn onMenuToggledAction(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        const open = self.control_bar.menuOpen();
        self.input.setKeyForwardingEnabled(!open and !self.settings_visible);
        if (open) return;
        for (self.control_bar.menuPanels()) |panel| {
            if (self.focusWithin(panel orelse continue)) _ = self.surface.area.as(gtk.Widget).grabFocus();
        }
    }

    fn onPreviousAction(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.runCommand(&.{"playlist-prev"});
    }

    fn onPlayPauseAction(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.togglePlayback();
    }

    fn togglePlayback(self: *App) void {
        if (self.cache.idle_active) {
            self.playFromIdle();
        } else {
            self.runCommand(&.{ "cycle", "pause" });
        }
    }

    fn playFromIdle(self: *App) void {
        if (self.cache.playlist.entries.items.len == 0) return;
        const index = self.stopResumeIndex() orelse 0;
        var index_buffer: [24]u8 = undefined;
        const text = formatZ(&index_buffer, "{d}", .{index}) orelse return;
        if (self.cache.pause) self.runCommand(&.{ "set", "pause", "no" });
        self.runCommand(&.{ "playlist-play-index", text });
    }

    fn onNextAction(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.runCommand(&.{"playlist-next"});
    }

    fn onStopAction(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.stopPlayback();
    }

    fn stopPlayback(self: *App) void {
        self.rememberStopResume();
        // Stop deselects the tracks, which is not worth a toast.
        self.feedback.endFile(self.feedbackSnapshot());
        self.runCommand(&.{ "stop", "keep-playlist" });
    }

    fn rememberStopResume(self: *App) void {
        const index = self.cache.playlist.activeIndex() orelse return;
        const entry = &self.cache.playlist.entries.items[index];
        self.stop_resume_id = entry.id;
        self.stop_resume_index = index;
    }

    fn stopResumeIndex(self: *App) ?usize {
        const entries = self.cache.playlist.entries.items;
        if (self.stop_resume_id) |id| return playlist.Mirror.indexOfId(entries, id);
        const index = self.stop_resume_index orelse return null;
        if (index < entries.len) return index;
        return null;
    }

    fn onMuteAction(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.runCommand(&.{ "cycle", "mute" });
    }

    fn onFullscreenAction(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.runCommand(&.{ "cycle", "fullscreen" });
    }

    fn onReservedAction(context: ?*anyopaque, action: input.ReservedAction) void {
        const self: *App = @ptrCast(@alignCast(context orelse return));
        if (self.shutting_down) return;
        switch (action) {
            .quit => {
                self.restoreSubtitlePos();
                self.hideSubtitles(false);
                self.runCommand(&.{"quit"});
            },
            .open => self.openFileChooser(.open),
            .preferences => self.setSettingsVisible(!self.settings_visible),
        }
    }

    fn mprisHandlers(self: *App) mpris.Handlers {
        return .{
            .context = @ptrCast(self),
            .action = onMprisAction,
        };
    }

    fn onMprisAction(context: ?*anyopaque, action: mpris.Action) void {
        const raw = context orelse return;
        const self = actionApp(raw) orelse return;
        switch (action) {
            .next => self.runCommand(&.{"playlist-next"}),
            .previous => self.runCommand(&.{"playlist-prev"}),
            .pause => {
                self.clearSettingsResumeIntent();
                self.runCommand(&.{ "set", "pause", "yes" });
            },
            .play_pause => {
                self.clearSettingsResumeIntent();
                self.togglePlayback();
            },
            .stop => {
                self.clearSettingsResumeIntent();
                self.stopPlayback();
            },
            .play => {
                self.clearSettingsResumeIntent();
                if (self.cache.idle_active) {
                    self.playFromIdle();
                } else if (self.cache.pause) {
                    self.runCommand(&.{ "set", "pause", "no" });
                }
            },
            .seek_relative => |offset_us| {
                if (offset_us == 0) return;
                const seconds = @as(f64, @floatFromInt(offset_us)) / 1_000_000.0;
                var buffer: [64]u8 = undefined;
                const text = formatZ(&buffer, "{d:.6}", .{seconds}) orelse return;
                self.runCommand(&.{ "seek", text, "relative" });
            },
            .set_position => |request| {
                if (request.position_us < 0) return;
                var track_buffer: [96]u8 = undefined;
                const current_track = mpris.currentTrackId(&track_buffer, &self.cache) orelse return;
                if (!std.mem.eql(u8, request.track_id, current_track)) return;
                const seconds = @as(f64, @floatFromInt(request.position_us)) / 1_000_000.0;
                var buffer: [64]u8 = undefined;
                const text = formatZ(&buffer, "{d:.6}", .{seconds}) orelse return;
                self.runCommand(&.{ "seek", text, "absolute" });
            },
            .open_uri => |uri| {
                if (uri.len == 0) return;
                const file = self.allocator.dupeSentinel(u8, uri, 0) catch return;
                defer self.allocator.free(file);
                var files = [_][:0]const u8{file};
                self.pending.accept(self.allocator, &files, self.pendingLoader()) catch |err| {
                    std.log.err("failed to queue MPRIS URI: {s}", .{@errorName(err)});
                    self.showToastFormatted(i18n.tr("Open failed: {error}"), @errorName(err));
                };
            },
            .set_volume => |volume| {
                if (!std.math.isFinite(volume)) return;
                const percent = @max(0, volume * 100.0);
                var buffer: [64]u8 = undefined;
                const text = formatZ(&buffer, "{d:.2}", .{percent}) orelse return;
                if (self.cache.mute and percent > 0) {
                    self.runCommand(&.{ "set", "mute", "no" });
                }
                self.runCommand(&.{ "set", "volume", text });
            },
            .set_rate => |rate| {
                if (!std.math.isFinite(rate) or rate <= 0) return;
                var buffer: [64]u8 = undefined;
                const text = formatZ(&buffer, "{d:.6}", .{rate}) orelse return;
                self.runCommand(&.{ "set", "speed", text });
            },
            .set_loop_status => |loop_status| switch (loop_status) {
                .none => {
                    self.runCommand(&.{ "set", "loop-file", "no" });
                    self.runCommand(&.{ "set", "loop-playlist", "no" });
                },
                .track => {
                    self.runCommand(&.{ "set", "loop-file", "inf" });
                    self.runCommand(&.{ "set", "loop-playlist", "no" });
                },
                .playlist => {
                    self.runCommand(&.{ "set", "loop-playlist", "inf" });
                    self.runCommand(&.{ "set", "loop-file", "no" });
                },
            },
            .set_shuffle => |shuffle| {
                if (self.cache.shuffle == shuffle) return;
                if (shuffle) {
                    self.runCommand(&.{ "set", "shuffle", "yes" });
                    self.runCommand(&.{"playlist-shuffle"});
                } else {
                    self.runCommand(&.{ "set", "shuffle", "no" });
                }
            },
            .set_fullscreen => |fullscreen| {
                self.runCommand(&.{ "set", "fullscreen", if (fullscreen) "yes" else "no" });
            },
            .raise => self.showWindow(),
            .quit => self.gtk_app.as(gio.Application).quit(),
        }
    }

    fn topBarHandlers(self: *App) top_bar.Handlers {
        return .{
            .context = @ptrCast(self),
            .open_file = onOpenFileAction,
            .playlist_toggle = onPlaylistToggleAction,
            .preferences_open = onSettingsToggle,
        };
    }

    fn settingsScreenHandlers(self: *App) settings_screen.Handlers {
        return .{
            .context = @ptrCast(self),
            .close = onSettingsClose,
            .save = onSettingsSave,
            .opacity_changed = onSettingsOpacityChanged,
        };
    }

    fn onSettingsOpacityChanged(context: *anyopaque, percent: u8) void {
        const self = actionApp(context) orelse return;
        self.overlay_style.setSampleOpacity(percent);
        self.syncSampleColors();
    }

    fn onSettingsToggle(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.setSettingsVisible(!self.settings_visible);
    }

    fn onSettingsClose(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.setSettingsVisible(false);
    }

    fn clearSettingsResumeIntent(self: *App) void {
        if (self.settings_visible) self.settings_resume_playback = false;
    }

    fn setSettingsVisible(self: *App, visible: bool) void {
        if (self.shutting_down or !self.ui_initialized) return;
        if (self.settings_visible == visible) return;
        self.settings_visible = visible;
        self.settings_screen.setVisible(visible);
        self.input.setKeyForwardingEnabled(!visible);
        self.top_bar.setPlaylistOpen(self.playlist_visible and !visible);
        if (visible) {
            self.setSubtitleOffset(0);
            self.restoreSubtitlePos();
            self.hideSubtitles(true);
            self.reloadSettingsScreen();
            self.controls_hovered = false;
            self.panel_hovered = false;
            self.top_bar_hovered = false;
            self.suppress_pause_feedback_events = 0;
            self.settings_resume_playback = !self.cache.pause and !self.cache.idle_active;
            if (self.settings_resume_playback) {
                self.suppress_pause_feedback_events +|= 1;
                self.runCommand(&.{ "set", "pause", "yes" });
            }
            self.playlist_panel.setVisible(false);
            self.control_bar.closeMenus();
            self.applyControlsVisibility();
            self.settings_screen.focusInitial();
            self.syncCursor(monotonicMs());
        } else {
            self.hideSubtitles(false);
            if (self.settings_resume_playback) {
                self.settings_resume_playback = false;
                if (self.cache.pause) self.suppress_pause_feedback_events +|= 1;
                self.runCommand(&.{ "set", "pause", "no" });
            }
            self.playlist_panel.setVisible(self.playlist_visible);
            self.showControlsActivity();
            self.applyControlsVisibility();
            self.refreshPointerOverControls();
            const area = self.surface.area.as(gtk.Widget);
            _ = area.grabFocus();
        }
    }

    fn reloadSettingsScreen(self: *App) void {
        if (!self.ui_initialized) return;
        var effective = settings_model.loadEffective(self.allocator, &self.player, .{
            .start_paused = self.preferences.playback.start_paused,
            .start_fullscreen = self.preferences.interface.start_fullscreen,
        });
        defer effective.deinit(self.allocator);
        self.settings_screen.reload(&self.preferences, &effective);
    }

    fn showOptionError(
        screen: *settings_screen.SettingsScreen,
        template: [:0]const u8,
        name: []const u8,
    ) void {
        var buffer: [512]u8 = undefined;
        const text = i18n.render(
            &buffer,
            template,
            &.{.{ .name = "option", .value = name }},
        ) catch i18n.tr("The operation failed.");
        screen.showError(text);
    }

    fn showReservedOptionError(screen: *settings_screen.SettingsScreen, name: []const u8) void {
        showOptionError(screen, i18n.tr("Option '{option}' is reserved and cannot be overridden."), name);
    }

    fn showConflictingOptionError(screen: *settings_screen.SettingsScreen, name: []const u8) void {
        showOptionError(
            screen,
            i18n.tr("Option '{option}' is managed by Settings and cannot also appear in custom options."),
            name,
        );
    }

    fn showDuplicateOptionError(screen: *settings_screen.SettingsScreen, name: []const u8) void {
        showOptionError(screen, i18n.tr("Option '{option}' is listed more than once."), name);
    }

    fn rollbackAppliedOptions(self: *App, applied: *std.ArrayList(AppliedOption)) void {
        var index = applied.items.len;
        while (index > 0) {
            index -= 1;
            const entry = applied.items[index];
            if (entry.previous) |previous| {
                switch (self.player.applyRuntimeOption(entry.name, previous)) {
                    .applied, .requires_restart => {},
                    .rejected => |err| std.log.warn(
                        "failed to roll back option '{s}': {s}",
                        .{ entry.name, @errorName(err) },
                    ),
                }
            }
        }
    }

    fn freeAppliedOptions(self: *App, applied: *std.ArrayList(AppliedOption)) void {
        for (applied.items) |entry| {
            if (entry.previous) |previous| self.allocator.free(previous);
        }
        applied.deinit(self.allocator);
        applied.* = .empty;
    }

    fn applySettingsOption(
        self: *App,
        screen: *settings_screen.SettingsScreen,
        name: [:0]const u8,
        value: [:0]const u8,
        restart_needed: *bool,
        applied: *std.ArrayList(AppliedOption),
    ) bool {
        // "Start paused" is a next-start preference. Its mpv property mirrors
        // the current playback state, so applying it here would pause or
        // unpause the video that was playing when settings opened.
        if (settings_model.isStartupOnlyOption(name)) {
            restart_needed.* = true;
            return true;
        }
        const previous = self.player.getPropertyString(name) catch null;
        switch (self.player.applyRuntimeOption(name, value)) {
            .applied => {
                applied.append(self.allocator, .{ .name = name, .previous = previous }) catch {
                    if (previous) |old| {
                        _ = self.player.applyRuntimeOption(name, old);
                        self.allocator.free(old);
                    }
                    screen.showError(i18n.tr("Out of memory."));
                    return false;
                };
                return true;
            },
            .requires_restart => {
                if (previous) |old| self.allocator.free(old);
                restart_needed.* = true;
                return true;
            },
            .rejected => |err| {
                if (previous) |old| self.allocator.free(old);
                var buffer: [512]u8 = undefined;
                const text = i18n.format(
                    &buffer,
                    "Option '{option}' was rejected: {error}",
                    &.{ .{ .name = "option", .value = name }, .{ .name = "error", .value = @errorName(err) } },
                ) catch i18n.tr("The operation failed.");
                screen.showError(text);
                return false;
            },
        }
    }

    fn collectSettingsError(err: settings_model.SetError, invalid_message: [:0]const u8) [:0]const u8 {
        return switch (err) {
            error.OutOfMemory => i18n.tr("Out of memory."),
            error.InvalidValue => invalid_message,
        };
    }

    fn onSettingsSave(context: *anyopaque, screen: *settings_screen.SettingsScreen) void {
        const self = actionApp(context) orelse return;
        if (self.shutting_down) return;
        var next: preferences.Preferences = .{};
        defer next.deinit(self.allocator);
        screen.collectPlayback(&next.playback) catch |err| {
            screen.showError(collectSettingsError(err, i18n.tr("Playback settings contain an invalid value.")));
            return;
        };
        screen.collectVideo(&next.video) catch |err| {
            screen.showError(collectSettingsError(err, i18n.tr("Video settings contain an invalid value.")));
            return;
        };
        screen.collectAudio(&next.audio) catch |err| {
            screen.showError(collectSettingsError(err, i18n.tr("Audio settings contain an invalid value; language lists are limited to 256 bytes.")));
            return;
        };
        screen.collectSubtitles(&next.subtitles) catch |err| {
            screen.showError(collectSettingsError(err, i18n.tr("Subtitle settings contain an invalid value; language lists are limited to 256 bytes.")));
            return;
        };
        screen.collectInterface(&next.interface) catch |err| {
            screen.showError(collectSettingsError(err, i18n.tr("Interface settings contain an invalid value.")));
            return;
        };
        screen.collectOptions(self.allocator, &next.mpv_options) catch |err| {
            screen.showError(collectSettingsError(err, i18n.tr("Unable to read custom options.")));
            return;
        };
        preferences.validatePreferences(&next) catch |err| {
            switch (err) {
                error.ConflictingOption => {
                    if (preferences.conflictingOptionName(&next)) |name| {
                        showConflictingOptionError(screen, name);
                    } else {
                        screen.showError(preferencesErrorText(err));
                    }
                },
                error.DuplicateOption => {
                    if (preferences.duplicateOptionName(next.mpv_options.items)) |name| {
                        showDuplicateOptionError(screen, name);
                    } else {
                        screen.showError(preferencesErrorText(err));
                    }
                },
                error.ReservedOption => {
                    if (preferences.reservedOptionName(next.mpv_options.items)) |name| {
                        showReservedOptionError(screen, name);
                    } else {
                        screen.showError(preferencesErrorText(err));
                    }
                },
                else => screen.showError(preferencesErrorText(err)),
            }
            return;
        };
        for (next.mpv_options.items) |option| {
            if (player.isReservedOption(option.name)) {
                showReservedOptionError(screen, option.name);
                return;
            }
        }

        var old_typed_options: std.ArrayList(settings_model.MpvOption) = .empty;
        defer settings_model.deinitMpvOptions(self.allocator, &old_typed_options);
        self.preferences.playback.appendOptions(self.allocator, &old_typed_options) catch {
            screen.showError(i18n.tr("Out of memory."));
            return;
        };
        self.preferences.video.appendOptions(self.allocator, &old_typed_options) catch {
            screen.showError(i18n.tr("Out of memory."));
            return;
        };
        self.preferences.audio.appendOptions(self.allocator, &old_typed_options) catch {
            screen.showError(i18n.tr("Out of memory."));
            return;
        };
        self.preferences.subtitles.appendOptions(self.allocator, &old_typed_options) catch {
            screen.showError(i18n.tr("Out of memory."));
            return;
        };
        self.preferences.interface.appendOptions(self.allocator, &old_typed_options) catch {
            screen.showError(i18n.tr("Out of memory."));
            return;
        };
        var new_typed_options: std.ArrayList(settings_model.MpvOption) = .empty;
        defer settings_model.deinitMpvOptions(self.allocator, &new_typed_options);
        next.playback.appendOptions(self.allocator, &new_typed_options) catch {
            screen.showError(i18n.tr("Out of memory."));
            return;
        };
        next.video.appendOptions(self.allocator, &new_typed_options) catch {
            screen.showError(i18n.tr("Out of memory."));
            return;
        };
        next.audio.appendOptions(self.allocator, &new_typed_options) catch {
            screen.showError(i18n.tr("Out of memory."));
            return;
        };
        next.subtitles.appendOptions(self.allocator, &new_typed_options) catch {
            screen.showError(i18n.tr("Out of memory."));
            return;
        };
        next.interface.appendOptions(self.allocator, &new_typed_options) catch {
            screen.showError(i18n.tr("Out of memory."));
            return;
        };

        // A saved option can set the visibility too.
        self.hideSubtitles(false);
        defer self.hideSubtitles(self.settings_visible);
        var applied_options: std.ArrayList(AppliedOption) = .empty;
        defer self.freeAppliedOptions(&applied_options);
        var restart_needed = false;
        for (new_typed_options.items) |option| {
            if (typedOptionUnchanged(old_typed_options.items, option)) continue;
            if (!self.applySettingsOption(screen, option.name, option.value, &restart_needed, &applied_options)) {
                self.rollbackAppliedOptions(&applied_options);
                return;
            }
        }
        for (old_typed_options.items) |option| {
            if (typedOptionPresent(new_typed_options.items, option.name)) continue;
            const default_value = settings_model.defaultValueForOption(option.name) orelse continue;
            const formatted = settings_model.formatValue(self.allocator, default_value) catch {
                screen.showError(i18n.tr("Out of memory."));
                self.rollbackAppliedOptions(&applied_options);
                return;
            };
            const applied = self.applySettingsOption(screen, option.name, formatted, &restart_needed, &applied_options);
            self.allocator.free(formatted);
            if (!applied) {
                self.rollbackAppliedOptions(&applied_options);
                return;
            }
        }
        for (self.preferences.mpv_options.items) |option| {
            if (optionPresent(next.mpv_options.items, option.name)) continue;
            restart_needed = true;
        }
        for (next.mpv_options.items) |option| {
            if (preferencesOptionUnchanged(self.preferences.mpv_options.items, option)) continue;
            if (!self.applySettingsOption(screen, option.name, option.value, &restart_needed, &applied_options)) {
                self.rollbackAppliedOptions(&applied_options);
                return;
            }
        }

        const language_changed = !optionalStringsEqual(self.preferences.interface.language, next.interface.language);
        const paths = self.preferences_paths orelse {
            screen.showError(i18n.tr("Preferences storage is unavailable."));
            self.rollbackAppliedOptions(&applied_options);
            return;
        };
        preferences.save(self.allocator, paths, &next) catch |err| {
            std.log.err("failed to save preferences: {s}", .{@errorName(err)});
            var buffer: [256]u8 = undefined;
            const text = if (err == error.NewerVersion)
                i18n.tr("These preferences were saved by a newer onda version and were not changed.")
            else
                i18n.format(
                    &buffer,
                    "Unable to save preferences: {error}",
                    &.{.{ .name = "error", .value = @errorName(err) }},
                ) catch i18n.tr("The operation failed.");
            screen.showError(text);
            self.rollbackAppliedOptions(&applied_options);
            return;
        };
        if (language_changed) restart_needed = true;
        self.preferences.deinit(self.allocator);
        self.preferences = next;
        next = .{};
        self.syncAppearance();
        self.syncChromeAppearance();
        self.setSettingsVisible(false);
        self.toast.show(
            if (restart_needed)
                i18n.tr("Preferences saved. Some options apply after restart")
            else
                i18n.tr("Preferences saved"),
            monotonicMs(),
        );
    }

    fn preferencesErrorText(err: preferences.ParseError) [:0]const u8 {
        return switch (err) {
            error.OutOfMemory => i18n.tr("Out of memory."),
            error.FileTooLarge => i18n.tr("Preferences are too large."),
            error.InvalidJson => i18n.tr("Invalid preferences file."),
            error.UnsupportedVersion => i18n.tr("Unsupported preferences version."),
            error.TooManyOptions => i18n.tr("Too many custom options."),
            error.InvalidOptionName => i18n.tr("Option names must be 1 to 64 bytes using only letters, digits, '.', '_' or '-'."),
            error.InvalidOptionValue => i18n.tr("Option values must be non-empty single-line text up to 512 bytes."),
            error.DuplicateOption => i18n.tr("Each option may only be listed once."),
            error.ReservedOption => i18n.tr("Reserved options cannot be overridden."),
            error.InvalidSettingValue => i18n.tr("A setting value is invalid."),
            error.ConflictingOption => i18n.tr("An option managed by Settings cannot also appear in custom options."),
        };
    }

    fn onOpenFileAction(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.openFileChooser(.open);
    }

    fn onPlaylistAddFiles(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        self.openFileChooser(.append);
    }

    fn openFileChooser(self: *App, mode: FileChooserMode) void {
        if (self.shutting_down or !self.ui_initialized) return;
        if (self.settings_visible) self.setSettingsVisible(false);
        if (self.file_chooser != null) return;
        const window = self.window orelse return;
        const title = if (mode == .append) i18n.tr("Add to Playlist") else i18n.tr("Open File");
        const accept = if (mode == .append) i18n.tr("Add") else i18n.tr("Open");
        const dialog = gtk.FileChooserNative.new(
            title.ptr,
            window,
            .open,
            accept.ptr,
            i18n.tr("Cancel").ptr,
        );
        const chooser: *gtk.FileChooser = dialog.as(gtk.FileChooser);
        chooser.setSelectMultiple(1);
        const native: *gtk.NativeDialog = dialog.as(gtk.NativeDialog);
        native.setModal(1);
        native.setTransientFor(window);
        _ = gtk.NativeDialog.signals.response.connect(native, *App, onFileChooserResponse, self, .{});
        self.file_chooser = dialog;
        self.file_chooser_mode = mode;
        native.show();
    }

    fn onFileChooserResponse(_: *gtk.NativeDialog, response_id: c_int, self: *App) callconv(.c) void {
        const dialog = self.file_chooser orelse return;
        const mode = self.file_chooser_mode;
        self.file_chooser = null;
        if (!self.shutting_down and response_id == @backingInt(gtk.ResponseType.accept)) {
            const chooser: *gtk.FileChooser = dialog.as(gtk.FileChooser);
            const model = chooser.getFiles();
            self.acceptChooserFiles(model, mode);
            model.unref();
        }
        dialog.unref();
    }

    fn acceptChooserFiles(self: *App, model: *gio.ListModel, mode: FileChooserMode) void {
        const count = model.getNItems();
        if (count == 0) return;
        var files: std.ArrayList([:0]u8) = .empty;
        defer {
            for (files.items) |file| self.allocator.free(file);
            files.deinit(self.allocator);
        }
        var index: c_uint = 0;
        while (index < count) : (index += 1) {
            const object = model.getObject(index) orelse continue;
            defer object.unref();
            const file = gobject.ext.cast(gio.File, object) orelse continue;
            const identifier = self.fileIdentifier(file) catch continue;
            const path = identifier orelse continue;
            files.append(self.allocator, path) catch {
                self.allocator.free(path);
                continue;
            };
        }
        if (files.items.len == 0) return;
        if (mode == .append) {
            self.acceptAppendFiles(files.items) catch |err| {
                std.log.err("failed to queue playlist files: {s}", .{@errorName(err)});
                self.showToastFormatted(i18n.tr("Add failed: {error}"), @errorName(err));
            };
        } else {
            self.acceptFiles(files.items) catch |err| {
                std.log.err("failed to queue chooser files: {s}", .{@errorName(err)});
                self.showToastFormatted(i18n.tr("Open failed: {error}"), @errorName(err));
            };
        }
    }

    fn fileIdentifier(self: *App, file: *gio.File) !?[:0]u8 {
        if (file.getPath()) |raw_path| {
            defer glib.free(@ptrCast(raw_path));
            return try self.allocator.dupeSentinel(u8, std.mem.span(raw_path), 0);
        }
        const raw_uri = file.getUri();
        defer glib.free(@ptrCast(raw_uri));
        const uri = std.mem.span(raw_uri);
        if (uri.len == 0) return null;
        return try self.allocator.dupeSentinel(u8, uri, 0);
    }

    fn onDrop(_: *gtk.DropTarget, value: *gobject.Value, _: f64, _: f64, self: *App) callconv(.c) c_int {
        if (self.shutting_down or !self.ui_initialized) return 0;
        var paths: std.ArrayList([:0]u8) = .empty;
        defer {
            for (paths.items) |path| self.allocator.free(path);
            paths.deinit(self.allocator);
        }
        self.extractDropFiles(value, &paths) catch |err| {
            std.log.err("failed to read dropped files: {s}", .{@errorName(err)});
            return 1;
        };
        if (paths.items.len == 0) return 1;

        var accepted: std.ArrayList([:0]u8) = .empty;
        defer accepted.deinit(self.allocator);
        var rejected: usize = 0;
        for (paths.items) |path| {
            if (media_filter.isMediaFile(self.allocator, path)) {
                accepted.append(self.allocator, path) catch {
                    rejected += 1;
                    continue;
                };
            } else {
                rejected += 1;
            }
        }
        if (accepted.items.len > 0) {
            self.pending.acceptAppend(self.allocator, accepted.items, self.pendingLoader()) catch |err| {
                std.log.err("failed to queue dropped files: {s}", .{@errorName(err)});
                self.showToastFormatted(i18n.tr("Open failed: {error}"), @errorName(err));
            };
        }
        if (rejected > 0) self.toast.show(i18n.tr("Unsupported file dropped"), monotonicMs());
        return 1;
    }

    fn extractDropFiles(self: *App, value: *gobject.Value, out: *std.ArrayList([:0]u8)) !void {
        const value_type = value.f_g_type;
        if (gobject.typeIsA(value_type, gdk.FileList.getGObjectType()) != 0) {
            if (gobject.ext.Value.get(value, ?*gdk.FileList)) |list| {
                const raw_head = list.getFiles();
                if (@intFromPtr(raw_head) == 0) return;
                const head = raw_head;
                defer glib.SList.free(head);
                var node: ?*glib.SList = head;
                while (node) |item| : (node = item.f_next) {
                    const data = item.f_data orelse continue;
                    const file: *gio.File = @ptrCast(@alignCast(data));
                    try self.appendDropFile(file, out);
                }
            }
        } else if (gobject.typeIsA(value_type, gio.File.getGObjectType()) != 0) {
            if (gobject.ext.Value.get(value, ?*gio.File)) |file| {
                try self.appendDropFile(file, out);
            }
        }
    }

    fn appendDropFile(self: *App, file: *gio.File, out: *std.ArrayList([:0]u8)) !void {
        const identifier = try self.fileIdentifier(file);
        const path = identifier orelse return;
        out.append(self.allocator, path) catch |err| {
            self.allocator.free(path);
            return err;
        };
    }

    fn playlistPanelHandlers(self: *App) playlist_panel.Handlers {
        return .{
            .context = @ptrCast(self),
            .play_index = onPlaylistPlayIndex,
            .move = onPlaylistMove,
            .remove = onPlaylistRemove,
            .add_files = onPlaylistAddFiles,
        };
    }

    fn onPlaylistToggleAction(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        if (self.settings_visible) {
            self.setSettingsVisible(false);
            self.setPlaylistVisible(true);
            return;
        }
        self.setPlaylistVisible(!self.playlist_visible);
    }

    fn onPlaylistPlayIndex(context: *anyopaque, index: u32) void {
        const self = actionApp(context) orelse return;
        var buffer: [24]u8 = undefined;
        const text = formatZ(&buffer, "{d}", .{index}) orelse return;
        self.runCommand(&.{ "playlist-play-index", text });
        self.showControlsActivity();
    }

    fn onPlaylistMove(context: *anyopaque, from: u32, to: u32) bool {
        const self = actionApp(context) orelse return false;
        const count = self.cache.playlist.entries.items.len;
        const target = playlist.moveTarget(from, to, count) orelse return false;
        var from_buffer: [24]u8 = undefined;
        var target_buffer: [24]u8 = undefined;
        const from_text = formatZ(&from_buffer, "{d}", .{from}) orelse return false;
        const target_text = formatZ(&target_buffer, "{d}", .{target}) orelse return false;
        self.player.command(&.{ "playlist-move", from_text, target_text }) catch |err| {
            self.reportCommandFailure(err);
            return false;
        };
        self.showControlsActivity();
        return true;
    }

    fn onPlaylistRemove(context: *anyopaque, index: u32) void {
        const self = actionApp(context) orelse return;
        if (index >= self.cache.playlist.entries.items.len) return;
        var buffer: [24]u8 = undefined;
        const text = formatZ(&buffer, "{d}", .{index}) orelse return;
        self.runCommand(&.{ "playlist-remove", text });
        self.showControlsActivity();
    }

    fn setPlaylistVisible(self: *App, visible: bool) void {
        if (self.shutting_down or !self.ui_initialized) return;
        if (self.playlist_visible != visible) {
            self.playlist_visible = visible;
            self.playlist_panel.setVisible(visible and !self.settings_visible);
            if (!visible) {
                self.panel_hovered = false;
                self.refreshPointerOverControls();
            }
            self.syncOverVideo();
        }
        self.top_bar.setPlaylistOpen(visible and !self.settings_visible);
        if (visible and !self.settings_visible) {
            self.showControlsActivity();
            self.syncCursor(monotonicMs());
        }
    }

    fn syncPlaylistEntries(self: *App) void {
        if (!self.ui_initialized) return;
        self.playlist_panel.setEntries(&self.cache.playlist);
    }

    fn syncPlaylistPos(self: *App) void {
        if (!self.ui_initialized) return;
        self.playlist_panel.setPos(self.cache.playlist.pos);
    }

    fn syncPlaylistCount(self: *App) void {
        if (!self.ui_initialized) return;
        self.playlist_panel.setCount(self.cache.playlist.count);
    }

    fn syncTracks(self: *App) void {
        if (!self.ui_initialized) return;
        self.control_bar.updateTracks(&self.cache.tracks);
    }

    fn onTrackSelectedAction(context: *anyopaque, kind: tracks.Kind, id: ?i64) void {
        const self = actionApp(context) orelse return;
        const property: [:0]const u8 = switch (kind) {
            .audio => "aid",
            .sub => "sid",
        };
        if (id) |track_id| {
            var buffer: [24]u8 = undefined;
            const value = formatZ(&buffer, "{d}", .{track_id}) orelse return;
            self.runCommand(&.{ "set", property, value });
        } else {
            const off: [:0]const u8 = "no";
            self.runCommand(&.{ "set", property, off });
        }
        self.showControlsActivity();
    }

    fn onVolumeChangedAction(context: *anyopaque, value: f64) void {
        const self = actionApp(context) orelse return;
        var buffer: [32]u8 = undefined;
        const text = formatZ(&buffer, "{d:.0}", .{value}) orelse return;
        self.runCommand(&.{ "set", "volume", text });
    }

    fn onSeekPressedAction(context: *anyopaque, fraction: f64) bool {
        const self = actionApp(context) orelse return false;
        if (!self.seekbar.beginDrag()) return false;
        self.seek_latched = false;
        self.seek_restarted = false;
        self.seekbar.dragTo(fraction);
        self.showControlsActivity();
        self.control_bar.updateSeekView(self.seekbar.view());
        return true;
    }

    fn onSeekDraggedAction(context: *anyopaque, fraction: f64) void {
        const self = actionApp(context) orelse return;
        if (!self.seekbar.dragging) return;
        self.seekbar.dragTo(fraction);
        self.control_bar.updateSeekView(self.seekbar.view());
    }

    fn onSeekReleasedAction(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        if (!self.seekbar.dragging) return;
        const fraction = self.seekbar.endDrag();
        self.showControlsActivity();
        self.control_bar.updateSeekView(self.seekbar.view());
        if (fraction) |value| {
            const seconds = self.seekbar.timeForFraction(value) orelse return;
            var buffer: [32]u8 = undefined;
            const target = formatZ(&buffer, "{d:.6}", .{seconds}) orelse return;
            self.seek_latched = true;
            self.seek_restarted = false;
            self.player.command(&.{ "seek", target, "absolute" }) catch |err| {
                self.seek_latched = false;
                self.reportCommandFailure(err);
                return;
            };
        }
    }

    fn onSeekCancelledAction(context: *anyopaque) void {
        const self = actionApp(context) orelse return;
        if (!self.seekbar.dragging) return;
        self.seekbar.cancelDrag();
        self.seek_latched = false;
        self.seek_restarted = false;
        self.control_bar.updateSeekView(self.seekbar.view());
        self.showControlsActivity();
    }

    fn formatZ(buffer: []u8, comptime fmt: []const u8, args: anytype) ?[:0]const u8 {
        if (buffer.len == 0) return null;
        const writable = buffer[0 .. buffer.len - 1];
        const written = std.fmt.bufPrint(writable, fmt, args) catch return null;
        writable[written.len] = 0;
        return writable[0..written.len :0];
    }

    fn acceptFiles(self: *App, files: []const [:0]u8) !void {
        try self.pending.accept(self.allocator, files, self.pendingLoader());
    }

    fn acceptAppendFiles(self: *App, files: []const [:0]u8) !void {
        try self.pending.acceptAppendPlay(self.allocator, files, self.pendingLoader());
    }

    fn pendingLoader(self: *App) pending.Loader {
        return .{ .context = @ptrCast(self), .callback = onPendingLoad };
    }

    fn onPendingLoad(context: ?*anyopaque, file: [:0]const u8, action: pending.Action) void {
        const self: *App = @ptrCast(@alignCast(context orelse return));
        self.loadFile(file, action);
    }

    fn settleEligible(self: *const App, action_kind: pending.Action) bool {
        if (action_kind == .append) return false;
        if (self.video_frame_presented or self.settling or self.shutting_down) return false;
        if (self.cache.pause) return false;
        if (self.preferences.playback.start_paused orelse false) return false;
        return true;
    }

    fn beginSettle(self: *App) void {
        self.player.setPropertyFlag("pause", true) catch return;
        self.settling = true;
        self.settle_resume = true;
        self.settle_reconfig_seen = false;
        self.settle_resize_serial = 0;
        if (self.settle_timeout_source != 0) _ = glib.Source.remove(self.settle_timeout_source);
        self.settle_timeout_source = glib.timeoutAdd(500, settleTimeout, @ptrCast(self));
    }

    fn finishSettle(self: *App) void {
        if (!self.settling) return;
        self.settling = false;
        self.settle_resume_pending = false;
        if (self.settle_timeout_source != 0) {
            _ = glib.Source.remove(self.settle_timeout_source);
            self.settle_timeout_source = 0;
        }
        if (self.settle_idle_source != 0) {
            _ = glib.Source.remove(self.settle_idle_source);
            self.settle_idle_source = 0;
        }
        if (self.settle_resume) {
            const suppress = self.cache.pause;
            if (suppress) self.suppress_pause_feedback_events +|= 1;
            self.player.setPropertyFlag("pause", false) catch |err| {
                if (suppress and self.suppress_pause_feedback_events > 0) self.suppress_pause_feedback_events -= 1;
                std.log.warn("could not resume after settling: {s}", .{@errorName(err)});
            };
        }
        self.settle_resume = false;
        self.settle_reconfig_seen = false;
    }

    fn cancelSettle(self: *App) void {
        self.settling = false;
        self.settle_resume = false;
        self.settle_resume_pending = false;
        self.settle_reconfig_seen = false;
        if (self.settle_timeout_source != 0) {
            _ = glib.Source.remove(self.settle_timeout_source);
            self.settle_timeout_source = 0;
        }
        if (self.settle_idle_source != 0) {
            _ = glib.Source.remove(self.settle_idle_source);
            self.settle_idle_source = 0;
        }
    }

    fn onSurfaceFrame(context: ?*anyopaque) void {
        const self: *App = @ptrCast(@alignCast(context orelse return));
        if (self.cache.video_display_width == null) return;
        self.video_frame_presented = true;
        if (!self.settling or self.shutting_down or self.settle_resume_pending) return;
        if (!self.settle_reconfig_seen) return;
        if (!self.isFullscreen() and self.surface.resizeSerial() == self.settle_resize_serial) return;
        self.settle_resume_pending = true;
        self.settle_idle_source = glib.idleAdd(settleResumeIdle, @ptrCast(self));
    }

    fn settleResumeIdle(data: ?*anyopaque) callconv(.c) c_int {
        const self: *App = @ptrCast(@alignCast(data orelse return @intFromBool(glib.SOURCE_REMOVE)));
        self.settle_idle_source = 0;
        self.settle_resume_pending = false;
        self.finishSettle();
        return @intFromBool(glib.SOURCE_REMOVE);
    }

    fn settleTimeout(data: ?*anyopaque) callconv(.c) c_int {
        const self: *App = @ptrCast(@alignCast(data orelse return @intFromBool(glib.SOURCE_REMOVE)));
        self.settle_timeout_source = 0;
        self.finishSettle();
        return @intFromBool(glib.SOURCE_REMOVE);
    }

    fn loadFile(self: *App, file: [:0]const u8, action_kind: pending.Action) void {
        const action: [:0]const u8 = switch (action_kind) {
            .replace => "replace",
            .append => "append",
            .append_play => "append+play",
        };
        // mpv can save the position of the file that this replaces.
        if (action_kind == .replace) {
            self.restoreSubtitlePos();
            self.hideSubtitles(false);
        }
        defer self.hideSubtitles(self.settings_visible);
        if (self.settleEligible(action_kind)) self.beginSettle();
        self.player.command(&.{ "loadfile", file, action }) catch |err| {
            std.log.err("loadfile failed for {s}: {s}", .{ file, @errorName(err) });
            self.showToastFormatted(i18n.tr("Load failed: {error}"), @errorName(err));
            self.finishSettle();
        };
    }

    fn reportCommandFailure(self: *App, err: player.MpvError) void {
        std.log.err("command failed: {s}", .{@errorName(err)});
        self.showToastFormatted(i18n.tr("Command failed: {error}"), @errorName(err));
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
        if (id == mpv.MPV_EVENT_COMMAND_REPLY) {
            player.check(event.*.@"error") catch |err| std.log.err("mpv command failed: {s}", .{@errorName(err)});
            return;
        }

        const change = events.propertyChange(event);
        const relevant_mpris_event = id == mpv.MPV_EVENT_START_FILE or id == mpv.MPV_EVENT_END_FILE or id == mpv.MPV_EVENT_IDLE;
        const relevant_mpris_property = if (change) |prop| mpris.propertyAffectsSnapshot(prop.name) else false;
        const was_seeking = self.cache.seeking;
        self.cache.applyEvent(self.allocator, event) catch |err| {
            std.log.err("state update failed: {s}", .{@errorName(err)});
        };
        if (relevant_mpris_event or relevant_mpris_property) self.mpris.sync();
        if (was_seeking and !self.cache.seeking and id == mpv.MPV_EVENT_PLAYBACK_RESTART) {
            const position = self.player.getPropertyDouble("time-pos") catch self.cache.time_pos;
            self.mpris.emitSeeked(mpris.positionMicros(position));
        }
        if (id == mpv.MPV_EVENT_VIDEO_RECONFIG) {
            if (self.settling) {
                self.settle_reconfig_seen = true;
                self.settle_resize_serial = self.surface.resizeSerial();
            }
            self.applyVideoSizing();
        }
        if (self.settling) {
            if (change) |prop| {
                if (std.mem.eql(u8, prop.name, "pause") and !self.cache.pause) self.finishSettle();
            }
        }

        if (id == mpv.MPV_EVENT_SEEK) {
            self.seek_restarted = false;
        }
        if (id == mpv.MPV_EVENT_PLAYBACK_RESTART) {
            if (self.ui_initialized) self.surface.drawMissedFrame();
            if (self.seek_latched) self.seek_restarted = true;
            if (self.awaiting_playback_restart) {
                self.awaiting_playback_restart = false;
                self.adoptResumedSubtitlePos();
                self.feedback.finishLoad(self.feedbackSnapshot());
            }
        }
        if (id == mpv.MPV_EVENT_START_FILE or id == mpv.MPV_EVENT_END_FILE or id == mpv.MPV_EVENT_IDLE) {
            self.seek_latched = false;
            self.seek_restarted = false;
            self.applied_video_width = null;
            self.applied_video_height = null;
        }
        if (id == mpv.MPV_EVENT_START_FILE) {
            self.playback_started = true;
            self.stop_resume_id = null;
            self.stop_resume_index = null;
        }
        if (self.ui_initialized) {
            if (id == mpv.MPV_EVENT_START_FILE) {
                self.awaiting_playback_restart = true;
                self.feedback.beginLoad(self.feedbackSnapshot());
                self.surface.setBlank(false);
                if (!self.context_failed) self.showLoadingStatus();
            } else if (id == mpv.MPV_EVENT_END_FILE or id == mpv.MPV_EVENT_IDLE) {
                self.awaiting_playback_restart = false;
                self.feedback.endFile(self.feedbackSnapshot());
                self.surface.setBlank(true);
                if (id == mpv.MPV_EVENT_END_FILE or self.playback_started) self.finishSettle();
                if (!self.context_failed) self.status_overlay.hidePending();
            } else if (id == mpv.MPV_EVENT_FILE_LOADED) {
                if (self.settling) {
                    const format = self.player.getPropertyString("video-format") catch null;
                    defer if (format) |value| self.allocator.free(value);
                    if (format == null) self.finishSettle();
                }
                if (!self.context_failed) self.status_overlay.hideAll();
            }
        }
        if (change) |prop| {
            if (self.seek_latched and self.seek_restarted and std.mem.eql(u8, prop.name, "time-pos")) {
                self.seek_latched = false;
                self.seek_restarted = false;
            }
            if (self.ui_initialized) {
                if (self.feedback.observeProperty(prop.name, self.feedbackSnapshot())) |feedback_event| {
                    var show_feedback = true;
                    switch (feedback_event) {
                        .pause => {
                            if (self.settling) {
                                show_feedback = false;
                            } else if (self.settings_visible) {
                                show_feedback = false;
                                if (self.suppress_pause_feedback_events > 0) self.suppress_pause_feedback_events -= 1;
                            } else if (self.suppress_pause_feedback_events > 0) {
                                self.suppress_pause_feedback_events -= 1;
                                show_feedback = false;
                            }
                        },
                        else => {},
                    }
                    if (show_feedback) self.showFeedback(feedback_event);
                }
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
                self.syncCursor(monotonicMs());
            } else if (std.mem.eql(u8, prop.name, "cursor-autohide")) {
                self.cursor.setPolicy(cursor_autohide.parsePolicy(self.cache.cursor_autohide));
                self.syncCursor(monotonicMs());
            } else if (std.mem.eql(u8, prop.name, "cursor-autohide-fs-only")) {
                self.cursor.setFsOnly(self.cache.cursor_autohide_fs_only);
                self.syncCursor(monotonicMs());
            } else if (std.mem.eql(u8, prop.name, "window-scale")) {
                self.applyWindowScale();
            } else if (std.mem.eql(u8, prop.name, "window-minimized")) {
                self.applyWindowMinimized(self.cache.window_minimized);
            } else if (std.mem.eql(u8, prop.name, "window-maximized")) {
                self.applyWindowMaximized(self.cache.window_maximized);
            } else if (std.mem.eql(u8, prop.name, "video-params")) {
                self.applyVideoSizing();
            } else if (std.mem.eql(u8, prop.name, "playlist")) {
                self.syncPlaylistEntries();
            } else if (std.mem.eql(u8, prop.name, "playlist-pos")) {
                self.syncPlaylistPos();
            } else if (std.mem.eql(u8, prop.name, "playlist-count")) {
                self.syncPlaylistCount();
            } else if (std.mem.eql(u8, prop.name, "track-list")) {
                self.syncTracks();
            } else if (std.mem.eql(u8, prop.name, "media-title") or std.mem.eql(u8, prop.name, "idle-active")) {
                self.syncTitle();
            }
            return;
        }
        if (events.endFile(event)) |end| {
            if (@as(c_int, @intCast(end.reason)) == mpv.MPV_END_FILE_REASON_ERROR) {
                const detail = player.errorString(end.error_code);
                std.log.err("playback error: {s}", .{detail});
                if (!self.context_failed) {
                    self.showFailureFormatted(i18n.tr("Playback failed"), i18n.tr("Playback failed: {error}"), detail);
                }
                if (self.cache.playlist.hasNextAfterId(end.playlist_entry_id)) {
                    self.showToastFormatted(i18n.tr("Playback failed: {error}"), detail);
                }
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

    fn onWindowNotify(_: *gobject.Object, pspec: *gobject.ParamSpec, self: *App) callconv(.c) void {
        if (self.shutting_down) return;
        const name = std.mem.span(pspec.f_name orelse return);
        if (std.mem.eql(u8, name, gtk.Window.properties.focus_widget.name)) self.closeUnfocusedMenus();
        if (!std.mem.eql(u8, name, gtk.Window.properties.fullscreened.name)) return;
        if (self.ui_initialized) self.applyControlsVisibility();
    }

    /// An open menu keeps the keys from mpv, so it closes when `Tab` leaves it.
    fn closeUnfocusedMenus(self: *App) void {
        if (!self.control_bar.menuOpen()) return;
        const window = self.window orelse return;
        const focused = window.as(gtk.Root).getFocus() orelse return;
        if (!self.control_bar.menuContains(focused)) self.control_bar.closeMenus();
    }

    fn onWindowKeyPressed(_: *gtk.EventControllerKey, keyval: c_uint, _: c_uint, modifiers: gdk.ModifierType, self: *App) callconv(.c) c_int {
        if (self.shutting_down or !(self.settings_visible or self.control_bar.menuOpen())) return 0;
        if (keyval != gdk.KEY_Escape) return 0;
        if (modifiers.control_mask or modifiers.alt_mask or modifiers.meta_mask or modifiers.super_mask) return 0;
        if (self.settings_visible) self.setSettingsVisible(false) else self.control_bar.closeMenus();
        return 1;
    }

    fn onWindowRealize(_: *gtk.Widget, self: *App) callconv(.c) void {
        if (self.shutting_down) return;
        const window = self.window orelse return;
        const native_surface = window.as(gtk.Native).getSurface() orelse return;
        self.clearWindowControls();
        self.window_surface = native_surface;
        self.applyWindowControls(native_surface);
        self.window_capabilities_handler = gobject.Object.signals.notify.connect(
            native_surface.as(gobject.Object),
            *App,
            onWindowCapabilities,
            self,
            .{ .detail = "capabilities" },
        );
        self.window_layout_handler = gdk.Surface.signals.layout.connect(native_surface, *App, onWindowLayout, self, .{});
        self.window_enter_monitor_handler = gdk.Surface.signals.enter_monitor.connect(
            native_surface,
            *App,
            onWindowEnterMonitor,
            self,
            .{},
        );
        self.window_leave_monitor_handler = gdk.Surface.signals.leave_monitor.connect(
            native_surface,
            *App,
            onWindowLeaveMonitor,
            self,
            .{},
        );
        self.syncDisplayFps();
    }

    fn onWindowEnterMonitor(_: *gdk.Surface, monitor: *gdk.Monitor, self: *App) callconv(.c) void {
        self.watchMonitor(monitor);
        self.syncDisplayFps();
    }

    fn onWindowLeaveMonitor(_: *gdk.Surface, _: *gdk.Monitor, self: *App) callconv(.c) void {
        self.unwatchMonitor();
    }

    fn onMonitorInvalidate(_: *gdk.Monitor, self: *App) callconv(.c) void {
        self.syncDisplayFps();
    }

    fn watchMonitor(self: *App, monitor: *gdk.Monitor) void {
        if (self.monitor == monitor) return;
        self.unwatchMonitor();
        self.monitor = monitor;
        self.monitor_invalidate_handler = gdk.Monitor.signals.invalidate.connect(
            monitor,
            *App,
            onMonitorInvalidate,
            self,
            .{},
        );
    }

    fn unwatchMonitor(self: *App) void {
        if (self.monitor) |monitor| {
            if (self.monitor_invalidate_handler != 0)
                gobject.signalHandlerDisconnect(monitor.as(gobject.Object), self.monitor_invalidate_handler);
        }
        self.monitor = null;
        self.monitor_invalidate_handler = 0;
    }

    /// mpv cannot query the display refresh through the render API, so it
    /// otherwise assumes an unknown rate. Without this, display-sync modes
    /// and interpolation are silently disabled and frame timings degenerate.
    fn syncDisplayFps(self: *App) void {
        const window = self.window orelse return;
        const native_surface = self.window_surface orelse return;
        if (self.display_fps_from_user) return;
        const current = self.player.getPropertyDouble("display-fps-override") catch null;
        if (self.display_fps_applied) |applied| {
            if (current) |value| {
                if (value != applied) {
                    // Something else changed it; treat it as the user's choice.
                    self.display_fps_from_user = true;
                    return;
                }
            }
        } else if (current) |value| {
            if (value > 0) {
                self.display_fps_from_user = true;
                return;
            }
        }
        const display = window.as(gtk.Widget).getDisplay();
        const monitor = display.getMonitorAtSurface(native_surface) orelse return;
        const milli_hz = monitor.getRefreshRate();
        if (milli_hz <= 0) return;
        const hz = @as(f64, @floatFromInt(milli_hz)) / 1000.0;
        self.player.setPropertyDouble("display-fps-override", hz) catch |err| {
            std.log.warn("could not set display-fps-override: {s}", .{@errorName(err)});
            return;
        };
        self.display_fps_applied = hz;
    }

    fn onWindowLayout(_: *gdk.Surface, _: c_int, _: c_int, self: *App) callconv(.c) void {
        self.fullscreen_layout = self.isFullscreen();
    }

    fn onWindowCapabilities(_: *gobject.Object, _: *gobject.ParamSpec, self: *App) callconv(.c) void {
        if (self.window_surface) |native_surface| self.applyWindowControls(native_surface);
    }

    fn syncWindowButtons(self: *App) void {
        const wanted = !self.compositor_decorates or self.preferences.interface.window_buttons;
        self.top_bar.setWindowButtons(if (wanted and !self.isFullscreen()) self.window_buttons else null);
    }

    fn applyWindowControls(self: *App, native_surface: *gdk.Surface) void {
        self.window_buttons = window_controls.surfaceLayout(native_surface);
        self.syncWindowButtons();
    }

    fn clearWindowControls(self: *App) void {
        if (self.window_capabilities_handler != 0) {
            if (self.window_surface) |native_surface|
                gobject.signalHandlerDisconnect(native_surface.as(gobject.Object), self.window_capabilities_handler);
            self.window_capabilities_handler = 0;
        }
        if (self.window_layout_handler != 0) {
            if (self.window_surface) |native_surface|
                gobject.signalHandlerDisconnect(native_surface.as(gobject.Object), self.window_layout_handler);
            self.window_layout_handler = 0;
        }
        if (self.window_enter_monitor_handler != 0) {
            if (self.window_surface) |native_surface|
                gobject.signalHandlerDisconnect(native_surface.as(gobject.Object), self.window_enter_monitor_handler);
            self.window_enter_monitor_handler = 0;
        }
        if (self.window_leave_monitor_handler != 0) {
            if (self.window_surface) |native_surface|
                gobject.signalHandlerDisconnect(native_surface.as(gobject.Object), self.window_leave_monitor_handler);
            self.window_leave_monitor_handler = 0;
        }
        self.unwatchMonitor();
        self.window_surface = null;
    }

    fn onWindowUnrealize(_: *gtk.Widget, self: *App) callconv(.c) void {
        // The unrealize signal runs before GTK destroys the GdkSurface in the
        // class closure, so its handlers can still be detached here.
        self.clearWindowControls();
    }

    fn onWindowDestroy(_: *gtk.Widget, self: *App) callconv(.c) void {
        // The surface owns its handlers; do not disconnect from a
        // possibly-disposed surface during destroy.
        self.window_capabilities_handler = 0;
        self.window_layout_handler = 0;
        self.window_enter_monitor_handler = 0;
        self.window_leave_monitor_handler = 0;
        self.monitor = null;
        self.monitor_invalidate_handler = 0;
        self.window_surface = null;
        self.offload = null;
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
        const had_top_bar_pointer = self.top_bar_hovered;
        self.top_bar_hovered = false;
        if (self.controls_hovered or self.panel_hovered or had_top_bar_pointer) {
            self.setPointerSuppressed(true);
        }
        if (fullscreen) self.showControlsActivity();
        self.refreshPointerOverControls();
        self.applyControlsVisibility();
    }

    /// GTK drops a size that is set in fullscreen, or after it before the window has
    /// its new layout. Such a size waits until then.
    fn sizeHasToWait(self: *const App) bool {
        return self.isFullscreen() or self.fullscreen_layout;
    }

    fn applyDelayedSize(self: *App) void {
        if (self.sizeHasToWait()) return;
        if (self.applied_video_width == null) self.applyVideoSizing();
        if (self.window_scale_delayed) self.applyWindowScale();
    }

    fn minimumWindowSize(self: *App) window_sizing.Size {
        const bar = self.control_bar.minimumSize();
        const header = self.top_bar.minimumSize();
        return .{
            .width = @max(bar.width, header.width),
            .height = bar.height + header.height,
        };
    }

    fn updateMinimumWindowSize(self: *App) void {
        const window = self.window orelse return;
        const minimum = self.minimumWindowSize();
        self.min_window_size = minimum;
        window.as(gtk.Widget).setSizeRequest(minimum.width, minimum.height);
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
        self.window_scale_delayed = self.sizeHasToWait();
        if (self.window_scale_delayed) return;
        const video_width = self.player.getPropertyInt64("dwidth") catch return orelse return;
        const video_height = self.player.getPropertyInt64("dheight") catch return orelse return;
        const size = window_bridge.scaledSize(video_width, video_height, scale) orelse return;
        window.setDefaultSize(size.width, size.height);
        self.applied_window_scale = scale;
    }

    fn applyVideoSizing(self: *App) void {
        const video_width = self.cache.video_display_width orelse {
            self.applied_video_width = null;
            self.applied_video_height = null;
            return;
        };
        const video_height = self.cache.video_display_height orelse {
            self.applied_video_width = null;
            self.applied_video_height = null;
            return;
        };
        const base = window_sizing.initialSize(video_width, video_height) orelse {
            self.applied_video_width = null;
            self.applied_video_height = null;
            return;
        };
        if (self.applied_video_width == video_width and self.applied_video_height == video_height) return;
        const window = self.window orelse return;
        if (self.sizeHasToWait()) {
            self.applied_video_width = null;
            self.applied_video_height = null;
            return;
        }
        const minimum = if (self.min_window_size.width > 0 and self.min_window_size.height > 0)
            self.min_window_size
        else
            self.minimumWindowSize();
        const target = window_sizing.atLeast(.{
            .width = base.width,
            .height = base.height,
        }, minimum);
        window.setDefaultSize(target.width, target.height);
        self.applied_video_width = video_width;
        self.applied_video_height = video_height;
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

    fn feedbackSnapshot(self: *const App) feedback.Snapshot {
        return .{
            .pause = self.cache.pause,
            .volume = self.cache.volume,
            .speed = self.cache.speed,
            .loading = self.cache.loading,
            .idle_active = self.cache.idle_active,
            .eof_reached = self.cache.eof_reached,
            .audio_selected = self.cache.tracks.selectedId(.audio),
            .sub_selected = self.cache.tracks.selectedId(.sub),
        };
    }

    fn showLoadingStatus(self: *App) void {
        if (!self.ui_initialized) return;
        self.status_overlay.showPending(i18n.tr("Loading"), i18n.tr("Opening media…"));
    }

    fn showFeedback(self: *App, event: feedback.Event) void {
        if (!self.ui_initialized) return;
        const now_ms = monotonicMs();
        var text_buffer: [256]u8 = undefined;
        var value_buffer: [64]u8 = undefined;
        var label_buffer: [128]u8 = undefined;
        switch (event) {
            .volume => |volume| self.control_bar.showVolumeText(volume, now_ms),
            .pause => |paused| self.toast.show(if (paused) i18n.tr("Paused") else i18n.tr("Playing"), now_ms),
            .speed => |speed| {
                const value = formatZ(&value_buffer, "{d:.2}", .{speed}) orelse return;
                const text = i18n.format(&text_buffer, "Speed: {speed}x", &.{.{ .name = "speed", .value = value }}) catch return;
                self.toast.show(text, now_ms);
            },
            .track => |track| {
                const label = self.trackFeedbackLabel(track.kind, track.id, &label_buffer, &value_buffer);
                const template: [:0]const u8 = switch (track.kind) {
                    .audio => i18n.tr("Audio: {track}"),
                    .sub => i18n.tr("Subtitles: {track}"),
                };
                const text = i18n.render(&text_buffer, template, &.{.{ .name = "track", .value = label }}) catch return;
                self.toast.show(text, now_ms);
            },
        }
    }

    fn trackFeedbackLabel(self: *const App, kind: tracks.Kind, id: ?i64, label_buffer: []u8, value_buffer: []u8) [:0]const u8 {
        const track_id = id orelse return i18n.tr("Off");
        for (self.cache.tracks.slice(kind)) |*track| {
            if (track.id == track_id) {
                if (track.displayLabel()) |label| return label;
                break;
            }
        }
        const id_text = formatZ(value_buffer, "{d}", .{track_id}) orelse return i18n.tr("Track");
        return i18n.format(label_buffer, "Track {id}", &.{.{ .name = "id", .value = id_text }}) catch i18n.tr("Track");
    }

    fn showToastFormatted(self: *App, template: [:0]const u8, detail: []const u8) void {
        if (!self.ui_initialized) return;
        var buffer: [512]u8 = undefined;
        const text = i18n.render(&buffer, template, &.{.{ .name = "error", .value = detail }}) catch i18n.tr("The operation failed.");
        self.toast.show(text, monotonicMs());
    }

    fn onSurfaceContext(context: ?*anyopaque, ready: bool, detail: []const u8) void {
        const self: *App = @ptrCast(@alignCast(context orelse return));
        if (self.shutting_down) return;
        self.surface_ready = ready;
        self.context_failed = !ready;
        self.pending.release(self.allocator, self.pendingLoader());
        if (ready) {
            if (self.cache.loading) {
                self.showLoadingStatus();
            } else {
                self.status_overlay.hideAll();
            }
        } else {
            self.showContextFailure(detail);
        }
    }

    fn showContextFailure(self: *App, detail: []const u8) void {
        if (detail.len > 0) {
            self.showFailureFormatted(i18n.tr("Video output unavailable"), i18n.tr("Render context failed: {error}"), detail);
        } else {
            self.showFailure(i18n.tr("Video output unavailable"), i18n.tr("The render context could not be created; audio playback continues."));
        }
    }

    fn showFailureFormatted(self: *App, title: [:0]const u8, template: [:0]const u8, detail: []const u8) void {
        if (!self.ui_initialized) return;
        var buffer: [512]u8 = undefined;
        const text = i18n.render(&buffer, template, &.{.{ .name = "error", .value = detail }}) catch i18n.tr("The operation failed.");
        self.status_overlay.showFailure(title, text);
    }

    fn showFailure(self: *App, title: [:0]const u8, detail: [:0]const u8) void {
        if (!self.ui_initialized) return;
        self.status_overlay.showFailure(title, detail);
    }
};

fn optionalStringsEqual(a: ?[]const u8, b: ?[]const u8) bool {
    if (a == null and b == null) return true;
    if (a == null or b == null) return false;
    return std.mem.eql(u8, a.?, b.?);
}

fn typedOptionPresent(options: []const settings_model.MpvOption, name: []const u8) bool {
    for (options) |option| {
        if (std.mem.eql(u8, option.name, name)) return true;
    }
    return false;
}

fn typedOptionUnchanged(old_options: []const settings_model.MpvOption, new_option: settings_model.MpvOption) bool {
    for (old_options) |old_option| {
        if (std.mem.eql(u8, old_option.name, new_option.name)) {
            return std.mem.eql(u8, old_option.value, new_option.value);
        }
    }
    return false;
}

fn optionPresent(options: []const preferences.Option, name: []const u8) bool {
    for (options) |option| {
        if (std.mem.eql(u8, option.name, name)) return true;
    }
    return false;
}

fn preferencesOptionUnchanged(old_options: []const preferences.Option, new_option: preferences.Option) bool {
    for (old_options) |old_option| {
        if (std.mem.eql(u8, old_option.name, new_option.name)) {
            return std.mem.eql(u8, old_option.value, new_option.value);
        }
    }
    return false;
}
