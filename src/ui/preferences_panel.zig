// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const preferences = @import("../controller/preferences.zig");

pub const Handlers = struct {
    context: *anyopaque,
    toggle: *const fn (context: *anyopaque) void,
    close: *const fn (context: *anyopaque) void,
    save: *const fn (context: *anyopaque, panel: *PreferencesPanel) void,
};

pub const PreferencesPanel = struct {
    allocator: std.mem.Allocator = std.heap.c_allocator,
    handlers: Handlers = undefined,
    root: ?*gtk.Widget = null,
    button: ?*gtk.Button = null,
    entries_box: ?*gtk.Box = null,
    error_label: ?*gtk.Label = null,
    rows: std.ArrayList(Row) = .empty,
    visible: bool = false,
    pointer_suppressed: bool = false,
    shutting_down: bool = false,

    const Row = struct {
        root: *gtk.Widget,
        name: *gtk.Entry,
        value: *gtk.Entry,
        remove: *gtk.Button,
    };

    pub fn init(
        self: *PreferencesPanel,
        allocator: std.mem.Allocator,
        handlers: Handlers,
        options: []const preferences.Option,
    ) void {
        self.* = .{
            .allocator = allocator,
            .handlers = handlers,
        };

        const button = pearl.widgets.iconButton("pearl-emblem-system-symbolic", i18n.tr("Preferences").ptr);
        const button_widget = button.as(gtk.Widget);
        button_widget.addCssClass("onda-preferences-button");
        button_widget.setHalign(.start);
        button_widget.setValign(.start);
        button_widget.setMarginStart(16);
        button_widget.setMarginEnd(16);
        button_widget.setMarginTop(16);
        button_widget.setMarginBottom(16);
        _ = gtk.Button.signals.clicked.connect(button, *PreferencesPanel, onToggleClicked, self, .{});
        self.button = button;

        const card = pearl.widgets.card();
        const root = card.as(gtk.Widget);
        root.addCssClass("onda-preferences-panel");
        root.setHalign(.start);
        root.setValign(.start);
        root.setHexpand(0);
        root.setVexpand(0);
        root.setSizeRequest(420, -1);
        root.setMarginStart(16);
        root.setMarginEnd(16);
        root.setMarginTop(72);
        root.setMarginBottom(16);
        card.setSpacing(10);
        self.root = root;

        const header = pearl.widgets.row(8);
        const header_widget = header.as(gtk.Widget);
        header_widget.setHexpand(1);
        const heading = pearl.widgets.label(i18n.tr("Preferences").ptr, "pearl-card-title");
        heading.setWrap(0);
        heading.as(gtk.Widget).setHexpand(1);
        header.append(heading.as(gtk.Widget));
        const close = pearl.widgets.iconButton("pearl-window-close-symbolic", i18n.tr("Close preferences").ptr);
        _ = gtk.Button.signals.clicked.connect(close, *PreferencesPanel, onCloseClicked, self, .{});
        header.append(close.as(gtk.Widget));
        card.append(header_widget);

        const description = pearl.widgets.label(
            i18n.tr("Extra mpv options are applied to the player. Options that cannot change at runtime apply after restart.").ptr,
            "pearl-secondary",
        );
        card.append(description.as(gtk.Widget));

        const scroll = gtk.ScrolledWindow.new();
        const scroll_widget = scroll.as(gtk.Widget);
        scroll_widget.setHexpand(1);
        scroll.setPolicy(.never, .automatic);
        scroll_widget.setSizeRequest(-1, 150);

        const entries_box = pearl.widgets.column(8);
        const entries_widget = entries_box.as(gtk.Widget);
        entries_widget.setHexpand(1);
        self.entries_box = entries_box;
        scroll.setChild(entries_widget);
        card.append(scroll_widget);

        const add = gtk.Button.newWithLabel(i18n.tr("Add option").ptr);
        add.as(gtk.Widget).setHalign(.start);
        _ = gtk.Button.signals.clicked.connect(add, *PreferencesPanel, onAddClicked, self, .{});
        card.append(add.as(gtk.Widget));

        const error_label = pearl.widgets.label("", null);
        const error_widget = error_label.as(gtk.Widget);
        error_widget.addCssClass("onda-preferences-error");
        error_widget.setVisible(0);
        self.error_label = error_label;
        card.append(error_widget);

        const actions = pearl.widgets.row(8);
        actions.as(gtk.Widget).setHalign(.end);
        const cancel = gtk.Button.newWithLabel(i18n.tr("Cancel").ptr);
        _ = gtk.Button.signals.clicked.connect(cancel, *PreferencesPanel, onCancelClicked, self, .{});
        const save = gtk.Button.newWithLabel(i18n.tr("Save").ptr);
        save.as(gtk.Widget).addCssClass("pearl-primary");
        _ = gtk.Button.signals.clicked.connect(save, *PreferencesPanel, onSaveClicked, self, .{});
        actions.append(cancel.as(gtk.Widget));
        actions.append(save.as(gtk.Widget));
        card.append(actions.as(gtk.Widget));

        root.addCssClass("onda-preferences-hidden");
        root.setCanTarget(0);
        root.setCanFocus(0);

        for (options) |option| {
            self.appendRow(option.name, option.value) catch |err| {
                std.log.err("failed to add preferences row: {s}", .{@errorName(err)});
            };
        }
    }

    pub fn setVisible(self: *PreferencesPanel, visible: bool) void {
        const root = self.root orelse return;
        self.visible = visible;
        if (visible) {
            root.removeCssClass("onda-preferences-hidden");
            root.setCanTarget(@intFromBool(!self.pointer_suppressed));
            root.setCanFocus(1);
            if (self.error_label) |label| label.as(gtk.Widget).setVisible(0);
        } else {
            root.addCssClass("onda-preferences-hidden");
            root.setCanTarget(0);
            root.setCanFocus(0);
        }
    }

    pub fn isVisible(self: *const PreferencesPanel) bool {
        return self.visible;
    }

    pub fn setControlsVisible(self: *PreferencesPanel, visible: bool) void {
        const button = self.button orelse return;
        const widget = button.as(gtk.Widget);
        if (visible) {
            widget.removeCssClass("onda-controls-hidden");
            widget.setCanTarget(1);
            widget.setCanFocus(1);
        } else {
            widget.addCssClass("onda-controls-hidden");
            widget.setCanTarget(0);
            widget.setCanFocus(0);
        }
    }

    pub fn setPointerSuppressed(self: *PreferencesPanel, suppressed: bool) void {
        if (self.pointer_suppressed == suppressed) return;
        self.pointer_suppressed = suppressed;
        if (!self.visible) return;
        const root = self.root orelse return;
        root.setCanTarget(@intFromBool(!suppressed));
    }

    pub fn shutdown(self: *PreferencesPanel) void {
        if (self.shutting_down) return;
        self.shutting_down = true;
        self.rows.deinit(self.allocator);
        self.rows = .empty;
    }

    pub fn showError(self: *PreferencesPanel, text: [:0]const u8) void {
        const label = self.error_label orelse return;
        label.setText(text.ptr);
        label.as(gtk.Widget).setVisible(1);
    }

    pub fn collectOptions(self: *const PreferencesPanel, allocator: std.mem.Allocator, out: *std.ArrayList(preferences.Option)) !void {
        for (self.rows.items) |row| {
            const name_ptr = row.name.as(gtk.Editable).getText();
            const value_ptr = row.value.as(gtk.Editable).getText();
            const owned_name = allocator.dupeSentinel(u8, std.mem.span(name_ptr), 0) catch return error.OutOfMemory;
            const owned_value = allocator.dupeSentinel(u8, std.mem.span(value_ptr), 0) catch |err| {
                allocator.free(owned_name);
                return err;
            };
            out.append(allocator, .{ .name = owned_name, .value = owned_value }) catch |err| {
                allocator.free(owned_name);
                allocator.free(owned_value);
                return err;
            };
        }
    }

    fn appendRow(self: *PreferencesPanel, name_text: [:0]const u8, value_text: [:0]const u8) !void {
        const entries_box = self.entries_box orelse return error.NoPanel;
        const row = gtk.Box.new(.horizontal, 8);
        const row_widget = row.as(gtk.Widget);
        row_widget.setHexpand(1);

        const name = gtk.Entry.new();
        name.as(gtk.Widget).setHexpand(1);
        name.as(gtk.Widget).setSizeRequest(150, -1);
        name.setMaxLength(@intCast(preferences.max_option_name));
        name.setPlaceholderText(i18n.tr("Option name").ptr);
        name.as(gtk.Editable).setText(name_text.ptr);

        const value = gtk.Entry.new();
        value.as(gtk.Widget).setHexpand(1);
        value.setMaxLength(@intCast(preferences.max_option_value));
        value.setPlaceholderText(i18n.tr("Option value").ptr);
        value.as(gtk.Editable).setText(value_text.ptr);

        const remove = pearl.widgets.iconButton("pearl-window-close-symbolic", i18n.tr("Remove option").ptr);
        _ = gtk.Button.signals.clicked.connect(remove, *PreferencesPanel, onRemoveClicked, self, .{});

        row.append(name.as(gtk.Widget));
        row.append(value.as(gtk.Widget));
        row.append(remove.as(gtk.Widget));
        entries_box.append(row_widget);
        self.rows.append(self.allocator, .{
            .root = row_widget,
            .name = name,
            .value = value,
            .remove = remove,
        }) catch |err| {
            entries_box.remove(row_widget);
            return err;
        };
    }

    fn onToggleClicked(_: *gtk.Button, self: *PreferencesPanel) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.toggle(self.handlers.context);
    }

    fn onCloseClicked(_: *gtk.Button, self: *PreferencesPanel) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.close(self.handlers.context);
    }

    fn onCancelClicked(_: *gtk.Button, self: *PreferencesPanel) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.close(self.handlers.context);
    }

    fn onSaveClicked(_: *gtk.Button, self: *PreferencesPanel) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.save(self.handlers.context, self);
    }

    fn onAddClicked(_: *gtk.Button, self: *PreferencesPanel) callconv(.c) void {
        if (self.shutting_down) return;
        self.appendRow("", "") catch |err| {
            std.log.err("failed to add preferences row: {s}", .{@errorName(err)});
        };
    }

    fn onRemoveClicked(remove: *gtk.Button, self: *PreferencesPanel) callconv(.c) void {
        if (self.shutting_down) return;
        for (self.rows.items, 0..) |row, index| {
            if (row.remove == remove) {
                const removed = self.rows.orderedRemove(index);
                if (self.entries_box) |box| box.remove(removed.root);
                return;
            }
        }
    }
};

test "preferences panel declarations compile" {
    std.testing.refAllDecls(@This());
}
