// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const mpv = @import("mpv");

fn cString(raw: [*c]const u8) ?[]const u8 {
    if (@intFromPtr(raw) == 0) return null;
    return std.mem.span(@as([*:0]const u8, @ptrCast(raw)));
}

pub fn eventName(event_id: c_int) ?[]const u8 {
    if (event_id < 0) return null;
    const raw = mpv.mpv_event_name(@intCast(event_id));
    if (@intFromPtr(raw) == 0) return null;
    return std.mem.span(@as([*:0]const u8, @ptrCast(raw)));
}

pub const PropertyChange = struct {
    name: []const u8,
    format: mpv.mpv_format,
    data: ?*const anyopaque,

    pub fn flag(self: PropertyChange) ?bool {
        if (@as(c_int, @intCast(self.format)) != mpv.MPV_FORMAT_FLAG) return null;
        const raw = self.data orelse return null;
        const value: *const c_int = @ptrCast(@alignCast(raw));
        return value.* != 0;
    }

    pub fn int64(self: PropertyChange) ?i64 {
        if (@as(c_int, @intCast(self.format)) != mpv.MPV_FORMAT_INT64) return null;
        const raw = self.data orelse return null;
        const value: *const i64 = @ptrCast(@alignCast(raw));
        return value.*;
    }

    pub fn double(self: PropertyChange) ?f64 {
        if (@as(c_int, @intCast(self.format)) != mpv.MPV_FORMAT_DOUBLE) return null;
        const raw = self.data orelse return null;
        const value: *const f64 = @ptrCast(@alignCast(raw));
        return value.*;
    }

    pub fn string(self: PropertyChange) ?[]const u8 {
        if (@as(c_int, @intCast(self.format)) != mpv.MPV_FORMAT_STRING) return null;
        const raw = self.data orelse return null;
        const value: *const [*c]const u8 = @ptrCast(@alignCast(raw));
        return cString(value.*);
    }

    pub fn node(self: PropertyChange) ?*const mpv.mpv_node {
        if (@as(c_int, @intCast(self.format)) != mpv.MPV_FORMAT_NODE) return null;
        const raw = self.data orelse return null;
        return @ptrCast(@alignCast(raw));
    }
};

pub fn propertyChange(event: *const mpv.mpv_event) ?PropertyChange {
    if (@as(c_int, @intCast(event.event_id)) != mpv.MPV_EVENT_PROPERTY_CHANGE) return null;
    const raw = event.data orelse return null;
    const prop: *const mpv.mpv_event_property = @ptrCast(@alignCast(raw));
    const name = cString(prop.name) orelse return null;
    return .{ .name = name, .format = prop.format, .data = prop.data };
}

pub const LogMessage = struct {
    prefix: []const u8,
    level: []const u8,
    text: []const u8,
    log_level: mpv.mpv_log_level,
};

pub fn logMessage(event: *const mpv.mpv_event) ?LogMessage {
    if (@as(c_int, @intCast(event.event_id)) != mpv.MPV_EVENT_LOG_MESSAGE) return null;
    const raw = event.data orelse return null;
    const msg: *const mpv.mpv_event_log_message = @ptrCast(@alignCast(raw));
    return .{
        .prefix = cString(msg.prefix) orelse "",
        .level = cString(msg.level) orelse "",
        .text = cString(msg.text) orelse "",
        .log_level = msg.log_level,
    };
}

pub const StartFile = struct {
    playlist_entry_id: i64,
};

pub fn startFile(event: *const mpv.mpv_event) ?StartFile {
    if (@as(c_int, @intCast(event.event_id)) != mpv.MPV_EVENT_START_FILE) return null;
    const raw = event.data orelse return null;
    const info: *const mpv.mpv_event_start_file = @ptrCast(@alignCast(raw));
    return .{ .playlist_entry_id = info.playlist_entry_id };
}

pub const EndFile = struct {
    reason: mpv.mpv_end_file_reason,
    error_code: c_int,
    playlist_entry_id: i64,
    playlist_insert_id: i64,
    playlist_insert_num_entries: c_int,
};

pub fn endFile(event: *const mpv.mpv_event) ?EndFile {
    if (@as(c_int, @intCast(event.event_id)) != mpv.MPV_EVENT_END_FILE) return null;
    const raw = event.data orelse return null;
    const info: *const mpv.mpv_event_end_file = @ptrCast(@alignCast(raw));
    return .{
        .reason = info.reason,
        .error_code = info.@"error",
        .playlist_entry_id = info.playlist_entry_id,
        .playlist_insert_id = info.playlist_insert_id,
        .playlist_insert_num_entries = info.playlist_insert_num_entries,
    };
}

pub const ClientMessage = struct {
    num_args: c_int,
    args: [*c][*c]const u8,

    pub fn count(self: ClientMessage) usize {
        if (self.num_args <= 0) return 0;
        return @intCast(self.num_args);
    }

    pub fn arg(self: ClientMessage, index: usize) ?[]const u8 {
        if (index >= self.count() or @intFromPtr(self.args) == 0) return null;
        return cString(self.args[index]);
    }
};

pub fn clientMessage(event: *const mpv.mpv_event) ?ClientMessage {
    if (@as(c_int, @intCast(event.event_id)) != mpv.MPV_EVENT_CLIENT_MESSAGE) return null;
    const raw = event.data orelse return null;
    const msg: *const mpv.mpv_event_client_message = @ptrCast(@alignCast(raw));
    return .{ .num_args = msg.num_args, .args = msg.args };
}

pub const CommandReply = struct {
    result: *const mpv.mpv_node,
};

pub fn commandReply(event: *const mpv.mpv_event) ?CommandReply {
    if (@as(c_int, @intCast(event.event_id)) != mpv.MPV_EVENT_COMMAND_REPLY) return null;
    const raw = event.data orelse return null;
    const reply: *const mpv.mpv_event_command = @ptrCast(@alignCast(raw));
    return .{ .result = &reply.result };
}

test "decodes property changes by format" {
    var flag: c_int = 1;
    var prop = mpv.mpv_event_property{ .name = "pause", .format = @intCast(mpv.MPV_FORMAT_FLAG), .data = &flag };
    var event = mpv.mpv_event{ .event_id = @intCast(mpv.MPV_EVENT_PROPERTY_CHANGE), .@"error" = 0, .reply_userdata = 7, .data = &prop };
    const change = propertyChange(&event).?;
    try std.testing.expectEqualStrings("pause", change.name);
    try std.testing.expect(change.flag().?);
    try std.testing.expect(change.double() == null);
    try std.testing.expect(change.string() == null);
    try std.testing.expect(change.node() == null);

    var text: [*c]const u8 = "clip.mkv";
    prop = .{ .name = "filename", .format = @intCast(mpv.MPV_FORMAT_STRING), .data = @ptrCast(&text) };
    event = .{ .event_id = @intCast(mpv.MPV_EVENT_PROPERTY_CHANGE), .@"error" = 0, .reply_userdata = 7, .data = &prop };
    try std.testing.expectEqualStrings("clip.mkv", propertyChange(&event).?.string().?);

    var number: i64 = -9;
    prop = .{ .name = "playlist-pos", .format = @intCast(mpv.MPV_FORMAT_INT64), .data = &number };
    event = .{ .event_id = @intCast(mpv.MPV_EVENT_PROPERTY_CHANGE), .@"error" = 0, .reply_userdata = 7, .data = &prop };
    try std.testing.expectEqual(@as(i64, -9), propertyChange(&event).?.int64().?);

    var duration: f64 = 12.5;
    prop = .{ .name = "duration", .format = @intCast(mpv.MPV_FORMAT_DOUBLE), .data = &duration };
    event = .{ .event_id = @intCast(mpv.MPV_EVENT_PROPERTY_CHANGE), .@"error" = 0, .reply_userdata = 7, .data = &prop };
    try std.testing.expectEqual(@as(f64, 12.5), propertyChange(&event).?.double().?);

    var node = mpv.mpv_node{ .u = .{ .flag = 1 }, .format = @intCast(mpv.MPV_FORMAT_FLAG) };
    prop = .{ .name = "video-params", .format = @intCast(mpv.MPV_FORMAT_NODE), .data = &node };
    event = .{ .event_id = @intCast(mpv.MPV_EVENT_PROPERTY_CHANGE), .@"error" = 0, .reply_userdata = 7, .data = &prop };
    try std.testing.expect(propertyChange(&event).?.node().? == &node);

    prop = .{ .name = "time-pos", .format = @intCast(mpv.MPV_FORMAT_NONE), .data = null };
    event = .{ .event_id = @intCast(mpv.MPV_EVENT_PROPERTY_CHANGE), .@"error" = 0, .reply_userdata = 7, .data = &prop };
    const unavailable = propertyChange(&event).?;
    try std.testing.expect(unavailable.flag() == null and unavailable.double() == null and unavailable.string() == null and unavailable.node() == null);
}

test "decodes log, file, client message and command reply events" {
    var log = mpv.mpv_event_log_message{ .prefix = "cplayer", .level = "warn", .text = "message\n", .log_level = @intCast(mpv.MPV_LOG_LEVEL_WARN) };
    var event = mpv.mpv_event{ .event_id = @intCast(mpv.MPV_EVENT_LOG_MESSAGE), .@"error" = 0, .reply_userdata = 0, .data = &log };
    const decoded_log = logMessage(&event).?;
    try std.testing.expectEqualStrings("cplayer", decoded_log.prefix);
    try std.testing.expectEqualStrings("warn", decoded_log.level);
    try std.testing.expectEqualStrings("message\n", decoded_log.text);

    var start = mpv.mpv_event_start_file{ .playlist_entry_id = 4 };
    event = .{ .event_id = @intCast(mpv.MPV_EVENT_START_FILE), .@"error" = 0, .reply_userdata = 0, .data = &start };
    try std.testing.expectEqual(@as(i64, 4), startFile(&event).?.playlist_entry_id);

    var end = mpv.mpv_event_end_file{ .reason = @intCast(mpv.MPV_END_FILE_REASON_ERROR), .@"error" = mpv.MPV_ERROR_LOADING_FAILED, .playlist_entry_id = 4, .playlist_insert_id = 0, .playlist_insert_num_entries = 0 };
    event = .{ .event_id = @intCast(mpv.MPV_EVENT_END_FILE), .@"error" = 0, .reply_userdata = 0, .data = &end };
    const decoded_end = endFile(&event).?;
    try std.testing.expectEqual(@as(c_uint, @intCast(mpv.MPV_END_FILE_REASON_ERROR)), @as(c_uint, decoded_end.reason));
    try std.testing.expectEqual(mpv.MPV_ERROR_LOADING_FAILED, decoded_end.error_code);

    var args = [_][*c]const u8{ "console", "open" };
    var client = mpv.mpv_event_client_message{ .num_args = 2, .args = &args };
    event = .{ .event_id = @intCast(mpv.MPV_EVENT_CLIENT_MESSAGE), .@"error" = 0, .reply_userdata = 0, .data = &client };
    const decoded_client = clientMessage(&event).?;
    try std.testing.expectEqual(@as(usize, 2), decoded_client.count());
    try std.testing.expectEqualStrings("console", decoded_client.arg(0).?);
    try std.testing.expectEqualStrings("open", decoded_client.arg(1).?);
    try std.testing.expect(decoded_client.arg(2) == null);

    const result = mpv.mpv_node{ .u = .{ .flag = 0 }, .format = @intCast(mpv.MPV_FORMAT_NONE) };
    var reply = mpv.mpv_event_command{ .result = result };
    event = .{ .event_id = @intCast(mpv.MPV_EVENT_COMMAND_REPLY), .@"error" = 0, .reply_userdata = 9, .data = &reply };
    try std.testing.expect(commandReply(&event).?.result == &reply.result);

    try std.testing.expect(eventName(mpv.MPV_EVENT_SHUTDOWN) != null);
    try std.testing.expect(eventName(-5) == null);
}
