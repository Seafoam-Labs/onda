// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const player = @import("../player/player.zig");

pub const SetError = error{InvalidValue};
pub const Allocator = std.mem.Allocator;

pub const SettingId = enum {
    playback_keep_open,
    playback_keep_open_pause,
    playback_start_paused,
    playback_shuffle,
    playback_hr_seek,
};

pub const ControlKind = enum { flag, choice };

pub const Choice = struct {
    value: [:0]const u8,
};

pub const Value = union(enum) {
    flag: bool,
    choice: [:0]const u8,
};

pub const OptionSpec = struct {
    id: SettingId,
    mpv_name: [:0]const u8,
    kind: ControlKind,
    choices: []const Choice = &.{},
    default: Value,
};

pub const KeepOpen = enum {
    no,
    yes,
    always,

    pub fn text(self: KeepOpen) [:0]const u8 {
        return switch (self) {
            .no => "no",
            .yes => "yes",
            .always => "always",
        };
    }
};

pub const HrSeek = enum {
    default,
    no,
    absolute,
    yes,
    always,

    pub fn text(self: HrSeek) [:0]const u8 {
        return switch (self) {
            .default => "default",
            .no => "no",
            .absolute => "absolute",
            .yes => "yes",
            .always => "always",
        };
    }
};

pub fn parseKeepOpen(text: []const u8) ?KeepOpen {
    if (std.mem.eql(u8, text, "no")) return .no;
    if (std.mem.eql(u8, text, "yes")) return .yes;
    if (std.mem.eql(u8, text, "always")) return .always;
    return null;
}

pub fn parseHrSeek(text: []const u8) ?HrSeek {
    if (std.mem.eql(u8, text, "default")) return .default;
    if (std.mem.eql(u8, text, "no")) return .no;
    if (std.mem.eql(u8, text, "absolute")) return .absolute;
    if (std.mem.eql(u8, text, "yes")) return .yes;
    if (std.mem.eql(u8, text, "always")) return .always;
    return null;
}

pub const MpvOption = struct {
    name: [:0]const u8,
    value: [:0]const u8,
};

const keep_open_choices = [_]Choice{
    .{ .value = "no" },
    .{ .value = "yes" },
    .{ .value = "always" },
};

const hr_seek_choices = [_]Choice{
    .{ .value = "default" },
    .{ .value = "absolute" },
    .{ .value = "yes" },
    .{ .value = "always" },
    .{ .value = "no" },
};

pub const playback_specs = [_]OptionSpec{
    .{
        .id = .playback_keep_open,
        .mpv_name = "keep-open",
        .kind = .choice,
        .choices = &keep_open_choices,
        .default = .{ .choice = "no" },
    },
    .{
        .id = .playback_keep_open_pause,
        .mpv_name = "keep-open-pause",
        .kind = .flag,
        .default = .{ .flag = true },
    },
    .{
        .id = .playback_start_paused,
        .mpv_name = "pause",
        .kind = .flag,
        .default = .{ .flag = false },
    },
    .{
        .id = .playback_shuffle,
        .mpv_name = "shuffle",
        .kind = .flag,
        .default = .{ .flag = false },
    },
    .{
        .id = .playback_hr_seek,
        .mpv_name = "hr-seek",
        .kind = .choice,
        .choices = &hr_seek_choices,
        .default = .{ .choice = "default" },
    },
};

pub const Playback = struct {
    keep_open: ?KeepOpen = null,
    keep_open_pause: ?bool = null,
    start_paused: ?bool = null,
    shuffle: ?bool = null,
    hr_seek: ?HrSeek = null,

    pub fn isEmpty(self: *const Playback) bool {
        return self.keep_open == null and
            self.keep_open_pause == null and
            self.start_paused == null and
            self.shuffle == null and
            self.hr_seek == null;
    }

    pub fn getValue(self: *const Playback, id: SettingId) ?Value {
        return switch (id) {
            .playback_keep_open => if (self.keep_open) |value| .{ .choice = value.text() } else null,
            .playback_keep_open_pause => if (self.keep_open_pause) |value| .{ .flag = value } else null,
            .playback_start_paused => if (self.start_paused) |value| .{ .flag = value } else null,
            .playback_shuffle => if (self.shuffle) |value| .{ .flag = value } else null,
            .playback_hr_seek => if (self.hr_seek) |value| .{ .choice = value.text() } else null,
        };
    }

    pub fn setValue(self: *Playback, id: SettingId, value: Value) SetError!void {
        switch (id) {
            .playback_keep_open => {
                self.keep_open = parseKeepOpen(try choiceText(value)) orelse return error.InvalidValue;
            },
            .playback_keep_open_pause => {
                self.keep_open_pause = try flagValue(value);
            },
            .playback_start_paused => {
                self.start_paused = try flagValue(value);
            },
            .playback_shuffle => {
                self.shuffle = try flagValue(value);
            },
            .playback_hr_seek => {
                self.hr_seek = parseHrSeek(try choiceText(value)) orelse return error.InvalidValue;
            },
        }
    }

    pub fn appendOptions(self: *const Playback, allocator: Allocator, out: *std.ArrayList(MpvOption)) Allocator.Error!void {
        if (self.keep_open) |value| {
            try out.append(allocator, .{ .name = "keep-open", .value = value.text() });
        }
        if (self.keep_open_pause) |value| {
            try out.append(allocator, .{ .name = "keep-open-pause", .value = boolText(value) });
        }
        if (self.start_paused) |value| {
            try out.append(allocator, .{ .name = "pause", .value = boolText(value) });
        }
        if (self.shuffle) |value| {
            try out.append(allocator, .{ .name = "shuffle", .value = boolText(value) });
        }
        if (self.hr_seek) |value| {
            try out.append(allocator, .{ .name = "hr-seek", .value = value.text() });
        }
    }

    pub fn definesOption(self: *const Playback, name: []const u8) bool {
        for (playback_specs) |spec| {
            if (self.getValue(spec.id) != null and std.mem.eql(u8, spec.mpv_name, name)) return true;
        }
        return false;
    }
};

fn choiceText(value: Value) SetError![:0]const u8 {
    return switch (value) {
        .choice => |text| text,
        .flag => error.InvalidValue,
    };
}

fn flagValue(value: Value) SetError!bool {
    return switch (value) {
        .flag => |enabled| enabled,
        .choice => error.InvalidValue,
    };
}

fn boolText(value: bool) [:0]const u8 {
    return if (value) "yes" else "no";
}

pub fn mpvValue(value: Value) [:0]const u8 {
    return switch (value) {
        .flag => |enabled| boolText(enabled),
        .choice => |text| text,
    };
}

pub fn valueEql(a: Value, b: Value) bool {
    return switch (a) {
        .flag => |left| switch (b) {
            .flag => |right| left == right,
            .choice => false,
        },
        .choice => |left| switch (b) {
            .choice => |right| std.mem.eql(u8, left, right),
            .flag => false,
        },
    };
}

pub fn shouldPersistValue(
    effective: Value,
    current: Value,
    default_value: Value,
    had_override: bool,
    reset_pending: bool,
) bool {
    if (reset_pending and valueEql(current, default_value)) return false;
    return had_override or !valueEql(current, effective);
}

pub fn parseFlagText(raw: []const u8) ?bool {
    const text = std.mem.trim(u8, raw, " \t\r\n");
    if (std.ascii.eqlIgnoreCase(text, "yes") or std.ascii.eqlIgnoreCase(text, "true") or std.mem.eql(u8, text, "1")) return true;
    if (std.ascii.eqlIgnoreCase(text, "no") or std.ascii.eqlIgnoreCase(text, "false") or std.mem.eql(u8, text, "0")) return false;
    return null;
}

pub fn parseEffective(spec: *const OptionSpec, raw: []const u8) ?Value {
    return switch (spec.kind) {
        .flag => if (parseFlagText(raw)) |enabled| .{ .flag = enabled } else null,
        .choice => blk: {
            const text = std.mem.trim(u8, raw, " \t\r\n");
            for (spec.choices) |choice| {
                if (std.mem.eql(u8, choice.value, text)) break :blk .{ .choice = choice.value };
            }
            break :blk null;
        },
    };
}

pub fn loadEffectivePlayback(allocator: Allocator, player_ref: *player.Player) Playback {
    var result: Playback = .{};
    for (&playback_specs) |*spec| {
        switch (spec.kind) {
            .flag => {
                const enabled = player_ref.getPropertyFlag(spec.mpv_name) catch null orelse continue;
                result.setValue(spec.id, .{ .flag = enabled }) catch continue;
            },
            .choice => {
                const raw = player_ref.getPropertyString(spec.mpv_name) catch null orelse continue;
                defer allocator.free(raw);
                const value = parseEffective(spec, raw) orelse continue;
                result.setValue(spec.id, value) catch continue;
            },
        }
    }
    return result;
}

pub fn defaultMpvValueForOption(name: []const u8) ?[:0]const u8 {
    for (playback_specs) |spec| {
        if (std.mem.eql(u8, spec.mpv_name, name)) return mpvValue(spec.default);
    }
    return null;
}

test "playback catalog maps typed values to mpv options" {
    const allocator = std.testing.allocator;
    var playback: Playback = .{};
    try playback.setValue(.playback_keep_open, .{ .choice = "always" });
    try playback.setValue(.playback_keep_open_pause, .{ .flag = false });
    try playback.setValue(.playback_start_paused, .{ .flag = true });
    try playback.setValue(.playback_shuffle, .{ .flag = true });
    try playback.setValue(.playback_hr_seek, .{ .choice = "absolute" });

    var options: std.ArrayList(MpvOption) = .empty;
    defer options.deinit(allocator);
    try playback.appendOptions(allocator, &options);
    try std.testing.expectEqual(@as(usize, 5), options.items.len);
    try std.testing.expectEqualStrings("keep-open", options.items[0].name);
    try std.testing.expectEqualStrings("always", options.items[0].value);
    try std.testing.expectEqualStrings("keep-open-pause", options.items[1].name);
    try std.testing.expectEqualStrings("no", options.items[1].value);
    try std.testing.expectEqualStrings("pause", options.items[2].name);
    try std.testing.expectEqualStrings("yes", options.items[2].value);
    try std.testing.expectEqualStrings("shuffle", options.items[3].name);
    try std.testing.expectEqualStrings("yes", options.items[3].value);
    try std.testing.expectEqualStrings("hr-seek", options.items[4].name);
    try std.testing.expectEqualStrings("absolute", options.items[4].value);

    try std.testing.expect(playback.definesOption("keep-open"));
    try std.testing.expect(playback.definesOption("hr-seek"));
    try std.testing.expect(!playback.definesOption("video-sync"));
    try std.testing.expectEqualStrings("no", defaultMpvValueForOption("keep-open").?);
    try std.testing.expectEqualStrings("yes", defaultMpvValueForOption("keep-open-pause").?);
    try std.testing.expect(defaultMpvValueForOption("unknown") == null);
    try std.testing.expect(!playback.isEmpty());
}

test "playback catalog validates value kinds and choices" {
    var playback: Playback = .{};
    try std.testing.expectError(error.InvalidValue, playback.setValue(.playback_keep_open, .{ .flag = true }));
    try std.testing.expectError(error.InvalidValue, playback.setValue(.playback_keep_open, .{ .choice = "maybe" }));
    try std.testing.expectError(error.InvalidValue, playback.setValue(.playback_keep_open_pause, .{ .choice = "yes" }));
    try std.testing.expectError(error.InvalidValue, playback.setValue(.playback_hr_seek, .{ .choice = "sometimes" }));
    try playback.setValue(.playback_hr_seek, .{ .choice = "always" });
    try std.testing.expectEqual(HrSeek.always, playback.hr_seek.?);
}

test "playback effective values parse flags and choices" {
    const flag_spec = playback_specs[1];
    try std.testing.expectEqual(Value{ .flag = true }, parseEffective(&flag_spec, "yes").?);
    try std.testing.expectEqual(Value{ .flag = false }, parseEffective(&flag_spec, "no").?);
    try std.testing.expect(parseEffective(&flag_spec, "maybe") == null);

    const choice_spec = playback_specs[4];
    try std.testing.expectEqual(Value{ .choice = "absolute" }, parseEffective(&choice_spec, " absolute \n").?);
    try std.testing.expect(parseEffective(&choice_spec, "sometimes") == null);

    try std.testing.expect(valueEql(.{ .flag = true }, .{ .flag = true }));
    try std.testing.expect(!valueEql(.{ .flag = true }, .{ .flag = false }));
    try std.testing.expect(valueEql(.{ .choice = "yes" }, .{ .choice = "yes" }));
    try std.testing.expect(!valueEql(.{ .choice = "yes" }, .{ .choice = "no" }));
    try std.testing.expect(!valueEql(.{ .flag = true }, .{ .choice = "yes" }));
}

test "override persistence only writes changed or existing overrides" {
    const default = Value{ .flag = false };
    const effective = Value{ .flag = false };
    const changed = Value{ .flag = true };

    try std.testing.expect(!shouldPersistValue(effective, effective, default, false, false));
    try std.testing.expect(shouldPersistValue(effective, changed, default, false, false));
    try std.testing.expect(shouldPersistValue(effective, effective, default, true, false));
    try std.testing.expect(!shouldPersistValue(effective, default, default, true, true));
    try std.testing.expect(shouldPersistValue(effective, changed, default, true, true));
}
