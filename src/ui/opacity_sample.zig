// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const cairo = @import("cairo1");
const gobject = @import("gobject2");
const graphene = @import("graphene1");
const gsk = @import("gsk4");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const overlay_style = @import("overlay_style.zig");
const seek_line = @import("seek_line.zig");

const picture_width: c_int = 600;
const picture_height: c_int = 400;
const position: f64 = 0.35;

/// The player and its settings in miniature, at the opacity being chosen.
pub const OpacitySample = struct {
    pair: ?*gtk.Box = null,
    player: ?*gtk.Overlay = null,
    scenery: [2]?*gtk.DrawingArea = @splat(null),
    line: seek_line.SeekLine = .{},
    /// Hidden settings stay mapped, so the wave needs both to run.
    settings_shown: bool = false,
    mapped: bool = false,

    pub fn init(self: *OpacitySample) *gtk.Widget {
        self.* = .{};
        const pair = pearl.widgets.row(16);
        pair.setHomogeneous(1);
        self.pair = pair;
        const widget = pair.as(gtk.Widget);
        widget.addCssClass("onda-opacity-sample");
        widget.setCanTarget(0);
        widget.setCanFocus(0);
        const player = self.addPicture(pair, 0, i18n.tr("Player"));
        self.player = player;
        player.addOverlay(buildTopBar());
        player.addOverlay(self.buildStrip());
        const settings = self.addPicture(pair, 1, i18n.tr("Settings"));
        settings.addOverlay(buildSettings());
        hideFromAccessibility(widget);
        _ = gtk.Widget.signals.map.connect(widget, *OpacitySample, onMap, self, .{});
        _ = gtk.Widget.signals.unmap.connect(widget, *OpacitySample, onUnmap, self, .{});
        return widget;
    }

    /// The role covers one widget, not what is inside it.
    fn hideFromAccessibility(widget: *gtk.Widget) void {
        widget.as(gobject.Object).set("accessible-role", @as(c_int, @backingInt(gtk.AccessibleRole.none)), @as(?*anyopaque, null));
        var child = widget.getFirstChild();
        while (child) |inner| : (child = inner.getNextSibling()) hideFromAccessibility(inner);
    }

    fn addPicture(self: *OpacitySample, pair: *gtk.Box, index: usize, caption: [:0]const u8) *gtk.Overlay {
        const scenery = gtk.DrawingArea.new();
        scenery.setDrawFunc(drawScenery, null, null);
        self.scenery[index] = scenery;
        const picture = gtk.Overlay.new();
        picture.as(gtk.Widget).addCssClass("onda-opacity-picture");
        picture.as(gtk.Widget).setOverflow(.hidden);
        picture.setChild(scenery.as(gtk.Widget));

        const column = pearl.widgets.column(8);
        column.append(miniature(picture.as(gtk.Widget)));
        const label = pearl.widgets.label(caption.ptr, "pearl-secondary");
        label.setXalign(0.5);
        column.append(label.as(gtk.Widget));
        pair.append(column.as(gtk.Widget));
        return picture;
    }

    /// Lays `child` out at the picture's full size and shrinks it to fit.
    fn miniature(child: *gtk.Widget) *gtk.Widget {
        const Layout = struct {
            fn mode(_: *gtk.Widget) callconv(.c) gtk.SizeRequestMode {
                return .height_for_width;
            }
            fn measure(_: *gtk.Widget, orientation: gtk.Orientation, for_size: c_int, minimum: *c_int, natural: *c_int, minimum_baseline: *c_int, natural_baseline: *c_int) callconv(.c) void {
                minimum_baseline.* = -1;
                natural_baseline.* = -1;
                if (orientation == .horizontal) {
                    minimum.* = 0;
                    natural.* = picture_width;
                } else if (for_size < 0) {
                    minimum.* = 0;
                    natural.* = picture_height;
                } else {
                    minimum.* = heightFor(for_size);
                    natural.* = minimum.*;
                }
            }
            fn heightFor(width: c_int) c_int {
                return @divTrunc(@min(width, picture_width) * picture_height, picture_width);
            }
            fn allocate(host: *gtk.Widget, width: c_int, _: c_int, _: c_int) callconv(.c) void {
                const inner = host.getFirstChild() orelse return;
                inner.measure(.horizontal, -1, null, null, null, null);
                inner.measure(.vertical, picture_width, null, null, null, null);
                const shown = @min(width, picture_width);
                const left: graphene.Point = .{ .f_x = @floatFromInt(@divTrunc(width - shown, 2)), .f_y = 0 };
                // Ends on whole pixels, so the picture's edges stay sharp.
                const scale_x = @as(f32, @floatFromInt(shown)) / picture_width;
                const scale_y = @as(f32, @floatFromInt(heightFor(shown))) / picture_height;
                inner.allocate(picture_width, picture_height, -1, gsk.Transform.scale(gsk.Transform.translate(null, &left), scale_x, scale_y));
            }
        };
        const host = pearl.widgets.column(0);
        host.as(gtk.Widget).setLayoutManager(gtk.CustomLayout.new(Layout.mode, Layout.measure, Layout.allocate).as(gtk.LayoutManager));
        host.append(child);
        return host.as(gtk.Widget);
    }

    /// One above the other, for a window too small to have them side by side.
    pub fn setStacked(self: *OpacitySample, stacked: bool) void {
        const pair = self.pair orelse return;
        pair.as(gtk.Orientable).setOrientation(if (stacked) .vertical else .horizontal);
    }

    /// A wrapping label asks for the height of its narrowest shape.
    fn textLine(text: [:0]const u8, class: ?[*:0]const u8) *gtk.Widget {
        const label = pearl.widgets.label(text.ptr, class);
        label.setWrap(0);
        label.setEllipsize(.end);
        return label.as(gtk.Widget);
    }

    fn buildSettings() *gtk.Widget {
        const screen = pearl.widgets.row(0);
        screen.as(gtk.Widget).addCssClass("onda-settings-screen");
        screen.as(gtk.Widget).addCssClass("onda-settings-compact");
        const shell = pearl.widgets.row(0);
        shell.as(gtk.Widget).addCssClass("onda-settings-shell");
        shell.as(gtk.Widget).setHexpand(1);
        screen.append(shell.as(gtk.Widget));

        const sidebar = pearl.widgets.column(0);
        sidebar.as(gtk.Widget).addCssClass("onda-settings-sidebar");
        sidebar.as(gtk.Widget).setHexpand(0);
        const header = pearl.widgets.row(3);
        header.as(gtk.Widget).addCssClass("onda-settings-sidebar-header");
        appendButtons(header, &.{"pearl-go-previous-symbolic"});
        header.append(textLine(i18n.tr("Onda Settings"), "onda-settings-sidebar-title"));
        sidebar.append(header.as(gtk.Widget));
        const nav = pearl.widgets.column(2);
        nav.as(gtk.Widget).addCssClass("onda-settings-nav");
        for ([_]struct { [*:0]const u8, [:0]const u8 }{
            .{ "pearl-media-playback-start-symbolic", i18n.tr("Playback") },
            .{ "video-display-symbolic", i18n.tr("Video") },
            .{ "pearl-audio-volume-high-symbolic", i18n.tr("Audio") },
            .{ "view-grid-symbolic", i18n.tr("Interface") },
        }, 0..) |entry, index| {
            const button = gtk.ToggleButton.new();
            button.as(gtk.Widget).addCssClass("onda-settings-nav-item");
            const content = pearl.widgets.row(10);
            content.append(pearl.widgets.icon(entry[0]).as(gtk.Widget));
            content.append(textLine(entry[1], null));
            button.as(gtk.Button).setChild(content.as(gtk.Widget));
            button.setActive(@intFromBool(index == 3));
            nav.append(button.as(gtk.Widget));
        }
        sidebar.append(nav.as(gtk.Widget));
        shell.append(sidebar.as(gtk.Widget));

        const content = pearl.widgets.column(0);
        content.as(gtk.Widget).addCssClass("onda-settings-content");
        content.as(gtk.Widget).setHexpand(1);
        const heading = pearl.widgets.column(7);
        heading.as(gtk.Widget).addCssClass("onda-settings-header");
        heading.append(textLine(i18n.tr("Interface"), "onda-settings-heading"));
        heading.append(textLine(i18n.tr("Window and interface preferences."), "pearl-secondary"));
        content.append(heading.as(gtk.Widget));
        const page = pearl.widgets.column(0);
        page.as(gtk.Widget).addCssClass("onda-settings-page");
        const card = pearl.widgets.column(0);
        card.as(gtk.Widget).addCssClass("onda-settings-card");
        for ([_][:0]const u8{ i18n.tr("Seekbar wave"), i18n.tr("Start fullscreen"), i18n.tr("Auto-hide cursor") }, 0..) |text, index| {
            const toggle = gtk.Switch.new();
            toggle.setActive(@intFromBool(index != 1));
            toggle.as(gtk.Widget).setValign(.center);
            const row = pearl.widgets.row(16);
            row.as(gtk.Widget).addCssClass("settings-form-row");
            row.append(textLine(text, "settings-row-title"));
            row.append(toggle.as(gtk.Widget));
            card.append(row.as(gtk.Widget));
        }
        page.append(card.as(gtk.Widget));
        content.append(page.as(gtk.Widget));
        content.as(gtk.Widget).setVexpand(1);
        const side = pearl.widgets.column(0);
        const strip = pearl.widgets.row(0);
        strip.as(gtk.Widget).addCssClass("onda-settings-title-strip");
        side.append(strip.as(gtk.Widget));
        side.append(content.as(gtk.Widget));
        shell.append(side.as(gtk.Widget));
        return screen.as(gtk.Widget);
    }

    fn buildTopBar() *gtk.Widget {
        const bar = pearl.widgets.row(4);
        const widget = bar.as(gtk.Widget);
        widget.addCssClass("onda-top-bar");
        widget.setValign(.start);
        const title = pearl.widgets.label(i18n.tr("Your video").ptr, "onda-top-bar-title");
        title.as(gtk.Widget).setHexpand(1);
        bar.append(title.as(gtk.Widget));
        appendButtons(bar, &.{ "pearl-document-open-symbolic", "pearl-media-playlist-symbolic", "pearl-emblem-system-symbolic" });
        return widget;
    }

    fn buildStrip(self: *OpacitySample) *gtk.Widget {
        const strip = gtk.Overlay.new();
        const widget = strip.as(gtk.Widget);
        widget.addCssClass("pearl-media-card");
        widget.setValign(.end);
        strip.setChild(self.line.init().as(gtk.Widget));
        self.line.setShown(false);
        self.line.setPlaying(true);
        self.line.setPosition(position, null, false);

        const row = pearl.widgets.row(4);
        row.as(gtk.Widget).addCssClass("onda-control-row");
        row.as(gtk.Widget).setValign(.end);
        row.as(gtk.Widget).setSizeRequest(-1, seek_line.strip_height);
        appendButtons(row, &.{ "pearl-media-skip-backward-symbolic", "pearl-media-playback-pause-symbolic", "pearl-media-skip-forward-symbolic" });
        const time = pearl.widgets.label("0:42 / 2:00", "onda-time");
        time.as(gtk.Widget).setHexpand(1);
        row.append(time.as(gtk.Widget));
        appendButtons(row, &.{ "pearl-audio-volume-high-symbolic", "pearl-media-subtitles-symbolic", "pearl-view-fullscreen-symbolic" });
        if (row.as(gtk.Widget).getFirstChild()) |first| {
            if (first.getNextSibling()) |play| play.addCssClass("pearl-media-primary");
        }
        strip.addOverlay(row.as(gtk.Widget));
        return widget;
    }

    fn appendButtons(row: *gtk.Box, comptime icons: []const [:0]const u8) void {
        inline for (icons) |icon| {
            const button = gtk.Button.new();
            button.setChild(pearl.widgets.icon(icon.ptr).as(gtk.Widget));
            button.as(gtk.Widget).addCssClass("pearl-icon");
            button.as(gtk.Widget).setValign(.center);
            row.append(button.as(gtk.Widget));
        }
    }

    pub fn shutdown(self: *OpacitySample) void {
        self.line.shutdown();
        for (&self.scenery) |*scenery| {
            if (scenery.*) |area| area.setDrawFunc(null, null, null);
            scenery.* = null;
        }
        self.pair = null;
        self.player = null;
    }

    fn onMap(_: *gtk.Widget, self: *OpacitySample) callconv(.c) void {
        self.mapped = true;
        self.line.setShown(self.settings_shown);
    }

    fn onUnmap(_: *gtk.Widget, self: *OpacitySample) callconv(.c) void {
        self.mapped = false;
        self.line.setShown(false);
    }

    pub fn setSettingsShown(self: *OpacitySample, shown: bool) void {
        self.settings_shown = shown;
        self.line.setShown(shown and self.mapped);
    }

    pub fn setWaveEnabled(self: *OpacitySample, enabled: bool) void {
        self.line.setWaveEnabled(enabled);
    }

    pub fn setColors(self: *OpacitySample, colors: seek_line.Colors, over_video: bool) void {
        if (self.player) |player| overlay_style.setOverVideo(player.as(gtk.Widget), over_video);
        self.line.setColors(colors);
    }

    /// The other parts follow `--onda-opacity`.
    pub fn setOpacity(self: *OpacitySample, opacity: f64) void {
        self.line.setOpacity(opacity);
    }

    /// A bay at sunset. The sun's reflection runs behind the controls, so it shows
    /// how much gets through.
    fn drawScenery(_: *gtk.DrawingArea, cr: *cairo.Context, width: c_int, height: c_int, _: ?*anyopaque) callconv(.c) void {
        const w: f64 = @floatFromInt(width);
        const h: f64 = @floatFromInt(height);
        const horizon = @round(h * 0.6);
        const sun = @round(w * 0.7);

        fillGradient(cr, 0, horizon, w, &.{ .{ 0.33, 0.58, 0.90 }, .{ 0.79, 0.66, 0.83 }, .{ 1.0, 0.76, 0.54 } });
        // Cross the edge of the top bar, to show how much of them it covers.
        drawCloud(cr, w * 0.36, 62, 1);
        drawCloud(cr, w * 0.62, 58, 0.7);
        cr.setSourceRgb(1.0, 0.91, 0.70);
        cr.arc(sun, horizon - 6, 34, 0, std.math.tau);
        cr.fill();

        cr.setSourceRgb(0.44, 0.34, 0.56);
        cr.moveTo(0, horizon);
        cr.lineTo(0, horizon - 58);
        cr.curveTo(w * 0.12, horizon - 92, w * 0.22, horizon - 40, w * 0.33, horizon - 30);
        cr.curveTo(w * 0.42, horizon - 22, w * 0.46, horizon - 4, w * 0.52, horizon);
        cr.closePath();
        cr.fill();

        fillGradient(cr, horizon, h, w, &.{ .{ 0.96, 0.66, 0.56 }, .{ 0.52, 0.58, 0.80 }, .{ 0.24, 0.55, 0.78 } });
        cr.setSourceRgb(1.0, 0.91, 0.70);
        var row: f64 = 0;
        while (horizon + 6 + row * 9 < h) : (row += 1) {
            const half = 44 - row + @mod(row, 2) * 10;
            cr.rectangle(sun - half, horizon + 6 + row * 9, half * 2, 2);
        }
        cr.fill();
    }

    /// `y` is its flat lower edge.
    fn drawCloud(cr: *cairo.Context, x: f64, y: f64, size: f64) void {
        cr.setSourceRgb(1.0, 0.96, 0.95);
        for ([_][3]f64{ .{ -46, 14, 14 }, .{ -18, 24, 24 }, .{ 16, 18, 18 }, .{ 44, 11, 11 } }) |puff| {
            cr.newSubPath();
            cr.arc(x + puff[0] * size, y - puff[1] * size, puff[2] * size, 0, std.math.tau);
        }
        cr.rectangle(x - 46 * size, y - 14 * size, 90 * size, 14 * size);
        cr.fill();
    }

    fn fillGradient(cr: *cairo.Context, top: f64, bottom: f64, width: f64, comptime stops: []const [3]f64) void {
        const gradient = cairo.Pattern.linearCreate(0, top, 0, bottom);
        defer gradient.destroy();
        inline for (stops, 0..) |stop, index| {
            gradient.gradientAddColorStopRgb(@as(f64, index) / (stops.len - 1), stop[0], stop[1], stop[2]);
        }
        cr.setSource(gradient);
        cr.rectangle(0, top, width, bottom - top);
        cr.fill();
    }
};

test "opacity sample declarations compile" {
    std.testing.refAllDecls(@This());
}
