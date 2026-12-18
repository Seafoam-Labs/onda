// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");

pub const Variant = enum { dark, light };

pub fn fromPreferDark(prefer_dark: bool) Variant {
    return if (prefer_dark) .dark else .light;
}

pub fn scope(variant: Variant) [:0]const u8 {
    return switch (variant) {
        .dark => "pearl-dark",
        .light => "pearl-light",
    };
}

test "appearance maps GTK prefer-dark to Pearl scope" {
    try std.testing.expectEqual(Variant.dark, fromPreferDark(true));
    try std.testing.expectEqual(Variant.light, fromPreferDark(false));
    try std.testing.expectEqualStrings("pearl-dark", scope(.dark));
    try std.testing.expectEqualStrings("pearl-light", scope(.light));
}
