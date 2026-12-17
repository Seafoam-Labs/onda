// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gio = @import("gio2");
const glib = @import("glib2");

pub const Loader = struct {
    context: ?*anyopaque = null,
    callback: *const fn (context: ?*anyopaque, file: [:0]const u8, replace: bool) void,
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

pub const Pending = struct {
    files: std.ArrayList([:0]u8) = .empty,
    context_ready: bool = false,
    exempt_loaded: bool = false,

    pub fn deinit(self: *Pending, allocator: std.mem.Allocator) void {
        for (self.files.items) |file| allocator.free(file);
        self.files.deinit(allocator);
    }

    pub fn accept(self: *Pending, allocator: std.mem.Allocator, files: []const [:0]const u8, loader: Loader) !void {
        var first = true;
        for (files) |file| {
            if (self.context_ready) {
                loader.callback(loader.context, file, first);
                first = false;
            } else if (self.files.items.len == 0 and isAudioOnly(allocator, file)) {
                loader.callback(loader.context, file, !self.exempt_loaded);
                self.exempt_loaded = true;
            } else {
                const copy = try allocator.dupeSentinel(u8, file, 0);
                self.files.append(allocator, copy) catch |err| {
                    allocator.free(copy);
                    return err;
                };
            }
        }
    }

    pub fn release(self: *Pending, allocator: std.mem.Allocator, loader: Loader) void {
        if (self.context_ready) return;
        self.context_ready = true;
        var replace = !self.exempt_loaded;
        for (self.files.items) |file| {
            loader.callback(loader.context, file, replace);
            allocator.free(file);
            replace = false;
        }
        self.files.clearRetainingCapacity();
        self.exempt_loaded = false;
    }
};

const Slot = struct {
    name: [32]u8 = undefined,
    len: usize = 0,
    replace: bool = false,
};

const Recording = struct {
    slots: [8]Slot = undefined,
    len: usize = 0,

    fn load(context: ?*anyopaque, file: [:0]const u8, replace: bool) void {
        const self: *Recording = @ptrCast(@alignCast(context orelse return));
        if (self.len >= self.slots.len) return;
        const slot = &self.slots[self.len];
        slot.len = @min(file.len, slot.name.len);
        @memcpy(slot.name[0..slot.len], file[0..slot.len]);
        slot.replace = replace;
        self.len += 1;
    }

    fn loader(self: *Recording) Loader {
        return .{ .context = @ptrCast(self), .callback = load };
    }

    fn expect(self: *const Recording, index: usize, name: []const u8, replace: bool) !void {
        try std.testing.expect(index < self.len);
        try std.testing.expectEqualStrings(name, self.slots[index].name[0..self.slots[index].len]);
        try std.testing.expectEqual(replace, self.slots[index].replace);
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
    try log.expect(0, "song.mp3", true);

    queue.release(allocator, loader);
    try std.testing.expectEqual(@as(usize, 3), log.len);
    try log.expect(1, "movie.mp4", false);
    try log.expect(2, "clip.mkv", false);

    const second_batch = [_][:0]const u8{"next.mkv"};
    try queue.accept(allocator, &second_batch, loader);
    try std.testing.expectEqual(@as(usize, 4), log.len);
    try log.expect(3, "next.mkv", true);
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
    try log.expect(0, "movie.mp4", true);
    try log.expect(1, "song.mp3", false);
    try log.expect(2, "clip.mkv", false);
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
    try log.expect(0, "one.mp4", true);
    try log.expect(1, "two.mkv", false);
}
