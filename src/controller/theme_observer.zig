// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gio = @import("gio2");
const glib = @import("glib2");
const gobject = @import("gobject2");
const appearance = @import("appearance.zig");

pub const Callbacks = struct {
    context: *anyopaque,
    changed: *const fn (context: *anyopaque) void,
};

/// Observes Pearl's published palette file and the desktop portal appearance
/// settings. All callbacks and D-Bus/file notifications run on the GLib main
/// context.
pub const ThemeObserver = struct {
    allocator: std.mem.Allocator = std.heap.c_allocator,
    callbacks: Callbacks = undefined,
    initialized: bool = false,
    shutting_down: bool = false,
    connection: ?*gio.DBusConnection = null,
    subscription_id: c_uint = 0,
    monitor: ?*gio.FileMonitor = null,
    monitor_handler: c_ulong = 0,
    monitor_directory: bool = false,
    appearance_path: ?[:0]u8 = null,
    portal_variant: ?appearance.Variant = null,
    reduced_motion: bool = false,
    palette: ?appearance.Palette = null,

    pub fn init(self: *ThemeObserver, allocator: std.mem.Allocator, callbacks: Callbacks) void {
        self.* = .{
            .allocator = allocator,
            .callbacks = callbacks,
            .initialized = true,
        };
        self.appearance_path = std.fmt.allocPrintSentinel(
            allocator,
            "{s}/pearl/appearance.json",
            .{std.mem.span(glib.getUserRuntimeDir())},
            0,
        ) catch null;
        if (self.appearance_path) |path| {
            _ = self.refreshPublished();
            self.startMonitor(path);
        }
        self.startPortal();
    }

    pub fn deinit(self: *ThemeObserver) void {
        if (!self.initialized) return;
        self.shutting_down = true;
        if (self.connection) |connection| {
            if (self.subscription_id != 0) {
                gio.DBusConnection.signalUnsubscribe(connection, self.subscription_id);
                self.subscription_id = 0;
            }
            connection.unref();
            self.connection = null;
        }
        if (self.monitor) |monitor| {
            if (self.monitor_handler != 0) {
                gobject.signalHandlerDisconnect(monitor.as(gobject.Object), self.monitor_handler);
                self.monitor_handler = 0;
            }
            _ = monitor.cancel();
            monitor.unref();
            self.monitor = null;
        }
        if (self.appearance_path) |path| {
            self.allocator.free(path);
            self.appearance_path = null;
        }
        self.initialized = false;
    }

    pub fn variant(self: *const ThemeObserver, fallback: appearance.Variant) appearance.Variant {
        return self.portal_variant orelse fallback;
    }

    pub fn reducedMotion(self: *const ThemeObserver) bool {
        return self.reduced_motion;
    }

    pub fn publishedPalette(self: *const ThemeObserver) ?appearance.Palette {
        return self.palette;
    }

    fn startMonitor(self: *ThemeObserver, path: [:0]const u8) void {
        var err: ?*glib.Error = null;
        var monitor: ?*gio.FileMonitor = null;
        if (std.fs.path.dirname(path)) |parent_slice| {
            const parent = self.allocator.dupeSentinel(u8, parent_slice, 0) catch null;
            if (parent) |parent_path| {
                defer self.allocator.free(parent_path);
                const directory = gio.File.newForPath(parent_path.ptr);
                defer directory.unref();
                monitor = directory.monitorDirectory(.{ .watch_moves = true }, null, &err);
                if (err) |e| {
                    e.free();
                    err = null;
                }
                if (monitor != null) self.monitor_directory = true;
            }
        }
        if (monitor == null) {
            const file = gio.File.newForPath(path.ptr);
            defer file.unref();
            monitor = file.monitorFile(.{ .watch_moves = true }, null, &err);
            if (err) |e| e.free();
        }
        const active = monitor orelse return;
        self.monitor = active;
        self.monitor_handler = gio.FileMonitor.signals.changed.connect(active, *ThemeObserver, onMonitorChanged, self, .{});
    }

    fn onMonitorChanged(
        _: *gio.FileMonitor,
        file: *gio.File,
        _: ?*gio.File,
        _: gio.FileMonitorEvent,
        self: *ThemeObserver,
    ) callconv(.c) void {
        if (self.shutting_down) return;
        if (self.monitor_directory) {
            const raw_path = file.getPath() orelse return;
            defer glib.free(@ptrCast(raw_path));
            const changed_path = std.mem.span(raw_path);
            const watched = self.appearance_path orelse return;
            if (!std.mem.eql(u8, changed_path, watched)) return;
        }
        if (self.refreshPublished()) self.notifyChanged();
    }

    fn refreshPublished(self: *ThemeObserver) bool {
        const path = self.appearance_path orelse return false;
        var next: ?appearance.Palette = null;
        var contents: [*]u8 = undefined;
        var length: usize = 0;
        var err: ?*glib.Error = null;
        if (glib.fileGetContents(path.ptr, &contents, &length, &err) != 0) {
            defer glib.free(@ptrCast(contents));
            if (length <= appearance.max_published_bytes) {
                next = appearance.parsePublished(self.allocator, contents[0..length]) catch null;
            }
        } else if (err) |e| e.free();
        const changed = !appearance.paletteEql(self.palette, next);
        self.palette = next;
        return changed;
    }

    fn startPortal(self: *ThemeObserver) void {
        var err: ?*glib.Error = null;
        const connection = gio.busGetSync(.session, null, &err) orelse {
            if (err) |e| e.free();
            return;
        };
        if (err) |e| e.free();
        self.connection = connection;
        self.subscription_id = gio.DBusConnection.signalSubscribe(
            connection,
            "org.freedesktop.portal.Desktop",
            "org.freedesktop.portal.Settings",
            "SettingChanged",
            "/org/freedesktop/portal/desktop",
            "org.freedesktop.appearance",
            .{},
            onPortalSettingChanged,
            self,
            null,
        );
        if (readPortalValue(self.allocator, connection, "color-scheme")) |value| {
            defer glib.Variant.unref(value);
            if (variantIsType(value, "u")) {
                self.portal_variant = appearance.variantFromPortalColorScheme(value.getUint32());
            }
        }
        if (readPortalValue(self.allocator, connection, "reduced-motion")) |value| {
            defer glib.Variant.unref(value);
            if (variantIsType(value, "u")) {
                self.reduced_motion = appearance.reducedMotionFromPortal(value.getUint32());
            }
        }
    }

    fn onPortalSettingChanged(
        _: *gio.DBusConnection,
        _: ?[*:0]const u8,
        _: [*:0]const u8,
        _: [*:0]const u8,
        _: [*:0]const u8,
        parameters: *glib.Variant,
        user_data: ?*anyopaque,
    ) callconv(.c) void {
        const self: *ThemeObserver = @ptrCast(@alignCast(user_data orelse return));
        if (self.shutting_down or parameters.nChildren() < 3) return;

        const namespace = parameters.getChildValue(0);
        defer glib.Variant.unref(namespace);
        if (!variantIsType(namespace, "s")) return;
        if (!std.mem.eql(u8, std.mem.span(namespace.getString(null)), "org.freedesktop.appearance")) return;

        const key_value = parameters.getChildValue(1);
        defer glib.Variant.unref(key_value);
        if (!variantIsType(key_value, "s")) return;
        const key = std.mem.span(key_value.getString(null));

        const wrapped = parameters.getChildValue(2);
        defer glib.Variant.unref(wrapped);
        const value = unwrapVariant(wrapped) orelse return;
        defer glib.Variant.unref(value);

        const before_variant = self.portal_variant;
        const before_reduced = self.reduced_motion;
        const before_palette = self.palette;

        if (std.mem.eql(u8, key, "color-scheme") and variantIsType(value, "u")) {
            self.portal_variant = appearance.variantFromPortalColorScheme(value.getUint32());
        } else if (std.mem.eql(u8, key, "reduced-motion") and variantIsType(value, "u")) {
            self.reduced_motion = appearance.reducedMotionFromPortal(value.getUint32());
        }
        _ = self.refreshPublished();

        if (before_variant != self.portal_variant or
            before_reduced != self.reduced_motion or
            !appearance.paletteEql(before_palette, self.palette))
        {
            self.notifyChanged();
        }
    }

    fn notifyChanged(self: *ThemeObserver) void {
        if (self.shutting_down) return;
        self.callbacks.changed(self.callbacks.context);
    }
};

fn variantIsType(value: *glib.Variant, signature: []const u8) bool {
    return std.mem.eql(u8, std.mem.span(value.getTypeString()), signature);
}

fn unwrapVariant(value: *glib.Variant) ?*glib.Variant {
    if (variantIsType(value, "v")) return glib.Variant.getVariant(value);
    return glib.Variant.ref(value);
}

fn readPortalValue(allocator: std.mem.Allocator, connection: *gio.DBusConnection, key: []const u8) ?*glib.Variant {
    const text = std.fmt.allocPrintSentinel(allocator, "('org.freedesktop.appearance', '{s}')", .{key}, 0) catch return null;
    defer allocator.free(text);

    var parse_err: ?*glib.Error = null;
    const parameters = glib.Variant.parse(null, text.ptr, null, null, &parse_err) orelse {
        if (parse_err) |e| e.free();
        return null;
    };
    defer glib.Variant.unref(parameters);

    var err: ?*glib.Error = null;
    const reply = gio.DBusConnection.callSync(
        connection,
        "org.freedesktop.portal.Desktop",
        "/org/freedesktop/portal/desktop",
        "org.freedesktop.portal.Settings",
        "Read",
        parameters,
        null,
        .flags_none,
        1000,
        null,
        &err,
    ) orelse {
        if (err) |e| e.free();
        return null;
    };
    defer glib.Variant.unref(reply);
    if (reply.nChildren() == 0) return null;
    const child = reply.getChildValue(0);
    defer glib.Variant.unref(child);
    return unwrapVariant(child);
}

test "theme observer declarations compile" {
    std.testing.refAllDecls(@This());
}
