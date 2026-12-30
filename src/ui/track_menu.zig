// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const seek_line = @import("seek_line.zig");
const tracks = @import("../controller/tracks.zig");

pub const Handlers = struct {
    context: *anyopaque,
    select: *const fn (context: *anyopaque, kind: tracks.Kind, id: ?i64) void,
    toggled: *const fn (context: *anyopaque, kind: tracks.Kind, open: bool) void,
};

const item_data_key: [:0]const u8 = "onda-track-id";
const open_class = "onda-track-menu-open";
const off_marker: usize = 1;
/// Space to the window's edge, as wide as the bar's own, and to the wave.
const edge_gap: c_int = 12;
const check_icon = "pearl-emblem-ok-symbolic";
const menu_width: c_int = 220;
const row_height: c_int = 32;
const row_gap: c_int = 2;
/// More of them scroll.
const max_rows: c_int = 10;
/// The menu's padding and border, and the top bar with a gap below it.
const other_height: c_int = 18 + 46 + edge_gap;

/// Height of the whole rows that fit in a window `height` tall.
fn listHeight(height: c_int) c_int {
    const room = height - seek_line.strip_height - edge_gap - other_height;
    const rows = std.math.clamp(@divFloor(room + row_gap, row_height + row_gap), 1, max_rows);
    return rows * (row_height + row_gap) - row_gap;
}

fn encodeId(id: ?i64) ?*anyopaque {
    if (id) |value| {
        if (value >= 0) {
            const raw: usize = @intCast(value);
            if (raw < std.math.maxInt(usize) - 2) {
                const pointer: *anyopaque = @ptrFromInt(raw + 2);
                return pointer;
            }
        }
    }
    const marker: *anyopaque = @ptrFromInt(off_marker);
    return marker;
}

fn decodeId(data: ?*anyopaque) ?i64 {
    const raw = @intFromPtr(data);
    if (raw <= off_marker) return null;
    return @intCast(raw - 2);
}

pub const TrackMenu = struct {
    kind: tracks.Kind = .audio,
    handlers: Handlers = undefined,
    button: ?*gtk.Button = null,
    /// The window places it over the video.
    panel: ?*gtk.Widget = null,
    scroll: ?*gtk.ScrolledWindow = null,
    selected: ?*gtk.Widget = null,
    content: ?*gtk.Box = null,
    open: bool = false,
    shutting_down: bool = false,

    pub fn init(self: *TrackMenu, kind: tracks.Kind, icon: [*:0]const u8, tooltip: [*:0]const u8, handlers: Handlers) *gtk.Button {
        self.* = .{ .kind = kind, .handlers = handlers };

        const button = pearl.widgets.iconButton(icon, tooltip);
        _ = gtk.Button.signals.clicked.connect(button, *TrackMenu, onButtonClicked, self, .{});

        const content = pearl.widgets.column(row_gap);
        const content_widget = content.as(gtk.Widget);
        content_widget.addCssClass("onda-track-menu");

        const scroll = gtk.ScrolledWindow.new();
        scroll.setPolicy(.never, .automatic);
        scroll.setOverlayScrolling(0);
        scroll.setPropagateNaturalWidth(1);
        scroll.setPropagateNaturalHeight(1);
        scroll.as(gtk.Widget).setSizeRequest(menu_width, -1);
        scroll.setChild(content_widget);

        // Two widgets, because the height and the width change at their own pace.
        const card = pearl.widgets.column(0);
        card.as(gtk.Widget).addCssClass("onda-track-card");
        card.append(scroll.as(gtk.Widget));
        const panel = pearl.widgets.column(0);
        panel.append(card.as(gtk.Widget));
        const panel_widget = panel.as(gtk.Widget);
        panel_widget.addCssClass("onda-track-panel");
        panel_widget.addCssClass(switch (kind) {
            .audio => "onda-audio",
            .sub => "onda-subtitles",
        });
        panel_widget.setHalign(.end);
        panel_widget.setValign(.end);
        panel_widget.setMarginEnd(edge_gap);
        panel_widget.setMarginBottom(seek_line.strip_height + edge_gap);
        panel_widget.setCanTarget(0);
        panel_widget.setCanFocus(0);

        self.button = button;
        self.panel = panel_widget;
        self.scroll = scroll;
        self.content = content;
        self.update(&[_]tracks.Track{});
        return button;
    }

    pub fn shutdown(self: *TrackMenu) void {
        self.shutting_down = true;
        self.close();
        self.panel = null;
        self.scroll = null;
        self.selected = null;
        self.content = null;
        self.button = null;
    }

    pub fn isOpen(self: *const TrackMenu) bool {
        return self.open;
    }

    /// Whether `widget` is in the menu or its button, which handle their own clicks.
    pub fn contains(self: *const TrackMenu, widget: *gtk.Widget) bool {
        const button = if (self.button) |button| button.as(gtk.Widget) else null;
        for ([_]?*gtk.Widget{ self.panel, button }) |part| {
            const own = part orelse continue;
            if (widget == own or widget.isAncestor(own) != 0) return true;
        }
        return false;
    }

    /// Keeps the menu below the top bar of a window `height` tall.
    pub fn fit(self: *TrackMenu, height: c_int) void {
        if (self.scroll) |scroll| scroll.setMaxContentHeight(listHeight(height));
    }

    fn show(self: *TrackMenu) void {
        const panel = self.panel orelse return;
        self.open = true;
        panel.addCssClass(open_class);
        panel.setCanTarget(1);
        panel.setCanFocus(1);
        self.handlers.toggled(self.handlers.context, self.kind, true);
        self.focusSelected();
    }

    pub fn close(self: *TrackMenu) void {
        if (!self.open) return;
        self.open = false;
        const panel = self.panel orelse return;
        panel.removeCssClass(open_class);
        panel.setCanTarget(0);
        panel.setCanFocus(0);
        if (!self.shutting_down) self.handlers.toggled(self.handlers.context, self.kind, false);
    }

    /// Also scrolls to it.
    fn focusSelected(self: *TrackMenu) void {
        if (self.selected) |item| _ = item.grabFocus();
    }

    pub fn update(self: *TrackMenu, items: []const tracks.Track) void {
        if (self.shutting_down) return;
        const content = self.content orelse return;
        const content_widget = content.as(gtk.Widget);
        self.selected = null;
        while (content_widget.getFirstChild()) |child| {
            content.remove(child);
        }

        if (self.button) |button| {
            button.as(gtk.Widget).setSensitive(@intFromBool(items.len > 0));
        }
        if (items.len == 0) self.close();

        var any_selected = false;
        for (items) |track| {
            if (track.selected) {
                any_selected = true;
                break;
            }
        }

        const off_text: [:0]const u8 = switch (self.kind) {
            .audio => i18n.tr("No audio"),
            .sub => i18n.tr("No subtitles"),
        };
        self.appendItem(content, !any_selected, off_text, null);

        for (items) |track| {
            var label_buffer: [256]u8 = undefined;
            var id_buffer: [24]u8 = undefined;
            const label = track.displayLabel() orelse blk: {
                const id_text = formatZ(&id_buffer, "{d}", .{track.id}) orelse "";
                break :blk i18n.format(&label_buffer, "Track {id}", &.{.{ .name = "id", .value = id_text }}) catch i18n.tr("Track");
            };
            self.appendItem(content, track.selected, label, track.id);
        }
        if (self.open) self.focusSelected();
    }

    fn appendItem(self: *TrackMenu, content: *gtk.Box, selected: bool, text: [:0]const u8, id: ?i64) void {
        const item = pearl.widgets.menuItem(if (selected) check_icon else null, text.ptr);
        if (selected) {
            item.button.as(gtk.Widget).addCssClass("onda-track-selected");
            self.selected = item.button.as(gtk.Widget);
        }
        item.label.setWrap(0);
        item.label.setEllipsize(.end);
        item.label.setMaxWidthChars(32);
        item.label.as(gtk.Widget).setHexpand(1);
        item.button.as(gobject.Object).setData(item_data_key.ptr, encodeId(id));
        _ = gtk.Button.signals.clicked.connect(item.button, *TrackMenu, onItemClicked, self, .{});
        content.append(item.button.as(gtk.Widget));
    }

    fn onButtonClicked(_: *gtk.Button, self: *TrackMenu) callconv(.c) void {
        if (self.shutting_down) return;
        if (self.open) self.close() else self.show();
    }

    fn onItemClicked(button: *gtk.Button, self: *TrackMenu) callconv(.c) void {
        if (self.shutting_down) return;
        const data = button.as(gobject.Object).getData(item_data_key.ptr);
        const id = decodeId(data);
        self.close();
        self.handlers.select(self.handlers.context, self.kind, id);
    }
};

fn formatZ(buffer: []u8, comptime fmt: []const u8, args: anytype) ?[:0]const u8 {
    if (buffer.len == 0) return null;
    const writable = buffer[0 .. buffer.len - 1];
    const written = std.fmt.bufPrint(writable, fmt, args) catch return null;
    writable[written.len] = 0;
    return writable[0..written.len :0];
}

test "the list shows whole rows that fit the window" {
    try std.testing.expectEqual(338, listHeight(1080));
    try std.testing.expectEqual(202, listHeight(360));
    try std.testing.expectEqual(32, listHeight(100));
}

test "track menu declarations compile" {
    std.testing.refAllDecls(@This());
}
