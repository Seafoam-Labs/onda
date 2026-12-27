// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const window_sizing = @import("../controller/window_sizing.zig");

pub const Handlers = struct {
    context: *anyopaque,
    open_file: *const fn (context: *anyopaque) void,
    playlist_toggle: *const fn (context: *anyopaque) void,
    preferences_toggle: *const fn (context: *anyopaque) void,
};

/// The title, Open, Playlist and Preferences. It lies over the video and shows
/// with the controls, in a window and in fullscreen.
pub const TopBar = struct {
    handlers: Handlers = undefined,
    header: ?*gtk.HeaderBar = null,
    title: ?*gtk.Label = null,
    playlist_button: ?*gtk.ToggleButton = null,
    preferences_button: ?*gtk.ToggleButton = null,
    /// Off when the compositor draws them.
    window_buttons: bool = true,
    updating_playlist: bool = false,
    updating_preferences: bool = false,
    controls_visible: bool = true,
    pinned_visible: bool = false,
    pointer_suppressed: bool = false,
    shutting_down: bool = false,

    pub fn init(self: *TopBar, handlers: Handlers, window_buttons: bool) *gtk.Widget {
        self.* = .{ .handlers = handlers, .window_buttons = window_buttons };
        const header = gtk.HeaderBar.new();
        const bar_widget = header.as(gtk.Widget);
        bar_widget.addCssClass("onda-top-bar");
        bar_widget.setHalign(.fill);
        bar_widget.setValign(.start);
        bar_widget.setHexpand(1);
        header.setShowTitleButtons(@intFromBool(window_buttons));

        const title_spacer = gtk.Label.new("");
        header.setTitleWidget(title_spacer.as(gtk.Widget));

        const title = pearl.widgets.label("", null);
        title.setWrap(0);
        title.setSingleLineMode(1);
        title.setEllipsize(.end);
        title.as(gtk.Widget).addCssClass("onda-top-bar-title");
        title.as(gtk.Widget).setHexpand(0);
        header.packStart(title.as(gtk.Widget));

        // HeaderBar prepends each end-packed child, so pack in reverse order.
        const preferences = gtk.ToggleButton.new();
        const preferences_button = preferences.as(gtk.Button);
        preferences_button.setChild(pearl.widgets.icon("pearl-emblem-system-symbolic").as(gtk.Widget));
        const preferences_widget = preferences.as(gtk.Widget);
        preferences_widget.addCssClass("pearl-icon");
        const preferences_tooltip = i18n.tr("Preferences");
        preferences_widget.setTooltipText(preferences_tooltip.ptr);
        pearl.widgets.name(preferences_widget, preferences_tooltip.ptr);
        _ = gtk.ToggleButton.signals.toggled.connect(preferences, *TopBar, onPreferencesToggled, self, .{});
        header.packEnd(preferences_widget);

        const playlist = gtk.ToggleButton.new();
        const playlist_button = playlist.as(gtk.Button);
        playlist_button.setChild(pearl.widgets.icon("pearl-media-playlist-symbolic").as(gtk.Widget));
        const playlist_widget = playlist.as(gtk.Widget);
        playlist_widget.addCssClass("pearl-icon");
        const playlist_tooltip = i18n.tr("Show playlist");
        playlist_widget.setTooltipText(playlist_tooltip.ptr);
        pearl.widgets.name(playlist_widget, playlist_tooltip.ptr);
        _ = gtk.ToggleButton.signals.toggled.connect(playlist, *TopBar, onPlaylistToggled, self, .{});
        header.packEnd(playlist_widget);

        const open = pearl.widgets.iconButton("pearl-document-open-symbolic", i18n.tr("Open").ptr);
        _ = gtk.Button.signals.clicked.connect(open, *TopBar, onOpenClicked, self, .{});
        header.packEnd(open.as(gtk.Widget));

        self.header = header;
        self.title = title;
        self.playlist_button = playlist;
        self.preferences_button = preferences;
        self.update();
        return bar_widget;
    }

    pub fn shutdown(self: *TopBar) void {
        self.shutting_down = true;
    }

    pub fn minimumSize(self: *const TopBar) window_sizing.Size {
        const header = self.header orelse return .{ .width = 1, .height = 1 };
        const widget = header.as(gtk.Widget);
        var min_width: c_int = 0;
        widget.measure(.horizontal, -1, &min_width, null, null, null);
        var min_height: c_int = 0;
        widget.measure(.vertical, -1, &min_height, null, null, null);
        return .{ .width = @max(1, min_width), .height = @max(1, min_height) };
    }

    pub fn height(self: *const TopBar) c_int {
        return self.minimumSize().height;
    }

    pub fn setTitle(self: *TopBar, text: [*:0]const u8) void {
        if (self.title) |label| label.setText(text);
    }

    pub fn setPlaylistOpen(self: *TopBar, open: bool) void {
        const button = self.playlist_button orelse return;
        self.updating_playlist = true;
        button.setActive(@intFromBool(open));
        self.updating_playlist = false;

        const tooltip = if (open) i18n.tr("Hide playlist") else i18n.tr("Show playlist");
        const widget = button.as(gtk.Widget);
        widget.setTooltipText(tooltip.ptr);
        pearl.widgets.name(widget, tooltip.ptr);
    }

    pub fn setPreferencesOpen(self: *TopBar, open: bool) void {
        // The bar then looks like part of the settings screen.
        if (self.header) |header| {
            const widget = header.as(gtk.Widget);
            if (open) widget.addCssClass("onda-settings-open") else widget.removeCssClass("onda-settings-open");
        }
        const button = self.preferences_button orelse return;
        self.updating_preferences = true;
        button.setActive(@intFromBool(open));
        self.updating_preferences = false;
    }

    pub fn shown(self: *const TopBar) bool {
        return self.controls_visible or self.pinned_visible;
    }

    pub fn setControlsVisible(self: *TopBar, visible: bool) void {
        self.controls_visible = visible;
        self.update();
    }

    pub fn setPinnedVisible(self: *TopBar, visible: bool) void {
        self.pinned_visible = visible;
        self.update();
    }

    pub fn setFullscreen(self: *TopBar, fullscreen: bool) void {
        if (self.header) |header| header.setShowTitleButtons(@intFromBool(self.window_buttons and !fullscreen));
    }

    pub fn setPointerSuppressed(self: *TopBar, suppressed: bool) void {
        if (self.pointer_suppressed == suppressed) return;
        self.pointer_suppressed = suppressed;
        self.update();
    }

    fn update(self: *TopBar) void {
        const header = self.header orelse return;
        const widget = header.as(gtk.Widget);
        if (self.shown()) {
            widget.removeCssClass("onda-topbar-hidden");
        } else {
            widget.addCssClass("onda-topbar-hidden");
        }
        const interactive = self.shown() and !self.pointer_suppressed;
        widget.setCanTarget(@intFromBool(interactive));
        widget.setCanFocus(@intFromBool(interactive));
    }

    fn onOpenClicked(_: *gtk.Button, self: *TopBar) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.open_file(self.handlers.context);
    }

    fn onPlaylistToggled(_: *gtk.ToggleButton, self: *TopBar) callconv(.c) void {
        if (self.shutting_down or self.updating_playlist) return;
        self.handlers.playlist_toggle(self.handlers.context);
    }

    fn onPreferencesToggled(_: *gtk.ToggleButton, self: *TopBar) callconv(.c) void {
        if (self.shutting_down or self.updating_preferences) return;
        self.handlers.preferences_toggle(self.handlers.context);
    }
};

test "top bar declarations compile" {
    std.testing.refAllDecls(@This());
}
