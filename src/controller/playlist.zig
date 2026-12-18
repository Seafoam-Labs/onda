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
    try std.testing.expect(mirror.hasNextAfterId(11));
    try std.testing.expect(mirror.hasNextAfterId(12));
    try std.testing.expect(!mirror.hasNextAfterId(13));
    try std.testing.expect(!mirror.hasNextAfterId(99));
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
