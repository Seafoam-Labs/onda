// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gio = @import("gio2");
const glib = @import("glib2");

const media_extensions = [_][]const u8{
    "mkv", "mp4",  "m4v",  "mov",  "avi",  "webm", "ogv",  "ogg",
    "mpg", "mpeg", "m2ts", "ts",   "mts",  "flv",  "wmv",  "3gp",
    "3g2", "vob",  "divx", "rm",   "rmvb", "asf",  "mp3",  "flac",
    "wav", "m4a",  "aac",  "opus", "oga",  "wma",  "alac", "aiff",
    "aif", "ape",  "ac3",  "dts",  "mid",  "midi", "m3u",  "m3u8",
    "pls", "xspf", "asx",  "mpd",
};

fn filenameForGuess(allocator: std.mem.Allocator, file: [:0]const u8) ?[:0]const u8 {
    if (std.mem.indexOf(u8, file, "://") != null) {
        if (std.mem.indexOfAny(u8, file, "?#")) |cut| {
            return allocator.dupeSentinel(u8, file[0..cut], 0) catch null;
        }
    }
    return file;
}

fn mimeAccepted(mime: []const u8) bool {
    if (std.mem.startsWith(u8, mime, "audio/") or std.mem.startsWith(u8, mime, "video/")) return true;
    const extra = [_][]const u8{
        "application/ogg",
        "application/x-matroska",
        "application/vnd.apple.mpegurl",
        "application/x-mpegurl",
        "application/pls+xml",
        "application/xspf+xml",
        "application/dash+xml",
        "application/vnd.rn-realmedia",
        "application/vnd.rn-realmedia-vbr",
        "application/vnd.ms-asf",
    };
    for (extra) |candidate| {
        if (std.ascii.eqlIgnoreCase(mime, candidate)) return true;
    }
    return false;
}

fn genericMime(mime: []const u8) bool {
    const generic = [_][]const u8{
        "application/octet-stream",
        "application/x-unknown",
        "application/x-generic",
        "application/binary",
        "application/x-binary",
    };
    for (generic) |candidate| {
        if (std.ascii.eqlIgnoreCase(mime, candidate)) return true;
    }
    return false;
}

fn extensionAccepted(path: []const u8) bool {
    const slash = std.mem.lastIndexOfScalar(u8, path, '/');
    const base = if (slash) |index| path[index + 1 ..] else path;
    const dot = std.mem.lastIndexOfScalar(u8, base, '.') orelse return false;
    const extension = base[dot + 1 ..];
    if (extension.len == 0) return false;
    for (media_extensions) |candidate| {
        if (std.ascii.eqlIgnoreCase(extension, candidate)) return true;
    }
    return false;
}

pub fn isMediaFile(allocator: std.mem.Allocator, file: [:0]const u8) bool {
    if (std.mem.indexOf(u8, file, "://") == null) {
        const gfile = gio.File.newForPath(file.ptr);
        defer gfile.unref();
        if (gfile.queryFileType(.{}, null) == .directory) return false;
    }

    const guessed = filenameForGuess(allocator, file) orelse return false;
    const owned = guessed.ptr != file.ptr;
    defer if (owned) allocator.free(guessed);

    var uncertain: c_int = 0;
    const content_type = gio.contentTypeGuess(guessed.ptr, null, 0, &uncertain);
    defer glib.free(@ptrCast(content_type));

    const mime_ptr = gio.contentTypeGetMimeType(content_type) orelse return extensionAccepted(guessed);
    defer glib.free(@ptrCast(mime_ptr));

    const mime = std.mem.span(mime_ptr);
    if (mimeAccepted(mime)) return true;
    if (uncertain != 0 or genericMime(mime)) return extensionAccepted(guessed);
    return false;
}

test "media filter accepts media and playlists and rejects non-media" {
    const allocator = std.testing.allocator;
    try std.testing.expect(isMediaFile(allocator, "/tmp/movie.mp4"));
    try std.testing.expect(isMediaFile(allocator, "/tmp/movie.mkv"));
    try std.testing.expect(isMediaFile(allocator, "/tmp/movie.rm"));
    try std.testing.expect(isMediaFile(allocator, "/tmp/movie.rmvb"));
    try std.testing.expect(isMediaFile(allocator, "/tmp/movie.asf"));
    try std.testing.expect(isMediaFile(allocator, "/tmp/song.flac"));
    try std.testing.expect(isMediaFile(allocator, "/tmp/list.m3u8"));
    try std.testing.expect(isMediaFile(allocator, "/tmp/list.xspf"));
    try std.testing.expect(isMediaFile(allocator, "https://example.com/clip.webm?token=1"));
    try std.testing.expect(!isMediaFile(allocator, "/tmp/notes.txt"));
    try std.testing.expect(!isMediaFile(allocator, "/tmp/image.png"));
    try std.testing.expect(!isMediaFile(allocator, "/tmp/archive.zip"));
    try std.testing.expect(!isMediaFile(allocator, "/tmp/not-media"));
    try std.testing.expect(!isMediaFile(allocator, "/tmp"));
    try std.testing.expect(!isMediaFile(allocator, "https://example.com/page"));
}
