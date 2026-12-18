// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gtk = @import("gtk4");
const gobject = @import("gobject2");
const graphene = @import("graphene1");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const seekbar = @import("../controller/seekbar.zig");
const tracks = @import("../controller/tracks.zig");
const window_sizing = @import("../controller/window_sizing.zig");
const track_menu = @import("track_menu.zig");

pub const Handlers = struct {
    context: *anyopaque,
    previous: *const fn (context: *anyopaque) void,
    play_pause: *const fn (context: *anyopaque) void,
    next: *const fn (context: *anyopaque) void,
    stop: *const fn (context: *anyopaque) void,
    mute: *const fn (context: *anyopaque) void,
    fullscreen: *const fn (context: *anyopaque) void,
    playlist_toggle: *const fn (context: *anyopaque) void,
    open_file: *const fn (context: *anyopaque) void,
    track_selected: *const fn (context: *anyopaque, kind: tracks.Kind, id: ?i64) void,
    volume_changed: *const fn (context: *anyopaque, value: f64) void,
    seek_pressed: *const fn (context: *anyopaque, fraction: f64) bool,
    seek_dragged: *const fn (context: *anyopaque, fraction: f64) void,
    seek_released: *const fn (context: *anyopaque) void,
};

pub const ControlBar = struct {
    handlers: Handlers = undefined,
    root: ?*gtk.Widget = null,
    seek_scale: ?*gtk.Scale = null,
    seek_hit: ?*gtk.Widget = null,
    seek_elapsed_label: ?*gtk.Label = null,
    seek_duration_label: ?*gtk.Label = null,
    seek_target_row: ?*gtk.Widget = null,
    seek_target_label: ?*gtk.Label = null,
    play_pause_icon: ?*gtk.Image = null,
    volume_icon: ?*gtk.Image = null,
    volume_scale: ?*gtk.Scale = null,
    fullscreen_button: ?*gtk.Button = null,
    fullscreen_icon: ?*gtk.Image = null,
    playlist_button: ?*gtk.ToggleButton = null,
    updating_playlist: bool = false,
    audio_menu: track_menu.TrackMenu = .{},
    subtitle_menu: track_menu.TrackMenu = .{},
    seek_view: seekbar.View = .{},
    seek_hover_fraction: ?f64 = null,
    seek_display_time: ?f64 = null,
    updating_volume: bool = false,
    last_playing: ?bool = null,
    last_volume_value: ?f64 = null,
    last_volume_enabled: ?bool = null,
    last_volume_icon_mute: ?bool = null,
    last_volume_icon_percent: ?u8 = null,
    last_fullscreen: ?bool = null,
    pointer_suppressed: bool = false,
    shutting_down: bool = false,

    pub fn init(self: *ControlBar, handlers: Handlers) *gtk.Widget {
        self.* = .{ .handlers = handlers };

        const bar = pearl.widgets.card();
        const bar_widget = bar.as(gtk.Widget);
        bar_widget.addCssClass("onda-control-bar");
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
        scale_widget.setSensitive(0);
        seek_wrap.append(scale_widget);

        const click = gtk.GestureClick.new();
        click.as(gtk.GestureSingle).setButton(1);
        click.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.GestureClick.signals.pressed.connect(click, *ControlBar, onSeekPressed, self, .{});
        _ = gtk.GestureClick.signals.released.connect(click, *ControlBar, onSeekReleased, self, .{});
        scale_widget.addController(click.as(gtk.EventController));
        const motion = gtk.EventControllerMotion.new();
        _ = gtk.EventControllerMotion.signals.motion.connect(motion, *ControlBar, onSeekMotion, self, .{});
        _ = gtk.EventControllerMotion.signals.leave.connect(motion, *ControlBar, onSeekLeave, self, .{});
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
        _ = gtk.Button.signals.clicked.connect(previous, *ControlBar, onPreviousClicked, self, .{});
        controls.append(previous.as(gtk.Widget));

        const play_pause = pearl.widgets.iconButton("pearl-media-playback-start-symbolic", i18n.tr("Play/Pause").ptr);
        self.play_pause_icon = iconButtonImage(play_pause);
        _ = gtk.Button.signals.clicked.connect(play_pause, *ControlBar, onPlayPauseClicked, self, .{});
        controls.append(play_pause.as(gtk.Widget));

        const next = pearl.widgets.iconButton("pearl-media-skip-forward-symbolic", i18n.tr("Next").ptr);
        _ = gtk.Button.signals.clicked.connect(next, *ControlBar, onNextClicked, self, .{});
        controls.append(next.as(gtk.Widget));

        const stop = pearl.widgets.iconButton("pearl-media-playback-stop-symbolic", i18n.tr("Stop").ptr);
        _ = gtk.Button.signals.clicked.connect(stop, *ControlBar, onStopClicked, self, .{});
        controls.append(stop.as(gtk.Widget));

        const spacer = gtk.Box.new(.horizontal, 0);
        spacer.as(gtk.Widget).setHexpand(1);
        controls.append(spacer.as(gtk.Widget));

        const volume_row = pearl.widgets.row(6);
        const volume_row_widget = volume_row.as(gtk.Widget);
        volume_row_widget.setHexpand(0);
        const mute = pearl.widgets.iconButton("pearl-audio-volume-high-symbolic", i18n.tr("Mute").ptr);
        self.volume_icon = iconButtonImage(mute);
        _ = gtk.Button.signals.clicked.connect(mute, *ControlBar, onMuteClicked, self, .{});
        volume_row.append(mute.as(gtk.Widget));

        const volume = gtk.Scale.newWithRange(.horizontal, 0, 100, 1);
        volume.setDrawValue(0);
        volume.as(gtk.Range).setRoundDigits(0);
        const volume_widget = volume.as(gtk.Widget);
        volume_widget.setHexpand(0);
        volume_widget.setSizeRequest(96, -1);
        _ = gtk.Range.signals.value_changed.connect(volume.as(gtk.Range), *ControlBar, onVolumeChanged, self, .{});
        volume_row.append(volume_widget);
        controls.append(volume_row_widget);

        const track_menu_handlers = track_menu.Handlers{
            .context = @ptrCast(self),
            .select = onTrackSelected,
        };
        const audio_button = self.audio_menu.init(.audio, "pearl-audio-headphones-symbolic", i18n.tr("Audio track").ptr, track_menu_handlers);
        controls.append(audio_button.as(gtk.Widget));
        const subtitle_button = self.subtitle_menu.init(.sub, "media-view-subtitles-symbolic", i18n.tr("Subtitles").ptr, track_menu_handlers);
        controls.append(subtitle_button.as(gtk.Widget));

        const playlist = gtk.ToggleButton.new();
        const playlist_button = playlist.as(gtk.Button);
        playlist_button.setChild(pearl.widgets.icon("view-list-symbolic").as(gtk.Widget));
        const playlist_widget = playlist.as(gtk.Widget);
        playlist_widget.addCssClass("pearl-icon");
        const playlist_tooltip = i18n.tr("Show playlist");
        playlist_widget.setTooltipText(playlist_tooltip.ptr);
        pearl.widgets.name(playlist_widget, playlist_tooltip.ptr);
        _ = gtk.ToggleButton.signals.toggled.connect(playlist, *ControlBar, onPlaylistToggled, self, .{});
        self.playlist_button = playlist;
        controls.append(playlist_widget);

        const open = pearl.widgets.iconButton("document-open-symbolic", i18n.tr("Open").ptr);
        _ = gtk.Button.signals.clicked.connect(open, *ControlBar, onOpenClicked, self, .{});
        controls.append(open.as(gtk.Widget));

        const fullscreen = pearl.widgets.iconButton("view-fullscreen-symbolic", i18n.tr("Fullscreen").ptr);
        self.fullscreen_button = fullscreen;
        self.fullscreen_icon = iconButtonImage(fullscreen);
        _ = gtk.Button.signals.clicked.connect(fullscreen, *ControlBar, onFullscreenClicked, self, .{});
        controls.append(fullscreen.as(gtk.Widget));
        bar.append(controls_widget);

        self.root = bar_widget;
        self.seek_scale = scale;
        self.seek_hit = scale_widget;
        self.seek_elapsed_label = elapsed;
        self.seek_duration_label = duration;
        self.seek_target_row = target_row_widget;
        self.seek_target_label = target_label;
        self.volume_scale = volume;
        return bar_widget;
    }

    pub fn setTransport(self: *ControlBar, playing: bool) void {
        if (self.last_playing == playing) return;
        self.last_playing = playing;
        if (self.play_pause_icon) |icon| {
            icon.setFromIconName(if (playing) "pearl-media-playback-pause-symbolic" else "pearl-media-playback-start-symbolic");
        }
    }

    pub fn setVolume(self: *ControlBar, volume: ?f64, muted: bool) void {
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
            self.last_volume_icon_mute.? != muted or
            self.last_volume_icon_percent.? != percent)
        {
            self.last_volume_icon_mute = muted;
            self.last_volume_icon_percent = percent;
            if (self.volume_icon) |icon| {
                icon.setFromIconName(pearl.widgets.volumeSymbol(muted, percent));
            }
        }
    }

    pub fn setFullscreen(self: *ControlBar, fullscreen: bool) void {
        if (self.last_fullscreen == fullscreen) return;
        self.last_fullscreen = fullscreen;
        if (self.fullscreen_icon) |icon| {
            icon.setFromIconName(if (fullscreen) "view-restore-symbolic" else "view-fullscreen-symbolic");
        }
        if (self.fullscreen_button) |button| {
            const tooltip = if (fullscreen) i18n.tr("Exit fullscreen") else i18n.tr("Fullscreen");
            button.as(gtk.Widget).setTooltipText(tooltip.ptr);
            pearl.widgets.name(button.as(gtk.Widget), tooltip.ptr);
        }
    }

    pub fn setPlaylistOpen(self: *ControlBar, open: bool) void {
        const button = self.playlist_button orelse return;
        if (button.getActive() != @intFromBool(open)) {
            self.updating_playlist = true;
            button.setActive(@intFromBool(open));
            self.updating_playlist = false;
        }
        const tooltip = if (open) i18n.tr("Hide playlist") else i18n.tr("Show playlist");
        button.as(gtk.Widget).setTooltipText(tooltip.ptr);
        pearl.widgets.name(button.as(gtk.Widget), tooltip.ptr);
    }

    pub fn updateTracks(self: *ControlBar, list: *const tracks.TrackList) void {
        self.audio_menu.update(list.slice(.audio));
        self.subtitle_menu.update(list.slice(.sub));
    }

    pub fn menuOpen(self: *const ControlBar) bool {
        return self.audio_menu.isOpen() or self.subtitle_menu.isOpen();
    }

    /// Keep the bar and fullscreen button targetable while making the other
    /// controls non-targetable. Used across fullscreen layout changes so a
    /// stationary pointer cannot drift onto a neighboring control button,
    /// though the fullscreen button itself can still toggle back immediately.
    pub fn setPointerSuppressed(self: *ControlBar, suppressed: bool) void {
        if (self.pointer_suppressed == suppressed) return;
        self.pointer_suppressed = suppressed;
        const root = self.root orelse return;
        const keep = self.fullscreen_button;
        setDescendantsTargetable(root, !suppressed, if (keep) |button| button.as(gtk.Widget) else null);
    }

    pub fn pointerSuppressed(self: *const ControlBar) bool {
        return self.pointer_suppressed;
    }

    /// Tests a point in `target` coordinates against the fullscreen button's
    /// current allocation. Used by the window-level click guard to recognize a
    /// click on the fullscreen button even when GTK's pointer focus is stale.
    pub fn fullscreenContains(self: *const ControlBar, target: *gtk.Widget, x: f64, y: f64) bool {
        const button = self.fullscreen_button orelse return false;
        var bounds: graphene.Rect = undefined;
        if (button.as(gtk.Widget).computeBounds(target, &bounds) == 0) return false;
        const px: f32 = @floatCast(x);
        const py: f32 = @floatCast(y);
        const right = bounds.f_origin.f_x + bounds.f_size.f_width;
        const bottom = bounds.f_origin.f_y + bounds.f_size.f_height;
        return px >= bounds.f_origin.f_x and px <= right and py >= bounds.f_origin.f_y and py <= bottom;
    }

    pub fn closeMenus(self: *ControlBar) void {
        self.audio_menu.close();
        self.subtitle_menu.close();
    }

    pub fn shutdown(self: *ControlBar) void {
        self.audio_menu.shutdown();
        self.subtitle_menu.shutdown();
        self.shutting_down = true;
    }

    pub fn minimumSize(self: *ControlBar) window_sizing.Size {
        const root = self.root orelse return .{ .width = 1, .height = 1 };
        var min_width: c_int = 0;
        var natural_width: c_int = 0;
        root.measure(.horizontal, -1, &min_width, &natural_width, null, null);
        var min_height: c_int = 0;
        var natural_height: c_int = 0;
        root.measure(.vertical, -1, &min_height, &natural_height, null, null);
        return .{ .width = @max(1, min_width), .height = @max(1, min_height) };
    }

    pub fn updateSeekView(self: *ControlBar, view: seekbar.View) void {
        self.seek_view = view;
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

    fn seekFraction(self: *ControlBar, x: f64) ?f64 {
        const hit = self.seek_hit orelse return null;
        if (!std.math.isFinite(x)) return null;
        const width = hit.getWidth();
        if (width <= 0) return null;
        return @max(0, @min(1, x / @as(f64, @floatFromInt(width))));
    }

    fn timeForFraction(view: seekbar.View, fraction: f64) ?f64 {
        const duration = view.duration orelse return null;
        if (!std.math.isFinite(duration) or duration <= 0) return null;
        const clamped = if (std.math.isFinite(fraction)) @max(0, @min(1, fraction)) else 0;
        return clamped * duration;
    }

    fn updateSeekTarget(self: *ControlBar) void {
        const label = self.seek_target_label orelse return;
        const label_widget = label.as(gtk.Widget);
        const view = self.seek_view;
        var target_time: ?f64 = null;
        var fraction: ?f64 = null;
        if (view.enabled) {
            if (view.dragging) {
                fraction = view.fraction;
                target_time = view.time_pos orelse timeForFraction(view, view.fraction);
            } else if (self.seek_hover_fraction) |hover| {
                fraction = hover;
                target_time = timeForFraction(view, hover);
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

    fn onSeekPressed(gesture: *gtk.GestureClick, _: c_int, x: f64, _: f64, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down) return;
        const fraction = self.seekFraction(x) orelse return;
        self.seek_hover_fraction = fraction;
        if (!self.handlers.seek_pressed(self.handlers.context, fraction)) {
            self.seek_hover_fraction = null;
            return;
        }
        _ = gesture.as(gtk.Gesture).setState(.claimed);
    }

    fn onSeekMotion(_: *gtk.EventControllerMotion, x: f64, _: f64, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down) return;
        const fraction = self.seekFraction(x) orelse return;
        if (self.seek_view.dragging) {
            self.seek_hover_fraction = fraction;
            self.handlers.seek_dragged(self.handlers.context, fraction);
        } else if (self.seek_view.enabled) {
            self.seek_hover_fraction = fraction;
            self.updateSeekTarget();
        } else if (self.seek_hover_fraction != null) {
            self.seek_hover_fraction = null;
            self.updateSeekTarget();
        }
    }

    fn onSeekLeave(_: *gtk.EventControllerMotion, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down or self.seek_view.dragging) return;
        if (self.seek_hover_fraction == null) return;
        self.seek_hover_fraction = null;
        self.updateSeekTarget();
    }

    fn onSeekReleased(_: *gtk.GestureClick, _: c_int, _: f64, _: f64, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down or !self.seek_view.dragging) return;
        self.seek_hover_fraction = null;
        self.handlers.seek_released(self.handlers.context);
    }

    fn onPreviousClicked(_: *gtk.Button, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.previous(self.handlers.context);
    }

    fn onPlayPauseClicked(_: *gtk.Button, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.play_pause(self.handlers.context);
    }

    fn onNextClicked(_: *gtk.Button, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.next(self.handlers.context);
    }

    fn onStopClicked(_: *gtk.Button, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.stop(self.handlers.context);
    }

    fn onMuteClicked(_: *gtk.Button, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.mute(self.handlers.context);
    }

    fn onFullscreenClicked(_: *gtk.Button, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.fullscreen(self.handlers.context);
    }

    fn onOpenClicked(_: *gtk.Button, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.open_file(self.handlers.context);
    }

    fn onPlaylistToggled(_: *gtk.ToggleButton, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down or self.updating_playlist) return;
        self.handlers.playlist_toggle(self.handlers.context);
    }

    fn onTrackSelected(context: *anyopaque, kind: tracks.Kind, id: ?i64) void {
        const self: *ControlBar = @ptrCast(@alignCast(context));
        if (self.shutting_down) return;
        self.handlers.track_selected(self.handlers.context, kind, id);
    }

    fn onVolumeChanged(range: *gtk.Range, self: *ControlBar) callconv(.c) void {
        if (self.updating_volume or self.shutting_down) return;
        const value = @max(0, @min(100, range.getValue()));
        self.handlers.volume_changed(self.handlers.context, value);
    }
};

fn setDescendantsTargetable(widget: *gtk.Widget, targetable: bool, keep: ?*gtk.Widget) void {
    var child = widget.getFirstChild();
    while (child) |current| : (child = current.getNextSibling()) {
        applyTargetable(current, targetable, keep);
    }
}

fn applyTargetable(widget: *gtk.Widget, targetable: bool, keep: ?*gtk.Widget) void {
    if (keep) |kept| {
        if (widget == kept) {
            setSubtreeTargetable(widget, true);
            return;
        }
        if (widgetInSubtree(widget, kept)) {
            widget.setCanTarget(1);
            var child = widget.getFirstChild();
            while (child) |current| : (child = current.getNextSibling()) {
                applyTargetable(current, targetable, keep);
            }
            return;
        }
    }
    setSubtreeTargetable(widget, targetable);
}

fn widgetInSubtree(root: *gtk.Widget, target: ?*gtk.Widget) bool {
    const wanted = target orelse return false;
    if (root == wanted) return true;
    var child = root.getFirstChild();
    while (child) |current| : (child = current.getNextSibling()) {
        if (widgetInSubtree(current, wanted)) return true;
    }
    return false;
}

fn setSubtreeTargetable(widget: *gtk.Widget, targetable: bool) void {
    widget.setCanTarget(@intFromBool(targetable));
    var child = widget.getFirstChild();
    while (child) |current| : (child = current.getNextSibling()) {
        setSubtreeTargetable(current, targetable);
    }
}

fn iconButtonImage(button: *gtk.Button) ?*gtk.Image {
    const child = button.getChild() orelse return null;
    return gobject.ext.cast(gtk.Image, child);
}

fn formatZ(buffer: []u8, comptime fmt: []const u8, args: anytype) ?[:0]const u8 {
    if (buffer.len == 0) return null;
    const writable = buffer[0 .. buffer.len - 1];
    const written = std.fmt.bufPrint(writable, fmt, args) catch return null;
    writable[written.len] = 0;
    return writable[0..written.len :0];
}

test "control bar declarations compile" {
    std.testing.refAllDecls(@This());
}
