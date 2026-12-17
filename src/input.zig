// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const player = @import("player.zig");

pub const ReservedAction = enum { quit, open, preferences };

const SpecialKey = struct {
    keyval: c_uint,
    name: []const u8,
};

const special_keys = [_]SpecialKey{
    .{ .keyval = gdk.KEY_space, .name = "SPACE" },
    .{ .keyval = gdk.KEY_Return, .name = "ENTER" },
    .{ .keyval = gdk.KEY_Tab, .name = "TAB" },
    .{ .keyval = gdk.KEY_ISO_Left_Tab, .name = "TAB" },
    .{ .keyval = gdk.KEY_BackSpace, .name = "BS" },
    .{ .keyval = gdk.KEY_Delete, .name = "DEL" },
    .{ .keyval = gdk.KEY_Insert, .name = "INS" },
    .{ .keyval = gdk.KEY_Home, .name = "HOME" },
    .{ .keyval = gdk.KEY_End, .name = "END" },
    .{ .keyval = gdk.KEY_Page_Up, .name = "PGUP" },
    .{ .keyval = gdk.KEY_Page_Down, .name = "PGDWN" },
    .{ .keyval = gdk.KEY_Escape, .name = "ESC" },
    .{ .keyval = gdk.KEY_Print, .name = "PRINT" },
    .{ .keyval = gdk.KEY_Left, .name = "LEFT" },
    .{ .keyval = gdk.KEY_Right, .name = "RIGHT" },
    .{ .keyval = gdk.KEY_Up, .name = "UP" },
    .{ .keyval = gdk.KEY_Down, .name = "DOWN" },
    .{ .keyval = gdk.KEY_KP_Space, .name = "SPACE" },
    .{ .keyval = gdk.KEY_KP_Tab, .name = "TAB" },
    .{ .keyval = gdk.KEY_KP_Enter, .name = "KP_ENTER" },
    .{ .keyval = gdk.KEY_KP_Add, .name = "KP_ADD" },
    .{ .keyval = gdk.KEY_KP_Subtract, .name = "KP_SUBTRACT" },
    .{ .keyval = gdk.KEY_KP_Multiply, .name = "KP_MULTIPLY" },
    .{ .keyval = gdk.KEY_KP_Divide, .name = "KP_DIVIDE" },
    .{ .keyval = gdk.KEY_KP_Decimal, .name = "KP_DEC" },
    .{ .keyval = gdk.KEY_KP_Delete, .name = "KP_DEL" },
    .{ .keyval = gdk.KEY_KP_Insert, .name = "KP_INS" },
    .{ .keyval = gdk.KEY_KP_Home, .name = "KP_HOME" },
    .{ .keyval = gdk.KEY_KP_End, .name = "KP_END" },
    .{ .keyval = gdk.KEY_KP_Page_Up, .name = "KP_PGUP" },
    .{ .keyval = gdk.KEY_KP_Page_Down, .name = "KP_PGDWN" },
    .{ .keyval = gdk.KEY_KP_Left, .name = "KP_LEFT" },
    .{ .keyval = gdk.KEY_KP_Right, .name = "KP_RIGHT" },
    .{ .keyval = gdk.KEY_KP_Up, .name = "KP_UP" },
    .{ .keyval = gdk.KEY_KP_Down, .name = "KP_DOWN" },
    .{ .keyval = gdk.KEY_KP_Begin, .name = "KP_BEGIN" },
    .{ .keyval = gdk.KEY_Menu, .name = "MENU" },
};

fn isModifierKey(keyval: c_uint) bool {
    return switch (keyval) {
        gdk.KEY_Shift_L,
        gdk.KEY_Shift_R,
        gdk.KEY_Control_L,
        gdk.KEY_Control_R,
        gdk.KEY_Alt_L,
        gdk.KEY_Alt_R,
        gdk.KEY_Meta_L,
        gdk.KEY_Meta_R,
        gdk.KEY_Super_L,
        gdk.KEY_Super_R,
        gdk.KEY_Hyper_L,
        gdk.KEY_Hyper_R,
        gdk.KEY_ISO_Level3_Shift,
        gdk.KEY_Mode_switch,
        gdk.KEY_Caps_Lock,
        gdk.KEY_Num_Lock,
        gdk.KEY_Scroll_Lock,
        => true,
        else => false,
    };
}

fn specialName(keyval: c_uint) ?[]const u8 {
    for (special_keys) |entry| {
        if (entry.keyval == keyval) return entry.name;
    }
    return null;
}

fn appendBytes(out: []u8, pos: *usize, text: []const u8) bool {
    if (pos.* + text.len > out.len) return false;
    @memcpy(out[pos.* .. pos.* + text.len], text);
    pos.* += text.len;
    return true;
}

pub fn reservedAction(keyval: c_uint, state: gdk.ModifierType) ?ReservedAction {
    if (!state.control_mask) return null;
    if (state.alt_mask or state.meta_mask or state.super_mask) return null;
    const lower = gdk.keyvalToLower(keyval);
    if (lower == gdk.KEY_q) return .quit;
    if (lower == gdk.KEY_o) return .open;
    if (lower == gdk.KEY_comma) return .preferences;
    return null;
}

pub fn keyName(out: []u8, keyval: c_uint, state: gdk.ModifierType) ?[]const u8 {
    if (isModifierKey(keyval)) return null;

    const is_function = keyval >= gdk.KEY_F1 and keyval <= gdk.KEY_F24;
    const is_kp_digit = keyval >= gdk.KEY_KP_0 and keyval <= gdk.KEY_KP_9;
    const special = specialName(keyval);
    const is_special = special != null or is_function or is_kp_digit;

    var pos: usize = 0;
    if (state.control_mask and !appendBytes(out, &pos, "Ctrl+")) return null;
    if (state.alt_mask and !appendBytes(out, &pos, "Alt+")) return null;
    if ((state.meta_mask or state.super_mask) and !appendBytes(out, &pos, "Meta+")) return null;
    if (is_special and state.shift_mask and !appendBytes(out, &pos, "Shift+")) return null;

    if (special) |name| {
        if (!appendBytes(out, &pos, name)) return null;
        return out[0..pos];
    }
    if (is_function) {
        const wrote = std.fmt.bufPrint(out[pos..], "F{d}", .{keyval - gdk.KEY_F1 + 1}) catch return null;
        pos += wrote.len;
        return out[0..pos];
    }
    if (is_kp_digit) {
        const wrote = std.fmt.bufPrint(out[pos..], "KP{d}", .{keyval - gdk.KEY_KP_0}) catch return null;
        pos += wrote.len;
        return out[0..pos];
    }

    const codepoint = gdk.keyvalToUnicode(keyval);
    if (codepoint == 0 or codepoint < 0x20 or codepoint == 0x7f or codepoint > 0x10ffff) return null;
    const len = std.unicode.utf8Encode(@intCast(codepoint), out[pos..]) catch return null;
    pos += len;
    return out[0..pos];
}

const HeldKey = struct {
    keyval: c_uint,
    keycode: c_uint,
    name_buf: [64]u8,
    name_len: usize,
};

pub const Input = struct {
    allocator: std.mem.Allocator,
    player: *player.Player,
    area: *gtk.GLArea,
    shutting_down: bool = false,
    held: std.ArrayList(HeldKey) = .empty,

    pub fn init(self: *Input, allocator: std.mem.Allocator, owner: *player.Player, window: *gtk.Window, area: *gtk.GLArea) void {
        self.* = .{
            .allocator = allocator,
            .player = owner,
            .area = area,
        };
        const area_widget = area.as(gtk.Widget);
        area_widget.setFocusable(1);

        const keys = gtk.EventControllerKey.new();
        keys.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.EventControllerKey.signals.key_pressed.connect(keys, *Input, onKeyPressed, self, .{});
        _ = gtk.EventControllerKey.signals.key_released.connect(keys, *Input, onKeyReleased, self, .{});
        window.as(gtk.Widget).addController(keys.as(gtk.EventController));

        const focus = gtk.EventControllerFocus.new();
        _ = gtk.EventControllerFocus.signals.leave.connect(focus, *Input, onFocusLeave, self, .{});
        area_widget.addController(focus.as(gtk.EventController));

        const click = gtk.GestureClick.new();
        click.as(gtk.GestureSingle).setButton(0);
        _ = gtk.GestureClick.signals.pressed.connect(click, *Input, onPointerPressed, self, .{});
        area_widget.addController(click.as(gtk.EventController));

        _ = gobject.Object.signals.notify.connect(window, *Input, onWindowNotify, self, .{});
    }

    pub fn shutdown(self: *Input) void {
        self.shutting_down = true;
        self.held.clearRetainingCapacity();
    }

    pub fn deinit(self: *Input) void {
        self.shutdown();
        self.held.deinit(self.allocator);
    }

    fn onPointerPressed(_: *gtk.GestureClick, _: c_int, _: f64, _: f64, self: *Input) callconv(.c) void {
        if (self.shutting_down) return;
        _ = self.area.as(gtk.Widget).grabFocus();
    }

    fn onFocusLeave(_: *gtk.EventControllerFocus, self: *Input) callconv(.c) void {
        if (self.shutting_down) return;
        self.releaseHeld();
    }

    fn onWindowNotify(window: *gtk.Window, pspec: *gobject.ParamSpec, self: *Input) callconv(.c) void {
        if (self.shutting_down) return;
        const name = std.mem.span(pspec.f_name orelse return);
        if (!std.mem.eql(u8, name, "is-active")) return;
        if (window.isActive() != 0) return;
        self.releaseHeld();
    }

    fn releaseHeld(self: *Input) void {
        if (self.held.items.len == 0) return;
        self.held.clearRetainingCapacity();
        self.sendKeyCommand("keyup", "");
    }

    fn matchesKey(held: HeldKey, keyval: c_uint, keycode: c_uint) bool {
        if (keycode != 0 and held.keycode != 0) return held.keycode == keycode;
        return held.keyval == keyval;
    }

    fn onKeyPressed(_: *gtk.EventControllerKey, keyval: c_uint, keycode: c_uint, state: gdk.ModifierType, self: *Input) callconv(.c) c_int {
        if (self.shutting_down) return 0;
        if (reservedAction(keyval, state)) |action| {
            self.handleReserved(action);
            return 1;
        }
        if (self.area.as(gtk.Widget).hasFocus() == 0) return 0;
        if (isModifierKey(keyval)) return 1;
        for (self.held.items) |held| {
            if (matchesKey(held, keyval, keycode)) return 1;
        }
        var name_buf: [64]u8 = undefined;
        const name = keyName(&name_buf, keyval, state) orelse return 1;
        if (self.held.items.len >= 16) return 1;
        var held: HeldKey = undefined;
        held.keyval = keyval;
        held.keycode = keycode;
        held.name_len = name.len;
        @memcpy(held.name_buf[0..name.len], name);
        self.held.append(self.allocator, held) catch return 1;
        self.sendKeyCommand("keydown", name);
        return 1;
    }

    fn onKeyReleased(_: *gtk.EventControllerKey, keyval: c_uint, keycode: c_uint, _: gdk.ModifierType, self: *Input) callconv(.c) void {
        if (self.shutting_down) return;
        var index: ?usize = null;
        for (self.held.items, 0..) |held, i| {
            if (matchesKey(held, keyval, keycode)) {
                index = i;
                break;
            }
        }
        const found = index orelse return;
        const held = self.held.orderedRemove(found);
        self.sendKeyCommand("keyup", held.name_buf[0..held.name_len]);
    }

    fn handleReserved(self: *Input, action: ReservedAction) void {
        switch (action) {
            .quit => {
                self.player.command(&.{"quit"}) catch |err| {
                    std.log.err("quit command failed: {s}", .{@errorName(err)});
                };
            },
            .open, .preferences => {},
        }
    }

    fn sendKeyCommand(self: *Input, command: [:0]const u8, name: []const u8) void {
        if (name.len == 0) {
            self.player.command(&.{command}) catch |err| {
                std.log.err("input command failed: {s}", .{@errorName(err)});
            };
            return;
        }
        var buf: [65]u8 = undefined;
        if (name.len > 64) return;
        @memcpy(buf[0..name.len], name);
        buf[name.len] = 0;
        const key_name: [:0]const u8 = buf[0..name.len :0];
        self.player.command(&.{ command, key_name }) catch |err| {
            std.log.err("input command failed: {s}", .{@errorName(err)});
        };
    }
};

test "keymap produces mpv key names" {
    var buf: [64]u8 = undefined;
    const no_mods: gdk.ModifierType = .{};
    try std.testing.expectEqualStrings("a", keyName(&buf, gdk.KEY_a, no_mods).?);
    try std.testing.expectEqualStrings("A", keyName(&buf, gdk.KEY_A, no_mods).?);
    try std.testing.expectEqualStrings("SPACE", keyName(&buf, gdk.KEY_space, no_mods).?);
    try std.testing.expectEqualStrings("ENTER", keyName(&buf, gdk.KEY_Return, no_mods).?);
    try std.testing.expectEqualStrings("F5", keyName(&buf, gdk.KEY_F5, no_mods).?);
    try std.testing.expectEqualStrings("KP_ENTER", keyName(&buf, gdk.KEY_KP_Enter, no_mods).?);
    try std.testing.expectEqualStrings("KP7", keyName(&buf, gdk.KEY_KP_7, no_mods).?);
    try std.testing.expect(keyName(&buf, gdk.KEY_Shift_L, no_mods) == null);
}

test "keymap applies modifiers and special shift rules" {
    var buf: [64]u8 = undefined;
    const ctrl: gdk.ModifierType = .{ .control_mask = true };
    const shift: gdk.ModifierType = .{ .shift_mask = true };
    try std.testing.expectEqualStrings("Ctrl+q", keyName(&buf, gdk.KEY_q, ctrl).?);
    try std.testing.expectEqualStrings("Shift+LEFT", keyName(&buf, gdk.KEY_Left, shift).?);
    try std.testing.expectEqualStrings("A", keyName(&buf, gdk.KEY_A, shift).?);
}

test "reserved keys are matched before forwarding" {
    const ctrl: gdk.ModifierType = .{ .control_mask = true };
    try std.testing.expectEqual(ReservedAction.quit, reservedAction(gdk.KEY_q, ctrl).?);
    try std.testing.expectEqual(ReservedAction.open, reservedAction(gdk.KEY_o, ctrl).?);
    try std.testing.expectEqual(ReservedAction.preferences, reservedAction(gdk.KEY_comma, ctrl).?);
    try std.testing.expect(reservedAction(gdk.KEY_q, .{}) == null);
}

test "held key matching follows keycode across modifier changes" {
    var held: HeldKey = undefined;
    held.keyval = gdk.KEY_1;
    held.keycode = 10;
    try std.testing.expect(Input.matchesKey(held, gdk.KEY_exclam, 10));
    try std.testing.expect(!Input.matchesKey(held, gdk.KEY_1, 11));
}
