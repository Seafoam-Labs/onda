// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");

pub const initial_max_width: c_int = 1280;
pub const initial_max_height: c_int = 720;

pub const Size = struct {
    width: c_int,
    height: c_int,
};

pub fn initialSize(video_width: i64, video_height: i64) ?Size {
    if (video_width <= 0 or video_height <= 0) return null;
    const source_width: f64 = @floatFromInt(video_width);
    const source_height: f64 = @floatFromInt(video_height);
    var scale: f64 = 1;
    if (source_width > @as(f64, @floatFromInt(initial_max_width))) {
        scale = @min(scale, @as(f64, @floatFromInt(initial_max_width)) / source_width);
    }
    if (source_height > @as(f64, @floatFromInt(initial_max_height))) {
        scale = @min(scale, @as(f64, @floatFromInt(initial_max_height)) / source_height);
    }
    const width = source_width * scale;
    const height = source_height * scale;
    if (!std.math.isFinite(width) or !std.math.isFinite(height)) return null;
    const max_value: f64 = @floatFromInt(std.math.maxInt(c_int));
    if (width > max_value or height > max_value) return null;
    return .{
        .width = @max(1, @min(initial_max_width, @as(c_int, @intFromFloat(@round(width))))),
        .height = @max(1, @min(initial_max_height, @as(c_int, @intFromFloat(@round(height))))),
    };
}

pub fn atLeast(size: Size, minimum: Size) Size {
    return .{
        .width = @max(1, @max(size.width, minimum.width)),
        .height = @max(1, @max(size.height, minimum.height)),
    };
}

test "initial window sizing caps video dimensions while preserving aspect" {
    try std.testing.expectEqual(Size{ .width = 640, .height = 360 }, initialSize(640, 360).?);
    try std.testing.expectEqual(Size{ .width = 1280, .height = 720 }, initialSize(1920, 1080).?);
    try std.testing.expectEqual(Size{ .width = 1280, .height = 720 }, initialSize(3840, 2160).?);
    try std.testing.expectEqual(Size{ .width = 1280, .height = 540 }, initialSize(2560, 1080).?);
    try std.testing.expectEqual(Size{ .width = 100, .height = 100 }, initialSize(100, 100).?);
    try std.testing.expect(initialSize(0, 360) == null);
    try std.testing.expect(initialSize(-1, 360) == null);
}

test "minimum window size clamps small initial sizes" {
    try std.testing.expectEqual(Size{ .width = 480, .height = 270 }, atLeast(.{ .width = 320, .height = 180 }, .{ .width = 480, .height = 270 }));
    try std.testing.expectEqual(Size{ .width = 640, .height = 360 }, atLeast(.{ .width = 640, .height = 360 }, .{ .width = 480, .height = 270 }));
}
