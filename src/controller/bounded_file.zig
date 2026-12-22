// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gio = @import("gio2");
const glib = @import("glib2");

pub const ReadError = error{ OutOfMemory, ReadFailed, FileTooLarge, NotRegular };

pub fn readBounded(allocator: std.mem.Allocator, path: [:0]const u8, max_bytes: usize) ReadError!?[]u8 {
    const file = gio.File.newForPath(path.ptr);
    defer file.unref();

    var err: ?*glib.Error = null;
    const info = file.queryInfo("standard::type,standard::size", .{}, null, &err) orelse {
        const problem = err orelse return error.ReadFailed;
        defer problem.free();
        if (glib.Error.matches(problem, gio.ioErrorQuark(), @backingInt(gio.IOErrorEnum.not_found)) != 0) return null;
        return error.ReadFailed;
    };
    defer info.unref();
    if (err) |e| e.free();
    if (info.getFileType() != .regular) return error.NotRegular;
    const size = info.getSize();
    if (size < 0) return error.ReadFailed;
    if (size > max_bytes) return error.FileTooLarge;

    err = null;
    const stream = file.read(null, &err) orelse {
        if (err) |e| e.free();
        return error.ReadFailed;
    };
    defer stream.unref();

    var bytes: std.ArrayList(u8) = .empty;
    errdefer bytes.deinit(allocator);
    var buffer: [4096]u8 = undefined;
    while (true) {
        err = null;
        const read = stream.as(gio.InputStream).read(&buffer, buffer.len, null, &err);
        if (err) |e| e.free();
        if (read < 0) return error.ReadFailed;
        const count: usize = @intCast(read);
        if (count == 0) break;
        if (count > max_bytes - bytes.items.len) return error.FileTooLarge;
        try bytes.appendSlice(allocator, buffer[0..count]);
    }
    return try bytes.toOwnedSlice(allocator);
}
