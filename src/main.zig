// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const glib = @import("glib2");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const app = @import("app.zig");
const cli = @import("bootstrap/cli.zig");
const i18n = @import("bootstrap/i18n.zig");
const version = @import("version.zig");

fn failConfigDir(message: [:0]const u8) noreturn {
    std.log.err("{s}", .{message});
    std.process.exit(2);
}

fn applyConfigDir(init: std.process.Init, args: anytype) void {
    const option = cli.configDirOption(args);
    const raw = switch (option) {
        .none => return,
        .invalid => failConfigDir(i18n.tr("onda: --config-dir requires a non-empty directory")),
        .path => |path| path,
    };
    const allocator = init.arena.allocator();
    const cwd = std.process.currentPathAlloc(init.io, allocator) catch
        failConfigDir(i18n.tr("onda: unable to determine working directory for --config-dir"));
    const dir = cli.resolveConfigDir(allocator, raw, cwd) catch
        failConfigDir(i18n.tr("onda: unable to resolve --config-dir"));
    if (glib.setenv("XDG_CONFIG_HOME", dir.ptr, 1) == 0)
        failConfigDir(i18n.tr("onda: unable to set XDG_CONFIG_HOME for --config-dir"));
}

pub fn main(init: std.process.Init) u8 {
    const args = init.minimal.args.toSlice(init.arena.allocator()) catch return 1;
    i18n.init(std.heap.c_allocator);
    defer i18n.deinit();
    // Both have to work without a display.
    switch (cli.infoOption(args)) {
        .none => {},
        .help => {
            glib.print("%s", i18n.tr("Usage: onda [OPTIONS...] [FILES...]\n\n  --config-dir=DIR  Use DIR as XDG_CONFIG_HOME for this process\n  --help, -h        Show this help\n  --version         Show version\n").ptr);
            return 0;
        },
        .version => {
            glib.print("onda %s\n", version.string.ptr);
            return 0;
        },
    }
    applyConfigDir(init, args);

    gtk.init();
    pearl.init();
    const display = gdk.Display.getDefault() orelse return 1;
    gtk.IconTheme.getForDisplay(display).addResourcePath("/org/libpearl/icons");

    var state: app.App = undefined;
    state.init(display) catch |err| {
        std.log.err("onda init failed: {s}", .{@errorName(err)});
        return 1;
    };
    defer state.deinit();

    const allocator = std.heap.c_allocator;
    const argv = allocator.alloc(?[*:0]u8, args.len + 1) catch return 1;
    defer allocator.free(argv);
    for (args, 0..) |arg, index| argv[index] = @constCast(arg.ptr);
    argv[args.len] = null;
    const status = state.run(@intCast(args.len), @ptrCast(argv.ptr));
    return std.math.cast(u8, status) orelse 1;
}

test {
    _ = @import("bootstrap/cli.zig");
    _ = @import("bootstrap/i18n.zig");
    _ = @import("bootstrap/pending.zig");
    _ = @import("controller/appearance.zig");
    _ = @import("controller/cursor_autohide.zig");
    _ = @import("controller/feedback.zig");
    _ = @import("controller/media_filter.zig");
    _ = @import("controller/metadata.zig");
    _ = @import("controller/overlay_visibility.zig");
    _ = @import("controller/playlist.zig");
    _ = @import("controller/preferences.zig");
    _ = @import("controller/seekbar.zig");
    _ = @import("controller/settings.zig");
    _ = @import("controller/state.zig");
    _ = @import("controller/theme_observer.zig");
    _ = @import("controller/tracks.zig");
    _ = @import("controller/waterline.zig");
    _ = @import("controller/window_bridge.zig");
    _ = @import("controller/window_sizing.zig");
    _ = @import("mpris.zig");
    _ = @import("player/events.zig");
    _ = @import("player/mpv_node.zig");
    _ = @import("player/player.zig");
    _ = @import("ui/control_bar.zig");
    _ = @import("ui/fades.zig");
    _ = @import("ui/input.zig");
    _ = @import("ui/opacity_sample.zig");
    _ = @import("ui/overlay_style.zig");
    _ = @import("ui/playlist_panel.zig");
    _ = @import("ui/seek_line.zig");
    _ = @import("ui/settings_screen.zig");
    _ = @import("ui/status_overlay.zig");
    _ = @import("ui/surface.zig");
    _ = @import("ui/targetable.zig");
    _ = @import("ui/toast.zig");
    _ = @import("ui/top_bar.zig");
    _ = @import("ui/track_menu.zig");
    _ = @import("ui/welcome.zig");
    _ = @import("ui/window_controls.zig");
}
