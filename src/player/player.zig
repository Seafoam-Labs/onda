// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const glib = @import("glib2");
const mpv = @import("mpv");
const node = @import("mpv_node.zig");

pub const MAX_DRAIN_EVENTS: usize = 256;

pub const MpvError = error{
    EventQueueFull,
    OutOfMemory,
    Uninitialized,
    InvalidParameter,
    OptionNotFound,
    OptionFormat,
    OptionError,
    PropertyNotFound,
    PropertyFormat,
    PropertyUnavailable,
    PropertyError,
    Command,
    LoadingFailed,
    AudioOutputInitFailed,
    VideoOutputInitFailed,
    NothingToPlay,
    UnknownFormat,
    Unsupported,
    NotImplemented,
    Generic,
    Unknown,
};

pub const InitError = MpvError || error{CreateFailed};
pub const NodePropertyError = MpvError || node.NodeError;

pub const OptionOverride = struct {
    name: [:0]const u8,
    value: [:0]const u8,
};

pub const ExtraOption = struct {
    name: [:0]const u8,
    value: [:0]const u8,
};

pub const OptionIssue = struct {
    name: [:0]u8,
    detail: [:0]u8,

    pub fn deinit(self: *OptionIssue, allocator: std.mem.Allocator) void {
        allocator.free(self.name);
        allocator.free(self.detail);
    }
};

pub const RuntimeOptionResult = union(enum) {
    applied,
    requires_restart,
    rejected: MpvError,
};

pub const option_overrides = [_]OptionOverride{
    .{ .name = "idle", .value = "yes" },
    .{ .name = "terminal", .value = "no" },
    .{ .name = "osc", .value = "no" },
    .{ .name = "osd-level", .value = "0" },
    .{ .name = "vo", .value = "libmpv" },
    .{ .name = "config", .value = "yes" },
    .{ .name = "input-default-bindings", .value = "yes" },
};

/// Set only before mpv_initialize, so mpv.conf and Preferences can change them.
pub const option_defaults = [_]OptionOverride{
    .{ .name = "hwdec", .value = "auto-safe" },
    // Video timed to the display instead of to audio. On a fixed refresh
    // output this removes the periodic hold or drop from frame rates that do
    // not divide the refresh rate. Audio is resampled by well under 1% for
    // common rates. A later mpv.conf can still select another mode.
    .{ .name = "video-sync", .value = "display-resample" },
};

pub fn isReservedOption(name: []const u8) bool {
    if (std.mem.eql(u8, name, "config-dir")) return true;
    for (option_overrides) |opt| {
        if (std.mem.eql(u8, opt.name, name)) return true;
    }
    return false;
}

/// Options mpv accepts as property updates even when the setting only applies
/// on the next mpv initialization. Updated as mpv exposes no update-flag query.
fn isRestartOnlyOption(name: []const u8) bool {
    const restart_only = [_][]const u8{
        "ao",
        "audio-client-name",
        "gpu-api",
        "gpu-context",
        "gpu-dumb-mode",
        "gpu-hwdec-interop",
        "gpu-sw",
        "input-builtin-bindings",
        "input-default-bindings",
        "input-vo-keyboard",
        "load-scripts",
        "script",
        "scripts",
        "vo",
    };
    for (restart_only) |candidate| {
        if (std.mem.eql(u8, candidate, name)) return true;
    }
    return false;
}

pub fn errorFromCode(code: c_int) ?MpvError {
    if (code >= 0) return null;
    return switch (code) {
        mpv.MPV_ERROR_EVENT_QUEUE_FULL => error.EventQueueFull,
        mpv.MPV_ERROR_NOMEM => error.OutOfMemory,
        mpv.MPV_ERROR_UNINITIALIZED => error.Uninitialized,
        mpv.MPV_ERROR_INVALID_PARAMETER => error.InvalidParameter,
        mpv.MPV_ERROR_OPTION_NOT_FOUND => error.OptionNotFound,
        mpv.MPV_ERROR_OPTION_FORMAT => error.OptionFormat,
        mpv.MPV_ERROR_OPTION_ERROR => error.OptionError,
        mpv.MPV_ERROR_PROPERTY_NOT_FOUND => error.PropertyNotFound,
        mpv.MPV_ERROR_PROPERTY_FORMAT => error.PropertyFormat,
        mpv.MPV_ERROR_PROPERTY_UNAVAILABLE => error.PropertyUnavailable,
        mpv.MPV_ERROR_PROPERTY_ERROR => error.PropertyError,
        mpv.MPV_ERROR_COMMAND => error.Command,
        mpv.MPV_ERROR_LOADING_FAILED => error.LoadingFailed,
        mpv.MPV_ERROR_AO_INIT_FAILED => error.AudioOutputInitFailed,
        mpv.MPV_ERROR_VO_INIT_FAILED => error.VideoOutputInitFailed,
        mpv.MPV_ERROR_NOTHING_TO_PLAY => error.NothingToPlay,
        mpv.MPV_ERROR_UNKNOWN_FORMAT => error.UnknownFormat,
        mpv.MPV_ERROR_UNSUPPORTED => error.Unsupported,
        mpv.MPV_ERROR_NOT_IMPLEMENTED => error.NotImplemented,
        mpv.MPV_ERROR_GENERIC => error.Generic,
        else => error.Unknown,
    };
}

pub fn check(code: c_int) MpvError!void {
    if (errorFromCode(code)) |err| return err;
}

pub fn errorString(code: c_int) []const u8 {
    const raw = mpv.mpv_error_string(code);
    if (raw == null) return "unknown mpv error";
    return std.mem.span(@as([*:0]const u8, @ptrCast(raw)));
}

pub const EventHandler = struct {
    context: ?*anyopaque = null,
    callback: *const fn (context: ?*anyopaque, player: *Player, event: *const mpv.mpv_event) void,
};

pub const Player = struct {
    allocator: std.mem.Allocator,
    handle: ?*mpv.mpv_handle = null,
    event_handler: ?EventHandler = null,
    drain_pending: std.atomic.Value(bool) = .init(false),
    shutting_down: std.atomic.Value(bool) = .init(false),

    pub fn init(
        self: *Player,
        allocator: std.mem.Allocator,
        event_handler: ?EventHandler,
        config_dir: [:0]const u8,
        extra_options: []const ExtraOption,
        issues: ?*std.ArrayList(OptionIssue),
    ) InitError!void {
        self.* = .{
            .allocator = allocator,
            .event_handler = event_handler,
        };

        _ = std.c.setlocale(.NUMERIC, "C");
        const handle = mpv.mpv_create() orelse return error.CreateFailed;
        self.handle = handle;

        var initialized = false;
        errdefer {
            self.handle = null;
            if (initialized) {
                mpv.mpv_terminate_destroy(handle);
            } else {
                mpv.mpv_destroy(handle);
            }
        }

        try check(mpv.mpv_set_option_string(handle, "config-dir", config_dir.ptr));
        for (option_overrides) |opt| {
            try check(mpv.mpv_set_option_string(handle, opt.name.ptr, opt.value.ptr));
        }
        for (option_defaults) |opt| {
            try check(mpv.mpv_set_option_string(handle, opt.name.ptr, opt.value.ptr));
        }
        for (extra_options) |opt| {
            if (isReservedOption(opt.name)) {
                std.log.warn("extra mpv option '{s}' is reserved; skipped", .{opt.name});
                appendIssue(self.allocator, issues, opt.name, "reserved option");
                continue;
            }
            const code = mpv.mpv_set_option_string(handle, opt.name.ptr, opt.value.ptr);
            if (errorFromCode(code)) |_| {
                const detail = errorString(code);
                std.log.err("extra mpv option '{s}' rejected: {s}", .{ opt.name, detail });
                appendIssue(self.allocator, issues, opt.name, detail);
            }
        }
        try check(mpv.mpv_initialize(handle));
        initialized = true;
        // mpv.conf is parsed during initialize and can override pre-init options.
        for (option_overrides) |opt| {
            try check(mpv.mpv_set_property_string(handle, opt.name.ptr, opt.value.ptr));
        }

        mpv.mpv_set_wakeup_callback(handle, wakeupCallback, @ptrCast(self));
        try check(mpv.mpv_request_log_messages(handle, "warn"));
    }

    pub fn beginShutdown(self: *Player) void {
        self.shutting_down.store(true, .release);
    }

    pub fn clearWakeupCallback(self: *Player) void {
        const handle = self.handle orelse return;
        mpv.mpv_set_wakeup_callback(handle, null, null);
    }

    pub fn invalidateIdles(self: *Player) void {
        self.drain_pending.store(false, .release);
        _ = glib.Source.removeByUserData(@ptrCast(self));
    }

    pub fn terminate(self: *Player) void {
        const handle = self.handle orelse return;
        self.handle = null;
        mpv.mpv_terminate_destroy(handle);
    }

    pub fn deinit(self: *Player) void {
        self.beginShutdown();
        self.clearWakeupCallback();
        self.invalidateIdles();
        self.terminate();
    }

    fn activeHandle(self: *Player) MpvError!*mpv.mpv_handle {
        const handle = self.handle orelse return error.Uninitialized;
        if (self.shutting_down.load(.acquire)) return error.Uninitialized;
        return handle;
    }

    pub fn observeProperty(self: *Player, reply_userdata: u64, name: [:0]const u8, format: c_int) MpvError!void {
        const handle = try self.activeHandle();
        try check(mpv.mpv_observe_property(handle, reply_userdata, name.ptr, @intCast(format)));
    }

    pub fn unobserveProperty(self: *Player, reply_userdata: u64) MpvError!void {
        const handle = try self.activeHandle();
        try check(mpv.mpv_unobserve_property(handle, reply_userdata));
    }

    fn isUnavailable(code: c_int) bool {
        return code == mpv.MPV_ERROR_PROPERTY_UNAVAILABLE or code == mpv.MPV_ERROR_PROPERTY_NOT_FOUND;
    }

    pub fn getPropertyFlag(self: *Player, name: [:0]const u8) MpvError!?bool {
        const handle = try self.activeHandle();
        var value: c_int = 0;
        const code = mpv.mpv_get_property(handle, name.ptr, @intCast(mpv.MPV_FORMAT_FLAG), @ptrCast(&value));
        if (isUnavailable(code)) return null;
        try check(code);
        return value != 0;
    }

    pub fn getPropertyInt64(self: *Player, name: [:0]const u8) MpvError!?i64 {
        const handle = try self.activeHandle();
        var value: i64 = 0;
        const code = mpv.mpv_get_property(handle, name.ptr, @intCast(mpv.MPV_FORMAT_INT64), @ptrCast(&value));
        if (isUnavailable(code)) return null;
        try check(code);
        return value;
    }

    pub fn getPropertyDouble(self: *Player, name: [:0]const u8) MpvError!?f64 {
        const handle = try self.activeHandle();
        var value: f64 = 0;
        const code = mpv.mpv_get_property(handle, name.ptr, @intCast(mpv.MPV_FORMAT_DOUBLE), @ptrCast(&value));
        if (isUnavailable(code)) return null;
        try check(code);
        return value;
    }

    /// Caller owns the returned string and frees it with the player allocator.
    pub fn getPropertyString(self: *Player, name: [:0]const u8) MpvError!?[:0]u8 {
        const handle = try self.activeHandle();
        var raw: [*c]u8 = null;
        const code = mpv.mpv_get_property(handle, name.ptr, @intCast(mpv.MPV_FORMAT_STRING), @ptrCast(&raw));
        if (isUnavailable(code)) return null;
        try check(code);
        if (@intFromPtr(raw) == 0) return null;
        defer mpv.mpv_free(@ptrCast(raw));
        const text = std.mem.span(@as([*:0]const u8, @ptrCast(raw)));
        return try self.allocator.dupeSentinel(u8, text, 0);
    }

    /// Caller owns the returned value and deinits it with the player allocator.
    pub fn getPropertyNode(self: *Player, name: [:0]const u8) NodePropertyError!?node.Value {
        const handle = try self.activeHandle();
        var raw: mpv.mpv_node = std.mem.zeroes(mpv.mpv_node);
        const code = mpv.mpv_get_property(handle, name.ptr, @intCast(mpv.MPV_FORMAT_NODE), @ptrCast(&raw));
        if (isUnavailable(code)) return null;
        try check(code);
        return try node.parseAndFree(self.allocator, &raw);
    }

    pub fn setPropertyFlag(self: *Player, name: [:0]const u8, value: bool) MpvError!void {
        const handle = try self.activeHandle();
        var raw: c_int = @intFromBool(value);
        try check(mpv.mpv_set_property(handle, name.ptr, @intCast(mpv.MPV_FORMAT_FLAG), @ptrCast(&raw)));
    }

    pub fn setPropertyString(self: *Player, name: [:0]const u8, value: [:0]const u8) MpvError!void {
        const handle = try self.activeHandle();
        try check(mpv.mpv_set_property_string(handle, name.ptr, value.ptr));
    }

    pub fn setPropertyDouble(self: *Player, name: [:0]const u8, value: f64) MpvError!void {
        const handle = try self.activeHandle();
        var raw = value;
        try check(mpv.mpv_set_property(handle, name.ptr, @intCast(mpv.MPV_FORMAT_DOUBLE), @ptrCast(&raw)));
    }

    fn optionExists(self: *Player, name: []const u8) bool {
        const handle = self.handle orelse return false;
        var buffer: [96]u8 = undefined;
        const property = formatZ(&buffer, "option-info/{s}", .{name}) orelse return false;
        var raw: mpv.mpv_node = std.mem.zeroes(mpv.mpv_node);
        const code = mpv.mpv_get_property(handle, property.ptr, @intCast(mpv.MPV_FORMAT_NODE), @ptrCast(&raw));
        if (code < 0) return false;
        mpv.mpv_free_node_contents(&raw);
        return true;
    }

    /// Applies an option at runtime when possible. An option that exists but
    /// cannot be changed on the live handle requires a restart; unknown
    /// options and rejected values are returned as errors.
    pub fn applyRuntimeOption(self: *Player, name: [:0]const u8, value: [:0]const u8) RuntimeOptionResult {
        if (isReservedOption(name)) return .{ .rejected = error.InvalidParameter };
        if (isRestartOnlyOption(name)) return .requires_restart;
        const handle = self.activeHandle() catch |err| return .{ .rejected = err };
        const code = mpv.mpv_set_property_string(handle, name.ptr, value.ptr);
        if (errorFromCode(code)) |err| {
            if (self.optionExists(name)) {
                switch (err) {
                    error.PropertyUnavailable,
                    error.Unsupported,
                    error.NotImplemented,
                    => return .requires_restart,
                    else => return .{ .rejected = err },
                }
            }
            return .{ .rejected = err };
        }
        return .applied;
    }

    pub fn command(self: *Player, args: []const [:0]const u8) MpvError!void {
        const handle = try self.activeHandle();
        const argv = try self.commandArgs(args);
        defer self.allocator.free(argv);
        try check(mpv.mpv_command(handle, argv.ptr));
    }

    /// Does not wait for mpv, which can itself be waiting for the calling thread to
    /// draw a frame. A command that fails later is logged when mpv replies.
    pub fn commandAsync(self: *Player, args: []const [:0]const u8) MpvError!void {
        const handle = try self.activeHandle();
        const argv = try self.commandArgs(args);
        defer self.allocator.free(argv);
        try check(mpv.mpv_command_async(handle, 0, argv.ptr));
    }

    fn commandArgs(self: *Player, args: []const [:0]const u8) MpvError![][*c]const u8 {
        if (args.len == 0) return error.InvalidParameter;
        const argv = try self.allocator.alloc([*c]const u8, args.len + 1);
        for (args, 0..) |arg, i| argv[i] = arg.ptr;
        argv[args.len] = null;
        return argv;
    }

    /// Waits for every command sent without waiting. mpv answers a later read or
    /// blocking command first, even when those were sent before it.
    pub fn finishCommands(self: *Player) void {
        const handle = self.activeHandle() catch return;
        mpv.mpv_wait_async_requests(handle);
    }

    /// Adds to a number without waiting for mpv.
    pub fn addToProperty(self: *Player, name: [:0]const u8, amount: f64) MpvError!void {
        var buffer: [32]u8 = undefined;
        const text = formatZ(&buffer, "{d}", .{amount}) orelse return error.InvalidParameter;
        try self.commandAsync(&.{ "add", name, text });
    }

    pub fn drain(self: *Player) void {
        if (self.shutting_down.load(.acquire)) return;
        const handle = self.handle orelse return;

        self.drain_pending.store(false, .release);

        var drained_all = false;
        var count: usize = 0;
        while (count < MAX_DRAIN_EVENTS) : (count += 1) {
            const event = mpv.mpv_wait_event(handle, 0);
            if (event == null) {
                drained_all = true;
                break;
            }
            if (event.*.event_id == mpv.MPV_EVENT_NONE) {
                drained_all = true;
                break;
            }
            if (self.event_handler) |handler| {
                handler.callback(handler.context, self, event);
            }
            if (self.shutting_down.load(.acquire)) return;
        }

        if (!drained_all) {
            if (!self.drain_pending.swap(true, .acq_rel)) {
                _ = glib.idleAdd(drainIdle, @ptrCast(self));
            }
        }
    }

    fn wakeupCallback(data: ?*anyopaque) callconv(.c) void {
        const self: *Player = @ptrCast(@alignCast(data orelse return));
        if (self.shutting_down.load(.acquire)) return;
        if (!self.drain_pending.swap(true, .acq_rel)) {
            _ = glib.idleAdd(drainIdle, @ptrCast(self));
        }
    }

    fn drainIdle(data: ?*anyopaque) callconv(.c) c_int {
        const self: *Player = @ptrCast(@alignCast(data orelse return 0));
        self.drain();
        return @intFromBool(glib.SOURCE_REMOVE);
    }
};

fn formatZ(buffer: []u8, comptime fmt: []const u8, args: anytype) ?[:0]const u8 {
    if (buffer.len == 0) return null;
    const writable = buffer[0 .. buffer.len - 1];
    const written = std.fmt.bufPrint(writable, fmt, args) catch return null;
    writable[written.len] = 0;
    return writable[0..written.len :0];
}

fn appendIssue(allocator: std.mem.Allocator, issues: ?*std.ArrayList(OptionIssue), name: []const u8, detail: []const u8) void {
    const list = issues orelse return;
    const owned_name = allocator.dupeSentinel(u8, name, 0) catch return;
    const owned_detail = allocator.dupeSentinel(u8, detail, 0) catch {
        allocator.free(owned_name);
        return;
    };
    list.append(allocator, .{ .name = owned_name, .detail = owned_detail }) catch {
        allocator.free(owned_name);
        allocator.free(owned_detail);
    };
}

test "restart-only option classification covers known startup options" {
    try std.testing.expect(isRestartOnlyOption("gpu-api"));
    try std.testing.expect(isRestartOnlyOption("load-scripts"));
    try std.testing.expect(isRestartOnlyOption("audio-client-name"));
    try std.testing.expect(!isRestartOnlyOption("volume-max"));
    try std.testing.expect(!isRestartOnlyOption("hwdec"));
    try std.testing.expect(!isRestartOnlyOption("cursor-autohide"));
}

test "static option overrides and config-dir cover the reserved options" {
    try std.testing.expectEqual(@as(usize, 7), option_overrides.len);
    try std.testing.expect(isReservedOption("config-dir"));
    try std.testing.expectEqualStrings("idle", option_overrides[0].name);
    try std.testing.expectEqualStrings("yes", option_overrides[0].value);
    try std.testing.expectEqualStrings("terminal", option_overrides[1].name);
    try std.testing.expectEqualStrings("no", option_overrides[1].value);
    try std.testing.expectEqualStrings("osc", option_overrides[2].name);
    try std.testing.expectEqualStrings("no", option_overrides[2].value);
    try std.testing.expectEqualStrings("osd-level", option_overrides[3].name);
    try std.testing.expectEqualStrings("0", option_overrides[3].value);
    try std.testing.expectEqualStrings("vo", option_overrides[4].name);
    try std.testing.expectEqualStrings("libmpv", option_overrides[4].value);
    try std.testing.expectEqualStrings("config", option_overrides[5].name);
    try std.testing.expectEqualStrings("yes", option_overrides[5].value);
    try std.testing.expectEqualStrings("input-default-bindings", option_overrides[6].name);
    try std.testing.expectEqualStrings("yes", option_overrides[6].value);
}

test "mpv error codes map to the Zig error set" {
    try check(0);
    try check(1);
    try std.testing.expectError(error.EventQueueFull, check(mpv.MPV_ERROR_EVENT_QUEUE_FULL));
    try std.testing.expectError(error.OutOfMemory, check(mpv.MPV_ERROR_NOMEM));
    try std.testing.expectError(error.Uninitialized, check(mpv.MPV_ERROR_UNINITIALIZED));
    try std.testing.expectError(error.InvalidParameter, check(mpv.MPV_ERROR_INVALID_PARAMETER));
    try std.testing.expectError(error.PropertyNotFound, check(mpv.MPV_ERROR_PROPERTY_NOT_FOUND));
    try std.testing.expectError(error.PropertyFormat, check(mpv.MPV_ERROR_PROPERTY_FORMAT));
    try std.testing.expectError(error.PropertyUnavailable, check(mpv.MPV_ERROR_PROPERTY_UNAVAILABLE));
    try std.testing.expectError(error.PropertyError, check(mpv.MPV_ERROR_PROPERTY_ERROR));
    try std.testing.expectError(error.Command, check(mpv.MPV_ERROR_COMMAND));
    try std.testing.expectError(error.Unknown, check(-999));
}

test "mpv error strings are non-empty" {
    try std.testing.expect(errorString(mpv.MPV_ERROR_COMMAND).len > 0);
}
