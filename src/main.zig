const std = @import("std");
const gdk = @import("gdk4");
const gio = @import("gio2");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const mpv = @import("mpv");

extern fn epoxy_eglGetProcAddress(name: [*:0]const u8) ?*anyopaque;

const App = struct {
    app: *gtk.Application,
    style: *pearl.Style,

    fn activate(_: *gio.Application, self: *App) callconv(.c) void {
        const win = gtk.ApplicationWindow.new(self.app).as(gtk.Window);
        win.setTitle("onda");
        win.setDefaultSize(640, 360);
        self.style.apply(win.as(gtk.Widget));
        win.present();
    }
};

pub fn main() void {
    gtk.init();
    pearl.init();
    const display = gdk.Display.getDefault() orelse return;
    gtk.IconTheme.getForDisplay(display).addResourcePath("/org/libpearl/icons");
    var style = pearl.Style.init(display);
    defer style.deinit();

    const app = gtk.Application.new("org.aqueous.Onda", .{ .handles_command_line = true });
    defer app.unref();
    var state: App = .{ .app = app, .style = &style };
    _ = gio.Application.signals.activate.connect(app.as(gio.Application), *App, App.activate, &state, .{});
    _ = app.as(gio.Application).run(0, null);

    const version = mpv.mpv_client_api_version();
    std.debug.print("mpv client API {d}.{d}\n", .{ version >> 16, version & 0xffff });
    _ = epoxy_eglGetProcAddress;
}

test {
    _ = @import("player.zig");
}
