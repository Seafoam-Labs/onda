// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const appearance = @import("appearance.zig");
const player = @import("../player/player.zig");
const locale = @import("pearl_i18n").locale;

pub const SetError = error{ InvalidValue, OutOfMemory };
pub const Allocator = std.mem.Allocator;
pub const max_language_list: usize = 256;

pub fn validLanguageCode(code: []const u8) bool {
    return code.len > 0 and locale.valid(code);
}

pub const SettingId = enum {
    playback_keep_open,
    playback_keep_open_pause,
    playback_start_paused,
    playback_shuffle,
    playback_hr_seek,

    video_hwdec,
    video_deinterlace,
    video_rotate,
    video_sync,
    video_interpolation,
    video_brightness,
    video_contrast,
    video_gamma,
    video_saturation,
    video_hue,

    audio_languages,
    audio_pitch_correction,
    audio_normalize_downmix,
    audio_delay,
    audio_channels,
    audio_volume_max,

    subtitles_auto_load,
    subtitles_languages,
    subtitles_embedded_fonts,
    subtitles_font_size,
    subtitles_position,
    subtitles_delay,

    interface_cursor_autohide,
    interface_cursor_autohide_fs_only,
    interface_start_fullscreen,
};

pub const ControlKind = enum { flag, choice, number, text };
pub const NumberStyle = enum { slider, spin };

pub const Choice = struct {
    value: [:0]const u8,
};

pub const Value = union(enum) {
    flag: bool,
    choice: [:0]const u8,
    number: f64,
    text: [:0]const u8,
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
    number_style: NumberStyle = .slider,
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

pub const VideoSync = enum {
    audio,
    @"display-resample",
    @"display-vdrop",
    @"display-tempo",

    pub fn text(self: VideoSync) [:0]const u8 {
        return switch (self) {
            .audio => "audio",
            .@"display-resample" => "display-resample",
            .@"display-vdrop" => "display-vdrop",
            .@"display-tempo" => "display-tempo",
        };
    }
};

pub const AudioChannels = enum {
    @"auto-safe",
    auto,
    mono,
    stereo,
    @"5.1",

    pub fn text(self: AudioChannels) [:0]const u8 {
        return switch (self) {
            .@"auto-safe" => "auto-safe",
            .auto => "auto",
            .mono => "mono",
            .stereo => "stereo",
            .@"5.1" => "5.1",
        };
    }
};

pub fn parseAudioChannels(text: []const u8) ?AudioChannels {
    if (std.mem.eql(u8, text, "auto-safe")) return .@"auto-safe";
    if (std.mem.eql(u8, text, "auto")) return .auto;
    if (std.mem.eql(u8, text, "mono")) return .mono;
    if (std.mem.eql(u8, text, "stereo")) return .stereo;
    if (std.mem.eql(u8, text, "5.1")) return .@"5.1";
    return null;
}

pub const SubAuto = enum {
    no,
    exact,
    fuzzy,
    all,

    pub fn text(self: SubAuto) [:0]const u8 {
        return switch (self) {
            .no => "no",
            .exact => "exact",
            .fuzzy => "fuzzy",
            .all => "all",
        };
    }
};

pub fn parseSubAuto(text: []const u8) ?SubAuto {
    if (std.mem.eql(u8, text, "no")) return .no;
    if (std.mem.eql(u8, text, "exact")) return .exact;
    if (std.mem.eql(u8, text, "fuzzy")) return .fuzzy;
    if (std.mem.eql(u8, text, "all")) return .all;
    return null;
}

pub const CursorAutohide = enum {
    no,
    ms1000,
    ms2000,
    ms3000,
    ms5000,

    pub fn text(self: CursorAutohide) [:0]const u8 {
        return switch (self) {
            .no => "no",
            .ms1000 => "1000",
            .ms2000 => "2000",
            .ms3000 => "3000",
            .ms5000 => "5000",
        };
    }
};

pub fn parseCursorAutohide(text: []const u8) ?CursorAutohide {
    if (std.mem.eql(u8, text, "no")) return .no;
    if (std.mem.eql(u8, text, "1000")) return .ms1000;
    if (std.mem.eql(u8, text, "2000")) return .ms2000;
    if (std.mem.eql(u8, text, "3000")) return .ms3000;
    if (std.mem.eql(u8, text, "5000")) return .ms5000;
    return null;
}

pub fn validLanguageList(text: []const u8) bool {
    if (text.len == 0 or text.len > max_language_list) return false;
    if (!std.unicode.utf8ValidateSlice(text)) return false;
    for (text) |ch| {
        if (ch == 0 or ch < 0x20 or ch == 0x7f) return false;
    }
    return true;
}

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

pub fn parseVideoSync(text: []const u8) ?VideoSync {
    if (std.mem.eql(u8, text, "audio")) return .audio;
    if (std.mem.eql(u8, text, "display-resample")) return .@"display-resample";
    if (std.mem.eql(u8, text, "display-vdrop")) return .@"display-vdrop";
    if (std.mem.eql(u8, text, "display-tempo")) return .@"display-tempo";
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

const video_sync_choices = [_]Choice{
    .{ .value = "audio" },
    .{ .value = "display-resample" },
    .{ .value = "display-vdrop" },
    .{ .value = "display-tempo" },
};

const audio_channels_choices = [_]Choice{
    .{ .value = "auto-safe" },
    .{ .value = "auto" },
    .{ .value = "mono" },
    .{ .value = "stereo" },
    .{ .value = "5.1" },
};

const sub_auto_choices = [_]Choice{
    .{ .value = "no" },
    .{ .value = "exact" },
    .{ .value = "fuzzy" },
    .{ .value = "all" },
};

const cursor_autohide_choices = [_]Choice{
    .{ .value = "no" },
    .{ .value = "1000" },
    .{ .value = "2000" },
    .{ .value = "3000" },
    .{ .value = "5000" },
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
        .default = .{ .choice = "auto-safe" },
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
    .{
        .id = .video_sync,
        .mpv_name = "video-sync",
        .kind = .choice,
        .choices = &video_sync_choices,
        .default = .{ .choice = "display-resample" },
    },
};

pub const audio_specs = [_]OptionSpec{
    .{
        .id = .audio_languages,
        .mpv_name = "alang",
        .kind = .text,
        .default = .{ .text = "" },
    },
    .{
        .id = .audio_pitch_correction,
        .mpv_name = "audio-pitch-correction",
        .kind = .flag,
        .default = .{ .flag = true },
    },
    .{
        .id = .audio_normalize_downmix,
        .mpv_name = "audio-normalize-downmix",
        .kind = .flag,
        .default = .{ .flag = false },
    },
    .{
        .id = .audio_channels,
        .mpv_name = "audio-channels",
        .kind = .choice,
        .choices = &audio_channels_choices,
        .default = .{ .choice = "auto-safe" },
    },
    .{
        .id = .audio_delay,
        .mpv_name = "audio-delay",
        .kind = .number,
        .min_value = -3600,
        .max_value = 3600,
        .step = 0.05,
        .decimals = 2,
        .number_style = .spin,
        .default = .{ .number = 0 },
    },
    .{
        .id = .audio_volume_max,
        .mpv_name = "volume-max",
        .kind = .number,
        .min_value = 100,
        .max_value = 1000,
        .step = 5,
        .decimals = 0,
        .number_style = .spin,
        .default = .{ .number = 130 },
    },
};

pub const subtitles_specs = [_]OptionSpec{
    .{
        .id = .subtitles_auto_load,
        .mpv_name = "sub-auto",
        .kind = .choice,
        .choices = &sub_auto_choices,
        .default = .{ .choice = "exact" },
    },
    .{
        .id = .subtitles_languages,
        .mpv_name = "slang",
        .kind = .text,
        .default = .{ .text = "" },
    },
    .{
        .id = .subtitles_embedded_fonts,
        .mpv_name = "embeddedfonts",
        .kind = .flag,
        .default = .{ .flag = true },
    },
    .{
        .id = .subtitles_font_size,
        .mpv_name = "sub-font-size",
        .kind = .number,
        .min_value = 1,
        .max_value = 9000,
        .step = 1,
        .decimals = 0,
        .number_style = .spin,
        .default = .{ .number = 38 },
    },
    .{
        .id = .subtitles_position,
        .mpv_name = "sub-pos",
        .kind = .number,
        .min_value = 0,
        .max_value = 150,
        .step = 1,
        .decimals = 0,
        .number_style = .slider,
        .default = .{ .number = 100 },
    },
    .{
        .id = .subtitles_delay,
        .mpv_name = "sub-delay",
        .kind = .number,
        .min_value = -3600,
        .max_value = 3600,
        .step = 0.05,
        .decimals = 2,
        .number_style = .spin,
        .default = .{ .number = 0 },
    },
};

pub const interface_specs = [_]OptionSpec{
    .{
        .id = .interface_cursor_autohide,
        .mpv_name = "cursor-autohide",
        .kind = .choice,
        .choices = &cursor_autohide_choices,
        .default = .{ .choice = "1000" },
    },
    .{
        .id = .interface_cursor_autohide_fs_only,
        .mpv_name = "cursor-autohide-fs-only",
        .kind = .flag,
        .default = .{ .flag = false },
    },
    .{
        .id = .interface_start_fullscreen,
        .mpv_name = "fullscreen",
        .kind = .flag,
        .default = .{ .flag = false },
    },
};

pub fn specForId(id: SettingId) *const OptionSpec {
    for (&playback_specs) |*spec| {
        if (spec.id == id) return spec;
    }
    for (&video_specs) |*spec| {
        if (spec.id == id) return spec;
    }
    for (&audio_specs) |*spec| {
        if (spec.id == id) return spec;
    }
    for (&subtitles_specs) |*spec| {
        if (spec.id == id) return spec;
    }
    for (&interface_specs) |*spec| {
        if (spec.id == id) return spec;
    }
    unreachable;
}

/// Options whose mpv property mirrors transient runtime state rather than the
/// next-start preference. `pause` backs the "Start paused" setting; applying it
/// live would pause or unpause the current video when settings are saved.
pub fn isStartupOnlyOption(name: []const u8) bool {
    return std.mem.eql(u8, name, "pause");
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

    pub fn setValue(self: *Playback, allocator: Allocator, id: SettingId, value: Value) SetError!void {
        _ = allocator;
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
    sync: ?VideoSync = null,

    pub fn isEmpty(self: *const Video) bool {
        return self.hwdec == null and
            self.deinterlace == null and
            self.rotate == null and
            self.interpolation == null and
            self.brightness == null and
            self.contrast == null and
            self.gamma == null and
            self.saturation == null and
            self.hue == null and
            self.sync == null;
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
            .video_sync => if (self.sync) |value| .{ .choice = value.text() } else null,
            else => null,
        };
    }

    pub fn setValue(self: *Video, allocator: Allocator, id: SettingId, value: Value) SetError!void {
        _ = allocator;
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
            .video_sync => {
                self.sync = parseVideoSync(try choiceText(value)) orelse return error.InvalidValue;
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
        if (self.sync) |value| {
            try appendOption(allocator, out, "video-sync", .{ .choice = value.text() });
        }
    }

    pub fn definesOption(self: *const Video, name: []const u8) bool {
        for (video_specs) |spec| {
            if (self.getValue(spec.id) != null and std.mem.eql(u8, spec.mpv_name, name)) return true;
        }
        return false;
    }
};

pub const Audio = struct {
    languages: ?[:0]u8 = null,
    pitch_correction: ?bool = null,
    normalize_downmix: ?bool = null,
    delay: ?f64 = null,
    channels: ?AudioChannels = null,
    volume_max: ?f64 = null,

    pub fn deinit(self: *Audio, allocator: Allocator) void {
        if (self.languages) |text| allocator.free(text);
        self.* = .{};
    }

    pub fn isEmpty(self: *const Audio) bool {
        return self.languages == null and
            self.pitch_correction == null and
            self.normalize_downmix == null and
            self.delay == null and
            self.channels == null and
            self.volume_max == null;
    }

    pub fn getValue(self: *const Audio, id: SettingId) ?Value {
        return switch (id) {
            .audio_languages => if (self.languages) |text| .{ .text = text } else null,
            .audio_pitch_correction => if (self.pitch_correction) |value| .{ .flag = value } else null,
            .audio_normalize_downmix => if (self.normalize_downmix) |value| .{ .flag = value } else null,
            .audio_delay => if (self.delay) |value| .{ .number = value } else null,
            .audio_channels => if (self.channels) |value| .{ .choice = value.text() } else null,
            .audio_volume_max => if (self.volume_max) |value| .{ .number = value } else null,
            else => null,
        };
    }

    pub fn setValue(self: *Audio, allocator: Allocator, id: SettingId, value: Value) SetError!void {
        switch (id) {
            .audio_languages => {
                const text = std.mem.trim(u8, try textValue(value), " \t\r\n");
                if (text.len > 0 and !validLanguageList(text)) return error.InvalidValue;
                const next = try allocator.dupeSentinel(u8, text, 0);
                if (self.languages) |old| allocator.free(old);
                self.languages = next;
            },
            .audio_pitch_correction => {
                self.pitch_correction = try flagValue(value);
            },
            .audio_normalize_downmix => {
                self.normalize_downmix = try flagValue(value);
            },
            .audio_delay => {
                self.delay = try numberForId(id, value);
            },
            .audio_channels => {
                self.channels = parseAudioChannels(try choiceText(value)) orelse return error.InvalidValue;
            },
            .audio_volume_max => {
                self.volume_max = try numberForId(id, value);
            },
            else => return error.InvalidValue,
        }
    }

    pub fn appendOptions(self: *const Audio, allocator: Allocator, out: *std.ArrayList(MpvOption)) Allocator.Error!void {
        if (self.languages) |value| {
            try appendOption(allocator, out, "alang", .{ .text = value });
        }
        if (self.pitch_correction) |value| {
            try appendOption(allocator, out, "audio-pitch-correction", .{ .flag = value });
        }
        if (self.normalize_downmix) |value| {
            try appendOption(allocator, out, "audio-normalize-downmix", .{ .flag = value });
        }
        if (self.delay) |value| {
            try appendOption(allocator, out, "audio-delay", .{ .number = value });
        }
        if (self.channels) |value| {
            try appendOption(allocator, out, "audio-channels", .{ .choice = value.text() });
        }
        if (self.volume_max) |value| {
            try appendOption(allocator, out, "volume-max", .{ .number = value });
        }
    }

    pub fn definesOption(self: *const Audio, name: []const u8) bool {
        for (audio_specs) |spec| {
            if (self.getValue(spec.id) != null and std.mem.eql(u8, spec.mpv_name, name)) return true;
        }
        return false;
    }
};

pub const Subtitles = struct {
    auto_load: ?SubAuto = null,
    languages: ?[:0]u8 = null,
    embedded_fonts: ?bool = null,
    font_size: ?f64 = null,
    position: ?f64 = null,
    delay: ?f64 = null,

    pub fn deinit(self: *Subtitles, allocator: Allocator) void {
        if (self.languages) |text| allocator.free(text);
        self.* = .{};
    }

    pub fn isEmpty(self: *const Subtitles) bool {
        return self.auto_load == null and
            self.languages == null and
            self.embedded_fonts == null and
            self.font_size == null and
            self.position == null and
            self.delay == null;
    }

    pub fn getValue(self: *const Subtitles, id: SettingId) ?Value {
        return switch (id) {
            .subtitles_auto_load => if (self.auto_load) |value| .{ .choice = value.text() } else null,
            .subtitles_languages => if (self.languages) |text| .{ .text = text } else null,
            .subtitles_embedded_fonts => if (self.embedded_fonts) |value| .{ .flag = value } else null,
            .subtitles_font_size => if (self.font_size) |value| .{ .number = value } else null,
            .subtitles_position => if (self.position) |value| .{ .number = value } else null,
            .subtitles_delay => if (self.delay) |value| .{ .number = value } else null,
            else => null,
        };
    }

    pub fn setValue(self: *Subtitles, allocator: Allocator, id: SettingId, value: Value) SetError!void {
        switch (id) {
            .subtitles_auto_load => {
                self.auto_load = parseSubAuto(try choiceText(value)) orelse return error.InvalidValue;
            },
            .subtitles_languages => {
                const text = std.mem.trim(u8, try textValue(value), " \t\r\n");
                if (text.len > 0 and !validLanguageList(text)) return error.InvalidValue;
                const next = try allocator.dupeSentinel(u8, text, 0);
                if (self.languages) |old| allocator.free(old);
                self.languages = next;
            },
            .subtitles_embedded_fonts => {
                self.embedded_fonts = try flagValue(value);
            },
            .subtitles_font_size => {
                self.font_size = try numberForId(id, value);
            },
            .subtitles_position => {
                self.position = try numberForId(id, value);
            },
            .subtitles_delay => {
                self.delay = try numberForId(id, value);
            },
            else => return error.InvalidValue,
        }
    }

    pub fn appendOptions(self: *const Subtitles, allocator: Allocator, out: *std.ArrayList(MpvOption)) Allocator.Error!void {
        if (self.auto_load) |value| {
            try appendOption(allocator, out, "sub-auto", .{ .choice = value.text() });
        }
        if (self.languages) |value| {
            try appendOption(allocator, out, "slang", .{ .text = value });
        }
        if (self.embedded_fonts) |value| {
            try appendOption(allocator, out, "embeddedfonts", .{ .flag = value });
        }
        if (self.font_size) |value| {
            try appendOption(allocator, out, "sub-font-size", .{ .number = value });
        }
        if (self.position) |value| {
            try appendOption(allocator, out, "sub-pos", .{ .number = value });
        }
        if (self.delay) |value| {
            try appendOption(allocator, out, "sub-delay", .{ .number = value });
        }
    }

    pub fn definesOption(self: *const Subtitles, name: []const u8) bool {
        for (subtitles_specs) |spec| {
            if (self.getValue(spec.id) != null and std.mem.eql(u8, spec.mpv_name, name)) return true;
        }
        return false;
    }
};

pub const Interface = struct {
    theme: appearance.ThemeMode = .follow_pearl,
    seek_wave: bool = true,
    /// Shows them even when the compositor asks apps to leave them out.
    window_buttons: bool = false,
    controls_opacity: u8 = 100,
    language: ?[:0]u8 = null,
    cursor_autohide: ?CursorAutohide = null,
    cursor_autohide_fs_only: ?bool = null,
    start_fullscreen: ?bool = null,

    pub fn deinit(self: *Interface, allocator: Allocator) void {
        if (self.language) |code| allocator.free(code);
        self.language = null;
    }

    pub fn isEmpty(self: *const Interface) bool {
        return self.theme == .follow_pearl and
            self.seek_wave and
            !self.window_buttons and
            self.controls_opacity == 100 and
            self.language == null and
            self.cursor_autohide == null and
            self.cursor_autohide_fs_only == null and
            self.start_fullscreen == null;
    }

    pub fn getValue(self: *const Interface, id: SettingId) ?Value {
        return switch (id) {
            .interface_cursor_autohide => if (self.cursor_autohide) |value| .{ .choice = value.text() } else null,
            .interface_cursor_autohide_fs_only => if (self.cursor_autohide_fs_only) |value| .{ .flag = value } else null,
            .interface_start_fullscreen => if (self.start_fullscreen) |value| .{ .flag = value } else null,
            else => null,
        };
    }

    pub fn setValue(self: *Interface, allocator: Allocator, id: SettingId, value: Value) SetError!void {
        _ = allocator;
        switch (id) {
            .interface_cursor_autohide => {
                self.cursor_autohide = parseCursorAutohide(try choiceText(value)) orelse return error.InvalidValue;
            },
            .interface_cursor_autohide_fs_only => {
                self.cursor_autohide_fs_only = try flagValue(value);
            },
            .interface_start_fullscreen => {
                self.start_fullscreen = try flagValue(value);
            },
            else => return error.InvalidValue,
        }
    }

    pub fn appendOptions(self: *const Interface, allocator: Allocator, out: *std.ArrayList(MpvOption)) Allocator.Error!void {
        if (self.cursor_autohide) |value| {
            try appendOption(allocator, out, "cursor-autohide", .{ .choice = value.text() });
        }
        if (self.cursor_autohide_fs_only) |value| {
            try appendOption(allocator, out, "cursor-autohide-fs-only", .{ .flag = value });
        }
        if (self.start_fullscreen) |value| {
            try appendOption(allocator, out, "fullscreen", .{ .flag = value });
        }
    }

    pub fn definesOption(self: *const Interface, name: []const u8) bool {
        for (interface_specs) |spec| {
            if (self.getValue(spec.id) != null and std.mem.eql(u8, spec.mpv_name, name)) return true;
        }
        return false;
    }
};

fn choiceText(value: Value) SetError![:0]const u8 {
    return switch (value) {
        .choice => |text| text,
        .flag, .number, .text => error.InvalidValue,
    };
}

fn flagValue(value: Value) SetError!bool {
    return switch (value) {
        .flag => |enabled| enabled,
        .choice, .number, .text => error.InvalidValue,
    };
}

fn numberValue(value: Value) SetError!f64 {
    return switch (value) {
        .number => |number| number,
        .flag, .choice, .text => error.InvalidValue,
    };
}

fn textValue(value: Value) SetError![:0]const u8 {
    return switch (value) {
        .text => |text| text,
        .flag, .choice, .number => error.InvalidValue,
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
        .flag, .choice, .text => value,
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
        .text => |text| allocator.dupeSentinel(u8, text, 0),
    };
}

fn appendOption(allocator: Allocator, out: *std.ArrayList(MpvOption), name: [:0]const u8, value: Value) Allocator.Error!void {
    const formatted = try formatValue(allocator, value);
    errdefer allocator.free(formatted);
    try out.append(allocator, .{ .name = name, .value = formatted });
}

pub fn validValue(spec: *const OptionSpec, value: Value) bool {
    return switch (spec.kind) {
        .flag => switch (value) {
            .flag => true,
            .choice, .number, .text => false,
        },
        .choice => switch (value) {
            .choice => |text| blk: {
                for (spec.choices) |choice| {
                    if (std.mem.eql(u8, choice.value, text)) break :blk true;
                }
                break :blk false;
            },
            .flag, .number, .text => false,
        },
        .number => switch (value) {
            .number => |number| numberInRange(spec, number),
            .flag, .choice, .text => false,
        },
        .text => switch (value) {
            .text => |text| text.len == 0 or validLanguageList(text),
            .flag, .choice, .number => false,
        },
    };
}

pub fn valueEql(a: Value, b: Value) bool {
    return switch (a) {
        .flag => |left| switch (b) {
            .flag => |right| left == right,
            .choice, .number, .text => false,
        },
        .choice => |left| switch (b) {
            .choice => |right| std.mem.eql(u8, left, right),
            .flag, .number, .text => false,
        },
        .number => |left| switch (b) {
            .number => |right| left == right,
            .flag, .choice, .text => false,
        },
        .text => |left| switch (b) {
            .text => |right| std.mem.eql(
                u8,
                std.mem.trim(u8, left, " \t\r\n"),
                std.mem.trim(u8, right, " \t\r\n"),
            ),
            .flag, .choice, .number => false,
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
        .text => null,
    };
}

pub const RawChoice = struct {
    id: SettingId,
    value: [:0]u8,
};

pub const Effective = struct {
    playback: Playback = .{},
    video: Video = .{},
    audio: Audio = .{},
    subtitles: Subtitles = .{},
    interface: Interface = .{},
    raw_choices: std.ArrayList(RawChoice) = .empty,

    pub fn deinit(self: *Effective, allocator: Allocator) void {
        for (self.raw_choices.items) |raw| allocator.free(raw.value);
        self.raw_choices.deinit(allocator);
        self.audio.deinit(allocator);
        self.subtitles.deinit(allocator);
        self.interface.deinit(allocator);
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

pub const StartupBaselines = struct {
    start_paused: ?bool = null,
    start_fullscreen: ?bool = null,
};

pub fn applyStartupBaselines(effective: *Effective, baselines: StartupBaselines) void {
    effective.playback.start_paused = baselines.start_paused;
    effective.interface.start_fullscreen = baselines.start_fullscreen;
}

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
                result.playback.setValue(allocator, spec.id, value) catch {};
            },
            .video_hwdec, .video_deinterlace, .video_rotate, .video_sync => {
                result.video.setValue(allocator, spec.id, value) catch {};
            },
            .audio_channels => {
                result.audio.setValue(allocator, spec.id, value) catch {};
            },
            .subtitles_auto_load => {
                result.subtitles.setValue(allocator, spec.id, value) catch {};
            },
            .interface_cursor_autohide => {
                result.interface.setValue(allocator, spec.id, value) catch {};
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
                .playback_keep_open_pause, .playback_shuffle => {
                    result.playback.setValue(allocator, spec.id, .{ .flag = enabled }) catch {};
                },
                .playback_start_paused, .interface_start_fullscreen => {},
                .video_interpolation => {
                    result.video.setValue(allocator, spec.id, .{ .flag = enabled }) catch {};
                },
                .audio_pitch_correction, .audio_normalize_downmix => {
                    result.audio.setValue(allocator, spec.id, .{ .flag = enabled }) catch {};
                },
                .subtitles_embedded_fonts => {
                    result.subtitles.setValue(allocator, spec.id, .{ .flag = enabled }) catch {};
                },
                .interface_cursor_autohide_fs_only => {
                    result.interface.setValue(allocator, spec.id, .{ .flag = enabled }) catch {};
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
                    result.video.setValue(allocator, spec.id, .{ .number = number }) catch {};
                },
                .audio_delay, .audio_volume_max => {
                    result.audio.setValue(allocator, spec.id, .{ .number = number }) catch {};
                },
                .subtitles_font_size, .subtitles_position, .subtitles_delay => {
                    result.subtitles.setValue(allocator, spec.id, .{ .number = number }) catch {};
                },
                else => {},
            }
        },
        .text => {
            const raw = player_ref.getPropertyString(spec.mpv_name) catch null orelse return;
            defer allocator.free(raw);
            const trimmed = std.mem.trim(u8, raw, " \t\r\n");
            if (trimmed.len == 0) return;
            switch (spec.id) {
                .audio_languages => {
                    result.audio.setValue(allocator, spec.id, .{ .text = raw }) catch {};
                },
                .subtitles_languages => {
                    result.subtitles.setValue(allocator, spec.id, .{ .text = raw }) catch {};
                },
                else => {},
            }
        },
    }
}

pub fn loadEffective(allocator: Allocator, player_ref: *player.Player, baselines: StartupBaselines) Effective {
    var result: Effective = .{};
    for (&playback_specs) |*spec| loadEffectiveSpec(allocator, player_ref, spec, &result);
    for (&video_specs) |*spec| loadEffectiveSpec(allocator, player_ref, spec, &result);
    for (&audio_specs) |*spec| loadEffectiveSpec(allocator, player_ref, spec, &result);
    for (&subtitles_specs) |*spec| loadEffectiveSpec(allocator, player_ref, spec, &result);
    for (&interface_specs) |*spec| loadEffectiveSpec(allocator, player_ref, spec, &result);
    applyStartupBaselines(&result, baselines);
    return result;
}

pub fn defaultValueForOption(name: []const u8) ?Value {
    for (playback_specs) |spec| {
        if (std.mem.eql(u8, spec.mpv_name, name)) return spec.default;
    }
    for (video_specs) |spec| {
        if (std.mem.eql(u8, spec.mpv_name, name)) return spec.default;
    }
    for (audio_specs) |spec| {
        if (std.mem.eql(u8, spec.mpv_name, name)) return spec.default;
    }
    for (subtitles_specs) |spec| {
        if (std.mem.eql(u8, spec.mpv_name, name)) return spec.default;
    }
    for (interface_specs) |spec| {
        if (std.mem.eql(u8, spec.mpv_name, name)) return spec.default;
    }
    return null;
}

test "catalog defaults match the options set at startup" {
    for (player.option_defaults) |opt| {
        try std.testing.expect(!player.isReservedOption(opt.name));
        try std.testing.expect(valueEql(.{ .choice = opt.value }, defaultValueForOption(opt.name).?));
    }
}

test "start paused is a startup-only option" {
    try std.testing.expect(isStartupOnlyOption("pause"));
    try std.testing.expect(!isStartupOnlyOption("keep-open"));
    try std.testing.expect(!isStartupOnlyOption("fullscreen"));
}

test "startup baselines seed next-start play and window state" {
    var effective: Effective = .{};
    defer effective.deinit(std.testing.allocator);
    applyStartupBaselines(&effective, .{ .start_paused = true, .start_fullscreen = false });
    try std.testing.expectEqual(@as(?bool, true), effective.playback.start_paused);
    try std.testing.expectEqual(@as(?bool, false), effective.interface.start_fullscreen);
    applyStartupBaselines(&effective, .{});
    try std.testing.expect(effective.playback.start_paused == null);
    try std.testing.expect(effective.interface.start_fullscreen == null);
}

test "playback catalog maps typed values to mpv options" {
    const allocator = std.testing.allocator;
    var playback: Playback = .{};
    try playback.setValue(allocator, .playback_keep_open, .{ .choice = "always" });
    try playback.setValue(allocator, .playback_keep_open_pause, .{ .flag = false });
    try playback.setValue(allocator, .playback_start_paused, .{ .flag = true });
    try playback.setValue(allocator, .playback_shuffle, .{ .flag = true });
    try playback.setValue(allocator, .playback_hr_seek, .{ .choice = "absolute" });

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
    try video.setValue(allocator, .video_hwdec, .{ .choice = "auto-safe" });
    try video.setValue(allocator, .video_deinterlace, .{ .choice = "auto" });
    try video.setValue(allocator, .video_rotate, .{ .choice = "90" });
    try video.setValue(allocator, .video_interpolation, .{ .flag = true });
    try video.setValue(allocator, .video_brightness, .{ .number = -25 });
    try video.setValue(allocator, .video_contrast, .{ .number = 12.5 });
    try video.setValue(allocator, .video_gamma, .{ .number = 0 });
    try video.setValue(allocator, .video_saturation, .{ .number = 10 });
    try video.setValue(allocator, .video_hue, .{ .number = -5 });
    try video.setValue(allocator, .video_sync, .{ .choice = "display-vdrop" });

    var options: std.ArrayList(MpvOption) = .empty;
    defer deinitMpvOptions(allocator, &options);
    try video.appendOptions(allocator, &options);
    try std.testing.expectEqual(@as(usize, 10), options.items.len);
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
    try std.testing.expectEqualStrings("video-sync", options.items[9].name);
    try std.testing.expectEqualStrings("display-vdrop", options.items[9].value);
    try std.testing.expect(video.definesOption("video-rotate"));
    try std.testing.expect(video.definesOption("video-sync"));
    try std.testing.expect(video.definesOption("brightness"));
    try std.testing.expect(!video.definesOption("keep-open"));
    try std.testing.expect(valueEql(.{ .number = 0 }, defaultValueForOption("brightness").?));
    try std.testing.expect(valueEql(.{ .choice = "display-resample" }, defaultValueForOption("video-sync").?));
}

test "audio catalog maps values, text and numbers to mpv options" {
    const allocator = std.testing.allocator;
    var audio: Audio = .{};
    defer audio.deinit(allocator);
    try audio.setValue(allocator, .audio_languages, .{ .text = "  eng,jpn \n" });
    try audio.setValue(allocator, .audio_pitch_correction, .{ .flag = false });
    try audio.setValue(allocator, .audio_normalize_downmix, .{ .flag = true });
    try audio.setValue(allocator, .audio_delay, .{ .number = 0.25 });
    try audio.setValue(allocator, .audio_channels, .{ .choice = "stereo" });
    try audio.setValue(allocator, .audio_volume_max, .{ .number = 200 });

    var options: std.ArrayList(MpvOption) = .empty;
    defer deinitMpvOptions(allocator, &options);
    try audio.appendOptions(allocator, &options);
    try std.testing.expectEqual(@as(usize, 6), options.items.len);
    try std.testing.expectEqualStrings("alang", options.items[0].name);
    try std.testing.expectEqualStrings("eng,jpn", options.items[0].value);
    try std.testing.expectEqualStrings("audio-pitch-correction", options.items[1].name);
    try std.testing.expectEqualStrings("no", options.items[1].value);
    try std.testing.expectEqualStrings("audio-normalize-downmix", options.items[2].name);
    try std.testing.expectEqualStrings("yes", options.items[2].value);
    try std.testing.expectEqualStrings("audio-delay", options.items[3].name);
    try std.testing.expectEqualStrings("0.25", options.items[3].value);
    try std.testing.expectEqualStrings("audio-channels", options.items[4].name);
    try std.testing.expectEqualStrings("stereo", options.items[4].value);
    try std.testing.expectEqualStrings("volume-max", options.items[5].name);
    try std.testing.expectEqualStrings("200", options.items[5].value);
    try std.testing.expect(audio.definesOption("alang"));
    try std.testing.expect(audio.definesOption("volume-max"));
    try std.testing.expect(!audio.definesOption("hwdec"));
    try std.testing.expect(valueEql(.{ .number = 130 }, defaultValueForOption("volume-max").?));
    try std.testing.expect(valueEql(.{ .choice = "auto-safe" }, defaultValueForOption("audio-channels").?));
}

test "audio catalog validates language lists and numeric ranges" {
    const allocator = std.testing.allocator;
    var audio: Audio = .{};
    defer audio.deinit(allocator);
    try std.testing.expectError(error.InvalidValue, audio.setValue(allocator, .audio_channels, .{ .choice = "7.1" }));
    try std.testing.expectError(error.InvalidValue, audio.setValue(allocator, .audio_delay, .{ .number = 3601 }));
    try std.testing.expectError(error.InvalidValue, audio.setValue(allocator, .audio_volume_max, .{ .number = 99 }));
    try std.testing.expectError(error.InvalidValue, audio.setValue(allocator, .audio_volume_max, .{ .number = 1001 }));
    try std.testing.expectError(error.InvalidValue, audio.setValue(allocator, .audio_languages, .{ .text = "eng\njpn" }));
    try std.testing.expectError(error.InvalidValue, audio.setValue(allocator, .audio_languages, .{ .flag = true }));
    var long_languages: [max_language_list + 1]u8 = @splat('a');
    try std.testing.expectError(error.InvalidValue, audio.setValue(allocator, .audio_languages, .{ .text = @ptrCast(long_languages[0..] ++ .{0}) }));

    try audio.setValue(allocator, .audio_languages, .{ .text = "eng" });
    try std.testing.expectEqualStrings("eng", audio.languages.?);
    try audio.setValue(allocator, .audio_languages, .{ .text = "   " });
    try std.testing.expectEqualStrings("", audio.languages.?);
    try std.testing.expectError(error.InvalidValue, audio.setValue(allocator, .audio_pitch_correction, .{ .number = 1 }));
}

test "subtitles catalog maps values, text and numbers to mpv options" {
    const allocator = std.testing.allocator;
    var subtitles: Subtitles = .{};
    defer subtitles.deinit(allocator);
    try subtitles.setValue(allocator, .subtitles_auto_load, .{ .choice = "fuzzy" });
    try subtitles.setValue(allocator, .subtitles_languages, .{ .text = "  eng,spa \n" });
    try subtitles.setValue(allocator, .subtitles_embedded_fonts, .{ .flag = false });
    try subtitles.setValue(allocator, .subtitles_font_size, .{ .number = 42 });
    try subtitles.setValue(allocator, .subtitles_position, .{ .number = 50 });
    try subtitles.setValue(allocator, .subtitles_delay, .{ .number = -0.5 });

    var options: std.ArrayList(MpvOption) = .empty;
    defer deinitMpvOptions(allocator, &options);
    try subtitles.appendOptions(allocator, &options);
    try std.testing.expectEqual(@as(usize, 6), options.items.len);
    try std.testing.expectEqualStrings("sub-auto", options.items[0].name);
    try std.testing.expectEqualStrings("fuzzy", options.items[0].value);
    try std.testing.expectEqualStrings("slang", options.items[1].name);
    try std.testing.expectEqualStrings("eng,spa", options.items[1].value);
    try std.testing.expectEqualStrings("embeddedfonts", options.items[2].name);
    try std.testing.expectEqualStrings("no", options.items[2].value);
    try std.testing.expectEqualStrings("sub-font-size", options.items[3].name);
    try std.testing.expectEqualStrings("42", options.items[3].value);
    try std.testing.expectEqualStrings("sub-pos", options.items[4].name);
    try std.testing.expectEqualStrings("50", options.items[4].value);
    try std.testing.expectEqualStrings("sub-delay", options.items[5].name);
    try std.testing.expectEqualStrings("-0.5", options.items[5].value);
    try std.testing.expect(subtitles.definesOption("slang"));
    try std.testing.expect(subtitles.definesOption("sub-delay"));
    try std.testing.expect(!subtitles.definesOption("alang"));
    try std.testing.expect(valueEql(.{ .choice = "exact" }, defaultValueForOption("sub-auto").?));
    try std.testing.expect(valueEql(.{ .flag = true }, defaultValueForOption("embeddedfonts").?));
    try std.testing.expect(valueEql(.{ .number = 38 }, defaultValueForOption("sub-font-size").?));
    try std.testing.expect(valueEql(.{ .number = 100 }, defaultValueForOption("sub-pos").?));
}

test "subtitles catalog validates choices and numeric ranges" {
    const allocator = std.testing.allocator;
    var subtitles: Subtitles = .{};
    defer subtitles.deinit(allocator);
    try std.testing.expectError(error.InvalidValue, subtitles.setValue(allocator, .subtitles_auto_load, .{ .choice = "sometimes" }));
    try std.testing.expectError(error.InvalidValue, subtitles.setValue(allocator, .subtitles_embedded_fonts, .{ .choice = "yes" }));
    try std.testing.expectError(error.InvalidValue, subtitles.setValue(allocator, .subtitles_font_size, .{ .number = 0 }));
    try std.testing.expectError(error.InvalidValue, subtitles.setValue(allocator, .subtitles_font_size, .{ .number = 9001 }));
    try std.testing.expectError(error.InvalidValue, subtitles.setValue(allocator, .subtitles_position, .{ .number = 151 }));
    try std.testing.expectError(error.InvalidValue, subtitles.setValue(allocator, .subtitles_position, .{ .number = -1 }));
    try std.testing.expectError(error.InvalidValue, subtitles.setValue(allocator, .subtitles_delay, .{ .number = 3601 }));
    try std.testing.expectError(error.InvalidValue, subtitles.setValue(allocator, .subtitles_languages, .{ .text = "eng\nspa" }));
    try std.testing.expectError(error.InvalidValue, subtitles.setValue(allocator, .subtitles_languages, .{ .flag = true }));
    try std.testing.expectError(error.InvalidValue, subtitles.setValue(allocator, .audio_delay, .{ .number = 1 }));
    try subtitles.setValue(allocator, .subtitles_languages, .{ .text = "   " });
    try std.testing.expectEqualStrings("", subtitles.languages.?);
}

test "interface catalog maps mpv options and keeps app preferences separate" {
    const allocator = std.testing.allocator;
    var interface: Interface = .{};
    try std.testing.expect(interface.isEmpty());
    interface.theme = .native_gtk;
    try std.testing.expect(!interface.isEmpty());
    try std.testing.expect(!(Interface{ .seek_wave = false }).isEmpty());
    try std.testing.expect(!(Interface{ .window_buttons = true }).isEmpty());
    try std.testing.expect(validLanguageCode("de"));
    try std.testing.expect(validLanguageCode("pt_BR"));
    try std.testing.expect(!validLanguageCode(""));
    try std.testing.expect(!validLanguageCode("../de"));
    try std.testing.expect(!(Interface{ .controls_opacity = 80 }).isEmpty());
    try interface.setValue(allocator, .interface_cursor_autohide, .{ .choice = "2000" });
    try interface.setValue(allocator, .interface_cursor_autohide_fs_only, .{ .flag = true });
    try interface.setValue(allocator, .interface_start_fullscreen, .{ .flag = true });

    var options: std.ArrayList(MpvOption) = .empty;
    defer deinitMpvOptions(allocator, &options);
    try interface.appendOptions(allocator, &options);
    try std.testing.expectEqual(@as(usize, 3), options.items.len);
    try std.testing.expectEqualStrings("cursor-autohide", options.items[0].name);
    try std.testing.expectEqualStrings("2000", options.items[0].value);
    try std.testing.expectEqualStrings("cursor-autohide-fs-only", options.items[1].name);
    try std.testing.expectEqualStrings("yes", options.items[1].value);
    try std.testing.expectEqualStrings("fullscreen", options.items[2].name);
    try std.testing.expectEqualStrings("yes", options.items[2].value);
    try std.testing.expect(interface.definesOption("fullscreen"));
    try std.testing.expect(!interface.definesOption("alang"));
    try std.testing.expect(valueEql(.{ .choice = "1000" }, defaultValueForOption("cursor-autohide").?));
    try std.testing.expect(valueEql(.{ .flag = false }, defaultValueForOption("fullscreen").?));
}

test "interface catalog validates cursor choices" {
    const allocator = std.testing.allocator;
    var interface: Interface = .{};
    try std.testing.expectError(error.InvalidValue, interface.setValue(allocator, .interface_cursor_autohide, .{ .choice = "1500" }));
    try std.testing.expectError(error.InvalidValue, interface.setValue(allocator, .interface_cursor_autohide_fs_only, .{ .choice = "yes" }));
    try std.testing.expectEqual(CursorAutohide.ms3000, parseCursorAutohide("3000").?);
    try std.testing.expect(parseCursorAutohide("1500") == null);
}

test "playback catalog validates value kinds and choices" {
    const allocator = std.testing.allocator;
    var playback: Playback = .{};
    try std.testing.expectError(error.InvalidValue, playback.setValue(allocator, .playback_keep_open, .{ .flag = true }));
    try std.testing.expectError(error.InvalidValue, playback.setValue(allocator, .playback_keep_open, .{ .choice = "maybe" }));
    try std.testing.expectError(error.InvalidValue, playback.setValue(allocator, .playback_keep_open_pause, .{ .choice = "yes" }));
    try std.testing.expectError(error.InvalidValue, playback.setValue(allocator, .playback_hr_seek, .{ .choice = "sometimes" }));
    try std.testing.expectError(error.InvalidValue, playback.setValue(allocator, .video_brightness, .{ .number = 10 }));
    try playback.setValue(allocator, .playback_hr_seek, .{ .choice = "always" });
    try std.testing.expectEqual(HrSeek.always, playback.hr_seek.?);
}

test "video catalog validates values and ranges" {
    const allocator = std.testing.allocator;
    var video: Video = .{};
    try std.testing.expectError(error.InvalidValue, video.setValue(allocator, .video_hwdec, .{ .choice = "nvdec" }));
    try std.testing.expectError(error.InvalidValue, video.setValue(allocator, .video_deinterlace, .{ .choice = "sometimes" }));
    try std.testing.expectError(error.InvalidValue, video.setValue(allocator, .video_rotate, .{ .choice = "45" }));
    try std.testing.expectError(error.InvalidValue, video.setValue(allocator, .video_sync, .{ .choice = "sometimes" }));
    try std.testing.expectError(error.InvalidValue, video.setValue(allocator, .video_interpolation, .{ .number = 1 }));
    try std.testing.expectError(error.InvalidValue, video.setValue(allocator, .video_brightness, .{ .number = 101 }));
    try std.testing.expectError(error.InvalidValue, video.setValue(allocator, .video_brightness, .{ .number = -101 }));
    try std.testing.expectError(error.InvalidValue, video.setValue(allocator, .video_brightness, .{ .number = std.math.nan(f64) }));
    try std.testing.expectError(error.InvalidValue, video.setValue(allocator, .video_brightness, .{ .flag = true }));
    try std.testing.expectError(error.InvalidValue, video.setValue(allocator, .playback_shuffle, .{ .flag = true }));
    try video.setValue(allocator, .video_brightness, .{ .number = 100 });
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
    try std.testing.expect(valueEql(.{ .text = "eng " }, .{ .text = "eng" }));
    try std.testing.expect(valueEql(.{ .text = " " }, .{ .text = "" }));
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
