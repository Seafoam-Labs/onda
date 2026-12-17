// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");

pub const ParseResult = struct {
    files: [][:0]u8,
    unknown_options: [][:0]u8,

    pub fn deinit(self: *ParseResult, allocator: std.mem.Allocator) void {
        for (self.files) |file| allocator.free(file);
        allocator.free(self.files);
        for (self.unknown_options) |option| allocator.free(option);
        allocator.free(self.unknown_options);
    }
};

pub fn wantsHelp(args: []const []const u8) bool {
    for (args, 0..) |arg, index| {
        if (index == 0) continue;
        if (std.mem.eql(u8, arg, "--")) break;
        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) return true;
    }
    return false;
}

pub fn parse(allocator: std.mem.Allocator, args: []const []const u8, cwd: []const u8) !ParseResult {
    var files: std.ArrayList([:0]u8) = .empty;
    errdefer {
        for (files.items) |file| allocator.free(file);
        files.deinit(allocator);
    }
    var unknown_options: std.ArrayList([:0]u8) = .empty;
    errdefer {
        for (unknown_options.items) |option| allocator.free(option);
        unknown_options.deinit(allocator);
    }

    var end_options = false;
    for (args, 0..) |arg, index| {
        if (index == 0) continue;
        if (!end_options and std.mem.eql(u8, arg, "--")) {
            end_options = true;
            continue;
        }
        if (!end_options and arg.len > 1 and arg[0] == '-') {
            const option = try allocator.dupeSentinel(u8, arg, 0);
            unknown_options.append(allocator, option) catch |err| {
                allocator.free(option);
                return err;
            };
            continue;
        }
        const file = try resolveArg(allocator, arg, cwd);
        files.append(allocator, file) catch |err| {
            allocator.free(file);
            return err;
        };
    }

    const file_slice = try files.toOwnedSlice(allocator);
    errdefer {
        for (file_slice) |file| allocator.free(file);
        allocator.free(file_slice);
    }
    const unknown_slice = try unknown_options.toOwnedSlice(allocator);
    return .{
        .files = file_slice,
        .unknown_options = unknown_slice,
    };
}

fn resolveArg(allocator: std.mem.Allocator, arg: []const u8, cwd: []const u8) ![:0]u8 {
    if (std.mem.indexOf(u8, arg, "://") != null or std.fs.path.isAbsolute(arg) or cwd.len == 0) {
        return allocator.dupeSentinel(u8, arg, 0);
    }
    const absolute = try std.fs.path.resolve(allocator, &.{ cwd, arg });
    defer allocator.free(absolute);
    return allocator.dupeSentinel(u8, absolute, 0);
}

test "cli resolves relative paths and keeps URLs" {
    const args = [_][]const u8{ "onda", "clip.mkv", "https://example.com/video.mp4" };
    var result = try parse(std.testing.allocator, &args, "/work/dir");
    defer result.deinit(std.testing.allocator);

    try std.testing.expectEqual(@as(usize, 2), result.files.len);
    try std.testing.expectEqualStrings("/work/dir/clip.mkv", result.files[0]);
    try std.testing.expectEqualStrings("https://example.com/video.mp4", result.files[1]);
    try std.testing.expectEqual(@as(usize, 0), result.unknown_options.len);
}

test "cli records unknown options and honors --" {
    const args = [_][]const u8{ "onda", "--bogus", "clip.mkv", "--", "--not-an-option" };
    var result = try parse(std.testing.allocator, &args, "/work");
    defer result.deinit(std.testing.allocator);

    try std.testing.expectEqual(@as(usize, 1), result.unknown_options.len);
    try std.testing.expectEqualStrings("--bogus", result.unknown_options[0]);
    try std.testing.expectEqual(@as(usize, 2), result.files.len);
    try std.testing.expectEqualStrings("/work/clip.mkv", result.files[0]);
    try std.testing.expectEqualStrings("/work/--not-an-option", result.files[1]);
}

test "cli detects help before --" {
    const help_args = [_][]const u8{ "onda", "--help" };
    const short_help = [_][]const u8{ "onda", "-h" };
    const file_help = [_][]const u8{ "onda", "--", "--help" };
    try std.testing.expect(wantsHelp(&help_args));
    try std.testing.expect(wantsHelp(&short_help));
    try std.testing.expect(!wantsHelp(&file_help));
}
