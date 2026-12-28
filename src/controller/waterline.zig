// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");

pub const wavelength: f64 = 46;
pub const amplitude: f64 = 4;
const lead_in: f64 = 70;
const ripple: f64 = 26;
const speed: f64 = 5;
const settle: f64 = 0.002;

/// Moves `from` towards `to` at a rate that does not depend on the frame rate.
pub fn ease(from: f64, to: f64, seconds: f64, rate: f64) f64 {
    const next = to + (from - to) * @exp(-@max(0, seconds) * rate);
    return if (@abs(next - to) < settle) to else next;
}

pub const Wave = struct {
    /// 0 is a flat line, 1 the full wave.
    amount: f64 = 0,
    phase: f64 = 0,

    pub fn step(self: *Wave, target: f64, seconds: f64) void {
        self.amount = ease(self.amount, target, seconds, 9);
        self.phase = @mod(self.phase + @max(0, seconds) * speed, std.math.tau);
    }

    /// Vertical offset at `x`. The wave grows from the left edge and dies out
    /// just past `head`, the playback position.
    pub fn offset(self: Wave, x: f64, head: f64) f64 {
        if (self.amount == 0) return 0;
        const grow = @min(1, @max(0, x) / lead_in);
        const fade = if (x > head) @exp((head - x) / ripple) else 1;
        return @sin(x / wavelength * std.math.tau - self.phase) * amplitude * self.amount * grow * fade;
    }
};

/// Height of the idle line, or as low as the content below it needs.
pub fn idleLine(height: f64, content: f64) f64 {
    return @floor(@max(0, @min(height * 0.6, height - content)));
}

/// Subtitle margin that clears `strip`. mpv counts margins in 1/720 of the
/// window height.
pub fn subtitleOffset(strip: f64, height: f64) i64 {
    if (height <= 0) return 0;
    return @intFromFloat(@round(strip * 720 / height));
}

test "subtitle offset scales with the window" {
    try std.testing.expectEqual(@as(i64, 62), subtitleOffset(62, 720));
    try std.testing.expectEqual(@as(i64, 124), subtitleOffset(62, 360));
    try std.testing.expectEqual(@as(i64, 0), subtitleOffset(62, 0));
}

/// How far to raise subtitles to clear `strip`, in whole percent of the window height.
pub fn subtitleShift(strip: f64, height: f64) f64 {
    if (height <= 0) return 0;
    return @min(@ceil(strip * 100 / height), 100);
}

test "subtitle shift scales with the window" {
    try std.testing.expectEqual(@as(f64, 9), subtitleShift(62, 720));
    try std.testing.expectEqual(@as(f64, 18), subtitleShift(62, 360));
    try std.testing.expectEqual(@as(f64, 100), subtitleShift(62, 50));
    try std.testing.expectEqual(@as(f64, 0), subtitleShift(62, 0));
}

test "ease settles on the target and ignores negative time" {
    try std.testing.expectEqual(@as(f64, 1), ease(1, 0, -1, 9));
    try std.testing.expectEqual(@as(f64, 0), ease(1, 0, 10, 9));
    const once = ease(1, 0, 0.1, 9);
    const twice = ease(ease(1, 0, 0.05, 9), 0, 0.05, 9);
    try std.testing.expectApproxEqAbs(once, twice, 1e-9);
}

test "wave is flat until it is raised" {
    var wave: Wave = .{};
    try std.testing.expectEqual(@as(f64, 0), wave.offset(200, 400));
    wave.step(1, 10);
    try std.testing.expectEqual(@as(f64, 1), wave.amount);
    var highest: f64 = 0;
    var x: f64 = 0;
    while (x < 1000) : (x += 1) highest = @max(highest, @abs(wave.offset(x, 1000)));
    try std.testing.expect(highest > amplitude * 0.95 and highest <= amplitude);
    wave.step(0, 10);
    try std.testing.expectEqual(@as(f64, 0), wave.offset(200, 400));
}

test "wave starts at the left edge and dies out past the position" {
    const wave: Wave = .{ .amount = 1, .phase = 1 };
    try std.testing.expectEqual(@as(f64, 0), wave.offset(0, 400));
    var x: f64 = 600;
    while (x < 1000) : (x += 1) try std.testing.expect(@abs(wave.offset(x, 400)) < 0.01);
}

test "idle line leaves room for its content" {
    try std.testing.expectEqual(@as(f64, 360), idleLine(600, 200));
    try std.testing.expectEqual(@as(f64, 100), idleLine(300, 200));
    try std.testing.expectEqual(@as(f64, 0), idleLine(100, 200));
}
