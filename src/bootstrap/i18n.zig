// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const glib = @import("glib2");
const lib = @import("pearl_i18n");

pub const domain = "onda";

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
    deinit();
    const prefs = lib.locale.Preferences.resolve("", env("LANGUAGE"), env("LC_ALL"), env("LC_MESSAGES"), env("LANG"));
    for (0..prefs.len) |i| loadCatalog(allocator, prefs.get(i));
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

test "translation falls back to English source and formats" {
    deinit();
    try std.testing.expectEqualStrings("Play/Pause", tr("Play/Pause"));
    var buffer: [64]u8 = undefined;
    const rendered = try format(&buffer, "onda: unknown option: {option}\n", &.{.{ .name = "option", .value = "--bogus" }});
    try std.testing.expectEqualStrings("onda: unknown option: --bogus\n", rendered);
}
