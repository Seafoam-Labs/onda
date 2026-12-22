// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const node = @import("../player/mpv_node.zig");

pub const Entry = struct {
    filename: [:0]u8,
    title: ?[:0]u8 = null,
    id: ?i64 = null,
    current: bool = false,
    playing: bool = false,

    pub fn deinit(self: *Entry, allocator: std.mem.Allocator) void {
        allocator.free(self.filename);
        if (self.title) |title| allocator.free(title);
    }

    pub fn displayLabel(self: *const Entry) [:0]const u8 {
        if (self.title) |title| {
            if (title.len > 0) return title;
        }
        if (std.mem.indexOf(u8, self.filename, "://") == null) {
            if (std.mem.lastIndexOfScalar(u8, self.filename, '/')) |start| {
                const tail = self.filename[start + 1 ..];
                if (tail.len > 0) return tail;
            }
        }
        return self.filename;
    }
};

pub const Mirror = struct {
    entries: std.ArrayList(Entry) = .empty,
    pos: ?i64 = null,
    count: ?i64 = null,

    pub fn deinit(self: *Mirror, allocator: std.mem.Allocator) void {
        self.clearEntries(allocator);
        self.pos = null;
        self.count = null;
    }

    pub fn clearEntries(self: *Mirror, allocator: std.mem.Allocator) void {
        for (self.entries.items) |*entry| entry.deinit(allocator);
        self.entries.deinit(allocator);
        self.entries = .empty;
    }

    pub fn replaceFromNode(self: *Mirror, allocator: std.mem.Allocator, value: *const node.Value) std.mem.Allocator.Error!void {
        const items: []const node.Value = switch (value.*) {
            .array => |items| items,
            else => {
                self.clearEntries(allocator);
                return;
            },
        };

        var next: std.ArrayList(Entry) = .empty;
        errdefer {
            for (next.items) |*entry| entry.deinit(allocator);
            next.deinit(allocator);
        }
        for (items) |*item| {
            const entry = try parseEntry(allocator, item);
            next.append(allocator, entry) catch |err| {
                var failed = entry;
                failed.deinit(allocator);
                return err;
            };
        }

        for (self.entries.items) |*entry| entry.deinit(allocator);
        self.entries.deinit(allocator);
        self.entries = next;
    }

    pub fn setPos(self: *Mirror, value: ?i64) void {
        self.pos = value;
    }

    pub fn setCount(self: *Mirror, value: ?i64) void {
        self.count = value;
    }

    pub fn activeIndex(self: *const Mirror) ?usize {
        const pos = self.pos orelse return null;
        if (pos < 0) return null;
        const index: usize = @intCast(pos);
        if (index >= self.entries.items.len) return null;
        return index;
    }

    pub fn indexOfId(entries: []const Entry, id: i64) ?usize {
        for (entries, 0..) |*entry, index| {
            if (entry.id) |candidate| {
                if (candidate == id) return index;
            }
        }
        return null;
    }

    pub fn hasNextAfterId(self: *const Mirror, id: i64) bool {
        for (self.entries.items, 0..) |*entry, index| {
            if (entry.id) |entry_id| {
                if (entry_id == id) return index + 1 < self.entries.items.len;
            }
        }
        if (self.activeIndex()) |index| return index + 1 < self.entries.items.len;
        return false;
    }
};

/// Final index for dropping the source row before/after the target row.
pub fn dropIndex(source_index: usize, target_index: usize, after: bool, count: usize) ?usize {
    if (count == 0 or source_index >= count or target_index >= count) return null;
    if (source_index == target_index) return null;
    const destination = if (after)
        (if (source_index < target_index) target_index else target_index + 1)
    else
        (if (source_index < target_index) target_index - 1 else target_index);
    if (destination == source_index or destination >= count) return null;
    return destination;
}

/// mpv playlist-move takes the original index of the entry to insert before
/// (index == count appends), not the final destination index.
pub fn moveTarget(source_index: usize, destination_index: usize, count: usize) ?usize {
    if (count < 2 or source_index >= count or destination_index >= count) return null;
    if (source_index == destination_index) return null;
    return if (destination_index > source_index) destination_index + 1 else destination_index;
}

fn parseEntry(allocator: std.mem.Allocator, value: *const node.Value) std.mem.Allocator.Error!Entry {
    const filename_text = mapString(value, "filename") orelse "";
    const filename = try allocator.dupeSentinel(u8, filename_text, 0);
    errdefer allocator.free(filename);

    var title: ?[:0]u8 = null;
    if (mapString(value, "title")) |text| {
        if (text.len > 0) title = try allocator.dupeSentinel(u8, text, 0);
    }

    return .{
        .filename = filename,
        .title = title,
        .id = mapInt(value, "id"),
        .current = mapFlag(value, "current"),
        .playing = mapFlag(value, "playing"),
    };
}

fn mapString(value: *const node.Value, key: []const u8) ?[]const u8 {
    const item = value.mapGet(key) orelse return null;
    return switch (item.*) {
        .string => |text| text,
        else => null,
    };
}

fn mapInt(value: *const node.Value, key: []const u8) ?i64 {
    const item = value.mapGet(key) orelse return null;
    return switch (item.*) {
        .int64 => |number| number,
        else => null,
    };
}

fn mapFlag(value: *const node.Value, key: []const u8) bool {
    const item = value.mapGet(key) orelse return false;
    return switch (item.*) {
        .flag => |enabled| enabled,
        else => false,
    };
}

fn testEntry(allocator: std.mem.Allocator, filename: []const u8, title: ?[]const u8) !Entry {
    const owned_filename = try allocator.dupeSentinel(u8, filename, 0);
    errdefer allocator.free(owned_filename);
    const owned_title = if (title) |text| try allocator.dupeSentinel(u8, text, 0) else null;
    return .{ .filename = owned_filename, .title = owned_title };
}

test "playlist mirror reports labels and active index" {
    const allocator = std.testing.allocator;
    var mirror: Mirror = .{};
    defer mirror.deinit(allocator);

    try mirror.entries.append(allocator, try testEntry(allocator, "/videos/one.mkv", null));
    try mirror.entries.append(allocator, try testEntry(allocator, "/videos/two.mkv", "Second"));
    try mirror.entries.append(allocator, try testEntry(allocator, "https://example.com/three.mp4", ""));

    try std.testing.expectEqualStrings("one.mkv", mirror.entries.items[0].displayLabel());
    try std.testing.expectEqualStrings("Second", mirror.entries.items[1].displayLabel());
    try std.testing.expectEqualStrings("https://example.com/three.mp4", mirror.entries.items[2].displayLabel());

    try std.testing.expect(mirror.activeIndex() == null);
    mirror.setPos(-1);
    try std.testing.expect(mirror.activeIndex() == null);
    mirror.setPos(1);
    try std.testing.expectEqual(@as(?usize, 1), mirror.activeIndex());
    mirror.setPos(3);
    try std.testing.expect(mirror.activeIndex() == null);
    mirror.setPos(null);
    try std.testing.expect(mirror.activeIndex() == null);

    mirror.entries.items[0].id = 11;
    mirror.entries.items[1].id = 12;
    mirror.entries.items[2].id = 13;
    try std.testing.expectEqual(@as(?usize, 0), Mirror.indexOfId(mirror.entries.items, 11));
    try std.testing.expectEqual(@as(?usize, 2), Mirror.indexOfId(mirror.entries.items, 13));
    try std.testing.expect(Mirror.indexOfId(mirror.entries.items, 99) == null);
    try std.testing.expect(mirror.hasNextAfterId(11));
    try std.testing.expect(mirror.hasNextAfterId(12));
    try std.testing.expect(!mirror.hasNextAfterId(13));
    try std.testing.expect(!mirror.hasNextAfterId(99));
}

test "playlist drop index maps rows to final insertion positions" {
    try std.testing.expect(dropIndex(0, 0, false, 4) == null);
    try std.testing.expect(dropIndex(0, 0, true, 4) == null);
    try std.testing.expectEqual(@as(?usize, 1), dropIndex(0, 2, false, 4));
    try std.testing.expectEqual(@as(?usize, 2), dropIndex(0, 2, true, 4));
    try std.testing.expect(dropIndex(0, 1, false, 4) == null);
    try std.testing.expectEqual(@as(?usize, 1), dropIndex(0, 1, true, 4));
    try std.testing.expectEqual(@as(?usize, 1), dropIndex(3, 1, false, 4));
    try std.testing.expectEqual(@as(?usize, 2), dropIndex(3, 1, true, 4));
    try std.testing.expectEqual(@as(?usize, 0), dropIndex(3, 0, false, 4));
    try std.testing.expectEqual(@as(?usize, 3), dropIndex(0, 3, true, 4));
    try std.testing.expect(dropIndex(2, 3, false, 4) == null);
    try std.testing.expectEqual(@as(?usize, 3), dropIndex(2, 3, true, 4));
    try std.testing.expect(dropIndex(0, 4, false, 4) == null);
    try std.testing.expect(dropIndex(1, 0, false, 1) == null);
}

test "playlist move target matches mpv playlist-move semantics" {
    try std.testing.expectEqual(@as(?usize, 2), moveTarget(0, 1, 4));
    try std.testing.expectEqual(@as(?usize, 3), moveTarget(0, 2, 4));
    try std.testing.expectEqual(@as(?usize, 4), moveTarget(0, 3, 4));
    try std.testing.expectEqual(@as(?usize, 0), moveTarget(2, 0, 4));
    try std.testing.expectEqual(@as(?usize, 1), moveTarget(2, 1, 4));
    try std.testing.expectEqual(@as(?usize, 3), moveTarget(1, 2, 4));
    try std.testing.expect(moveTarget(1, 1, 4) == null);
    try std.testing.expect(moveTarget(0, 1, 1) == null);
    try std.testing.expect(moveTarget(4, 0, 4) == null);
}

test "clearing or replacing a playlist mirror releases previous entries" {
    const allocator = std.testing.allocator;
    var mirror: Mirror = .{};
    defer mirror.deinit(allocator);

    try mirror.entries.append(allocator, try testEntry(allocator, "old.mkv", "Old"));
    try mirror.entries.append(allocator, try testEntry(allocator, "older.mkv", null));
    const invalid = node.Value{ .map = try allocator.alloc(node.Entry, 0) };
    defer {
        var value = invalid;
        value.deinit(allocator);
    }
    try mirror.replaceFromNode(allocator, &invalid);
    try std.testing.expectEqual(@as(usize, 0), mirror.entries.items.len);
}
