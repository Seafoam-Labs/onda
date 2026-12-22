// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gio = @import("gio2");
const glib = @import("glib2");

pub const Action = enum { replace, append, append_play };

pub const Loader = struct {
    context: ?*anyopaque = null,
    callback: *const fn (context: ?*anyopaque, file: [:0]const u8, action: Action) void,
};

fn filenameForGuess(allocator: std.mem.Allocator, file: [:0]const u8) ?[:0]const u8 {
    if (std.mem.indexOf(u8, file, "://") != null) {
        if (std.mem.indexOfAny(u8, file, "?#")) |cut| {
            return allocator.dupeSentinel(u8, file[0..cut], 0) catch null;
        }
    }
    return file;
}

pub fn isAudioOnly(allocator: std.mem.Allocator, file: [:0]const u8) bool {
    const guessed = filenameForGuess(allocator, file) orelse return false;
    const owned = guessed.ptr != file.ptr;
    defer if (owned) allocator.free(guessed);

    var uncertain: c_int = 0;
    const content_type = gio.contentTypeGuess(guessed.ptr, null, 0, &uncertain);
    defer glib.free(@ptrCast(content_type));
    if (uncertain != 0) return false;

    const mime_ptr = gio.contentTypeGetMimeType(content_type) orelse return false;
    defer glib.free(@ptrCast(mime_ptr));
    const mime = std.mem.span(mime_ptr);
    if (!std.mem.startsWith(u8, mime, "audio/")) return false;
    if (std.mem.eql(u8, mime, "audio/x-mpegurl") or
        std.mem.eql(u8, mime, "audio/x-scpls") or
        std.mem.eql(u8, mime, "audio/x-ms-asx"))
    {
        return false;
    }
    return true;
}

const Entry = struct {
    name: [:0]u8,
    action: Action,
};

pub const Pending = struct {
    files: std.ArrayList(Entry) = .empty,
    context_ready: bool = false,
    exempt_loaded: bool = false,

    pub fn deinit(self: *Pending, allocator: std.mem.Allocator) void {
        for (self.files.items) |entry| allocator.free(entry.name);
        self.files.deinit(allocator);
    }

    pub fn accept(self: *Pending, allocator: std.mem.Allocator, files: []const [:0]const u8, loader: Loader) !void {
        try self.acceptBatch(allocator, files, loader, .replace);
    }

    pub fn acceptAppend(self: *Pending, allocator: std.mem.Allocator, files: []const [:0]const u8, loader: Loader) !void {
        try self.acceptBatch(allocator, files, loader, .append);
    }

    pub fn acceptAppendPlay(self: *Pending, allocator: std.mem.Allocator, files: []const [:0]const u8, loader: Loader) !void {
        try self.acceptBatch(allocator, files, loader, .append_play);
    }

    fn acceptBatch(self: *Pending, allocator: std.mem.Allocator, files: []const [:0]const u8, loader: Loader, first_action: Action) !void {
        for (files, 0..) |file, index| {
            const action: Action = if (index == 0) first_action else .append;
            if (self.context_ready) {
                loader.callback(loader.context, file, action);
            } else if (self.files.items.len == 0 and isAudioOnly(allocator, file)) {
                const actual: Action = if (action == .replace and self.exempt_loaded) .append else action;
                loader.callback(loader.context, file, actual);
                if (actual == .replace) self.exempt_loaded = true;
            } else {
                const copy = try allocator.dupeSentinel(u8, file, 0);
                self.files.append(allocator, .{ .name = copy, .action = action }) catch |err| {
                    allocator.free(copy);
                    return err;
                };
            }
        }
    }

    pub fn release(self: *Pending, allocator: std.mem.Allocator, loader: Loader) void {
        if (self.context_ready) return;
        self.context_ready = true;
        for (self.files.items) |entry| {
            const action: Action = if (entry.action == .replace and self.exempt_loaded) .append else entry.action;
            loader.callback(loader.context, entry.name, action);
            allocator.free(entry.name);
        }
        self.files.clearRetainingCapacity();
        self.exempt_loaded = false;
    }
};

const Slot = struct {
    name: [32]u8 = undefined,
    len: usize = 0,
    action: Action = .append,
};

const Recording = struct {
    slots: [8]Slot = undefined,
    len: usize = 0,

    fn load(context: ?*anyopaque, file: [:0]const u8, action: Action) void {
        const self: *Recording = @ptrCast(@alignCast(context orelse return));
        if (self.len >= self.slots.len) return;
        const slot = &self.slots[self.len];
        slot.len = @min(file.len, slot.name.len);
        @memcpy(slot.name[0..slot.len], file[0..slot.len]);
        slot.action = action;
        self.len += 1;
    }

    fn loader(self: *Recording) Loader {
        return .{ .context = @ptrCast(self), .callback = load };
    }

    fn expect(self: *const Recording, index: usize, name: []const u8, action: Action) !void {
        try std.testing.expect(index < self.len);
        try std.testing.expectEqualStrings(name, self.slots[index].name[0..self.slots[index].len]);
        try std.testing.expectEqual(action, self.slots[index].action);
    }
};

test "audio-only detection is conservative" {
    const allocator = std.testing.allocator;
    try std.testing.expect(isAudioOnly(allocator, "/tmp/song.mp3"));
    try std.testing.expect(isAudioOnly(allocator, "/tmp/track.flac"));
    try std.testing.expect(isAudioOnly(allocator, "https://example.com/song.mp3?token=1"));
    try std.testing.expect(!isAudioOnly(allocator, "/tmp/movie.mp4"));
    try std.testing.expect(!isAudioOnly(allocator, "/tmp/movie.mkv"));
    try std.testing.expect(!isAudioOnly(allocator, "/tmp/stream.m3u8"));
    try std.testing.expect(!isAudioOnly(allocator, "/tmp/list.pls"));
    try std.testing.expect(!isAudioOnly(allocator, "/tmp/list.asx"));
}

test "pending queue exempts audio-only and releases FIFO" {
    const allocator = std.testing.allocator;
    var queue: Pending = .{};
    defer queue.deinit(allocator);
    var log: Recording = .{};
    const loader = log.loader();

    const first_batch = [_][:0]const u8{ "song.mp3", "movie.mp4", "clip.mkv" };
    try queue.accept(allocator, &first_batch, loader);
    try std.testing.expectEqual(@as(usize, 1), log.len);
    try log.expect(0, "song.mp3", .replace);

    queue.release(allocator, loader);
    try std.testing.expectEqual(@as(usize, 3), log.len);
    try log.expect(1, "movie.mp4", .append);
    try log.expect(2, "clip.mkv", .append);

    const second_batch = [_][:0]const u8{"next.mkv"};
    try queue.accept(allocator, &second_batch, loader);
    try std.testing.expectEqual(@as(usize, 4), log.len);
    try log.expect(3, "next.mkv", .replace);
}

test "pending queue preserves FIFO when video precedes audio-only" {
    const allocator = std.testing.allocator;
    var queue: Pending = .{};
    defer queue.deinit(allocator);
    var log: Recording = .{};
    const loader = log.loader();

    const batch = [_][:0]const u8{ "movie.mp4", "song.mp3", "clip.mkv" };
    try queue.accept(allocator, &batch, loader);
    try std.testing.expectEqual(@as(usize, 0), log.len);

    queue.release(allocator, loader);
    try std.testing.expectEqual(@as(usize, 3), log.len);
    try log.expect(0, "movie.mp4", .replace);
    try log.expect(1, "song.mp3", .append);
    try log.expect(2, "clip.mkv", .append);
}

test "pending queue appends drops without replacing" {
    const allocator = std.testing.allocator;
    var queue: Pending = .{};
    defer queue.deinit(allocator);
    var log: Recording = .{};
    const loader = log.loader();

    const drops = [_][:0]const u8{ "movie.mp4", "clip.mkv" };
    try queue.acceptAppend(allocator, &drops, loader);
    try std.testing.expectEqual(@as(usize, 0), log.len);
    queue.release(allocator, loader);
    try std.testing.expectEqual(@as(usize, 2), log.len);
    try log.expect(0, "movie.mp4", .append);
    try log.expect(1, "clip.mkv", .append);

    const ready_drops = [_][:0]const u8{ "next.mp4", "more.mkv" };
    try queue.acceptAppend(allocator, &ready_drops, loader);
    try std.testing.expectEqual(@as(usize, 4), log.len);
    try log.expect(2, "next.mp4", .append);
    try log.expect(3, "more.mkv", .append);
}

test "pending queue appends a playlist batch with play on the first item" {
    const allocator = std.testing.allocator;
    var queue: Pending = .{};
    defer queue.deinit(allocator);
    var log: Recording = .{};
    const loader = log.loader();

    const batch = [_][:0]const u8{ "first.mp4", "second.mkv", "third.mp4" };
    try queue.acceptAppendPlay(allocator, &batch, loader);
    try std.testing.expectEqual(@as(usize, 0), log.len);
    queue.release(allocator, loader);
    try std.testing.expectEqual(@as(usize, 3), log.len);
    try log.expect(0, "first.mp4", .append_play);
    try log.expect(1, "second.mkv", .append);
    try log.expect(2, "third.mp4", .append);

    const ready = [_][:0]const u8{ "fourth.mp4", "fifth.mkv" };
    try queue.acceptAppendPlay(allocator, &ready, loader);
    try log.expect(3, "fourth.mp4", .append_play);
    try log.expect(4, "fifth.mkv", .append);
}

test "dropped audio-only before readiness is append-only" {
    const allocator = std.testing.allocator;
    var queue: Pending = .{};
    defer queue.deinit(allocator);
    var log: Recording = .{};
    const loader = log.loader();

    const drops = [_][:0]const u8{"song.mp3"};
    try queue.acceptAppend(allocator, &drops, loader);
    try std.testing.expectEqual(@as(usize, 1), log.len);
    try log.expect(0, "song.mp3", .append);
    queue.release(allocator, loader);
    try std.testing.expectEqual(@as(usize, 1), log.len);
}

test "pending queue keeps CLI replace ahead of queued drops" {
    const allocator = std.testing.allocator;
    var queue: Pending = .{};
    defer queue.deinit(allocator);
    var log: Recording = .{};
    const loader = log.loader();

    const drop_batch = [_][:0]const u8{"drop.mp4"};
    try queue.acceptAppend(allocator, &drop_batch, loader);
    const cli_batch = [_][:0]const u8{ "first.mkv", "second.mkv" };
    try queue.accept(allocator, &cli_batch, loader);
    queue.release(allocator, loader);
    try std.testing.expectEqual(@as(usize, 3), log.len);
    try log.expect(0, "drop.mp4", .append);
    try log.expect(1, "first.mkv", .replace);
    try log.expect(2, "second.mkv", .append);
}

test "pending queue loads directly once context is ready" {
    const allocator = std.testing.allocator;
    var queue: Pending = .{};
    defer queue.deinit(allocator);
    var log: Recording = .{};
    const loader = log.loader();

    queue.release(allocator, loader);
    const files = [_][:0]const u8{ "one.mp4", "two.mkv" };
    try queue.accept(allocator, &files, loader);
    try std.testing.expectEqual(@as(usize, 2), log.len);
    try log.expect(0, "one.mp4", .replace);
    try log.expect(1, "two.mkv", .append);
}
