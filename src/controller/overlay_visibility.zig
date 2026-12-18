// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");

pub const default_idle_timeout_ms: i64 = 2500;

pub const Visibility = struct {
    visible: bool = true,
    pointer_over_controls: bool = false,
    last_activity_ms: i64 = 0,
    idle_timeout_ms: i64 = default_idle_timeout_ms,

    pub fn init(now_ms: i64, idle_timeout_ms: i64) Visibility {
        return .{
            .visible = true,
            .last_activity_ms = now_ms,
            .idle_timeout_ms = @max(1, idle_timeout_ms),
        };
    }

    pub fn activity(self: *Visibility, now_ms: i64) bool {
        self.last_activity_ms = now_ms;
        if (self.visible) return false;
        self.visible = true;
        return true;
    }

    pub fn setPointerOverControls(self: *Visibility, over: bool, now_ms: i64) bool {
        self.pointer_over_controls = over;
        self.last_activity_ms = now_ms;
        if (!over or self.visible) return false;
        self.visible = true;
        return true;
    }

    pub fn tick(self: *Visibility, now_ms: i64, hold_visible: bool) bool {
        if (!self.visible) return false;
        if (self.pointer_over_controls or hold_visible) {
            if (now_ms > self.last_activity_ms) self.last_activity_ms = now_ms;
            return false;
        }
        if (now_ms < self.last_activity_ms) {
            self.last_activity_ms = now_ms;
            return false;
        }
        if (now_ms - self.last_activity_ms < self.idle_timeout_ms) return false;
        self.visible = false;
        return true;
    }
};

test "overlay visibility hides after idle and restores on activity" {
    var state = Visibility.init(1000, 2500);
    try std.testing.expect(state.visible);
    try std.testing.expect(!state.tick(3499, false));
    try std.testing.expect(state.visible);
    try std.testing.expect(state.tick(3500, false));
    try std.testing.expect(!state.visible);
    try std.testing.expect(!state.tick(4000, false));
    try std.testing.expect(state.activity(4100));
    try std.testing.expect(state.visible);
    try std.testing.expect(!state.activity(4200));
}

test "overlay visibility stays visible over controls and during interaction" {
    var state = Visibility.init(0, 1000);
    try std.testing.expect(!state.setPointerOverControls(true, 100));
    try std.testing.expect(!state.tick(5000, false));
    try std.testing.expect(state.visible);
    try std.testing.expect(!state.setPointerOverControls(false, 5100));
    try std.testing.expect(!state.tick(5500, false));
    try std.testing.expect(state.visible);
    try std.testing.expect(state.tick(6100, false));
    try std.testing.expect(!state.visible);

    var dragging = Visibility.init(0, 1000);
    try std.testing.expect(!dragging.tick(5000, true));
    try std.testing.expect(dragging.visible);
    try std.testing.expect(!dragging.tick(5100, false));
    try std.testing.expect(dragging.tick(6100, false));
}

test "overlay visibility handles clock moving backwards safely" {
    var state = Visibility.init(5000, 1000);
    try std.testing.expect(!state.tick(4000, false));
    try std.testing.expect(state.visible);
    try std.testing.expect(!state.tick(4999, false));
    try std.testing.expect(state.tick(6000, false));
}
