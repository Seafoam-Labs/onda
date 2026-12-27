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

const BuiltBar = struct {
    header: *gtk.HeaderBar,
    playlist_button: *gtk.ToggleButton,
    preferences_button: *gtk.ToggleButton,
    title: *gtk.Label,
};

pub const TopBar = struct {
    handlers: Handlers = undefined,
    /// Below the compositor's title bar, if any, instead of being the title bar.
    embedded: bool = false,
    titlebar: ?*gtk.HeaderBar = null,
    overlay: ?*gtk.HeaderBar = null,
    titlebar_title: ?*gtk.Label = null,
    overlay_title: ?*gtk.Label = null,
    titlebar_playlist: ?*gtk.ToggleButton = null,
    overlay_playlist: ?*gtk.ToggleButton = null,
    titlebar_preferences: ?*gtk.ToggleButton = null,
    overlay_preferences: ?*gtk.ToggleButton = null,
    updating_playlist: bool = false,
    updating_preferences: bool = false,
    overlay_allowed: bool = false,
    controls_visible: bool = true,
    pinned_visible: bool = false,
    pointer_suppressed: bool = false,
    shutting_down: bool = false,

    pub fn init(self: *TopBar, handlers: Handlers, embedded: bool) void {
        self.* = .{ .handlers = handlers, .embedded = embedded };

        const titlebar = self.buildBar(!embedded);
        self.titlebar = titlebar.header;
        self.titlebar_title = titlebar.title;
        self.titlebar_playlist = titlebar.playlist_button;
        self.titlebar_preferences = titlebar.preferences_button;

        const overlay = self.buildBar(false);
        self.overlay = overlay.header;
        self.overlay_title = overlay.title;
        self.overlay_playlist = overlay.playlist_button;
        self.overlay_preferences = overlay.preferences_button;
        const overlay_widget = overlay.header.as(gtk.Widget);
        overlay_widget.addCssClass("onda-top-bar-overlay");
        overlay_widget.addCssClass("onda-topbar-hidden");
        overlay_widget.setHalign(.fill);
        overlay_widget.setValign(.start);
        overlay_widget.setHexpand(1);
        overlay_widget.setCanTarget(0);
        overlay_widget.setCanFocus(0);

        self.updateOverlay();
    }

    fn buildBar(self: *TopBar, with_window_controls: bool) BuiltBar {
        const header = gtk.HeaderBar.new();
        const bar_widget = header.as(gtk.Widget);
        bar_widget.addCssClass("onda-top-bar");
        if (with_window_controls) {
            bar_widget.addCssClass("onda-top-bar-titlebar");
        } else {
            header.setShowTitleButtons(0);
        }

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

        return .{
            .header = header,
            .playlist_button = playlist,
            .preferences_button = preferences,
            .title = title,
        };
    }

    pub fn shutdown(self: *TopBar) void {
        self.shutting_down = true;
    }

    pub fn minimumSize(self: *const TopBar) window_sizing.Size {
        // An embedded bar is hidden in fullscreen, and then measures as 0.
        const header = (if (self.embedded) self.overlay else self.titlebar) orelse return .{ .width = 1, .height = 1 };
        const widget = header.as(gtk.Widget);
        var min_width: c_int = 0;
        var natural_width: c_int = 0;
        widget.measure(.horizontal, -1, &min_width, &natural_width, null, null);
        var min_height: c_int = 0;
        var natural_height: c_int = 0;
        widget.measure(.vertical, -1, &min_height, &natural_height, null, null);
        return .{ .width = @max(1, min_width), .height = @max(1, min_height) };
    }

    pub fn height(self: *const TopBar) c_int {
        return self.minimumSize().height;
    }

    pub fn setTitle(self: *TopBar, text: [*:0]const u8) void {
        if (self.titlebar_title) |label| label.setText(text);
        if (self.overlay_title) |label| label.setText(text);
    }

    pub fn setPlaylistOpen(self: *TopBar, open: bool) void {
        self.updating_playlist = true;
        if (self.titlebar_playlist) |button| self.syncPlaylistButton(button, open);
        if (self.overlay_playlist) |button| self.syncPlaylistButton(button, open);
        self.updating_playlist = false;

        const tooltip = if (open) i18n.tr("Hide playlist") else i18n.tr("Show playlist");
        if (self.titlebar_playlist) |button| self.syncPlaylistTooltip(button, tooltip);
        if (self.overlay_playlist) |button| self.syncPlaylistTooltip(button, tooltip);
    }

    fn syncPlaylistButton(_: *TopBar, button: *gtk.ToggleButton, open: bool) void {
        if (button.getActive() != @intFromBool(open)) button.setActive(@intFromBool(open));
    }

    fn syncPlaylistTooltip(_: *TopBar, button: *gtk.ToggleButton, tooltip: [:0]const u8) void {
        const widget = button.as(gtk.Widget);
        widget.setTooltipText(tooltip.ptr);
        pearl.widgets.name(widget, tooltip.ptr);
    }

    pub fn setPreferencesOpen(self: *TopBar, open: bool) void {
        self.updating_preferences = true;
        if (self.titlebar_preferences) |button| self.syncToggle(button, open);
        if (self.overlay_preferences) |button| self.syncToggle(button, open);
        self.updating_preferences = false;
    }

    fn syncToggle(_: *TopBar, button: *gtk.ToggleButton, active: bool) void {
        if (button.getActive() != @intFromBool(active)) button.setActive(@intFromBool(active));
    }

    pub fn setControlsVisible(self: *TopBar, visible: bool) void {
        self.controls_visible = visible;
        self.updateOverlay();
    }

    pub fn setPinnedVisible(self: *TopBar, visible: bool) void {
        self.pinned_visible = visible;
        self.updateOverlay();
    }

    pub fn setFullscreen(self: *TopBar, fullscreen: bool) void {
        self.overlay_allowed = fullscreen;
        // GTK does this for a real title bar.
        if (self.embedded) {
            if (self.titlebar) |header| header.as(gtk.Widget).setVisible(@intFromBool(!fullscreen));
        }
        self.updateOverlay();
    }

    pub fn setPointerSuppressed(self: *TopBar, suppressed: bool) void {
        if (self.pointer_suppressed == suppressed) return;
        self.pointer_suppressed = suppressed;
        self.updateOverlay();
    }

    fn updateOverlay(self: *TopBar) void {
        const overlay = self.overlay orelse return;
        const widget = overlay.as(gtk.Widget);
        const show = self.overlay_allowed and (self.controls_visible or self.pinned_visible);
        if (show) {
            widget.removeCssClass("onda-topbar-hidden");
        } else {
            widget.addCssClass("onda-topbar-hidden");
        }
        const interactive = show and !self.pointer_suppressed;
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
