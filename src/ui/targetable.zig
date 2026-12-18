// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gtk = @import("gtk4");

/// Records can-target changes so they can be restored exactly later.
pub const Patch = struct {
    allocator: std.mem.Allocator = std.heap.c_allocator,
    entries: std.ArrayList(Entry) = .empty,

    const Entry = struct {
        widget: *gtk.Widget,
        previous: c_int,
    };

    pub fn init(allocator: std.mem.Allocator) Patch {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Patch) void {
        self.entries.deinit(self.allocator);
        self.entries = .empty;
    }

    fn apply(self: *Patch, widget: *gtk.Widget, targetable: bool) void {
        const wanted: c_int = @intFromBool(targetable);
        const previous = widget.getCanTarget();
        if (previous == wanted) return;
        self.entries.append(self.allocator, .{ .widget = widget, .previous = previous }) catch return;
        widget.setCanTarget(wanted);
    }

    fn setSubtree(self: *Patch, widget: *gtk.Widget, targetable: bool) void {
        self.apply(widget, targetable);
        var child = widget.getFirstChild();
        while (child) |current| : (child = current.getNextSibling()) {
            self.setSubtree(current, targetable);
        }
    }

    pub fn setDescendantsExcept(self: *Patch, widget: *gtk.Widget, targetable: bool, keep: ?*gtk.Widget) void {
        var child = widget.getFirstChild();
        while (child) |current| : (child = current.getNextSibling()) {
            self.applyExcept(current, targetable, keep);
        }
    }

    fn applyExcept(self: *Patch, widget: *gtk.Widget, targetable: bool, keep: ?*gtk.Widget) void {
        if (keep) |kept| {
            if (widget == kept) {
                self.setSubtree(widget, true);
                return;
            }
            if (widgetInSubtree(widget, kept)) {
                self.apply(widget, true);
                var child = widget.getFirstChild();
                while (child) |current| : (child = current.getNextSibling()) {
                    self.applyExcept(current, targetable, keep);
                }
                return;
            }
        }
        self.setSubtree(widget, targetable);
    }

    pub fn restore(self: *Patch) void {
        var index = self.entries.items.len;
        while (index > 0) {
            index -= 1;
            const entry = self.entries.items[index];
            entry.widget.setCanTarget(entry.previous);
        }
        self.entries.clearRetainingCapacity();
    }
};

fn widgetInSubtree(root: *gtk.Widget, target: ?*gtk.Widget) bool {
    const wanted = target orelse return false;
    if (root == wanted) return true;
    var child = root.getFirstChild();
    while (child) |current| : (child = current.getNextSibling()) {
        if (widgetInSubtree(current, wanted)) return true;
    }
    return false;
}

test "targetable declarations compile" {
    std.testing.refAllDecls(@This());
}
