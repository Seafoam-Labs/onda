// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const tracks = @import("../controller/tracks.zig");

pub const Handlers = struct {
    context: *anyopaque,
    select: *const fn (context: *anyopaque, kind: tracks.Kind, id: ?i64) void,
};

const item_data_key: [:0]const u8 = "onda-track-id";
const open_class = "onda-track-popover-open";
const off_marker: usize = 1;
/// Clears the seek line above the button.
const menu_offset = -22;
const check_icon = "pearl-emblem-ok-symbolic";
const menu_width: c_int = 220;
/// Room for about ten rows before the popover starts scrolling.
const max_content_height: c_int = 320;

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
    popover: ?*gtk.Popover = null,
    content: ?*gtk.Box = null,
    open: bool = false,
    shutting_down: bool = false,

    pub fn init(self: *TrackMenu, kind: tracks.Kind, icon: [*:0]const u8, tooltip: [*:0]const u8, handlers: Handlers) *gtk.Button {
        self.* = .{ .kind = kind, .handlers = handlers };

        const button = pearl.widgets.iconButton(icon, tooltip);
        _ = gtk.Button.signals.clicked.connect(button, *TrackMenu, onButtonClicked, self, .{});

        const content = pearl.widgets.column(2);
        const content_widget = content.as(gtk.Widget);
        content_widget.addCssClass("onda-track-menu");
        content_widget.setSizeRequest(menu_width, -1);

        const scroll = gtk.ScrolledWindow.new();
        scroll.setPolicy(.never, .automatic);
        scroll.setOverlayScrolling(0);
        scroll.setPropagateNaturalWidth(1);
        scroll.setPropagateNaturalHeight(1);
        scroll.setMaxContentWidth(menu_width);
        scroll.setMaxContentHeight(max_content_height);
        scroll.setChild(content_widget);

        const popover = gtk.Popover.new();
        popover.as(gtk.Widget).setParent(button.as(gtk.Widget));
        popover.as(gtk.Widget).addCssClass("onda-track-popover");
        popover.setHasArrow(0);
        popover.setPosition(.top);
        popover.setOffset(0, menu_offset);
        popover.setAutohide(1);
        popover.setChild(scroll.as(gtk.Widget));
        _ = gtk.Popover.signals.closed.connect(popover, *TrackMenu, onClosed, self, .{});

        self.button = button;
        self.popover = popover;
        self.content = content;
        self.update(&[_]tracks.Track{});
        return button;
    }

    pub fn shutdown(self: *TrackMenu) void {
        self.shutting_down = true;
        self.close();
        if (self.popover) |popover| {
            popover.as(gtk.Widget).unparent();
            self.popover = null;
        }
        self.content = null;
        self.button = null;
    }

    pub fn isOpen(self: *const TrackMenu) bool {
        return self.open;
    }

    pub fn close(self: *TrackMenu) void {
        if (self.popover) |popover| {
            if (self.open) popover.popdown();
        }
        self.open = false;
    }

    pub fn update(self: *TrackMenu, items: []const tracks.Track) void {
        if (self.shutting_down) return;
        const content = self.content orelse return;
        const content_widget = content.as(gtk.Widget);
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
        self.appendItem(content, if (any_selected) null else check_icon, off_text, null);

        for (items) |track| {
            var label_buffer: [256]u8 = undefined;
            var id_buffer: [24]u8 = undefined;
            const label = track.displayLabel() orelse blk: {
                const id_text = formatZ(&id_buffer, "{d}", .{track.id}) orelse "";
                break :blk i18n.format(&label_buffer, "Track {id}", &.{.{ .name = "id", .value = id_text }}) catch i18n.tr("Track");
            };
            self.appendItem(content, if (track.selected) check_icon else null, label, track.id);
        }
    }

    fn appendItem(self: *TrackMenu, content: *gtk.Box, symbol: ?[*:0]const u8, text: [:0]const u8, id: ?i64) void {
        const item = pearl.widgets.menuItem(symbol, text.ptr);
        item.label.setWrap(0);
        item.label.setEllipsize(.end);
        item.label.setMaxWidthChars(32);
        item.label.as(gtk.Widget).setHexpand(1);
        item.button.as(gobject.Object).setData(item_data_key.ptr, encodeId(id));
        _ = gtk.Button.signals.clicked.connect(item.button, *TrackMenu, onItemClicked, self, .{});
        content.append(item.button.as(gtk.Widget));
    }

    fn onClosed(popover: *gtk.Popover, self: *TrackMenu) callconv(.c) void {
        self.open = false;
        popover.as(gtk.Widget).removeCssClass(open_class);
    }

    fn onButtonClicked(_: *gtk.Button, self: *TrackMenu) callconv(.c) void {
        if (self.shutting_down) return;
        const popover = self.popover orelse return;
        if (self.open) {
            self.close();
            return;
        }
        self.open = true;
        const widget = popover.as(gtk.Widget);
        widget.removeCssClass(open_class);
        popover.popup();
        if (!self.reducedMotion()) widget.addCssClass(open_class);
    }

    fn reducedMotion(self: *const TrackMenu) bool {
        const button = self.button orelse return false;
        const root = button.as(gtk.Widget).getRoot() orelse return false;
        return root.as(gtk.Widget).hasCssClass("pearl-reduced-motion") != 0;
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

test "track menu declarations compile" {
    std.testing.refAllDecls(@This());
}
