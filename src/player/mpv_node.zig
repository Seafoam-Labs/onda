// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const mpv = @import("mpv");

pub const max_depth: usize = 64;
pub const max_items: usize = 65536;
pub const max_bytes: usize = 64 * 1024 * 1024;

pub const NodeError = error{
    OutOfMemory,
    InvalidNode,
    UnsupportedFormat,
    DepthLimit,
    TooManyItems,
};

pub const Entry = struct {
    key: []u8,
    value: Value,
};

pub const Value = union(enum) {
    none,
    string: []u8,
    flag: bool,
    int64: i64,
    double: f64,
    array: []Value,
    map: []Entry,
    bytes: []u8,

    pub fn deinit(self: *Value, allocator: std.mem.Allocator) void {
        switch (self.*) {
            .none, .flag, .int64, .double => {},
            .string => |text| allocator.free(text),
            .bytes => |data| allocator.free(data),
            .array => |items| {
                for (items) |*item| item.deinit(allocator);
                allocator.free(items);
            },
            .map => |entries| {
                for (entries) |*entry| {
                    allocator.free(entry.key);
                    entry.value.deinit(allocator);
                }
                allocator.free(entries);
            },
        }
        self.* = .none;
    }

    pub fn mapGet(self: *const Value, key: []const u8) ?*const Value {
        switch (self.*) {
            .map => |entries| {
                for (entries) |*entry| {
                    if (std.mem.eql(u8, entry.key, key)) return &entry.value;
                }
                return null;
            },
            else => return null,
        }
    }
};

fn cString(raw: [*c]const u8) ?[]const u8 {
    if (@intFromPtr(raw) == 0) return null;
    return std.mem.span(@as([*:0]const u8, @ptrCast(raw)));
}

pub fn parse(allocator: std.mem.Allocator, node: *const mpv.mpv_node) NodeError!Value {
    return parseDepth(allocator, node, 0);
}

pub fn parseAndFree(allocator: std.mem.Allocator, node: *mpv.mpv_node) NodeError!Value {
    defer mpv.mpv_free_node_contents(node);
    return parse(allocator, node);
}

fn parseDepth(allocator: std.mem.Allocator, node: *const mpv.mpv_node, depth: usize) NodeError!Value {
    if (depth >= max_depth) return error.DepthLimit;
    const format: c_int = @intCast(node.format);
    switch (format) {
        mpv.MPV_FORMAT_NONE => return .none,
        mpv.MPV_FORMAT_STRING => {
            const text = cString(node.u.string) orelse return error.InvalidNode;
            return .{ .string = try allocator.dupe(u8, text) };
        },
        mpv.MPV_FORMAT_FLAG => return .{ .flag = node.u.flag != 0 },
        mpv.MPV_FORMAT_INT64 => return .{ .int64 = node.u.int64 },
        mpv.MPV_FORMAT_DOUBLE => return .{ .double = node.u.double_ },
        mpv.MPV_FORMAT_NODE_ARRAY, mpv.MPV_FORMAT_NODE_MAP => {
            if (@intFromPtr(node.u.list) == 0) return error.InvalidNode;
            const list = node.u.list[0];
            if (list.num < 0) return error.InvalidNode;
            const count: usize = @intCast(list.num);
            if (count > max_items) return error.TooManyItems;
            if (count == 0) {
                if (format == mpv.MPV_FORMAT_NODE_ARRAY) return .{ .array = try allocator.alloc(Value, 0) };
                return .{ .map = try allocator.alloc(Entry, 0) };
            }
            if (@intFromPtr(list.values) == 0) return error.InvalidNode;
            const values: [*]const mpv.mpv_node = @ptrCast(list.values);

            if (format == mpv.MPV_FORMAT_NODE_ARRAY) {
                const items = try allocator.alloc(Value, count);
                errdefer allocator.free(items);
                var parsed: usize = 0;
                errdefer for (items[0..parsed]) |*item| item.deinit(allocator);
                for (0..count) |i| {
                    items[i] = try parseDepth(allocator, &values[i], depth + 1);
                    parsed += 1;
                }
                return .{ .array = items };
            }

            if (@intFromPtr(list.keys) == 0) return error.InvalidNode;
            const entries = try allocator.alloc(Entry, count);
            errdefer allocator.free(entries);
            var parsed: usize = 0;
            errdefer {
                for (entries[0..parsed]) |*entry| {
                    allocator.free(entry.key);
                    entry.value.deinit(allocator);
                }
            }
            for (0..count) |i| {
                if (@intFromPtr(list.keys[i]) == 0) return error.InvalidNode;
                const key_text = cString(list.keys[i]) orelse return error.InvalidNode;
                const key = try allocator.dupe(u8, key_text);
                const value = parseDepth(allocator, &values[i], depth + 1) catch |err| {
                    allocator.free(key);
                    return err;
                };
                entries[i] = .{ .key = key, .value = value };
                parsed += 1;
            }
            return .{ .map = entries };
        },
        mpv.MPV_FORMAT_BYTE_ARRAY => {
            if (@intFromPtr(node.u.ba) == 0) return error.InvalidNode;
            const raw = node.u.ba[0];
            if (raw.size > max_bytes) return error.TooManyItems;
            if (raw.size == 0) return .{ .bytes = try allocator.alloc(u8, 0) };
            if (raw.data == null) return error.InvalidNode;
            const data: [*]const u8 = @ptrCast(raw.data.?);
            return .{ .bytes = try allocator.dupe(u8, data[0..raw.size]) };
        },
        else => return error.UnsupportedFormat,
    }
}

test "parses nested arrays, maps and copies strings" {
    const allocator = std.testing.allocator;
    var text_buf = [_:0]u8{ 'h', 'e', 'l', 'l', 'o' };
    var nested = [_]mpv.mpv_node{
        .{ .u = .{ .double_ = 1.25 }, .format = @intCast(mpv.MPV_FORMAT_DOUBLE) },
        .{ .u = .{ .flag = 1 }, .format = @intCast(mpv.MPV_FORMAT_FLAG) },
    };
    var nested_list = mpv.mpv_node_list{ .num = 2, .values = &nested, .keys = null };
    var values = [_]mpv.mpv_node{
        .{ .u = .{ .string = &text_buf }, .format = @intCast(mpv.MPV_FORMAT_STRING) },
        .{ .u = .{ .list = &nested_list }, .format = @intCast(mpv.MPV_FORMAT_NODE_ARRAY) },
        .{ .u = .{ .int64 = -42 }, .format = @intCast(mpv.MPV_FORMAT_INT64) },
    };
    var key1: [4:0]u8 = "name".*;
    var key2: [5:0]u8 = "items".*;
    var key3: [5:0]u8 = "count".*;
    var keys = [_][*c]u8{ &key1, &key2, &key3 };
    var root_list = mpv.mpv_node_list{ .num = 3, .values = &values, .keys = &keys };
    const root = mpv.mpv_node{ .u = .{ .list = &root_list }, .format = @intCast(mpv.MPV_FORMAT_NODE_MAP) };

    var value = try parse(allocator, &root);
    defer value.deinit(allocator);
    text_buf[0] = 'X';

    const name = value.mapGet("name").?;
    try std.testing.expectEqualStrings("hello", name.string);
    const items = value.mapGet("items").?;
    try std.testing.expectEqual(@as(f64, 1.25), items.array[0].double);
    try std.testing.expect(items.array[1].flag);
    try std.testing.expectEqual(@as(i64, -42), value.mapGet("count").?.int64);
    try std.testing.expect(value.mapGet("missing") == null);

    value.deinit(allocator);
    try std.testing.expect(std.meta.activeTag(value) == .none);
    value.deinit(allocator);
}

test "parses none, bytes and rejects invalid formats without leaks" {
    const allocator = std.testing.allocator;
    const none = mpv.mpv_node{ .u = .{ .flag = 0 }, .format = @intCast(mpv.MPV_FORMAT_NONE) };
    var value = try parse(allocator, &none);
    try std.testing.expect(std.meta.activeTag(value) == .none);
    value.deinit(allocator);

    var data = [_]u8{ 1, 2, 3 };
    var ba = mpv.mpv_byte_array{ .data = &data, .size = data.len };
    const bytes_node = mpv.mpv_node{ .u = .{ .ba = &ba }, .format = @intCast(mpv.MPV_FORMAT_BYTE_ARRAY) };
    value = try parse(allocator, &bytes_node);
    defer value.deinit(allocator);
    try std.testing.expectEqualSlices(u8, &data, value.bytes);

    var ok_text = [_:0]u8{ 'o', 'k' };
    const good = mpv.mpv_node{ .u = .{ .string = &ok_text }, .format = @intCast(mpv.MPV_FORMAT_STRING) };
    const bad = mpv.mpv_node{ .u = .{ .flag = 0 }, .format = @intCast(99) };
    var nodes = [_]mpv.mpv_node{ good, bad };
    var list = mpv.mpv_node_list{ .num = 2, .values = &nodes, .keys = null };
    const invalid = mpv.mpv_node{ .u = .{ .list = &list }, .format = @intCast(mpv.MPV_FORMAT_NODE_ARRAY) };
    try std.testing.expectError(error.UnsupportedFormat, parse(allocator, &invalid));

    var empty_list = mpv.mpv_node_list{ .num = 0, .values = null, .keys = null };
    const empty_array = mpv.mpv_node{ .u = .{ .list = &empty_list }, .format = @intCast(mpv.MPV_FORMAT_NODE_ARRAY) };
    var empty = try parse(allocator, &empty_array);
    defer empty.deinit(allocator);
    try std.testing.expectEqual(@as(usize, 0), empty.array.len);
    const empty_map = mpv.mpv_node{ .u = .{ .list = &empty_list }, .format = @intCast(mpv.MPV_FORMAT_NODE_MAP) };
    var map = try parse(allocator, &empty_map);
    defer map.deinit(allocator);
    try std.testing.expectEqual(@as(usize, 0), map.map.len);
}
