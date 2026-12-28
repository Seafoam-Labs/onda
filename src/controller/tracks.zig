// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const node = @import("../player/mpv_node.zig");

pub const Kind = enum { audio, sub };

pub const Track = struct {
    id: i64,
    title: ?[:0]u8 = null,
    lang: ?[:0]u8 = null,
    codec: ?[:0]u8 = null,
    selected: bool = false,
    external: bool = false,
    forced: bool = false,
    default: bool = false,
    secondary: bool = false,

    pub fn deinit(self: *Track, allocator: std.mem.Allocator) void {
        if (self.title) |value| allocator.free(value);
        if (self.lang) |value| allocator.free(value);
        if (self.codec) |value| allocator.free(value);
    }

    pub fn displayLabel(self: *const Track) ?[:0]const u8 {
        if (self.title) |text| {
            if (text.len > 0) return text;
        }
        if (self.lang) |text| {
            if (text.len > 0) return text;
        }
        if (self.codec) |text| {
            if (text.len > 0) return text;
        }
        return null;
    }
};

pub const SubtitleKind = enum { plain, styled, image };

/// mpv styles plain text itself, so only plain text follows its subtitle margin.
fn subtitleKind(codec: []const u8) SubtitleKind {
    if (std.mem.eql(u8, codec, "ass") or std.mem.eql(u8, codec, "null")) return .styled;
    const images = [_][]const u8{ "hdmv_pgs_subtitle", "dvd_subtitle", "dvb_subtitle", "dvb_teletext", "xsub", "arib_caption" };
    for (images) |image| {
        if (std.mem.eql(u8, codec, image)) return .image;
    }
    return .plain;
}

pub const TrackList = struct {
    audio: std.ArrayList(Track) = .empty,
    subtitles: std.ArrayList(Track) = .empty,

    pub fn deinit(self: *TrackList, allocator: std.mem.Allocator) void {
        self.clear(allocator);
    }

    pub fn clear(self: *TrackList, allocator: std.mem.Allocator) void {
        clearList(&self.audio, allocator);
        clearList(&self.subtitles, allocator);
    }

    pub fn replaceFromNode(self: *TrackList, allocator: std.mem.Allocator, value: *const node.Value) std.mem.Allocator.Error!void {
        const items: []const node.Value = switch (value.*) {
            .array => |items| items,
            else => {
                self.clear(allocator);
                return;
            },
        };

        var next_audio: std.ArrayList(Track) = .empty;
        var next_subtitles: std.ArrayList(Track) = .empty;
        errdefer {
            clearList(&next_audio, allocator);
            clearList(&next_subtitles, allocator);
        }

        for (items) |*item| {
            const kind_text = mapString(item, "type") orelse continue;
            const kind: Kind = if (std.mem.eql(u8, kind_text, "audio"))
                .audio
            else if (std.mem.eql(u8, kind_text, "sub"))
                .sub
            else
                continue;
            const id = mapInt(item, "id") orelse continue;
            const track = try parseTrack(allocator, item, id);
            const target = if (kind == .audio) &next_audio else &next_subtitles;
            target.append(allocator, track) catch |err| {
                var failed = track;
                failed.deinit(allocator);
                return err;
            };
        }

        self.clear(allocator);
        self.audio = next_audio;
        self.subtitles = next_subtitles;
    }

    pub fn slice(self: *const TrackList, kind: Kind) []const Track {
        return switch (kind) {
            .audio => self.audio.items,
            .sub => self.subtitles.items,
        };
    }

    pub fn selectedId(self: *const TrackList, kind: Kind) ?i64 {
        for (self.slice(kind)) |track| {
            if (track.selected) return track.id;
        }
        return null;
    }

    pub fn shownSubtitle(self: *const TrackList) ?SubtitleKind {
        for (self.subtitles.items) |track| {
            if (track.selected and !track.secondary) return subtitleKind(track.codec orelse "");
        }
        return null;
    }
};

fn clearList(list: *std.ArrayList(Track), allocator: std.mem.Allocator) void {
    for (list.items) |*track| track.deinit(allocator);
    list.deinit(allocator);
    list.* = .empty;
}

fn parseTrack(allocator: std.mem.Allocator, value: *const node.Value, id: i64) std.mem.Allocator.Error!Track {
    const title = try optionalString(allocator, value, "title");
    errdefer if (title) |text| allocator.free(text);
    const lang = try optionalString(allocator, value, "lang");
    errdefer if (lang) |text| allocator.free(text);
    const codec = try optionalString(allocator, value, "codec");
    errdefer if (codec) |text| allocator.free(text);

    return .{
        .id = id,
        .title = title,
        .lang = lang,
        .codec = codec,
        .selected = mapFlag(value, "selected"),
        .external = mapFlag(value, "external"),
        .forced = mapFlag(value, "forced"),
        .default = mapFlag(value, "default"),
        .secondary = mapInt(value, "main-selection") == 1,
    };
}

fn optionalString(allocator: std.mem.Allocator, value: *const node.Value, key: []const u8) std.mem.Allocator.Error!?[:0]u8 {
    const text = mapString(value, key) orelse return null;
    if (text.len == 0) return null;
    return try allocator.dupeSentinel(u8, text, 0);
}

fn mapString(value: *const node.Value, key: []const u8) ?[]const u8 {
    const item = value.mapGet(key) orelse return null;
    return switch (item.*) {
        .string => |text| text,
        else => null,
    };
}

fn mapInt(value: *const node.Value, key: []const u8) ?i64 {
    const item = value.mapGet(key) orelse return null;
    return switch (item.*) {
        .int64 => |number| number,
        else => null,
    };
}

fn mapFlag(value: *const node.Value, key: []const u8) bool {
    const item = value.mapGet(key) orelse return false;
    return switch (item.*) {
        .flag => |enabled| enabled,
        else => false,
    };
}

fn testTrack(allocator: std.mem.Allocator, id: i64, title: ?[]const u8, lang: ?[]const u8, codec: ?[]const u8) !Track {
    const owned_title = if (title) |text| try allocator.dupeSentinel(u8, text, 0) else null;
    errdefer if (owned_title) |owned| allocator.free(owned);
    const owned_lang = if (lang) |text| try allocator.dupeSentinel(u8, text, 0) else null;
    errdefer if (owned_lang) |owned| allocator.free(owned);
    const owned_codec = if (codec) |text| try allocator.dupeSentinel(u8, text, 0) else null;
    return .{ .id = id, .title = owned_title, .lang = owned_lang, .codec = owned_codec };
}

test "track labels and selections are resolved per kind" {
    const allocator = std.testing.allocator;
    var list: TrackList = .{};
    defer list.deinit(allocator);

    try list.audio.append(allocator, try testTrack(allocator, 1, null, "English", "aac"));
    try list.audio.append(allocator, try testTrack(allocator, 2, "Commentary", "eng", "opus"));
    try list.subtitles.append(allocator, try testTrack(allocator, 1, "English", null, "subrip"));
    try list.subtitles.append(allocator, try testTrack(allocator, 2, null, null, null));

    try std.testing.expectEqual(@as(usize, 2), list.slice(.audio).len);
    try std.testing.expectEqual(@as(usize, 2), list.slice(.sub).len);
    try std.testing.expectEqualStrings("English", list.audio.items[0].displayLabel().?);
    try std.testing.expectEqualStrings("Commentary", list.audio.items[1].displayLabel().?);
    try std.testing.expectEqualStrings("English", list.subtitles.items[0].displayLabel().?);
    try std.testing.expect(list.subtitles.items[1].displayLabel() == null);

    try std.testing.expect(list.selectedId(.audio) == null);
    list.audio.items[1].selected = true;
    try std.testing.expectEqual(@as(?i64, 2), list.selectedId(.audio));
    try std.testing.expect(list.selectedId(.sub) == null);
    list.subtitles.items[0].selected = true;
    try std.testing.expectEqual(@as(?i64, 1), list.selectedId(.sub));
}

test "the kind of the shown subtitle ignores the secondary one" {
    const allocator = std.testing.allocator;
    var list: TrackList = .{};
    defer list.deinit(allocator);

    try list.subtitles.append(allocator, try testTrack(allocator, 1, null, null, "ass"));
    try list.subtitles.append(allocator, try testTrack(allocator, 2, null, null, "subrip"));
    try list.subtitles.append(allocator, try testTrack(allocator, 3, null, null, "hdmv_pgs_subtitle"));
    const items = list.subtitles.items;
    try std.testing.expect(list.shownSubtitle() == null);
    items[0].selected = true;
    try std.testing.expectEqual(SubtitleKind.styled, list.shownSubtitle().?);
    items[0].secondary = true;
    items[1].selected = true;
    try std.testing.expectEqual(SubtitleKind.plain, list.shownSubtitle().?);
    items[1].selected = false;
    items[2].selected = true;
    try std.testing.expectEqual(SubtitleKind.image, list.shownSubtitle().?);
}

test "non-array track updates clear previous tracks" {
    const allocator = std.testing.allocator;
    var list: TrackList = .{};
    defer list.deinit(allocator);

    try list.audio.append(allocator, try testTrack(allocator, 1, "Main", null, null));
    const invalid = node.Value{ .map = try allocator.alloc(node.Entry, 0) };
    defer {
        var value = invalid;
        value.deinit(allocator);
    }
    try list.replaceFromNode(allocator, &invalid);
    try std.testing.expectEqual(@as(usize, 0), list.slice(.audio).len);
    try std.testing.expectEqual(@as(usize, 0), list.slice(.sub).len);
}
