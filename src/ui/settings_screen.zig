// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const preferences = @import("../controller/preferences.zig");

pub const Handlers = struct {
    context: *anyopaque,
    close: *const fn (context: *anyopaque) void,
    save: *const fn (context: *anyopaque, screen: *SettingsScreen) void,
};

const Page = enum {
    playback,
    video,
    audio,
    subtitles,
    interface,
    advanced,
};

const Group = enum { player, application };

const page_order = [_]Page{
    .playback,
    .video,
    .audio,
    .subtitles,
    .interface,
    .advanced,
};

fn pageName(page: Page) [:0]const u8 {
    return switch (page) {
        .playback => "playback",
        .video => "video",
        .audio => "audio",
        .subtitles => "subtitles",
        .interface => "interface",
        .advanced => "advanced",
    };
}

fn pageTitle(page: Page) [:0]const u8 {
    return switch (page) {
        .playback => i18n.tr("Playback"),
        .video => i18n.tr("Video"),
        .audio => i18n.tr("Audio"),
        .subtitles => i18n.tr("Subtitles"),
        .interface => i18n.tr("Interface"),
        .advanced => i18n.tr("Advanced"),
    };
}

fn pageSubtitle(page: Page) [:0]const u8 {
    return switch (page) {
        .playback => i18n.tr("Playback behavior and player defaults."),
        .video => i18n.tr("Video output and rendering."),
        .audio => i18n.tr("Audio output and track defaults."),
        .subtitles => i18n.tr("Subtitle display and track defaults."),
        .interface => i18n.tr("Window and interface preferences."),
        .advanced => i18n.tr("Extra mpv options applied to the player."),
    };
}

fn pageIcon(page: Page) [*:0]const u8 {
    return switch (page) {
        .playback => "pearl-media-playback-start-symbolic",
        .video => "video-display-symbolic",
        .audio => "pearl-audio-volume-high-symbolic",
        .subtitles => "media-view-subtitles-symbolic",
        .interface => "view-grid-symbolic",
        .advanced => "pearl-emblem-system-symbolic",
    };
}

fn pageGroup(page: Page) Group {
    return switch (page) {
        .playback, .video, .audio, .subtitles => .player,
        .interface, .advanced => .application,
    };
}

pub const SettingsScreen = struct {
    allocator: std.mem.Allocator = std.heap.c_allocator,
    handlers: Handlers = undefined,
    root: ?*gtk.Widget = null,
    stack: ?*gtk.Stack = null,
    heading: ?*gtk.Label = null,
    subtitle: ?*gtk.Label = null,
    entries_box: ?*gtk.Box = null,
    error_label: ?*gtk.Label = null,
    rows: std.ArrayList(Row) = .empty,
    nav_buttons: [page_order.len]?*gtk.ToggleButton = @splat(null),
    selected_page: usize = 0,
    updating_nav: bool = false,
    visible: bool = false,
    shutting_down: bool = false,

    const Row = struct {
        root: *gtk.Widget,
        name: *gtk.Entry,
        value: *gtk.Entry,
        remove: *gtk.Button,
    };

    pub fn init(
        self: *SettingsScreen,
        allocator: std.mem.Allocator,
        handlers: Handlers,
        options: []const preferences.Option,
    ) void {
        self.* = .{
            .allocator = allocator,
            .handlers = handlers,
        };

        const root = gtk.Box.new(.horizontal, 0);
        const root_widget = root.as(gtk.Widget);
        root_widget.addCssClass("onda-settings-screen");
        root_widget.addCssClass("onda-settings-hidden");
        root_widget.setHalign(.fill);
        root_widget.setValign(.fill);
        root_widget.setHexpand(1);
        root_widget.setVexpand(1);
        root_widget.setCanTarget(0);
        root_widget.setCanFocus(0);
        self.root = root_widget;

        root.append(self.buildSidebar());

        const main = gtk.Box.new(.vertical, 0);
        const main_widget = main.as(gtk.Widget);
        main_widget.addCssClass("onda-settings-main");
        main_widget.setHexpand(1);
        main_widget.setVexpand(1);

        const header = gtk.Box.new(.vertical, 6);
        const header_widget = header.as(gtk.Widget);
        header_widget.addCssClass("onda-settings-header");
        header_widget.setHexpand(1);
        const heading = pearl.widgets.label("", "onda-settings-heading");
        heading.setWrap(0);
        heading.setEllipsize(.end);
        heading.as(gtk.Widget).setHexpand(1);
        const subtitle = pearl.widgets.label("", "pearl-secondary");
        subtitle.setWrap(1);
        subtitle.setMaxWidthChars(80);
        header.append(heading.as(gtk.Widget));
        header.append(subtitle.as(gtk.Widget));
        self.heading = heading;
        self.subtitle = subtitle;
        main.append(header_widget);

        const stack = gtk.Stack.new();
        stack.setHhomogeneous(0);
        stack.setVhomogeneous(0);
        stack.setTransitionType(.none);
        stack.as(gtk.Widget).setHexpand(1);
        stack.as(gtk.Widget).setVexpand(1);
        self.stack = stack;

        for (page_order) |page| {
            const scroller = gtk.ScrolledWindow.new();
            scroller.setPolicy(.never, .automatic);
            scroller.as(gtk.Widget).setHexpand(1);
            scroller.as(gtk.Widget).setVexpand(1);

            const body = pearl.widgets.column(16);
            const body_widget = body.as(gtk.Widget);
            body_widget.addCssClass("onda-settings-page");
            body_widget.setHexpand(1);
            body_widget.setVexpand(1);
            if (page == .advanced) {
                self.buildAdvancedPage(body);
            } else {
                self.buildPlaceholderPage(body);
            }
            scroller.setChild(body_widget);
            _ = stack.addNamed(scroller.as(gtk.Widget), pageName(page));
        }
        main.append(stack.as(gtk.Widget));

        const footer = gtk.Box.new(.horizontal, 12);
        const footer_widget = footer.as(gtk.Widget);
        footer_widget.addCssClass("onda-settings-footer");
        footer_widget.setHexpand(1);
        const error_label = pearl.widgets.label("", null);
        error_label.setWrap(1);
        const error_widget = error_label.as(gtk.Widget);
        error_widget.addCssClass("onda-settings-error");
        error_widget.setHexpand(1);
        self.error_label = error_label;
        const cancel = gtk.Button.newWithLabel(i18n.tr("Cancel").ptr);
        _ = gtk.Button.signals.clicked.connect(cancel, *SettingsScreen, onCancelClicked, self, .{});
        const save = gtk.Button.newWithLabel(i18n.tr("Save").ptr);
        save.as(gtk.Widget).addCssClass("pearl-primary");
        _ = gtk.Button.signals.clicked.connect(save, *SettingsScreen, onSaveClicked, self, .{});
        footer.append(error_widget);
        footer.append(cancel.as(gtk.Widget));
        footer.append(save.as(gtk.Widget));
        main.append(footer_widget);

        root.append(main_widget);

        for (options) |option| {
            self.appendRow(option.name, option.value) catch |err| {
                std.log.err("failed to add settings row: {s}", .{@errorName(err)});
            };
        }
        self.selectPage(0);
    }

    fn buildSidebar(self: *SettingsScreen) *gtk.Widget {
        const sidebar = gtk.Box.new(.vertical, 0);
        const sidebar_widget = sidebar.as(gtk.Widget);
        sidebar_widget.addCssClass("onda-settings-sidebar");
        sidebar_widget.setHexpand(0);
        sidebar_widget.setVexpand(1);
        sidebar_widget.setSizeRequest(208, -1);

        const header = gtk.Box.new(.vertical, 0);
        const header_widget = header.as(gtk.Widget);
        header_widget.addCssClass("onda-settings-sidebar-header");
        header_widget.setHexpand(1);
        const title = pearl.widgets.label(i18n.tr("Settings").ptr, "onda-settings-sidebar-title");
        title.setWrap(0);
        title.as(gtk.Widget).setHexpand(1);
        header.append(title.as(gtk.Widget));
        sidebar.append(header_widget);

        const nav = gtk.Box.new(.vertical, 2);
        const nav_widget = nav.as(gtk.Widget);
        nav_widget.addCssClass("onda-settings-nav");
        nav_widget.setHexpand(1);

        var current_group: ?Group = null;
        for (page_order, 0..) |page, index| {
            const group = pageGroup(page);
            if (current_group == null or current_group.? != group) {
                const group_title: [:0]const u8 = switch (group) {
                    .player => i18n.tr("Player"),
                    .application => i18n.tr("Application"),
                };
                const group_label = pearl.widgets.label(group_title.ptr, "pearl-secondary");
                group_label.setWrap(0);
                group_label.as(gtk.Widget).addCssClass("onda-settings-nav-group");
                group_label.as(gtk.Widget).setHexpand(1);
                nav.append(group_label.as(gtk.Widget));
                current_group = group;
            }

            const button = self.buildNavButton(page);
            _ = gtk.ToggleButton.signals.toggled.connect(button, *SettingsScreen, onNavToggled, self, .{});
            nav.append(button.as(gtk.Widget));
            self.nav_buttons[index] = button;
        }

        const scroll = gtk.ScrolledWindow.new();
        scroll.setPolicy(.never, .automatic);
        scroll.as(gtk.Widget).setHexpand(1);
        scroll.as(gtk.Widget).setVexpand(1);
        scroll.setChild(nav_widget);
        sidebar.append(scroll.as(gtk.Widget));

        return sidebar_widget;
    }

    fn buildNavButton(_: *SettingsScreen, page: Page) *gtk.ToggleButton {
        const button = gtk.ToggleButton.new();
        const content = pearl.widgets.row(10);
        content.as(gtk.Widget).setHexpand(1);
        const image = pearl.widgets.icon(pageIcon(page));
        image.setPixelSize(18);
        content.append(image.as(gtk.Widget));
        const label = pearl.widgets.label(pageTitle(page).ptr, null);
        label.setWrap(0);
        label.setEllipsize(.end);
        label.as(gtk.Widget).setHexpand(1);
        content.append(label.as(gtk.Widget));
        button.as(gtk.Button).setChild(content.as(gtk.Widget));
        const widget = button.as(gtk.Widget);
        widget.addCssClass("flat");
        widget.addCssClass("onda-settings-nav-item");
        widget.setHalign(.fill);
        widget.setHexpand(1);
        pearl.widgets.name(widget, pageTitle(page).ptr);
        return button;
    }

    fn buildPlaceholderPage(self: *SettingsScreen, body: *gtk.Box) void {
        _ = self;
        const card = pearl.widgets.card();
        const card_widget = card.as(gtk.Widget);
        card_widget.addCssClass("onda-settings-card");
        card_widget.addCssClass("onda-settings-placeholder");
        card.setSpacing(8);
        const note = pearl.widgets.label(i18n.tr("Options for this section will appear here.").ptr, "pearl-secondary");
        note.setWrap(1);
        card.append(note.as(gtk.Widget));
        body.append(card_widget);
    }

    fn buildAdvancedPage(self: *SettingsScreen, body: *gtk.Box) void {
        const card = pearl.widgets.card();
        const card_widget = card.as(gtk.Widget);
        card_widget.addCssClass("onda-settings-card");
        card.setSpacing(12);

        const title = pearl.widgets.label(i18n.tr("Extra mpv options").ptr, "pearl-card-title");
        title.setWrap(0);
        title.as(gtk.Widget).setHexpand(1);
        card.append(title.as(gtk.Widget));

        const description = pearl.widgets.label(
            i18n.tr("Extra mpv options are applied to the player. Options that cannot change at runtime apply after restart.").ptr,
            "pearl-secondary",
        );
        description.setWrap(1);
        card.append(description.as(gtk.Widget));

        const entries_box = gtk.Box.new(.vertical, 8);
        const entries_widget = entries_box.as(gtk.Widget);
        entries_widget.addCssClass("onda-settings-options");
        entries_widget.setHexpand(1);
        self.entries_box = entries_box;
        card.append(entries_widget);

        const add = gtk.Button.newWithLabel(i18n.tr("Add option").ptr);
        const add_widget = add.as(gtk.Widget);
        add_widget.addCssClass("onda-settings-add-option");
        add_widget.setHalign(.start);
        _ = gtk.Button.signals.clicked.connect(add, *SettingsScreen, onAddClicked, self, .{});
        card.append(add_widget);

        body.append(card_widget);
    }

    pub fn setVisible(self: *SettingsScreen, visible: bool) void {
        const root = self.root orelse return;
        self.visible = visible;
        if (visible) {
            root.removeCssClass("onda-settings-hidden");
            root.setCanTarget(1);
            root.setCanFocus(1);
            if (self.error_label) |label| label.setText("");
        } else {
            root.addCssClass("onda-settings-hidden");
            root.setCanTarget(0);
            root.setCanFocus(0);
        }
    }

    pub fn isVisible(self: *const SettingsScreen) bool {
        return self.visible;
    }

    pub fn setTopMargin(self: *SettingsScreen, margin: c_int) void {
        const root = self.root orelse return;
        root.setMarginTop(@max(0, margin));
    }

    pub fn focusInitial(self: *SettingsScreen) void {
        const button = self.nav_buttons[self.selected_page] orelse return;
        _ = button.as(gtk.Widget).grabFocus();
    }

    pub fn shutdown(self: *SettingsScreen) void {
        if (self.shutting_down) return;
        self.shutting_down = true;
        self.rows.deinit(self.allocator);
        self.rows = .empty;
    }

    pub fn showError(self: *SettingsScreen, text: [:0]const u8) void {
        const label = self.error_label orelse return;
        label.setText(text.ptr);
    }

    pub fn collectOptions(self: *const SettingsScreen, allocator: std.mem.Allocator, out: *std.ArrayList(preferences.Option)) !void {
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

    fn selectPage(self: *SettingsScreen, index: usize) void {
        if (index >= page_order.len) return;
        const page = page_order[index];
        self.selected_page = index;
        if (self.stack) |stack| stack.setVisibleChildName(pageName(page));
        if (self.heading) |label| label.setText(pageTitle(page).ptr);
        if (self.subtitle) |label| label.setText(pageSubtitle(page).ptr);

        self.updating_nav = true;
        for (self.nav_buttons, 0..) |maybe, current| {
            if (maybe) |button| {
                if (button.getActive() != @intFromBool(current == index)) {
                    button.setActive(@intFromBool(current == index));
                }
            }
        }
        self.updating_nav = false;
    }

    fn appendRow(self: *SettingsScreen, name_text: [:0]const u8, value_text: [:0]const u8) !void {
        const entries_box = self.entries_box orelse return error.NoPanel;
        const row = gtk.Box.new(.horizontal, 8);
        const row_widget = row.as(gtk.Widget);
        row_widget.setHexpand(1);

        const name = gtk.Entry.new();
        name.as(gtk.Widget).setHexpand(1);
        name.as(gtk.Widget).setSizeRequest(110, -1);
        name.setMaxLength(@intCast(preferences.max_option_name));
        name.setPlaceholderText(i18n.tr("Option name").ptr);
        name.as(gtk.Editable).setText(name_text.ptr);

        const value = gtk.Entry.new();
        value.as(gtk.Widget).setHexpand(1);
        value.setMaxLength(@intCast(preferences.max_option_value));
        value.setPlaceholderText(i18n.tr("Option value").ptr);
        value.as(gtk.Editable).setText(value_text.ptr);

        const remove = pearl.widgets.iconButton("pearl-window-close-symbolic", i18n.tr("Remove option").ptr);
        remove.as(gtk.Widget).addCssClass("onda-settings-option-remove");
        _ = gtk.Button.signals.clicked.connect(remove, *SettingsScreen, onRemoveClicked, self, .{});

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

    fn onNavToggled(button: *gtk.ToggleButton, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down or self.updating_nav) return;
        var index: ?usize = null;
        for (self.nav_buttons, 0..) |maybe, current| {
            if (maybe == button) {
                index = current;
                break;
            }
        }
        const selected = index orelse return;
        if (button.getActive() == 0) {
            self.updating_nav = true;
            button.setActive(1);
            self.updating_nav = false;
            return;
        }
        self.selectPage(selected);
    }

    fn onCancelClicked(_: *gtk.Button, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.close(self.handlers.context);
    }

    fn onSaveClicked(_: *gtk.Button, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.save(self.handlers.context, self);
    }

    fn onAddClicked(_: *gtk.Button, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down) return;
        self.appendRow("", "") catch |err| {
            std.log.err("failed to add settings row: {s}", .{@errorName(err)});
        };
    }

    fn onRemoveClicked(remove: *gtk.Button, self: *SettingsScreen) callconv(.c) void {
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

test "settings screen declarations compile" {
    std.testing.refAllDecls(@This());
}
