// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gtk = @import("gtk4");
const pearl = @import("pearl");

pub const default_duration_ms: i64 = 2000;

pub const Toast = struct {
    overlay: ?*gtk.Overlay = null,
    widget: ?*gtk.Widget = null,
    label: ?*gtk.Label = null,
    shown_until_ms: ?i64 = null,
    shutting_down: bool = false,

    pub fn init(self: *Toast, overlay: *gtk.Overlay) void {
        self.* = .{ .overlay = overlay };

        const row = pearl.widgets.row(0);
        const widget = row.as(gtk.Widget);
        widget.addCssClass("onda-toast");
        widget.setHalign(.center);
        widget.setValign(.start);
        widget.setMarginTop(24);
        widget.setMarginStart(16);
        widget.setMarginEnd(16);
        widget.setCanTarget(0);
        widget.setCanFocus(0);

        const label = pearl.widgets.label("", null);
        label.setWrap(0);
        label.setEllipsize(.end);
        label.setMaxWidthChars(72);
        label.setXalign(0.5);
        label.as(gtk.Widget).setHexpand(0);
        row.append(label.as(gtk.Widget));
        widget.setVisible(0);

        overlay.addOverlay(widget);
        overlay.setMeasureOverlay(widget, 0);

        self.widget = widget;
        self.label = label;
    }

    pub fn shutdown(self: *Toast) void {
        self.shutting_down = true;
        self.shown_until_ms = null;
        if (self.widget) |widget| widget.setVisible(0);
    }

    pub fn setTopMargin(self: *Toast, margin: c_int) void {
        const widget = self.widget orelse return;
        widget.setMarginTop(@max(16, margin));
    }

    pub fn show(self: *Toast, text: [:0]const u8, now_ms: i64) void {
        if (self.shutting_down) return;
        const label = self.label orelse return;
        const widget = self.widget orelse return;
        label.setText(text.ptr);
        widget.setVisible(1);
        self.shown_until_ms = now_ms + default_duration_ms;
    }

    pub fn tick(self: *Toast, now_ms: i64) void {
        if (self.shutting_down) return;
        const until = self.shown_until_ms orelse return;
        if (now_ms < until) return;
        self.hide();
    }

    pub fn hide(self: *Toast) void {
        self.shown_until_ms = null;
        if (self.widget) |widget| widget.setVisible(0);
    }
};

test "toast declarations compile" {
    std.testing.refAllDecls(@This());
}
