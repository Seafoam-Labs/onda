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

const PortalReadKind = enum { color_scheme, reduced_motion };
const PortalReadSlot = struct {
    observer: *ThemeObserver,
    kind: PortalReadKind,
};

/// Observes Pearl's published palette file and the desktop portal appearance
/// settings. All callbacks and D-Bus/file notifications run on the GLib main
/// context.
pub const ThemeObserver = struct {
    allocator: std.mem.Allocator = std.heap.c_allocator,
    callbacks: Callbacks = undefined,
    initialized: bool = false,
    shutting_down: bool = false,
    cancellable: ?*gio.Cancellable = null,
    connection: ?*gio.DBusConnection = null,
    subscription_id: c_uint = 0,
    portal_read_color: PortalReadSlot = undefined,
    portal_read_motion: PortalReadSlot = undefined,
    monitor: ?*gio.FileMonitor = null,
    monitor_handler: c_ulong = 0,
    monitor_watches_parent: bool = false,
    appearance_path: ?[:0]u8 = null,
    pearl_dir: ?[:0]u8 = null,
    portal_variant: ?appearance.Variant = null,
    reduced_motion: bool = false,
    palette: ?appearance.Palette = null,

    pub fn init(self: *ThemeObserver, allocator: std.mem.Allocator, callbacks: Callbacks) void {
        self.* = .{
            .allocator = allocator,
            .callbacks = callbacks,
            .initialized = true,
        };
        const runtime_dir = std.mem.span(glib.getUserRuntimeDir());
        self.appearance_path = std.fmt.allocPrintSentinel(
            allocator,
            "{s}/pearl/appearance.json",
            .{runtime_dir},
            0,
        ) catch null;
        self.pearl_dir = std.fmt.allocPrintSentinel(allocator, "{s}/pearl", .{runtime_dir}, 0) catch null;
        self.portal_read_color = .{ .observer = self, .kind = .color_scheme };
        self.portal_read_motion = .{ .observer = self, .kind = .reduced_motion };
        self.cancellable = gio.Cancellable.new();
        if (self.appearance_path) |_| {
            _ = self.refreshPublished();
            self.startMonitor();
        }
        self.startPortal();
    }

    pub fn deinit(self: *ThemeObserver) void {
        if (!self.initialized) return;
        self.shutting_down = true;
        if (self.cancellable) |cancellable| {
            cancellable.cancel();
            cancellable.unref();
            self.cancellable = null;
        }
        if (self.connection) |connection| {
            if (self.subscription_id != 0) {
                gio.DBusConnection.signalUnsubscribe(connection, self.subscription_id);
                self.subscription_id = 0;
            }
            connection.unref();
            self.connection = null;
        }
        self.stopMonitor();
        if (self.appearance_path) |path| {
            self.allocator.free(path);
            self.appearance_path = null;
        }
        if (self.pearl_dir) |path| {
            self.allocator.free(path);
            self.pearl_dir = null;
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

    fn stopMonitor(self: *ThemeObserver) void {
        if (self.monitor) |monitor| {
            if (self.monitor_handler != 0) {
                gobject.signalHandlerDisconnect(monitor.as(gobject.Object), self.monitor_handler);
                self.monitor_handler = 0;
            }
            _ = monitor.cancel();
            monitor.unref();
            self.monitor = null;
        }
        self.monitor_watches_parent = false;
    }

    fn monitorDirectory(path: [:0]const u8) ?*gio.FileMonitor {
        const directory = gio.File.newForPath(path.ptr);
        defer directory.unref();
        var err: ?*glib.Error = null;
        const monitor = directory.monitorDirectory(.{ .watch_moves = true }, null, &err);
        if (err) |e| e.free();
        return monitor;
    }

    fn startMonitor(self: *ThemeObserver) void {
        const target_dir = self.pearl_dir orelse return;
        const parent_slice = std.fs.path.dirname(target_dir) orelse return;
        const parent_dir = self.allocator.dupeSentinel(u8, parent_slice, 0) catch return;
        defer self.allocator.free(parent_dir);

        const target_exists = glib.fileTest(target_dir.ptr, .{ .is_dir = true }) != 0;
        var watches_parent = !target_exists;
        var monitor = monitorDirectory(if (watches_parent) parent_dir else target_dir);
        if (monitor == null and !watches_parent) {
            watches_parent = true;
            monitor = monitorDirectory(parent_dir);
        }
        const active = monitor orelse return;
        self.monitor = active;
        self.monitor_watches_parent = watches_parent;
        self.monitor_handler = gio.FileMonitor.signals.changed.connect(active, *ThemeObserver, onMonitorChanged, self, .{});
    }

    fn onMonitorChanged(
        _: *gio.FileMonitor,
        file: *gio.File,
        other_file: ?*gio.File,
        _: gio.FileMonitorEvent,
        self: *ThemeObserver,
    ) callconv(.c) void {
        if (self.shutting_down) return;
        const target_dir = self.pearl_dir orelse return;
        const target_path = self.appearance_path orelse return;
        const target_exists = glib.fileTest(target_dir.ptr, .{ .is_dir = true }) != 0;

        if (self.monitor_watches_parent) {
            if (target_exists) {
                self.stopMonitor();
                self.startMonitor();
                if (self.refreshPublished()) self.notifyChanged();
                return;
            }
            if (fileMatchesPath(file, target_dir) or
                (if (other_file) |other| fileMatchesPath(other, target_dir) else false))
            {
                if (self.refreshPublished()) self.notifyChanged();
            }
            return;
        }

        if (!target_exists) {
            self.stopMonitor();
            self.startMonitor();
            if (self.refreshPublished()) self.notifyChanged();
            return;
        }

        const matches = fileMatchesPath(file, target_path) or
            (if (other_file) |other| fileMatchesPath(other, target_path) else false);
        if (!matches) return;
        if (self.refreshPublished()) self.notifyChanged();
    }

    fn refreshPublished(self: *ThemeObserver) bool {
        const path = self.appearance_path orelse return false;
        const file = gio.File.newForPath(path.ptr);
        defer file.unref();
        var next = self.palette;
        if (file.queryExists(null) == 0) {
            next = null;
        } else {
            var err: ?*glib.Error = null;
            const info = file.queryInfo("standard::size", .{}, null, &err) orelse {
                if (err) |e| e.free();
                return false;
            };
            defer info.unref();
            if (err) |e| e.free();
            const size = info.getSize();
            if (size < 0 or size > appearance.max_published_bytes) return false;

            var contents: [*]u8 = undefined;
            var length: usize = 0;
            if (glib.fileGetContents(path.ptr, &contents, &length, &err) == 0) {
                if (err) |e| e.free();
                return false;
            }
            defer glib.free(@ptrCast(contents));
            if (length > appearance.max_published_bytes) return false;
            if (appearance.parsePublished(self.allocator, contents[0..length])) |palette| {
                next = palette;
            } else |_| {}
        }
        const changed = !appearance.paletteEql(self.palette, next);
        self.palette = next;
        return changed;
    }

    fn startPortal(self: *ThemeObserver) void {
        gio.busGet(.session, self.cancellable, onPortalBusReady, self);
    }

    fn readPortalValueAsync(self: *ThemeObserver, key: [:0]const u8, slot: *PortalReadSlot) void {
        const connection = self.connection orelse return;
        const text = std.fmt.allocPrintSentinel(
            self.allocator,
            "('org.freedesktop.appearance', '{s}')",
            .{key},
            0,
        ) catch return;
        defer self.allocator.free(text);
        var parse_err: ?*glib.Error = null;
        const parameters = glib.Variant.parse(null, text.ptr, null, null, &parse_err) orelse {
            if (parse_err) |e| e.free();
            return;
        };
        defer glib.Variant.unref(parameters);
        gio.DBusConnection.call(
            connection,
            "org.freedesktop.portal.Desktop",
            "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.Settings",
            "Read",
            parameters,
            null,
            .flags_none,
            5000,
            self.cancellable,
            onPortalReadReady,
            slot,
        );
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

fn onPortalBusReady(_: ?*gobject.Object, res: *gio.AsyncResult, data: ?*anyopaque) callconv(.c) void {
    const self: *ThemeObserver = @ptrCast(@alignCast(data orelse return));
    var err: ?*glib.Error = null;
    const connection = gio.busGetFinish(res, &err);
    if (err) |e| e.free();
    const active = connection orelse return;
    if (self.shutting_down) {
        active.unref();
        return;
    }
    self.connection = active;
    self.subscription_id = gio.DBusConnection.signalSubscribe(
        active,
        "org.freedesktop.portal.Desktop",
        "org.freedesktop.portal.Settings",
        "SettingChanged",
        "/org/freedesktop/portal/desktop",
        "org.freedesktop.appearance",
        .{},
        ThemeObserver.onPortalSettingChanged,
        self,
        null,
    );
    self.readPortalValueAsync("color-scheme", &self.portal_read_color);
    self.readPortalValueAsync("reduced-motion", &self.portal_read_motion);
}

fn onPortalReadReady(
    source_object: ?*gobject.Object,
    res: *gio.AsyncResult,
    data: ?*anyopaque,
) callconv(.c) void {
    const slot: *PortalReadSlot = @ptrCast(@alignCast(data orelse return));
    const self = slot.observer;
    const connection = gobject.ext.cast(gio.DBusConnection, source_object orelse return) orelse return;
    var err: ?*glib.Error = null;
    const reply = gio.DBusConnection.callFinish(connection, res, &err);
    if (err) |e| e.free();
    const value_reply = reply orelse return;
    defer glib.Variant.unref(value_reply);
    if (self.shutting_down or value_reply.nChildren() == 0) return;
    const child = value_reply.getChildValue(0);
    defer glib.Variant.unref(child);
    const value = unwrapVariant(child) orelse return;
    defer glib.Variant.unref(value);

    const before_variant = self.portal_variant;
    const before_reduced = self.reduced_motion;
    if (slot.kind == .color_scheme and variantIsType(value, "u")) {
        self.portal_variant = appearance.variantFromPortalColorScheme(value.getUint32());
    } else if (slot.kind == .reduced_motion and variantIsType(value, "u")) {
        self.reduced_motion = appearance.reducedMotionFromPortal(value.getUint32());
    }
    if (before_variant != self.portal_variant or before_reduced != self.reduced_motion) {
        self.notifyChanged();
    }
}

fn fileMatchesPath(file: *gio.File, path: []const u8) bool {
    const raw = file.getPath() orelse return false;
    defer glib.free(@ptrCast(raw));
    return std.mem.eql(u8, std.mem.span(raw), path);
}

fn variantIsType(value: *glib.Variant, signature: []const u8) bool {
    return std.mem.eql(u8, std.mem.span(value.getTypeString()), signature);
}

fn unwrapVariant(value: *glib.Variant) ?*glib.Variant {
    if (variantIsType(value, "v")) return glib.Variant.getVariant(value);
    return glib.Variant.ref(value);
}

test "theme observer declarations compile" {
    std.testing.refAllDecls(@This());
}
