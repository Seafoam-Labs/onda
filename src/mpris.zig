// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");
const gio = @import("gio2");
const glib = @import("glib2");
const playlist = @import("controller/playlist.zig");
const state = @import("controller/state.zig");

pub const BUS_NAME: [:0]const u8 = "org.mpris.MediaPlayer2.onda";
pub const OBJECT_PATH: [:0]const u8 = "/org/mpris/MediaPlayer2";
pub const MEDIA_PLAYER_INTERFACE: [:0]const u8 = "org.mpris.MediaPlayer2";
pub const PLAYER_INTERFACE: [:0]const u8 = "org.mpris.MediaPlayer2.Player";
pub const IDENTITY: [:0]const u8 = "onda";
pub const DESKTOP_ENTRY: [:0]const u8 = "org.aqueous.Onda";
pub const MIN_RATE: f64 = 0.01;
pub const MAX_RATE: f64 = 100.0;
pub const MAX_METADATA_TEXT_BYTES: usize = 1024;
pub const MAX_ARTISTS: usize = 32;

const uri_schemes = [_][:0]const u8{ "file", "http", "https" };

fn validUtf8(text: []const u8) bool {
    return std.unicode.utf8ValidateSlice(text);
}

fn uriSupported(uri: []const u8) bool {
    const colon = std.mem.indexOfScalar(u8, uri, ':') orelse return false;
    if (colon == 0) return false;
    const scheme = uri[0..colon];
    for (uri_schemes) |supported| {
        if (std.ascii.eqlIgnoreCase(scheme, supported)) return true;
    }
    return false;
}

const introspection_xml: [:0]const u8 =
    \\<node>
    \\  <interface name="org.mpris.MediaPlayer2">
    \\    <method name="Raise"/>
    \\    <method name="Quit"/>
    \\    <property name="CanQuit" type="b" access="read"/>
    \\    <property name="Fullscreen" type="b" access="readwrite"/>
    \\    <property name="CanSetFullscreen" type="b" access="read"/>
    \\    <property name="CanRaise" type="b" access="read"/>
    \\    <property name="HasTrackList" type="b" access="read"/>
    \\    <property name="Identity" type="s" access="read"/>
    \\    <property name="DesktopEntry" type="s" access="read"/>
    \\    <property name="SupportedUriSchemes" type="as" access="read"/>
    \\    <property name="SupportedMimeTypes" type="as" access="read"/>
    \\  </interface>
    \\  <interface name="org.mpris.MediaPlayer2.Player">
    \\    <method name="Next"/>
    \\    <method name="Previous"/>
    \\    <method name="Pause"/>
    \\    <method name="PlayPause"/>
    \\    <method name="Stop"/>
    \\    <method name="Play"/>
    \\    <method name="Seek">
    \\      <arg name="Offset" type="x" direction="in"/>
    \\    </method>
    \\    <method name="SetPosition">
    \\      <arg name="TrackId" type="o" direction="in"/>
    \\      <arg name="Position" type="x" direction="in"/>
    \\    </method>
    \\    <method name="OpenUri">
    \\      <arg name="Uri" type="s" direction="in"/>
    \\    </method>
    \\    <signal name="Seeked">
    \\      <arg name="Position" type="x"/>
    \\    </signal>
    \\    <property name="PlaybackStatus" type="s" access="read"/>
    \\    <property name="LoopStatus" type="s" access="readwrite"/>
    \\    <property name="Rate" type="d" access="readwrite"/>
    \\    <property name="Shuffle" type="b" access="readwrite"/>
    \\    <property name="Metadata" type="a{sv}" access="read"/>
    \\    <property name="Volume" type="d" access="readwrite"/>
    \\    <property name="Position" type="x" access="read"/>
    \\    <property name="MinimumRate" type="d" access="read"/>
    \\    <property name="MaximumRate" type="d" access="read"/>
    \\    <property name="CanGoNext" type="b" access="read"/>
    \\    <property name="CanGoPrevious" type="b" access="read"/>
    \\    <property name="CanPlay" type="b" access="read"/>
    \\    <property name="CanPause" type="b" access="read"/>
    \\    <property name="CanSeek" type="b" access="read"/>
    \\    <property name="CanControl" type="b" access="read"/>
    \\  </interface>
    \\</node>
;

pub const PlaybackStatus = enum { playing, paused, stopped };
pub const LoopStatus = enum { none, track, playlist };

pub const SetPosition = struct {
    track_id: []const u8,
    position_us: i64,
};

pub const Action = union(enum) {
    next,
    previous,
    pause,
    play_pause,
    stop,
    play,
    seek_relative: i64,
    set_position: SetPosition,
    open_uri: []const u8,
    set_volume: f64,
    set_rate: f64,
    set_loop_status: LoopStatus,
    set_shuffle: bool,
    set_fullscreen: bool,
    raise,
    quit,
};

fn noopAction(_: ?*anyopaque, _: Action) void {}

pub const Handlers = struct {
    context: ?*anyopaque = null,
    action: *const fn (context: ?*anyopaque, action: Action) void = noopAction,
};

pub fn playbackStatusText(status: PlaybackStatus) [:0]const u8 {
    return switch (status) {
        .playing => "Playing",
        .paused => "Paused",
        .stopped => "Stopped",
    };
}

pub fn loopStatusText(status: LoopStatus) [:0]const u8 {
    return switch (status) {
        .none => "None",
        .track => "Track",
        .playlist => "Playlist",
    };
}

fn loopStatusFromText(text: []const u8) ?LoopStatus {
    if (std.mem.eql(u8, text, "None")) return .none;
    if (std.mem.eql(u8, text, "Track")) return .track;
    if (std.mem.eql(u8, text, "Playlist")) return .playlist;
    return null;
}

fn loopValueInfinite(value: ?[]const u8) bool {
    const raw = value orelse return false;
    const text = std.mem.trim(u8, raw, " \t\r\n");
    if (text.len == 0) return false;
    return std.ascii.eqlIgnoreCase(text, "inf") or
        std.ascii.eqlIgnoreCase(text, "always") or
        std.ascii.eqlIgnoreCase(text, "yes") or
        std.ascii.eqlIgnoreCase(text, "force");
}

pub fn propertyAffectsSnapshot(name: []const u8) bool {
    const relevant = [_][]const u8{
        "pause",
        "idle-active",
        "speed",
        "volume",
        "mute",
        "fullscreen",
        "seekable",
        "loop-file",
        "loop-playlist",
        "shuffle",
        "metadata",
        "media-title",
        "filename",
        "duration",
        "playlist",
        "playlist-pos",
        "playlist-count",
    };
    for (relevant) |candidate| {
        if (std.mem.eql(u8, name, candidate)) return true;
    }
    return false;
}

pub fn playbackStatus(st: *const state.State) PlaybackStatus {
    if (st.idle_active) return .stopped;
    if (st.pause) return .paused;
    return .playing;
}

pub fn loopStatus(st: *const state.State) LoopStatus {
    if (loopValueInfinite(st.loop_file)) return .track;
    if (loopValueInfinite(st.loop_playlist)) return .playlist;
    return .none;
}

pub fn canPlay(st: *const state.State) bool {
    return !st.idle_active or st.playlist.entries.items.len > 0;
}

pub fn canPause(st: *const state.State) bool {
    return !st.idle_active;
}

pub fn canSeek(st: *const state.State) bool {
    return !st.idle_active and st.seekable;
}

pub fn canGoNext(st: *const state.State, loop: LoopStatus) bool {
    const count = st.playlist.entries.items.len;
    if (count == 0) return false;
    if (loop == .playlist) return true;
    const index = st.playlist.activeIndex() orelse return false;
    return index + 1 < count;
}

pub fn canGoPrevious(st: *const state.State, loop: LoopStatus) bool {
    const count = st.playlist.entries.items.len;
    if (count == 0) return false;
    if (loop == .playlist) return true;
    const index = st.playlist.activeIndex() orelse return false;
    return index > 0;
}

pub fn rateFromState(speed: ?f64) f64 {
    const value = speed orelse return 1.0;
    if (!std.math.isFinite(value) or value <= 0) return 1.0;
    return @max(MIN_RATE, @min(MAX_RATE, value));
}

pub fn clampRate(value: f64) ?f64 {
    if (!std.math.isFinite(value) or value <= 0) return null;
    return @max(MIN_RATE, @min(MAX_RATE, value));
}

pub fn volumeFromState(volume: ?f64, mute: bool) f64 {
    if (mute) return 0.0;
    const value = volume orelse return 1.0;
    if (!std.math.isFinite(value) or value < 0) return 0;
    return value / 100.0;
}

pub fn clampVolume(value: f64) ?f64 {
    if (!std.math.isFinite(value)) return null;
    return @max(0, value);
}

fn secondsToMicros(seconds: f64) ?i64 {
    if (!std.math.isFinite(seconds)) return null;
    const micros = @round(seconds * 1_000_000.0);
    if (micros <= 0) return null;
    if (micros >= @as(f64, @floatFromInt(std.math.maxInt(i64)))) return std.math.maxInt(i64);
    return @intFromFloat(micros);
}

pub fn durationMicros(duration: ?f64) ?i64 {
    const seconds = duration orelse return null;
    if (!std.math.isFinite(seconds) or seconds <= 0) return null;
    return secondsToMicros(seconds);
}

pub fn positionMicros(time_pos: ?f64) i64 {
    const seconds = time_pos orelse return 0;
    if (!std.math.isFinite(seconds) or seconds <= 0) return 0;
    return secondsToMicros(seconds) orelse 0;
}

fn formatTrackId(buffer: []u8, entry: *const playlist.Entry, index: usize) ?[:0]const u8 {
    if (entry.id) |id| {
        if (id >= 0) return formatZ(buffer, "/org/aqueous/Onda/Track/{d}", .{id});
    }
    return formatZ(buffer, "/org/aqueous/Onda/Track/Index_{d}", .{index});
}

pub fn currentTrackId(buffer: []u8, st: *const state.State) ?[:0]const u8 {
    const index = st.playlist.activeIndex() orelse return null;
    return formatTrackId(buffer, &st.playlist.entries.items[index], index);
}

pub const Snapshot = struct {
    playback_status: PlaybackStatus = .stopped,
    loop_status: LoopStatus = .none,
    rate: f64 = 1.0,
    shuffle: bool = false,
    volume: f64 = 1.0,
    can_go_next: bool = false,
    can_go_previous: bool = false,
    can_play: bool = false,
    can_pause: bool = false,
    can_seek: bool = false,
    fullscreen: bool = false,
    track_id: ?[:0]u8 = null,
    title: ?[:0]u8 = null,
    artists: std.ArrayList([:0]u8) = .empty,
    album: ?[:0]u8 = null,
    length_us: ?i64 = null,

    pub fn deinit(self: *Snapshot, allocator: std.mem.Allocator) void {
        if (self.track_id) |value| allocator.free(value);
        if (self.title) |value| allocator.free(value);
        if (self.album) |value| allocator.free(value);
        for (self.artists.items) |artist| allocator.free(artist);
        self.artists.deinit(allocator);
        self.* = .{};
    }

    pub fn fromState(allocator: std.mem.Allocator, st: *const state.State) std.mem.Allocator.Error!Snapshot {
        var snapshot: Snapshot = .{};
        errdefer snapshot.deinit(allocator);

        const active_index = st.playlist.activeIndex();
        const entry: ?*const playlist.Entry = if (active_index) |index| &st.playlist.entries.items[index] else null;

        snapshot.playback_status = playbackStatus(st);
        snapshot.loop_status = loopStatus(st);
        snapshot.rate = rateFromState(st.speed);
        snapshot.shuffle = st.shuffle;
        snapshot.volume = volumeFromState(st.volume, st.mute);
        snapshot.can_go_next = canGoNext(st, snapshot.loop_status);
        snapshot.can_go_previous = canGoPrevious(st, snapshot.loop_status);
        snapshot.can_play = canPlay(st);
        snapshot.can_pause = canPause(st);
        snapshot.can_seek = canSeek(st);
        snapshot.fullscreen = st.fullscreen;
        snapshot.length_us = durationMicros(st.duration);

        if (entry) |current| {
            var id_buffer: [96]u8 = undefined;
            if (formatTrackId(&id_buffer, current, active_index.?)) |path| {
                snapshot.track_id = try allocator.dupeSentinel(u8, path, 0);
            }
        }
        snapshot.title = try titleFromState(allocator, st, entry);
        if (st.metadata.artist) |artist| {
            try appendArtists(allocator, &snapshot.artists, artist);
        }
        if (st.metadata.album) |album| {
            snapshot.album = try copyValidText(allocator, album, MAX_METADATA_TEXT_BYTES);
        }

        return snapshot;
    }
};

fn copyValidText(allocator: std.mem.Allocator, text: []const u8, max_bytes: usize) std.mem.Allocator.Error!?[:0]u8 {
    if (text.len == 0 or !validUtf8(text) or max_bytes == 0) return null;
    const end = utf8PrefixLen(text, max_bytes);
    if (end == 0) return null;
    return try allocator.dupeSentinel(u8, text[0..end], 0);
}

fn utf8PrefixLen(text: []const u8, max_bytes: usize) usize {
    if (text.len <= max_bytes) return text.len;
    var end = max_bytes;
    while (end > 0 and !validUtf8(text[0..end])) end -= 1;
    return end;
}

fn titleFromState(allocator: std.mem.Allocator, st: *const state.State, entry: ?*const playlist.Entry) std.mem.Allocator.Error!?[:0]u8 {
    if (st.metadata.title) |text| {
        if (try copyValidText(allocator, text, MAX_METADATA_TEXT_BYTES)) |title| return title;
    }
    if (entry) |current| {
        if (current.title) |text| {
            if (try copyValidText(allocator, text, MAX_METADATA_TEXT_BYTES)) |title| return title;
        }
    }
    if (st.media_title) |text| {
        if (try copyValidText(allocator, text, MAX_METADATA_TEXT_BYTES)) |title| return title;
    }
    if (entry) |current| {
        const label = current.displayLabel();
        if (try copyValidText(allocator, label, MAX_METADATA_TEXT_BYTES)) |title| return title;
    }
    if (st.filename) |text| {
        if (try copyValidText(allocator, text, MAX_METADATA_TEXT_BYTES)) |title| return title;
    }
    return null;
}

fn appendArtists(allocator: std.mem.Allocator, artists: *std.ArrayList([:0]u8), raw: []const u8) std.mem.Allocator.Error!void {
    var iterator = std.mem.splitScalar(u8, raw, ';');
    while (iterator.next()) |part| {
        if (artists.items.len >= MAX_ARTISTS) return;
        const trimmed = std.mem.trim(u8, part, " \t\r\n");
        const owned = try copyValidText(allocator, trimmed, MAX_METADATA_TEXT_BYTES) orelse continue;
        errdefer allocator.free(owned);
        try artists.append(allocator, owned);
    }
}

fn metadataEqual(a: *const Snapshot, b: *const Snapshot) bool {
    return optionalStringEql(a.track_id, b.track_id) and
        optionalStringEql(a.title, b.title) and
        optionalStringEql(a.album, b.album) and
        a.length_us == b.length_us and
        artistsEqual(a.artists.items, b.artists.items);
}

fn optionalStringEql(a: ?[]const u8, b: ?[]const u8) bool {
    if (a) |left| {
        const right = b orelse return false;
        return std.mem.eql(u8, left, right);
    }
    return b == null;
}

fn artistsEqual(a: []const [:0]u8, b: []const [:0]u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |left, right| {
        if (!std.mem.eql(u8, left, right)) return false;
    }
    return true;
}

const DictBuilder = struct {
    entries: [16]*glib.Variant = undefined,
    len: usize = 0,

    fn add(self: *DictBuilder, key: [:0]const u8, value: *glib.Variant) void {
        std.debug.assert(self.len < self.entries.len);
        const entry = glib.Variant.newDictEntry(
            glib.Variant.newString(key.ptr),
            glib.Variant.newVariant(value),
        );
        self.entries[self.len] = entry;
        self.len += 1;
    }

    fn finish(self: *DictBuilder) *glib.Variant {
        const entry_type = glib.VariantType.new("{sv}");
        defer glib.VariantType.free(entry_type);
        const children: ?[*]const *glib.Variant = if (self.len == 0) null else self.entries[0..self.len].ptr;
        return glib.Variant.newArray(entry_type, children, self.len);
    }
};

fn newStringArray(items: anytype) *glib.Variant {
    var valid_count: usize = 0;
    for (items) |item| {
        if (validUtf8(item) and item.len <= MAX_METADATA_TEXT_BYTES) valid_count += 1;
    }
    const child_type = glib.VariantType.new("s");
    defer glib.VariantType.free(child_type);
    if (valid_count == 0) return glib.Variant.newArray(child_type, null, 0);
    const children = std.heap.c_allocator.alloc(*glib.Variant, valid_count) catch {
        return glib.Variant.newArray(child_type, null, 0);
    };
    defer std.heap.c_allocator.free(children);
    var index: usize = 0;
    for (items) |item| {
        if (!validUtf8(item) or item.len > MAX_METADATA_TEXT_BYTES) continue;
        children[index] = glib.Variant.newString(item.ptr);
        index += 1;
    }
    return glib.Variant.newArray(child_type, children.ptr, valid_count);
}

fn newBool(value: bool) *glib.Variant {
    return glib.Variant.newBoolean(@as(c_int, @intFromBool(value)));
}

fn buildMetadata(snapshot: *const Snapshot) *glib.Variant {
    var dict = DictBuilder{};
    if (snapshot.track_id) |track_id| {
        if (validUtf8(track_id)) dict.add("mpris:trackid", glib.Variant.newObjectPath(track_id.ptr));
    }
    if (snapshot.length_us) |length| {
        if (length >= 0) dict.add("mpris:length", glib.Variant.newInt64(length));
    }
    if (snapshot.title) |title| {
        if (validUtf8(title) and title.len <= MAX_METADATA_TEXT_BYTES) dict.add("xesam:title", glib.Variant.newString(title.ptr));
    }
    if (snapshot.artists.items.len > 0) dict.add("xesam:artist", newStringArray(snapshot.artists.items));
    if (snapshot.album) |album| {
        if (validUtf8(album) and album.len <= MAX_METADATA_TEXT_BYTES) dict.add("xesam:album", glib.Variant.newString(album.ptr));
    }
    return dict.finish();
}

pub const Mpris = struct {
    allocator: std.mem.Allocator = std.heap.c_allocator,
    state: ?*const state.State = null,
    handlers: Handlers = .{},
    connection: ?*gio.DBusConnection = null,
    node_info: ?*gio.DBusNodeInfo = null,
    media_player_object_id: c_uint = 0,
    player_object_id: c_uint = 0,
    owner_id: c_uint = 0,
    snapshot: Snapshot = .{},
    has_snapshot: bool = false,
    initialized: bool = false,
    shutting_down: bool = false,

    pub fn init(
        self: *Mpris,
        allocator: std.mem.Allocator,
        state_ptr: *const state.State,
        handlers: Handlers,
    ) void {
        self.* = .{
            .allocator = allocator,
            .state = state_ptr,
            .handlers = handlers,
            .initialized = true,
        };

        const next = Snapshot.fromState(allocator, state_ptr) catch |err| {
            std.log.warn("MPRIS snapshot failed: {s}", .{@errorName(err)});
            return;
        };
        self.snapshot.deinit(allocator);
        self.snapshot = next;
        self.has_snapshot = true;

        var err: ?*glib.Error = null;
        self.node_info = gio.DBusNodeInfo.newForXml(introspection_xml.ptr, &err) orelse {
            logGError("MPRIS introspection XML failed", err);
            return;
        };
        if (err) |e| {
            e.free();
            err = null;
        }

        const connection = gio.busGetSync(.session, null, &err) orelse {
            logGError("MPRIS session bus unavailable", err);
            self.cleanupBus();
            return;
        };
        if (err) |e| {
            e.free();
            err = null;
        }
        self.connection = connection;

        var vtable = std.mem.zeroes(gio.DBusInterfaceVTable);
        vtable.f_method_call = onMethodCall;
        vtable.f_get_property = onGetProperty;
        vtable.f_set_property = onSetProperty;

        const info = self.node_info orelse {
            self.cleanupBus();
            return;
        };
        const media_info = info.lookupInterface(MEDIA_PLAYER_INTERFACE.ptr) orelse {
            std.log.warn("MPRIS introspection missing {s}", .{MEDIA_PLAYER_INTERFACE});
            self.cleanupBus();
            return;
        };
        const player_info = info.lookupInterface(PLAYER_INTERFACE.ptr) orelse {
            std.log.warn("MPRIS introspection missing {s}", .{PLAYER_INTERFACE});
            self.cleanupBus();
            return;
        };

        self.media_player_object_id = connection.registerObject(
            OBJECT_PATH.ptr,
            media_info,
            &vtable,
            @ptrCast(self),
            noDestroy,
            &err,
        );
        if (err != null or self.media_player_object_id == 0) {
            logGError("MPRIS media player object registration failed", err);
            self.cleanupBus();
            return;
        }

        self.player_object_id = connection.registerObject(
            OBJECT_PATH.ptr,
            player_info,
            &vtable,
            @ptrCast(self),
            noDestroy,
            &err,
        );
        if (err != null or self.player_object_id == 0) {
            logGError("MPRIS player object registration failed", err);
            self.cleanupBus();
            return;
        }

        self.owner_id = gio.busOwnNameOnConnection(
            connection,
            BUS_NAME.ptr,
            .{},
            onNameAcquired,
            onNameLost,
            @ptrCast(self),
            null,
        );
        if (self.owner_id == 0) {
            std.log.warn("MPRIS name ownership request failed", .{});
            self.cleanupBus();
        }
    }

    pub fn deinit(self: *Mpris) void {
        if (!self.initialized) return;
        self.shutting_down = true;
        self.cleanupBus();
        self.snapshot.deinit(self.allocator);
        self.snapshot = .{};
        self.has_snapshot = false;
        self.initialized = false;
    }

    fn cleanupBus(self: *Mpris) void {
        if (self.owner_id != 0) {
            gio.busUnownName(self.owner_id);
            self.owner_id = 0;
        }
        if (self.connection) |connection| {
            if (self.media_player_object_id != 0) {
                _ = connection.unregisterObject(self.media_player_object_id);
                self.media_player_object_id = 0;
            }
            if (self.player_object_id != 0) {
                _ = connection.unregisterObject(self.player_object_id);
                self.player_object_id = 0;
            }
            connection.unref();
            self.connection = null;
        }
        if (self.node_info) |info| {
            info.unref();
            self.node_info = null;
        }
    }

    pub fn sync(self: *Mpris) void {
        if (!self.initialized or self.shutting_down) return;
        if (self.connection == null) return;
        const current = self.state orelse return;
        const next = Snapshot.fromState(self.allocator, current) catch |err| {
            std.log.warn("MPRIS state projection failed: {s}", .{@errorName(err)});
            return;
        };
        if (!self.has_snapshot) {
            self.snapshot.deinit(self.allocator);
            self.snapshot = next;
            self.has_snapshot = true;
            return;
        }
        self.emitChanges(&self.snapshot, &next);
        self.snapshot.deinit(self.allocator);
        self.snapshot = next;
    }

    fn emitChanges(self: *Mpris, old: *const Snapshot, new: *const Snapshot) void {
        var player_changes = DictBuilder{};
        if (old.playback_status != new.playback_status) {
            player_changes.add("PlaybackStatus", glib.Variant.newString(playbackStatusText(new.playback_status).ptr));
        }
        if (old.loop_status != new.loop_status) {
            player_changes.add("LoopStatus", glib.Variant.newString(loopStatusText(new.loop_status).ptr));
        }
        if (old.rate != new.rate) {
            player_changes.add("Rate", glib.Variant.newDouble(new.rate));
        }
        if (old.shuffle != new.shuffle) {
            player_changes.add("Shuffle", newBool(new.shuffle));
        }
        if (!metadataEqual(old, new)) {
            player_changes.add("Metadata", buildMetadata(new));
        }
        if (old.volume != new.volume) {
            player_changes.add("Volume", glib.Variant.newDouble(new.volume));
        }
        if (old.can_go_next != new.can_go_next) {
            player_changes.add("CanGoNext", newBool(new.can_go_next));
        }
        if (old.can_go_previous != new.can_go_previous) {
            player_changes.add("CanGoPrevious", newBool(new.can_go_previous));
        }
        if (old.can_play != new.can_play) {
            player_changes.add("CanPlay", newBool(new.can_play));
        }
        if (old.can_pause != new.can_pause) {
            player_changes.add("CanPause", newBool(new.can_pause));
        }
        if (old.can_seek != new.can_seek) {
            player_changes.add("CanSeek", newBool(new.can_seek));
        }
        if (player_changes.len > 0) {
            self.emitPropertiesChanged(PLAYER_INTERFACE, player_changes.finish());
        }
        if (old.fullscreen != new.fullscreen) {
            var root_changes = DictBuilder{};
            root_changes.add("Fullscreen", newBool(new.fullscreen));
            self.emitPropertiesChanged(MEDIA_PLAYER_INTERFACE, root_changes.finish());
        }
    }

    fn emitPropertiesChanged(self: *Mpris, interface_name: [:0]const u8, changed: *glib.Variant) void {
        const connection = self.connection orelse {
            glib.Variant.unref(changed);
            return;
        };
        const invalidated = newStringArray(&[_][:0]const u8{});
        var children = [_]*glib.Variant{
            glib.Variant.newString(interface_name.ptr),
            changed,
            invalidated,
        };
        const parameters = glib.Variant.newTuple(&children, children.len);
        var err: ?*glib.Error = null;
        const ok = gio.DBusConnection.emitSignal(
            connection,
            null,
            OBJECT_PATH.ptr,
            "org.freedesktop.DBus.Properties",
            "PropertiesChanged",
            parameters,
            &err,
        );
        if (ok == 0) logGError("MPRIS PropertiesChanged failed", err);
    }

    pub fn emitSeeked(self: *Mpris, position_us: i64) void {
        if (!self.initialized or self.shutting_down) return;
        const connection = self.connection orelse return;
        var children = [_]*glib.Variant{glib.Variant.newInt64(position_us)};
        const parameters = glib.Variant.newTuple(&children, children.len);
        var err: ?*glib.Error = null;
        const ok = gio.DBusConnection.emitSignal(
            connection,
            null,
            OBJECT_PATH.ptr,
            PLAYER_INTERFACE.ptr,
            "Seeked",
            parameters,
            &err,
        );
        if (ok == 0) logGError("MPRIS Seeked failed", err);
    }

    fn dispatch(self: *Mpris, action: Action) void {
        if (self.shutting_down) return;
        self.handlers.action(self.handlers.context, action);
    }

    fn getPropertyValue(self: *Mpris, interface_name: []const u8, property_name: []const u8, dbus_error: **glib.Error) ?*glib.Variant {
        if (std.mem.eql(u8, interface_name, MEDIA_PLAYER_INTERFACE)) {
            if (std.mem.eql(u8, property_name, "CanQuit")) return newBool(true);
            if (std.mem.eql(u8, property_name, "CanRaise")) return newBool(true);
            if (std.mem.eql(u8, property_name, "Fullscreen")) return newBool(self.snapshot.fullscreen);
            if (std.mem.eql(u8, property_name, "CanSetFullscreen")) return newBool(true);
            if (std.mem.eql(u8, property_name, "HasTrackList")) return newBool(false);
            if (std.mem.eql(u8, property_name, "Identity")) return glib.Variant.newString(IDENTITY.ptr);
            if (std.mem.eql(u8, property_name, "DesktopEntry")) return glib.Variant.newString(DESKTOP_ENTRY.ptr);
            if (std.mem.eql(u8, property_name, "SupportedUriSchemes")) return newStringArray(&uri_schemes);
            if (std.mem.eql(u8, property_name, "SupportedMimeTypes")) return newStringArray(&[_][:0]const u8{});
        } else if (std.mem.eql(u8, interface_name, PLAYER_INTERFACE)) {
            if (std.mem.eql(u8, property_name, "PlaybackStatus")) {
                return glib.Variant.newString(playbackStatusText(self.snapshot.playback_status).ptr);
            }
            if (std.mem.eql(u8, property_name, "LoopStatus")) {
                return glib.Variant.newString(loopStatusText(self.snapshot.loop_status).ptr);
            }
            if (std.mem.eql(u8, property_name, "Rate")) return glib.Variant.newDouble(self.snapshot.rate);
            if (std.mem.eql(u8, property_name, "Shuffle")) return newBool(self.snapshot.shuffle);
            if (std.mem.eql(u8, property_name, "Metadata")) return buildMetadata(&self.snapshot);
            if (std.mem.eql(u8, property_name, "Volume")) return glib.Variant.newDouble(self.snapshot.volume);
            if (std.mem.eql(u8, property_name, "Position")) {
                const position = if (self.state) |current| positionMicros(current.time_pos) else 0;
                return glib.Variant.newInt64(position);
            }
            if (std.mem.eql(u8, property_name, "MinimumRate")) return glib.Variant.newDouble(MIN_RATE);
            if (std.mem.eql(u8, property_name, "MaximumRate")) return glib.Variant.newDouble(MAX_RATE);
            if (std.mem.eql(u8, property_name, "CanGoNext")) return newBool(self.snapshot.can_go_next);
            if (std.mem.eql(u8, property_name, "CanGoPrevious")) return newBool(self.snapshot.can_go_previous);
            if (std.mem.eql(u8, property_name, "CanPlay")) return newBool(self.snapshot.can_play);
            if (std.mem.eql(u8, property_name, "CanPause")) return newBool(self.snapshot.can_pause);
            if (std.mem.eql(u8, property_name, "CanSeek")) return newBool(self.snapshot.can_seek);
            if (std.mem.eql(u8, property_name, "CanControl")) return newBool(true);
        } else {
            setDbusError(dbus_error, "org.freedesktop.DBus.Error.UnknownInterface", "Unknown interface");
            return null;
        }
        setDbusError(dbus_error, "org.freedesktop.DBus.Error.UnknownProperty", "Unknown property");
        return null;
    }

    fn setPropertyValue(
        self: *Mpris,
        interface_name: []const u8,
        property_name: []const u8,
        value: *glib.Variant,
        dbus_error: **glib.Error,
    ) bool {
        const actual = unwrapVariant(value) orelse {
            setDbusError(dbus_error, "org.freedesktop.DBus.Error.InvalidArgs", "Invalid property value");
            return false;
        };
        defer glib.Variant.unref(actual);

        if (std.mem.eql(u8, interface_name, MEDIA_PLAYER_INTERFACE)) {
            if (std.mem.eql(u8, property_name, "Fullscreen")) {
                if (!variantIsType(actual, "b")) {
                    setDbusError(dbus_error, "org.freedesktop.DBus.Error.InvalidArgs", "Expected boolean");
                    return false;
                }
                const target = actual.getBoolean() != 0;
                self.dispatch(.{ .set_fullscreen = target });
                return true;
            }
            if (isRootReadOnlyProperty(property_name)) {
                setDbusError(dbus_error, "org.freedesktop.DBus.Error.PropertyReadOnly", "Property is read-only");
            } else {
                setDbusError(dbus_error, "org.freedesktop.DBus.Error.UnknownProperty", "Unknown property");
            }
            return false;
        }

        if (!std.mem.eql(u8, interface_name, PLAYER_INTERFACE)) {
            setDbusError(dbus_error, "org.freedesktop.DBus.Error.UnknownInterface", "Unknown interface");
            return false;
        }

        if (std.mem.eql(u8, property_name, "LoopStatus")) {
            if (!variantIsType(actual, "s")) {
                setDbusError(dbus_error, "org.freedesktop.DBus.Error.InvalidArgs", "Expected string");
                return false;
            }
            const text = std.mem.span(actual.getString(null));
            const target = loopStatusFromText(text) orelse {
                setDbusError(dbus_error, "org.freedesktop.DBus.Error.InvalidArgs", "Invalid loop status");
                return false;
            };
            if (self.snapshot.loop_status != target) self.dispatch(.{ .set_loop_status = target });
            return true;
        }
        if (std.mem.eql(u8, property_name, "Rate")) {
            if (!variantIsType(actual, "d")) {
                setDbusError(dbus_error, "org.freedesktop.DBus.Error.InvalidArgs", "Expected double");
                return false;
            }
            const requested = actual.getDouble();
            if (requested == 0.0) {
                if (self.snapshot.can_pause and self.snapshot.playback_status == .playing) self.dispatch(.pause);
                return true;
            }
            const rate = clampRate(requested) orelse {
                setDbusError(dbus_error, "org.freedesktop.DBus.Error.InvalidArgs", "Invalid playback rate");
                return false;
            };
            if (self.snapshot.rate != rate) self.dispatch(.{ .set_rate = rate });
            return true;
        }
        if (std.mem.eql(u8, property_name, "Shuffle")) {
            if (!variantIsType(actual, "b")) {
                setDbusError(dbus_error, "org.freedesktop.DBus.Error.InvalidArgs", "Expected boolean");
                return false;
            }
            const target = actual.getBoolean() != 0;
            if (self.snapshot.shuffle != target) self.dispatch(.{ .set_shuffle = target });
            return true;
        }
        if (std.mem.eql(u8, property_name, "Volume")) {
            if (!variantIsType(actual, "d")) {
                setDbusError(dbus_error, "org.freedesktop.DBus.Error.InvalidArgs", "Expected double");
                return false;
            }
            const volume = clampVolume(actual.getDouble()) orelse {
                setDbusError(dbus_error, "org.freedesktop.DBus.Error.InvalidArgs", "Invalid volume");
                return false;
            };
            if (self.snapshot.volume != volume) self.dispatch(.{ .set_volume = volume });
            return true;
        }

        if (isPlayerReadOnlyProperty(property_name)) {
            setDbusError(dbus_error, "org.freedesktop.DBus.Error.PropertyReadOnly", "Property is read-only");
        } else {
            setDbusError(dbus_error, "org.freedesktop.DBus.Error.UnknownProperty", "Unknown property");
        }
        return false;
    }

    fn methodCall(self: *Mpris, interface_name: []const u8, method_name: []const u8, parameters: *glib.Variant, invocation: *gio.DBusMethodInvocation) void {
        if (std.mem.eql(u8, interface_name, MEDIA_PLAYER_INTERFACE)) {
            if (std.mem.eql(u8, method_name, "Raise")) {
                gio.DBusMethodInvocation.returnValue(invocation, null);
                self.dispatch(.raise);
                return;
            }
            if (std.mem.eql(u8, method_name, "Quit")) {
                gio.DBusMethodInvocation.returnValue(invocation, null);
                self.dispatch(.quit);
                return;
            }
            returnUnknownMethod(invocation);
            return;
        }

        if (!std.mem.eql(u8, interface_name, PLAYER_INTERFACE)) {
            returnUnknownMethod(invocation);
            return;
        }

        if (std.mem.eql(u8, method_name, "Next")) {
            gio.DBusMethodInvocation.returnValue(invocation, null);
            if (self.snapshot.can_go_next) self.dispatch(.next);
            return;
        }
        if (std.mem.eql(u8, method_name, "Previous")) {
            gio.DBusMethodInvocation.returnValue(invocation, null);
            if (self.snapshot.can_go_previous) self.dispatch(.previous);
            return;
        }
        if (std.mem.eql(u8, method_name, "Pause")) {
            gio.DBusMethodInvocation.returnValue(invocation, null);
            if (self.snapshot.can_pause and self.snapshot.playback_status == .playing) self.dispatch(.pause);
            return;
        }
        if (std.mem.eql(u8, method_name, "PlayPause")) {
            gio.DBusMethodInvocation.returnValue(invocation, null);
            if (self.snapshot.playback_status == .stopped) {
                if (self.snapshot.can_play) self.dispatch(.play);
            } else if (self.snapshot.can_pause) {
                self.dispatch(.play_pause);
            }
            return;
        }
        if (std.mem.eql(u8, method_name, "Stop")) {
            gio.DBusMethodInvocation.returnValue(invocation, null);
            if (self.snapshot.playback_status != .stopped) self.dispatch(.stop);
            return;
        }
        if (std.mem.eql(u8, method_name, "Play")) {
            gio.DBusMethodInvocation.returnValue(invocation, null);
            if (self.snapshot.can_play and self.snapshot.playback_status != .playing) self.dispatch(.play);
            return;
        }
        if (std.mem.eql(u8, method_name, "Seek")) {
            const offset = methodInt64Arg(parameters, 0, "x") orelse {
                returnInvalidArgs(invocation);
                return;
            };
            gio.DBusMethodInvocation.returnValue(invocation, null);
            if (self.snapshot.can_seek and offset != 0) self.dispatch(.{ .seek_relative = offset });
            return;
        }
        if (std.mem.eql(u8, method_name, "SetPosition")) {
            const track_id = methodStringArgCopy(self.allocator, parameters, 0, "o") orelse {
                returnInvalidArgs(invocation);
                return;
            };
            defer self.allocator.free(track_id);
            const position = methodInt64Arg(parameters, 1, "x") orelse {
                returnInvalidArgs(invocation);
                return;
            };
            gio.DBusMethodInvocation.returnValue(invocation, null);
            if (!self.snapshot.can_seek or position < 0) return;
            const current_track = self.snapshot.track_id orelse return;
            if (!std.mem.eql(u8, track_id, current_track)) return;
            if (self.snapshot.length_us) |length| {
                if (position > length) return;
            }
            self.dispatch(.{ .set_position = .{ .track_id = track_id, .position_us = position } });
            return;
        }
        if (std.mem.eql(u8, method_name, "OpenUri")) {
            const uri = methodStringArgCopy(self.allocator, parameters, 0, "s") orelse {
                returnInvalidArgs(invocation);
                return;
            };
            defer self.allocator.free(uri);
            if (uri.len == 0) {
                returnInvalidArgs(invocation);
                return;
            }
            if (!uriSupported(uri)) {
                gio.DBusMethodInvocation.returnDbusError(
                    invocation,
                    "org.freedesktop.DBus.Error.NotSupported",
                    "Unsupported URI scheme",
                );
                return;
            }
            self.dispatch(.{ .open_uri = uri });
            gio.DBusMethodInvocation.returnValue(invocation, null);
            return;
        }
        returnUnknownMethod(invocation);
    }
};

fn onMethodCall(
    _: *gio.DBusConnection,
    _: ?[*:0]const u8,
    _: [*:0]const u8,
    interface_name: ?[*:0]const u8,
    method_name: [*:0]const u8,
    parameters: *glib.Variant,
    invocation: *gio.DBusMethodInvocation,
    user_data: ?*anyopaque,
) callconv(.c) void {
    const self: *Mpris = @ptrCast(@alignCast(user_data orelse {
        returnUnknownMethod(invocation);
        return;
    }));
    if (!self.initialized or self.shutting_down) {
        gio.DBusMethodInvocation.returnDbusError(invocation, "org.freedesktop.DBus.Error.Failed", "MPRIS unavailable");
        return;
    }
    const interface_text = if (interface_name) |name| std.mem.span(name) else "";
    self.methodCall(interface_text, std.mem.span(method_name), parameters, invocation);
}

fn onGetProperty(
    _: *gio.DBusConnection,
    _: ?[*:0]const u8,
    _: [*:0]const u8,
    interface_name: [*:0]const u8,
    property_name: [*:0]const u8,
    dbus_error: **glib.Error,
    user_data: ?*anyopaque,
) callconv(.c) ?*glib.Variant {
    const self: *Mpris = @ptrCast(@alignCast(user_data orelse {
        setDbusError(dbus_error, "org.freedesktop.DBus.Error.Failed", "MPRIS unavailable");
        return null;
    }));
    if (!self.initialized or self.shutting_down) {
        setDbusError(dbus_error, "org.freedesktop.DBus.Error.Failed", "MPRIS unavailable");
        return null;
    }
    return self.getPropertyValue(std.mem.span(interface_name), std.mem.span(property_name), dbus_error);
}

fn onSetProperty(
    _: *gio.DBusConnection,
    _: ?[*:0]const u8,
    _: [*:0]const u8,
    interface_name: [*:0]const u8,
    property_name: [*:0]const u8,
    value: *glib.Variant,
    dbus_error: **glib.Error,
    user_data: ?*anyopaque,
) callconv(.c) c_int {
    const self: *Mpris = @ptrCast(@alignCast(user_data orelse {
        setDbusError(dbus_error, "org.freedesktop.DBus.Error.Failed", "MPRIS unavailable");
        return 0;
    }));
    if (!self.initialized or self.shutting_down) {
        setDbusError(dbus_error, "org.freedesktop.DBus.Error.Failed", "MPRIS unavailable");
        return 0;
    }
    return @intFromBool(self.setPropertyValue(std.mem.span(interface_name), std.mem.span(property_name), value, dbus_error));
}

fn onNameAcquired(_: *gio.DBusConnection, name: [*:0]const u8, user_data: ?*anyopaque) callconv(.c) void {
    const self: *Mpris = @ptrCast(@alignCast(user_data orelse return));
    if (self.shutting_down) return;
    std.log.debug("MPRIS name acquired: {s}", .{std.mem.span(name)});
}

fn onNameLost(_: *gio.DBusConnection, name: [*:0]const u8, user_data: ?*anyopaque) callconv(.c) void {
    const self: *Mpris = @ptrCast(@alignCast(user_data orelse return));
    if (self.shutting_down) return;
    std.log.warn("MPRIS name lost: {s}", .{std.mem.span(name)});
}

fn noDestroy(_: ?*anyopaque) callconv(.c) void {}

fn returnUnknownMethod(invocation: *gio.DBusMethodInvocation) void {
    gio.DBusMethodInvocation.returnDbusError(invocation, "org.freedesktop.DBus.Error.UnknownMethod", "Unknown method");
}

fn returnInvalidArgs(invocation: *gio.DBusMethodInvocation) void {
    gio.DBusMethodInvocation.returnDbusError(invocation, "org.freedesktop.DBus.Error.InvalidArgs", "Invalid arguments");
}

fn setDbusError(dbus_error: **glib.Error, name: [*:0]const u8, message: [*:0]const u8) void {
    dbus_error.* = gio.DBusError.newForDbusError(name, message);
}

fn variantIsType(value: *glib.Variant, signature: []const u8) bool {
    return std.mem.eql(u8, std.mem.span(value.getTypeString()), signature);
}

fn unwrapVariant(value: *glib.Variant) ?*glib.Variant {
    if (variantIsType(value, "v")) return glib.Variant.getVariant(value);
    return glib.Variant.ref(value);
}

fn methodStringArgCopy(
    allocator: std.mem.Allocator,
    parameters: *glib.Variant,
    index: usize,
    signature: []const u8,
) ?[:0]u8 {
    if (parameters.nChildren() <= index) return null;
    const child = parameters.getChildValue(index);
    defer glib.Variant.unref(child);
    if (!variantIsType(child, signature)) return null;
    return allocator.dupeSentinel(u8, std.mem.span(child.getString(null)), 0) catch null;
}

fn isRootReadOnlyProperty(name: []const u8) bool {
    const properties = [_][]const u8{
        "CanQuit",
        "CanSetFullscreen",
        "CanRaise",
        "HasTrackList",
        "Identity",
        "DesktopEntry",
        "SupportedUriSchemes",
        "SupportedMimeTypes",
    };
    for (properties) |candidate| {
        if (std.mem.eql(u8, candidate, name)) return true;
    }
    return false;
}

fn isPlayerReadOnlyProperty(name: []const u8) bool {
    const properties = [_][]const u8{
        "PlaybackStatus",
        "Metadata",
        "Position",
        "MinimumRate",
        "MaximumRate",
        "CanGoNext",
        "CanGoPrevious",
        "CanPlay",
        "CanPause",
        "CanSeek",
        "CanControl",
    };
    for (properties) |candidate| {
        if (std.mem.eql(u8, candidate, name)) return true;
    }
    return false;
}

fn methodInt64Arg(parameters: *glib.Variant, index: usize, signature: []const u8) ?i64 {
    if (parameters.nChildren() <= index) return null;
    const child = parameters.getChildValue(index);
    defer glib.Variant.unref(child);
    if (!variantIsType(child, signature)) return null;
    return child.getInt64();
}

fn logGError(prefix: []const u8, err: ?*glib.Error) void {
    if (err) |e| {
        const message = if (e.f_message) |raw| std.mem.span(raw) else "unknown error";
        std.log.warn("{s}: {s}", .{ prefix, message });
        e.free();
    } else {
        std.log.warn("{s}", .{prefix});
    }
}

fn formatZ(buffer: []u8, comptime fmt: []const u8, args: anytype) ?[:0]const u8 {
    if (buffer.len == 0) return null;
    const writable = buffer[0 .. buffer.len - 1];
    const written = std.fmt.bufPrint(writable, fmt, args) catch return null;
    writable[written.len] = 0;
    return writable[0..written.len :0];
}

test "mpris only projects properties that affect its snapshot" {
    try std.testing.expect(propertyAffectsSnapshot("volume"));
    try std.testing.expect(propertyAffectsSnapshot("metadata"));
    try std.testing.expect(propertyAffectsSnapshot("mute"));
    try std.testing.expect(propertyAffectsSnapshot("playlist-pos"));
    try std.testing.expect(propertyAffectsSnapshot("loop-file"));
    try std.testing.expect(!propertyAffectsSnapshot("time-pos"));
    try std.testing.expect(!propertyAffectsSnapshot("filename-does-not-exist"));
}

test "mpris maps mpv state into playback and loop enums" {
    const allocator = std.testing.allocator;
    var st: state.State = .{};
    defer st.deinit(allocator);

    st.idle_active = true;
    try std.testing.expectEqual(PlaybackStatus.stopped, playbackStatus(&st));
    try std.testing.expect(!canPlay(&st) and !canPause(&st) and !canSeek(&st));

    st.idle_active = false;
    st.pause = false;
    try std.testing.expectEqual(PlaybackStatus.playing, playbackStatus(&st));
    st.pause = true;
    try std.testing.expectEqual(PlaybackStatus.paused, playbackStatus(&st));
    try std.testing.expect(canPlay(&st));
    try std.testing.expect(canPause(&st));
    try std.testing.expect(!canSeek(&st));
    st.seekable = true;
    try std.testing.expect(canSeek(&st));

    try std.testing.expectEqual(LoopStatus.none, loopStatus(&st));
    st.loop_file = try allocator.dupeSentinel(u8, "inf", 0);
    try std.testing.expectEqual(LoopStatus.track, loopStatus(&st));
    try std.testing.expect(loopValueInfinite("inf"));
    try std.testing.expect(loopValueInfinite("always"));
    try std.testing.expect(!loopValueInfinite("3"));
    try std.testing.expect(!loopValueInfinite("no"));
    try std.testing.expect(!loopValueInfinite("0"));
    allocator.free(st.loop_file.?);
    st.loop_file = null;
    st.loop_playlist = try allocator.dupeSentinel(u8, "inf", 0);
    try std.testing.expectEqual(LoopStatus.playlist, loopStatus(&st));
}

test "mpris maps loop force values to endless loop status" {
    const allocator = std.testing.allocator;
    var st: state.State = .{};
    defer st.deinit(allocator);
    try std.testing.expect(loopValueInfinite("force"));
    st.loop_playlist = try allocator.dupeSentinel(u8, "force", 0);
    try std.testing.expectEqual(LoopStatus.playlist, loopStatus(&st));
}

test "mpris converts rates, volumes and microsecond times" {
    try std.testing.expectEqual(@as(f64, 1.0), rateFromState(null));
    try std.testing.expectEqual(@as(f64, 1.5), rateFromState(1.5));
    try std.testing.expectEqual(@as(f64, MIN_RATE), rateFromState(0.001));
    try std.testing.expectEqual(@as(f64, MAX_RATE), rateFromState(200));
    try std.testing.expectEqual(@as(f64, 1.0), rateFromState(0));
    try std.testing.expectEqual(@as(?f64, MIN_RATE), clampRate(0.0001));
    try std.testing.expect(clampRate(0) == null);
    try std.testing.expect(clampRate(std.math.nan(f64)) == null);

    try std.testing.expectEqual(@as(f64, 1.0), volumeFromState(100, false));
    try std.testing.expectEqual(@as(f64, 0.5), volumeFromState(50, false));
    try std.testing.expectEqual(@as(f64, 0.0), volumeFromState(-5, false));
    try std.testing.expectEqual(@as(f64, 0.0), volumeFromState(100, true));
    try std.testing.expectEqual(@as(?f64, 0.0), clampVolume(-1));
    try std.testing.expect(clampVolume(std.math.inf(f64)) == null);

    try std.testing.expectEqual(@as(?i64, 12_500_000), durationMicros(12.5));
    try std.testing.expect(durationMicros(0) == null);
    try std.testing.expect(durationMicros(null) == null);
    try std.testing.expectEqual(@as(i64, 0), positionMicros(null));
    try std.testing.expectEqual(@as(i64, 0), positionMicros(-1));
    try std.testing.expectEqual(@as(i64, 2_500_000), positionMicros(2.5));
}

test "mpris validates supported URI schemes and player errors" {
    try std.testing.expect(uriSupported("file:///tmp/song.mp3"));
    try std.testing.expect(uriSupported("https://example.com/video.mp4"));
    try std.testing.expect(uriSupported("HTTP://example.com/stream"));
    try std.testing.expect(!uriSupported("ftp://example.com/song.mp3"));
    try std.testing.expect(!uriSupported("not-a-uri"));
    try std.testing.expect(!uriSupported(":empty-scheme"));
    try std.testing.expect(isPlayerReadOnlyProperty("Position"));
    try std.testing.expect(!isPlayerReadOnlyProperty("Volume"));
    try std.testing.expect(isRootReadOnlyProperty("Identity"));
    try std.testing.expect(!isRootReadOnlyProperty("Fullscreen"));
}

test "mpris allows replaying a retained playlist while idle" {
    const allocator = std.testing.allocator;
    var st: state.State = .{};
    defer st.deinit(allocator);
    st.idle_active = true;
    try std.testing.expect(!canPlay(&st));
    try st.playlist.entries.append(allocator, .{
        .filename = try allocator.dupeSentinel(u8, "/music/song.flac", 0),
        .id = 3,
    });
    try std.testing.expect(canPlay(&st));
    try std.testing.expect(!canPause(&st));
}

test "mpris snapshot skips non-UTF-8 metadata strings" {
    const allocator = std.testing.allocator;
    var st: state.State = .{};
    defer st.deinit(allocator);
    try st.playlist.entries.append(allocator, .{
        .filename = try allocator.dupeSentinel(u8, "/music/song.flac", 0),
        .id = 4,
    });
    st.playlist.pos = 0;
    st.metadata.title = try allocator.dupeSentinel(u8, "\xff\xfe", 0);
    st.metadata.artist = try allocator.dupeSentinel(u8, "bad\xff;good", 0);
    st.metadata.album = try allocator.dupeSentinel(u8, "\xff", 0);

    var snapshot = try Snapshot.fromState(allocator, &st);
    defer snapshot.deinit(allocator);
    try std.testing.expectEqualStrings("song.flac", snapshot.title.?);
    try std.testing.expectEqual(@as(usize, 1), snapshot.artists.items.len);
    try std.testing.expectEqualStrings("good", snapshot.artists.items[0]);
    try std.testing.expect(snapshot.album == null);
    const metadata = buildMetadata(&snapshot);
    defer glib.Variant.unref(metadata);
}

test "mpris metadata caps preserve UTF-8 boundaries" {
    const allocator = std.testing.allocator;
    const capped = (try copyValidText(allocator, "aé", 2)).?;
    defer allocator.free(capped);
    try std.testing.expectEqualStrings("a", capped);

    var st: state.State = .{};
    defer st.deinit(allocator);
    const long = try allocator.alloc(u8, MAX_METADATA_TEXT_BYTES + 10);
    defer allocator.free(long);
    @memset(long, 'x');
    st.metadata.title = try allocator.dupeSentinel(u8, long, 0);
    st.metadata.album = try allocator.dupeSentinel(u8, long, 0);

    var snapshot = try Snapshot.fromState(allocator, &st);
    defer snapshot.deinit(allocator);
    try std.testing.expectEqual(MAX_METADATA_TEXT_BYTES, snapshot.title.?.len);
    try std.testing.expectEqual(MAX_METADATA_TEXT_BYTES, snapshot.album.?.len);
}

test "mpris current track id follows the active playlist entry" {
    const allocator = std.testing.allocator;
    var st: state.State = .{};
    defer st.deinit(allocator);
    try st.playlist.entries.append(allocator, .{
        .filename = try allocator.dupeSentinel(u8, "/music/first.flac", 0),
        .id = 7,
    });
    try st.playlist.entries.append(allocator, .{
        .filename = try allocator.dupeSentinel(u8, "/music/second.flac", 0),
    });

    var buffer: [96]u8 = undefined;
    st.playlist.pos = 0;
    try std.testing.expectEqualStrings("/org/aqueous/Onda/Track/7", currentTrackId(&buffer, &st).?);
    st.playlist.pos = 1;
    try std.testing.expectEqualStrings("/org/aqueous/Onda/Track/Index_1", currentTrackId(&buffer, &st).?);
    st.playlist.pos = null;
    try std.testing.expect(currentTrackId(&buffer, &st) == null);
}

test "mpris snapshot projects track metadata and playlist navigation" {
    const allocator = std.testing.allocator;
    var st: state.State = .{};
    defer st.deinit(allocator);

    try st.playlist.entries.append(allocator, .{
        .filename = try allocator.dupeSentinel(u8, "/music/first.flac", 0),
        .title = try allocator.dupeSentinel(u8, "Fallback Title", 0),
        .id = 42,
    });
    try st.playlist.entries.append(allocator, .{
        .filename = try allocator.dupeSentinel(u8, "/music/second.flac", 0),
        .title = null,
        .id = 43,
    });

    st.playlist.pos = 0;
    st.idle_active = false;
    st.pause = true;
    st.seekable = true;
    st.duration = 65.5;
    st.metadata.title = try allocator.dupeSentinel(u8, "Song Title", 0);
    st.metadata.artist = try allocator.dupeSentinel(u8, "Artist One; Artist Two", 0);
    st.metadata.album = try allocator.dupeSentinel(u8, "Album", 0);
    st.loop_playlist = try allocator.dupeSentinel(u8, "inf", 0);

    var snapshot = try Snapshot.fromState(allocator, &st);
    defer snapshot.deinit(allocator);
    try std.testing.expectEqual(PlaybackStatus.paused, snapshot.playback_status);
    try std.testing.expectEqual(LoopStatus.playlist, snapshot.loop_status);
    try std.testing.expectEqualStrings("/org/aqueous/Onda/Track/42", snapshot.track_id.?);
    try std.testing.expect(glib.Variant.isObjectPath(snapshot.track_id.?.ptr) != 0);
    try std.testing.expectEqualStrings("Song Title", snapshot.title.?);
    try std.testing.expectEqual(@as(usize, 2), snapshot.artists.items.len);
    try std.testing.expectEqualStrings("Artist One", snapshot.artists.items[0]);
    try std.testing.expectEqualStrings("Artist Two", snapshot.artists.items[1]);
    try std.testing.expectEqualStrings("Album", snapshot.album.?);
    try std.testing.expectEqual(@as(?i64, 65_500_000), snapshot.length_us);
    try std.testing.expect(snapshot.can_go_next);
    try std.testing.expect(snapshot.can_go_previous);

    allocator.free(st.loop_playlist.?);
    st.loop_playlist = null;
    st.playlist.pos = 1;
    var second_snapshot = try Snapshot.fromState(allocator, &st);
    defer second_snapshot.deinit(allocator);
    try std.testing.expect(!second_snapshot.can_go_next);
    try std.testing.expect(second_snapshot.can_go_previous);
    try std.testing.expectEqualStrings("/org/aqueous/Onda/Track/43", second_snapshot.track_id.?);

    st.playlist.pos = -1;
    var stopped = try Snapshot.fromState(allocator, &st);
    defer stopped.deinit(allocator);
    try std.testing.expect(stopped.track_id == null);
}
