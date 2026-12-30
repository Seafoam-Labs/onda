// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gdk = @import("gdk4");
const gio = @import("gio2");
const gobject = @import("gobject2");
const gtk = @import("gtk4");
const pearl = @import("pearl");
const i18n = @import("../bootstrap/i18n.zig");
const appearance = @import("../controller/appearance.zig");
const preferences = @import("../controller/preferences.zig");
const settings = @import("../controller/settings.zig");
const opacity_sample = @import("opacity_sample.zig");
const seek_line = @import("seek_line.zig");

const theme_modes = [_]appearance.ThemeMode{ .follow_pearl, .light, .dark, .native_gtk };
const controls_hide_modes = [_]settings.ControlsHide{ .always, .fullscreen_only, .never };

pub const Handlers = struct {
    context: *anyopaque,
    close: *const fn (context: *anyopaque) void,
    save: *const fn (context: *anyopaque, screen: *SettingsScreen) void,
    /// The slider moved; the value is not saved yet.
    opacity_changed: *const fn (context: *anyopaque, percent: u8) void,
};

const opacity_step: f64 = 5;
const content_width = 940;
const Size = enum { regular, compact, narrow };

const Page = enum {
    playback,
    video,
    audio,
    subtitles,
    interface,
    advanced,
};

const Group = enum { player, application };

const page_order = [_]Page{
    .playback,
    .video,
    .audio,
    .subtitles,
    .interface,
    .advanced,
};

fn pageName(page: Page) [:0]const u8 {
    return switch (page) {
        .playback => "playback",
        .video => "video",
        .audio => "audio",
        .subtitles => "subtitles",
        .interface => "interface",
        .advanced => "advanced",
    };
}

fn pageTitle(page: Page) [:0]const u8 {
    return switch (page) {
        .playback => i18n.tr("Playback"),
        .video => i18n.tr("Video"),
        .audio => i18n.tr("Audio"),
        .subtitles => i18n.tr("Subtitles"),
        .interface => i18n.tr("Interface"),
        .advanced => i18n.tr("Advanced"),
    };
}

fn pageSubtitle(page: Page) [:0]const u8 {
    return switch (page) {
        .playback => i18n.tr("Playback behavior and player defaults."),
        .video => i18n.tr("Video output and rendering."),
        .audio => i18n.tr("Audio output and track defaults."),
        .subtitles => i18n.tr("Subtitle display and track defaults."),
        .interface => i18n.tr("Window and interface preferences."),
        .advanced => i18n.tr("Power-user options for the player."),
    };
}

fn pageIcon(page: Page) [*:0]const u8 {
    return switch (page) {
        .playback => "pearl-media-playback-start-symbolic",
        .video => "video-display-symbolic",
        .audio => "pearl-audio-volume-high-symbolic",
        .subtitles => "media-view-subtitles-symbolic",
        .interface => "view-grid-symbolic",
        .advanced => "pearl-emblem-system-symbolic",
    };
}

fn pageGroup(page: Page) Group {
    return switch (page) {
        .playback, .video, .audio, .subtitles => .player,
        .interface, .advanced => .application,
    };
}

fn settingTitle(id: settings.SettingId) [:0]const u8 {
    return switch (id) {
        .playback_keep_open => i18n.tr("Keep open"),
        .playback_keep_open_pause => i18n.tr("Pause when kept open"),
        .playback_start_paused => i18n.tr("Start paused"),
        .playback_shuffle => i18n.tr("Shuffle playlist on load"),
        .playback_hr_seek => i18n.tr("Seeking precision"),
        .video_hwdec => i18n.tr("Hardware decoding"),
        .video_deinterlace => i18n.tr("Deinterlace"),
        .video_rotate => i18n.tr("Rotate video"),
        .video_interpolation => i18n.tr("Motion interpolation"),
        .video_brightness => i18n.tr("Brightness"),
        .video_contrast => i18n.tr("Contrast"),
        .video_gamma => i18n.tr("Gamma"),
        .video_saturation => i18n.tr("Saturation"),
        .video_hue => i18n.tr("Hue"),
        .audio_languages => i18n.tr("Preferred audio languages"),
        .audio_pitch_correction => i18n.tr("Preserve pitch"),
        .audio_normalize_downmix => i18n.tr("Normalize downmix"),
        .audio_delay => i18n.tr("Audio delay"),
        .audio_channels => i18n.tr("Audio channels"),
        .audio_volume_max => i18n.tr("Maximum volume"),
        .subtitles_auto_load => i18n.tr("Auto-load subtitles"),
        .subtitles_languages => i18n.tr("Preferred subtitle languages"),
        .subtitles_embedded_fonts => i18n.tr("Embedded fonts"),
        .subtitles_font_size => i18n.tr("Subtitle font size"),
        .subtitles_position => i18n.tr("Subtitle position"),
        .subtitles_delay => i18n.tr("Subtitle delay"),
        .interface_cursor_autohide => i18n.tr("Hide cursor after inactivity"),
        .interface_cursor_autohide_fs_only => i18n.tr("Hide cursor only in fullscreen"),
        .interface_start_fullscreen => i18n.tr("Start fullscreen"),
    };
}

fn settingDescription(id: settings.SettingId) [:0]const u8 {
    return switch (id) {
        .playback_keep_open => i18n.tr("Choose what happens when the current file ends."),
        .playback_keep_open_pause => i18n.tr("Pause at end-of-file when Keep open is active."),
        .playback_start_paused => i18n.tr("Open new files paused instead of starting playback immediately."),
        .playback_shuffle => i18n.tr("Shuffle files and loaded playlists."),
        .playback_hr_seek => i18n.tr("Control when the player uses precise seeks beyond keyframes."),
        .video_hwdec => i18n.tr("Use hardware video decoding when available; falls back to software if needed."),
        .video_deinterlace => i18n.tr("Deinterlace interlaced video content."),
        .video_rotate => i18n.tr("Rotate the video output."),
        .video_interpolation => i18n.tr("Enable frame interpolation for smoother motion."),
        .video_brightness => i18n.tr("Adjust video brightness (-100 to 100)."),
        .video_contrast => i18n.tr("Adjust video contrast (-100 to 100)."),
        .video_gamma => i18n.tr("Adjust video gamma (-100 to 100)."),
        .video_saturation => i18n.tr("Adjust video saturation (-100 to 100)."),
        .video_hue => i18n.tr("Adjust video hue (-100 to 100)."),
        .audio_languages => i18n.tr("Language preference list for automatic audio track selection (comma-separated, for example eng,jpn; up to 256 bytes)."),
        .audio_pitch_correction => i18n.tr("Keep audio pitch unchanged when playback speed changes."),
        .audio_normalize_downmix => i18n.tr("Normalize volume when downmixing multi-channel audio."),
        .audio_delay => i18n.tr("Shift audio timing relative to video, in seconds."),
        .audio_channels => i18n.tr("Force an output channel layout; falls back automatically when needed."),
        .audio_volume_max => i18n.tr("Upper limit for volume in percent (100 to 1000)."),
        .subtitles_auto_load => i18n.tr("Automatically load external subtitle files."),
        .subtitles_languages => i18n.tr("Language preference list for automatic subtitle selection (comma-separated, for example eng,spa; up to 256 bytes)."),
        .subtitles_embedded_fonts => i18n.tr("Use fonts embedded in subtitle files."),
        .subtitles_font_size => i18n.tr("Subtitle font size (1 to 9000)."),
        .subtitles_position => i18n.tr("Subtitle vertical position (0 is top, 100 is bottom, up to 150)."),
        .subtitles_delay => i18n.tr("Shift subtitle timing relative to video, in seconds."),
        .interface_cursor_autohide => i18n.tr("Auto-hide the mouse cursor after the selected delay."),
        .interface_cursor_autohide_fs_only => i18n.tr("Only auto-hide the cursor while fullscreen."),
        .interface_start_fullscreen => i18n.tr("Start the window in fullscreen mode."),
    };
}

fn choiceLabel(id: settings.SettingId, value: []const u8) [:0]const u8 {
    switch (id) {
        .playback_keep_open => {
            if (std.mem.eql(u8, value, "no")) return i18n.tr("Stop at end");
            if (std.mem.eql(u8, value, "yes")) return i18n.tr("Pause at end");
            if (std.mem.eql(u8, value, "always")) return i18n.tr("Always pause at end");
        },
        .playback_hr_seek => {
            if (std.mem.eql(u8, value, "default")) return i18n.tr("Default");
            if (std.mem.eql(u8, value, "absolute")) return i18n.tr("Absolute seeks");
            if (std.mem.eql(u8, value, "yes")) return i18n.tr("Precise when possible");
            if (std.mem.eql(u8, value, "always")) return i18n.tr("Always precise");
            if (std.mem.eql(u8, value, "no")) return i18n.tr("Fast (keyframes)");
        },
        .video_hwdec => {
            if (std.mem.eql(u8, value, "no")) return i18n.tr("Off");
            if (std.mem.eql(u8, value, "auto-safe")) return i18n.tr("Auto (safe)");
            if (std.mem.eql(u8, value, "auto")) return i18n.tr("Auto");
            if (std.mem.eql(u8, value, "auto-copy")) return i18n.tr("Auto (copy)");
        },
        .video_deinterlace => {
            if (std.mem.eql(u8, value, "no")) return i18n.tr("Off");
            if (std.mem.eql(u8, value, "auto")) return i18n.tr("Auto");
            if (std.mem.eql(u8, value, "yes")) return i18n.tr("On");
        },
        .video_rotate => {
            if (std.mem.eql(u8, value, "0")) return i18n.tr("None");
            if (std.mem.eql(u8, value, "90")) return i18n.tr("90°");
            if (std.mem.eql(u8, value, "180")) return i18n.tr("180°");
            if (std.mem.eql(u8, value, "270")) return i18n.tr("270°");
        },
        .audio_channels => {
            if (std.mem.eql(u8, value, "auto-safe")) return i18n.tr("Auto (safe)");
            if (std.mem.eql(u8, value, "auto")) return i18n.tr("Auto");
            if (std.mem.eql(u8, value, "mono")) return i18n.tr("Mono");
            if (std.mem.eql(u8, value, "stereo")) return i18n.tr("Stereo");
            if (std.mem.eql(u8, value, "5.1")) return i18n.tr("5.1");
        },
        .subtitles_auto_load => {
            if (std.mem.eql(u8, value, "no")) return i18n.tr("Off");
            if (std.mem.eql(u8, value, "exact")) return i18n.tr("Exact match");
            if (std.mem.eql(u8, value, "fuzzy")) return i18n.tr("Fuzzy match");
            if (std.mem.eql(u8, value, "all")) return i18n.tr("All files");
        },
        .interface_cursor_autohide => {
            if (std.mem.eql(u8, value, "no")) return i18n.tr("Never");
            if (std.mem.eql(u8, value, "1000")) return i18n.tr("1 second");
            if (std.mem.eql(u8, value, "2000")) return i18n.tr("2 seconds");
            if (std.mem.eql(u8, value, "3000")) return i18n.tr("3 seconds");
            if (std.mem.eql(u8, value, "5000")) return i18n.tr("5 seconds");
        },
        else => {},
    }
    return i18n.tr("Unknown");
}

pub const SettingsScreen = struct {
    allocator: std.mem.Allocator = std.heap.c_allocator,
    handlers: Handlers = undefined,
    root: ?*gtk.Widget = null,
    stack: ?*gtk.Stack = null,
    heading: ?*gtk.Label = null,
    subtitle: ?*gtk.Label = null,
    entries_box: ?*gtk.Box = null,
    add_button: ?*gtk.Button = null,
    error_label: ?*gtk.Label = null,
    theme_dropdown: ?*gtk.DropDown = null,
    language_dropdown: ?*gtk.DropDown = null,
    language_choices: []i18n.LanguageOption = &.{},
    controls_hide_dropdown: ?*gtk.DropDown = null,
    seek_wave_switch: ?*gtk.Switch = null,
    window_buttons_switch: ?*gtk.Switch = null,
    window_buttons_row: ?*gtk.Widget = null,
    opacity_scale: ?*gtk.Scale = null,
    opacity_label: ?*gtk.Label = null,
    opacity_loading: bool = false,
    opacity_sample: opacity_sample.OpacitySample = .{},
    reduced_motion: bool = false,
    /// The title and the group names, which a narrow window has no room for.
    sidebar_labels: [3]?*gtk.Widget = @splat(null),
    size: Size = .regular,
    rows: std.ArrayList(Row) = .empty,
    playback_rows: std.ArrayList(SettingRow) = .empty,
    video_rows: std.ArrayList(SettingRow) = .empty,
    audio_rows: std.ArrayList(SettingRow) = .empty,
    subtitles_rows: std.ArrayList(SettingRow) = .empty,
    interface_rows: std.ArrayList(SettingRow) = .empty,
    nav_buttons: [page_order.len]?*gtk.ToggleButton = @splat(null),
    selected_page: usize = 0,
    updating_nav: bool = false,
    visible: bool = false,
    shutting_down: bool = false,

    const Row = struct {
        root: *gtk.Widget,
        name: *gtk.Entry,
        value: *gtk.Entry,
        remove: *gtk.Button,
    };

    const ChoiceControl = struct {
        dropdown: *gtk.DropDown,
        model: *gtk.StringList,
    };

    const NumericControl = struct {
        scale: *gtk.Scale,
        value_label: *gtk.Label,
    };

    const SettingControl = union(enum) {
        flag: *gtk.Switch,
        choice: ChoiceControl,
        number: NumericControl,
        spin: *gtk.SpinButton,
        text: *gtk.Entry,
    };

    const SettingRow = struct {
        spec: *const settings.OptionSpec,
        control: SettingControl,
        reset: ?*gtk.Button = null,
        effective: settings.Value,
        had_override: bool,
        reset_pending: bool = false,
        unknown_effective: ?[:0]u8 = null,
        unknown_index: ?c_uint = null,
        effective_text: ?[:0]u8 = null,
    };

    pub fn init(
        self: *SettingsScreen,
        allocator: std.mem.Allocator,
        handlers: Handlers,
        initial_preferences: *const preferences.Preferences,
        effective: *const settings.Effective,
    ) void {
        self.* = .{
            .allocator = allocator,
            .handlers = handlers,
        };
        self.language_choices = i18n.discoverLanguages(allocator, initial_preferences.interface.language) catch |err| blk: {
            std.log.err("failed to discover interface languages: {s}", .{@errorName(err)});
            break :blk &.{};
        };

        const root = gtk.Box.new(.horizontal, 0);
        const root_widget = root.as(gtk.Widget);
        root_widget.addCssClass("onda-settings-screen");
        root_widget.addCssClass("onda-settings-hidden");
        root_widget.setHexpand(1);
        root_widget.setVexpand(1);
        root_widget.setCanTarget(0);
        root_widget.setCanFocus(0);
        const key_controller = gtk.EventControllerKey.new();
        key_controller.as(gtk.EventController).setPropagationPhase(.bubble);
        _ = gtk.EventControllerKey.signals.key_pressed.connect(key_controller, *SettingsScreen, onKeyPressed, self, .{});
        root_widget.addController(key_controller.as(gtk.EventController));
        self.root = root_widget;

        const shell = gtk.Box.new(.horizontal, 0);
        shell.as(gtk.Widget).addCssClass("onda-settings-shell");
        shell.as(gtk.Widget).setHexpand(1);
        root.append(shell.as(gtk.Widget));
        shell.append(self.buildSidebar());

        const main = gtk.Box.new(.vertical, 0);
        const main_widget = main.as(gtk.Widget);
        main_widget.addCssClass("onda-settings-content");
        main_widget.setHexpand(1);
        main_widget.setVexpand(1);
        // Clips the page and footer to the rounded corners.
        main_widget.setOverflow(.hidden);
        const stack = gtk.Stack.new();
        stack.setHhomogeneous(0);
        stack.setVhomogeneous(0);
        stack.setTransitionType(.none);
        stack.as(gtk.Widget).setHexpand(1);
        stack.as(gtk.Widget).setVexpand(1);
        self.stack = stack;

        for (page_order) |page| {
            const scroller = gtk.ScrolledWindow.new();
            scroller.setPolicy(.never, .automatic);
            scroller.as(gtk.Widget).setHexpand(1);
            scroller.as(gtk.Widget).setVexpand(1);

            const body = pearl.widgets.column(8);
            const body_widget = body.as(gtk.Widget);
            body_widget.addCssClass("onda-settings-page");
            body_widget.setHexpand(1);
            body_widget.setVexpand(1);
            switch (page) {
                .playback => self.buildPlaybackPage(body),
                .video => self.buildVideoPage(body),
                .audio => self.buildAudioPage(body),
                .subtitles => self.buildSubtitlesPage(body),
                .interface => self.buildInterfacePage(body),
                .advanced => self.buildAdvancedPage(body),
            }
            scroller.setChild(pearl.widgets.clamp(content_width, body_widget));
            pearl.widgets.name(scroller.as(gtk.Widget), pageTitle(page).ptr);
            _ = stack.addNamed(scroller.as(gtk.Widget), pageName(page));
        }

        const close = pearl.widgets.iconButton("pearl-window-close-symbolic", i18n.tr("Close settings").ptr);
        close.as(gtk.Widget).addCssClass("onda-settings-close");
        close.as(gtk.Widget).setHalign(.end);
        close.as(gtk.Widget).setValign(.start);
        _ = gtk.Button.signals.clicked.connect(close, *SettingsScreen, onCancelClicked, self, .{});
        const pages = gtk.Overlay.new();
        const column = pearl.widgets.column(0);
        column.append(self.buildHeader());
        column.append(stack.as(gtk.Widget));
        pages.setChild(column.as(gtk.Widget));
        pages.addOverlay(close.as(gtk.Widget));
        main.append(pages.as(gtk.Widget));

        const footer = gtk.Box.new(.horizontal, 12);
        const footer_widget = footer.as(gtk.Widget);
        footer_widget.addCssClass("onda-settings-footer");
        footer_widget.setHexpand(1);
        const error_label = pearl.widgets.label("", "pearl-secondary");
        error_label.setWrap(1);
        // Bounds the height requested at minimum width, which hid the footer.
        error_label.setEllipsize(.end);
        error_label.setLines(2);
        const error_widget = error_label.as(gtk.Widget);
        error_widget.setHexpand(1);
        self.error_label = error_label;
        const cancel = gtk.Button.newWithLabel(i18n.tr("Cancel").ptr);
        _ = gtk.Button.signals.clicked.connect(cancel, *SettingsScreen, onCancelClicked, self, .{});
        const save = gtk.Button.newWithLabel(i18n.tr("Save").ptr);
        save.as(gtk.Widget).addCssClass("pearl-primary");
        _ = gtk.Button.signals.clicked.connect(save, *SettingsScreen, onSaveClicked, self, .{});
        footer.append(error_widget);
        footer.append(cancel.as(gtk.Widget));
        footer.append(save.as(gtk.Widget));
        main.append(footer_widget);

        const side = gtk.Box.new(.vertical, 0);
        const strip = gtk.WindowHandle.new();
        strip.as(gtk.Widget).addCssClass("onda-settings-title-strip");
        side.append(strip.as(gtk.Widget));
        side.append(main_widget);
        shell.append(side.as(gtk.Widget));

        self.reload(initial_preferences, effective);
        self.selectPage(0);
    }

    fn buildHeader(self: *SettingsScreen) *gtk.Widget {
        const header = pearl.widgets.column(7);
        header.as(gtk.Widget).addCssClass("onda-settings-header");
        const heading = pearl.widgets.label("", "onda-settings-heading");
        heading.setWrap(0);
        heading.setEllipsize(.end);
        const subtitle = pearl.widgets.label("", "pearl-secondary");
        header.append(heading.as(gtk.Widget));
        header.append(subtitle.as(gtk.Widget));
        self.heading = heading;
        self.subtitle = subtitle;
        const handle = gtk.WindowHandle.new();
        handle.setChild(pearl.widgets.clamp(content_width, header.as(gtk.Widget)));
        return handle.as(gtk.Widget);
    }

    fn buildSidebar(self: *SettingsScreen) *gtk.Widget {
        const sidebar = gtk.Box.new(.vertical, 0);
        const sidebar_widget = sidebar.as(gtk.Widget);
        sidebar_widget.addCssClass("onda-settings-sidebar");
        sidebar_widget.setHexpand(0);
        sidebar_widget.setVexpand(1);

        const header = pearl.widgets.row(3);
        header.as(gtk.Widget).addCssClass("onda-settings-sidebar-header");
        const back = pearl.widgets.iconButton("pearl-go-previous-symbolic", i18n.tr("Back to the player").ptr);
        back.as(gtk.Widget).setValign(.center);
        _ = gtk.Button.signals.clicked.connect(back, *SettingsScreen, onCancelClicked, self, .{});
        header.append(back.as(gtk.Widget));
        const title = pearl.widgets.label(i18n.tr("Onda Settings").ptr, "onda-settings-sidebar-title");
        title.setWrap(0);
        header.append(title.as(gtk.Widget));
        self.sidebar_labels[0] = title.as(gtk.Widget);
        const handle = gtk.WindowHandle.new();
        handle.setChild(header.as(gtk.Widget));
        sidebar.append(handle.as(gtk.Widget));

        const nav = gtk.Box.new(.vertical, 2);
        const nav_widget = nav.as(gtk.Widget);
        nav_widget.addCssClass("onda-settings-nav");
        nav_widget.setHexpand(1);

        var label_count: usize = 1;
        var current_group: ?Group = null;
        for (page_order, 0..) |page, index| {
            const group = pageGroup(page);
            if (current_group == null or current_group.? != group) {
                const group_title: [:0]const u8 = switch (group) {
                    .player => i18n.tr("Player"),
                    .application => i18n.tr("Application"),
                };
                const group_label = pearl.widgets.label(group_title.ptr, "pearl-secondary");
                group_label.setWrap(0);
                group_label.as(gtk.Widget).addCssClass("onda-settings-nav-group");
                group_label.as(gtk.Widget).setHexpand(1);
                nav.append(group_label.as(gtk.Widget));
                self.sidebar_labels[label_count] = group_label.as(gtk.Widget);
                label_count += 1;
                current_group = group;
            }

            const button = self.buildNavButton(page);
            _ = gtk.ToggleButton.signals.toggled.connect(button, *SettingsScreen, onNavToggled, self, .{});
            nav.append(button.as(gtk.Widget));
            self.nav_buttons[index] = button;
        }

        const scroll = gtk.ScrolledWindow.new();
        scroll.setPolicy(.never, .automatic);
        scroll.as(gtk.Widget).setHexpand(1);
        scroll.as(gtk.Widget).setVexpand(1);
        scroll.setChild(nav_widget);
        sidebar.append(scroll.as(gtk.Widget));

        return sidebar_widget;
    }

    fn buildNavButton(_: *SettingsScreen, page: Page) *gtk.ToggleButton {
        const button = gtk.ToggleButton.new();
        const content = pearl.widgets.row(10);
        content.as(gtk.Widget).setHexpand(1);
        const image = pearl.widgets.icon(pageIcon(page));
        content.append(image.as(gtk.Widget));
        const label = pearl.widgets.label(pageTitle(page).ptr, null);
        label.setWrap(0);
        label.setEllipsize(.end);
        label.as(gtk.Widget).setHexpand(1);
        content.append(label.as(gtk.Widget));
        button.as(gtk.Button).setChild(content.as(gtk.Widget));
        const widget = button.as(gtk.Widget);
        widget.addCssClass("flat");
        widget.addCssClass("onda-settings-nav-item");
        widget.setHalign(.fill);
        widget.setHexpand(1);
        pearl.widgets.name(widget, pageTitle(page).ptr);
        return button;
    }

    fn buildPlaybackPage(self: *SettingsScreen, body: *gtk.Box) void {
        const card = appendCard(body);
        for (&settings.playback_specs) |*spec| {
            self.appendSettingRow(&self.playback_rows, card, spec) catch |err| {
                std.log.err("failed to add playback setting: {s}", .{@errorName(err)});
            };
        }
    }

    /// Adds a titled group of rows to a page.
    fn appendSection(body: *gtk.Box, title: [:0]const u8, detail: [:0]const u8) *gtk.Box {
        const heading = pearl.widgets.column(2);
        heading.as(gtk.Widget).addCssClass("onda-settings-section");
        heading.append(pearl.widgets.label(title.ptr, "onda-settings-section-title").as(gtk.Widget));
        heading.append(pearl.widgets.label(detail.ptr, "pearl-secondary").as(gtk.Widget));
        body.append(heading.as(gtk.Widget));
        return appendCard(body);
    }

    fn appendCard(body: *gtk.Box) *gtk.Box {
        const card = pearl.widgets.column(0);
        card.as(gtk.Widget).addCssClass("onda-settings-card");
        body.append(card.as(gtk.Widget));
        return card;
    }

    fn buildVideoPage(self: *SettingsScreen, body: *gtk.Box) void {
        const decoding = [_]settings.SettingId{ .video_hwdec, .video_deinterlace };
        const transform = [_]settings.SettingId{ .video_rotate, .video_interpolation };
        const picture = [_]settings.SettingId{
            .video_brightness,
            .video_contrast,
            .video_gamma,
            .video_saturation,
            .video_hue,
        };
        self.appendSettingSection(
            body,
            &self.video_rows,
            i18n.tr("Decoding"),
            i18n.tr("Hardware decoding and deinterlacing."),
            &decoding,
        );
        self.appendSettingSection(
            body,
            &self.video_rows,
            i18n.tr("Transform"),
            i18n.tr("Rotation and motion interpolation."),
            &transform,
        );
        self.appendSettingSection(
            body,
            &self.video_rows,
            i18n.tr("Picture"),
            i18n.tr("Brightness, contrast, gamma, saturation and hue adjustments."),
            &picture,
        );
    }

    fn buildAudioPage(self: *SettingsScreen, body: *gtk.Box) void {
        const track_defaults = [_]settings.SettingId{.audio_languages};
        const processing = [_]settings.SettingId{
            .audio_pitch_correction,
            .audio_normalize_downmix,
            .audio_channels,
        };
        const sync_volume = [_]settings.SettingId{
            .audio_delay,
            .audio_volume_max,
        };
        self.appendSettingSection(
            body,
            &self.audio_rows,
            i18n.tr("Track defaults"),
            i18n.tr("Language preference for automatic audio track selection."),
            &track_defaults,
        );
        self.appendSettingSection(
            body,
            &self.audio_rows,
            i18n.tr("Processing"),
            i18n.tr("Pitch, downmix and output channel layout."),
            &processing,
        );
        self.appendSettingSection(
            body,
            &self.audio_rows,
            i18n.tr("Sync and volume"),
            i18n.tr("Audio delay and volume limit."),
            &sync_volume,
        );
    }

    fn buildSubtitlesPage(self: *SettingsScreen, body: *gtk.Box) void {
        const loading = [_]settings.SettingId{
            .subtitles_auto_load,
            .subtitles_languages,
            .subtitles_embedded_fonts,
        };
        const appearance_ids = [_]settings.SettingId{
            .subtitles_font_size,
            .subtitles_position,
        };
        const timing = [_]settings.SettingId{.subtitles_delay};
        self.appendSettingSection(
            body,
            &self.subtitles_rows,
            i18n.tr("Loading"),
            i18n.tr("Automatic subtitle loading, language preference and embedded fonts."),
            &loading,
        );
        self.appendSettingSection(
            body,
            &self.subtitles_rows,
            i18n.tr("Appearance"),
            i18n.tr("Subtitle size and vertical position."),
            &appearance_ids,
        );
        self.appendSettingSection(
            body,
            &self.subtitles_rows,
            i18n.tr("Timing"),
            i18n.tr("Subtitle delay relative to video."),
            &timing,
        );
    }

    fn buildInterfacePage(self: *SettingsScreen, body: *gtk.Box) void {
        const appearance_card = appendCard(body);

        const theme_labels = [_][:0]const u8{
            i18n.tr("Follow Pearl"),
            i18n.tr("Light"),
            i18n.tr("Dark"),
            i18n.tr("System GTK theme"),
        };
        const theme_dropdown = buildMenuDropDown(&theme_labels);
        theme_dropdown.as(gtk.Widget).setHalign(.end);
        theme_dropdown.as(gtk.Widget).setValign(.center);
        pearl.widgets.name(theme_dropdown.as(gtk.Widget), i18n.tr("Theme").ptr);
        const theme_title = i18n.tr("Theme");
        const theme_description = i18n.tr("Follow Pearl uses Pearl's colors, System GTK theme uses the desktop's.");
        pearl.widgets.formRow(appearance_card, theme_title, theme_description, theme_dropdown.as(gtk.Widget));
        self.theme_dropdown = theme_dropdown;

        if (self.language_choices.len > 0) {
            const language_model = gtk.StringList.new(null);
            for (self.language_choices) |choice| language_model.append(choice.label.ptr);
            const language_dropdown = stringDropDown(language_model);
            language_dropdown.as(gtk.Widget).setHalign(.end);
            language_dropdown.as(gtk.Widget).setValign(.center);
            pearl.widgets.name(language_dropdown.as(gtk.Widget), i18n.tr("Language").ptr);
            pearl.widgets.formRow(
                appearance_card,
                i18n.tr("Language"),
                i18n.tr("Choose the language for the interface. Restart Onda to apply a change."),
                language_dropdown.as(gtk.Widget),
            );
            self.language_dropdown = language_dropdown;
        }

        const opacity_row = pearl.widgets.row(8);
        opacity_row.as(gtk.Widget).setHalign(.end);
        opacity_row.as(gtk.Widget).setValign(.center);
        const opacity = gtk.Scale.newWithRange(.horizontal, 0, 100, opacity_step);
        opacity.setDrawValue(0);
        opacity.as(gtk.Range).setRoundDigits(0);
        const opacity_widget = opacity.as(gtk.Widget);
        opacity_widget.setSizeRequest(180, -1);
        opacity_widget.setValign(.center);
        pearl.widgets.name(opacity_widget, i18n.tr("Controls opacity").ptr);
        _ = gtk.Range.signals.value_changed.connect(opacity.as(gtk.Range), *SettingsScreen, onOpacityChanged, self, .{});
        const opacity_label = pearl.widgets.label("100%", "pearl-secondary");
        opacity_label.setWrap(0);
        opacity_label.as(gtk.Widget).setValign(.center);
        opacity_label.as(gtk.Widget).setHexpand(0);
        opacity_label.setWidthChars(5);
        opacity_label.setXalign(1);
        opacity_row.append(opacity_widget);
        opacity_row.append(opacity_label.as(gtk.Widget));
        pearl.widgets.formRow(
            appearance_card,
            i18n.tr("Controls opacity"),
            i18n.tr("Let the video show through the controls, the playlist, menus and settings."),
            opacity_row.as(gtk.Widget),
        );
        appearance_card.append(self.opacity_sample.init());
        self.opacity_scale = opacity;
        self.opacity_label = opacity_label;

        const controls_card = appendSection(
            body,
            i18n.tr("Window and controls"),
            i18n.tr("How the window, bars and cursor behave."),
        );

        const controls_labels = [_][:0]const u8{
            i18n.tr("Auto-hide"),
            i18n.tr("Auto-hide in fullscreen only"),
            i18n.tr("Always visible"),
        };
        const controls_dropdown = buildMenuDropDown(&controls_labels);
        controls_dropdown.as(gtk.Widget).setHalign(.end);
        controls_dropdown.as(gtk.Widget).setValign(.center);
        pearl.widgets.name(controls_dropdown.as(gtk.Widget), i18n.tr("Player bars").ptr);
        pearl.widgets.formRow(
            controls_card,
            i18n.tr("Player bars"),
            i18n.tr("Hide the top and bottom bars after inactivity, or keep the video between them."),
            controls_dropdown.as(gtk.Widget),
        );
        self.controls_hide_dropdown = controls_dropdown;

        const window_buttons = gtk.Switch.new();
        self.window_buttons_switch = window_buttons;
        self.window_buttons_row = pearl.widgets.formLine(
            controls_card,
            i18n.tr("Window buttons"),
            i18n.tr("Show them even though this desktop asks apps not to."),
            window_buttons.as(gtk.Widget),
        ).as(gtk.Widget);

        const seek_wave = gtk.Switch.new();
        const seek_wave_widget = seek_wave.as(gtk.Widget);
        seek_wave_widget.setHalign(.end);
        seek_wave_widget.setValign(.center);
        pearl.widgets.name(seek_wave_widget, i18n.tr("Seekbar wave").ptr);
        pearl.widgets.formRow(
            controls_card,
            i18n.tr("Seekbar wave"),
            i18n.tr("Ripple the played part of the seekbar. Reduced motion stops it."),
            seek_wave_widget,
        );
        self.seek_wave_switch = seek_wave;
        _ = gobject.Object.signals.notify.connect(seek_wave.as(gobject.Object), *SettingsScreen, onSeekWaveChanged, self, .{ .detail = "active" });
        for ([_]settings.SettingId{
            .interface_start_fullscreen,
            .interface_cursor_autohide_fs_only,
            .interface_cursor_autohide,
        }) |id| {
            self.appendSettingRow(&self.interface_rows, controls_card, settings.specForId(id)) catch |err| {
                std.log.err("failed to add interface setting: {s}", .{@errorName(err)});
            };
        }
    }

    fn appendSettingSection(
        self: *SettingsScreen,
        body: *gtk.Box,
        rows: *std.ArrayList(SettingRow),
        title_text: [:0]const u8,
        description_text: [:0]const u8,
        ids: []const settings.SettingId,
    ) void {
        const card = appendSection(body, title_text, description_text);
        for (ids) |id| {
            self.appendSettingRow(rows, card, settings.specForId(id)) catch |err| {
                std.log.err("failed to add setting: {s}", .{@errorName(err)});
            };
        }
    }

    fn appendSettingRow(
        self: *SettingsScreen,
        rows: *std.ArrayList(SettingRow),
        host: *gtk.Box,
        spec: *const settings.OptionSpec,
    ) !void {
        const title = settingTitle(spec.id);
        const description = settingDescription(spec.id);

        const control_row = pearl.widgets.row(8);
        const control_row_widget = control_row.as(gtk.Widget);
        control_row_widget.setHalign(.end);
        control_row_widget.setValign(.center);

        var control: SettingControl = undefined;
        var reset: ?*gtk.Button = null;
        switch (spec.kind) {
            .flag => {
                const toggle = gtk.Switch.new();
                toggle.as(gtk.Widget).setHalign(.end);
                toggle.as(gtk.Widget).setValign(.center);
                pearl.widgets.name(toggle.as(gtk.Widget), title.ptr);
                control = .{ .flag = toggle };
                control_row.append(toggle.as(gtk.Widget));
                reset = self.appendClearButton(control_row);
            },
            .choice => {
                const model = gtk.StringList.new(null);
                for (spec.choices) |choice| {
                    model.append(choiceLabel(spec.id, choice.value).ptr);
                }
                const dropdown = stringDropDown(model);
                dropdown.as(gtk.Widget).setHalign(.end);
                dropdown.as(gtk.Widget).setValign(.center);
                pearl.widgets.name(dropdown.as(gtk.Widget), title.ptr);
                control = .{ .choice = .{ .dropdown = dropdown, .model = model } };
                control_row.append(dropdown.as(gtk.Widget));
                reset = self.appendClearButton(control_row);
            },
            .number => switch (spec.number_style) {
                .slider => {
                    const scale = gtk.Scale.newWithRange(.horizontal, spec.min_value, spec.max_value, spec.step);
                    scale.setDrawValue(0);
                    scale.setDigits(@intCast(spec.decimals));
                    scale.as(gtk.Range).setRoundDigits(@intCast(spec.decimals));
                    const scale_widget = scale.as(gtk.Widget);
                    scale_widget.setSizeRequest(180, -1);
                    scale_widget.setHalign(.end);
                    scale_widget.setValign(.center);
                    pearl.widgets.name(scale_widget, title.ptr);
                    _ = gtk.Range.signals.value_changed.connect(scale.as(gtk.Range), *SettingsScreen, onSettingNumberChanged, self, .{});

                    const value_label = pearl.widgets.label("0", "pearl-secondary");
                    value_label.as(gtk.Widget).setHalign(.end);
                    value_label.as(gtk.Widget).setValign(.center);
                    value_label.as(gtk.Widget).setHexpand(0);
                    value_label.setWidthChars(5);
                    value_label.setXalign(1);

                    control = .{ .number = .{ .scale = scale, .value_label = value_label } };
                    control_row.append(scale_widget);
                    control_row.append(value_label.as(gtk.Widget));
                    reset = self.appendClearButton(control_row);
                },
                .spin => {
                    const spin = gtk.SpinButton.newWithRange(spec.min_value, spec.max_value, spec.step);
                    spin.setDigits(@intCast(spec.decimals));
                    spin.setNumeric(1);
                    const spin_widget = spin.as(gtk.Widget);
                    spin_widget.setSizeRequest(120, -1);
                    spin_widget.setHalign(.end);
                    spin_widget.setValign(.center);
                    pearl.widgets.name(spin_widget, title.ptr);
                    control = .{ .spin = spin };
                    control_row.append(spin_widget);
                    reset = self.appendClearButton(control_row);
                },
            },
            .text => {
                const entry = gtk.Entry.new();
                const entry_widget = entry.as(gtk.Widget);
                entry_widget.setSizeRequest(200, -1);
                entry_widget.setHalign(.end);
                entry_widget.setValign(.center);
                entry.setMaxLength(@intCast(settings.max_language_list));
                attachEntryByteLimit(self.allocator, entry, settings.max_language_list);
                entry.setPlaceholderText(i18n.tr("eng,jpn").ptr);
                pearl.widgets.name(entry_widget, title.ptr);
                control = .{ .text = entry };
                control_row.append(entry_widget);
                reset = self.appendClearButton(control_row);
            },
        }

        pearl.widgets.formRow(host, title, description, control_row_widget);

        try rows.append(self.allocator, .{
            .spec = spec,
            .control = control,
            .reset = reset,
            .effective = spec.default,
            .had_override = false,
        });
    }

    fn appendClearButton(self: *SettingsScreen, control_row: *gtk.Box) *gtk.Button {
        const clear = pearl.widgets.iconButton("view-refresh-symbolic", i18n.tr("Clear override and restore default value").ptr);
        const clear_widget = clear.as(gtk.Widget);
        clear_widget.addCssClass("flat");
        clear_widget.setValign(.center);
        clear_widget.setVisible(0);
        _ = gtk.Button.signals.clicked.connect(clear, *SettingsScreen, onSettingResetClicked, self, .{});
        control_row.append(clear_widget);
        return clear;
    }

    fn buildAdvancedPage(self: *SettingsScreen, body: *gtk.Box) void {
        const group = appendSection(
            body,
            i18n.tr("Custom options"),
            i18n.tr("These options are passed directly to the player engine using the same option names and values as an mpv.conf line. They are saved in onda's preferences and apply only to onda; options managed by the pages above should be changed there. Options that cannot change while playing, and removed options, apply after restart."),
        );
        const card = pearl.widgets.column(12);
        card.as(gtk.Widget).addCssClass("onda-settings-card-body");
        group.append(card.as(gtk.Widget));

        const example = pearl.widgets.label(
            i18n.tr("Example: option name \"speed\" with value \"1.25\".").ptr,
            "pearl-secondary",
        );
        example.setWrap(1);
        example.setMaxWidthChars(96);
        card.append(example.as(gtk.Widget));

        const headings = gtk.Box.new(.horizontal, 8);
        const headings_widget = headings.as(gtk.Widget);
        headings_widget.setHexpand(1);
        const name_heading = pearl.widgets.label(i18n.tr("Option name").ptr, "pearl-secondary");
        name_heading.setXalign(0);
        name_heading.as(gtk.Widget).setHexpand(1);
        const value_heading = pearl.widgets.label(i18n.tr("Option value").ptr, "pearl-secondary");
        value_heading.setXalign(0);
        value_heading.as(gtk.Widget).setHexpand(1);
        const remove_spacer = gtk.Label.new("");
        remove_spacer.as(gtk.Widget).setSizeRequest(34, -1);
        headings.append(name_heading.as(gtk.Widget));
        headings.append(value_heading.as(gtk.Widget));
        headings.append(remove_spacer.as(gtk.Widget));
        card.append(headings_widget);

        const entries_box = gtk.Box.new(.vertical, 8);
        const entries_widget = entries_box.as(gtk.Widget);
        entries_widget.addCssClass("onda-settings-options");
        entries_widget.setHexpand(1);
        self.entries_box = entries_box;
        card.append(entries_widget);

        const add = gtk.Button.newWithLabel(i18n.tr("Add option").ptr);
        self.add_button = add;
        const add_widget = add.as(gtk.Widget);
        add_widget.addCssClass("onda-settings-add-option");
        add_widget.setHalign(.start);
        _ = gtk.Button.signals.clicked.connect(add, *SettingsScreen, onAddClicked, self, .{});
        card.append(add_widget);
    }

    pub fn reload(self: *SettingsScreen, prefs: *const preferences.Preferences, effective: *const settings.Effective) void {
        if (self.shutting_down) return;
        self.reloadRows(self.playback_rows.items, &prefs.playback, &effective.playback, effective) catch return self.showError(i18n.tr("Out of memory."));
        self.reloadRows(self.video_rows.items, &prefs.video, &effective.video, effective) catch return self.showError(i18n.tr("Out of memory."));
        self.reloadRows(self.audio_rows.items, &prefs.audio, &effective.audio, effective) catch return self.showError(i18n.tr("Out of memory."));
        self.reloadRows(self.subtitles_rows.items, &prefs.subtitles, &effective.subtitles, effective) catch return self.showError(i18n.tr("Out of memory."));
        self.reloadRows(self.interface_rows.items, &prefs.interface, &effective.interface, effective) catch return self.showError(i18n.tr("Out of memory."));
        if (self.theme_dropdown) |dropdown| {
            dropdown.setSelected(@intCast(themeModeIndex(prefs.interface.theme)));
        }
        if (self.language_dropdown) |dropdown| {
            dropdown.setSelected(@intCast(languageOptionIndex(self.language_choices, prefs.interface.language)));
        }
        if (self.controls_hide_dropdown) |dropdown| {
            dropdown.setSelected(@intCast(controlsHideIndex(prefs.interface.controls_hide)));
        }
        if (self.seek_wave_switch) |toggle| toggle.setActive(@intFromBool(prefs.interface.seek_wave));
        if (self.window_buttons_switch) |toggle| toggle.setActive(@intFromBool(prefs.interface.window_buttons));
        if (self.opacity_scale) |scale| {
            self.opacity_loading = true;
            defer self.opacity_loading = false;
            scale.as(gtk.Range).setValue(@floatFromInt(prefs.interface.controls_opacity));
            // The lowest value is where the scale starts, so it signals no change.
            onOpacityChanged(scale.as(gtk.Range), self);
        }
        self.reloadAdvancedRows(prefs.mpv_options.items) catch |err| {
            std.log.err("failed to reload custom options: {s}", .{@errorName(err)});
            self.showError(i18n.tr("Unable to load custom options."));
        };
    }

    fn reloadRows(
        self: *SettingsScreen,
        rows: []SettingRow,
        prefs_section: anytype,
        effective_section: anytype,
        effective: *const settings.Effective,
    ) settings.SetError!void {
        for (rows) |*row| {
            self.clearRowLoadedText(row);
            row.effective = row.spec.default;
            const override = prefs_section.getValue(row.spec.id);
            var effective_value = effective_section.getValue(row.spec.id);
            if (effective_value == null) {
                if (effective.rawChoice(row.spec.id)) |raw| {
                    if (row.control == .choice) {
                        if (self.allocator.dupeSentinel(u8, raw, 0) catch null) |owned| {
                            var buffer: [512]u8 = undefined;
                            const label_text = i18n.format(
                                &buffer,
                                "Current mpv value ({value})",
                                &.{.{ .name = "value", .value = raw }},
                            ) catch i18n.tr("Current mpv value");
                            row.control.choice.model.append(label_text.ptr);
                            row.unknown_index = @intCast(row.spec.choices.len);
                            row.unknown_effective = owned;
                            effective_value = .{ .choice = owned };
                        }
                    }
                }
            }
            var final_effective = settings.normalizeValue(row.spec, effective_value orelse row.spec.default);
            if (row.spec.kind == .text) {
                if (final_effective == .text) {
                    const owned = try self.allocator.dupeSentinel(u8, final_effective.text, 0);
                    row.effective_text = owned;
                    final_effective = .{ .text = owned };
                }
            }
            const display = override orelse final_effective;
            setSettingRowValue(row, display) catch |err| {
                std.log.warn("failed to load setting '{s}': {s}", .{ row.spec.mpv_name, @errorName(err) });
            };
            row.effective = final_effective;
            row.had_override = override != null;
            row.reset_pending = false;
            if (row.reset) |reset| reset.as(gtk.Widget).setVisible(@intFromBool(row.had_override));
        }
    }

    fn clearRowLoadedText(self: *SettingsScreen, row: *SettingRow) void {
        if (row.unknown_effective) |text| {
            self.allocator.free(text);
            row.unknown_effective = null;
        }
        if (row.effective_text) |text| {
            self.allocator.free(text);
            row.effective_text = null;
        }
        if (row.unknown_index) |index| {
            switch (row.control) {
                .choice => |choice| choice.model.remove(index),
                else => {},
            }
            row.unknown_index = null;
        }
    }

    fn reloadAdvancedRows(self: *SettingsScreen, options: []const preferences.Option) !void {
        if (self.entries_box) |box| {
            for (self.rows.items) |row| box.remove(row.root);
        }
        self.rows.clearRetainingCapacity();
        self.updateAddOptionButton();
        for (options) |option| {
            _ = try self.appendRow(option.name, option.value);
            self.updateAddOptionButton();
        }
    }

    fn updateAddOptionButton(self: *SettingsScreen) void {
        const add_button = self.add_button orelse return;
        add_button.as(gtk.Widget).setSensitive(@intFromBool(self.rows.items.len < preferences.max_options));
    }

    pub fn setVisible(self: *SettingsScreen, visible: bool) void {
        const root = self.root orelse return;
        self.visible = visible;
        self.opacity_sample.setSettingsShown(visible);
        if (visible) {
            root.removeCssClass("onda-settings-hidden");
            root.setCanTarget(1);
            root.setCanFocus(1);
            if (self.error_label) |label| {
                label.setText(i18n.tr("Changes take effect when you save.").ptr);
                label.as(gtk.Widget).removeCssClass("onda-settings-error");
            }
        } else {
            root.addCssClass("onda-settings-hidden");
            root.setCanTarget(0);
            root.setCanFocus(0);
        }
    }

    pub fn setSampleColors(self: *SettingsScreen, colors: seek_line.Colors, over_video: bool) void {
        self.opacity_sample.setColors(colors, over_video);
    }

    pub fn setReducedMotion(self: *SettingsScreen, reduced: bool) void {
        self.reduced_motion = reduced;
        self.syncSampleWave();
    }

    /// Follows the switch before it is saved, like the opacity.
    fn syncSampleWave(self: *SettingsScreen) void {
        const toggle = self.seek_wave_switch orelse return;
        self.opacity_sample.setWaveEnabled(toggle.getActive() != 0 and !self.reduced_motion);
    }

    pub fn isVisible(self: *const SettingsScreen) bool {
        return self.visible;
    }

    /// The choice only matters where the compositor asks to leave the buttons out.
    pub fn offerWindowButtons(self: *SettingsScreen, offered: bool) void {
        const row = self.window_buttons_row orelse return;
        row.setVisible(@intFromBool(offered));
    }

    /// A small window gets thinner margins, and a narrow one a sidebar of icons.
    pub fn fit(self: *SettingsScreen, width: c_int, height: c_int) void {
        const root = self.root orelse return;
        if (width <= 0 or height <= 0) return;
        const size: Size = if (width < 680) .narrow else if (width < 900 or height < 600) .compact else .regular;
        self.opacity_sample.setStacked(width < 800);
        if (self.size == size) return;
        self.size = size;
        for ([_]struct { Size, [*:0]const u8 }{ .{ .compact, "onda-settings-compact" }, .{ .narrow, "onda-settings-narrow" } }) |entry| {
            if (size == entry[0]) root.addCssClass(entry[1]) else root.removeCssClass(entry[1]);
        }
        const wide = @intFromBool(size != .narrow);
        for (self.sidebar_labels) |maybe| if (maybe) |label| label.setVisible(wide);
        for (self.nav_buttons, page_order) |maybe, page| {
            const button = if (maybe) |button| button.as(gtk.Button) else continue;
            const image = button.getChild().?.getFirstChild().?;
            image.getNextSibling().?.setVisible(wide);
            image.setHexpand(1 - wide);
            button.as(gtk.Widget).setTooltipText(if (size == .narrow) pageTitle(page).ptr else null);
        }
    }

    pub fn focusInitial(self: *SettingsScreen) void {
        const button = self.nav_buttons[self.selected_page] orelse return;
        _ = button.as(gtk.Widget).grabFocus();
    }

    pub fn shutdown(self: *SettingsScreen) void {
        if (self.shutting_down) return;
        self.shutting_down = true;
        self.opacity_sample.shutdown();
        for (self.playback_rows.items) |*row| self.freeRowLoadedText(row);
        for (self.video_rows.items) |*row| self.freeRowLoadedText(row);
        for (self.audio_rows.items) |*row| self.freeRowLoadedText(row);
        for (self.subtitles_rows.items) |*row| self.freeRowLoadedText(row);
        for (self.interface_rows.items) |*row| self.freeRowLoadedText(row);
        self.rows.deinit(self.allocator);
        self.rows = .empty;
        self.playback_rows.deinit(self.allocator);
        self.playback_rows = .empty;
        self.video_rows.deinit(self.allocator);
        self.video_rows = .empty;
        self.audio_rows.deinit(self.allocator);
        self.audio_rows = .empty;
        self.subtitles_rows.deinit(self.allocator);
        self.subtitles_rows = .empty;
        self.interface_rows.deinit(self.allocator);
        self.interface_rows = .empty;
        i18n.freeLanguages(self.allocator, self.language_choices);
        self.language_choices = &.{};
        self.language_dropdown = null;
    }

    fn freeRowLoadedText(self: *SettingsScreen, row: *SettingRow) void {
        if (row.unknown_effective) |text| self.allocator.free(text);
        row.unknown_effective = null;
        if (row.effective_text) |text| self.allocator.free(text);
        row.effective_text = null;
    }

    pub fn showError(self: *SettingsScreen, text: [:0]const u8) void {
        const label = self.error_label orelse return;
        label.setText(text.ptr);
        label.as(gtk.Widget).addCssClass("onda-settings-error");
    }

    pub fn collectPlayback(self: *const SettingsScreen, out: *settings.Playback) settings.SetError!void {
        return collectRows(self.allocator, self.playback_rows.items, out);
    }

    pub fn collectVideo(self: *const SettingsScreen, out: *settings.Video) settings.SetError!void {
        return collectRows(self.allocator, self.video_rows.items, out);
    }

    pub fn collectAudio(self: *const SettingsScreen, out: *settings.Audio) settings.SetError!void {
        return collectRows(self.allocator, self.audio_rows.items, out);
    }

    pub fn collectSubtitles(self: *const SettingsScreen, out: *settings.Subtitles) settings.SetError!void {
        return collectRows(self.allocator, self.subtitles_rows.items, out);
    }

    pub fn collectInterface(self: *const SettingsScreen, out: *settings.Interface) settings.SetError!void {
        try collectRows(self.allocator, self.interface_rows.items, out);
        if (self.theme_dropdown) |dropdown| {
            const selected = dropdown.getSelected();
            out.theme = if (@as(usize, @intCast(selected)) < theme_modes.len)
                theme_modes[@intCast(selected)]
            else
                .follow_pearl;
        }
        if (self.language_dropdown) |dropdown| {
            const selected = @as(usize, @intCast(dropdown.getSelected()));
            if (selected < self.language_choices.len) {
                const code = self.language_choices[selected].code;
                if (out.language) |old| self.allocator.free(old);
                out.language = if (code.len > 0) try self.allocator.dupeSentinel(u8, code, 0) else null;
            }
        }
        if (self.controls_hide_dropdown) |dropdown| {
            const selected = dropdown.getSelected();
            out.controls_hide = if (@as(usize, @intCast(selected)) < controls_hide_modes.len)
                controls_hide_modes[@intCast(selected)]
            else
                .always;
        }
        if (self.seek_wave_switch) |toggle| out.seek_wave = toggle.getActive() != 0;
        if (self.window_buttons_switch) |toggle| out.window_buttons = toggle.getActive() != 0;
        if (self.opacity_scale) |scale| out.controls_opacity = @intFromFloat(@round(scale.as(gtk.Range).getValue()));
    }

    pub fn collectOptions(self: *const SettingsScreen, allocator: std.mem.Allocator, out: *std.ArrayList(preferences.Option)) !void {
        for (self.rows.items) |row| {
            const name_ptr = row.name.as(gtk.Editable).getText();
            const value_ptr = row.value.as(gtk.Editable).getText();
            const owned_name = allocator.dupeSentinel(u8, std.mem.span(name_ptr), 0) catch return error.OutOfMemory;
            const owned_value = allocator.dupeSentinel(u8, std.mem.span(value_ptr), 0) catch |err| {
                allocator.free(owned_name);
                return err;
            };
            out.append(allocator, .{ .name = owned_name, .value = owned_value }) catch |err| {
                allocator.free(owned_name);
                allocator.free(owned_value);
                return err;
            };
        }
    }

    fn selectPage(self: *SettingsScreen, index: usize) void {
        if (index >= page_order.len) return;
        const page = page_order[index];
        self.selected_page = index;
        if (self.stack) |stack| stack.setVisibleChildName(pageName(page));
        if (self.heading) |label| label.setText(pageTitle(page).ptr);
        if (self.subtitle) |label| label.setText(pageSubtitle(page).ptr);

        self.updating_nav = true;
        for (self.nav_buttons, 0..) |maybe, current| {
            if (maybe) |button| {
                if (button.getActive() != @intFromBool(current == index)) {
                    button.setActive(@intFromBool(current == index));
                }
            }
        }
        self.updating_nav = false;
    }

    fn appendRow(self: *SettingsScreen, name_text: [:0]const u8, value_text: [:0]const u8) !*gtk.Entry {
        const entries_box = self.entries_box orelse return error.NoPanel;
        const row = gtk.Box.new(.horizontal, 8);
        const row_widget = row.as(gtk.Widget);
        row_widget.setHexpand(1);

        const name_text_label = i18n.tr("Option name");
        const name = gtk.Entry.new();
        name.as(gtk.Widget).setHexpand(1);
        name.as(gtk.Widget).setSizeRequest(160, -1);
        name.setMaxLength(@intCast(preferences.max_option_name));
        attachEntryByteLimit(self.allocator, name, preferences.max_option_name);
        name.setPlaceholderText(name_text_label.ptr);
        pearl.widgets.name(name.as(gtk.Widget), name_text_label.ptr);
        name.as(gtk.Editable).setText(name_text.ptr);

        const value_text_label = i18n.tr("Option value");
        const value = gtk.Entry.new();
        value.as(gtk.Widget).setHexpand(1);
        value.setMaxLength(@intCast(preferences.max_option_value));
        attachEntryByteLimit(self.allocator, value, preferences.max_option_value);
        value.setPlaceholderText(value_text_label.ptr);
        pearl.widgets.name(value.as(gtk.Widget), value_text_label.ptr);
        value.as(gtk.Editable).setText(value_text.ptr);

        const remove_tooltip = i18n.tr("Remove option");
        const remove = pearl.widgets.iconButton("pearl-window-close-symbolic", remove_tooltip.ptr);
        remove.as(gtk.Widget).addCssClass("onda-settings-option-remove");
        _ = gtk.Button.signals.clicked.connect(remove, *SettingsScreen, onRemoveClicked, self, .{});

        row.append(name.as(gtk.Widget));
        row.append(value.as(gtk.Widget));
        row.append(remove.as(gtk.Widget));
        entries_box.append(row_widget);
        self.rows.append(self.allocator, .{
            .root = row_widget,
            .name = name,
            .value = value,
            .remove = remove,
        }) catch |err| {
            entries_box.remove(row_widget);
            return err;
        };
        return name;
    }

    fn onNavToggled(button: *gtk.ToggleButton, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down or self.updating_nav) return;
        var index: ?usize = null;
        for (self.nav_buttons, 0..) |maybe, current| {
            if (maybe == button) {
                index = current;
                break;
            }
        }
        const selected = index orelse return;
        if (button.getActive() == 0) {
            self.updating_nav = true;
            button.setActive(1);
            self.updating_nav = false;
            return;
        }
        self.selectPage(selected);
    }

    fn onCancelClicked(_: *gtk.Button, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.close(self.handlers.context);
    }

    fn onSaveClicked(_: *gtk.Button, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down) return;
        self.handlers.save(self.handlers.context, self);
    }

    fn onKeyPressed(_: *gtk.EventControllerKey, keyval: c_uint, _: c_uint, state: gdk.ModifierType, self: *SettingsScreen) callconv(.c) c_int {
        if (self.shutting_down or !self.visible) return 0;
        if (keyval != gdk.KEY_Escape) return 0;
        if (state.control_mask or state.alt_mask or state.meta_mask or state.super_mask) return 0;
        self.handlers.close(self.handlers.context);
        return 1;
    }

    fn onAddClicked(_: *gtk.Button, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down) return;
        if (self.rows.items.len >= preferences.max_options) {
            self.showError(i18n.tr("Too many custom options."));
            self.updateAddOptionButton();
            return;
        }
        const name_entry = self.appendRow("", "") catch |err| {
            std.log.err("failed to add settings row: {s}", .{@errorName(err)});
            if (err == error.OutOfMemory) self.showError(i18n.tr("Out of memory."));
            return;
        };
        self.updateAddOptionButton();
        _ = name_entry.as(gtk.Widget).grabFocus();
    }

    fn onRemoveClicked(remove: *gtk.Button, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down) return;
        for (self.rows.items, 0..) |row, index| {
            if (row.remove == remove) {
                const removed = self.rows.orderedRemove(index);
                if (self.entries_box) |box| box.remove(removed.root);
                self.updateAddOptionButton();
                return;
            }
        }
    }

    fn onSettingResetClicked(reset: *gtk.Button, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down) return;
        if (resetSettingRow(self.playback_rows.items, reset)) return;
        if (resetSettingRow(self.video_rows.items, reset)) return;
        if (resetSettingRow(self.audio_rows.items, reset)) return;
        if (resetSettingRow(self.subtitles_rows.items, reset)) return;
        _ = resetSettingRow(self.interface_rows.items, reset);
    }

    fn onSeekWaveChanged(_: *gobject.Object, _: *gobject.ParamSpec, self: *SettingsScreen) callconv(.c) void {
        if (!self.shutting_down) self.syncSampleWave();
    }

    fn onOpacityChanged(range: *gtk.Range, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down) return;
        const label = self.opacity_label orelse return;
        const value = range.getValue();
        const snapped = if (self.opacity_loading) value else @round(value / opacity_step) * opacity_step;
        if (snapped != value) return range.setValue(snapped);
        var buffer: [8]u8 = undefined;
        const text = std.mem.printSentinel(&buffer, "{d:.0}%", .{value}, 0) catch return;
        label.setText(text.ptr);
        self.opacity_sample.setOpacity(value / 100);
        self.handlers.opacity_changed(self.handlers.context, @intFromFloat(@round(value)));
    }

    fn onSettingNumberChanged(scale: *gtk.Range, self: *SettingsScreen) callconv(.c) void {
        if (self.shutting_down) return;
        for (self.playback_rows.items) |*row| {
            if (updateNumberLabel(row, scale)) return;
        }
        for (self.video_rows.items) |*row| {
            if (updateNumberLabel(row, scale)) return;
        }
        for (self.audio_rows.items) |*row| {
            if (updateNumberLabel(row, scale)) return;
        }
        for (self.subtitles_rows.items) |*row| {
            if (updateNumberLabel(row, scale)) return;
        }
        for (self.interface_rows.items) |*row| {
            if (updateNumberLabel(row, scale)) return;
        }
    }
};

const EntryByteLimit = struct {
    allocator: std.mem.Allocator,
    max_bytes: usize,
    adjusting: bool = false,
};

fn attachEntryByteLimit(allocator: std.mem.Allocator, entry: *gtk.Entry, max_bytes: usize) void {
    const limit = allocator.create(EntryByteLimit) catch return;
    limit.* = .{ .allocator = allocator, .max_bytes = max_bytes };
    _ = gtk.Editable.signals.changed.connect(entry.as(gtk.Editable), *EntryByteLimit, onEntryByteLimitChanged, limit, .{
        .destroyData = destroyEntryByteLimit,
    });
}

fn destroyEntryByteLimit(limit: *EntryByteLimit) callconv(.c) void {
    limit.allocator.destroy(limit);
}

fn onEntryByteLimitChanged(editable: *gtk.Editable, limit: *EntryByteLimit) callconv(.c) void {
    if (limit.adjusting) return;
    const text = std.mem.span(editable.getText());
    if (text.len <= limit.max_bytes) return;
    const end = utf8PrefixLen(text, limit.max_bytes);
    const truncated = limit.allocator.dupeSentinel(u8, text[0..end], 0) catch return;
    defer limit.allocator.free(truncated);
    limit.adjusting = true;
    editable.setText(truncated.ptr);
    limit.adjusting = false;
}

fn utf8PrefixLen(text: []const u8, max_bytes: usize) usize {
    if (text.len <= max_bytes) return text.len;
    var end = max_bytes;
    while (end > 0 and !std.unicode.utf8ValidateSlice(text[0..end])) end -= 1;
    return end;
}

fn collectRows(allocator: std.mem.Allocator, rows: []const SettingsScreen.SettingRow, out: anytype) settings.SetError!void {
    for (rows) |*row| {
        const current = try readSettingRow(row);
        if (!settings.shouldPersistValue(row.effective, current, row.spec.default, row.had_override, row.reset_pending)) continue;
        try out.setValue(allocator, row.spec.id, current);
    }
}

fn resetSettingRow(rows: []SettingsScreen.SettingRow, reset: *gtk.Button) bool {
    for (rows) |*row| {
        const row_reset = row.reset orelse continue;
        if (row_reset != reset) continue;
        setSettingRowValue(row, row.spec.default) catch return true;
        row.reset_pending = true;
        return true;
    }
    return false;
}

fn updateNumberLabel(row: *const SettingsScreen.SettingRow, range: *gtk.Range) bool {
    switch (row.control) {
        .number => |numeric| {
            if (numeric.scale.as(gtk.Range) != range) return false;
            const raw = range.getValue();
            const snapped = settings.snapNumber(row.spec, raw);
            if (snapped != raw) range.setValue(snapped);
            var buffer: [64]u8 = undefined;
            const text = formatNumber(&buffer, row.spec, snapped) orelse return true;
            numeric.value_label.setText(text.ptr);
            return true;
        },
        else => return false,
    }
}

fn setSettingRowValue(row: *const SettingsScreen.SettingRow, value: settings.Value) settings.SetError!void {
    switch (row.control) {
        .flag => |toggle| switch (value) {
            .flag => |enabled| toggle.setActive(@intFromBool(enabled)),
            .choice, .number, .text => return error.InvalidValue,
        },
        .choice => |choice_control| switch (value) {
            .choice => |text| {
                for (row.spec.choices, 0..) |choice, index| {
                    if (std.mem.eql(u8, choice.value, text)) {
                        choice_control.dropdown.setSelected(@intCast(index));
                        return;
                    }
                }
                if (row.unknown_index) |index| {
                    if (row.unknown_effective) |unknown| {
                        if (std.mem.eql(u8, unknown, text)) {
                            choice_control.dropdown.setSelected(index);
                            return;
                        }
                    }
                }
                return error.InvalidValue;
            },
            .flag, .number, .text => return error.InvalidValue,
        },
        .number => |numeric| switch (value) {
            .number => |number| {
                const snapped = settings.snapNumber(row.spec, number);
                numeric.scale.as(gtk.Range).setValue(snapped);
                var buffer: [64]u8 = undefined;
                const text = formatNumber(&buffer, row.spec, snapped) orelse return;
                numeric.value_label.setText(text.ptr);
            },
            .flag, .choice, .text => return error.InvalidValue,
        },
        .spin => |spin| switch (value) {
            .number => |number| spin.setValue(settings.snapNumber(row.spec, number)),
            .flag, .choice, .text => return error.InvalidValue,
        },
        .text => |entry| switch (value) {
            .text => |text| entry.as(gtk.Editable).setText(text.ptr),
            .flag, .choice, .number => return error.InvalidValue,
        },
    }
}

fn readSettingRow(row: *const SettingsScreen.SettingRow) settings.SetError!settings.Value {
    return switch (row.control) {
        .flag => |toggle| .{ .flag = toggle.getActive() != 0 },
        .choice => |choice_control| blk: {
            const selected = choice_control.dropdown.getSelected();
            if (@as(usize, @intCast(selected)) < row.spec.choices.len) {
                break :blk .{ .choice = row.spec.choices[@intCast(selected)].value };
            }
            if (row.unknown_index) |index| {
                if (selected == index) {
                    if (row.unknown_effective) |unknown| break :blk .{ .choice = unknown };
                }
            }
            return error.InvalidValue;
        },
        .number => |numeric| .{ .number = settings.snapNumber(row.spec, numeric.scale.as(gtk.Range).getValue()) },
        .spin => |spin| .{ .number = settings.snapNumber(row.spec, spin.getValue()) },
        .text => |entry| .{ .text = std.mem.span(entry.as(gtk.Editable).getText()) },
    };
}

fn stringDropDown(model: *gtk.StringList) *gtk.DropDown {
    // gtk_drop_down_new takes ownership of the model reference.
    return gtk.DropDown.new(model.as(gio.ListModel), null);
}

fn buildMenuDropDown(labels: []const [:0]const u8) *gtk.DropDown {
    const model = gtk.StringList.new(null);
    for (labels) |label| model.append(label.ptr);
    return stringDropDown(model);
}

fn themeModeIndex(mode: appearance.ThemeMode) usize {
    for (theme_modes, 0..) |candidate, index| {
        if (candidate == mode) return index;
    }
    return 0;
}

fn controlsHideIndex(mode: settings.ControlsHide) usize {
    for (controls_hide_modes, 0..) |candidate, index| {
        if (candidate == mode) return index;
    }
    return 0;
}

fn languageOptionIndex(choices: []const i18n.LanguageOption, language: ?[]const u8) usize {
    const code = language orelse "";
    for (choices, 0..) |choice, index| {
        if (std.mem.eql(u8, choice.code, code)) return index;
    }
    return 0;
}

fn formatNumber(buffer: []u8, spec: *const settings.OptionSpec, value: f64) ?[:0]const u8 {
    if (buffer.len == 0) return null;
    const writable = buffer[0 .. buffer.len - 1];
    const written = switch (spec.decimals) {
        0 => std.fmt.bufPrint(writable, "{d:.0}", .{value}) catch return null,
        1 => std.fmt.bufPrint(writable, "{d:.1}", .{value}) catch return null,
        2 => std.fmt.bufPrint(writable, "{d:.2}", .{value}) catch return null,
        else => std.fmt.bufPrint(writable, "{d:.3}", .{value}) catch return null,
    };
    writable[written.len] = 0;
    return writable[0..written.len :0];
}

test "entry byte limit truncates at a UTF-8 boundary" {
    const text = "aé";
    try std.testing.expectEqual(@as(usize, 0), utf8PrefixLen(text, 0));
    try std.testing.expectEqual(@as(usize, 1), utf8PrefixLen(text, 1));
    try std.testing.expectEqual(@as(usize, 1), utf8PrefixLen(text, 2));
    try std.testing.expectEqual(@as(usize, 3), utf8PrefixLen(text, 3));
}

test "settings screen declarations compile" {
    std.testing.refAllDecls(@This());
}
