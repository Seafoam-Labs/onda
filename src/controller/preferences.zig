// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const glib = @import("glib2");

pub const schema_version: u32 = 1;
pub const max_options: usize = 64;
pub const max_file_bytes: usize = 65536;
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
    version: u32 = schema_version,
    mpv_options: std.ArrayList(Option) = .empty,

    pub fn deinit(self: *Preferences, allocator: std.mem.Allocator) void {
        for (self.mpv_options.items) |*option| option.deinit(allocator);
        self.mpv_options.deinit(allocator);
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
        for (options[0..index]) |previous| {
            if (std.mem.eql(u8, previous.name, option.name)) return error.DuplicateOption;
        }
    }
}

const FileOption = struct {
    name: []const u8,
    value: []const u8,
};

const FileDocument = struct {
    version: u32,
    mpv_options: []const FileOption = &.{},
};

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

    if (parsed.value.version != schema_version) return error.UnsupportedVersion;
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
    return result;
}

pub fn serialize(allocator: std.mem.Allocator, prefs: *const Preferences) ParseError![]u8 {
    try validateOptions(prefs.mpv_options.items);
    const out_options = allocator.alloc(FileOption, prefs.mpv_options.items.len) catch return error.OutOfMemory;
    defer allocator.free(out_options);
    for (prefs.mpv_options.items, 0..) |option, index| {
        out_options[index] = .{ .name = option.name, .value = option.value };
    }
    return std.json.Stringify.valueAlloc(allocator, FileDocument{
        .version = prefs.version,
        .mpv_options = out_options,
    }, .{ .whitespace = .indent_2 }) catch return error.OutOfMemory;
}

pub const Paths = struct {
    main: [:0]u8,
    last_good: [:0]u8,

    pub fn initDefault(allocator: std.mem.Allocator) !Paths {
        return initDir(allocator, std.mem.span(glib.getUserConfigDir()));
    }

    pub fn initDir(allocator: std.mem.Allocator, config_home: []const u8) !Paths {
        const main = try std.fmt.allocPrintSentinel(allocator, "{s}/onda/preferences.json", .{config_home}, 0);
        errdefer allocator.free(main);
        const last_good = try std.fmt.allocPrintSentinel(allocator, "{s}/onda/last-good.json", .{config_home}, 0);
        return .{ .main = main, .last_good = last_good };
    }

    pub fn deinit(self: *Paths, allocator: std.mem.Allocator) void {
        allocator.free(self.main);
        allocator.free(self.last_good);
        self.* = undefined;
    }
};

pub const LoadSource = enum { defaults, main, last_good };

pub const LoadResult = struct {
    preferences: Preferences,
    source: LoadSource,
    replaced_invalid: bool = false,
};

fn readFileBounded(allocator: std.mem.Allocator, path: [:0]const u8) !?[]u8 {
    var contents: [*]u8 = undefined;
    var length: usize = 0;
    var err: ?*glib.Error = null;
    if (glib.fileGetContents(path.ptr, &contents, &length, &err) == 0) {
        if (err) |e| {
            const missing = e.matches(glib.fileErrorQuark(), @backingInt(glib.FileError.noent)) != 0;
            e.free();
            if (missing) return null;
        }
        return error.ReadFailed;
    }
    defer glib.free(@ptrCast(contents));
    if (length > max_file_bytes) return error.FileTooLarge;
    return try allocator.dupe(u8, contents[0..length]);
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

pub fn load(allocator: std.mem.Allocator, paths: Paths) LoadResult {
    var replaced_invalid = false;
    if (readFileBounded(allocator, paths.main)) |maybe_bytes| {
        if (maybe_bytes) |bytes| {
            defer allocator.free(bytes);
            if (parse(allocator, bytes)) |prefs| {
                return .{ .preferences = prefs, .source = .main };
            } else |_| {
                replaced_invalid = true;
            }
        }
    } else |_| {
        replaced_invalid = true;
    }

    if (readFileBounded(allocator, paths.last_good)) |maybe_bytes| {
        if (maybe_bytes) |bytes| {
            defer allocator.free(bytes);
            if (parse(allocator, bytes)) |prefs| {
                return .{ .preferences = prefs, .source = .last_good, .replaced_invalid = replaced_invalid };
            } else |_| {}
        }
    } else |_| {}

    return .{ .preferences = .{}, .source = .defaults, .replaced_invalid = replaced_invalid };
}

pub fn save(allocator: std.mem.Allocator, paths: Paths, prefs: *const Preferences) !void {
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

test "preferences reject malformed, unknown, duplicate and invalid options" {
    const allocator = std.testing.allocator;

    try std.testing.expectError(error.InvalidJson, parse(allocator, "{\"version\":1,\"unknown\":true}"));
    try std.testing.expectError(error.UnsupportedVersion, parse(allocator, "{\"version\":2}"));
    try std.testing.expectError(error.InvalidOptionName, parse(allocator, "{\"version\":1,\"mpv_options\":[{\"name\":\"bad name\",\"value\":\"1\"}]}"));
    try std.testing.expectError(error.InvalidOptionValue, parse(allocator, "{\"version\":1,\"mpv_options\":[{\"name\":\"speed\",\"value\":\"\"}]}"));
    try std.testing.expectError(error.DuplicateOption, parse(allocator, "{\"version\":1,\"mpv_options\":[{\"name\":\"speed\",\"value\":\"1\"},{\"name\":\"speed\",\"value\":\"2\"}]}"));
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

    const empty = load(allocator, paths);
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

    var loaded = load(allocator, paths);
    defer loaded.preferences.deinit(allocator);
    try std.testing.expectEqual(LoadSource.main, loaded.source);
    try std.testing.expectEqualStrings("1.25", loaded.preferences.mpv_options.items[0].value);

    try writeAtomic(paths.main, "{bad json");
    var recovered = load(allocator, paths);
    defer recovered.preferences.deinit(allocator);
    try std.testing.expectEqual(LoadSource.last_good, recovered.source);
    try std.testing.expect(recovered.replaced_invalid);
    try std.testing.expectEqualStrings("1.25", recovered.preferences.mpv_options.items[0].value);

    _ = glib.remove(paths.last_good.ptr);
    var reset = load(allocator, paths);
    defer reset.preferences.deinit(allocator);
    try std.testing.expectEqual(LoadSource.defaults, reset.source);
    try std.testing.expect(reset.replaced_invalid);
}
