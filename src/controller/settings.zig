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

    video_hwdec,
    video_deinterlace,
    video_rotate,
    video_interpolation,
    video_brightness,
    video_contrast,
    video_gamma,
    video_saturation,
    video_hue,
};

pub const ControlKind = enum { flag, choice, number };

pub const Choice = struct {
    value: [:0]const u8,
};

pub const Value = union(enum) {
    flag: bool,
    choice: [:0]const u8,
    number: f64,
};

pub const OptionSpec = struct {
    id: SettingId,
    mpv_name: [:0]const u8,
    kind: ControlKind,
    choices: []const Choice = &.{},
    min_value: f64 = 0,
    max_value: f64 = 0,
    step: f64 = 1,
    decimals: u8 = 0,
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

pub const Hwdec = enum {
    no,
    @"auto-safe",
    auto,
    @"auto-copy",

    pub fn text(self: Hwdec) [:0]const u8 {
        return switch (self) {
            .no => "no",
            .@"auto-safe" => "auto-safe",
            .auto => "auto",
            .@"auto-copy" => "auto-copy",
        };
    }
};

pub const Deinterlace = enum {
    no,
    auto,
    yes,

    pub fn text(self: Deinterlace) [:0]const u8 {
        return switch (self) {
            .no => "no",
            .auto => "auto",
            .yes => "yes",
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

pub fn parseHwdec(text: []const u8) ?Hwdec {
    if (std.mem.eql(u8, text, "no")) return .no;
    if (std.mem.eql(u8, text, "auto-safe")) return .@"auto-safe";
    if (std.mem.eql(u8, text, "auto")) return .auto;
    if (std.mem.eql(u8, text, "auto-copy")) return .@"auto-copy";
    return null;
}

pub fn parseDeinterlace(text: []const u8) ?Deinterlace {
    if (std.mem.eql(u8, text, "no")) return .no;
    if (std.mem.eql(u8, text, "auto")) return .auto;
    if (std.mem.eql(u8, text, "yes")) return .yes;
    return null;
}

pub fn parseVideoRotate(text: []const u8) ?u16 {
    if (std.mem.eql(u8, text, "0")) return 0;
    if (std.mem.eql(u8, text, "90")) return 90;
    if (std.mem.eql(u8, text, "180")) return 180;
    if (std.mem.eql(u8, text, "270")) return 270;
    return null;
}

pub fn validVideoRotate(degrees: u16) bool {
    return degrees == 0 or degrees == 90 or degrees == 180 or degrees == 270;
}

pub fn videoRotateText(degrees: u16) [:0]const u8 {
    return switch (degrees) {
        0 => "0",
        90 => "90",
        180 => "180",
        270 => "270",
        else => "0",
    };
}

pub const MpvOption = struct {
    name: [:0]const u8,
    value: [:0]u8,

    pub fn deinit(self: *MpvOption, allocator: Allocator) void {
        allocator.free(self.value);
        self.value = undefined;
    }
};

pub fn deinitMpvOptions(allocator: Allocator, options: *std.ArrayList(MpvOption)) void {
    for (options.items) |*option| option.deinit(allocator);
    options.deinit(allocator);
    options.* = .empty;
}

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

const hwdec_choices = [_]Choice{
    .{ .value = "no" },
    .{ .value = "auto-safe" },
    .{ .value = "auto" },
    .{ .value = "auto-copy" },
};

const deinterlace_choices = [_]Choice{
    .{ .value = "no" },
    .{ .value = "auto" },
    .{ .value = "yes" },
};

const video_rotate_choices = [_]Choice{
    .{ .value = "0" },
    .{ .value = "90" },
    .{ .value = "180" },
    .{ .value = "270" },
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

pub const video_specs = [_]OptionSpec{
    .{
        .id = .video_hwdec,
        .mpv_name = "hwdec",
        .kind = .choice,
        .choices = &hwdec_choices,
        .default = .{ .choice = "no" },
    },
    .{
        .id = .video_deinterlace,
        .mpv_name = "deinterlace",
        .kind = .choice,
        .choices = &deinterlace_choices,
        .default = .{ .choice = "no" },
    },
    .{
        .id = .video_rotate,
        .mpv_name = "video-rotate",
        .kind = .choice,
        .choices = &video_rotate_choices,
        .default = .{ .choice = "0" },
    },
    .{
        .id = .video_interpolation,
        .mpv_name = "interpolation",
        .kind = .flag,
        .default = .{ .flag = false },
    },
    .{
        .id = .video_brightness,
        .mpv_name = "brightness",
        .kind = .number,
        .min_value = -100,
        .max_value = 100,
        .step = 1,
        .default = .{ .number = 0 },
    },
    .{
        .id = .video_contrast,
        .mpv_name = "contrast",
        .kind = .number,
        .min_value = -100,
        .max_value = 100,
        .step = 1,
        .default = .{ .number = 0 },
    },
    .{
        .id = .video_gamma,
        .mpv_name = "gamma",
        .kind = .number,
        .min_value = -100,
        .max_value = 100,
        .step = 1,
        .default = .{ .number = 0 },
    },
    .{
        .id = .video_saturation,
        .mpv_name = "saturation",
        .kind = .number,
        .min_value = -100,
        .max_value = 100,
        .step = 1,
        .default = .{ .number = 0 },
    },
    .{
        .id = .video_hue,
        .mpv_name = "hue",
        .kind = .number,
        .min_value = -100,
        .max_value = 100,
        .step = 1,
        .default = .{ .number = 0 },
    },
};

pub fn specForId(id: SettingId) *const OptionSpec {
    for (&playback_specs) |*spec| {
        if (spec.id == id) return spec;
    }
    for (&video_specs) |*spec| {
        if (spec.id == id) return spec;
    }
    unreachable;
}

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
            else => null,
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
            else => return error.InvalidValue,
        }
    }

    pub fn appendOptions(self: *const Playback, allocator: Allocator, out: *std.ArrayList(MpvOption)) Allocator.Error!void {
        if (self.keep_open) |value| {
            try appendOption(allocator, out, "keep-open", .{ .choice = value.text() });
        }
        if (self.keep_open_pause) |value| {
            try appendOption(allocator, out, "keep-open-pause", .{ .flag = value });
        }
        if (self.start_paused) |value| {
            try appendOption(allocator, out, "pause", .{ .flag = value });
        }
        if (self.shuffle) |value| {
            try appendOption(allocator, out, "shuffle", .{ .flag = value });
        }
        if (self.hr_seek) |value| {
            try appendOption(allocator, out, "hr-seek", .{ .choice = value.text() });
        }
    }

    pub fn definesOption(self: *const Playback, name: []const u8) bool {
        for (playback_specs) |spec| {
            if (self.getValue(spec.id) != null and std.mem.eql(u8, spec.mpv_name, name)) return true;
        }
        return false;
    }
};

pub const Video = struct {
    hwdec: ?Hwdec = null,
    deinterlace: ?Deinterlace = null,
    rotate: ?u16 = null,
    interpolation: ?bool = null,
    brightness: ?f64 = null,
    contrast: ?f64 = null,
    gamma: ?f64 = null,
    saturation: ?f64 = null,
    hue: ?f64 = null,

    pub fn isEmpty(self: *const Video) bool {
        return self.hwdec == null and
            self.deinterlace == null and
            self.rotate == null and
            self.interpolation == null and
            self.brightness == null and
            self.contrast == null and
            self.gamma == null and
            self.saturation == null and
            self.hue == null;
    }

    pub fn getValue(self: *const Video, id: SettingId) ?Value {
        return switch (id) {
            .video_hwdec => if (self.hwdec) |value| .{ .choice = value.text() } else null,
            .video_deinterlace => if (self.deinterlace) |value| .{ .choice = value.text() } else null,
            .video_rotate => if (self.rotate) |value| .{ .choice = videoRotateText(value) } else null,
            .video_interpolation => if (self.interpolation) |value| .{ .flag = value } else null,
            .video_brightness => if (self.brightness) |value| .{ .number = value } else null,
            .video_contrast => if (self.contrast) |value| .{ .number = value } else null,
            .video_gamma => if (self.gamma) |value| .{ .number = value } else null,
            .video_saturation => if (self.saturation) |value| .{ .number = value } else null,
            .video_hue => if (self.hue) |value| .{ .number = value } else null,
            else => null,
        };
    }

    pub fn setValue(self: *Video, id: SettingId, value: Value) SetError!void {
        switch (id) {
            .video_hwdec => {
                self.hwdec = parseHwdec(try choiceText(value)) orelse return error.InvalidValue;
            },
            .video_deinterlace => {
                self.deinterlace = parseDeinterlace(try choiceText(value)) orelse return error.InvalidValue;
            },
            .video_rotate => {
                self.rotate = parseVideoRotate(try choiceText(value)) orelse return error.InvalidValue;
            },
            .video_interpolation => {
                self.interpolation = try flagValue(value);
            },
            .video_brightness => {
                self.brightness = try numberForId(id, value);
            },
            .video_contrast => {
                self.contrast = try numberForId(id, value);
            },
            .video_gamma => {
                self.gamma = try numberForId(id, value);
            },
            .video_saturation => {
                self.saturation = try numberForId(id, value);
            },
            .video_hue => {
                self.hue = try numberForId(id, value);
            },
            else => return error.InvalidValue,
        }
    }

    pub fn appendOptions(self: *const Video, allocator: Allocator, out: *std.ArrayList(MpvOption)) Allocator.Error!void {
        if (self.hwdec) |value| {
            try appendOption(allocator, out, "hwdec", .{ .choice = value.text() });
        }
        if (self.deinterlace) |value| {
            try appendOption(allocator, out, "deinterlace", .{ .choice = value.text() });
        }
        if (self.rotate) |value| {
            try appendOption(allocator, out, "video-rotate", .{ .choice = videoRotateText(value) });
        }
        if (self.interpolation) |value| {
            try appendOption(allocator, out, "interpolation", .{ .flag = value });
        }
        if (self.brightness) |value| {
            try appendOption(allocator, out, "brightness", .{ .number = value });
        }
        if (self.contrast) |value| {
            try appendOption(allocator, out, "contrast", .{ .number = value });
        }
        if (self.gamma) |value| {
            try appendOption(allocator, out, "gamma", .{ .number = value });
        }
        if (self.saturation) |value| {
            try appendOption(allocator, out, "saturation", .{ .number = value });
        }
        if (self.hue) |value| {
            try appendOption(allocator, out, "hue", .{ .number = value });
        }
    }

    pub fn definesOption(self: *const Video, name: []const u8) bool {
        for (video_specs) |spec| {
            if (self.getValue(spec.id) != null and std.mem.eql(u8, spec.mpv_name, name)) return true;
        }
        return false;
    }
};

fn choiceText(value: Value) SetError![:0]const u8 {
    return switch (value) {
        .choice => |text| text,
        .flag, .number => error.InvalidValue,
    };
}

fn flagValue(value: Value) SetError!bool {
    return switch (value) {
        .flag => |enabled| enabled,
        .choice, .number => error.InvalidValue,
    };
}

fn numberValue(value: Value) SetError!f64 {
    return switch (value) {
        .number => |number| number,
        .flag, .choice => error.InvalidValue,
    };
}

fn numberForId(id: SettingId, value: Value) SetError!f64 {
    const number = try numberValue(value);
    const spec = specForId(id);
    if (!numberInRange(spec, number)) return error.InvalidValue;
    return number;
}

fn numberInRange(spec: *const OptionSpec, value: f64) bool {
    return std.math.isFinite(value) and value >= spec.min_value and value <= spec.max_value;
}

pub fn snapNumber(spec: *const OptionSpec, value: f64) f64 {
    if (!std.math.isFinite(value)) return spec.min_value;
    const factor: f64 = switch (spec.decimals) {
        0 => 1,
        1 => 10,
        2 => 100,
        else => 1000,
    };
    const rounded = @round(value * factor) / factor;
    return @max(spec.min_value, @min(spec.max_value, rounded));
}

pub fn normalizeValue(spec: *const OptionSpec, value: Value) Value {
    return switch (value) {
        .number => |number| .{ .number = snapNumber(spec, number) },
        .flag, .choice => value,
    };
}

fn boolText(value: bool) [:0]const u8 {
    return if (value) "yes" else "no";
}

pub fn formatValue(allocator: Allocator, value: Value) Allocator.Error![:0]u8 {
    return switch (value) {
        .flag => |enabled| allocator.dupeSentinel(u8, boolText(enabled), 0),
        .choice => |text| allocator.dupeSentinel(u8, text, 0),
        .number => |number| std.fmt.allocPrintSentinel(allocator, "{d}", .{number}, 0),
    };
}

fn appendOption(allocator: Allocator, out: *std.ArrayList(MpvOption), name: [:0]const u8, value: Value) Allocator.Error!void {
    const formatted = try formatValue(allocator, value);
    errdefer allocator.free(formatted);
    try out.append(allocator, .{ .name = name, .value = formatted });
}

pub fn valueEql(a: Value, b: Value) bool {
    return switch (a) {
        .flag => |left| switch (b) {
            .flag => |right| left == right,
            .choice, .number => false,
        },
        .choice => |left| switch (b) {
            .choice => |right| std.mem.eql(u8, left, right),
            .flag, .number => false,
        },
        .number => |left| switch (b) {
            .number => |right| left == right,
            .flag, .choice => false,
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
        .number => blk: {
            const text = std.mem.trim(u8, raw, " \t\r\n");
            const value = std.fmt.parseFloat(f64, text) catch break :blk null;
            if (!numberInRange(spec, value)) break :blk null;
            break :blk .{ .number = value };
        },
    };
}

pub const RawChoice = struct {
    id: SettingId,
    value: [:0]u8,
};

pub const Effective = struct {
    playback: Playback = .{},
    video: Video = .{},
    raw_choices: std.ArrayList(RawChoice) = .empty,

    pub fn deinit(self: *Effective, allocator: Allocator) void {
        for (self.raw_choices.items) |raw| allocator.free(raw.value);
        self.raw_choices.deinit(allocator);
        self.* = .{};
    }

    pub fn rawChoice(self: *const Effective, id: SettingId) ?[]const u8 {
        for (self.raw_choices.items) |raw| {
            if (raw.id == id) return raw.value;
        }
        return null;
    }

    fn setRawChoice(self: *Effective, allocator: Allocator, id: SettingId, text: []const u8) Allocator.Error!void {
        const owned = try allocator.dupeSentinel(u8, text, 0);
        errdefer allocator.free(owned);
        for (self.raw_choices.items) |*raw| {
            if (raw.id == id) {
                allocator.free(raw.value);
                raw.value = owned;
                return;
            }
        }
        try self.raw_choices.append(allocator, .{ .id = id, .value = owned });
    }
};

fn loadChoiceSpec(
    allocator: Allocator,
    player_ref: *player.Player,
    spec: *const OptionSpec,
    result: *Effective,
) void {
    const raw = player_ref.getPropertyString(spec.mpv_name) catch null orelse return;
    defer allocator.free(raw);
    if (parseEffective(spec, raw)) |value| {
        switch (spec.id) {
            .playback_keep_open, .playback_hr_seek => {
                result.playback.setValue(spec.id, value) catch {};
            },
            .video_hwdec, .video_deinterlace, .video_rotate => {
                result.video.setValue(spec.id, value) catch {};
            },
            else => {},
        }
        return;
    }
    const trimmed = std.mem.trim(u8, raw, " \t\r\n");
    if (trimmed.len == 0) return;
    result.setRawChoice(allocator, spec.id, trimmed) catch {};
}

fn loadEffectiveSpec(
    allocator: Allocator,
    player_ref: *player.Player,
    spec: *const OptionSpec,
    result: *Effective,
) void {
    switch (spec.kind) {
        .flag => {
            const enabled = player_ref.getPropertyFlag(spec.mpv_name) catch null orelse return;
            switch (spec.id) {
                .playback_keep_open_pause, .playback_start_paused, .playback_shuffle => {
                    result.playback.setValue(spec.id, .{ .flag = enabled }) catch {};
                },
                .video_interpolation => {
                    result.video.setValue(spec.id, .{ .flag = enabled }) catch {};
                },
                else => {},
            }
        },
        .choice => loadChoiceSpec(allocator, player_ref, spec, result),
        .number => {
            const number = player_ref.getPropertyDouble(spec.mpv_name) catch null orelse return;
            switch (spec.id) {
                .video_brightness,
                .video_contrast,
                .video_gamma,
                .video_saturation,
                .video_hue,
                => {
                    result.video.setValue(spec.id, .{ .number = number }) catch {};
                },
                else => {},
            }
        },
    }
}

pub fn loadEffective(allocator: Allocator, player_ref: *player.Player) Effective {
    var result: Effective = .{};
    for (&playback_specs) |*spec| loadEffectiveSpec(allocator, player_ref, spec, &result);
    for (&video_specs) |*spec| loadEffectiveSpec(allocator, player_ref, spec, &result);
    return result;
}

pub fn defaultValueForOption(name: []const u8) ?Value {
    for (playback_specs) |spec| {
        if (std.mem.eql(u8, spec.mpv_name, name)) return spec.default;
    }
    for (video_specs) |spec| {
        if (std.mem.eql(u8, spec.mpv_name, name)) return spec.default;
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
    defer deinitMpvOptions(allocator, &options);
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
    try std.testing.expect(valueEql(.{ .choice = "no" }, defaultValueForOption("keep-open").?));
    try std.testing.expect(valueEql(.{ .flag = true }, defaultValueForOption("keep-open-pause").?));
    try std.testing.expect(defaultValueForOption("unknown") == null);
    try std.testing.expect(!playback.isEmpty());
}

test "video catalog maps typed values and numbers to mpv options" {
    const allocator = std.testing.allocator;
    var video: Video = .{};
    try video.setValue(.video_hwdec, .{ .choice = "auto-safe" });
    try video.setValue(.video_deinterlace, .{ .choice = "auto" });
    try video.setValue(.video_rotate, .{ .choice = "90" });
    try video.setValue(.video_interpolation, .{ .flag = true });
    try video.setValue(.video_brightness, .{ .number = -25 });
    try video.setValue(.video_contrast, .{ .number = 12.5 });
    try video.setValue(.video_gamma, .{ .number = 0 });
    try video.setValue(.video_saturation, .{ .number = 10 });
    try video.setValue(.video_hue, .{ .number = -5 });

    var options: std.ArrayList(MpvOption) = .empty;
    defer deinitMpvOptions(allocator, &options);
    try video.appendOptions(allocator, &options);
    try std.testing.expectEqual(@as(usize, 9), options.items.len);
    try std.testing.expectEqualStrings("hwdec", options.items[0].name);
    try std.testing.expectEqualStrings("auto-safe", options.items[0].value);
    try std.testing.expectEqualStrings("deinterlace", options.items[1].name);
    try std.testing.expectEqualStrings("auto", options.items[1].value);
    try std.testing.expectEqualStrings("video-rotate", options.items[2].name);
    try std.testing.expectEqualStrings("90", options.items[2].value);
    try std.testing.expectEqualStrings("interpolation", options.items[3].name);
    try std.testing.expectEqualStrings("yes", options.items[3].value);
    try std.testing.expectEqualStrings("brightness", options.items[4].name);
    try std.testing.expectEqualStrings("-25", options.items[4].value);
    try std.testing.expectEqualStrings("contrast", options.items[5].name);
    try std.testing.expectEqualStrings("12.5", options.items[5].value);
    try std.testing.expectEqualStrings("hue", options.items[8].name);
    try std.testing.expectEqualStrings("-5", options.items[8].value);
    try std.testing.expect(video.definesOption("video-rotate"));
    try std.testing.expect(video.definesOption("brightness"));
    try std.testing.expect(!video.definesOption("keep-open"));
    try std.testing.expect(valueEql(.{ .number = 0 }, defaultValueForOption("brightness").?));
}

test "playback catalog validates value kinds and choices" {
    var playback: Playback = .{};
    try std.testing.expectError(error.InvalidValue, playback.setValue(.playback_keep_open, .{ .flag = true }));
    try std.testing.expectError(error.InvalidValue, playback.setValue(.playback_keep_open, .{ .choice = "maybe" }));
    try std.testing.expectError(error.InvalidValue, playback.setValue(.playback_keep_open_pause, .{ .choice = "yes" }));
    try std.testing.expectError(error.InvalidValue, playback.setValue(.playback_hr_seek, .{ .choice = "sometimes" }));
    try std.testing.expectError(error.InvalidValue, playback.setValue(.video_brightness, .{ .number = 10 }));
    try playback.setValue(.playback_hr_seek, .{ .choice = "always" });
    try std.testing.expectEqual(HrSeek.always, playback.hr_seek.?);
}

test "video catalog validates values and ranges" {
    var video: Video = .{};
    try std.testing.expectError(error.InvalidValue, video.setValue(.video_hwdec, .{ .choice = "nvdec" }));
    try std.testing.expectError(error.InvalidValue, video.setValue(.video_deinterlace, .{ .choice = "sometimes" }));
    try std.testing.expectError(error.InvalidValue, video.setValue(.video_rotate, .{ .choice = "45" }));
    try std.testing.expectError(error.InvalidValue, video.setValue(.video_interpolation, .{ .number = 1 }));
    try std.testing.expectError(error.InvalidValue, video.setValue(.video_brightness, .{ .number = 101 }));
    try std.testing.expectError(error.InvalidValue, video.setValue(.video_brightness, .{ .number = -101 }));
    try std.testing.expectError(error.InvalidValue, video.setValue(.video_brightness, .{ .number = std.math.nan(f64) }));
    try std.testing.expectError(error.InvalidValue, video.setValue(.video_brightness, .{ .flag = true }));
    try std.testing.expectError(error.InvalidValue, video.setValue(.playback_shuffle, .{ .flag = true }));
    try video.setValue(.video_brightness, .{ .number = 100 });
    try std.testing.expectEqual(@as(?f64, 100), video.brightness);
}

test "playback effective values parse flags and choices" {
    const flag_spec = playback_specs[1];
    try std.testing.expectEqual(Value{ .flag = true }, parseEffective(&flag_spec, "yes").?);
    try std.testing.expectEqual(Value{ .flag = false }, parseEffective(&flag_spec, "no").?);
    try std.testing.expect(parseEffective(&flag_spec, "maybe") == null);

    const choice_spec = playback_specs[4];
    try std.testing.expectEqual(Value{ .choice = "absolute" }, parseEffective(&choice_spec, " absolute \n").?);
    try std.testing.expect(parseEffective(&choice_spec, "sometimes") == null);

    const number_spec = video_specs[4];
    try std.testing.expectEqual(Value{ .number = 12.5 }, parseEffective(&number_spec, "12.5").?);
    try std.testing.expect(parseEffective(&number_spec, "120") == null);
    try std.testing.expect(parseEffective(&number_spec, "not-a-number") == null);

    try std.testing.expect(valueEql(.{ .flag = true }, .{ .flag = true }));
    try std.testing.expect(!valueEql(.{ .flag = true }, .{ .flag = false }));
    try std.testing.expect(valueEql(.{ .choice = "yes" }, .{ .choice = "yes" }));
    try std.testing.expect(!valueEql(.{ .choice = "yes" }, .{ .choice = "no" }));
    try std.testing.expect(!valueEql(.{ .flag = true }, .{ .choice = "yes" }));
    try std.testing.expect(valueEql(.{ .number = 1.5 }, .{ .number = 1.5 }));
    try std.testing.expect(!valueEql(.{ .number = 1.5 }, .{ .number = -1.5 }));
    try std.testing.expect(!valueEql(.{ .number = 1.0 }, .{ .flag = true }));
}

test "numeric slider values snap to their catalog step and range" {
    const brightness = specForId(.video_brightness);
    try std.testing.expectEqual(@as(f64, 15), snapNumber(brightness, 15.476190476190466));
    try std.testing.expectEqual(@as(f64, 16), snapNumber(brightness, 15.5));
    try std.testing.expectEqual(@as(f64, 100), snapNumber(brightness, 155));
    try std.testing.expectEqual(@as(f64, -100), snapNumber(brightness, -155));
    try std.testing.expectEqual(@as(f64, -100), snapNumber(brightness, std.math.nan(f64)));
    try std.testing.expect(valueEql(.{ .number = 15 }, normalizeValue(brightness, .{ .number = 15.476190476190466 })));
    try std.testing.expect(valueEql(.{ .flag = true }, normalizeValue(brightness, .{ .flag = true })));
}

test "effective state retains raw unrecognized choice values" {
    const allocator = std.testing.allocator;
    var effective: Effective = .{};
    defer effective.deinit(allocator);

    try effective.setRawChoice(allocator, .video_hwdec, "nvdec");
    try std.testing.expectEqualStrings("nvdec", effective.rawChoice(.video_hwdec).?);
    try effective.setRawChoice(allocator, .video_hwdec, "vaapi");
    try std.testing.expectEqualStrings("vaapi", effective.rawChoice(.video_hwdec).?);
    try std.testing.expect(effective.rawChoice(.video_rotate) == null);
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

    const number_default = Value{ .number = 0 };
    try std.testing.expect(!shouldPersistValue(number_default, number_default, number_default, false, false));
    try std.testing.expect(shouldPersistValue(number_default, .{ .number = 5 }, number_default, false, false));
    try std.testing.expect(!shouldPersistValue(.{ .number = 5 }, number_default, number_default, true, true));
}
