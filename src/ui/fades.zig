// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gtk = @import("gtk4");

pub const Edge = enum { top, bottom, side };

/// Fades behind the bars and the playlist, so their text stays readable while the
/// video shows through. They fade as one group, so corners do not get darker.
pub const Fades = struct {
    root: ?*gtk.Widget = null,
    edges: std.EnumArray(Edge, ?*gtk.Widget) = .initFill(null),

    pub fn init(self: *Fades) *gtk.Widget {
        self.* = .{};
        const group = gtk.Overlay.new();
        const root = group.as(gtk.Widget);
        root.addCssClass("onda-fades");
        root.setCanTarget(0);
        for (std.enums.values(Edge)) |edge| {
            const widget = gtk.Box.new(.horizontal, 0).as(gtk.Widget);
            widget.addCssClass("onda-fade");
            switch (edge) {
                .top => {
                    widget.addCssClass("onda-fade-top");
                    widget.setValign(.start);
                },
                .bottom => {
                    widget.addCssClass("onda-fade-bottom");
                    widget.setValign(.end);
                },
                .side => {
                    widget.addCssClass("onda-fade-side");
                    widget.setHalign(.end);
                },
            }
            group.addOverlay(widget);
            self.edges.set(edge, widget);
        }
        self.root = root;
        return root;
    }

    pub fn setShown(self: *Fades, edge: Edge, shown: bool) void {
        const widget = self.edges.get(edge) orelse return;
        if (shown) widget.addCssClass("onda-fade-shown") else widget.removeCssClass("onda-fade-shown");
    }

    pub fn shutdown(self: *Fades) void {
        self.* = .{};
    }
};

test "fade declarations compile" {
    std.testing.refAllDecls(@This());
}
