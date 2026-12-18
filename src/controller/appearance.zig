// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const pearl = @import("pearl");

pub const Variant = enum { dark, light };

pub const max_published_bytes: usize = 4096;

pub fn fromPreferDark(prefer_dark: bool) Variant {
    return if (prefer_dark) .dark else .light;
}

pub fn scope(variant: Variant) [:0]const u8 {
    return switch (variant) {
        .dark => "pearl-dark",
        .light => "pearl-light",
    };
}

pub fn variantFromPortalColorScheme(value: u32) ?Variant {
    return switch (value) {
        1 => .dark,
        2 => .light,
        else => null,
    };
}

pub fn reducedMotionFromPortal(value: u32) bool {
    return value == 1;
}

pub const Color = [7]u8;

/// Validated 13-role palette copied from Pearl's published appearance file.
pub const Palette = struct {
    colors: [13]Color,

    pub fn hex(self: *const Palette, index: usize) []const u8 {
        return self.colors[index][0..];
    }

    pub fn toPearl(self: *const Palette) pearl.theme.Palette {
        return .{
            .surface = self.hex(0),
            .low = self.hex(1),
            .container = self.hex(2),
            .high = self.hex(3),
            .text = self.hex(4),
            .secondary = self.hex(5),
            .primary = self.hex(6),
            .on_primary = self.hex(7),
            .primary_container = self.hex(8),
            .on_container = self.hex(9),
            .outline = self.hex(10),
            .error_color = self.hex(11),
            .error_container = self.hex(12),
        };
    }

    pub fn eql(self: *const Palette, other: *const Palette) bool {
        return std.mem.eql(u8, std.mem.asBytes(&self.colors), std.mem.asBytes(&other.colors));
    }
};

pub fn paletteEql(a: ?Palette, b: ?Palette) bool {
    if (a == null and b == null) return true;
    if (a == null or b == null) return false;
    return a.?.eql(&b.?);
}

const PaletteDocument = struct {
    surface: []const u8,
    low: []const u8,
    container: []const u8,
    high: []const u8,
    text: []const u8,
    secondary: []const u8,
    primary: []const u8,
    on_primary: []const u8,
    primary_container: []const u8,
    on_container: []const u8,
    outline: []const u8,
    error_color: []const u8,
    error_container: []const u8,
};

const FileDocument = struct {
    version: u32,
    palette: PaletteDocument,
};

pub const ParseError = error{
    OutOfMemory,
    FileTooLarge,
    InvalidJson,
    UnsupportedVersion,
    InvalidPalette,
};

fn validColor(text: []const u8) bool {
    if (text.len != 7 or text[0] != '#') return false;
    for (text[1..]) |ch| if (!std.ascii.isHex(ch)) return false;
    return true;
}

pub fn parsePublished(allocator: std.mem.Allocator, bytes: []const u8) ParseError!Palette {
    if (bytes.len > max_published_bytes) return error.FileTooLarge;
    var parsed = std.json.parseFromSlice(FileDocument, allocator, bytes, .{
        .allocate = .alloc_always,
        .ignore_unknown_fields = false,
        .duplicate_field_behavior = .@"error",
    }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.InvalidJson,
    };
    defer parsed.deinit();

    if (parsed.value.version != 1) return error.UnsupportedVersion;
    var result: Palette = undefined;
    inline for (@typeInfo(PaletteDocument).@"struct".field_names, 0..) |field_name, index| {
        const text = @field(parsed.value.palette, field_name);
        if (!validColor(text)) return error.InvalidPalette;
        @memcpy(&result.colors[index], text[0..7]);
    }
    pearl.theme.validate(result.toPearl()) catch return error.InvalidPalette;
    return result;
}

test "appearance maps GTK prefer-dark to Pearl scope" {
    try std.testing.expectEqual(Variant.dark, fromPreferDark(true));
    try std.testing.expectEqual(Variant.light, fromPreferDark(false));
    try std.testing.expectEqualStrings("pearl-dark", scope(.dark));
    try std.testing.expectEqualStrings("pearl-light", scope(.light));
}

test "appearance parses published Pearl palette and rejects invalid data" {
    const sample =
        \\{"version":1,"palette":{"surface":"#19120d","low":"#221a14","container":"#261e18","high":"#312822","text":"#efdfd6","secondary":"#d6c3b7","primary":"#ffb77f","on_primary":"#4e2600","primary_container":"#6c3a08","on_container":"#ffdcc4","outline":"#9e8d82","error_color":"#ffb4ab","error_container":"#93000a"}}
    ;
    var palette = try parsePublished(std.testing.allocator, sample);
    try std.testing.expectEqualStrings("#ffb77f", palette.toPearl().primary);
    const copy = palette;
    try std.testing.expect(palette.eql(&copy));

    try std.testing.expectError(error.InvalidJson, parsePublished(std.testing.allocator, "{\"version\":1,\"palette\":{}}"));
    try std.testing.expectError(error.InvalidJson, parsePublished(std.testing.allocator, "{\"version\":1,\"palette\":{\"surface\":\"#19120d\"}}"));
    try std.testing.expectError(error.UnsupportedVersion, parsePublished(std.testing.allocator, "{\"version\":2,\"palette\":{\"surface\":\"#19120d\",\"low\":\"#221a14\",\"container\":\"#261e18\",\"high\":\"#312822\",\"text\":\"#efdfd6\",\"secondary\":\"#d6c3b7\",\"primary\":\"#ffb77f\",\"on_primary\":\"#4e2600\",\"primary_container\":\"#6c3a08\",\"on_container\":\"#ffdcc4\",\"outline\":\"#9e8d82\",\"error_color\":\"#ffb4ab\",\"error_container\":\"#93000a\"}}"));

    const bad_color =
        \\{"version":1,"palette":{"surface":"red","low":"#221a14","container":"#261e18","high":"#312822","text":"#efdfd6","secondary":"#d6c3b7","primary":"#ffb77f","on_primary":"#4e2600","primary_container":"#6c3a08","on_container":"#ffdcc4","outline":"#9e8d82","error_color":"#ffb4ab","error_container":"#93000a"}}
    ;
    try std.testing.expectError(error.InvalidPalette, parsePublished(std.testing.allocator, bad_color));
}

test "appearance maps portal color scheme and reduced motion values" {
    try std.testing.expectEqual(@as(?Variant, .dark), variantFromPortalColorScheme(1));
    try std.testing.expectEqual(@as(?Variant, .light), variantFromPortalColorScheme(2));
    try std.testing.expect(variantFromPortalColorScheme(0) == null);
    try std.testing.expect(!reducedMotionFromPortal(0));
    try std.testing.expect(reducedMotionFromPortal(1));
}
