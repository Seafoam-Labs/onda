// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");

pub const Policy = union(enum) {
    never,
    always,
    delay_ms: i64,
};

pub const Context = struct {
    fullscreen: bool = false,
    hold_visible: bool = false,
};

pub fn parsePolicy(value: ?[]const u8) Policy {
    const raw = value orelse return .never;
    const trimmed = std.mem.trim(u8, raw, " \t\r\n");
    if (std.mem.eql(u8, trimmed, "no")) return .never;
    if (std.mem.eql(u8, trimmed, "always")) return .always;
    const parsed = std.fmt.parseInt(i64, trimmed, 10) catch return .never;
    if (parsed == -1) return .never;
    if (parsed == -2) return .always;
    if (parsed < 0) return .never;
    return .{ .delay_ms = parsed };
}

pub const CursorAutohide = struct {
    policy: Policy = .never,
    fs_only: bool = false,
    visible: bool = true,
    last_activity_ms: i64 = 0,

    pub fn init(now_ms: i64, policy: Policy, fs_only: bool) CursorAutohide {
        return .{
            .policy = policy,
            .fs_only = fs_only,
            .visible = true,
            .last_activity_ms = now_ms,
        };
    }

    pub fn setPolicy(self: *CursorAutohide, policy: Policy) void {
        self.policy = policy;
    }

    pub fn setFsOnly(self: *CursorAutohide, fs_only: bool) void {
        self.fs_only = fs_only;
    }

    pub fn pointerActivity(self: *CursorAutohide, now_ms: i64) void {
        self.last_activity_ms = now_ms;
    }

    fn computeVisible(self: *const CursorAutohide, now_ms: i64, context: Context) bool {
        if (context.hold_visible) return true;
        if (self.fs_only and !context.fullscreen) return true;
        return switch (self.policy) {
            .never => true,
            .always => false,
            .delay_ms => |delay| blk: {
                if (delay <= 0) break :blk false;
                if (now_ms < self.last_activity_ms) break :blk true;
                break :blk now_ms - self.last_activity_ms < delay;
            },
        };
    }

    pub fn sync(self: *CursorAutohide, now_ms: i64, context: Context) bool {
        const next = self.computeVisible(now_ms, context);
        if (next == self.visible) return false;
        self.visible = next;
        return true;
    }
};

test "cursor autohide parses mpv policy values" {
    try std.testing.expectEqual(Policy.never, parsePolicy("no"));
    try std.testing.expectEqual(Policy.always, parsePolicy("always"));
    try std.testing.expectEqual(Policy.never, parsePolicy("-1"));
    try std.testing.expectEqual(Policy.always, parsePolicy("-2"));
    try std.testing.expectEqual(Policy{ .delay_ms = 0 }, parsePolicy("0"));
    try std.testing.expectEqual(Policy{ .delay_ms = 1500 }, parsePolicy(" 1500 \n"));
    try std.testing.expectEqual(Policy.never, parsePolicy(null));
    try std.testing.expectEqual(Policy.never, parsePolicy("bogus"));
    try std.testing.expectEqual(Policy.never, parsePolicy("-99"));
}

test "cursor autohide follows delay and pointer activity" {
    var cursor = CursorAutohide.init(1000, .{ .delay_ms = 1000 }, false);
    const context: Context = .{ .fullscreen = true };
    try std.testing.expect(cursor.visible);
    try std.testing.expect(!cursor.sync(1999, context));
    try std.testing.expect(cursor.sync(2000, context));
    try std.testing.expect(!cursor.visible);
    try std.testing.expect(!cursor.sync(2500, context));

    cursor.pointerActivity(2600);
    try std.testing.expect(cursor.sync(2600, context));
    try std.testing.expect(cursor.visible);
    try std.testing.expect(!cursor.sync(3599, context));
    try std.testing.expect(cursor.sync(3600, context));
    try std.testing.expect(!cursor.visible);

    cursor.pointerActivity(4000);
    try std.testing.expect(cursor.sync(3900, context));
    try std.testing.expect(cursor.visible);
}

test "cursor autohide handles never, always and fs-only policies" {
    const fullscreen: Context = .{ .fullscreen = true };
    const windowed: Context = .{ .fullscreen = false };

    var never = CursorAutohide.init(0, .never, false);
    try std.testing.expect(!never.sync(100000, fullscreen));
    try std.testing.expect(never.visible);

    var always = CursorAutohide.init(0, .always, false);
    try std.testing.expect(always.sync(0, fullscreen));
    try std.testing.expect(!always.visible);
    always.pointerActivity(10);
    try std.testing.expect(!always.sync(10, fullscreen));
    try std.testing.expect(!always.visible);

    var fs_only = CursorAutohide.init(0, .{ .delay_ms = 1000 }, true);
    try std.testing.expect(!fs_only.sync(100000, windowed));
    try std.testing.expect(fs_only.visible);
    try std.testing.expect(fs_only.sync(100000, fullscreen));
    try std.testing.expect(!fs_only.visible);
    try std.testing.expect(fs_only.sync(100000, windowed));
    try std.testing.expect(fs_only.visible);

    var zero = CursorAutohide.init(0, .{ .delay_ms = 0 }, false);
    try std.testing.expect(zero.sync(0, fullscreen));
    try std.testing.expect(!zero.visible);
    zero.pointerActivity(50);
    try std.testing.expect(!zero.sync(50, fullscreen));
    try std.testing.expect(!zero.visible);
}

test "cursor autohide keeps cursor visible over controls and respects policy updates" {
    var cursor = CursorAutohide.init(0, .always, false);
    const hold: Context = .{ .fullscreen = true, .hold_visible = true };
    try std.testing.expect(cursor.sync(0, .{ .fullscreen = true }));
    try std.testing.expect(!cursor.visible);
    try std.testing.expect(cursor.sync(0, hold));
    try std.testing.expect(cursor.visible);
    try std.testing.expect(cursor.sync(0, .{ .fullscreen = true }));
    try std.testing.expect(!cursor.visible);

    cursor.setPolicy(.never);
    try std.testing.expect(cursor.sync(0, .{ .fullscreen = true }));
    try std.testing.expect(cursor.visible);

    cursor.setPolicy(.{ .delay_ms = 500 });
    cursor.pointerActivity(100);
    try std.testing.expect(!cursor.sync(100, .{ .fullscreen = true }));
    try std.testing.expect(cursor.visible);
    try std.testing.expect(cursor.sync(600, .{ .fullscreen = true }));
    try std.testing.expect(!cursor.visible);

    cursor.setFsOnly(true);
    try std.testing.expect(cursor.sync(600, .{ .fullscreen = false }));
    try std.testing.expect(cursor.visible);
}
