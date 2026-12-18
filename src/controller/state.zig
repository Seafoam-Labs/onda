// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const mpv = @import("mpv");
const events = @import("../player/events.zig");
const metadata = @import("metadata.zig");
const node = @import("../player/mpv_node.zig");
const player = @import("../player/player.zig");
const playlist = @import("playlist.zig");
const tracks = @import("tracks.zig");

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
    .{ .id = 17, .name = "video-params", .format = mpv.MPV_FORMAT_NODE },
    .{ .id = 18, .name = "cursor-autohide", .format = mpv.MPV_FORMAT_STRING },
    .{ .id = 19, .name = "cursor-autohide-fs-only", .format = mpv.MPV_FORMAT_FLAG },
    .{ .id = 20, .name = "playlist", .format = mpv.MPV_FORMAT_NODE },
    .{ .id = 21, .name = "playlist-pos", .format = mpv.MPV_FORMAT_INT64 },
    .{ .id = 22, .name = "playlist-count", .format = mpv.MPV_FORMAT_INT64 },
    .{ .id = 23, .name = "track-list", .format = mpv.MPV_FORMAT_NODE },
    .{ .id = 24, .name = "metadata", .format = mpv.MPV_FORMAT_NODE },
    .{ .id = 25, .name = "loop-file", .format = mpv.MPV_FORMAT_STRING },
    .{ .id = 26, .name = "loop-playlist", .format = mpv.MPV_FORMAT_STRING },
    .{ .id = 27, .name = "shuffle", .format = mpv.MPV_FORMAT_FLAG },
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
    video_display_width: ?i64 = null,
    video_display_height: ?i64 = null,
    loading: bool = false,
    seeking: bool = false,
    filename: ?[:0]u8 = null,
    path: ?[:0]u8 = null,
    media_title: ?[:0]u8 = null,
    cursor_autohide: ?[:0]u8 = null,
    cursor_autohide_fs_only: bool = false,
    loop_file: ?[:0]u8 = null,
    loop_playlist: ?[:0]u8 = null,
    shuffle: bool = false,
    playlist: playlist.Mirror = .{},
    tracks: tracks.TrackList = .{},
    metadata: metadata.Metadata = .{},

    pub fn deinit(self: *State, allocator: std.mem.Allocator) void {
        if (self.filename) |value| allocator.free(value);
        if (self.path) |value| allocator.free(value);
        if (self.media_title) |value| allocator.free(value);
        if (self.cursor_autohide) |value| allocator.free(value);
        if (self.loop_file) |value| allocator.free(value);
        if (self.loop_playlist) |value| allocator.free(value);
        self.playlist.deinit(allocator);
        self.tracks.deinit(allocator);
        self.metadata.deinit(allocator);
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
        if (player_ref.getPropertyFlag("cursor-autohide-fs-only") catch null) |value| self.cursor_autohide_fs_only = value;
        if (player_ref.getPropertyNode("video-params") catch null) |value| {
            var parsed = value;
            defer parsed.deinit(allocator);
            self.applyVideoParams(&parsed);
        }
        if (player_ref.getPropertyNode("playlist") catch null) |value| {
            var parsed = value;
            defer parsed.deinit(allocator);
            self.playlist.replaceFromNode(allocator, &parsed) catch {};
        }
        if (player_ref.getPropertyInt64("playlist-pos") catch null) |value| self.playlist.setPos(value);
        if (player_ref.getPropertyInt64("playlist-count") catch null) |value| self.playlist.setCount(value);
        if (player_ref.getPropertyNode("track-list") catch null) |value| {
            var parsed = value;
            defer parsed.deinit(allocator);
            self.tracks.replaceFromNode(allocator, &parsed) catch {};
        }
        if (player_ref.getPropertyNode("metadata") catch null) |value| {
            var parsed = value;
            defer parsed.deinit(allocator);
            self.metadata.replaceFromNode(allocator, &parsed) catch {};
        }
        seedString(allocator, &self.filename, player_ref, "filename");
        seedString(allocator, &self.path, player_ref, "path");
        seedString(allocator, &self.media_title, player_ref, "media-title");
        seedString(allocator, &self.cursor_autohide, player_ref, "cursor-autohide");
        seedString(allocator, &self.loop_file, player_ref, "loop-file");
        seedString(allocator, &self.loop_playlist, player_ref, "loop-playlist");
        if (player_ref.getPropertyFlag("shuffle") catch null) |value| self.shuffle = value;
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

    fn applyInt64(slot: *?i64, change: events.PropertyChange, expected: c_int) void {
        if (isNone(change)) {
            slot.* = null;
            return;
        }
        if (@as(c_int, @intCast(change.format)) != expected) return;
        if (change.int64()) |value| slot.* = value;
    }

    fn applyVideoParams(self: *State, value: *const node.Value) void {
        const width = mapInt(value.mapGet("dw")) orelse {
            self.video_display_width = null;
            self.video_display_height = null;
            return;
        };
        const height = mapInt(value.mapGet("dh")) orelse {
            self.video_display_width = null;
            self.video_display_height = null;
            return;
        };
        if (width > 0 and height > 0) {
            self.video_display_width = width;
            self.video_display_height = height;
        } else {
            self.video_display_width = null;
            self.video_display_height = null;
        }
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
        } else if (std.mem.eql(u8, change.name, "cursor-autohide")) {
            try applyString(allocator, &self.cursor_autohide, change, mpv.MPV_FORMAT_STRING);
        } else if (std.mem.eql(u8, change.name, "cursor-autohide-fs-only")) {
            applyFlag(&self.cursor_autohide_fs_only, change, mpv.MPV_FORMAT_FLAG);
        } else if (std.mem.eql(u8, change.name, "loop-file")) {
            try applyString(allocator, &self.loop_file, change, mpv.MPV_FORMAT_STRING);
        } else if (std.mem.eql(u8, change.name, "loop-playlist")) {
            try applyString(allocator, &self.loop_playlist, change, mpv.MPV_FORMAT_STRING);
        } else if (std.mem.eql(u8, change.name, "shuffle")) {
            applyFlag(&self.shuffle, change, mpv.MPV_FORMAT_FLAG);
        } else if (std.mem.eql(u8, change.name, "video-params")) {
            if (isNone(change)) {
                self.video_display_width = null;
                self.video_display_height = null;
                return;
            }
            if (@as(c_int, @intCast(change.format)) != mpv.MPV_FORMAT_NODE) return;
            const raw = change.node() orelse {
                self.video_display_width = null;
                self.video_display_height = null;
                return;
            };
            var value = node.parse(allocator, raw) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                else => {
                    self.video_display_width = null;
                    self.video_display_height = null;
                    return;
                },
            };
            defer value.deinit(allocator);
            self.applyVideoParams(&value);
        } else if (std.mem.eql(u8, change.name, "filename")) {
            try applyString(allocator, &self.filename, change, mpv.MPV_FORMAT_STRING);
        } else if (std.mem.eql(u8, change.name, "path")) {
            try applyString(allocator, &self.path, change, mpv.MPV_FORMAT_STRING);
        } else if (std.mem.eql(u8, change.name, "media-title")) {
            try applyString(allocator, &self.media_title, change, mpv.MPV_FORMAT_STRING);
        } else if (std.mem.eql(u8, change.name, "playlist")) {
            if (isNone(change)) {
                self.playlist.clearEntries(allocator);
                return;
            }
            if (@as(c_int, @intCast(change.format)) != mpv.MPV_FORMAT_NODE) return;
            const raw = change.node() orelse {
                self.playlist.clearEntries(allocator);
                return;
            };
            var value = node.parse(allocator, raw) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                else => {
                    self.playlist.clearEntries(allocator);
                    return;
                },
            };
            defer value.deinit(allocator);
            try self.playlist.replaceFromNode(allocator, &value);
        } else if (std.mem.eql(u8, change.name, "playlist-pos")) {
            applyInt64(&self.playlist.pos, change, mpv.MPV_FORMAT_INT64);
        } else if (std.mem.eql(u8, change.name, "playlist-count")) {
            applyInt64(&self.playlist.count, change, mpv.MPV_FORMAT_INT64);
        } else if (std.mem.eql(u8, change.name, "track-list")) {
            if (isNone(change)) {
                self.tracks.clear(allocator);
                return;
            }
            if (@as(c_int, @intCast(change.format)) != mpv.MPV_FORMAT_NODE) return;
            const raw = change.node() orelse {
                self.tracks.clear(allocator);
                return;
            };
            var value = node.parse(allocator, raw) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                else => {
                    self.tracks.clear(allocator);
                    return;
                },
            };
            defer value.deinit(allocator);
            try self.tracks.replaceFromNode(allocator, &value);
        } else if (std.mem.eql(u8, change.name, "metadata")) {
            if (isNone(change)) {
                self.metadata.clear(allocator);
                return;
            }
            if (@as(c_int, @intCast(change.format)) != mpv.MPV_FORMAT_NODE) return;
            const raw = change.node() orelse {
                self.metadata.clear(allocator);
                return;
            };
            var value = node.parse(allocator, raw) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                else => {
                    self.metadata.clear(allocator);
                    return;
                },
            };
            defer value.deinit(allocator);
            try self.metadata.replaceFromNode(allocator, &value);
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

fn mapInt(value: ?*const node.Value) ?i64 {
    const item = value orelse return null;
    return switch (item.*) {
        .int64 => |number| number,
        else => null,
    };
}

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

test "property observer descriptors cover cached properties" {
    try std.testing.expectEqual(@as(usize, 27), property_specs.len);
    try std.testing.expectEqualStrings("time-pos", property_specs[1].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_DOUBLE, property_specs[1].format);
    try std.testing.expectEqualStrings("media-title", property_specs[12].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_STRING, property_specs[12].format);
    try std.testing.expectEqualStrings("window-scale", property_specs[13].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_DOUBLE, property_specs[13].format);
    try std.testing.expectEqualStrings("video-params", property_specs[16].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_NODE, property_specs[16].format);
    try std.testing.expectEqualStrings("cursor-autohide", property_specs[17].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_STRING, property_specs[17].format);
    try std.testing.expectEqualStrings("cursor-autohide-fs-only", property_specs[18].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_FLAG, property_specs[18].format);
    try std.testing.expectEqualStrings("playlist", property_specs[19].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_NODE, property_specs[19].format);
    try std.testing.expectEqualStrings("playlist-pos", property_specs[20].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_INT64, property_specs[20].format);
    try std.testing.expectEqualStrings("playlist-count", property_specs[21].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_INT64, property_specs[21].format);
    try std.testing.expectEqualStrings("track-list", property_specs[22].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_NODE, property_specs[22].format);
    try std.testing.expectEqualStrings("metadata", property_specs[23].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_NODE, property_specs[23].format);
    try std.testing.expectEqualStrings("loop-file", property_specs[24].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_STRING, property_specs[24].format);
    try std.testing.expectEqualStrings("loop-playlist", property_specs[25].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_STRING, property_specs[25].format);
    try std.testing.expectEqualStrings("shuffle", property_specs[26].name);
    try std.testing.expectEqual(mpv.MPV_FORMAT_FLAG, property_specs[26].format);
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

    var cursor_buf = [_:0]u8{ '1', '0', '0', '0' };
    string_ptr = &cursor_buf;
    try state.applyProperty(allocator, testChange("cursor-autohide", mpv.MPV_FORMAT_STRING, @ptrCast(&string_ptr)));
    try std.testing.expectEqualStrings("1000", state.cursor_autohide.?);
    try state.applyProperty(allocator, testChange("cursor-autohide", mpv.MPV_FORMAT_NONE, null));
    try std.testing.expect(state.cursor_autohide == null);
    var fs_only: c_int = 1;
    try state.applyProperty(allocator, testChange("cursor-autohide-fs-only", mpv.MPV_FORMAT_FLAG, &fs_only));
    try std.testing.expect(state.cursor_autohide_fs_only);

    var key_dw: [2:0]u8 = "dw".*;
    var key_dh: [2:0]u8 = "dh".*;
    var keys = [_][*c]u8{ &key_dw, &key_dh };
    var values = [_]mpv.mpv_node{
        .{ .u = .{ .int64 = 1280 }, .format = @intCast(mpv.MPV_FORMAT_INT64) },
        .{ .u = .{ .int64 = 720 }, .format = @intCast(mpv.MPV_FORMAT_INT64) },
    };
    var list = mpv.mpv_node_list{ .num = 2, .values = &values, .keys = &keys };
    var params = mpv.mpv_node{ .u = .{ .list = &list }, .format = @intCast(mpv.MPV_FORMAT_NODE_MAP) };
    try state.applyProperty(allocator, testChange("video-params", mpv.MPV_FORMAT_NODE, &params));
    try std.testing.expectEqual(@as(?i64, 1280), state.video_display_width);
    try std.testing.expectEqual(@as(?i64, 720), state.video_display_height);
    try state.applyProperty(allocator, testChange("video-params", mpv.MPV_FORMAT_NONE, null));
    try std.testing.expect(state.video_display_width == null and state.video_display_height == null);
}

test "playlist property reducers mirror entries, position and count" {
    const allocator = std.testing.allocator;
    var state: State = .{};
    defer state.deinit(allocator);

    var file1 = [_:0]u8{ 'o', 'n', 'e', '.', 'm', 'k', 'v' };
    var title1 = [_:0]u8{ 'F', 'i', 'r', 's', 't' };
    var key_filename: [8:0]u8 = "filename".*;
    var key_title: [5:0]u8 = "title".*;
    var key_id: [2:0]u8 = "id".*;
    var key_current: [7:0]u8 = "current".*;
    var key_playing: [7:0]u8 = "playing".*;
    var values1 = [_]mpv.mpv_node{
        .{ .u = .{ .string = &file1 }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
        .{ .u = .{ .string = &title1 }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
        .{ .u = .{ .int64 = 7 }, .format = @intCast(mpv.MPV_FORMAT_INT64) },
        .{ .u = .{ .flag = 1 }, .format = @intCast(mpv.MPV_FORMAT_FLAG) },
        .{ .u = .{ .flag = 1 }, .format = @intCast(mpv.MPV_FORMAT_FLAG) },
    };
    var keys1 = [_][*c]u8{ &key_filename, &key_title, &key_id, &key_current, &key_playing };
    var map1 = mpv.mpv_node_list{ .num = 5, .values = &values1, .keys = &keys1 };

    var file2 = [_:0]u8{ 't', 'w', 'o', '.', 'm', 'p', '4' };
    var values2 = [_]mpv.mpv_node{
        .{ .u = .{ .string = &file2 }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
    };
    var keys2 = [_][*c]u8{&key_filename};
    var map2 = mpv.mpv_node_list{ .num = 1, .values = &values2, .keys = &keys2 };

    var root_values = [_]mpv.mpv_node{
        .{ .u = .{ .list = &map1 }, .format = @intCast(mpv.MPV_FORMAT_NODE_MAP) },
        .{ .u = .{ .list = &map2 }, .format = @intCast(mpv.MPV_FORMAT_NODE_MAP) },
    };
    var root_list = mpv.mpv_node_list{ .num = 2, .values = &root_values, .keys = null };
    var playlist_node = mpv.mpv_node{ .u = .{ .list = &root_list }, .format = @intCast(mpv.MPV_FORMAT_NODE_ARRAY) };

    try state.applyProperty(allocator, testChange("playlist", mpv.MPV_FORMAT_NODE, &playlist_node));
    try std.testing.expectEqual(@as(usize, 2), state.playlist.entries.items.len);
    const first = state.playlist.entries.items[0];
    try std.testing.expectEqualStrings("one.mkv", first.filename);
    try std.testing.expectEqualStrings("First", first.title.?);
    try std.testing.expectEqualStrings("First", first.displayLabel());
    try std.testing.expectEqual(@as(?i64, 7), first.id);
    try std.testing.expect(first.current);
    try std.testing.expect(first.playing);
    const second = state.playlist.entries.items[1];
    try std.testing.expectEqualStrings("two.mp4", second.filename);
    try std.testing.expect(second.title == null);
    try std.testing.expectEqualStrings("two.mp4", second.displayLabel());

    var pos: i64 = 1;
    try state.applyProperty(allocator, testChange("playlist-pos", mpv.MPV_FORMAT_INT64, &pos));
    var count: i64 = 2;
    try state.applyProperty(allocator, testChange("playlist-count", mpv.MPV_FORMAT_INT64, &count));
    try std.testing.expectEqual(@as(?i64, 1), state.playlist.pos);
    try std.testing.expectEqual(@as(?i64, 2), state.playlist.count);
    try std.testing.expectEqual(@as(?usize, 1), state.playlist.activeIndex());

    try state.applyProperty(allocator, testChange("playlist-pos", mpv.MPV_FORMAT_NONE, null));
    try std.testing.expect(state.playlist.pos == null);
    try std.testing.expect(state.playlist.activeIndex() == null);

    try state.applyProperty(allocator, testChange("playlist", mpv.MPV_FORMAT_NONE, null));
    try std.testing.expectEqual(@as(usize, 0), state.playlist.entries.items.len);
}

test "track-list property reducers mirror audio and subtitle tracks" {
    const allocator = std.testing.allocator;
    var state: State = .{};
    defer state.deinit(allocator);

    var key_id: [2:0]u8 = "id".*;
    var key_type: [4:0]u8 = "type".*;
    var key_title: [5:0]u8 = "title".*;
    var key_lang: [4:0]u8 = "lang".*;
    var key_codec: [5:0]u8 = "codec".*;
    var key_selected: [8:0]u8 = "selected".*;
    var key_default: [7:0]u8 = "default".*;
    var key_external: [8:0]u8 = "external".*;
    var key_forced: [6:0]u8 = "forced".*;

    var video_type = [_:0]u8{ 'v', 'i', 'd', 'e', 'o' };
    var audio_type = [_:0]u8{ 'a', 'u', 'd', 'i', 'o' };
    var sub_type = [_:0]u8{ 's', 'u', 'b' };
    var audio_title = [_:0]u8{ 'S', 't', 'e', 'r', 'e', 'o' };
    var audio_lang = [_:0]u8{ 'e', 'n', 'g' };
    var audio_codec = [_:0]u8{ 'a', 'a', 'c' };
    var sub_title = [_:0]u8{ 'E', 'n', 'g', 'l', 'i', 's', 'h' };
    var sub_codec = [_:0]u8{ 's', 'u', 'b', 'r', 'i', 'p' };

    var video_values = [_]mpv.mpv_node{
        .{ .u = .{ .int64 = 1 }, .format = @intCast(mpv.MPV_FORMAT_INT64) },
        .{ .u = .{ .string = &video_type }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
    };
    var video_keys = [_][*c]u8{ &key_id, &key_type };
    var video_map = mpv.mpv_node_list{ .num = 2, .values = &video_values, .keys = &video_keys };

    var audio_values = [_]mpv.mpv_node{
        .{ .u = .{ .int64 = 2 }, .format = @intCast(mpv.MPV_FORMAT_INT64) },
        .{ .u = .{ .string = &audio_type }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
        .{ .u = .{ .string = &audio_title }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
        .{ .u = .{ .string = &audio_lang }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
        .{ .u = .{ .string = &audio_codec }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
        .{ .u = .{ .flag = 1 }, .format = @intCast(mpv.MPV_FORMAT_FLAG) },
        .{ .u = .{ .flag = 1 }, .format = @intCast(mpv.MPV_FORMAT_FLAG) },
    };
    var audio_keys = [_][*c]u8{ &key_id, &key_type, &key_title, &key_lang, &key_codec, &key_selected, &key_default };
    var audio_map = mpv.mpv_node_list{ .num = 7, .values = &audio_values, .keys = &audio_keys };

    var sub_values = [_]mpv.mpv_node{
        .{ .u = .{ .int64 = 1 }, .format = @intCast(mpv.MPV_FORMAT_INT64) },
        .{ .u = .{ .string = &sub_type }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
        .{ .u = .{ .string = &sub_title }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
        .{ .u = .{ .string = &sub_codec }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
        .{ .u = .{ .flag = 1 }, .format = @intCast(mpv.MPV_FORMAT_FLAG) },
        .{ .u = .{ .flag = 1 }, .format = @intCast(mpv.MPV_FORMAT_FLAG) },
        .{ .u = .{ .flag = 0 }, .format = @intCast(mpv.MPV_FORMAT_FLAG) },
    };
    var sub_keys = [_][*c]u8{ &key_id, &key_type, &key_title, &key_codec, &key_selected, &key_external, &key_forced };
    var sub_map = mpv.mpv_node_list{ .num = 7, .values = &sub_values, .keys = &sub_keys };

    var root_values = [_]mpv.mpv_node{
        .{ .u = .{ .list = &video_map }, .format = @intCast(mpv.MPV_FORMAT_NODE_MAP) },
        .{ .u = .{ .list = &audio_map }, .format = @intCast(mpv.MPV_FORMAT_NODE_MAP) },
        .{ .u = .{ .list = &sub_map }, .format = @intCast(mpv.MPV_FORMAT_NODE_MAP) },
    };
    var root_list = mpv.mpv_node_list{ .num = 3, .values = &root_values, .keys = null };
    var track_list_node = mpv.mpv_node{ .u = .{ .list = &root_list }, .format = @intCast(mpv.MPV_FORMAT_NODE_ARRAY) };

    try state.applyProperty(allocator, testChange("track-list", mpv.MPV_FORMAT_NODE, &track_list_node));
    try std.testing.expectEqual(@as(usize, 1), state.tracks.audio.items.len);
    try std.testing.expectEqual(@as(usize, 1), state.tracks.subtitles.items.len);
    const audio = state.tracks.audio.items[0];
    try std.testing.expectEqual(@as(i64, 2), audio.id);
    try std.testing.expectEqualStrings("Stereo", audio.title.?);
    try std.testing.expectEqualStrings("eng", audio.lang.?);
    try std.testing.expectEqualStrings("aac", audio.codec.?);
    try std.testing.expect(audio.selected);
    try std.testing.expect(audio.default);
    try std.testing.expectEqualStrings("Stereo", audio.displayLabel().?);
    const sub = state.tracks.subtitles.items[0];
    try std.testing.expectEqual(@as(i64, 1), sub.id);
    try std.testing.expectEqualStrings("English", sub.title.?);
    try std.testing.expect(sub.codec != null);
    try std.testing.expect(sub.selected);
    try std.testing.expect(sub.external);
    try std.testing.expect(!sub.forced);
    try std.testing.expectEqual(@as(?i64, 2), state.tracks.selectedId(.audio));
    try std.testing.expectEqual(@as(?i64, 1), state.tracks.selectedId(.sub));

    try state.applyProperty(allocator, testChange("track-list", mpv.MPV_FORMAT_NONE, null));
    try std.testing.expectEqual(@as(usize, 0), state.tracks.audio.items.len);
    try std.testing.expectEqual(@as(usize, 0), state.tracks.subtitles.items.len);
}

test "metadata, loop and shuffle reducers update cache" {
    const allocator = std.testing.allocator;
    var state: State = .{};
    defer state.deinit(allocator);

    var title_buf = [_:0]u8{ 'T', 'i', 't', 'l', 'e' };
    var artist_buf = [_:0]u8{ 'A', 'r', 't', 'i', 's', 't' };
    var key_title: [5:0]u8 = "title".*;
    var key_artist: [6:0]u8 = "artist".*;
    var values = [_]mpv.mpv_node{
        .{ .u = .{ .string = &title_buf }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
        .{ .u = .{ .string = &artist_buf }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
    };
    var keys = [_][*c]u8{ &key_title, &key_artist };
    var map = mpv.mpv_node_list{ .num = 2, .values = &values, .keys = &keys };
    var metadata_node = mpv.mpv_node{ .u = .{ .list = &map }, .format = @intCast(mpv.MPV_FORMAT_NODE_MAP) };
    try state.applyProperty(allocator, testChange("metadata", mpv.MPV_FORMAT_NODE, &metadata_node));
    try std.testing.expectEqualStrings("Title", state.metadata.title.?);
    try std.testing.expectEqualStrings("Artist", state.metadata.artist.?);
    title_buf[0] = 'X';
    try std.testing.expectEqualStrings("Title", state.metadata.title.?);

    try state.applyProperty(allocator, testChange("metadata", mpv.MPV_FORMAT_NONE, null));
    try std.testing.expect(state.metadata.title == null and state.metadata.artist == null);

    var loop_buf = [_:0]u8{ 'i', 'n', 'f' };
    var string_ptr: [*c]const u8 = &loop_buf;
    try state.applyProperty(allocator, testChange("loop-file", mpv.MPV_FORMAT_STRING, @ptrCast(&string_ptr)));
    try std.testing.expectEqualStrings("inf", state.loop_file.?);
    try state.applyProperty(allocator, testChange("loop-playlist", mpv.MPV_FORMAT_STRING, @ptrCast(&string_ptr)));
    try std.testing.expectEqualStrings("inf", state.loop_playlist.?);
    try state.applyProperty(allocator, testChange("loop-file", mpv.MPV_FORMAT_NONE, null));
    try std.testing.expect(state.loop_file == null);

    var shuffle: c_int = 1;
    try state.applyProperty(allocator, testChange("shuffle", mpv.MPV_FORMAT_FLAG, &shuffle));
    try std.testing.expect(state.shuffle);
    try state.applyProperty(allocator, testChange("shuffle", mpv.MPV_FORMAT_NONE, null));
    try std.testing.expect(!state.shuffle);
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
