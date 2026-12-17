// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const app = @import("app.zig");
const i18n = @import("i18n.zig");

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
    _ = @import("cli.zig");
    _ = @import("events.zig");
    _ = @import("i18n.zig");
    _ = @import("input.zig");
    _ = @import("mpv_node.zig");
    _ = @import("pending.zig");
    _ = @import("player.zig");
    _ = @import("seekbar.zig");
    _ = @import("state.zig");
    _ = @import("surface.zig");
}
