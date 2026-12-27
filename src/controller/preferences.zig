// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const glib = @import("glib2");
const appearance = @import("appearance.zig");
const bounded_file = @import("bounded_file.zig");
const player = @import("../player/player.zig");
const settings = @import("settings.zig");

pub const schema_version: u32 = 4;
pub const max_options: usize = 64;
pub const max_file_bytes: usize = 131072;
pub const max_option_name: usize = 64;
pub const max_option_value: usize = 512;

pub const Option = struct {
    name: [:0]u8,
    value: [:0]u8,

    pub fn deinit(self: *Option, allocator: std.mem.Allocator) void {
        allocator.free(self.name);
        allocator.free(self.value);
    }
};

pub const Preferences = struct {
    mpv_options: std.ArrayList(Option) = .empty,
    playback: settings.Playback = .{},
    video: settings.Video = .{},
    audio: settings.Audio = .{},
    subtitles: settings.Subtitles = .{},
    interface: settings.Interface = .{},

    pub fn deinit(self: *Preferences, allocator: std.mem.Allocator) void {
        for (self.mpv_options.items) |*option| option.deinit(allocator);
        self.mpv_options.deinit(allocator);
        self.audio.deinit(allocator);
        self.subtitles.deinit(allocator);
        self.interface.deinit(allocator);
        self.* = .{};
    }
};

pub const ParseError = error{
    OutOfMemory,
    FileTooLarge,
    InvalidJson,
    UnsupportedVersion,
    TooManyOptions,
    InvalidOptionName,
    InvalidOptionValue,
    DuplicateOption,
    ReservedOption,
    InvalidSettingValue,
    ConflictingOption,
};

pub fn validateOptionName(name: []const u8) ParseError!void {
    if (name.len == 0 or name.len > max_option_name) return error.InvalidOptionName;
    if (!std.unicode.utf8ValidateSlice(name)) return error.InvalidOptionName;
    for (name) |ch| {
        const valid = std.ascii.isAlphanumeric(ch) or ch == '_' or ch == '-' or ch == '.';
        if (!valid) return error.InvalidOptionName;
    }
}

pub fn validateOptionValue(value: []const u8) ParseError!void {
    if (value.len == 0 or value.len > max_option_value) return error.InvalidOptionValue;
    if (!std.unicode.utf8ValidateSlice(value)) return error.InvalidOptionValue;
    for (value) |ch| {
        if (ch == 0 or ch < 0x20 or ch == 0x7f) return error.InvalidOptionValue;
    }
}

pub fn validateOption(name: []const u8, value: []const u8) ParseError!void {
    try validateOptionName(name);
    try validateOptionValue(value);
}

pub fn validateOptions(options: []const Option) ParseError!void {
    if (options.len > max_options) return error.TooManyOptions;
    for (options, 0..) |option, index| {
        try validateOption(option.name, option.value);
        if (player.isReservedOption(option.name)) return error.ReservedOption;
        for (options[0..index]) |previous| {
            if (std.mem.eql(u8, previous.name, option.name)) return error.DuplicateOption;
        }
    }
}

pub fn reservedOptionName(options: []const Option) ?[]const u8 {
    for (options) |option| {
        if (player.isReservedOption(option.name)) return option.name;
    }
    return null;
}

fn validateSettingSection(section: anytype, specs: []const settings.OptionSpec) ParseError!void {
    for (specs) |*spec| {
        if (section.getValue(spec.id)) |value| {
            if (!settings.validValue(spec, value)) return error.InvalidSettingValue;
        }
    }
}

pub fn validatePreferences(prefs: *const Preferences) ParseError!void {
    try validateOptions(prefs.mpv_options.items);
    if (prefs.video.rotate) |degrees| {
        if (!settings.validVideoRotate(degrees)) return error.InvalidSettingValue;
    }
    try validateSettingSection(&prefs.playback, &settings.playback_specs);
    try validateSettingSection(&prefs.video, &settings.video_specs);
    try validateSettingSection(&prefs.audio, &settings.audio_specs);
    try validateSettingSection(&prefs.subtitles, &settings.subtitles_specs);
    try validateSettingSection(&prefs.interface, &settings.interface_specs);
    if (prefs.interface.controls_opacity > 100) return error.InvalidSettingValue;
    if (prefs.interface.language) |code| {
        if (!settings.validLanguageCode(code)) return error.InvalidSettingValue;
    }
    if (conflictingOptionName(prefs) != null) return error.ConflictingOption;
}

pub fn duplicateOptionName(options: []const Option) ?[]const u8 {
    for (options, 0..) |option, index| {
        for (options[0..index]) |previous| {
            if (std.mem.eql(u8, previous.name, option.name)) return option.name;
        }
    }
    return null;
}

pub fn conflictingOptionName(prefs: *const Preferences) ?[]const u8 {
    for (prefs.mpv_options.items) |option| {
        if (prefs.playback.definesOption(option.name) or
            prefs.video.definesOption(option.name) or
            prefs.audio.definesOption(option.name) or
            prefs.subtitles.definesOption(option.name) or
            prefs.interface.definesOption(option.name))
        {
            return option.name;
        }
    }
    return null;
}

const FileOption = struct {
    name: []const u8,
    value: []const u8,
};

const FilePlayback = struct {
    keep_open: ?[]const u8 = null,
    keep_open_pause: ?bool = null,
    start_paused: ?bool = null,
    shuffle: ?bool = null,
    hr_seek: ?[]const u8 = null,
};

const FileVideo = struct {
    hwdec: ?[]const u8 = null,
    deinterlace: ?[]const u8 = null,
    rotate: ?u16 = null,
    interpolation: ?bool = null,
    brightness: ?f64 = null,
    contrast: ?f64 = null,
    gamma: ?f64 = null,
    saturation: ?f64 = null,
    hue: ?f64 = null,
};

const FileAudio = struct {
    languages: ?[]const u8 = null,
    pitch_correction: ?bool = null,
    normalize_downmix: ?bool = null,
    delay: ?f64 = null,
    channels: ?[]const u8 = null,
    volume_max: ?f64 = null,
};

const FileSubtitles = struct {
    auto_load: ?[]const u8 = null,
    languages: ?[]const u8 = null,
    embedded_fonts: ?bool = null,
    font_size: ?f64 = null,
    position: ?f64 = null,
    delay: ?f64 = null,
};

const FileInterface = struct {
    theme: ?[]const u8 = null,
    controls_hide: ?[]const u8 = null,
    seek_wave: ?bool = null,
    window_buttons: ?bool = null,
    controls_opacity: ?u8 = null,
    language: ?[]const u8 = null,
    cursor_autohide: ?[]const u8 = null,
    cursor_autohide_fs_only: ?bool = null,
    start_fullscreen: ?bool = null,
};

const FileDocument = struct {
    version: u32,
    mpv_options: []const FileOption = &.{},
    playback: ?FilePlayback = null,
    video: ?FileVideo = null,
    audio: ?FileAudio = null,
    subtitles: ?FileSubtitles = null,
    interface: ?FileInterface = null,
};

fn setVideoNumber(allocator: std.mem.Allocator, video: *settings.Video, id: settings.SettingId, value: f64) ParseError!void {
    video.setValue(allocator, id, .{ .number = value }) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.InvalidValue => error.InvalidSettingValue,
    };
}

fn setAudioNumber(allocator: std.mem.Allocator, audio: *settings.Audio, id: settings.SettingId, value: f64) ParseError!void {
    audio.setValue(allocator, id, .{ .number = value }) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.InvalidValue => error.InvalidSettingValue,
    };
}

fn setSubtitleNumber(allocator: std.mem.Allocator, subtitles: *settings.Subtitles, id: settings.SettingId, value: f64) ParseError!void {
    subtitles.setValue(allocator, id, .{ .number = value }) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.InvalidValue => error.InvalidSettingValue,
    };
}

pub fn parse(allocator: std.mem.Allocator, bytes: []const u8) ParseError!Preferences {
    if (bytes.len > max_file_bytes) return error.FileTooLarge;
    var parsed = std.json.parseFromSlice(FileDocument, allocator, bytes, .{
        .allocate = .alloc_always,
        .ignore_unknown_fields = false,
        .duplicate_field_behavior = .@"error",
    }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.InvalidJson,
    };
    defer parsed.deinit();

    if (parsed.value.version < 1 or parsed.value.version > schema_version) return error.UnsupportedVersion;
    if (parsed.value.version == 1 and (parsed.value.playback != null or parsed.value.video != null or parsed.value.audio != null or parsed.value.subtitles != null or parsed.value.interface != null)) return error.InvalidJson;
    const options = parsed.value.mpv_options;
    if (options.len > max_options) return error.TooManyOptions;

    var result: Preferences = .{};
    errdefer result.deinit(allocator);
    for (options, 0..) |option, index| {
        try validateOption(option.name, option.value);
        for (options[0..index]) |previous| {
            if (std.mem.eql(u8, previous.name, option.name)) return error.DuplicateOption;
        }
        const name = try allocator.dupeSentinel(u8, option.name, 0);
        errdefer allocator.free(name);
        const value = try allocator.dupeSentinel(u8, option.value, 0);
        errdefer allocator.free(value);
        try result.mpv_options.append(allocator, .{ .name = name, .value = value });
    }
    if (parsed.value.version >= 2) {
        if (parsed.value.playback) |file_playback| {
            if (file_playback.keep_open) |text| {
                result.playback.keep_open = settings.parseKeepOpen(text) orelse return error.InvalidSettingValue;
            }
            result.playback.keep_open_pause = file_playback.keep_open_pause;
            result.playback.start_paused = file_playback.start_paused;
            result.playback.shuffle = file_playback.shuffle;
            if (file_playback.hr_seek) |text| {
                result.playback.hr_seek = settings.parseHrSeek(text) orelse return error.InvalidSettingValue;
            }
        }
        if (parsed.value.video) |file_video| {
            if (file_video.hwdec) |text| {
                result.video.hwdec = settings.parseHwdec(text) orelse return error.InvalidSettingValue;
            }
            if (file_video.deinterlace) |text| {
                result.video.deinterlace = settings.parseDeinterlace(text) orelse return error.InvalidSettingValue;
            }
            if (file_video.rotate) |degrees| {
                if (!settings.validVideoRotate(degrees)) return error.InvalidSettingValue;
                result.video.rotate = degrees;
            }
            result.video.interpolation = file_video.interpolation;
            if (file_video.brightness) |value| try setVideoNumber(allocator, &result.video, .video_brightness, value);
            if (file_video.contrast) |value| try setVideoNumber(allocator, &result.video, .video_contrast, value);
            if (file_video.gamma) |value| try setVideoNumber(allocator, &result.video, .video_gamma, value);
            if (file_video.saturation) |value| try setVideoNumber(allocator, &result.video, .video_saturation, value);
            if (file_video.hue) |value| try setVideoNumber(allocator, &result.video, .video_hue, value);
        }
        if (parsed.value.audio) |file_audio| {
            if (file_audio.languages) |text| {
                const trimmed = std.mem.trim(u8, text, " \t\r\n");
                if (trimmed.len > 0 and !settings.validLanguageList(trimmed)) return error.InvalidSettingValue;
                result.audio.languages = try allocator.dupeSentinel(u8, trimmed, 0);
            }
            result.audio.pitch_correction = file_audio.pitch_correction;
            result.audio.normalize_downmix = file_audio.normalize_downmix;
            if (file_audio.delay) |value| try setAudioNumber(allocator, &result.audio, .audio_delay, value);
            if (file_audio.channels) |text| {
                result.audio.channels = settings.parseAudioChannels(text) orelse return error.InvalidSettingValue;
            }
            if (file_audio.volume_max) |value| try setAudioNumber(allocator, &result.audio, .audio_volume_max, value);
        }
        if (parsed.value.subtitles) |file_subtitles| {
            if (file_subtitles.auto_load) |text| {
                result.subtitles.auto_load = settings.parseSubAuto(text) orelse return error.InvalidSettingValue;
            }
            if (file_subtitles.languages) |text| {
                const trimmed = std.mem.trim(u8, text, " \t\r\n");
                if (trimmed.len > 0 and !settings.validLanguageList(trimmed)) return error.InvalidSettingValue;
                result.subtitles.languages = try allocator.dupeSentinel(u8, trimmed, 0);
            }
            result.subtitles.embedded_fonts = file_subtitles.embedded_fonts;
            if (file_subtitles.font_size) |value| try setSubtitleNumber(allocator, &result.subtitles, .subtitles_font_size, value);
            if (file_subtitles.position) |value| try setSubtitleNumber(allocator, &result.subtitles, .subtitles_position, value);
            if (file_subtitles.delay) |value| try setSubtitleNumber(allocator, &result.subtitles, .subtitles_delay, value);
        }
        if (parsed.value.interface) |file_interface| {
            if (file_interface.theme) |text| {
                result.interface.theme = appearance.parseThemeMode(text) orelse return error.InvalidSettingValue;
            }
            if (file_interface.controls_hide) |text| {
                result.interface.controls_hide = settings.parseControlsHide(text) orelse return error.InvalidSettingValue;
            }
            result.interface.seek_wave = file_interface.seek_wave orelse true;
            result.interface.window_buttons = file_interface.window_buttons orelse false;
            result.interface.controls_opacity = file_interface.controls_opacity orelse 100;
            if (file_interface.language) |text| {
                const trimmed = std.mem.trim(u8, text, " \t\r\n");
                if (trimmed.len > 0) {
                    if (!settings.validLanguageCode(trimmed)) return error.InvalidSettingValue;
                    result.interface.language = try allocator.dupeSentinel(u8, trimmed, 0);
                }
            }
            if (file_interface.cursor_autohide) |text| {
                result.interface.cursor_autohide = settings.parseCursorAutohide(text) orelse return error.InvalidSettingValue;
            }
            result.interface.cursor_autohide_fs_only = file_interface.cursor_autohide_fs_only;
            result.interface.start_fullscreen = file_interface.start_fullscreen;
        }
    }
    try validatePreferences(&result);
    return result;
}

/// The lowest version that covers the file, so older builds can still read it.
fn fileVersion(prefs: *const Preferences) u32 {
    const interface = &prefs.interface;
    if (interface.language != null) return 4;
    return if (interface.seek_wave and !interface.window_buttons and interface.controls_opacity == 100) 2 else 3;
}

pub fn serialize(allocator: std.mem.Allocator, prefs: *const Preferences) ParseError![]u8 {
    try validatePreferences(prefs);
    const out_options = allocator.alloc(FileOption, prefs.mpv_options.items.len) catch return error.OutOfMemory;
    defer allocator.free(out_options);
    for (prefs.mpv_options.items, 0..) |option, index| {
        out_options[index] = .{ .name = option.name, .value = option.value };
    }
    const out_playback: ?FilePlayback = if (prefs.playback.isEmpty()) null else .{
        .keep_open = if (prefs.playback.keep_open) |value| value.text() else null,
        .keep_open_pause = prefs.playback.keep_open_pause,
        .start_paused = prefs.playback.start_paused,
        .shuffle = prefs.playback.shuffle,
        .hr_seek = if (prefs.playback.hr_seek) |value| value.text() else null,
    };
    const out_video: ?FileVideo = if (prefs.video.isEmpty()) null else .{
        .hwdec = if (prefs.video.hwdec) |value| value.text() else null,
        .deinterlace = if (prefs.video.deinterlace) |value| value.text() else null,
        .rotate = prefs.video.rotate,
        .interpolation = prefs.video.interpolation,
        .brightness = prefs.video.brightness,
        .contrast = prefs.video.contrast,
        .gamma = prefs.video.gamma,
        .saturation = prefs.video.saturation,
        .hue = prefs.video.hue,
    };
    const out_audio: ?FileAudio = if (prefs.audio.isEmpty()) null else .{
        .languages = prefs.audio.languages,
        .pitch_correction = prefs.audio.pitch_correction,
        .normalize_downmix = prefs.audio.normalize_downmix,
        .delay = prefs.audio.delay,
        .channels = if (prefs.audio.channels) |value| value.text() else null,
        .volume_max = prefs.audio.volume_max,
    };
    const out_subtitles: ?FileSubtitles = if (prefs.subtitles.isEmpty()) null else .{
        .auto_load = if (prefs.subtitles.auto_load) |value| value.text() else null,
        .languages = prefs.subtitles.languages,
        .embedded_fonts = prefs.subtitles.embedded_fonts,
        .font_size = prefs.subtitles.font_size,
        .position = prefs.subtitles.position,
        .delay = prefs.subtitles.delay,
    };
    const out_interface: ?FileInterface = if (prefs.interface.isEmpty()) null else .{
        .theme = if (prefs.interface.theme != .follow_pearl) appearance.themeModeText(prefs.interface.theme) else null,
        .controls_hide = if (prefs.interface.controls_hide != .always) prefs.interface.controls_hide.text() else null,
        .seek_wave = if (prefs.interface.seek_wave) null else false,
        .window_buttons = if (prefs.interface.window_buttons) true else null,
        .controls_opacity = if (prefs.interface.controls_opacity != 100) prefs.interface.controls_opacity else null,
        .language = prefs.interface.language,
        .cursor_autohide = if (prefs.interface.cursor_autohide) |value| value.text() else null,
        .cursor_autohide_fs_only = prefs.interface.cursor_autohide_fs_only,
        .start_fullscreen = prefs.interface.start_fullscreen,
    };
    const bytes = std.json.Stringify.valueAlloc(allocator, FileDocument{
        .version = fileVersion(prefs),
        .mpv_options = out_options,
        .playback = out_playback,
        .video = out_video,
        .audio = out_audio,
        .subtitles = out_subtitles,
        .interface = out_interface,
    }, .{ .whitespace = .indent_2, .emit_null_optional_fields = false }) catch return error.OutOfMemory;
    if (bytes.len > max_file_bytes) {
        allocator.free(bytes);
        return error.FileTooLarge;
    }
    return bytes;
}
pub const Paths = struct {
    main: [:0]u8,
    last_good: [:0]u8,
    mpv_config: [:0]u8,

    pub fn initDefault(allocator: std.mem.Allocator) !Paths {
        return initDir(allocator, std.mem.span(glib.getUserConfigDir()));
    }

    pub fn initDir(allocator: std.mem.Allocator, config_home: []const u8) !Paths {
        const main = try std.fmt.allocPrintSentinel(allocator, "{s}/onda/preferences.json", .{config_home}, 0);
        errdefer allocator.free(main);
        const last_good = try std.fmt.allocPrintSentinel(allocator, "{s}/onda/last-good.json", .{config_home}, 0);
        errdefer allocator.free(last_good);
        const mpv_config = try std.fmt.allocPrintSentinel(allocator, "{s}/onda/mpv", .{config_home}, 0);
        return .{ .main = main, .last_good = last_good, .mpv_config = mpv_config };
    }

    pub fn deinit(self: *Paths, allocator: std.mem.Allocator) void {
        allocator.free(self.main);
        allocator.free(self.last_good);
        allocator.free(self.mpv_config);
        self.* = undefined;
    }
};

pub const LoadSource = enum { defaults, main, last_good };

pub const ReadProblem = enum { io, too_large, not_regular };

pub const LoadResult = struct {
    preferences: Preferences,
    source: LoadSource,
    replaced_invalid: bool = false,
    read_problem: ?ReadProblem = null,
};

fn readProblem(err: bounded_file.ReadError) ReadProblem {
    return switch (err) {
        error.OutOfMemory => unreachable,
        error.ReadFailed => .io,
        error.FileTooLarge => .too_large,
        error.NotRegular => .not_regular,
    };
}

fn writeAtomic(path: [:0]const u8, bytes: []const u8) !void {
    var err: ?*glib.Error = null;
    const ok = glib.fileSetContentsFull(
        path.ptr,
        bytes.ptr,
        @intCast(bytes.len),
        .{ .consistent = true },
        0o600,
        &err,
    );
    if (ok == 0) {
        if (err) |e| e.free();
        return error.SaveFailed;
    }
    if (err) |e| e.free();
}

pub fn load(allocator: std.mem.Allocator, paths: Paths) error{OutOfMemory}!LoadResult {
    var replaced_invalid = false;
    var problem: ?ReadProblem = null;
    if (bounded_file.readBounded(allocator, paths.main, max_file_bytes)) |maybe_bytes| {
        if (maybe_bytes) |bytes| {
            defer allocator.free(bytes);
            if (parse(allocator, bytes)) |prefs| {
                return .{ .preferences = prefs, .source = .main };
            } else |err| {
                if (err == error.OutOfMemory) return error.OutOfMemory;
                replaced_invalid = true;
            }
        } else {
            return .{ .preferences = .{}, .source = .defaults };
        }
    } else |err| {
        if (err == error.OutOfMemory) return error.OutOfMemory;
        problem = readProblem(err);
        replaced_invalid = true;
    }

    if (bounded_file.readBounded(allocator, paths.last_good, max_file_bytes)) |maybe_bytes| {
        if (maybe_bytes) |bytes| {
            defer allocator.free(bytes);
            if (parse(allocator, bytes)) |prefs| {
                return .{ .preferences = prefs, .source = .last_good, .replaced_invalid = replaced_invalid, .read_problem = problem };
            } else |err| {
                if (err == error.OutOfMemory) return error.OutOfMemory;
            }
        }
    } else |err| {
        if (err == error.OutOfMemory) return error.OutOfMemory;
        if (problem == null) problem = readProblem(err);
        replaced_invalid = true;
    }

    return .{ .preferences = .{}, .source = .defaults, .replaced_invalid = replaced_invalid, .read_problem = problem };
}

fn savedByNewerVersion(allocator: std.mem.Allocator, path: [:0]const u8) error{OutOfMemory}!bool {
    const maybe_bytes = bounded_file.readBounded(allocator, path, max_file_bytes) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return false,
    };
    const bytes = maybe_bytes orelse return false;
    defer allocator.free(bytes);
    const parsed = std.json.parseFromSlice(struct { version: u32 }, allocator, bytes, .{
        .ignore_unknown_fields = true,
    }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return false,
    };
    defer parsed.deinit();
    return parsed.value.version > schema_version;
}

pub fn save(allocator: std.mem.Allocator, paths: Paths, prefs: *const Preferences) !void {
    if (try savedByNewerVersion(allocator, paths.main)) return error.NewerVersion;

    const bytes = try serialize(allocator, prefs);
    defer allocator.free(bytes);

    const parent_slice = std.fs.path.dirname(paths.main) orelse "/";
    const parent = try allocator.dupeSentinel(u8, parent_slice, 0);
    defer allocator.free(parent);
    if (glib.mkdirWithParents(parent.ptr, 0o700) != 0) return error.CreateDirectoryFailed;

    try writeAtomic(paths.main, bytes);
    writeAtomic(paths.last_good, bytes) catch |err| {
        std.log.warn("could not update preferences last-known-good copy: {s}", .{@errorName(err)});
    };
}

test "preferences validate and round-trip mpv options" {
    const allocator = std.testing.allocator;

    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);
    try prefs.mpv_options.append(allocator, .{
        .name = try allocator.dupeSentinel(u8, "hwdec", 0),
        .value = try allocator.dupeSentinel(u8, "auto-safe", 0),
    });

    const bytes = try serialize(allocator, &prefs);
    defer allocator.free(bytes);
    var parsed = try parse(allocator, bytes);
    defer parsed.deinit(allocator);
    try std.testing.expectEqual(@as(usize, 1), parsed.mpv_options.items.len);
    try std.testing.expectEqualStrings("hwdec", parsed.mpv_options.items[0].name);
    try std.testing.expectEqualStrings("auto-safe", parsed.mpv_options.items[0].value);
}

test "preferences maximum schema stays within the file bound" {
    const allocator = std.testing.allocator;
    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);
    var unsafe_value: [max_option_value]u8 = undefined;
    @memset(&unsafe_value, '"');
    var name_buffer: [max_option_name]u8 = undefined;
    var index: usize = 0;
    while (index < max_options) : (index += 1) {
        const name = try std.fmt.bufPrint(&name_buffer, "option_{d:0>4}", .{index});
        try prefs.mpv_options.append(allocator, .{
            .name = try allocator.dupeSentinel(u8, name, 0),
            .value = try allocator.dupeSentinel(u8, &unsafe_value, 0),
        });
    }
    const bytes = try serialize(allocator, &prefs);
    defer allocator.free(bytes);
    try std.testing.expect(bytes.len <= max_file_bytes);
    var parsed = try parse(allocator, bytes);
    defer parsed.deinit(allocator);
    try std.testing.expectEqual(max_options, parsed.mpv_options.items.len);
}

test "preferences report duplicate and managed-conflict option names" {
    const allocator = std.testing.allocator;
    var duplicates = [_]Option{
        .{ .name = try allocator.dupeSentinel(u8, "speed", 0), .value = try allocator.dupeSentinel(u8, "1", 0) },
        .{ .name = try allocator.dupeSentinel(u8, "volume", 0), .value = try allocator.dupeSentinel(u8, "50", 0) },
        .{ .name = try allocator.dupeSentinel(u8, "speed", 0), .value = try allocator.dupeSentinel(u8, "2", 0) },
    };
    defer for (&duplicates) |*option| option.deinit(allocator);
    try std.testing.expectEqualStrings("speed", duplicateOptionName(&duplicates).?);
    try std.testing.expect(duplicateOptionName(duplicates[0..2]) == null);

    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);
    try prefs.video.setValue(allocator, .video_hwdec, .{ .choice = "auto" });
    try prefs.mpv_options.append(allocator, .{
        .name = try allocator.dupeSentinel(u8, "speed", 0),
        .value = try allocator.dupeSentinel(u8, "1", 0),
    });
    try std.testing.expect(conflictingOptionName(&prefs) == null);
    try prefs.mpv_options.append(allocator, .{
        .name = try allocator.dupeSentinel(u8, "hwdec", 0),
        .value = try allocator.dupeSentinel(u8, "no", 0),
    });
    try std.testing.expectEqualStrings("hwdec", conflictingOptionName(&prefs).?);
}

test "preferences reject malformed, unknown, duplicate and invalid options" {
    const allocator = std.testing.allocator;

    try std.testing.expectError(error.InvalidJson, parse(allocator, "{\"version\":1,\"unknown\":true}"));
    try std.testing.expectError(error.UnsupportedVersion, parse(allocator, "{\"version\":5}"));
    try std.testing.expectError(error.InvalidJson, parse(allocator, "{\"version\":2,\"unknown\":true}"));
    try std.testing.expectError(error.InvalidOptionName, parse(allocator, "{\"version\":1,\"mpv_options\":[{\"name\":\"bad name\",\"value\":\"1\"}]}"));
    try std.testing.expectError(error.InvalidOptionValue, parse(allocator, "{\"version\":1,\"mpv_options\":[{\"name\":\"speed\",\"value\":\"\"}]}"));
    try std.testing.expectError(error.DuplicateOption, parse(allocator, "{\"version\":1,\"mpv_options\":[{\"name\":\"speed\",\"value\":\"1\"},{\"name\":\"speed\",\"value\":\"2\"}]}"));
    try std.testing.expectError(error.ReservedOption, parse(allocator, "{\"version\":1,\"mpv_options\":[{\"name\":\"vo\",\"value\":\"gpu\"}]}"));
    try std.testing.expectError(error.ReservedOption, parse(allocator, "{\"version\":1,\"mpv_options\":[{\"name\":\"config-dir\",\"value\":\"/tmp/mpv\"}]}"));
    try std.testing.expectError(error.ReservedOption, parse(allocator, "{\"version\":2,\"mpv_options\":[{\"name\":\"fullscreen\",\"value\":\"yes\"},{\"name\":\"config\",\"value\":\"no\"}]}"));
}

test "preferences migrate v1 and round-trip typed playback overrides" {
    const allocator = std.testing.allocator;

    var migrated = try parse(allocator, "{\"version\":1,\"mpv_options\":[{\"name\":\"speed\",\"value\":\"1.25\"}]}");
    defer migrated.deinit(allocator);
    try std.testing.expectEqual(@as(usize, 1), migrated.mpv_options.items.len);
    try std.testing.expect(migrated.playback.isEmpty());

    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);
    try prefs.playback.setValue(allocator, .playback_keep_open, .{ .choice = "always" });
    try prefs.playback.setValue(allocator, .playback_keep_open_pause, .{ .flag = false });
    try prefs.playback.setValue(allocator, .playback_start_paused, .{ .flag = true });
    try prefs.playback.setValue(allocator, .playback_shuffle, .{ .flag = true });
    try prefs.playback.setValue(allocator, .playback_hr_seek, .{ .choice = "absolute" });

    const bytes = try serialize(allocator, &prefs);
    defer allocator.free(bytes);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"version\": 2") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"playback\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "null") == null);

    var parsed = try parse(allocator, bytes);
    defer parsed.deinit(allocator);
    try std.testing.expectEqual(settings.KeepOpen.always, parsed.playback.keep_open.?);
    try std.testing.expectEqual(@as(?bool, false), parsed.playback.keep_open_pause);
    try std.testing.expectEqual(@as(?bool, true), parsed.playback.start_paused);
    try std.testing.expectEqual(@as(?bool, true), parsed.playback.shuffle);
    try std.testing.expectEqual(settings.HrSeek.absolute, parsed.playback.hr_seek.?);

    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"playback\":{\"keep_open\":\"maybe\"}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"playback\":{\"hr_seek\":\"alwaysish\"}}"));
    try std.testing.expectError(error.InvalidJson, parse(allocator, "{\"version\":1,\"playback\":{\"keep_open\":\"no\"}}"));
    try std.testing.expectError(error.ConflictingOption, parse(allocator, "{\"version\":2,\"playback\":{\"keep_open\":\"yes\"},\"mpv_options\":[{\"name\":\"keep-open\",\"value\":\"no\"}]}"));
}

test "preferences round-trip typed video overrides and reject invalid values" {
    const allocator = std.testing.allocator;

    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);
    try prefs.video.setValue(allocator, .video_hwdec, .{ .choice = "auto-safe" });
    try prefs.video.setValue(allocator, .video_deinterlace, .{ .choice = "auto" });
    try prefs.video.setValue(allocator, .video_rotate, .{ .choice = "90" });
    try prefs.video.setValue(allocator, .video_interpolation, .{ .flag = true });
    try prefs.video.setValue(allocator, .video_brightness, .{ .number = -25 });
    try prefs.video.setValue(allocator, .video_contrast, .{ .number = 12.5 });
    try prefs.video.setValue(allocator, .video_gamma, .{ .number = 5 });
    try prefs.video.setValue(allocator, .video_saturation, .{ .number = -10 });
    try prefs.video.setValue(allocator, .video_hue, .{ .number = 20 });

    const bytes = try serialize(allocator, &prefs);
    defer allocator.free(bytes);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"video\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"rotate\": 90") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "null") == null);

    var parsed = try parse(allocator, bytes);
    defer parsed.deinit(allocator);
    try std.testing.expectEqual(settings.Hwdec.@"auto-safe", parsed.video.hwdec.?);
    try std.testing.expectEqual(settings.Deinterlace.auto, parsed.video.deinterlace.?);
    try std.testing.expectEqual(@as(?u16, 90), parsed.video.rotate);
    try std.testing.expectEqual(@as(?bool, true), parsed.video.interpolation);
    try std.testing.expectEqual(@as(?f64, -25), parsed.video.brightness);
    try std.testing.expectEqual(@as(?f64, 12.5), parsed.video.contrast);
    try std.testing.expectEqual(@as(?f64, 5), parsed.video.gamma);
    try std.testing.expectEqual(@as(?f64, -10), parsed.video.saturation);
    try std.testing.expectEqual(@as(?f64, 20), parsed.video.hue);

    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"video\":{\"hwdec\":\"nvdec\"}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"video\":{\"deinterlace\":\"sometimes\"}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"video\":{\"rotate\":45}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"video\":{\"brightness\":101}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"video\":{\"contrast\":-101}}"));
    try std.testing.expectError(error.ConflictingOption, parse(allocator, "{\"version\":2,\"video\":{\"hwdec\":\"auto\"},\"mpv_options\":[{\"name\":\"hwdec\",\"value\":\"no\"}]}"));
    try std.testing.expectError(error.InvalidJson, parse(allocator, "{\"version\":1,\"video\":{\"hwdec\":\"no\"}}"));
}

test "preferences round-trip typed audio overrides and reject invalid values" {
    const allocator = std.testing.allocator;

    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);
    try prefs.audio.setValue(allocator, .audio_languages, .{ .text = "eng,jpn" });
    try prefs.audio.setValue(allocator, .audio_pitch_correction, .{ .flag = false });
    try prefs.audio.setValue(allocator, .audio_normalize_downmix, .{ .flag = true });
    try prefs.audio.setValue(allocator, .audio_delay, .{ .number = 0.25 });
    try prefs.audio.setValue(allocator, .audio_channels, .{ .choice = "stereo" });
    try prefs.audio.setValue(allocator, .audio_volume_max, .{ .number = 200 });

    const bytes = try serialize(allocator, &prefs);
    defer allocator.free(bytes);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"audio\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"languages\": \"eng,jpn\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "null") == null);

    var parsed = try parse(allocator, bytes);
    defer parsed.deinit(allocator);
    try std.testing.expectEqualStrings("eng,jpn", parsed.audio.languages.?);
    try std.testing.expectEqual(@as(?bool, false), parsed.audio.pitch_correction);
    try std.testing.expectEqual(@as(?bool, true), parsed.audio.normalize_downmix);
    try std.testing.expectEqual(@as(?f64, 0.25), parsed.audio.delay);
    try std.testing.expectEqual(settings.AudioChannels.stereo, parsed.audio.channels.?);
    try std.testing.expectEqual(@as(?f64, 200), parsed.audio.volume_max);

    var empty_languages = try parse(allocator, "{\"version\":2,\"audio\":{\"languages\":\"\"}}");
    defer empty_languages.deinit(allocator);
    try std.testing.expectEqualStrings("", empty_languages.audio.languages.?);
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"audio\":{\"languages\":\"eng\\njpn\"}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"audio\":{\"channels\":\"7.1\"}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"audio\":{\"delay\":3601}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"audio\":{\"volume_max\":99}}"));
    try std.testing.expectError(error.ConflictingOption, parse(allocator, "{\"version\":2,\"audio\":{\"languages\":\"eng\"},\"mpv_options\":[{\"name\":\"alang\",\"value\":\"jpn\"}]}"));
    try std.testing.expectError(error.InvalidJson, parse(allocator, "{\"version\":1,\"audio\":{\"languages\":\"eng\"}}"));
}

test "preferences round-trip typed subtitle overrides and reject invalid values" {
    const allocator = std.testing.allocator;

    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);
    try prefs.subtitles.setValue(allocator, .subtitles_auto_load, .{ .choice = "fuzzy" });
    try prefs.subtitles.setValue(allocator, .subtitles_languages, .{ .text = "eng,spa" });
    try prefs.subtitles.setValue(allocator, .subtitles_embedded_fonts, .{ .flag = false });
    try prefs.subtitles.setValue(allocator, .subtitles_font_size, .{ .number = 42 });
    try prefs.subtitles.setValue(allocator, .subtitles_position, .{ .number = 50 });
    try prefs.subtitles.setValue(allocator, .subtitles_delay, .{ .number = -0.5 });

    const bytes = try serialize(allocator, &prefs);
    defer allocator.free(bytes);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"subtitles\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"languages\": \"eng,spa\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "null") == null);

    var parsed = try parse(allocator, bytes);
    defer parsed.deinit(allocator);
    try std.testing.expectEqual(settings.SubAuto.fuzzy, parsed.subtitles.auto_load.?);
    try std.testing.expectEqualStrings("eng,spa", parsed.subtitles.languages.?);
    try std.testing.expectEqual(@as(?bool, false), parsed.subtitles.embedded_fonts);
    try std.testing.expectEqual(@as(?f64, 42), parsed.subtitles.font_size);
    try std.testing.expectEqual(@as(?f64, 50), parsed.subtitles.position);
    try std.testing.expectEqual(@as(?f64, -0.5), parsed.subtitles.delay);

    var empty_languages = try parse(allocator, "{\"version\":2,\"subtitles\":{\"languages\":\"\"}}");
    defer empty_languages.deinit(allocator);
    try std.testing.expectEqualStrings("", empty_languages.subtitles.languages.?);

    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"subtitles\":{\"auto_load\":\"sometimes\"}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"subtitles\":{\"languages\":\"eng\\nspa\"}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"subtitles\":{\"font_size\":0}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"subtitles\":{\"font_size\":9001}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"subtitles\":{\"position\":151}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"subtitles\":{\"delay\":3601}}"));
    try std.testing.expectError(error.ConflictingOption, parse(allocator, "{\"version\":2,\"subtitles\":{\"auto_load\":\"all\"},\"mpv_options\":[{\"name\":\"sub-auto\",\"value\":\"no\"}]}"));
    try std.testing.expectError(error.InvalidJson, parse(allocator, "{\"version\":1,\"subtitles\":{\"auto_load\":\"no\"}}"));
}

test "preferences round-trip interface preferences and reject invalid values" {
    const allocator = std.testing.allocator;

    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);
    prefs.interface.theme = .native_gtk;
    prefs.interface.controls_hide = .fullscreen_only;
    prefs.interface.seek_wave = false;
    prefs.interface.window_buttons = true;
    try prefs.interface.setValue(allocator, .interface_cursor_autohide, .{ .choice = "2000" });
    try prefs.interface.setValue(allocator, .interface_cursor_autohide_fs_only, .{ .flag = true });
    try prefs.interface.setValue(allocator, .interface_start_fullscreen, .{ .flag = true });

    const bytes = try serialize(allocator, &prefs);
    defer allocator.free(bytes);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"interface\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"theme\": \"native_gtk\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"version\": 3") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"controls_hide\": \"fullscreen_only\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "null") == null);

    var parsed = try parse(allocator, bytes);
    defer parsed.deinit(allocator);
    try std.testing.expectEqual(appearance.ThemeMode.native_gtk, parsed.interface.theme);
    try std.testing.expectEqual(settings.ControlsHide.fullscreen_only, parsed.interface.controls_hide);
    try std.testing.expect(!parsed.interface.seek_wave);
    try std.testing.expect(parsed.interface.window_buttons);

    // Version 2 builds refuse the newer keys, so files without them stay at 2.
    parsed.interface.seek_wave = true;
    parsed.interface.window_buttons = false;
    const older = try serialize(allocator, &parsed);
    defer allocator.free(older);
    try std.testing.expect(std.mem.indexOf(u8, older, "\"version\": 2") != null);
    try std.testing.expect(std.mem.indexOf(u8, older, "seek_wave") == null);
    try std.testing.expect(std.mem.indexOf(u8, older, "window_buttons") == null);
    try std.testing.expectEqual(settings.CursorAutohide.ms2000, parsed.interface.cursor_autohide.?);
    try std.testing.expectEqual(@as(?bool, true), parsed.interface.cursor_autohide_fs_only);
    try std.testing.expectEqual(@as(?bool, true), parsed.interface.start_fullscreen);

    var defaults = try parse(allocator, "{\"version\":2,\"interface\":{}}");
    defer defaults.deinit(allocator);
    try std.testing.expectEqual(appearance.ThemeMode.follow_pearl, defaults.interface.theme);
    try std.testing.expectEqual(settings.ControlsHide.always, defaults.interface.controls_hide);
    try std.testing.expect(defaults.interface.seek_wave);
    try std.testing.expectEqual(@as(u8, 100), defaults.interface.controls_opacity);
    try std.testing.expect(defaults.interface.isEmpty());

    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"interface\":{\"theme\":\"system\"}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"interface\":{\"controls_hide\":\"sometimes\"}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":2,\"interface\":{\"cursor_autohide\":\"1500\"}}"));
    try std.testing.expectError(error.ConflictingOption, parse(allocator, "{\"version\":2,\"interface\":{\"start_fullscreen\":true},\"mpv_options\":[{\"name\":\"fullscreen\",\"value\":\"no\"}]}"));
    try std.testing.expectError(error.InvalidJson, parse(allocator, "{\"version\":1,\"interface\":{\"theme\":\"dark\"}}"));
}

test "preferences round-trip the controls opacity and keep it out of version 2" {
    const allocator = std.testing.allocator;
    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);

    prefs.interface.controls_opacity = 75;
    const bytes = try serialize(allocator, &prefs);
    defer allocator.free(bytes);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"version\": 3") != null);
    var parsed = try parse(allocator, bytes);
    defer parsed.deinit(allocator);
    try std.testing.expectEqual(@as(u8, 75), parsed.interface.controls_opacity);

    prefs.interface.controls_opacity = 101;
    try std.testing.expectError(error.InvalidSettingValue, serialize(allocator, &prefs));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":3,\"interface\":{\"controls_opacity\":101}}"));
}

test "preferences round-trip the interface language and keep it out of version 3" {
    const allocator = std.testing.allocator;
    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);

    prefs.interface.language = try allocator.dupeSentinel(u8, "pt_BR", 0);
    const bytes = try serialize(allocator, &prefs);
    defer allocator.free(bytes);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"version\": 4") != null);
    try std.testing.expect(std.mem.indexOf(u8, bytes, "\"language\": \"pt_BR\"") != null);
    var parsed = try parse(allocator, bytes);
    defer parsed.deinit(allocator);
    try std.testing.expectEqualStrings("pt_BR", parsed.interface.language.?);

    parsed.interface.deinit(allocator);
    const older = try serialize(allocator, &parsed);
    defer allocator.free(older);
    try std.testing.expect(std.mem.indexOf(u8, older, "\"version\": 2") != null);
    try std.testing.expect(std.mem.indexOf(u8, older, "language") == null);

    var empty = try parse(allocator, "{\"version\":2,\"interface\":{\"language\":\"\"}}");
    defer empty.deinit(allocator);
    try std.testing.expect(empty.interface.language == null);
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":4,\"interface\":{\"language\":\"../de\"}}"));
    try std.testing.expectError(error.InvalidSettingValue, parse(allocator, "{\"version\":4,\"interface\":{\"language\":\"de DE\"}}"));
}

test "preferences validate typed ranges when serializing" {
    const allocator = std.testing.allocator;
    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);

    prefs.video.rotate = 45;
    try std.testing.expectError(error.InvalidSettingValue, serialize(allocator, &prefs));
    prefs.video.rotate = 90;

    prefs.video.brightness = 101;
    try std.testing.expectError(error.InvalidSettingValue, serialize(allocator, &prefs));
    prefs.video.brightness = 0;

    prefs.audio.volume_max = 2000;
    try std.testing.expectError(error.InvalidSettingValue, serialize(allocator, &prefs));
    prefs.audio.volume_max = 130;

    prefs.subtitles.languages = try allocator.dupeSentinel(u8, "eng\nspa", 0);
    try std.testing.expectError(error.InvalidSettingValue, serialize(allocator, &prefs));
    allocator.free(prefs.subtitles.languages.?);
    prefs.subtitles.languages = null;

    const bytes = try serialize(allocator, &prefs);
    defer allocator.free(bytes);
}

test "preferences paths keep the mpv config directory app-owned" {
    const allocator = std.testing.allocator;
    var paths = try Paths.initDir(allocator, "/tmp/onda-test");
    defer paths.deinit(allocator);
    try std.testing.expectEqualStrings("/tmp/onda-test/onda/preferences.json", paths.main);
    try std.testing.expectEqualStrings("/tmp/onda-test/onda/last-good.json", paths.last_good);
    try std.testing.expectEqualStrings("/tmp/onda-test/onda/mpv", paths.mpv_config);
}

test "preferences storage persists, recovers last-good, and falls back to defaults" {
    const allocator = std.testing.allocator;
    const dir_ptr = glib.Dir.makeTmp(null, null) orelse return error.SkipZigTest;
    defer {
        _ = glib.rmdir(dir_ptr);
        glib.free(@ptrCast(dir_ptr));
    }
    var paths = try Paths.initDir(allocator, std.mem.span(dir_ptr));
    defer {
        _ = glib.remove(paths.main.ptr);
        _ = glib.remove(paths.last_good.ptr);
        paths.deinit(allocator);
    }

    const empty = try load(allocator, paths);
    try std.testing.expectEqual(LoadSource.defaults, empty.source);
    try std.testing.expect(!empty.replaced_invalid);
    var empty_prefs = empty.preferences;
    defer empty_prefs.deinit(allocator);
    try std.testing.expectEqual(@as(usize, 0), empty_prefs.mpv_options.items.len);

    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);
    try prefs.mpv_options.append(allocator, .{
        .name = try allocator.dupeSentinel(u8, "speed", 0),
        .value = try allocator.dupeSentinel(u8, "1.25", 0),
    });
    try save(allocator, paths, &prefs);

    var failing = std.testing.FailingAllocator.init(allocator, .{ .fail_index = 0 });
    try std.testing.expectError(error.OutOfMemory, load(failing.allocator(), paths));

    var loaded = try load(allocator, paths);
    defer loaded.preferences.deinit(allocator);
    try std.testing.expectEqual(LoadSource.main, loaded.source);
    try std.testing.expectEqualStrings("1.25", loaded.preferences.mpv_options.items[0].value);

    _ = glib.remove(paths.main.ptr);
    var missing_main = try load(allocator, paths);
    defer missing_main.preferences.deinit(allocator);
    try std.testing.expectEqual(LoadSource.defaults, missing_main.source);
    try std.testing.expect(!missing_main.replaced_invalid);
    try save(allocator, paths, &prefs);

    try writeAtomic(paths.main, "{bad json");
    var recovered = try load(allocator, paths);
    defer recovered.preferences.deinit(allocator);
    try std.testing.expectEqual(LoadSource.last_good, recovered.source);
    try std.testing.expect(recovered.replaced_invalid);
    try std.testing.expectEqualStrings("1.25", recovered.preferences.mpv_options.items[0].value);

    _ = glib.remove(paths.last_good.ptr);
    var reset = try load(allocator, paths);
    defer reset.preferences.deinit(allocator);
    try std.testing.expectEqual(LoadSource.defaults, reset.source);
    try std.testing.expect(reset.replaced_invalid);
}

test "preferences save keeps a file from a newer version" {
    const allocator = std.testing.allocator;
    const dir_ptr = glib.Dir.makeTmp(null, null) orelse return error.SkipZigTest;
    defer {
        _ = glib.rmdir(dir_ptr);
        glib.free(@ptrCast(dir_ptr));
    }
    var paths = try Paths.initDir(allocator, std.mem.span(dir_ptr));
    defer {
        const parent = glib.pathGetDirname(paths.main.ptr);
        _ = glib.remove(paths.main.ptr);
        _ = glib.remove(paths.last_good.ptr);
        _ = glib.rmdir(parent);
        glib.free(@ptrCast(parent));
        paths.deinit(allocator);
    }

    var prefs: Preferences = .{};
    defer prefs.deinit(allocator);
    try save(allocator, paths, &prefs);

    const newer = "{\"version\":5,\"future\":{\"key\":true}}";
    try writeAtomic(paths.main, newer);
    try std.testing.expectError(error.NewerVersion, save(allocator, paths, &prefs));
    const kept = (try bounded_file.readBounded(allocator, paths.main, max_file_bytes)).?;
    defer allocator.free(kept);
    try std.testing.expectEqualStrings(newer, kept);
}

test "preferences reject non-regular and oversized files" {
    const allocator = std.testing.allocator;
    const dir_ptr = glib.Dir.makeTmp(null, null) orelse return error.SkipZigTest;
    defer {
        _ = glib.rmdir(dir_ptr);
        glib.free(@ptrCast(dir_ptr));
    }
    var paths = try Paths.initDir(allocator, std.mem.span(dir_ptr));
    defer {
        _ = glib.rmdir(paths.main.ptr);
        _ = glib.remove(paths.main.ptr);
        _ = glib.remove(paths.last_good.ptr);
        paths.deinit(allocator);
    }

    try std.testing.expectEqual(@as(c_int, 0), glib.mkdirWithParents(paths.main.ptr, 0o700));
    var directory = try load(allocator, paths);
    defer directory.preferences.deinit(allocator);
    try std.testing.expectEqual(LoadSource.defaults, directory.source);
    try std.testing.expect(directory.replaced_invalid);
    try std.testing.expectEqual(ReadProblem.not_regular, directory.read_problem.?);

    _ = glib.rmdir(paths.main.ptr);
    const oversized = try allocator.alloc(u8, max_file_bytes + 1);
    defer allocator.free(oversized);
    @memset(oversized, ' ');
    try writeAtomic(paths.main, oversized);
    var large = try load(allocator, paths);
    defer large.preferences.deinit(allocator);
    try std.testing.expectEqual(LoadSource.defaults, large.source);
    try std.testing.expect(large.replaced_invalid);
    try std.testing.expectEqual(ReadProblem.too_large, large.read_problem.?);
}
