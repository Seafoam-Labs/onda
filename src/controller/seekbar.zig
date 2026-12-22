// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");

pub const throttle_ms: i64 = 50;
pub const tick_poll_ms: i64 = 16;

pub fn formatTime(buffer: []u8, seconds: f64) ?[:0]const u8 {
    if (!std.math.isFinite(seconds) or seconds < 0 or buffer.len < 2) return null;
    const max_u64: f64 = @floatFromInt(std.math.maxInt(u64));
    if (seconds >= max_u64) return null;
    const total: u64 = @intFromFloat(@floor(seconds));
    const hours = total / 3600;
    const minutes = (total % 3600) / 60;
    const secs = total % 60;
    const writable = buffer[0 .. buffer.len - 1];
    const written = if (hours > 0)
        std.fmt.bufPrint(writable, "{d:0>2}:{d:0>2}:{d:0>2}", .{ hours, minutes, secs }) catch return null
    else
        std.fmt.bufPrint(writable, "{d:0>2}:{d:0>2}", .{ minutes, secs }) catch return null;
    writable[written.len] = 0;
    return writable[0..written.len :0];
}

pub const View = struct {
    enabled: bool = false,
    dragging: bool = false,
    fraction: f64 = 0,
    time_pos: ?f64 = null,
    duration: ?f64 = null,
    eof_reached: bool = false,
};

pub const Seekbar = struct {
    time_pos: ?f64 = null,
    duration: ?f64 = null,
    seekable: bool = false,
    eof_reached: bool = false,
    dragging: bool = false,
    drag_fraction: f64 = 0,
    display_enabled: bool = false,
    display_dragging: bool = false,
    display_fraction: f64 = 0,
    display_time: ?f64 = null,
    display_duration: ?f64 = null,
    display_eof: bool = false,
    last_publish_ms: ?i64 = null,
    pending_update: bool = false,

    fn validDuration(duration: ?f64) bool {
        const value = duration orelse return false;
        return std.math.isFinite(value) and value > 0;
    }

    pub fn isEnabled(self: Seekbar) bool {
        return self.seekable and validDuration(self.duration);
    }

    fn clampFraction(value: f64) f64 {
        if (!std.math.isFinite(value)) return 0;
        return @max(0, @min(1, value));
    }

    fn fractionFor(time_pos: ?f64, duration: ?f64) f64 {
        const position = time_pos orelse return 0;
        const total = duration orelse return 0;
        if (!std.math.isFinite(position) or !validDuration(total)) return 0;
        return clampFraction(position / total);
    }

    pub fn timeForFraction(self: Seekbar, fraction: f64) ?f64 {
        if (!validDuration(self.duration)) return null;
        return clampFraction(fraction) * self.duration.?;
    }

    pub fn view(self: Seekbar) View {
        return .{
            .enabled = self.display_enabled,
            .dragging = self.display_dragging,
            .fraction = self.display_fraction,
            .time_pos = self.display_time,
            .duration = self.display_duration,
            .eof_reached = self.display_eof,
        };
    }

    fn sameView(a: View, b: View) bool {
        return a.enabled == b.enabled and
            a.dragging == b.dragging and
            a.fraction == b.fraction and
            a.time_pos == b.time_pos and
            a.duration == b.duration and
            a.eof_reached == b.eof_reached;
    }

    fn candidate(self: Seekbar) View {
        if (!self.isEnabled()) {
            return .{ .enabled = false, .dragging = false, .fraction = 0 };
        }
        if (self.dragging) {
            const fraction = clampFraction(self.drag_fraction);
            return .{
                .enabled = true,
                .dragging = true,
                .fraction = fraction,
                .time_pos = self.timeForFraction(fraction),
                .duration = self.duration,
                .eof_reached = self.eof_reached,
            };
        }
        const fraction = fractionFor(self.time_pos, self.duration);
        const total = self.duration.?;
        const time = if (self.time_pos) |value|
            if (std.math.isFinite(value)) @max(0, @min(total, value)) else null
        else
            null;
        return .{
            .enabled = true,
            .dragging = false,
            .fraction = fraction,
            .time_pos = time,
            .duration = self.duration,
            .eof_reached = self.eof_reached,
        };
    }

    fn applyView(self: *Seekbar, next: View) void {
        self.display_enabled = next.enabled;
        self.display_dragging = next.dragging;
        self.display_fraction = next.fraction;
        self.display_time = next.time_pos;
        self.display_duration = next.duration;
        self.display_eof = next.eof_reached;
    }

    fn due(last_ms: ?i64, now_ms: i64) bool {
        const last = last_ms orelse return true;
        return now_ms < last or now_ms - last >= throttle_ms;
    }

    fn publish(self: *Seekbar, next: View, now_ms: i64) bool {
        self.applyView(next);
        self.last_publish_ms = now_ms;
        self.pending_update = false;
        return true;
    }

    pub fn sync(self: *Seekbar, time_pos: ?f64, duration: ?f64, seekable: bool, eof_reached: bool, now_ms: i64) bool {
        self.time_pos = time_pos;
        self.duration = duration;
        self.seekable = seekable;
        self.eof_reached = eof_reached;
        if (!self.isEnabled()) {
            self.dragging = false;
            self.drag_fraction = 0;
            self.pending_update = false;
        }
        const next = self.candidate();
        const current = self.view();
        if (sameView(current, next)) {
            self.pending_update = false;
            return false;
        }
        const immediate = current.enabled != next.enabled or
            current.dragging != next.dragging or
            current.duration != next.duration or
            current.eof_reached != next.eof_reached;
        if (immediate or due(self.last_publish_ms, now_ms)) return self.publish(next, now_ms);
        self.pending_update = true;
        return false;
    }

    pub fn tick(self: *Seekbar, now_ms: i64) bool {
        if (!self.pending_update or self.dragging or !self.isEnabled()) return false;
        const next = self.candidate();
        if (sameView(self.view(), next)) {
            self.pending_update = false;
            return false;
        }
        if (!due(self.last_publish_ms, now_ms)) return false;
        return self.publish(next, now_ms);
    }

    pub fn beginDrag(self: *Seekbar) bool {
        if (!self.isEnabled()) return false;
        self.dragging = true;
        self.pending_update = false;
        self.drag_fraction = fractionFor(self.time_pos, self.duration);
        const next = self.candidate();
        self.applyView(next);
        return true;
    }

    pub fn dragTo(self: *Seekbar, fraction: f64) void {
        if (!self.dragging or !self.isEnabled()) return;
        self.drag_fraction = clampFraction(fraction);
        const next = self.candidate();
        self.applyView(next);
    }

    pub fn endDrag(self: *Seekbar) ?f64 {
        if (!self.dragging) return null;
        const fraction = clampFraction(self.drag_fraction);
        self.dragging = false;
        self.drag_fraction = 0;
        self.pending_update = false;
        self.last_publish_ms = null;
        self.display_dragging = false;
        if (!self.isEnabled()) return null;
        self.display_fraction = fraction;
        self.display_time = self.timeForFraction(fraction);
        self.display_duration = self.duration;
        self.display_eof = self.eof_reached;
        return fraction;
    }

    pub fn cancelDrag(self: *Seekbar) void {
        if (!self.dragging) return;
        self.dragging = false;
        self.drag_fraction = 0;
        self.pending_update = false;
        self.last_publish_ms = null;
        self.applyView(self.candidate());
    }
};

test "time formatting handles minutes, hours and invalid values" {
    var buffer: [16]u8 = undefined;
    try std.testing.expectEqualStrings("00:00", formatTime(&buffer, 0).?);
    try std.testing.expectEqualStrings("01:05", formatTime(&buffer, 65.9).?);
    try std.testing.expectEqualStrings("01:01:01", formatTime(&buffer, 3661).?);
    try std.testing.expect(formatTime(&buffer, -1) == null);
    try std.testing.expect(formatTime(&buffer, std.math.nan(f64)) == null);
    try std.testing.expect(formatTime(&buffer, 1.0e30) == null);
}

test "seekbar enables only for seekable known positive duration" {
    var bar: Seekbar = .{};
    try std.testing.expect(!bar.sync(0, null, true, false, 0));
    try std.testing.expect(!bar.isEnabled());
    try std.testing.expect(!bar.sync(0, 0, true, false, 0));
    try std.testing.expect(!bar.sync(0, 30, false, false, 0));
    try std.testing.expect(!bar.isEnabled());
    try std.testing.expect(bar.sync(0, 30, true, false, 0));
    try std.testing.expect(bar.isEnabled());
    const view = bar.view();
    try std.testing.expect(view.enabled);
    try std.testing.expectEqual(@as(?f64, 30), view.duration);
}

test "seekbar throttles time-pos updates while publishing range changes" {
    var bar: Seekbar = .{};
    try std.testing.expect(bar.sync(0, 30, true, false, 0));
    try std.testing.expect(!bar.sync(1, 30, true, false, 20));
    try std.testing.expectEqual(@as(f64, 0), bar.view().fraction);
    try std.testing.expect(!bar.tick(49));
    try std.testing.expect(bar.tick(50));
    try std.testing.expectEqual(@as(f64, 1.0 / 30.0), bar.view().fraction);
    try std.testing.expect(!bar.tick(70));
    try std.testing.expect(!bar.sync(2, 30, true, false, 70));
    try std.testing.expect(!bar.tick(99));
    try std.testing.expect(bar.tick(100));
    try std.testing.expectEqual(@as(f64, 2.0 / 30.0), bar.view().fraction);
    try std.testing.expect(bar.sync(2, 40, true, false, 120));
    try std.testing.expectEqual(@as(?f64, 40), bar.view().duration);
}

test "seekbar drag latch suppresses observed updates and returns release fraction" {
    var bar: Seekbar = .{};
    _ = bar.sync(3, 30, true, false, 0);
    try std.testing.expect(bar.beginDrag());
    bar.dragTo(0.25);
    try std.testing.expectEqual(@as(f64, 0.25), bar.view().fraction);
    try std.testing.expectEqual(@as(?f64, 7.5), bar.view().time_pos);
    try std.testing.expect(!bar.sync(15, 30, true, false, 500));
    try std.testing.expectEqual(@as(f64, 0.25), bar.view().fraction);
    try std.testing.expectEqual(@as(?f64, 0.25), bar.endDrag());
    try std.testing.expect(!bar.view().dragging);
    try std.testing.expect(bar.sync(15, 30, true, false, 600));
    try std.testing.expectEqual(@as(f64, 0.5), bar.view().fraction);
    try std.testing.expectEqual(@as(?f64, 15.0), bar.timeForFraction(0.5));
    try std.testing.expect(bar.endDrag() == null);
}

test "seekbar cancel drag reverts to the last observed position" {
    var bar: Seekbar = .{};
    _ = bar.sync(3, 30, true, false, 0);
    try std.testing.expect(bar.beginDrag());
    bar.dragTo(0.75);
    try std.testing.expectEqual(@as(f64, 0.75), bar.view().fraction);
    try std.testing.expect(!bar.sync(12, 30, true, false, 500));
    try std.testing.expectEqual(@as(f64, 0.75), bar.view().fraction);
    bar.cancelDrag();
    try std.testing.expect(!bar.view().dragging);
    try std.testing.expectEqual(@as(f64, 0.4), bar.view().fraction);
    try std.testing.expectEqual(@as(?f64, 12), bar.view().time_pos);
    try std.testing.expect(bar.endDrag() == null);
}

test "seekbar cancels drag when disabled and reflects EOF" {
    var bar: Seekbar = .{};
    _ = bar.sync(30, 30, true, true, 0);
    try std.testing.expect(bar.view().enabled);
    try std.testing.expect(bar.view().eof_reached);
    try std.testing.expectEqual(@as(f64, 1), bar.view().fraction);

    try std.testing.expect(bar.beginDrag());
    bar.dragTo(0.25);
    try std.testing.expect(bar.sync(10, 30, false, false, 100));
    try std.testing.expect(!bar.view().enabled);
    try std.testing.expect(!bar.view().dragging);
    try std.testing.expectEqual(@as(f64, 0), bar.view().fraction);
    try std.testing.expect(bar.endDrag() == null);
}
