// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const glib = @import("glib2");
const lib = @import("pearl_i18n");

pub const domain = "onda";
pub const max_language_label = 63;

pub const LanguageOption = struct {
    code: [:0]u8,
    label: [:0]u8,
};

const Entry = struct {
    bytes: []u8,
    catalog: lib.catalog.Catalog,
};

var state: struct {
    entries: [8]Entry = undefined,
    len: usize = 0,
} = .{};

fn env(name: [:0]const u8) []const u8 {
    const value = glib.getenv(name.ptr) orelse return "";
    return std.mem.span(value);
}

fn loadFromDir(allocator: std.mem.Allocator, dir: []const u8, lang: []const u8) bool {
    const path = std.fmt.allocPrintSentinel(allocator, "{s}/locale/{s}/LC_MESSAGES/{s}.mo", .{ dir, lang, domain }, 0) catch return false;
    defer allocator.free(path);

    var contents: [*]u8 = undefined;
    var length: usize = 0;
    if (glib.fileGetContents(path.ptr, &contents, &length, null) == 0) return false;
    const bytes = contents[0..length];
    const catalog = lib.catalog.Catalog.parse(bytes) catch {
        glib.free(@ptrCast(contents));
        return false;
    };
    if (state.len >= state.entries.len) {
        glib.free(@ptrCast(contents));
        return false;
    }
    state.entries[state.len] = .{ .bytes = bytes, .catalog = catalog };
    state.len += 1;
    return true;
}

fn loadCatalog(allocator: std.mem.Allocator, lang: []const u8) void {
    if (std.mem.eql(u8, lang, "en")) return;
    const user_dir = glib.getUserDataDir();
    if (loadFromDir(allocator, std.mem.span(user_dir), lang)) return;

    const raw_dirs = env("XDG_DATA_DIRS");
    const dirs = if (raw_dirs.len > 0) raw_dirs else "/usr/local/share:/usr/share";
    var parts = std.mem.splitScalar(u8, dirs, ':');
    while (parts.next()) |dir| {
        if (dir.len == 0) continue;
        if (loadFromDir(allocator, dir, lang)) return;
    }
}

pub fn init(allocator: std.mem.Allocator) void {
    initWithLanguage(allocator, "");
}

pub fn initWithLanguage(allocator: std.mem.Allocator, language: []const u8) void {
    deinit();
    const prefs = if (language.len > 0)
        lib.locale.Preferences.resolve(language, "", "", "", "")
    else
        lib.locale.Preferences.resolve("", env("LANGUAGE"), env("LC_ALL"), env("LC_MESSAGES"), env("LANG"));
    for (0..prefs.len) |i| loadCatalog(allocator, prefs.get(i));
}

pub fn freeLanguages(allocator: std.mem.Allocator, options: []LanguageOption) void {
    if (options.len == 0) return;
    for (options) |option| {
        allocator.free(option.code);
        allocator.free(option.label);
    }
    allocator.free(options);
}

pub fn discoverLanguages(allocator: std.mem.Allocator, extra_code: ?[]const u8) ![]LanguageOption {
    var options: std.ArrayList(LanguageOption) = .empty;
    errdefer {
        for (options.items) |option| {
            allocator.free(option.code);
            allocator.free(option.label);
        }
        options.deinit(allocator);
    }
    try appendLanguageOption(allocator, &options, "", tr("System default"));
    // Language names are autonyms and stay untranslated.
    try appendLanguageOption(allocator, &options, "en", "English");

    var roots = try collectLocaleRoots(allocator);
    defer {
        for (roots.items) |root| allocator.free(root);
        roots.deinit(allocator);
    }
    for (roots.items) |root| try scanLocaleRoot(allocator, &options, root);

    if (extra_code) |raw_code| {
        const code = std.mem.trim(u8, raw_code, " \t\r\n");
        if (code.len > 0 and lib.locale.valid(code) and !containsLanguageCode(options.items, code)) {
            try appendLanguageOption(allocator, &options, code, code);
        }
    }
    if (options.items.len > 2) {
        std.mem.sort(LanguageOption, options.items[2..], {}, struct {
            fn lessThan(_: void, a: LanguageOption, b: LanguageOption) bool {
                return std.mem.order(u8, a.code, b.code) == .lt;
            }
        }.lessThan);
    }
    return options.toOwnedSlice(allocator);
}

fn appendLanguageOption(
    allocator: std.mem.Allocator,
    options: *std.ArrayList(LanguageOption),
    code: []const u8,
    label: []const u8,
) !void {
    const owned_code = try allocator.dupeSentinel(u8, code, 0);
    errdefer allocator.free(owned_code);
    const owned_label = try allocator.dupeSentinel(u8, label, 0);
    errdefer allocator.free(owned_label);
    try options.append(allocator, .{ .code = owned_code, .label = owned_label });
}

fn collectLocaleRoots(allocator: std.mem.Allocator) !std.ArrayList([]u8) {
    var roots: std.ArrayList([]u8) = .empty;
    errdefer {
        for (roots.items) |root| allocator.free(root);
        roots.deinit(allocator);
    }
    try appendLocaleRoot(allocator, &roots, std.mem.span(glib.getUserDataDir()));
    const raw_dirs = env("XDG_DATA_DIRS");
    const dirs = if (raw_dirs.len > 0) raw_dirs else "/usr/local/share:/usr/share";
    var parts = std.mem.splitScalar(u8, dirs, ':');
    while (parts.next()) |dir| try appendLocaleRoot(allocator, &roots, dir);
    return roots;
}

fn appendLocaleRoot(allocator: std.mem.Allocator, roots: *std.ArrayList([]u8), data_dir: []const u8) !void {
    if (data_dir.len == 0) return;
    const root = try std.fmt.allocPrint(allocator, "{s}/locale", .{data_dir});
    errdefer allocator.free(root);
    for (roots.items) |existing| {
        if (std.mem.eql(u8, existing, root)) {
            allocator.free(root);
            return;
        }
    }
    try roots.append(allocator, root);
}

fn containsLanguageCode(options: []const LanguageOption, code: []const u8) bool {
    for (options) |option| {
        if (std.mem.eql(u8, option.code, code)) return true;
    }
    return false;
}

fn scanLocaleRoot(
    allocator: std.mem.Allocator,
    options: *std.ArrayList(LanguageOption),
    locale_root: []const u8,
) !void {
    const root_z = try allocator.dupeSentinel(u8, locale_root, 0);
    defer allocator.free(root_z);
    var glib_error: ?*glib.Error = null;
    const dir = glib.Dir.open(root_z.ptr, 0, &glib_error) orelse {
        if (glib_error) |err| err.free();
        return;
    };
    defer glib.Dir.close(dir);
    while (true) {
        const name_ptr = glib.Dir.readName(dir);
        if (@intFromPtr(name_ptr) == 0) break;
        const code = std.mem.span(name_ptr);
        if (!lib.locale.valid(code)) continue;
        if (std.mem.eql(u8, code, "en") or std.mem.eql(u8, code, "C") or std.mem.eql(u8, code, "POSIX")) continue;
        if (containsLanguageCode(options.items, code)) continue;
        const option = try loadLanguageOption(allocator, locale_root, code);
        if (option) |value| try options.append(allocator, value);
    }
}

fn loadLanguageOption(
    allocator: std.mem.Allocator,
    locale_root: []const u8,
    code: []const u8,
) !?LanguageOption {
    const path = try std.fmt.allocPrintSentinel(allocator, "{s}/{s}/LC_MESSAGES/{s}.mo", .{ locale_root, code, domain }, 0);
    defer allocator.free(path);
    var contents: [*]u8 = undefined;
    var length: usize = 0;
    if (glib.fileGetContents(path.ptr, &contents, &length, null) == 0) return null;
    const bytes = contents[0..length];
    defer glib.free(@ptrCast(contents));
    const catalog = lib.catalog.Catalog.parse(bytes) catch return null;
    const header = catalog.lookup("") orelse return null;
    const label = languageLabel(header) orelse code;
    var option: LanguageOption = undefined;
    option.code = try allocator.dupeSentinel(u8, code, 0);
    errdefer allocator.free(option.code);
    option.label = try allocator.dupeSentinel(u8, label, 0);
    return option;
}

fn languageLabel(header: [:0]const u8) ?[]const u8 {
    const raw = headerField(header, "X-Language-Name:") orelse return null;
    const value = std.mem.trim(u8, raw, " \t\r\n");
    if (value.len == 0 or value.len > max_language_label or !std.unicode.utf8ValidateSlice(value)) return null;
    for (value) |byte| {
        if (byte < 0x20 or byte == 0x7f) return null;
    }
    return value;
}

fn headerField(header: []const u8, key: []const u8) ?[]const u8 {
    var lines = std.mem.splitScalar(u8, header, '\n');
    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r");
        if (std.mem.startsWith(u8, trimmed, key)) return std.mem.trim(u8, trimmed[key.len..], " \t\r");
    }
    return null;
}

pub fn deinit() void {
    for (state.entries[0..state.len]) |entry| glib.free(@ptrCast(entry.bytes.ptr));
    state.len = 0;
}

pub fn tr(key: [:0]const u8) [:0]const u8 {
    for (state.entries[0..state.len]) |entry| {
        if (entry.catalog.translate(key, null)) |translated| return translated;
    }
    return key;
}

pub fn render(buffer: []u8, template: [:0]const u8, args: []const lib.format.Arg) ![:0]const u8 {
    return lib.format.render(buffer, template, args);
}

pub fn format(buffer: []u8, key: [:0]const u8, args: []const lib.format.Arg) ![:0]const u8 {
    return render(buffer, tr(key), args);
}

test "language names are read from catalog headers" {
    const header = "Content-Type: text/plain; charset=UTF-8\nX-Language-Name: Deutsch\n";
    try std.testing.expectEqualStrings("Deutsch", languageLabel(header).?);
    try std.testing.expect(languageLabel("Content-Type: text/plain; charset=UTF-8\n") == null);
    try std.testing.expect(languageLabel("X-Language-Name: \n") == null);
    try std.testing.expect(languageLabel("X-Language-Name: bad\x01name\n") == null);
}

test "translation falls back to English source and formats" {
    deinit();
    try std.testing.expectEqualStrings("Play/Pause", tr("Play/Pause"));
    var buffer: [64]u8 = undefined;
    const rendered = try format(&buffer, "onda: unknown option: {option}\n", &.{.{ .name = "option", .value = "--bogus" }});
    try std.testing.expectEqualStrings("onda: unknown option: --bogus\n", rendered);
}
