// SPDX-License-Identifier: GPL-3.0-only
const std = @import("std");
const gdk = @import("gdk4");
const gobject = @import("gobject2");
const gtk = @import("gtk4");

pub fn layout(minimize: bool, maximize: bool) [*:0]const u8 {
    if (minimize and maximize) return "menu:minimize,maximize,close";
    if (minimize) return "menu:minimize,close";
    if (maximize) return "menu:maximize,close";
    return "menu:close";
}

pub fn apply(header: *gtk.HeaderBar, surface: *gdk.Surface) void {
    const toplevel = gobject.ext.cast(gdk.Toplevel, surface) orelse return;
    const caps = toplevel.getCapabilities();
    header.setDecorationLayout(layout(caps.minimize, caps.maximize));
}

test "window-control layout follows toplevel capabilities" {
    try std.testing.expectEqualStrings("menu:minimize,maximize,close", std.mem.span(layout(true, true)));
    try std.testing.expectEqualStrings("menu:minimize,close", std.mem.span(layout(true, false)));
    try std.testing.expectEqualStrings("menu:maximize,close", std.mem.span(layout(false, true)));
    try std.testing.expectEqualStrings("menu:close", std.mem.span(layout(false, false)));
}
