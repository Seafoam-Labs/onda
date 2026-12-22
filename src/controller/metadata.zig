// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const node = @import("../player/mpv_node.zig");

pub const Metadata = struct {
    title: ?[:0]u8 = null,
    artist: ?[:0]u8 = null,
    album: ?[:0]u8 = null,

    pub fn deinit(self: *Metadata, allocator: std.mem.Allocator) void {
        self.clear(allocator);
    }

    pub fn clear(self: *Metadata, allocator: std.mem.Allocator) void {
        if (self.title) |value| allocator.free(value);
        if (self.artist) |value| allocator.free(value);
        if (self.album) |value| allocator.free(value);
        self.* = .{};
    }

    pub fn replaceFromNode(self: *Metadata, allocator: std.mem.Allocator, value: *const node.Value) std.mem.Allocator.Error!void {
        const entries: []const node.Entry = switch (value.*) {
            .map => |map_entries| map_entries,
            else => {
                self.clear(allocator);
                return;
            },
        };

        const next_title = try fieldFromEntries(allocator, entries, "title");
        errdefer if (next_title) |text| allocator.free(text);
        const next_artist = try fieldFromEntries(allocator, entries, "artist");
        errdefer if (next_artist) |text| allocator.free(text);
        const next_album = try fieldFromEntries(allocator, entries, "album");
        errdefer if (next_album) |text| allocator.free(text);

        self.clear(allocator);
        self.title = next_title;
        self.artist = next_artist;
        self.album = next_album;
    }
};

fn fieldFromEntries(
    allocator: std.mem.Allocator,
    entries: []const node.Entry,
    name: []const u8,
) std.mem.Allocator.Error!?[:0]u8 {
    var result: ?[:0]u8 = null;
    errdefer if (result) |old| allocator.free(old);

    for (entries) |*entry| {
        if (!std.ascii.eqlIgnoreCase(entry.key, name)) continue;
        const text = switch (entry.value) {
            .string => |value| value,
            else => continue,
        };
        if (text.len == 0) continue;
        const copy = try allocator.dupeSentinel(u8, text, 0);
        if (result) |old| allocator.free(old);
        result = copy;
    }
    return result;
}

fn testMap(allocator: std.mem.Allocator, pairs: []const struct { []const u8, []const u8 }) !node.Value {
    const entries = try allocator.alloc(node.Entry, pairs.len);
    errdefer allocator.free(entries);
    var built: usize = 0;
    errdefer {
        for (entries[0..built]) |*entry| {
            allocator.free(entry.key);
            entry.value.deinit(allocator);
        }
    }
    for (pairs, 0..) |pair, index| {
        const key = try allocator.dupe(u8, pair[0]);
        errdefer allocator.free(key);
        const text = try allocator.dupe(u8, pair[1]);
        errdefer allocator.free(text);
        entries[index] = .{ .key = key, .value = .{ .string = text } };
        built += 1;
    }
    return .{ .map = entries };
}

test "metadata reducer copies title, artist and album case-insensitively" {
    const allocator = std.testing.allocator;
    var value = try testMap(allocator, &.{
        .{ "TITLE", "Song" },
        .{ "artist", "Artist One; Artist Two" },
        .{ "Album", "Record" },
        .{ "track", "4" },
    });
    defer value.deinit(allocator);

    var metadata: Metadata = .{};
    defer metadata.deinit(allocator);
    try metadata.replaceFromNode(allocator, &value);
    try std.testing.expectEqualStrings("Song", metadata.title.?);
    try std.testing.expectEqualStrings("Artist One; Artist Two", metadata.artist.?);
    try std.testing.expectEqualStrings("Record", metadata.album.?);

    var empty_value = try testMap(allocator, &.{
        .{ "title", "" },
    });
    defer empty_value.deinit(allocator);
    try metadata.replaceFromNode(allocator, &empty_value);
    try std.testing.expect(metadata.title == null);
    try std.testing.expect(metadata.artist == null);
    try std.testing.expect(metadata.album == null);
}

test "non-map metadata clears previous fields" {
    const allocator = std.testing.allocator;
    var value = try testMap(allocator, &.{
        .{ "title", "Song" },
    });
    defer value.deinit(allocator);

    var metadata: Metadata = .{};
    defer metadata.deinit(allocator);
    try metadata.replaceFromNode(allocator, &value);
    try std.testing.expectEqualStrings("Song", metadata.title.?);

    var invalid = node.Value{ .array = try allocator.alloc(node.Value, 0) };
    defer invalid.deinit(allocator);
    try metadata.replaceFromNode(allocator, &invalid);
    try std.testing.expect(metadata.title == null);
}
