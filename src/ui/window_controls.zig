// SPDX-License-Identifier: GPL-3.0-only
const std = @import("std");
const gdk = @import("gdk4");
const gdkwayland = @import("gdkwayland4");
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

/// Whether the compositor asks windows to leave out their own title bar. GTK only
/// shows its answer by adding a title bar to a plain window, or not.
pub fn compositorDecorates(display: *gdk.Display) bool {
    const wayland = gobject.ext.cast(gdkwayland.WaylandDisplay, display) orelse return false;
    if (wayland.queryRegistry("org_kde_kwin_server_decoration_manager") == 0) return false;
    const probe = gtk.Window.new();
    defer probe.destroy();
    const widget = probe.as(gtk.Widget);
    widget.realize();
    return widget.hasCssClass("csd") == 0 and widget.hasCssClass("solid-csd") == 0;
}

test "window-control layout follows toplevel capabilities" {
    try std.testing.expectEqualStrings("menu:minimize,maximize,close", std.mem.span(layout(true, true)));
    try std.testing.expectEqualStrings("menu:minimize,close", std.mem.span(layout(true, false)));
    try std.testing.expectEqualStrings("menu:maximize,close", std.mem.span(layout(false, true)));
    try std.testing.expectEqualStrings("menu:close", std.mem.span(layout(false, false)));
}
