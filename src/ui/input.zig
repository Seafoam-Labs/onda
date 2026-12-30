// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const gobject = @import("gobject2");
const graphene = @import("graphene1");
const gtk = @import("gtk4");
const player = @import("../player/player.zig");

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

pub fn focusTraversalKey(keyval: c_uint, state: gdk.ModifierType) bool {
    if (state.control_mask or state.alt_mask or state.meta_mask or state.super_mask) return false;
    return keyval == gdk.KEY_Tab or keyval == gdk.KEY_ISO_Left_Tab or keyval == gdk.KEY_KP_Tab;
}

/// Keys that press a focused `GtkButton`.
pub fn buttonKey(keyval: c_uint, state: gdk.ModifierType) bool {
    if (state.shift_mask or state.control_mask or state.alt_mask or state.meta_mask or state.super_mask) return false;
    return switch (keyval) {
        gdk.KEY_space, gdk.KEY_KP_Space, gdk.KEY_Return, gdk.KEY_ISO_Enter, gdk.KEY_KP_Enter => true,
        else => false,
    };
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
    name_buf: [64]u8 = undefined,
    name_len: usize,
    forwarded: bool = true,
};

const ActiveButton = struct {
    name_len: u8 = 0,
    name_buf: [40]u8 = undefined,
};

const button_count: usize = 20;

pub const ActivityHandler = struct {
    context: ?*anyopaque = null,
    callback: *const fn (context: ?*anyopaque) void,
};

pub const ReservedHandler = struct {
    context: ?*anyopaque = null,
    callback: *const fn (context: ?*anyopaque, action: ReservedAction) void,
};

pub const Input = struct {
    allocator: std.mem.Allocator,
    player: *player.Player,
    window: *gtk.Window,
    area: *gtk.GLArea,
    activity: ?ActivityHandler = null,
    pointer_activity: ?ActivityHandler = null,
    reserved: ?ReservedHandler = null,
    shutting_down: bool = false,
    held: std.ArrayList(HeldKey) = .empty,
    active_buttons: [button_count]ActiveButton = @splat(.{}),
    last_mouse_x: ?c_int = null,
    last_mouse_y: ?c_int = null,
    key_forwarding_enabled: bool = true,
    /// Set by Tab and cleared by a click, so Enter and Space press a button
    /// only when it was reached from the keyboard.
    tab_focus: bool = false,
    /// Set by Tab until a click or a button press: the user is still looking for a
    /// button, so the controls should not hide.
    tab_browsing: bool = false,

    pub fn init(self: *Input, allocator: std.mem.Allocator, owner: *player.Player, window: *gtk.Window, area: *gtk.GLArea) void {
        self.* = .{
            .allocator = allocator,
            .player = owner,
            .window = window,
            .area = area,
        };
        const area_widget = area.as(gtk.Widget);
        area_widget.setFocusable(1);

        const keys = gtk.EventControllerKey.new();
        keys.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.EventControllerKey.signals.key_pressed.connect(keys, *Input, onKeyPressed, self, .{});
        _ = gtk.EventControllerKey.signals.key_released.connect(keys, *Input, onKeyReleased, self, .{});
        window.as(gtk.Widget).addController(keys.as(gtk.EventController));

        const window_click = gtk.GestureClick.new();
        window_click.as(gtk.GestureSingle).setButton(0);
        window_click.as(gtk.EventController).setPropagationPhase(.capture);
        _ = gtk.GestureClick.signals.pressed.connect(window_click, *Input, onWindowPressed, self, .{});
        window.as(gtk.Widget).addController(window_click.as(gtk.EventController));

        const focus = gtk.EventControllerFocus.new();
        _ = gtk.EventControllerFocus.signals.leave.connect(focus, *Input, onFocusLeave, self, .{});
        area_widget.addController(focus.as(gtk.EventController));

        const motion = gtk.EventControllerMotion.new();
        _ = gtk.EventControllerMotion.signals.enter.connect(motion, *Input, onPointerEnter, self, .{});
        _ = gtk.EventControllerMotion.signals.motion.connect(motion, *Input, onPointerMotion, self, .{});
        area_widget.addController(motion.as(gtk.EventController));

        const click = gtk.GestureClick.new();
        click.as(gtk.GestureSingle).setButton(0);
        _ = gtk.GestureClick.signals.pressed.connect(click, *Input, onPointerPressed, self, .{});
        _ = gtk.GestureClick.signals.released.connect(click, *Input, onPointerReleased, self, .{});
        area_widget.addController(click.as(gtk.EventController));

        const drag = gtk.GestureDrag.new();
        drag.as(gtk.GestureSingle).setButton(gdk.BUTTON_PRIMARY);
        _ = gtk.GestureDrag.signals.drag_update.connect(drag, *Input, onDragUpdate, self, .{});
        area_widget.addController(drag.as(gtk.EventController));

        const scroll = gtk.EventControllerScroll.new(.{ .vertical = true, .horizontal = true });
        _ = gtk.EventControllerScroll.signals.scroll.connect(scroll, *Input, onScroll, self, .{});
        area_widget.addController(scroll.as(gtk.EventController));

        _ = gobject.Object.signals.notify.connect(window, *Input, onWindowNotify, self, .{});
    }

    pub fn setActivityHandler(self: *Input, handler: ActivityHandler) void {
        self.activity = handler;
    }

    pub fn setPointerActivityHandler(self: *Input, handler: ActivityHandler) void {
        self.pointer_activity = handler;
    }

    pub fn setReservedHandler(self: *Input, handler: ReservedHandler) void {
        self.reserved = handler;
    }

    /// While a text-entry UI such as the settings screen is open, keyboard
    /// events belong to GTK widgets instead of mpv. Held forwarded keys are
    /// released so mpv does not keep a key stuck down across the transition.
    pub fn setKeyForwardingEnabled(self: *Input, enabled: bool) void {
        if (self.key_forwarding_enabled == enabled) return;
        self.key_forwarding_enabled = enabled;
        if (!enabled) self.releaseHeld();
    }

    fn notifyActivity(self: *Input) void {
        if (self.activity) |handler| handler.callback(handler.context);
    }

    fn notifyPointerActivity(self: *Input) void {
        if (self.pointer_activity) |handler| handler.callback(handler.context);
        self.notifyActivity();
    }

    pub fn shutdown(self: *Input) void {
        self.shutting_down = true;
        self.held.clearRetainingCapacity();
        for (&self.active_buttons) |*button| button.name_len = 0;
    }

    pub fn deinit(self: *Input) void {
        self.shutdown();
        self.held.deinit(self.allocator);
    }

    fn onPointerEnter(_: *gtk.EventControllerMotion, _: f64, _: f64, self: *Input) callconv(.c) void {
        if (self.shutting_down) return;
        self.notifyPointerActivity();
    }

    fn onPointerMotion(_: *gtk.EventControllerMotion, x: f64, y: f64, self: *Input) callconv(.c) void {
        if (self.shutting_down) return;
        if (self.sendMousePosition(x, y)) self.notifyPointerActivity();
    }

    fn onWindowPressed(_: *gtk.GestureClick, _: c_int, _: f64, _: f64, self: *Input) callconv(.c) void {
        self.tab_focus = false;
        self.tab_browsing = false;
    }

    fn buttonHasTabFocus(self: *Input) bool {
        if (!self.tab_focus) return false;
        const focused = self.window.getFocus() orelse return false;
        if (gobject.ext.cast(gtk.Button, focused) == null) return false;
        // Hidden overlays keep their focused child but clear can-focus.
        var widget: ?*gtk.Widget = focused;
        while (widget) |current| : (widget = current.getParent()) {
            if (current.getCanFocus() == 0) return false;
        }
        return true;
    }

    fn onPointerPressed(gesture: *gtk.GestureClick, _: c_int, x: f64, y: f64, self: *Input) callconv(.c) void {
        if (self.shutting_down) return;
        self.notifyPointerActivity();
        _ = self.area.as(gtk.Widget).grabFocus();
        const gdk_button = gesture.as(gtk.GestureSingle).getCurrentButton();
        const mpv_button = buttonIndex(gdk_button) orelse return;
        var name_buf: [40]u8 = undefined;
        const base_state = gesture.as(gtk.EventController).getCurrentEventState();
        const name = modifiedKeyName(&name_buf, mpvButtonName(mpv_button), base_state) orelse return;
        var active = &self.active_buttons[mpv_button];
        if (active.name_len != 0) return;
        active.name_len = @intCast(name.len);
        @memcpy(active.name_buf[0..name.len], name);
        _ = self.sendMousePosition(x, y);
        self.sendKeyCommand("keydown", active.name_buf[0..active.name_len]);
    }

    fn onPointerReleased(gesture: *gtk.GestureClick, _: c_int, x: f64, y: f64, self: *Input) callconv(.c) void {
        if (self.shutting_down) return;
        self.notifyPointerActivity();
        const gdk_button = gesture.as(gtk.GestureSingle).getCurrentButton();
        const mpv_button = buttonIndex(gdk_button) orelse return;
        var active = &self.active_buttons[mpv_button];
        var name_buf: [40]u8 = undefined;
        var name: []const u8 = undefined;
        if (active.name_len != 0) {
            name = active.name_buf[0..active.name_len];
        } else {
            const state = gesture.as(gtk.EventController).getCurrentEventState();
            name = modifiedKeyName(&name_buf, mpvButtonName(mpv_button), state) orelse return;
        }
        _ = self.sendMousePosition(x, y);
        self.sendKeyCommand("keyup", name);
        active.name_len = 0;
    }

    /// Moves the window, which mpv does itself where it owns the window.
    fn onDragUpdate(drag: *gtk.GestureDrag, offset_x: f64, offset_y: f64, self: *Input) callconv(.c) void {
        if (self.shutting_down) return;
        const widget = self.area.as(gtk.Widget);
        if (widget.dragCheckThreshold(0, 0, @intFromFloat(offset_x), @intFromFloat(offset_y)) == 0) return;
        const gesture = drag.as(gtk.Gesture);
        const allowed = self.player.getPropertyFlag("window-dragging") catch null orelse true;
        if (!allowed or self.window.isFullscreen() != 0) {
            _ = gesture.setState(.denied);
            return;
        }
        const surface = self.window.as(gtk.Native).getSurface() orelse return;
        const toplevel = gobject.ext.cast(gdk.Toplevel, surface) orelse return;
        const device = gesture.getDevice() orelse return;
        _ = gesture.setState(.claimed);
        var x: f64 = 0;
        var y: f64 = 0;
        _ = drag.getStartPoint(&x, &y);
        // mpv drops the click when the pointer moves before the release.
        _ = self.sendMousePosition(x + offset_x, y + offset_y);
        self.releaseHeld();

        var point: graphene.Point = .{ .f_x = @floatCast(x), .f_y = @floatCast(y) };
        _ = widget.computePoint(self.window.as(gtk.Widget), &point, &point);
        var surface_x: f64 = 0;
        var surface_y: f64 = 0;
        self.window.as(gtk.Native).getSurfaceTransform(&surface_x, &surface_y);
        const controller = drag.as(gtk.EventController);
        toplevel.beginMove(device, gdk.BUTTON_PRIMARY, point.f_x + surface_x, point.f_y + surface_y, controller.getCurrentEventTime());
        // The compositor takes the pointer, so no release follows.
        controller.reset();
    }

    fn onScroll(controller: *gtk.EventControllerScroll, dx: f64, dy: f64, self: *Input) callconv(.c) c_int {
        if (self.shutting_down) return 0;
        self.notifyPointerActivity();
        const unit = controller.getUnit();
        const state = controller.as(gtk.EventController).getCurrentEventState();
        var handled = false;
        if (wheelScale(dy, unit)) |scale| {
            self.sendWheel(if (dy > 0) "WHEEL_DOWN" else "WHEEL_UP", state, scale);
            handled = true;
        }
        if (wheelScale(dx, unit)) |scale| {
            self.sendWheel(if (dx > 0) "WHEEL_RIGHT" else "WHEEL_LEFT", state, scale);
            handled = true;
        }
        return @intFromBool(handled);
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
        var any_button = false;
        for (&self.active_buttons) |*button| {
            if (button.name_len != 0) any_button = true;
            button.name_len = 0;
        }
        var any_forwarded = false;
        for (self.held.items) |held| {
            if (held.forwarded) any_forwarded = true;
        }
        if (self.held.items.len == 0 and !any_button) return;
        self.held.clearRetainingCapacity();
        if (any_forwarded or any_button) self.sendKeyCommand("keyup", "");
    }

    fn matchesKey(held: HeldKey, keyval: c_uint, keycode: c_uint) bool {
        if (keycode != 0 and held.keycode != 0) return held.keycode == keycode;
        return held.keyval == keyval;
    }

    fn onKeyPressed(_: *gtk.EventControllerKey, keyval: c_uint, keycode: c_uint, state: gdk.ModifierType, self: *Input) callconv(.c) c_int {
        if (self.shutting_down) return 0;
        self.notifyActivity();
        if (reservedAction(keyval, state)) |action| {
            for (self.held.items) |held| {
                if (matchesKey(held, keyval, keycode)) return 1;
            }
            if (self.held.items.len < 16) {
                self.held.append(self.allocator, .{
                    .keyval = keyval,
                    .keycode = keycode,
                    .name_len = 0,
                    .forwarded = false,
                }) catch {};
            }
            self.handleReserved(action);
            return 1;
        }
        if (!self.key_forwarding_enabled) return 0;
        if (focusTraversalKey(keyval, state)) {
            self.tab_focus = true;
            self.tab_browsing = true;
            return 0;
        }
        if (isModifierKey(keyval)) return 1;
        for (self.held.items) |held| {
            if (matchesKey(held, keyval, keycode)) return 1;
        }
        if (buttonKey(keyval, state) and self.buttonHasTabFocus()) {
            self.tab_browsing = false;
            return 0;
        }
        var name_buf: [64]u8 = undefined;
        const name = keyName(&name_buf, keyval, state) orelse return 1;
        if (self.held.items.len >= 16) return 1;
        var held: HeldKey = .{
            .keyval = keyval,
            .keycode = keycode,
            .name_len = name.len,
            .forwarded = true,
        };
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
        if (held.forwarded and self.key_forwarding_enabled) {
            self.sendKeyCommand("keyup", held.name_buf[0..held.name_len]);
        }
    }

    fn handleReserved(self: *Input, action: ReservedAction) void {
        const handler = self.reserved orelse return;
        handler.callback(handler.context, action);
    }

    fn sendMousePosition(self: *Input, x: f64, y: f64) bool {
        const scale = self.area.as(gtk.Widget).getScaleFactor();
        const px = toPhysical(x, scale) orelse return false;
        const py = toPhysical(y, scale) orelse return false;
        if (self.last_mouse_x == px and self.last_mouse_y == py) return false;
        var x_buf: [16]u8 = undefined;
        var y_buf: [16]u8 = undefined;
        const xs = formatZ(&x_buf, "{d}", .{px}) orelse return false;
        const ys = formatZ(&y_buf, "{d}", .{py}) orelse return false;
        self.last_mouse_x = px;
        self.last_mouse_y = py;
        self.runInputCommand(&.{ "mouse", xs, ys });
        return true;
    }

    fn sendWheel(self: *Input, base: []const u8, state: gdk.ModifierType, scale: f64) void {
        var name_buf: [40]u8 = undefined;
        const name = modifiedKeyName(&name_buf, base, state) orelse return;
        var key_buf: [41]u8 = undefined;
        if (name.len > 40) return;
        @memcpy(key_buf[0..name.len], name);
        key_buf[name.len] = 0;
        const key_name: [:0]const u8 = key_buf[0..name.len :0];
        var scale_buf: [64]u8 = undefined;
        const scale_arg = formatZ(&scale_buf, "{d:.6}", .{scale}) orelse return;
        self.runInputCommand(&.{ "keypress", key_name, scale_arg });
    }

    fn runInputCommand(self: *Input, args: []const [:0]const u8) void {
        self.player.commandAsync(args) catch |err| {
            std.log.err("input command failed: {s}", .{@errorName(err)});
        };
    }

    fn sendKeyCommand(self: *Input, command: [:0]const u8, name: []const u8) void {
        if (name.len == 0) {
            self.runInputCommand(&.{command});
            return;
        }
        var buf: [65]u8 = undefined;
        if (name.len > 64) return;
        @memcpy(buf[0..name.len], name);
        buf[name.len] = 0;
        const key_name: [:0]const u8 = buf[0..name.len :0];
        self.runInputCommand(&.{ command, key_name });
    }
};

fn formatZ(buffer: []u8, comptime fmt: []const u8, args: anytype) ?[:0]const u8 {
    if (buffer.len == 0) return null;
    const writable = buffer[0 .. buffer.len - 1];
    const written = std.fmt.bufPrint(writable, fmt, args) catch return null;
    writable[written.len] = 0;
    return writable[0..written.len :0];
}

fn appendModifiers(out: []u8, pos: *usize, state: gdk.ModifierType, include_shift: bool) bool {
    if (state.control_mask and !appendBytes(out, pos, "Ctrl+")) return false;
    if (state.alt_mask and !appendBytes(out, pos, "Alt+")) return false;
    if ((state.meta_mask or state.super_mask) and !appendBytes(out, pos, "Meta+")) return false;
    if (include_shift and state.shift_mask and !appendBytes(out, pos, "Shift+")) return false;
    return true;
}

fn modifiedKeyName(out: []u8, base: []const u8, state: gdk.ModifierType) ?[]const u8 {
    var pos: usize = 0;
    if (!appendModifiers(out, &pos, state, true)) return null;
    if (!appendBytes(out, &pos, base)) return null;
    return out[0..pos];
}

fn buttonIndex(gdk_button: c_uint) ?u8 {
    if (gdk_button == 0 or gdk_button > 20) return null;
    if (gdk_button >= 4 and gdk_button <= 7) return null;
    return @intCast(gdk_button - 1);
}

const mpv_button_names = [_][]const u8{
    "MBTN_LEFT",
    "MBTN_MID",
    "MBTN_RIGHT",
    "WHEEL_UP",
    "WHEEL_DOWN",
    "WHEEL_LEFT",
    "WHEEL_RIGHT",
    "MBTN_BACK",
    "MBTN_FORWARD",
    "MBTN9",
    "MBTN10",
    "MBTN11",
    "MBTN12",
    "MBTN13",
    "MBTN14",
    "MBTN15",
    "MBTN16",
    "MBTN17",
    "MBTN18",
    "MBTN19",
};

fn mpvButtonName(index: u8) []const u8 {
    return mpv_button_names[index];
}

fn toPhysical(value: f64, scale: c_int) ?c_int {
    if (!std.math.isFinite(value) or scale <= 0) return null;
    const scaled = value * @as(f64, @floatFromInt(scale));
    if (!std.math.isFinite(scaled)) return null;
    if (scaled > @as(f64, @floatFromInt(std.math.maxInt(c_int)))) return null;
    if (scaled < @as(f64, @floatFromInt(std.math.minInt(c_int)))) return null;
    return @intFromFloat(@round(scaled));
}

fn wheelScale(delta: f64, unit: gdk.ScrollUnit) ?f64 {
    const magnitude = @abs(delta);
    if (!std.math.isFinite(magnitude) or magnitude == 0) return null;
    return switch (unit) {
        .wheel => magnitude,
        .surface => @min(1.0, magnitude / 10.0),
        else => @min(1.0, magnitude / 10.0),
    };
}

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

test "key forwarding can be disabled and re-enabled" {
    var input: Input = .{
        .allocator = std.testing.allocator,
        .player = undefined,
        .window = undefined,
        .area = undefined,
    };
    try std.testing.expect(input.key_forwarding_enabled);
    input.setKeyForwardingEnabled(false);
    try std.testing.expect(!input.key_forwarding_enabled);
    input.setKeyForwardingEnabled(false);
    try std.testing.expect(!input.key_forwarding_enabled);
    input.setKeyForwardingEnabled(true);
    try std.testing.expect(input.key_forwarding_enabled);
}

test "only Tab focus traversal is deferred to GTK" {
    const no_mods: gdk.ModifierType = .{};
    const shift: gdk.ModifierType = .{ .shift_mask = true };
    const ctrl: gdk.ModifierType = .{ .control_mask = true };
    try std.testing.expect(focusTraversalKey(gdk.KEY_Tab, no_mods));
    try std.testing.expect(focusTraversalKey(gdk.KEY_ISO_Left_Tab, shift));
    try std.testing.expect(focusTraversalKey(gdk.KEY_KP_Tab, no_mods));
    try std.testing.expect(!focusTraversalKey(gdk.KEY_Tab, ctrl));
    try std.testing.expect(!focusTraversalKey(gdk.KEY_Left, no_mods));
    try std.testing.expect(!focusTraversalKey(gdk.KEY_space, no_mods));
}

test "only plain Enter and Space press a focused button" {
    const no_mods: gdk.ModifierType = .{};
    for ([_]c_uint{ gdk.KEY_space, gdk.KEY_KP_Space, gdk.KEY_Return, gdk.KEY_ISO_Enter, gdk.KEY_KP_Enter }) |keyval| {
        try std.testing.expect(buttonKey(keyval, no_mods));
        try std.testing.expect(!buttonKey(keyval, .{ .shift_mask = true }));
        try std.testing.expect(!buttonKey(keyval, .{ .control_mask = true }));
    }
    try std.testing.expect(buttonKey(gdk.KEY_space, .{ .lock_mask = true }));
    try std.testing.expect(!buttonKey(gdk.KEY_Left, no_mods));
    try std.testing.expect(!buttonKey(gdk.KEY_q, no_mods));
}

test "held key matching follows keycode across modifier changes" {
    var held: HeldKey = undefined;
    held.keyval = gdk.KEY_1;
    held.keycode = 10;
    try std.testing.expect(Input.matchesKey(held, gdk.KEY_exclam, 10));
    try std.testing.expect(!Input.matchesKey(held, gdk.KEY_1, 11));
}

test "mouse button mapping follows gdk numbering" {
    try std.testing.expectEqual(@as(?u8, 0), buttonIndex(1));
    try std.testing.expectEqual(@as(?u8, 1), buttonIndex(2));
    try std.testing.expectEqual(@as(?u8, 2), buttonIndex(3));
    try std.testing.expect(buttonIndex(4) == null);
    try std.testing.expect(buttonIndex(7) == null);
    try std.testing.expectEqual(@as(?u8, 7), buttonIndex(8));
    try std.testing.expectEqual(@as(?u8, 8), buttonIndex(9));
    try std.testing.expectEqual(@as(?u8, 9), buttonIndex(10));
    try std.testing.expectEqualStrings("MBTN_LEFT", mpvButtonName(0));
    try std.testing.expectEqualStrings("MBTN_RIGHT", mpvButtonName(2));
    try std.testing.expectEqualStrings("MBTN_BACK", mpvButtonName(7));
    try std.testing.expectEqualStrings("MBTN_FORWARD", mpvButtonName(8));
    try std.testing.expectEqualStrings("MBTN19", mpvButtonName(19));
}

test "pointer coordinates map logical to physical pixels" {
    try std.testing.expectEqual(@as(?c_int, 123), toPhysical(123.4, 1));
    try std.testing.expectEqual(@as(?c_int, 247), toPhysical(123.4, 2));
    try std.testing.expectEqual(@as(?c_int, 0), toPhysical(0.0, 2));
    try std.testing.expect(toPhysical(std.math.nan(f64), 1) == null);
    try std.testing.expect(toPhysical(10.0, 0) == null);
}

test "wheel mapping normalizes units and directions" {
    try std.testing.expectApproxEqAbs(@as(f64, 1.0), wheelScale(1.0, .wheel).?, 0.0001);
    try std.testing.expectApproxEqAbs(@as(f64, 0.5), wheelScale(-5.0, .surface).?, 0.0001);
    try std.testing.expectApproxEqAbs(@as(f64, 1.0), wheelScale(50.0, .surface).?, 0.0001);
    try std.testing.expect(wheelScale(0.0, .wheel) == null);
    try std.testing.expect(wheelScale(std.math.nan(f64), .wheel) == null);

    var buf: [40]u8 = undefined;
    const ctrl: gdk.ModifierType = .{ .control_mask = true };
    try std.testing.expectEqualStrings("Ctrl+WHEEL_UP", modifiedKeyName(&buf, "WHEEL_UP", ctrl).?);
    try std.testing.expectEqualStrings("Shift+MBTN_LEFT", modifiedKeyName(&buf, "MBTN_LEFT", .{ .shift_mask = true }).?);
}
