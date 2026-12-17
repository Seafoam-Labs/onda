// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const mpv = @import("mpv");
const events = @import("../player/events.zig");
const player = @import("../player/player.zig");

pub const PropertySpec = struct {
    id: u64,
    name: [:0]const u8,
    format: c_int,
};

pub const property_specs = [_]PropertySpec{
    .{ .id = 1, .name = "pause", .format = mpv.MPV_FORMAT_FLAG },
    .{ .id = 2, .name = "time-pos", .format = mpv.MPV_FORMAT_DOUBLE },
    .{ .id = 3, .name = "duration", .format = mpv.MPV_FORMAT_DOUBLE },
    .{ .id = 4, .name = "eof-reached", .format = mpv.MPV_FORMAT_FLAG },
    .{ .id = 5, .name = "idle-active", .format = mpv.MPV_FORMAT_FLAG },
    .{ .id = 6, .name = "seekable", .format = mpv.MPV_FORMAT_FLAG },
    .{ .id = 7, .name = "volume", .format = mpv.MPV_FORMAT_DOUBLE },
    .{ .id = 8, .name = "mute", .format = mpv.MPV_FORMAT_FLAG },
    .{ .id = 9, .name = "speed", .format = mpv.MPV_FORMAT_DOUBLE },
    .{ .id = 10, .name = "fullscreen", .format = mpv.MPV_FORMAT_FLAG },
    .{ .id = 11, .name = "filename", .format = mpv.MPV_FORMAT_STRING },
    .{ .id = 12, .name = "path", .format = mpv.MPV_FORMAT_STRING },
    .{ .id = 13, .name = "media-title", .format = mpv.MPV_FORMAT_STRING },
    .{ .id = 14, .name = "window-scale", .format = mpv.MPV_FORMAT_DOUBLE },
    .{ .id = 15, .name = "window-minimized", .format = mpv.MPV_FORMAT_FLAG },
    .{ .id = 16, .name = "window-maximized", .format = mpv.MPV_FORMAT_FLAG },
};

pub fn observeAll(player_ref: *player.Player) player.MpvError!void {
    for (property_specs) |spec| {
        try player_ref.observeProperty(spec.id, spec.name, spec.format);
    }
}

pub const State = struct {
    pause: bool = false,
    time_pos: ?f64 = null,
    duration: ?f64 = null,
    eof_reached: bool = false,
    idle_active: bool = false,
    seekable: bool = false,
    volume: ?f64 = null,
    mute: bool = false,
    speed: ?f64 = null,
    fullscreen: bool = false,
    window_scale: ?f64 = null,
    window_minimized: bool = false,
    window_maximized: bool = false,
    loading: bool = false,
    seeking: bool = false,
    filename: ?[:0]u8 = null,
    path: ?[:0]u8 = null,
    media_title: ?[:0]u8 = null,

    pub fn deinit(self: *State, allocator: std.mem.Allocator) void {
        if (self.filename) |value| allocator.free(value);
        if (self.path) |value| allocator.free(value);
        if (self.media_title) |value| allocator.free(value);
        self.* = .{};
    }

    pub fn seed(self: *State, allocator: std.mem.Allocator, player_ref: *player.Player) void {
        if (player_ref.getPropertyFlag("pause") catch null) |value| self.pause = value;
        if (player_ref.getPropertyDouble("time-pos") catch null) |value| self.time_pos = value;
        if (player_ref.getPropertyDouble("duration") catch null) |value| self.duration = value;
        if (player_ref.getPropertyFlag("eof-reached") catch null) |value| self.eof_reached = value;
        if (player_ref.getPropertyFlag("idle-active") catch null) |value| self.idle_active = value;
        if (player_ref.getPropertyFlag("seekable") catch null) |value| self.seekable = value;
        if (player_ref.getPropertyDouble("volume") catch null) |value| self.volume = value;
        if (player_ref.getPropertyFlag("mute") catch null) |value| self.mute = value;
        if (player_ref.getPropertyDouble("speed") catch null) |value| self.speed = value;
        if (player_ref.getPropertyFlag("fullscreen") catch null) |value| self.fullscreen = value;
        if (player_ref.getPropertyDouble("window-scale") catch null) |value| self.window_scale = value;
        if (player_ref.getPropertyFlag("window-minimized") catch null) |value| self.window_minimized = value;
        if (player_ref.getPropertyFlag("window-maximized") catch null) |value| self.window_maximized = value;
        seedString(allocator, &self.filename, player_ref, "filename");
        seedString(allocator, &self.path, player_ref, "path");
        seedString(allocator, &self.media_title, player_ref, "media-title");
    }

    fn isNone(change: events.PropertyChange) bool {
        return @as(c_int, @intCast(change.format)) == mpv.MPV_FORMAT_NONE;
    }

    fn applyFlag(slot: *bool, change: events.PropertyChange, expected: c_int) void {
        if (isNone(change)) {
            slot.* = false;
            return;
        }
        if (@as(c_int, @intCast(change.format)) != expected) return;
        if (change.flag()) |value| slot.* = value;
    }

    fn applyDouble(slot: *?f64, change: events.PropertyChange, expected: c_int) void {
        if (isNone(change)) {
            slot.* = null;
            return;
        }
        if (@as(c_int, @intCast(change.format)) != expected) return;
        if (change.double()) |value| slot.* = value;
    }

    fn applyString(allocator: std.mem.Allocator, slot: *?[:0]u8, change: events.PropertyChange, expected: c_int) std.mem.Allocator.Error!void {
        if (isNone(change)) {
            if (slot.*) |old| allocator.free(old);
            slot.* = null;
            return;
        }
        if (@as(c_int, @intCast(change.format)) != expected) return;
        const text = change.string() orelse {
            if (slot.*) |old| allocator.free(old);
            slot.* = null;
            return;
        };
        const copy = try allocator.dupeSentinel(u8, text, 0);
        if (slot.*) |old| allocator.free(old);
        slot.* = copy;
    }

    pub fn applyProperty(self: *State, allocator: std.mem.Allocator, change: events.PropertyChange) std.mem.Allocator.Error!void {
        if (std.mem.eql(u8, change.name, "pause")) {
            applyFlag(&self.pause, change, mpv.MPV_FORMAT_FLAG);
        } else if (std.mem.eql(u8, change.name, "time-pos")) {
            applyDouble(&self.time_pos, change, mpv.MPV_FORMAT_DOUBLE);
        } else if (std.mem.eql(u8, change.name, "duration")) {
            applyDouble(&self.duration, change, mpv.MPV_FORMAT_DOUBLE);
        } else if (std.mem.eql(u8, change.name, "eof-reached")) {
            applyFlag(&self.eof_reached, change, mpv.MPV_FORMAT_FLAG);
        } else if (std.mem.eql(u8, change.name, "idle-active")) {
            applyFlag(&self.idle_active, change, mpv.MPV_FORMAT_FLAG);
        } else if (std.mem.eql(u8, change.name, "seekable")) {
            applyFlag(&self.seekable, change, mpv.MPV_FORMAT_FLAG);
        } else if (std.mem.eql(u8, change.name, "volume")) {
            applyDouble(&self.volume, change, mpv.MPV_FORMAT_DOUBLE);
        } else if (std.mem.eql(u8, change.name, "mute")) {
            applyFlag(&self.mute, change, mpv.MPV_FORMAT_FLAG);
        } else if (std.mem.eql(u8, change.name, "speed")) {
            applyDouble(&self.speed, change, mpv.MPV_FORMAT_DOUBLE);
        } else if (std.mem.eql(u8, change.name, "fullscreen")) {
            applyFlag(&self.fullscreen, change, mpv.MPV_FORMAT_FLAG);
        } else if (std.mem.eql(u8, change.name, "window-scale")) {
            applyDouble(&self.window_scale, change, mpv.MPV_FORMAT_DOUBLE);
        } else if (std.mem.eql(u8, change.name, "window-minimized")) {
            applyFlag(&self.window_minimized, change, mpv.MPV_FORMAT_FLAG);
        } else if (std.mem.eql(u8, change.name, "window-maximized")) {
            applyFlag(&self.window_maximized, change, mpv.MPV_FORMAT_FLAG);
        } else if (std.mem.eql(u8, change.name, "filename")) {
            try applyString(allocator, &self.filename, change, mpv.MPV_FORMAT_STRING);
        } else if (std.mem.eql(u8, change.name, "path")) {
            try applyString(allocator, &self.path, change, mpv.MPV_FORMAT_STRING);
        } else if (std.mem.eql(u8, change.name, "media-title")) {
            try applyString(allocator, &self.media_title, change, mpv.MPV_FORMAT_STRING);
        }
    }

    pub fn applyEvent(self: *State, allocator: std.mem.Allocator, event: *const mpv.mpv_event) std.mem.Allocator.Error!void {
        if (events.propertyChange(event)) |change| {
            try self.applyProperty(allocator, change);
            return;
        }
        const id: c_int = @intCast(event.event_id);
        switch (id) {
            mpv.MPV_EVENT_START_FILE => {
                self.loading = true;
                self.seeking = false;
                self.eof_reached = false;
                self.idle_active = false;
            },
            mpv.MPV_EVENT_FILE_LOADED => {
                self.loading = false;
            },
            mpv.MPV_EVENT_IDLE => {
                self.loading = false;
                self.seeking = false;
                self.idle_active = true;
            },
            mpv.MPV_EVENT_SEEK => {
                self.seeking = true;
            },
            mpv.MPV_EVENT_PLAYBACK_RESTART => {
                self.seeking = false;
            },
            mpv.MPV_EVENT_END_FILE => {
                if (events.endFile(event)) |end| {
                    self.loading = false;
                    self.seeking = false;
                    self.eof_reached = @as(c_int, @intCast(end.reason)) == mpv.MPV_END_FILE_REASON_EOF;
                }
            },
            else => {},
        }
    }
};

fn seedString(allocator: std.mem.Allocator, slot: *?[:0]u8, player_ref: *player.Player, name: [:0]const u8) void {
    const value = player_ref.getPropertyString(name) catch return;
    if (value) |text| {
        if (slot.*) |old| allocator.free(old);
        slot.* = text;
    } else if (slot.*) |old| {
        allocator.free(old);
        slot.* = null;
    }
}

fn testChange(name: []const u8, format: c_int, data: ?*const anyopaque) events.PropertyChange {
    return .{ .name = name, .format = @intCast(format), .data = data };
}

test "property observer descriptors cover phase 2 properties" {
    try std.testing.expectEqual(@as(usize, 16), property_specs.len);
    try std.testing.expectEqualStrings("time-pos", property_specs[1].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_DOUBLE, property_specs[1].format);
    try std.testing.expectEqualStrings("media-title", property_specs[12].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_STRING, property_specs[12].format);
    try std.testing.expectEqualStrings("window-scale", property_specs[13].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_DOUBLE, property_specs[13].format);
}

test "property reducers update cache and clear unavailable values" {
    const allocator = std.testing.allocator;
    var state: State = .{};
    defer state.deinit(allocator);

    var flag: c_int = 1;
    try state.applyProperty(allocator, testChange("pause", mpv.MPV_FORMAT_FLAG, &flag));
    try std.testing.expect(state.pause);

    var number: f64 = 12.5;
    try state.applyProperty(allocator, testChange("duration", mpv.MPV_FORMAT_DOUBLE, &number));
    try std.testing.expectEqual(@as(?f64, 12.5), state.duration);
    try state.applyProperty(allocator, testChange("duration", mpv.MPV_FORMAT_NONE, null));
    try std.testing.expect(state.duration == null);

    var text_buf = [_:0]u8{ 'a', '.', 'm', 'k', 'v' };
    var string_ptr: [*c]const u8 = &text_buf;
    try state.applyProperty(allocator, testChange("filename", mpv.MPV_FORMAT_STRING, @ptrCast(&string_ptr)));
    text_buf[0] = 'X';
    try std.testing.expectEqualStrings("a.mkv", state.filename.?);

    var name_buf = [_:0]u8{ 'n', 'e', 'w' };
    string_ptr = &name_buf;
    try state.applyProperty(allocator, testChange("filename", mpv.MPV_FORMAT_STRING, @ptrCast(&string_ptr)));
    try std.testing.expectEqualStrings("new", state.filename.?);
    try state.applyProperty(allocator, testChange("filename", mpv.MPV_FORMAT_NONE, null));
    try std.testing.expect(state.filename == null);

    var bad: c_int = 1;
    try state.applyProperty(allocator, testChange("mute", mpv.MPV_FORMAT_FLAG, &bad));
    try std.testing.expect(state.mute);
    try state.applyProperty(allocator, testChange("mute", mpv.MPV_FORMAT_DOUBLE, &number));
    try std.testing.expect(state.mute);

    var scale: f64 = 1.5;
    try state.applyProperty(allocator, testChange("window-scale", mpv.MPV_FORMAT_DOUBLE, &scale));
    try std.testing.expectEqual(@as(?f64, 1.5), state.window_scale);
    var flag_min: c_int = 1;
    try state.applyProperty(allocator, testChange("window-minimized", mpv.MPV_FORMAT_FLAG, &flag_min));
    try std.testing.expect(state.window_minimized);
    var flag_max: c_int = 1;
    try state.applyProperty(allocator, testChange("window-maximized", mpv.MPV_FORMAT_FLAG, &flag_max));
    try std.testing.expect(state.window_maximized);
    try state.applyProperty(allocator, testChange("window-scale", mpv.MPV_FORMAT_NONE, null));
    try std.testing.expect(state.window_scale == null);
}

test "event reducers track loading, seeking and EOF" {
    const allocator = std.testing.allocator;
    var state: State = .{};
    defer state.deinit(allocator);

    var event: mpv.mpv_event = .{ .event_id = @intCast(mpv.MPV_EVENT_START_FILE), .@"error" = 0, .reply_userdata = 0, .data = null };
    try state.applyEvent(allocator, &event);
    try std.testing.expect(state.loading);
    try std.testing.expect(!state.idle_active);

    event.event_id = @intCast(mpv.MPV_EVENT_FILE_LOADED);
    try state.applyEvent(allocator, &event);
    try std.testing.expect(!state.loading);

    event.event_id = @intCast(mpv.MPV_EVENT_SEEK);
    try state.applyEvent(allocator, &event);
    try std.testing.expect(state.seeking);
    event.event_id = @intCast(mpv.MPV_EVENT_PLAYBACK_RESTART);
    try state.applyEvent(allocator, &event);
    try std.testing.expect(!state.seeking);

    var end = mpv.mpv_event_end_file{ .reason = @intCast(mpv.MPV_END_FILE_REASON_EOF), .@"error" = 0, .playlist_entry_id = 1, .playlist_insert_id = 0, .playlist_insert_num_entries = 0 };
    event = .{ .event_id = @intCast(mpv.MPV_EVENT_END_FILE), .@"error" = 0, .reply_userdata = 0, .data = &end };
    try state.applyEvent(allocator, &event);
    try std.testing.expect(state.eof_reached);
    try std.testing.expect(!state.loading);

    event = .{ .event_id = @intCast(mpv.MPV_EVENT_IDLE), .@"error" = 0, .reply_userdata = 0, .data = null };
    try state.applyEvent(allocator, &event);
    try std.testing.expect(state.idle_active);
}
