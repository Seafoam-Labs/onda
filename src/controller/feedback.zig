// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const tracks = @import("tracks.zig");

pub const TrackChange = struct {
    kind: tracks.Kind,
    id: ?i64,
};

pub const Event = union(enum) {
    volume: f64,
    mute: bool,
    pause: bool,
    speed: f64,
    track: TrackChange,
};

pub const Snapshot = struct {
    pause: bool = false,
    volume: ?f64 = null,
    mute: bool = false,
    speed: ?f64 = null,
    loading: bool = false,
    idle_active: bool = false,
    eof_reached: bool = false,
    audio_selected: ?i64 = null,
    sub_selected: ?i64 = null,
};

pub const Feedback = struct {
    initialized: bool = false,
    pause: bool = false,
    volume: ?f64 = null,
    mute: bool = false,
    speed: ?f64 = null,
    audio_selected: ?i64 = null,
    sub_selected: ?i64 = null,
    suppress_tracks: bool = true,

    pub fn resetBaseline(self: *Feedback, snapshot: Snapshot) void {
        self.initialized = true;
        self.pause = snapshot.pause;
        self.volume = snapshot.volume;
        self.mute = snapshot.mute;
        self.speed = snapshot.speed;
        self.audio_selected = snapshot.audio_selected;
        self.sub_selected = snapshot.sub_selected;
    }

    pub fn beginLoad(self: *Feedback, snapshot: Snapshot) void {
        self.resetBaseline(snapshot);
        self.suppress_tracks = true;
    }

    pub fn finishLoad(self: *Feedback, snapshot: Snapshot) void {
        self.resetBaseline(snapshot);
        self.suppress_tracks = false;
    }

    pub fn endFile(self: *Feedback, snapshot: Snapshot) void {
        self.resetBaseline(snapshot);
        self.suppress_tracks = true;
    }

    fn floatChanged(old: ?f64, new: ?f64) bool {
        const previous = old orelse return false;
        const current = new orelse return false;
        if (!std.math.isFinite(previous) or !std.math.isFinite(current)) return false;
        return @abs(previous - current) > 0.0001;
    }

    pub fn observeProperty(self: *Feedback, name: []const u8, snapshot: Snapshot) ?Event {
        if (!self.initialized) {
            self.resetBaseline(snapshot);
            return null;
        }

        if (std.mem.eql(u8, name, "pause")) {
            const changed = snapshot.pause != self.pause;
            self.pause = snapshot.pause;
            if (changed and !snapshot.loading and !snapshot.idle_active) return .{ .pause = snapshot.pause };
            return null;
        }
        if (std.mem.eql(u8, name, "volume")) {
            const changed = floatChanged(self.volume, snapshot.volume);
            self.volume = snapshot.volume;
            if (changed) return .{ .volume = snapshot.volume.? };
            return null;
        }
        if (std.mem.eql(u8, name, "mute")) {
            const changed = snapshot.mute != self.mute;
            self.mute = snapshot.mute;
            if (changed) return .{ .mute = snapshot.mute };
            return null;
        }
        if (std.mem.eql(u8, name, "speed")) {
            const changed = floatChanged(self.speed, snapshot.speed);
            self.speed = snapshot.speed;
            if (changed) return .{ .speed = snapshot.speed.? };
            return null;
        }
        if (std.mem.eql(u8, name, "track-list")) {
            const audio_changed = snapshot.audio_selected != self.audio_selected;
            const sub_changed = snapshot.sub_selected != self.sub_selected;
            self.audio_selected = snapshot.audio_selected;
            self.sub_selected = snapshot.sub_selected;
            if (snapshot.loading or snapshot.idle_active or snapshot.eof_reached or self.suppress_tracks) return null;
            if (audio_changed) return .{ .track = .{ .kind = .audio, .id = snapshot.audio_selected } };
            if (sub_changed) return .{ .track = .{ .kind = .sub, .id = snapshot.sub_selected } };
            return null;
        }
        return null;
    }
};

fn testSnapshot() Snapshot {
    return .{
        .pause = false,
        .volume = 100,
        .mute = false,
        .speed = 1,
        .audio_selected = 1,
        .sub_selected = null,
    };
}

test "feedback emits events only for changed player properties" {
    var feedback: Feedback = .{};
    try std.testing.expect(feedback.observeProperty("volume", testSnapshot()) == null);
    try std.testing.expect(feedback.observeProperty("volume", testSnapshot()) == null);

    var snapshot = testSnapshot();
    snapshot.volume = 55;
    const volume = feedback.observeProperty("volume", snapshot).?;
    try std.testing.expectEqual(@as(f64, 55), volume.volume);

    snapshot.mute = true;
    try std.testing.expect(feedback.observeProperty("mute", snapshot).?.mute);
    snapshot.pause = true;
    try std.testing.expect(feedback.observeProperty("pause", snapshot).?.pause);
    snapshot.speed = 1.5;
    try std.testing.expectEqual(@as(f64, 1.5), feedback.observeProperty("speed", snapshot).?.speed);

    snapshot.volume = null;
    try std.testing.expect(feedback.observeProperty("volume", snapshot) == null);
    snapshot.volume = 55;
    try std.testing.expect(feedback.observeProperty("volume", snapshot) == null);
}

test "feedback suppresses load and idle transitions for pause and tracks" {
    var feedback: Feedback = .{};
    var snapshot = testSnapshot();
    feedback.resetBaseline(snapshot);

    snapshot.loading = true;
    snapshot.pause = true;
    try std.testing.expect(feedback.observeProperty("pause", snapshot) == null);

    snapshot.loading = false;
    feedback.beginLoad(snapshot);
    snapshot.audio_selected = 2;
    try std.testing.expect(feedback.observeProperty("track-list", snapshot) == null);
    feedback.finishLoad(snapshot);

    snapshot.audio_selected = 3;
    const audio = feedback.observeProperty("track-list", snapshot).?;
    try std.testing.expectEqual(tracks.Kind.audio, audio.track.kind);
    try std.testing.expectEqual(@as(?i64, 3), audio.track.id);

    snapshot.sub_selected = 4;
    const sub = feedback.observeProperty("track-list", snapshot).?;
    try std.testing.expectEqual(tracks.Kind.sub, sub.track.kind);
    try std.testing.expectEqual(@as(?i64, 4), sub.track.id);

    snapshot.sub_selected = null;
    const off = feedback.observeProperty("track-list", snapshot).?;
    try std.testing.expectEqual(tracks.Kind.sub, off.track.kind);
    try std.testing.expect(off.track.id == null);

    snapshot.idle_active = true;
    snapshot.pause = false;
    try std.testing.expect(feedback.observeProperty("pause", snapshot) == null);
}

test "feedback suppresses track changes when a file ends or reaches EOF" {
    var feedback: Feedback = .{};
    var snapshot = testSnapshot();
    feedback.resetBaseline(snapshot);

    snapshot.eof_reached = true;
    feedback.endFile(snapshot);
    snapshot.audio_selected = null;
    snapshot.sub_selected = null;
    try std.testing.expect(feedback.observeProperty("track-list", snapshot) == null);

    snapshot.idle_active = true;
    try std.testing.expect(feedback.observeProperty("track-list", snapshot) == null);

    snapshot = testSnapshot();
    feedback.finishLoad(snapshot);
    feedback.endFile(snapshot);
    snapshot.audio_selected = null;
    try std.testing.expect(feedback.observeProperty("track-list", snapshot) == null);
}

test "feedback still reports an intentional track-off change while playing" {
    var feedback: Feedback = .{};
    var snapshot = testSnapshot();
    feedback.finishLoad(snapshot);

    snapshot.audio_selected = null;
    const event = feedback.observeProperty("track-list", snapshot).?;
    try std.testing.expectEqual(tracks.Kind.audio, event.track.kind);
    try std.testing.expect(event.track.id == null);
}

test "feedback baseline reset accepts unloaded tracks without events" {
    var feedback: Feedback = .{};
    feedback.resetBaseline(testSnapshot());
    var snapshot = testSnapshot();
    snapshot.volume = 80;
    snapshot.audio_selected = null;
    feedback.resetBaseline(snapshot);
    try std.testing.expect(feedback.observeProperty("volume", snapshot) == null);
    try std.testing.expect(feedback.observeProperty("track-list", snapshot) == null);
}
