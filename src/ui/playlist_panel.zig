// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const gio = @import("gio2");
const glib = @import("glib2");
const gobject = @import("gobject2");
const graphene = @import("graphene1");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const playlist = @import("../controller/playlist.zig");

const row_index_key: [:0]const u8 = "onda-playlist-row-index";
const row_watched_key: [:0]const u8 = "onda-playlist-row-watched";
const row_pointed_key: [:0]const u8 = "onda-playlist-row-pointed";
const remove_index_key: [:0]const u8 = "onda-playlist-remove-index";
const drag_payload_prefix: []const u8 = "onda-playlist:";
const animation_ms: c_uint = 240;
const pending_move_timeout_ms: c_uint = 1500;

pub const Handlers = struct {
    context: *anyopaque,
    play_index: *const fn (context: *anyopaque, index: u32) void,
    move: *const fn (context: *anyopaque, from: u32, to: u32) bool,
    remove: *const fn (context: *anyopaque, index: u32) void,
    add_files: *const fn (context: *anyopaque) void,
};

pub const PlaylistPanel = struct {
    allocator: std.mem.Allocator = std.heap.c_allocator,
    handlers: Handlers = undefined,
    root: ?*gtk.Widget = null,
    content: ?*gtk.Widget = null,
    list_view: ?*gtk.ListView = null,
    selection: ?*gtk.SingleSelection = null,
    store: ?*gio.ListStore = null,
    scroll: ?*gtk.ScrolledWindow = null,
    empty_state: ?*gtk.Widget = null,
    title_label: ?*gtk.Label = null,
    entry_count: u32 = 0,
    count: ?i64 = null,
    current_pos: ?i64 = null,
    visible: bool = false,
    syncing: bool = false,
    drag_handled: bool = false,
    pointer_suppressed: bool = false,
    shutting_down: bool = false,
    row_widgets: std.AutoHashMapUnmanaged(usize, *gtk.Widget) = .empty,
    entry_ids: std.ArrayList(?i64) = .empty,
    entries_generation: u64 = 0,
    pending_move: ?PendingMove = null,
    pending_move_clear_source: c_uint = 0,
    animation_from: usize = 0,
    animation_to: usize = 0,
    animation_wait_frames: u8 = 0,
    animation_sequence: u64 = 0,
    animation_tick_id: c_uint = 0,
    animation_clear_source: c_uint = 0,
    animation_provider: ?*gtk.CssProvider = null,
    animation_display: ?*gdk.Display = null,

    const PendingMove = struct {
        from: usize,
        to: usize,
    };

    pub fn init(self: *PlaylistPanel, allocator: std.mem.Allocator, handlers: Handlers) *gtk.Widget {
        self.* = .{ .allocator = allocator, .handlers = handlers };

        const panel = pearl.widgets.column(0);
        const root = panel.as(gtk.Widget);
        root.addCssClass("onda-playlist-panel");
        root.setHalign(.end);
        root.setValign(.fill);
        root.setHexpand(0);
        root.setSizeRequest(330, -1);
        const card = pearl.widgets.column(6);
        const content_widget = card.as(gtk.Widget);
        content_widget.addCssClass("onda-playlist-content");
        content_widget.setVexpand(1);
        panel.append(content_widget);

        const header = pearl.widgets.row(8);
        const header_widget = header.as(gtk.Widget);
        header_widget.addCssClass("onda-playlist-header");
        header_widget.setHexpand(1);
        const title = pearl.widgets.label(i18n.tr("Playlist").ptr, "pearl-card-title");
        title.setWrap(0);
        title.as(gtk.Widget).setHexpand(1);
        header.append(title.as(gtk.Widget));
        const add = pearl.widgets.iconButton("pearl-list-add-symbolic", i18n.tr("Add files to playlist").ptr);
        _ = gtk.Button.signals.clicked.connect(add, *PlaylistPanel, onAddClicked, self, .{});
        header.append(add.as(gtk.Widget));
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

        const factory = gtk.SignalListItemFactory.new();
        _ = gtk.SignalListItemFactory.signals.setup.connect(factory, *PlaylistPanel, onSetup, self, .{});
        _ = gtk.SignalListItemFactory.signals.bind.connect(factory, *PlaylistPanel, onBind, self, .{});
        _ = gtk.SignalListItemFactory.signals.unbind.connect(factory, *PlaylistPanel, onUnbind, self, .{});
        const list_view = gtk.ListView.new(
            selection.as(gtk.SelectionModel),
            factory.as(gtk.ListItemFactory),
        );
        list_view.as(gtk.Widget).addCssClass("onda-playlist-list");
        list_view.setShowSeparators(0);
        list_view.setEnableRubberband(0);
        list_view.setSingleClickActivate(1);
        _ = gtk.ListView.signals.activate.connect(list_view, *PlaylistPanel, onActivate, self, .{});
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
        self.content = content_widget;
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
        if (self.shutting_down) return;
        self.shutting_down = true;
        if (self.animation_tick_id != 0) {
            if (self.list_view) |list_view| list_view.as(gtk.Widget).removeTickCallback(self.animation_tick_id);
            self.animation_tick_id = 0;
        }
        if (self.animation_clear_source != 0) {
            _ = glib.Source.remove(self.animation_clear_source);
            self.animation_clear_source = 0;
        }
        if (self.pending_move_clear_source != 0) {
            _ = glib.Source.remove(self.pending_move_clear_source);
            self.pending_move_clear_source = 0;
        }
        self.pending_move = null;
        if (self.animation_provider) |provider| {
            if (self.animation_display) |display| {
                gtk.StyleContext.removeProviderForDisplay(display, provider.as(gtk.StyleProvider));
            }
            provider.unref();
            self.animation_provider = null;
            self.animation_display = null;
        }
        self.row_widgets.deinit(self.allocator);
        self.row_widgets = .empty;
        self.entry_ids.deinit(self.allocator);
        self.entry_ids = .empty;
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

    /// Room for a bar over the panel's top or bottom edge.
    pub const Inset = struct { size: c_int, ends_there: bool };

    /// Keeps the content clear of the bars. The panel itself ends at a translucent
    /// bar, which would look more solid over it.
    pub fn setInsets(self: *PlaylistPanel, top: Inset, bottom: Inset) void {
        const root = self.root orelse return;
        const content = self.content orelse return;
        root.setMarginTop(if (top.ends_there) top.size else 0);
        content.setMarginTop(if (top.ends_there) 0 else top.size);
        root.setMarginBottom(if (bottom.ends_there) bottom.size else 0);
        content.setMarginBottom(if (bottom.ends_there) 0 else bottom.size);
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
        // mpv resends the whole playlist on each track change.
        if (self.pending_move == null and self.showsEntries(store, mirror)) {
            self.setCurrent(mirror.pos);
            return;
        }

        self.syncing = true;
        store.removeAll();
        self.entry_ids.clearRetainingCapacity();
        for (mirror.entries.items) |*entry| {
            const label = entry.displayLabel();
            const repaired = if (std.unicode.utf8ValidateSlice(label))
                null
            else
                glib.utf8MakeValid(label.ptr, @intCast(label.len));
            defer if (repaired) |text| glib.free(@ptrCast(text));
            const text: [*:0]const u8 = if (repaired) |value| value else label.ptr;
            const object = gtk.StringObject.new(text);
            store.append(object.as(gobject.Object));
            object.unref();
            self.entry_ids.append(self.allocator, entry.id) catch |err| {
                std.log.warn("failed to track playlist entry id: {s}", .{@errorName(err)});
            };
        }
        self.entry_count = @intCast(mirror.entries.items.len);
        self.entries_generation +%= 1;
        self.syncing = false;

        self.updateTitle();
        self.updateContentVisibility();
        self.setCurrent(mirror.pos);

        if (self.pending_move_clear_source != 0) {
            _ = glib.Source.remove(self.pending_move_clear_source);
            self.pending_move_clear_source = 0;
        }
        if (self.pending_move) |move_info| {
            self.pending_move = null;
            if (move_info.from < self.entry_count and move_info.to < self.entry_count and self.entry_count > 1) {
                self.animation_from = move_info.from;
                self.animation_to = move_info.to;
                self.animation_wait_frames = 1;
                if (self.animation_tick_id == 0) {
                    if (self.list_view) |list_view| {
                        self.animation_tick_id = list_view.as(gtk.Widget).addTickCallback(onAnimationTick, @ptrCast(self), null);
                    }
                }
            }
        }
    }

    fn showsEntries(self: *const PlaylistPanel, store: *gio.ListStore, mirror: *const playlist.Mirror) bool {
        const entries = mirror.entries.items;
        if (entries.len != self.entry_count or entries.len != self.entry_ids.items.len) return false;
        for (entries, self.entry_ids.items, 0..) |*entry, id, index| {
            if (entry.id != id) return false;
            const object = store.as(gio.ListModel).getObject(@intCast(index)) orelse return false;
            defer object.unref();
            const row = gobject.ext.cast(gtk.StringObject, object) orelse return false;
            if (!std.mem.eql(u8, std.mem.span(row.getString()), entry.displayLabel())) return false;
        }
        return true;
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
        const previous = self.current_pos;
        self.current_pos = pos;
        if (previous != pos) {
            for ([_]?i64{ previous, pos }) |position| self.syncRowMarker(position);
        }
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

    fn syncRowMarker(self: *PlaylistPanel, position: ?i64) void {
        const index = std.math.cast(usize, position orelse return) orelse return;
        const row = self.row_widgets.get(index) orelse return;
        const parts = RowParts.of(row) orelse return;
        parts.setPlaying(self.current_pos == position);
    }

    fn scrollToCurrent(self: *PlaylistPanel) void {
        const selection = self.selection orelse return;
        const list_view = self.list_view orelse return;
        const selected = selection.getSelected();
        if (selected == gtk.INVALID_LIST_POSITION or selected >= self.entry_count) return;
        list_view.scrollTo(selected, .flags_none, null);
    }

    fn onActivate(_: *gtk.ListView, position: c_uint, self: *PlaylistPanel) callconv(.c) void {
        if (self.shutting_down or self.syncing) return;
        if (position >= self.entry_count) return;
        self.releaseHeldRow(position);
        self.handlers.play_index(self.handlers.context, position);
    }

    /// A held row keeps the focus, and with it its actions, when another row is tapped.
    fn releaseHeldRow(self: *PlaylistPanel, played: c_uint) void {
        const list_view = self.list_view orelse return;
        const root = list_view.as(gtk.Widget).getRoot() orelse return;
        const focused = root.getFocus() orelse return;
        if (focused.isAncestor(list_view.as(gtk.Widget)) == 0) return;
        if (self.row_widgets.get(played)) |row| {
            if (row.getParent()) |holder| {
                if (holder == focused or focused.isAncestor(holder) != 0) return;
            }
        }
        root.setFocus(null);
    }

    fn onAddClicked(_: *gtk.Button, self: *PlaylistPanel) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.add_files(self.handlers.context);
    }

    fn onSetup(_: *gtk.SignalListItemFactory, object: *gobject.Object, self: *PlaylistPanel) callconv(.c) void {
        if (self.shutting_down) return;
        const item = gobject.ext.cast(gtk.ListItem, object) orelse return;
        const row = pearl.widgets.row(8);
        const row_widget = row.as(gtk.Widget);
        row_widget.addCssClass("pearl-list-row");
        row_widget.setHexpand(1);

        const marker = pearl.widgets.row(0);
        marker.as(gtk.Widget).addCssClass("onda-playlist-marker");
        marker.as(gtk.Widget).setHexpand(0);
        const index = pearl.widgets.label("", "pearl-secondary");
        index.as(gtk.Widget).addCssClass("onda-playlist-index");
        index.as(gtk.Widget).setHexpand(0);
        marker.append(index.as(gtk.Widget));
        const playing = pearl.widgets.icon("pearl-media-playing-symbolic");
        playing.setPixelSize(18);
        playing.as(gtk.Widget).setVisible(0);
        marker.append(playing.as(gtk.Widget));
        row.append(marker.as(gtk.Widget));

        // The actions lie over the end of the title, so a long title keeps the
        // full width until the row is hovered or focused.
        const body = gtk.Overlay.new();
        body.as(gtk.Widget).setHexpand(1);
        const title = pearl.widgets.label("", null);
        const title_widget = title.as(gtk.Widget);
        title.setWrap(0);
        title.setEllipsize(.end);
        title_widget.setHexpand(1);
        title_widget.addCssClass("onda-playlist-title");
        body.setChild(title_widget);

        const actions = pearl.widgets.row(4);
        const actions_widget = actions.as(gtk.Widget);
        actions_widget.addCssClass("onda-playlist-actions");
        actions_widget.setHexpand(0);
        actions_widget.setHalign(.end);
        actions_widget.setCanTarget(0);
        const handle = pearl.widgets.icon("pearl-list-drag-handle-symbolic");
        handle.setPixelSize(18);
        handle.as(gtk.Widget).addCssClass("onda-playlist-handle");
        actions.append(handle.as(gtk.Widget));
        const remove = pearl.widgets.iconButton("pearl-window-close-symbolic", i18n.tr("Remove from playlist").ptr);
        remove.as(gtk.Widget).addCssClass("flat");
        remove.as(gtk.Widget).addCssClass("onda-playlist-remove");
        _ = gtk.Button.signals.clicked.connect(remove, *PlaylistPanel, onRemoveClicked, self, .{});
        actions.append(remove.as(gtk.Widget));
        body.addOverlay(actions_widget);
        body.setMeasureOverlay(actions_widget, 1);
        row.append(body.as(gtk.Widget));

        const source = gtk.DragSource.new();
        source.setActions(.{ .move = true });
        _ = gtk.DragSource.signals.prepare.connect(source, *PlaylistPanel, onRowDragPrepare, self, .{});
        _ = gtk.DragSource.signals.drag_begin.connect(source, *PlaylistPanel, onRowDragBegin, self, .{});
        _ = gtk.DragSource.signals.drag_end.connect(source, *PlaylistPanel, onRowDragEnd, self, .{});
        row_widget.addController(source.as(gtk.EventController));

        const motion = gtk.EventControllerMotion.new();
        _ = gtk.EventControllerMotion.signals.enter.connect(motion, ?*anyopaque, onRowEnter, null, .{});
        _ = gtk.EventControllerMotion.signals.leave.connect(motion, ?*anyopaque, onRowLeave, null, .{});
        row_widget.addController(motion.as(gtk.EventController));

        const hold = gtk.GestureLongPress.new();
        hold.as(gtk.GestureSingle).setTouchOnly(1);
        _ = gtk.GestureLongPress.signals.pressed.connect(hold, ?*anyopaque, onRowHeld, null, .{});
        row_widget.addController(hold.as(gtk.EventController));
        hold.as(gtk.Gesture).group(source.as(gtk.Gesture));

        const target = gtk.DropTarget.new(gobject.ext.types.string, .{ .move = true });
        _ = gtk.DropTarget.signals.enter.connect(target, *PlaylistPanel, onRowDropEnter, self, .{});
        _ = gtk.DropTarget.signals.motion.connect(target, *PlaylistPanel, onRowDropMotion, self, .{});
        _ = gtk.DropTarget.signals.leave.connect(target, *PlaylistPanel, onRowDropLeave, self, .{});
        _ = gtk.DropTarget.signals.drop.connect(target, *PlaylistPanel, onRowDrop, self, .{});
        row_widget.addController(target.as(gtk.EventController));

        item.setChild(row_widget);
    }

    fn onBind(_: *gtk.SignalListItemFactory, object: *gobject.Object, self: *PlaylistPanel) callconv(.c) void {
        if (self.shutting_down) return;
        const item = gobject.ext.cast(gtk.ListItem, object) orelse return;
        const row = item.getChild() orelse return;
        const parts = RowParts.of(row) orelse return;
        const model_item = item.getItem() orelse return;
        const string_object = gobject.ext.cast(gtk.StringObject, model_item) orelse return;
        const text = string_object.getString();

        const position = item.getPosition();
        const row_object = row.as(gobject.Object);
        if (decodeIndex(row_object.getData(row_index_key.ptr))) |previous| {
            if (self.row_widgets.get(previous)) |mapped| {
                if (mapped == row) _ = self.row_widgets.remove(previous);
            }
        }
        const encoded = if (position == gtk.INVALID_LIST_POSITION) null else encodeIndex(position);
        row.as(gtk.Widget).setName("");
        row_object.setData(row_index_key.ptr, encoded);
        parts.remove.as(gobject.Object).setData(remove_index_key.ptr, encoded);
        if (position != gtk.INVALID_LIST_POSITION) {
            self.row_widgets.put(self.allocator, position, row) catch |err| {
                std.log.warn("failed to track playlist row widget: {s}", .{@errorName(err)});
            };
        }

        var buffer: [24]u8 = undefined;
        if (encoded != null) {
            if (formatZ(&buffer, "{d}", .{@as(u64, position) + 1})) |index_text| {
                parts.index.setText(index_text.ptr);
            }
        } else {
            parts.index.setText("");
        }
        if (row.getParent()) |holder| {
            const holder_object = holder.as(gobject.Object);
            if (holder_object.getData(row_watched_key.ptr) == null) {
                holder_object.setData(row_watched_key.ptr, holder);
                // Focus shows the actions, and a tap should only play the row.
                holder.setFocusOnClick(0);
                _ = gtk.Widget.signals.state_flags_changed.connect(holder, ?*anyopaque, onRowStateChanged, null, .{});
            }
        }
        parts.setPlaying(encoded != null and self.current_pos == @as(i64, position));
        parts.title.setText(text);
        parts.title.as(gtk.Widget).setTooltipText(text);
        item.setAccessibleLabel(text);
        parts.remove.as(gtk.Accessible).updateProperty(.description, text, @as(c_int, -1));
    }

    fn onRowStateChanged(holder: *gtk.Widget, _: gtk.StateFlags, _: ?*anyopaque) callconv(.c) void {
        syncRowActions(holder.getFirstChild() orelse return);
    }

    fn onRowEnter(motion: *gtk.EventControllerMotion, _: f64, _: f64, _: ?*anyopaque) callconv(.c) void {
        const row = motion.as(gtk.EventController).getWidget() orelse return;
        if (!mouseOver(row)) return;
        row.as(gobject.Object).setData(row_pointed_key.ptr, row);
        syncRowActions(row);
    }

    /// A touch counts as hovering too, but the user has not seen the actions by then.
    fn mouseOver(row: *gtk.Widget) bool {
        const native = row.getNative() orelse return false;
        const surface = native.getSurface() orelse return false;
        const seat = surface.getDisplay().getDefaultSeat() orelse return false;
        const mouse = seat.getPointer() orelse return false;
        var x: f64 = 0;
        var y: f64 = 0;
        if (surface.getDevicePosition(mouse, &x, &y, null) == 0) return false;
        var left: f64 = 0;
        var top: f64 = 0;
        native.getSurfaceTransform(&left, &top);
        var point: graphene.Point = .{ .f_x = @floatCast(x - left), .f_y = @floatCast(y - top) };
        if (native.as(gtk.Widget).computePoint(row, &point, &point) == 0) return false;
        return row.contains(point.f_x, point.f_y) != 0;
    }

    fn onRowLeave(motion: *gtk.EventControllerMotion, _: ?*anyopaque) callconv(.c) void {
        const row = motion.as(gtk.EventController).getWidget() orelse return;
        row.as(gobject.Object).setData(row_pointed_key.ptr, null);
        syncRowActions(row);
    }

    /// Hidden actions take no input, so a tap on the end of a title plays the row.
    fn syncRowActions(row: *gtk.Widget) void {
        const parts = RowParts.of(row) orelse return;
        const pointed = row.as(gobject.Object).getData(row_pointed_key.ptr) != null;
        const focused = if (row.getParent()) |holder| holder.getStateFlags().focus_within else false;
        parts.actions.setCanTarget(@intFromBool(pointed or focused));
    }

    /// Holding a row on a touchscreen shows its actions without playing it.
    fn onRowHeld(hold: *gtk.GestureLongPress, _: f64, _: f64, _: ?*anyopaque) callconv(.c) void {
        const row = hold.as(gtk.EventController).getWidget() orelse return;
        const holder = row.getParent() orelse return;
        _ = hold.as(gtk.Gesture).setState(.claimed);
        _ = holder.grabFocus();
    }

    fn onUnbind(_: *gtk.SignalListItemFactory, object: *gobject.Object, self: *PlaylistPanel) callconv(.c) void {
        const item = gobject.ext.cast(gtk.ListItem, object) orelse return;
        const row = item.getChild() orelse return;
        const row_object = row.as(gobject.Object);
        if (decodeIndex(row_object.getData(row_index_key.ptr))) |index| {
            if (self.row_widgets.get(index)) |mapped| {
                if (mapped == row) _ = self.row_widgets.remove(index);
            }
        }
        clearDropClasses(row);
        row.as(gtk.Widget).removeCssClass("onda-playlist-dragging");
        row.as(gtk.Widget).setName("");
        row_object.setData(row_index_key.ptr, null);
        if (RowParts.of(row)) |parts| parts.remove.as(gobject.Object).setData(remove_index_key.ptr, null);
    }

    fn onRowDragPrepare(source: *gtk.DragSource, _: f64, _: f64, self: *PlaylistPanel) callconv(.c) ?*gdk.ContentProvider {
        if (self.shutting_down) return null;
        const widget = source.as(gtk.EventController).getWidget() orelse return null;
        const index = decodeIndex(widget.as(gobject.Object).getData(row_index_key.ptr)) orelse return null;
        if (index >= self.entry_count) return null;
        var buffer: [80]u8 = undefined;
        const entry_id = if (index < self.entry_ids.items.len) self.entry_ids.items[index] else null;
        const text = (if (entry_id) |id|
            formatZ(&buffer, "onda-playlist:i:{d}", .{id})
        else
            formatZ(&buffer, "onda-playlist:n:{d}:{d}", .{ index, self.entries_generation })) orelse return null;
        var value = gobject.ext.Value.newFrom(text);
        defer value.unset();
        return gdk.ContentProvider.newForValue(&value);
    }

    fn onRowDragBegin(source: *gtk.DragSource, _: *gdk.Drag, self: *PlaylistPanel) callconv(.c) void {
        if (self.shutting_down) return;
        self.drag_handled = false;
        self.cancelPendingMove();
        const widget = source.as(gtk.EventController).getWidget() orelse return;
        widget.addCssClass("onda-playlist-dragging");
    }

    fn onRowDragEnd(source: *gtk.DragSource, _: *gdk.Drag, _: c_int, self: *PlaylistPanel) callconv(.c) void {
        const widget = source.as(gtk.EventController).getWidget() orelse return;
        widget.removeCssClass("onda-playlist-dragging");
        if (!self.drag_handled and !self.shutting_down and !self.syncing) {
            self.setCurrent(self.current_pos);
        }
    }

    fn onRowDropEnter(target: *gtk.DropTarget, _: f64, y: f64, self: *PlaylistPanel) callconv(.c) gdk.DragAction {
        return self.updateDropIndicator(target, y);
    }

    fn onRowDropMotion(target: *gtk.DropTarget, _: f64, y: f64, self: *PlaylistPanel) callconv(.c) gdk.DragAction {
        return self.updateDropIndicator(target, y);
    }

    fn updateDropIndicator(self: *PlaylistPanel, target: *gtk.DropTarget, y: f64) gdk.DragAction {
        if (self.shutting_down) return .{};
        const widget = target.as(gtk.EventController).getWidget() orelse return .{};
        if (decodeIndex(widget.as(gobject.Object).getData(row_index_key.ptr)) == null) return .{};
        clearDropClasses(widget);
        widget.addCssClass(if (rowDropAfter(widget, y)) "onda-playlist-drop-after" else "onda-playlist-drop-before");
        return .{ .move = true };
    }

    fn onRowDropLeave(target: *gtk.DropTarget, self: *PlaylistPanel) callconv(.c) void {
        _ = self;
        const widget = target.as(gtk.EventController).getWidget() orelse return;
        clearDropClasses(widget);
    }

    fn onRowDrop(target: *gtk.DropTarget, value: *gobject.Value, _: f64, y: f64, self: *PlaylistPanel) callconv(.c) c_int {
        const widget = target.as(gtk.EventController).getWidget() orelse return 0;
        clearDropClasses(widget);
        if (self.shutting_down or self.syncing) return 0;
        const source_text = value.getString() orelse return 0;
        const source_index = self.resolveDragSource(std.mem.span(source_text)) orelse return 0;
        const target_index = decodeIndex(widget.as(gobject.Object).getData(row_index_key.ptr)) orelse return 0;
        const destination = playlist.dropIndex(source_index, target_index, rowDropAfter(widget, y), self.entry_count) orelse return 0;
        if (!self.handlers.move(self.handlers.context, @intCast(source_index), @intCast(destination))) return 0;
        self.drag_handled = true;
        self.pending_move = .{ .from = source_index, .to = destination };
        if (self.pending_move_clear_source != 0) {
            _ = glib.Source.remove(self.pending_move_clear_source);
        }
        self.pending_move_clear_source = glib.timeoutAdd(
            pending_move_timeout_ms,
            onPendingMoveTimeout,
            @ptrCast(self),
        );
        return 1;
    }

    fn resolveDragSource(self: *const PlaylistPanel, text: []const u8) ?usize {
        if (!std.mem.startsWith(u8, text, drag_payload_prefix)) return null;
        const rest = text[drag_payload_prefix.len..];
        if (std.mem.startsWith(u8, rest, "i:")) {
            const id = std.fmt.parseInt(i64, rest[2..], 10) catch return null;
            for (self.entry_ids.items, 0..) |entry_id, index| {
                if (entry_id) |current| {
                    if (current == id and index < self.entry_count) return index;
                }
            }
            return null;
        }
        if (std.mem.startsWith(u8, rest, "n:")) {
            const body = rest[2..];
            const colon = std.mem.indexOfScalar(u8, body, ':') orelse return null;
            const index = std.fmt.parseInt(usize, body[0..colon], 10) catch return null;
            const generation = std.fmt.parseInt(u64, body[colon + 1 ..], 10) catch return null;
            if (generation != self.entries_generation or index >= self.entry_count) return null;
            return index;
        }
        return null;
    }

    fn cancelPendingMove(self: *PlaylistPanel) void {
        self.pending_move = null;
        if (self.pending_move_clear_source != 0) {
            _ = glib.Source.remove(self.pending_move_clear_source);
            self.pending_move_clear_source = 0;
        }
    }

    fn onPendingMoveTimeout(data: ?*anyopaque) callconv(.c) c_int {
        const self: *PlaylistPanel = @ptrCast(@alignCast(data orelse return 0));
        self.pending_move_clear_source = 0;
        if (!self.shutting_down) self.pending_move = null;
        return 0;
    }

    fn onRemoveClicked(button: *gtk.Button, self: *PlaylistPanel) callconv(.c) void {
        if (self.shutting_down or self.syncing) return;
        const index = decodeIndex(button.as(gobject.Object).getData(remove_index_key.ptr)) orelse return;
        if (index >= self.entry_count) return;
        self.handlers.remove(self.handlers.context, @intCast(index));
    }
    fn onAnimationTick(_: *gtk.Widget, _: *gdk.FrameClock, data: ?*anyopaque) callconv(.c) c_int {
        const self: *PlaylistPanel = @ptrCast(@alignCast(data orelse return 0));
        if (self.shutting_down) {
            self.animation_tick_id = 0;
            return 0;
        }
        if (self.animation_wait_frames > 0) {
            self.animation_wait_frames -= 1;
            return 1;
        }
        self.applyReorderAnimation();
        self.animation_tick_id = 0;
        return 0;
    }

    fn applyReorderAnimation(self: *PlaylistPanel) void {
        const from = self.animation_from;
        const to = self.animation_to;
        if (from >= self.entry_count or to >= self.entry_count or from == to) return;
        if (self.list_view) |list_view| {
            const widget = list_view.as(gtk.Widget);
            if (widget.getRoot()) |root| {
                if (root.as(gtk.Widget).hasCssClass("pearl-reduced-motion") != 0) return;
            }
        }
        const height = self.animationRowHeight() orelse return;
        const sequence = self.animation_sequence;
        self.animation_sequence +%= 1;

        var css: std.ArrayList(u8) = .empty;
        defer css.deinit(self.allocator);
        var added = false;
        var name_buffer: [64]u8 = undefined;
        for (0..@as(usize, self.entry_count)) |position| {
            const old_index = oldIndexForNew(position, from, to);
            if (old_index == position) continue;
            const row = self.row_widgets.get(position) orelse continue;
            const offset = (@as(i64, @intCast(old_index)) - @as(i64, @intCast(position))) * @as(i64, height);
            const name = formatZ(&name_buffer, "onda-playlist-anim-{d}-{d}", .{ sequence, position }) orelse continue;
            row.as(gtk.Widget).setName(name.ptr);
            css.print(self.allocator, "#{s} {{ animation: onda-playlist-move-{d}-{d} {d}ms cubic-bezier(0.25, 1, 0.5, 1); }}\n@keyframes onda-playlist-move-{d}-{d} {{ from {{ transform: translateY({d}px); }} to {{ transform: translateY(0px); }} }}\n", .{ name, sequence, position, animation_ms, sequence, position, offset }) catch return;
            added = true;
        }
        if (!added) return;
        const provider = self.ensureAnimationProvider() orelse return;
        const sheet = self.allocator.dupeSentinel(u8, css.items, 0) catch return;
        defer self.allocator.free(sheet);
        provider.loadFromString(sheet.ptr);
        if (self.animation_clear_source != 0) {
            _ = glib.Source.remove(self.animation_clear_source);
            self.animation_clear_source = 0;
        }
        self.animation_clear_source = glib.timeoutAdd(animation_ms + 80, onClearAnimationCss, @ptrCast(self));
    }

    fn animationRowHeight(self: *PlaylistPanel) ?c_int {
        if (self.row_widgets.get(0)) |row| {
            if (rowHeight(row)) |height| return height;
        }
        var iterator = self.row_widgets.valueIterator();
        while (iterator.next()) |row| {
            if (rowHeight(row.*)) |height| return height;
        }
        return null;
    }

    fn ensureAnimationProvider(self: *PlaylistPanel) ?*gtk.CssProvider {
        if (self.animation_provider) |provider| return provider;
        const list_view = self.list_view orelse return null;
        const display = list_view.as(gtk.Widget).getDisplay();
        const provider = gtk.CssProvider.new();
        gtk.StyleContext.addProviderForDisplay(display, provider.as(gtk.StyleProvider), @intCast(gtk.STYLE_PROVIDER_PRIORITY_USER + 4));
        self.animation_provider = provider;
        self.animation_display = display;
        return provider;
    }

    fn onClearAnimationCss(data: ?*anyopaque) callconv(.c) c_int {
        const self: *PlaylistPanel = @ptrCast(@alignCast(data orelse return 0));
        self.animation_clear_source = 0;
        if (self.shutting_down) return 0;
        if (self.animation_provider) |provider| provider.loadFromString("");
        return 0;
    }
};

fn oldIndexForNew(position: usize, from: usize, to: usize) usize {
    if (from < to) {
        if (position == to) return from;
        if (position >= from and position < to) return position + 1;
        return position;
    }
    if (position == to) return from;
    if (position > to and position <= from) return position - 1;
    return position;
}

fn rowHeight(row: *gtk.Widget) ?c_int {
    const allocated = row.getHeight();
    if (allocated > 0) return allocated;
    var minimum: c_int = 0;
    var natural: c_int = 0;
    row.measure(.vertical, -1, &minimum, &natural, null, null);
    const measured = @max(minimum, natural);
    if (measured > 0) return measured;
    return null;
}

fn encodeIndex(index: usize) ?*anyopaque {
    return @ptrFromInt(index + 1);
}

fn decodeIndex(data: ?*anyopaque) ?usize {
    const raw = @intFromPtr(data);
    if (raw == 0) return null;
    return raw - 1;
}

/// The widgets onSetup puts in a row.
const RowParts = struct {
    index: *gtk.Label,
    playing: *gtk.Widget,
    title: *gtk.Label,
    actions: *gtk.Widget,
    remove: *gtk.Button,

    fn of(row: *gtk.Widget) ?RowParts {
        const marker = row.getFirstChild() orelse return null;
        const index = marker.getFirstChild() orelse return null;
        const body = gobject.ext.cast(gtk.Overlay, marker.getNextSibling() orelse return null) orelse return null;
        const title = body.getChild() orelse return null;
        const actions = title.getNextSibling() orelse return null;
        return .{
            .index = gobject.ext.cast(gtk.Label, index) orelse return null,
            .playing = index.getNextSibling() orelse return null,
            .title = gobject.ext.cast(gtk.Label, title) orelse return null,
            .actions = actions,
            .remove = gobject.ext.cast(gtk.Button, actions.getLastChild() orelse return null) orelse return null,
        };
    }

    fn setPlaying(self: RowParts, playing: bool) void {
        self.index.as(gtk.Widget).setVisible(@intFromBool(!playing));
        self.playing.setVisible(@intFromBool(playing));
        // Hovering a row selects it, so the selection cannot mark this one.
        const title = self.title.as(gtk.Widget);
        if (playing) title.addCssClass("onda-playlist-current") else title.removeCssClass("onda-playlist-current");
    }
};

fn rowDropAfter(widget: *gtk.Widget, y: f64) bool {
    const height = widget.getHeight();
    return height > 0 and y > @as(f64, @floatFromInt(height)) * 0.5;
}

fn clearDropClasses(widget: *gtk.Widget) void {
    widget.removeCssClass("onda-playlist-drop-before");
    widget.removeCssClass("onda-playlist-drop-after");
}

fn formatZ(buffer: []u8, comptime fmt: []const u8, args: anytype) ?[:0]const u8 {
    if (buffer.len == 0) return null;
    const writable = buffer[0 .. buffer.len - 1];
    const written = std.fmt.bufPrint(writable, fmt, args) catch return null;
    writable[written.len] = 0;
    return writable[0..written.len :0];
}

test "playlist drag payload resolves stable ids and generations" {
    var panel: PlaylistPanel = .{};
    defer {
        panel.entry_ids.deinit(std.testing.allocator);
        panel.entry_ids = .empty;
    }
    try panel.entry_ids.append(std.testing.allocator, 42);
    try panel.entry_ids.append(std.testing.allocator, null);
    panel.entry_count = 2;
    panel.entries_generation = 7;

    try std.testing.expectEqual(@as(?usize, 0), panel.resolveDragSource("onda-playlist:i:42"));
    try std.testing.expect(panel.resolveDragSource("onda-playlist:i:99") == null);
    try std.testing.expectEqual(@as(?usize, 1), panel.resolveDragSource("onda-playlist:n:1:7"));
    try std.testing.expect(panel.resolveDragSource("onda-playlist:n:1:6") == null);
    try std.testing.expect(panel.resolveDragSource("2") == null);
}

test "playlist panel declarations compile" {
    std.testing.refAllDecls(@This());
}
