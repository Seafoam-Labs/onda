// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gtk = @import("gtk4");
const gdk = @import("gdk4");
const gobject = @import("gobject2");
const graphene = @import("graphene1");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const seekbar = @import("../controller/seekbar.zig");
const tracks = @import("../controller/tracks.zig");
const window_sizing = @import("../controller/window_sizing.zig");
const seek_line = @import("seek_line.zig");
const targetable = @import("targetable.zig");
const track_menu = @import("track_menu.zig");

pub const strip_height = seek_line.strip_height;
const bubble_gap: c_int = 16;
const volume_text_duration_ms: i64 = 2000;

pub const Handlers = struct {
    context: *anyopaque,
    previous: *const fn (context: *anyopaque) void,
    play_pause: *const fn (context: *anyopaque) void,
    next: *const fn (context: *anyopaque) void,
    stop: *const fn (context: *anyopaque) void,
    mute: *const fn (context: *anyopaque) void,
    fullscreen: *const fn (context: *anyopaque) void,
    track_selected: *const fn (context: *anyopaque, kind: tracks.Kind, id: ?i64) void,
    menu_toggled: *const fn (context: *anyopaque) void,
    volume_changed: *const fn (context: *anyopaque, value: f64) void,
    seek_pressed: *const fn (context: *anyopaque, fraction: f64) bool,
    seek_dragged: *const fn (context: *anyopaque, fraction: f64) void,
    seek_released: *const fn (context: *anyopaque) void,
    seek_cancelled: *const fn (context: *anyopaque) void,
};

pub const ControlBar = struct {
    handlers: Handlers = undefined,
    root: ?*gtk.Widget = null,
    line: seek_line.SeekLine = .{},
    seek_scale: ?*gtk.Scale = null,
    seek_text: [36]u8 = undefined,
    seek_text_len: usize = 0,
    seek_hit: ?*gtk.Widget = null,
    seek_elapsed_label: ?*gtk.Label = null,
    seek_duration_label: ?*gtk.Label = null,
    /// Time under the pointer. The window places it over the video.
    seek_bubble: ?*gtk.Label = null,
    play_pause_icon: ?*gtk.Image = null,
    volume_icon: ?*gtk.Image = null,
    /// Shows the volume for a moment after it changes.
    volume_label: ?*gtk.Label = null,
    volume_text_until_ms: ?i64 = null,
    volume_scale: ?*gtk.Scale = null,
    stop_button: ?*gtk.Widget = null,
    /// Too narrow for every control: Stop and the volume slider are hidden.
    compact: bool = false,
    /// Width the compact layout saves.
    compact_saving: c_int = 0,
    fullscreen_button: ?*gtk.Button = null,
    fullscreen_icon: ?*gtk.Image = null,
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
    targetable_patch: targetable.Patch = .{},
    shutting_down: bool = false,

    pub fn init(self: *ControlBar, allocator: std.mem.Allocator, handlers: Handlers) *gtk.Widget {
        self.* = .{
            .handlers = handlers,
            .targetable_patch = targetable.Patch.init(allocator),
        };

        const root = gtk.Overlay.new();
        const root_widget = root.as(gtk.Widget);
        root_widget.addCssClass("onda-control-bar");
        root_widget.addCssClass("pearl-media-card");
        root_widget.setHalign(.fill);
        root_widget.setValign(.end);
        const line_area = self.line.init();
        root.setChild(line_area.as(gtk.Widget));

        const scale = gtk.Scale.newWithRange(.horizontal, 0, 1, 0.001);
        scale.setDrawValue(0);
        const scale_widget = scale.as(gtk.Widget);
        // The line draws the position; the scale keeps input and accessibility.
        scale_widget.addCssClass("onda-seek-input");
        scale_widget.setHexpand(1);
        scale_widget.setValign(.start);
        scale_widget.setSizeRequest(-1, 2 * seek_line.headroom);
        pearl.widgets.name(scale_widget, i18n.tr("Seek").ptr);
        // An unfocusable GtkScale still claims Tab focus and stops traversal here.
        scale_widget.setCanFocus(0);
        scale_widget.setSensitive(0);

        const click = gtk.GestureClick.new();
        click.as(gtk.GestureSingle).setButton(1);
        click.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.GestureClick.signals.pressed.connect(click, *ControlBar, onSeekPressed, self, .{});
        _ = gtk.GestureClick.signals.released.connect(click, *ControlBar, onSeekReleased, self, .{});
        _ = gtk.Gesture.signals.update.connect(click.as(gtk.Gesture), *ControlBar, onSeekDragged, self, .{});
        _ = gtk.Gesture.signals.cancel.connect(click.as(gtk.Gesture), *ControlBar, onSeekCancelled, self, .{});
        scale_widget.addController(click.as(gtk.EventController));
        const motion = gtk.EventControllerMotion.new();
        _ = gtk.EventControllerMotion.signals.motion.connect(motion, *ControlBar, onSeekMotion, self, .{});
        _ = gtk.EventControllerMotion.signals.leave.connect(motion, *ControlBar, onSeekLeave, self, .{});
        scale_widget.addController(motion.as(gtk.EventController));

        const controls = pearl.widgets.row(4);
        const controls_widget = controls.as(gtk.Widget);
        controls_widget.addCssClass("onda-control-row");
        controls_widget.setHexpand(1);
        controls_widget.setValign(.end);
        controls_widget.setSizeRequest(-1, strip_height);

        const previous = pearl.widgets.iconButton("pearl-media-skip-backward-symbolic", i18n.tr("Previous").ptr);
        _ = gtk.Button.signals.clicked.connect(previous, *ControlBar, onPreviousClicked, self, .{});
        controls.append(previous.as(gtk.Widget));

        const play_pause = pearl.widgets.iconButton("pearl-media-playback-start-symbolic", i18n.tr("Play/Pause").ptr);
        self.play_pause_icon = iconButtonImage(play_pause);
        _ = gtk.Button.signals.clicked.connect(play_pause, *ControlBar, onPlayPauseClicked, self, .{});
        play_pause.as(gtk.Widget).addCssClass("pearl-media-primary");
        controls.append(play_pause.as(gtk.Widget));

        const next = pearl.widgets.iconButton("pearl-media-skip-forward-symbolic", i18n.tr("Next").ptr);
        _ = gtk.Button.signals.clicked.connect(next, *ControlBar, onNextClicked, self, .{});
        controls.append(next.as(gtk.Widget));

        const stop = pearl.widgets.iconButton("pearl-media-playback-stop-symbolic", i18n.tr("Stop").ptr);
        _ = gtk.Button.signals.clicked.connect(stop, *ControlBar, onStopClicked, self, .{});
        controls.append(stop.as(gtk.Widget));
        self.stop_button = stop.as(gtk.Widget);

        const time = pearl.widgets.row(0);
        time.as(gtk.Widget).addCssClass("onda-time");
        time.as(gtk.Widget).setHexpand(0);
        const elapsed = pearl.widgets.label("", null);
        elapsed.setWrap(0);
        elapsed.as(gtk.Widget).addCssClass("onda-time-elapsed");
        elapsed.as(gtk.Widget).setHexpand(0);
        time.append(elapsed.as(gtk.Widget));
        const duration = pearl.widgets.label("", "pearl-secondary");
        duration.setWrap(0);
        duration.as(gtk.Widget).setHexpand(0);
        time.append(duration.as(gtk.Widget));
        controls.append(time.as(gtk.Widget));

        const spacer = gtk.Overlay.new();
        spacer.setChild(gtk.Box.new(.horizontal, 0).as(gtk.Widget));
        spacer.as(gtk.Widget).setHexpand(1);
        const volume_label = pearl.widgets.label("", "pearl-secondary");
        volume_label.setWrap(0);
        const volume_label_widget = volume_label.as(gtk.Widget);
        volume_label_widget.addCssClass("onda-volume-text");
        volume_label_widget.setHexpand(0);
        volume_label_widget.setHalign(.end);
        volume_label_widget.setValign(.center);
        volume_label_widget.setCanTarget(0);
        // Not measured, so that nothing moves or hides when it shows.
        spacer.addOverlay(volume_label_widget);
        controls.append(spacer.as(gtk.Widget));

        const volume_row = pearl.widgets.row(4);
        const volume_row_widget = volume_row.as(gtk.Widget);
        volume_row_widget.addCssClass("onda-volume");
        volume_row_widget.setHexpand(0);
        const mute = pearl.widgets.iconButton("pearl-audio-volume-high-symbolic", i18n.tr("Mute").ptr);
        self.volume_icon = iconButtonImage(mute);
        _ = gtk.Button.signals.clicked.connect(mute, *ControlBar, onMuteClicked, self, .{});
        mute.as(gtk.Widget).setValign(.center);
        volume_row.append(mute.as(gtk.Widget));

        const volume = gtk.Scale.newWithRange(.horizontal, 0, 100, 1);
        volume.setDrawValue(0);
        volume.as(gtk.Range).setRoundDigits(0);
        const volume_widget = volume.as(gtk.Widget);
        volume_widget.setHexpand(0);
        volume_widget.setSizeRequest(88, -1);
        volume_widget.setValign(.center);
        pearl.widgets.name(volume_widget, i18n.tr("Volume").ptr);
        _ = gtk.Range.signals.value_changed.connect(volume.as(gtk.Range), *ControlBar, onVolumeChanged, self, .{});
        volume_row.append(volume_widget);
        controls.append(volume_row_widget);

        const track_menu_handlers = track_menu.Handlers{
            .context = @ptrCast(self),
            .select = onTrackSelected,
            .toggled = onMenuToggled,
        };
        const audio_button = self.audio_menu.init(.audio, "pearl-audio-headphones-symbolic", i18n.tr("Audio track").ptr, track_menu_handlers);
        controls.append(audio_button.as(gtk.Widget));
        const subtitle_button = self.subtitle_menu.init(.sub, "pearl-media-subtitles-symbolic", i18n.tr("Subtitles").ptr, track_menu_handlers);
        controls.append(subtitle_button.as(gtk.Widget));

        const fullscreen = pearl.widgets.iconButton("pearl-view-fullscreen-symbolic", i18n.tr("Fullscreen").ptr);
        self.fullscreen_button = fullscreen;
        self.fullscreen_icon = iconButtonImage(fullscreen);
        _ = gtk.Button.signals.clicked.connect(fullscreen, *ControlBar, onFullscreenClicked, self, .{});
        controls.append(fullscreen.as(gtk.Widget));
        // Round buttons keep their size instead of filling the strip.
        var item = controls_widget.getFirstChild();
        while (item) |widget| : (item = widget.getNextSibling()) widget.setValign(.center);

        root.addOverlay(controls_widget);
        root.setMeasureOverlay(controls_widget, 1);
        root.addOverlay(scale_widget);

        const bubble = pearl.widgets.label("", null);
        bubble.setWrap(0);
        const bubble_widget = bubble.as(gtk.Widget);
        bubble_widget.addCssClass("onda-seek-bubble");
        bubble_widget.setHexpand(0);
        bubble_widget.setHalign(.start);
        bubble_widget.setValign(.end);
        bubble_widget.setMarginBottom(strip_height + bubble_gap);
        bubble_widget.setCanTarget(0);
        bubble_widget.setCanFocus(0);
        bubble_widget.setVisible(0);

        self.root = root_widget;
        self.seek_scale = scale;
        self.seek_hit = scale_widget;
        self.seek_elapsed_label = elapsed;
        self.seek_duration_label = duration;
        self.seek_bubble = bubble;
        self.volume_scale = volume;
        self.volume_label = volume_label;
        return root_widget;
    }

    pub fn setTransport(self: *ControlBar, playing: bool) void {
        if (self.last_playing == playing) return;
        self.last_playing = playing;
        self.line.setPlaying(playing);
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

    pub fn showVolumeText(self: *ControlBar, volume: f64, now_ms: i64) void {
        if (self.shutting_down) return;
        const label = self.volume_label orelse return;
        var buffer: [32]u8 = undefined;
        const text = formatZ(&buffer, "{d:.0}%", .{volume}) orelse return;
        label.setText(text.ptr);
        // A narrow bar has no room for both.
        if (self.seek_duration_label) |duration| {
            const widget = label.as(gtk.Widget);
            const room = if (widget.getParent()) |spacer| spacer.getWidth() else 0;
            duration.as(gtk.Widget).setOpacity(if (measuredSize(widget).width > room) 0 else 1);
        }
        self.volume_text_until_ms = now_ms + volume_text_duration_ms;
    }

    pub fn tick(self: *ControlBar, now_ms: i64) void {
        if (self.shutting_down) return;
        const until = self.volume_text_until_ms orelse return;
        if (now_ms < until) return;
        self.volume_text_until_ms = null;
        if (self.volume_label) |label| label.setText("");
        if (self.seek_duration_label) |label| label.as(gtk.Widget).setOpacity(1);
    }

    pub fn setFullscreen(self: *ControlBar, fullscreen: bool) void {
        if (self.last_fullscreen == fullscreen) return;
        self.last_fullscreen = fullscreen;
        if (self.fullscreen_icon) |icon| {
            icon.setFromIconName(if (fullscreen) "pearl-view-restore-symbolic" else "pearl-view-fullscreen-symbolic");
        }
        if (self.fullscreen_button) |button| {
            const tooltip = if (fullscreen) i18n.tr("Exit fullscreen") else i18n.tr("Fullscreen");
            button.as(gtk.Widget).setTooltipText(tooltip.ptr);
            pearl.widgets.name(button.as(gtk.Widget), tooltip.ptr);
        }
    }

    pub fn updateTracks(self: *ControlBar, list: *const tracks.TrackList) void {
        self.audio_menu.update(list.slice(.audio));
        self.subtitle_menu.update(list.slice(.sub));
    }

    pub fn menuOpen(self: *const ControlBar) bool {
        return self.audio_menu.isOpen() or self.subtitle_menu.isOpen();
    }

    pub fn fitMenus(self: *ControlBar, height: c_int) void {
        self.audio_menu.fit(height);
        self.subtitle_menu.fit(height);
    }

    pub fn menuPanels(self: *const ControlBar) [2]?*gtk.Widget {
        return .{ self.audio_menu.panel, self.subtitle_menu.panel };
    }

    pub fn menuContains(self: *const ControlBar, widget: *gtk.Widget) bool {
        return self.audio_menu.contains(widget) or self.subtitle_menu.contains(widget);
    }

    /// Keep the bar and fullscreen button targetable while making the other
    /// controls non-targetable. Used across fullscreen layout changes so a
    /// stationary pointer cannot drift onto a neighboring control button,
    /// though the fullscreen button itself can still toggle back immediately.
    pub fn setPointerSuppressed(self: *ControlBar, suppressed: bool) void {
        if (self.pointer_suppressed == suppressed) return;
        const root = self.root orelse {
            self.pointer_suppressed = suppressed;
            return;
        };
        self.pointer_suppressed = suppressed;
        if (suppressed) {
            const keep = if (self.fullscreen_button) |button| button.as(gtk.Widget) else null;
            self.targetable_patch.setDescendantsExcept(root, false, keep);
        } else {
            self.targetable_patch.restore();
        }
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
        if (self.shutting_down) return;
        self.line.shutdown();
        self.targetable_patch.restore();
        self.targetable_patch.deinit();
        self.pointer_suppressed = false;
        self.audio_menu.shutdown();
        self.subtitle_menu.shutdown();
        self.shutting_down = true;
    }

    pub fn minimumSize(self: *ControlBar) window_sizing.Size {
        const root = self.root orelse return .{ .width = 1, .height = 1 };
        // Leave room for the widest usual times.
        if (self.seek_elapsed_label) |label| label.setText("88:88:88");
        if (self.seek_duration_label) |label| label.setText(" / 88:88:88");
        defer self.updateSeekView(self.seek_view);
        const was_compact = self.compact;
        self.setCompact(false);
        const full = measuredSize(root);
        self.setCompact(true);
        const minimum = measuredSize(root);
        self.setCompact(was_compact);
        self.compact_saving = full.width - minimum.width;
        return minimum;
    }

    fn measuredSize(widget: *gtk.Widget) window_sizing.Size {
        var min_width: c_int = 0;
        var min_height: c_int = 0;
        widget.measure(.horizontal, -1, &min_width, null, null, null);
        widget.measure(.vertical, -1, &min_height, null, null, null);
        return .{ .width = @max(1, min_width), .height = @max(1, min_height) };
    }

    fn setCompact(self: *ControlBar, compact: bool) void {
        if (self.compact == compact) return;
        self.compact = compact;
        if (self.stop_button) |button| button.setVisible(@intFromBool(!compact));
        if (self.volume_scale) |scale| scale.as(gtk.Widget).setVisible(@intFromBool(!compact));
    }

    /// Fits the controls to the window. GTK never allocates the bar less than
    /// its minimum, so its own width does not tell when it is cut off.
    pub fn fitWidth(self: *ControlBar, available: c_int) void {
        if (self.shutting_down or available <= 0) return;
        const root = self.root orelse return;
        const width = measuredSize(root).width;
        self.setCompact(available < if (self.compact) width + self.compact_saving else width);
    }

    pub fn setColors(self: *ControlBar, colors: seek_line.Colors) void {
        self.line.setColors(colors);
    }

    pub fn setOpacity(self: *ControlBar, opacity: f64) void {
        self.line.setOpacity(opacity);
    }

    pub fn setWaveEnabled(self: *ControlBar, enabled: bool) void {
        self.line.setWaveEnabled(enabled);
    }

    /// Leaves the line to the welcome screen while that covers the video.
    pub fn setSubmerged(self: *ControlBar, submerged: bool) void {
        self.line.setSubmerged(submerged);
    }

    pub fn setShown(self: *ControlBar, shown: bool) void {
        self.line.setShown(shown);
        self.updateSeekTarget();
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
            var text: [:0]const u8 = "";
            if (view.enabled) {
                if (self.seek_display_time) |time| text = seekbar.formatTime(&buffer, time) orelse "";
            }
            label.setText(text.ptr);
        }
        if (self.seek_duration_label) |label| {
            var time_buffer: [16]u8 = undefined;
            var label_buffer: [20]u8 = undefined;
            var text: [:0]const u8 = "";
            if (view.enabled) if (view.duration) |duration| {
                if (seekbar.formatTime(&time_buffer, duration)) |formatted| {
                    text = formatZ(&label_buffer, " / {s}", .{formatted}) orelse "";
                }
            };
            label.setText(text.ptr);
        }
        self.syncSeekText();
        self.updateSeekTarget();
    }

    /// Screen readers get the shown time instead of the fraction.
    fn syncSeekText(self: *ControlBar) void {
        const scale = (self.seek_scale orelse return).as(gtk.Accessible);
        const elapsed = std.mem.span((self.seek_elapsed_label orelse return).getText());
        const duration = std.mem.span((self.seek_duration_label orelse return).getText());
        var buffer: [36]u8 = undefined;
        const text = formatZ(&buffer, "{s}{s}", .{ elapsed, duration }) orelse return;
        if (std.mem.eql(u8, text, self.seek_text[0..self.seek_text_len])) return;
        @memcpy(self.seek_text[0..text.len], text);
        self.seek_text_len = text.len;
        if (text.len == 0) return scale.resetProperty(.value_text);
        scale.updateProperty(.value_text, text.ptr, @as(c_int, -1));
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
        const view = self.seek_view;
        const target: ?f64 = if (!view.enabled) null else if (view.dragging) view.fraction else self.seek_hover_fraction;
        self.line.setPosition(if (view.enabled) view.fraction else null, target, view.dragging);

        const bubble = self.seek_bubble orelse return;
        const bubble_widget = bubble.as(gtk.Widget);
        var buffer: [16]u8 = undefined;
        const text: ?[:0]const u8 = if (target) |fraction| blk: {
            const time = timeForFraction(view, fraction) orelse break :blk null;
            break :blk seekbar.formatTime(&buffer, time);
        } else null;
        const hit = self.seek_hit orelse return;
        const width = hit.getWidth();
        if (text == null or width <= 0 or !self.line.shown) {
            bubble_widget.setVisible(0);
            return;
        }
        bubble.setText(text.?.ptr);
        bubble_widget.setVisible(1);
        bubble_widget.setMarginStart(0);
        var natural_width: c_int = 0;
        bubble_widget.measure(.horizontal, -1, null, &natural_width, null, null);
        const center: c_int = @intFromFloat(target.? * @as(f64, @floatFromInt(width)));
        const last = @max(8, width - natural_width - 8);
        bubble_widget.setMarginStart(std.math.clamp(center - @divTrunc(natural_width, 2), 8, last));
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

    /// The claimed press keeps pointer motion from the hover controller.
    fn onSeekDragged(gesture: *gtk.Gesture, sequence: ?*gdk.EventSequence, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down or !self.seek_view.dragging) return;
        var x: f64 = 0;
        if (gesture.getPoint(sequence, &x, null) == 0) return;
        const fraction = self.seekFraction(x) orelse return;
        self.seek_hover_fraction = fraction;
        self.handlers.seek_dragged(self.handlers.context, fraction);
    }

    fn onSeekMotion(_: *gtk.EventControllerMotion, x: f64, _: f64, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down or self.seek_view.dragging) return;
        const fraction = self.seekFraction(x) orelse return;
        if (self.seek_view.enabled) {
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

    fn onSeekCancelled(_: *gtk.Gesture, _: ?*gdk.EventSequence, self: *ControlBar) callconv(.c) void {
        if (self.shutting_down or !self.seek_view.dragging) return;
        self.seek_hover_fraction = null;
        self.handlers.seek_cancelled(self.handlers.context);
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

    fn onTrackSelected(context: *anyopaque, kind: tracks.Kind, id: ?i64) void {
        const self: *ControlBar = @ptrCast(@alignCast(context));
        if (self.shutting_down) return;
        self.handlers.track_selected(self.handlers.context, kind, id);
    }

    fn onMenuToggled(context: *anyopaque, kind: tracks.Kind, open: bool) void {
        const self: *ControlBar = @ptrCast(@alignCast(context));
        if (open) switch (kind) {
            .audio => self.subtitle_menu.close(),
            .sub => self.audio_menu.close(),
        };
        self.handlers.menu_toggled(self.handlers.context);
    }

    fn onVolumeChanged(range: *gtk.Range, self: *ControlBar) callconv(.c) void {
        if (self.updating_volume or self.shutting_down) return;
        const value = @max(0, @min(100, range.getValue()));
        self.handlers.volume_changed(self.handlers.context, value);
    }
};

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
