// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");

const Kind = enum { hidden, pending, failure };

pub const StatusOverlay = struct {
    overlay: ?*gtk.Overlay = null,
    pending_widget: ?*gtk.Widget = null,
    pending_title: ?*gtk.Label = null,
    pending_detail: ?*gtk.Label = null,
    failure_widget: ?*gtk.Widget = null,
    failure_title: ?*gtk.Label = null,
    failure_detail: ?*gtk.Label = null,
    kind: Kind = .hidden,
    shutting_down: bool = false,

    pub fn init(self: *StatusOverlay, overlay: *gtk.Overlay) void {
        self.* = .{ .overlay = overlay };

        const pending_title = pearl.widgets.label(i18n.tr("Loading").ptr, "pearl-card-title");
        const pending_detail = pearl.widgets.label(i18n.tr("Opening media…").ptr, "pearl-secondary");
        const pending = pearl.widgets.status(.pending, pending_title, pending_detail);
        const pending_widget = pending.as(gtk.Widget);
        self.configureOverlay(pending_widget);

        const failure_title = pearl.widgets.label("", "pearl-card-title");
        const failure_detail = pearl.widgets.label("", "pearl-secondary");
        const failure = pearl.widgets.status(.failure, failure_title, failure_detail);
        const failure_widget = failure.as(gtk.Widget);
        self.configureOverlay(failure_widget);

        self.pending_widget = pending_widget;
        self.pending_title = pending_title;
        self.pending_detail = pending_detail;
        self.failure_widget = failure_widget;
        self.failure_title = failure_title;
        self.failure_detail = failure_detail;
    }

    fn configureOverlay(self: *StatusOverlay, widget: *gtk.Widget) void {
        widget.setHalign(.center);
        widget.setValign(.center);
        widget.setMarginStart(16);
        widget.setMarginEnd(16);
        widget.setMarginTop(16);
        widget.setMarginBottom(16);
        widget.setCanTarget(0);
        widget.setCanFocus(0);
        widget.setVisible(0);
        if (self.overlay) |overlay| {
            overlay.addOverlay(widget);
            overlay.setMeasureOverlay(widget, 0);
        }
    }

    pub fn shutdown(self: *StatusOverlay) void {
        self.shutting_down = true;
    }

    pub fn failed(self: *const StatusOverlay) bool {
        return self.kind == .failure;
    }

    pub fn showPending(self: *StatusOverlay, title: [:0]const u8, detail: [:0]const u8) void {
        if (self.shutting_down) return;
        if (self.pending_title) |label| label.setText(title.ptr);
        if (self.pending_detail) |label| label.setText(detail.ptr);
        if (self.pending_widget) |widget| widget.setVisible(1);
        if (self.failure_widget) |widget| widget.setVisible(0);
        self.kind = .pending;
    }

    pub fn showFailure(self: *StatusOverlay, title: [:0]const u8, detail: [:0]const u8) void {
        if (self.shutting_down) return;
        if (self.failure_title) |label| label.setText(title.ptr);
        if (self.failure_detail) |label| label.setText(detail.ptr);
        if (self.failure_widget) |widget| widget.setVisible(1);
        if (self.pending_widget) |widget| widget.setVisible(0);
        self.kind = .failure;
    }

    pub fn hidePending(self: *StatusOverlay) void {
        if (self.shutting_down or self.kind != .pending) return;
        if (self.pending_widget) |widget| widget.setVisible(0);
        self.kind = .hidden;
    }

    pub fn hideAll(self: *StatusOverlay) void {
        if (self.shutting_down) return;
        if (self.pending_widget) |widget| widget.setVisible(0);
        if (self.failure_widget) |widget| widget.setVisible(0);
        self.kind = .hidden;
    }
};

test "status overlay declarations compile" {
    std.testing.refAllDecls(@This());
}
