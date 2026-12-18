// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const app = @import("app.zig");
const i18n = @import("bootstrap/i18n.zig");

pub fn main(init: std.process.Init) void {
    gtk.init();
    pearl.init();
    i18n.init(std.heap.c_allocator);
    defer i18n.deinit();
    const display = gdk.Display.getDefault() orelse return;
    gtk.IconTheme.getForDisplay(display).addResourcePath("/org/libpearl/icons");

    var state: app.App = undefined;
    state.init(display) catch |err| {
        std.log.err("onda init failed: {s}", .{@errorName(err)});
        return;
    };
    defer state.deinit();

    const args = init.minimal.args.toSlice(init.arena.allocator()) catch return;
    const allocator = std.heap.c_allocator;
    const argv = allocator.alloc(?[*:0]u8, args.len + 1) catch return;
    defer allocator.free(argv);
    for (args, 0..) |arg, index| argv[index] = @constCast(arg.ptr);
    argv[args.len] = null;
    _ = state.run(@intCast(args.len), @ptrCast(argv.ptr));
}

test {
    _ = @import("bootstrap/cli.zig");
    _ = @import("bootstrap/i18n.zig");
    _ = @import("bootstrap/pending.zig");
    _ = @import("controller/cursor_autohide.zig");
    _ = @import("controller/overlay_visibility.zig");
    _ = @import("controller/seekbar.zig");
    _ = @import("controller/state.zig");
    _ = @import("controller/window_bridge.zig");
    _ = @import("controller/window_sizing.zig");
    _ = @import("player/events.zig");
    _ = @import("player/mpv_node.zig");
    _ = @import("player/player.zig");
    _ = @import("ui/control_bar.zig");
    _ = @import("ui/input.zig");
    _ = @import("ui/overlay_style.zig");
    _ = @import("ui/surface.zig");
}
