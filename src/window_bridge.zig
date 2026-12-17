// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");

pub const WindowSize = struct {
    width: c_int,
    height: c_int,
};

pub fn scaledSize(video_width: i64, video_height: i64, scale: f64) ?WindowSize {
    if (video_width <= 0 or video_height <= 0) return null;
    if (!std.math.isFinite(scale) or scale <= 0) return null;
    const width = @as(f64, @floatFromInt(video_width)) * scale;
    const height = @as(f64, @floatFromInt(video_height)) * scale;
    const max_value: f64 = @floatFromInt(std.math.maxInt(c_int));
    if (!std.math.isFinite(width) or !std.math.isFinite(height)) return null;
    if (width > max_value or height > max_value) return null;
    return .{
        .width = @max(1, @as(c_int, @intFromFloat(@round(width)))),
        .height = @max(1, @as(c_int, @intFromFloat(@round(height)))),
    };
}

test "window scale maps video dimensions to window size" {
    try std.testing.expectEqual(WindowSize{ .width = 640, .height = 360 }, scaledSize(640, 360, 1.0).?);
    try std.testing.expectEqual(WindowSize{ .width = 320, .height = 180 }, scaledSize(640, 360, 0.5).?);
    try std.testing.expectEqual(WindowSize{ .width = 1280, .height = 720 }, scaledSize(640, 360, 2.0).?);
    try std.testing.expectEqual(WindowSize{ .width = 1, .height = 1 }, scaledSize(1, 1, 0.001).?);
    try std.testing.expect(scaledSize(0, 360, 1.0) == null);
    try std.testing.expect(scaledSize(640, 360, std.math.nan(f64)) == null);
}
