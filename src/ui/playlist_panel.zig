// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gio = @import("gio2");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const playlist = @import("../controller/playlist.zig");

pub const Handlers = struct {
    context: *anyopaque,
    play_index: *const fn (context: *anyopaque, index: u32) void,
    close: *const fn (context: *anyopaque) void,
};

pub const PlaylistPanel = struct {
    handlers: Handlers = undefined,
    root: ?*gtk.Widget = null,
    list_view: ?*gtk.ListView = null,
    selection: ?*gtk.SingleSelection = null,
    store: ?*gio.ListStore = null,
    scroll: ?*gtk.ScrolledWindow = null,
    empty_state: ?*gtk.Widget = null,
    title_label: ?*gtk.Label = null,
    entry_count: u32 = 0,
    count: ?i64 = null,
    visible: bool = false,
    syncing: bool = false,
    pointer_suppressed: bool = false,
    shutting_down: bool = false,

    pub fn init(self: *PlaylistPanel, handlers: Handlers) *gtk.Widget {
        self.* = .{ .handlers = handlers };

        const card = pearl.widgets.card();
        const root = card.as(gtk.Widget);
        root.addCssClass("onda-playlist-panel");
        root.setHalign(.end);
        root.setValign(.fill);
        root.setHexpand(0);
        root.setSizeRequest(300, -1);
        root.setMarginStart(16);
        root.setMarginEnd(16);
        root.setMarginTop(16);
        root.setMarginBottom(16);
        card.setSpacing(10);

        const header = pearl.widgets.row(8);
        const header_widget = header.as(gtk.Widget);
        header_widget.setHexpand(1);
        const title = pearl.widgets.label(i18n.tr("Playlist").ptr, "pearl-card-title");
        title.setWrap(0);
        title.as(gtk.Widget).setHexpand(1);
        header.append(title.as(gtk.Widget));
        const close = pearl.widgets.iconButton("pearl-window-close-symbolic", i18n.tr("Close playlist").ptr);
        _ = gtk.Button.signals.clicked.connect(close, *PlaylistPanel, onCloseClicked, self, .{});
        header.append(close.as(gtk.Widget));
        card.append(header_widget);

        const scroll = gtk.ScrolledWindow.new();
        const scroll_widget = scroll.as(gtk.Widget);
        scroll_widget.setHexpand(1);
        scroll_widget.setVexpand(1);
        scroll.setPolicy(.never, .automatic);

        const store = gio.ListStore.new(gtk.StringObject.getGObjectType());
        const selection = gtk.SingleSelection.new(store.as(gio.ListModel));
        selection.setAutoselect(0);
        selection.setCanUnselect(1);
        _ = gtk.SelectionModel.signals.selection_changed.connect(
            selection.as(gtk.SelectionModel),
            *PlaylistPanel,
            onSelectionChanged,
            self,
            .{},
        );

        const factory = gtk.SignalListItemFactory.new();
        _ = gtk.SignalListItemFactory.signals.setup.connect(factory, *PlaylistPanel, onSetup, self, .{});
        _ = gtk.SignalListItemFactory.signals.bind.connect(factory, *PlaylistPanel, onBind, self, .{});
        const list_view = gtk.ListView.new(
            selection.as(gtk.SelectionModel),
            factory.as(gtk.ListItemFactory),
        );
        list_view.as(gtk.Widget).addCssClass("onda-playlist-list");
        list_view.setShowSeparators(0);
        scroll.setChild(list_view.as(gtk.Widget));
        card.append(scroll_widget);

        const empty_title = pearl.widgets.label(i18n.tr("Playlist is empty").ptr, null);
        const empty_detail = pearl.widgets.label(i18n.tr("Open files or drop them here to add them.").ptr, "pearl-secondary");
        const empty = pearl.widgets.status(.empty, empty_title, empty_detail);
        const empty_widget = empty.as(gtk.Widget);
        empty_widget.setHexpand(1);
        empty_widget.setValign(.center);
        empty_widget.setVexpand(1);
        card.append(empty_widget);

        root.addCssClass("onda-playlist-hidden");
        root.setCanTarget(0);
        root.setCanFocus(0);

        self.root = root;
        self.scroll = scroll;
        self.list_view = list_view;
        self.selection = selection;
        self.store = store;
        self.empty_state = empty_widget;
        self.title_label = title;
        self.updateTitle();
        self.updateContentVisibility();
        return root;
    }

    pub fn shutdown(self: *PlaylistPanel) void {
        self.shutting_down = true;
    }

    pub fn setPointerSuppressed(self: *PlaylistPanel, suppressed: bool) void {
        if (self.pointer_suppressed == suppressed) return;
        self.pointer_suppressed = suppressed;
        const root = self.root orelse return;
        if (suppressed) {
            root.setCanTarget(0);
        } else if (self.visible) {
            root.setCanTarget(1);
        }
    }

    pub fn setBottomMargin(self: *PlaylistPanel, margin: c_int) void {
        const root = self.root orelse return;
        root.setMarginBottom(@max(16, margin));
    }

    pub fn setTopMargin(self: *PlaylistPanel, margin: c_int) void {
        const root = self.root orelse return;
        root.setMarginTop(@max(16, margin));
    }

    pub fn setVisible(self: *PlaylistPanel, visible: bool) void {
        const root = self.root orelse return;
        self.visible = visible;
        if (visible) {
            root.removeCssClass("onda-playlist-hidden");
            root.setCanTarget(@intFromBool(!self.pointer_suppressed));
            root.setCanFocus(1);
            self.scrollToCurrent();
        } else {
            root.addCssClass("onda-playlist-hidden");
            root.setCanTarget(0);
            root.setCanFocus(0);
        }
    }

    pub fn setEntries(self: *PlaylistPanel, mirror: *const playlist.Mirror) void {
        const store = self.store orelse return;
        if (self.shutting_down) return;

        self.syncing = true;
        store.removeAll();
        for (mirror.entries.items) |*entry| {
            const object = gtk.StringObject.new(entry.displayLabel().ptr);
            store.append(object.as(gobject.Object));
            object.unref();
        }
        self.entry_count = @intCast(mirror.entries.items.len);
        self.syncing = false;

        self.updateTitle();
        self.updateContentVisibility();
        self.setCurrent(mirror.pos);
    }

    pub fn setPos(self: *PlaylistPanel, pos: ?i64) void {
        self.setCurrent(pos);
    }

    pub fn setCount(self: *PlaylistPanel, count: ?i64) void {
        self.count = count;
        self.updateTitle();
    }

    fn effectiveCount(self: *const PlaylistPanel) u64 {
        if (self.count) |count| {
            if (count >= 0) return @intCast(count);
        }
        return self.entry_count;
    }

    fn updateTitle(self: *PlaylistPanel) void {
        const label = self.title_label orelse return;
        const count = self.effectiveCount();
        if (count == 0) {
            label.setText(i18n.tr("Playlist").ptr);
            return;
        }
        var buffer: [64]u8 = undefined;
        var number_buffer: [24]u8 = undefined;
        const number = formatZ(&number_buffer, "{d}", .{count}) orelse {
            label.setText(i18n.tr("Playlist").ptr);
            return;
        };
        const text = i18n.format(&buffer, "Playlist ({count})", &.{.{ .name = "count", .value = number }}) catch i18n.tr("Playlist");
        label.setText(text.ptr);
    }

    fn updateContentVisibility(self: *PlaylistPanel) void {
        const empty = self.entry_count == 0;
        if (self.scroll) |scroll| scroll.as(gtk.Widget).setVisible(@intFromBool(!empty));
        if (self.empty_state) |state| state.setVisible(@intFromBool(empty));
    }

    fn setCurrent(self: *PlaylistPanel, pos: ?i64) void {
        const selection = self.selection orelse return;
        var target: c_uint = gtk.INVALID_LIST_POSITION;
        if (pos) |value| {
            if (value >= 0) {
                const index: u64 = @intCast(value);
                if (index < self.entry_count) target = @intCast(index);
            }
        }
        if (selection.getSelected() != target) {
            self.syncing = true;
            selection.setSelected(target);
            self.syncing = false;
        }
        if (self.visible) self.scrollToCurrent();
    }

    fn scrollToCurrent(self: *PlaylistPanel) void {
        const selection = self.selection orelse return;
        const list_view = self.list_view orelse return;
        const selected = selection.getSelected();
        if (selected == gtk.INVALID_LIST_POSITION or selected >= self.entry_count) return;
        list_view.scrollTo(selected, .flags_none, null);
    }

    fn onSelectionChanged(_: *gtk.SelectionModel, _: c_uint, _: c_uint, self: *PlaylistPanel) callconv(.c) void {
        if (self.shutting_down or self.syncing) return;
        const selection = self.selection orelse return;
        const selected = selection.getSelected();
        if (selected == gtk.INVALID_LIST_POSITION or selected >= self.entry_count) return;
        self.handlers.play_index(self.handlers.context, selected);
    }

    fn onCloseClicked(_: *gtk.Button, self: *PlaylistPanel) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.close(self.handlers.context);
    }

    fn onSetup(_: *gtk.SignalListItemFactory, object: *gobject.Object, self: *PlaylistPanel) callconv(.c) void {
        if (self.shutting_down) return;
        const item = gobject.ext.cast(gtk.ListItem, object) orelse return;
        const row = pearl.widgets.row(8);
        const row_widget = row.as(gtk.Widget);
        row_widget.addCssClass("pearl-list-row");
        row_widget.setHexpand(1);

        const index = pearl.widgets.label("", "pearl-secondary");
        const index_widget = index.as(gtk.Widget);
        index_widget.addCssClass("onda-playlist-index");
        index_widget.setHexpand(0);
        index.setXalign(1);
        row.append(index_widget);

        const title = pearl.widgets.label("", null);
        const title_widget = title.as(gtk.Widget);
        title.setWrap(0);
        title.setEllipsize(.end);
        title_widget.setHexpand(1);
        row.append(title_widget);

        item.setChild(row_widget);
    }

    fn onBind(_: *gtk.SignalListItemFactory, object: *gobject.Object, self: *PlaylistPanel) callconv(.c) void {
        if (self.shutting_down) return;
        const item = gobject.ext.cast(gtk.ListItem, object) orelse return;
        const row = item.getChild() orelse return;
        const index_widget = row.getFirstChild() orelse return;
        const title_widget = index_widget.getNextSibling() orelse return;
        const index_label = gobject.ext.cast(gtk.Label, index_widget) orelse return;
        const title_label = gobject.ext.cast(gtk.Label, title_widget) orelse return;
        const model_item = item.getItem() orelse return;
        const string_object = gobject.ext.cast(gtk.StringObject, model_item) orelse return;
        const text = string_object.getString();

        var buffer: [24]u8 = undefined;
        const position = item.getPosition();
        if (formatZ(&buffer, "{d}", .{@as(u64, position) + 1})) |index_text| {
            index_label.setText(index_text.ptr);
        }
        title_label.setText(text);
        title_label.as(gtk.Widget).setTooltipText(text);
        item.setAccessibleLabel(text);
    }
};

fn formatZ(buffer: []u8, comptime fmt: []const u8, args: anytype) ?[:0]const u8 {
    if (buffer.len == 0) return null;
    const writable = buffer[0 .. buffer.len - 1];
    const written = std.fmt.bufPrint(writable, fmt, args) catch return null;
    writable[written.len] = 0;
    return writable[0..written.len :0];
}

test "playlist panel declarations compile" {
    std.testing.refAllDecls(@This());
}
