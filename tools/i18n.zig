// SPDX-License-Identifier: GPL-3.0-only

//! Translation catalog tooling for onda.
//!
//! Subcommands:
//!   extract  regenerate po/onda.pot from the i18n.tr/i18n.format calls in src/
//!   check    verify po/onda.pot is current and every po/*.po compiles cleanly
//!   compile  compile one PO file into a GNU MO catalog
//!
//! The application uses libpearl-i18n at runtime; this tool only handles the
//! developer and translator side: extracting the template, validating
//! placeholder compatibility, and writing the MO files the build installs.

const std = @import("std");
const builtin = @import("builtin");
const pearl_i18n = @import("pearl_i18n");

const domain = "onda";
const pot_path = "po/" ++ domain ++ ".pot";
const po_dir = "po";
const src_dir = "src";
const max_file_bytes = 16 * 1024 * 1024;
const max_messages = 65536;

const PoEntry = struct {
    msgid: []const u8,
    msgid_plural: ?[]const u8 = null,
    msgstr: []const []const u8 = &.{},
    fuzzy: bool = false,
    line: usize = 0,
};

const PoFile = struct {
    entries: []PoEntry,
    header_index: usize,
};

const KeyOccurrence = struct {
    key: []const u8,
    file: []const u8,
};

const PotEntry = struct {
    key: []const u8,
    files: []const []const u8,
};

const MoRecord = struct {
    original: []const u8,
    translation: []const u8,
};

const MsgstrBuilder = struct {
    index: usize,
    bytes: std.ArrayList(u8) = .empty,
};

const PartialEntry = struct {
    msgid: std.ArrayList(u8) = .empty,
    msgid_plural: std.ArrayList(u8) = .empty,
    msgstrs: std.ArrayList(MsgstrBuilder) = .empty,
    has_msgid: bool = false,
    has_plural: bool = false,
    has_msgstr: bool = false,
    fuzzy: bool = false,
    line: usize = 0,

    fn reset(self: *PartialEntry) void {
        self.* = .{};
    }
};

const Field = enum { none, msgid, msgid_plural, msgstr };

pub fn main(init: std.process.Init) u8 {
    const allocator = init.arena.allocator();
    const argv = init.minimal.args.toSlice(allocator) catch return 1;
    if (argv.len < 2) {
        usage();
        return 2;
    }
    if (std.mem.eql(u8, argv[1], "extract")) {
        extractCommand(allocator, init.io) catch |err| return fail(err);
        return 0;
    }
    if (std.mem.eql(u8, argv[1], "check")) {
        checkCommand(allocator, init.io) catch |err| return fail(err);
        return 0;
    }
    if (std.mem.eql(u8, argv[1], "compile")) {
        if (argv.len != 4) {
            std.debug.print("usage: onda-i18n compile INPUT.po OUTPUT.mo\n", .{});
            return 2;
        }
        compileCommand(allocator, init.io, argv[2], argv[3]) catch |err| return fail(err);
        return 0;
    }
    if (std.mem.eql(u8, argv[1], "help") or std.mem.eql(u8, argv[1], "--help") or std.mem.eql(u8, argv[1], "-h")) {
        usage();
        return 0;
    }
    std.debug.print("unknown command: {s}\n", .{argv[1]});
    usage();
    return 2;
}

fn usage() void {
    std.debug.print(
        \\usage: onda-i18n COMMAND
        \\  extract                      regenerate po/onda.pot from src/
        \\  check                        check po/onda.pot and po/*.po
        \\  compile INPUT.po OUTPUT.mo   compile a PO catalog to MO
        \\
    , .{});
}

fn fail(err: anyerror) u8 {
    std.debug.print("onda-i18n: {s}\n", .{@errorName(err)});
    return 1;
}

fn readFile(allocator: std.mem.Allocator, io: std.Io, path: []const u8) !?[]u8 {
    return std.Io.Dir.cwd().readFileAlloc(io, path, allocator, .limited(max_file_bytes)) catch |err| switch (err) {
        error.FileNotFound => null,
        else => return err,
    };
}

fn extractCommand(allocator: std.mem.Allocator, io: std.Io) !void {
    const existing = try readFile(allocator, io, pot_path);
    const entries = try collectPotEntries(allocator, io);
    const header = if (existing) |bytes|
        extractHeaderBlock(bytes) orelse return error.MissingPotHeader
    else
        try makeHeader(allocator, io);
    const rendered = try renderPot(allocator, header, entries);
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = pot_path, .data = rendered });
    std.debug.print("po/onda.pot: {d} messages\n", .{entries.len});
}

fn checkCommand(allocator: std.mem.Allocator, io: std.Io) !void {
    const pot_bytes = (try readFile(allocator, io, pot_path)) orelse return error.MissingPot;
    const header = extractHeaderBlock(pot_bytes) orelse return error.MissingPotHeader;
    const entries = try collectPotEntries(allocator, io);
    const expected = try renderPot(allocator, header, entries);
    if (!std.mem.eql(u8, pot_bytes, expected)) {
        std.debug.print("{s} is out of date; run `zig build extract-translations`\n", .{pot_path});
        return error.OutdatedPot;
    }
    _ = try parsePo(allocator, pot_bytes, pot_path);
    var keys = std.StringHashMapUnmanaged(void).empty;
    for (entries) |entry| try keys.put(allocator, entry.key, {});
    var dir = std.Io.Dir.cwd().openDir(io, po_dir, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    defer dir.close(io);
    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind != .file) continue;
        if (!std.mem.endsWith(u8, entry.name, ".po")) continue;
        try names.append(allocator, try allocator.dupe(u8, entry.name));
    }
    sortStrings(names.items);
    for (names.items) |name| {
        const path = try std.fs.path.join(allocator, &.{ po_dir, name });
        const bytes = (try readFile(allocator, io, path)) orelse continue;
        const po = try parsePo(allocator, bytes, path);
        _ = try validateHeader(allocator, po, path);
        for (po.entries) |entry| {
            if (entry.msgid.len == 0) continue;
            if (!keys.contains(entry.msgid)) {
                std.debug.print("{s}:{d}: message is not in {s}: {s}\n", .{ path, entry.line, pot_path, entry.msgid });
                return error.UnknownMessage;
            }
        }
        _ = try buildMo(allocator, bytes, path);
    }
}

fn compileCommand(allocator: std.mem.Allocator, io: std.Io, input: []const u8, output: []const u8) !void {
    const bytes = (try readFile(allocator, io, input)) orelse return error.InputNotFound;
    const mo = try buildMo(allocator, bytes, input);
    if (std.fs.path.dirname(output)) |parent| {
        try std.Io.Dir.cwd().createDirPath(io, parent);
    }
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = output, .data = mo });
}

fn makeHeader(allocator: std.mem.Allocator, io: std.Io) ![]const u8 {
    const version = readVersion(allocator, io) catch "0.0.0";
    const timestamp = try utcTimestamp(allocator, io);
    return std.fmt.allocPrint(allocator,
        \\# Translation template for onda.
        \\# Copyright (C) 2026 Seafoam Labs
        \\# This file is distributed under the same license as the onda package.
        \\#
        \\msgid ""
        \\msgstr ""
        \\"Project-Id-Version: onda {s}\n"
        \\"Report-Msgid-Bugs-To: https://github.com/Seafoam-Labs/onda/issues\n"
        \\"POT-Creation-Date: {s}\n"
        \\"PO-Revision-Date: YEAR-MO-DA HO:MI+ZONE\n"
        \\"Last-Translator: FULL NAME <EMAIL@ADDRESS>\n"
        \\"Language-Team: LANGUAGE <LL@li.org>\n"
        \\"Language: \n"
        \\"X-Language-Name: LANGUAGE\n"
        \\"MIME-Version: 1.0\n"
        \\"Content-Type: text/plain; charset=UTF-8\n"
        \\"Content-Transfer-Encoding: 8bit\n"
        \\"X-Generator: onda-i18n\n"
        \\
    , .{ version, timestamp });
}

fn readVersion(allocator: std.mem.Allocator, io: std.Io) ![]const u8 {
    const bytes = (try readFile(allocator, io, "build.zig.zon")) orelse return error.FileNotFound;
    const marker = ".version = \"";
    const start = std.mem.indexOf(u8, bytes, marker) orelse return error.InvalidVersion;
    const value_start = start + marker.len;
    const end_rel = std.mem.indexOfScalar(u8, bytes[value_start..], '"') orelse return error.InvalidVersion;
    return allocator.dupe(u8, bytes[value_start .. value_start + end_rel]);
}

fn utcTimestamp(allocator: std.mem.Allocator, io: std.Io) ![]const u8 {
    const seconds = std.Io.Clock.real.now(io).toSeconds();
    const secs: u64 = if (seconds < 0) 0 else @intCast(seconds);
    const epoch = std.time.epoch.EpochSeconds{ .secs = secs };
    const year_day = epoch.getEpochDay().calculateYearDay();
    const month_day = year_day.calculateMonthDay();
    const day_seconds = epoch.getDaySeconds();
    return std.fmt.allocPrint(allocator, "{d:0>4}-{d:0>2}-{d:0>2} {d:0>2}:{d:0>2}+0000", .{
        year_day.year,
        month_day.month.numeric(),
        @as(u16, month_day.day_index) + 1,
        day_seconds.getHoursIntoDay(),
        day_seconds.getMinutesIntoHour(),
    });
}

fn extractHeaderBlock(bytes: []const u8) ?[]const u8 {
    var msgid_start: ?usize = null;
    var msgstr_start: ?usize = null;
    var last_continuation_end: ?usize = null;
    var pos: usize = 0;
    while (pos <= bytes.len) {
        const line_end = std.mem.indexOfScalarPos(u8, bytes, pos, '\n') orelse bytes.len;
        const line = bytes[pos..line_end];
        const trimmed = std.mem.trim(u8, line, " \t\r");
        if (msgid_start == null) {
            if (std.mem.eql(u8, trimmed, "msgid \"\"")) msgid_start = pos;
        } else if (msgstr_start == null) {
            if (std.mem.eql(u8, trimmed, "msgstr \"\"")) msgstr_start = pos;
        } else if (trimmed.len > 0 and trimmed[0] == '"') {
            last_continuation_end = if (line_end < bytes.len) line_end + 1 else line_end;
        } else {
            break;
        }
        if (line_end >= bytes.len) break;
        pos = line_end + 1;
    }
    _ = msgid_start orelse return null;
    const msgstr = msgstr_start orelse return null;
    const end = last_continuation_end orelse blk: {
        const line_end = std.mem.indexOfScalarPos(u8, bytes, msgstr, '\n') orelse bytes.len;
        break :blk if (line_end < bytes.len) line_end + 1 else line_end;
    };
    return bytes[0..end];
}

fn collectPotEntries(allocator: std.mem.Allocator, io: std.Io) ![]PotEntry {
    var files: std.ArrayList([]const u8) = .empty;
    try collectZigFiles(allocator, io, src_dir, &files);
    sortStrings(files.items);
    var occurrences: std.ArrayList(KeyOccurrence) = .empty;
    for (files.items) |rel_path| {
        const bytes = (try readFile(allocator, io, rel_path)) orelse continue;
        try scanSource(allocator, bytes, rel_path, &occurrences);
    }
    std.mem.sort(KeyOccurrence, occurrences.items, {}, struct {
        fn lessThan(_: void, a: KeyOccurrence, b: KeyOccurrence) bool {
            const key_order = std.mem.order(u8, a.key, b.key);
            if (key_order != .eq) return key_order == .lt;
            return std.mem.order(u8, a.file, b.file) == .lt;
        }
    }.lessThan);
    var entries: std.ArrayList(PotEntry) = .empty;
    var index: usize = 0;
    while (index < occurrences.items.len) {
        const key = occurrences.items[index].key;
        var sources: std.ArrayList([]const u8) = .empty;
        while (index < occurrences.items.len and std.mem.eql(u8, occurrences.items[index].key, key)) : (index += 1) {
            const file = occurrences.items[index].file;
            if (sources.items.len == 0 or !std.mem.eql(u8, sources.items[sources.items.len - 1], file)) {
                try sources.append(allocator, file);
            }
        }
        try entries.append(allocator, .{
            .key = key,
            .files = try sources.toOwnedSlice(allocator),
        });
    }
    return entries.toOwnedSlice(allocator);
}

fn sortStrings(items: [][]const u8) void {
    std.mem.sort([]const u8, items, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.order(u8, a, b) == .lt;
        }
    }.lessThan);
}

fn collectZigFiles(
    allocator: std.mem.Allocator,
    io: std.Io,
    rel_dir: []const u8,
    out: *std.ArrayList([]const u8),
) !void {
    var dir = try std.Io.Dir.cwd().openDir(io, rel_dir, .{ .iterate = true });
    defer dir.close(io);
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (entry.kind != .file and entry.kind != .directory) continue;
        const name = try allocator.dupe(u8, entry.name);
        const rel_path = try std.fs.path.join(allocator, &.{ rel_dir, name });
        switch (entry.kind) {
            .directory => try collectZigFiles(allocator, io, rel_path, out),
            .file => if (std.mem.endsWith(u8, name, ".zig")) try out.append(allocator, rel_path),
            else => {},
        }
    }
}

fn scanSource(
    allocator: std.mem.Allocator,
    bytes: []const u8,
    file: []const u8,
    out: *std.ArrayList(KeyOccurrence),
) !void {
    var i: usize = 0;
    while (i < bytes.len) {
        if (bytes[i] == '/' and i + 1 < bytes.len and bytes[i + 1] == '/') {
            i = skipLineComment(bytes, i);
            continue;
        }
        if (bytes[i] == '"') {
            i = try skipStringLiteral(bytes, i);
            continue;
        }
        if (bytes[i] == '\'') {
            i = try skipCharLiteral(bytes, i);
            continue;
        }
        if (std.mem.startsWith(u8, bytes[i..], "tr") and
            (i == 0 or (!isIdent(bytes[i - 1]) and bytes[i - 1] != '.')) and
            (i + 2 >= bytes.len or !isIdent(bytes[i + 2])))
        {
            var k = i + 2;
            skipSpaceAndComments(bytes, &k);
            if (k < bytes.len and bytes[k] == '(') {
                k += 1;
                skipSpaceAndComments(bytes, &k);
                if (k < bytes.len and bytes[k] == '"') {
                    const literal = try parseZigStringLiteral(allocator, bytes, k);
                    try out.append(allocator, .{ .key = literal.value, .file = file });
                    i = literal.end;
                    continue;
                }
            }
        }
        if (std.mem.startsWith(u8, bytes[i..], "i18n") and
            (i == 0 or !isIdent(bytes[i - 1])) and
            (i + 4 >= bytes.len or !isIdent(bytes[i + 4])))
        {
            var j = i + 4;
            skipSpaceAndComments(bytes, &j);
            if (j < bytes.len and bytes[j] == '.') {
                j += 1;
                if (std.mem.startsWith(u8, bytes[j..], "tr") and
                    (j + 2 >= bytes.len or !isIdent(bytes[j + 2])))
                {
                    var k = j + 2;
                    skipSpaceAndComments(bytes, &k);
                    if (k < bytes.len and bytes[k] == '(') {
                        k += 1;
                        skipSpaceAndComments(bytes, &k);
                        if (k >= bytes.len or bytes[k] != '"') return nonLiteralKey(file, bytes, i);
                        const literal = try parseZigStringLiteral(allocator, bytes, k);
                        try out.append(allocator, .{ .key = literal.value, .file = file });
                        i = literal.end;
                        continue;
                    }
                } else if (std.mem.startsWith(u8, bytes[j..], "format") and
                    (j + 6 >= bytes.len or !isIdent(bytes[j + 6])))
                {
                    var k = j + 6;
                    skipSpaceAndComments(bytes, &k);
                    if (k < bytes.len and bytes[k] == '(') {
                        const key_pos = try secondArgumentStart(bytes, k + 1);
                        var p = key_pos;
                        skipSpaceAndComments(bytes, &p);
                        if (p >= bytes.len or bytes[p] != '"') return nonLiteralKey(file, bytes, i);
                        const literal = try parseZigStringLiteral(allocator, bytes, p);
                        try out.append(allocator, .{ .key = literal.value, .file = file });
                        i = literal.end;
                        continue;
                    }
                }
            }
        }
        i += 1;
    }
}

fn nonLiteralKey(file: []const u8, bytes: []const u8, pos: usize) error{NonLiteralKey} {
    const line = 1 + std.mem.count(u8, bytes[0..pos], "\n");
    report("{s}:{d}: translatable key must be a string literal\n", .{ file, line });
    return error.NonLiteralKey;
}

fn report(comptime fmt: []const u8, args: anytype) void {
    if (!builtin.is_test) std.debug.print(fmt, args);
}

fn isIdent(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '_';
}

fn skipLineComment(bytes: []const u8, start: usize) usize {
    var i = start;
    while (i < bytes.len and bytes[i] != '\n') i += 1;
    return i;
}

fn skipSpaceAndComments(bytes: []const u8, pos: *usize) void {
    while (pos.* < bytes.len) {
        if (std.ascii.isWhitespace(bytes[pos.*])) {
            pos.* += 1;
        } else if (bytes[pos.*] == '/' and pos.* + 1 < bytes.len and bytes[pos.* + 1] == '/') {
            pos.* = skipLineComment(bytes, pos.*);
        } else {
            break;
        }
    }
}

fn skipStringLiteral(bytes: []const u8, start: usize) !usize {
    var i = start + 1;
    while (i < bytes.len) {
        const c = bytes[i];
        if (c == '\\') {
            i += 2;
            continue;
        }
        if (c == '"') return i + 1;
        if (c == '\n') return error.UnterminatedString;
        i += 1;
    }
    return error.UnterminatedString;
}

fn skipCharLiteral(bytes: []const u8, start: usize) !usize {
    var i = start + 1;
    while (i < bytes.len) {
        const c = bytes[i];
        if (c == '\\') {
            i += 2;
            continue;
        }
        if (c == '\'') return i + 1;
        if (c == '\n') return error.UnterminatedString;
        i += 1;
    }
    return error.UnterminatedString;
}

const StringLiteral = struct { value: []const u8, end: usize };

fn parseZigStringLiteral(allocator: std.mem.Allocator, bytes: []const u8, start: usize) !StringLiteral {
    if (start >= bytes.len or bytes[start] != '"') return error.InvalidStringLiteral;
    var out: std.ArrayList(u8) = .empty;
    var i = start + 1;
    while (i < bytes.len) {
        const c = bytes[i];
        if (c == '"') return .{ .value = try out.toOwnedSlice(allocator), .end = i + 1 };
        if (c == '\n') return error.UnterminatedString;
        if (c != '\\') {
            try out.append(allocator, c);
            i += 1;
            continue;
        }
        i += 1;
        if (i >= bytes.len) return error.InvalidStringLiteral;
        const escape = bytes[i];
        i += 1;
        switch (escape) {
            'n' => try out.append(allocator, '\n'),
            'r' => try out.append(allocator, '\r'),
            't' => try out.append(allocator, '\t'),
            '\\' => try out.append(allocator, '\\'),
            '"' => try out.append(allocator, '"'),
            '\'' => try out.append(allocator, '\''),
            '0' => try out.append(allocator, 0),
            'x' => {
                if (i + 2 > bytes.len) return error.InvalidStringLiteral;
                const value = std.fmt.parseInt(u8, bytes[i .. i + 2], 16) catch return error.InvalidStringLiteral;
                try out.append(allocator, value);
                i += 2;
            },
            'u' => {
                if (i >= bytes.len or bytes[i] != '{') return error.InvalidStringLiteral;
                i += 1;
                const end = std.mem.indexOfScalarPos(u8, bytes, i, '}') orelse return error.InvalidStringLiteral;
                const codepoint = std.fmt.parseInt(u21, bytes[i..end], 16) catch return error.InvalidStringLiteral;
                var buf: [4]u8 = undefined;
                const len = std.unicode.utf8Encode(codepoint, &buf) catch return error.InvalidStringLiteral;
                try out.appendSlice(allocator, buf[0..len]);
                i = end + 1;
            },
            else => return error.InvalidStringLiteral,
        }
    }
    return error.UnterminatedString;
}

fn secondArgumentStart(bytes: []const u8, start: usize) !usize {
    var i = start;
    var depth: usize = 0;
    while (i < bytes.len) {
        if (bytes[i] == '/' and i + 1 < bytes.len and bytes[i + 1] == '/') {
            i = skipLineComment(bytes, i);
            continue;
        }
        if (bytes[i] == '"') {
            i = try skipStringLiteral(bytes, i);
            continue;
        }
        if (bytes[i] == '\'') {
            i = try skipCharLiteral(bytes, i);
            continue;
        }
        switch (bytes[i]) {
            '(', '[', '{' => depth += 1,
            ')', ']', '}' => {
                if (depth == 0) return error.MissingFormatKey;
                depth -= 1;
            },
            ',' => if (depth == 0) return i + 1,
            else => {},
        }
        i += 1;
    }
    return error.MissingFormatKey;
}

fn renderPot(allocator: std.mem.Allocator, header: []const u8, entries: []const PotEntry) ![]u8 {
    var allocating = std.Io.Writer.Allocating.init(allocator);
    defer allocating.deinit();
    const writer = &allocating.writer;
    try writer.writeAll(header);
    if (header.len == 0 or header[header.len - 1] != '\n') try writer.writeByte('\n');
    try writer.writeByte('\n');
    for (entries) |entry| {
        if (entry.files.len > 0) {
            try writer.writeAll("#:");
            for (entry.files) |file| try writer.print(" {s}", .{file});
            try writer.writeByte('\n');
        }
        try writePoField(allocator, writer, "msgid", entry.key);
        try writer.writeAll("msgstr \"\"\n\n");
    }
    return allocating.toOwnedSlice();
}

fn writePoField(
    allocator: std.mem.Allocator,
    writer: *std.Io.Writer,
    keyword: []const u8,
    value: []const u8,
) !void {
    const multiline = std.mem.indexOfScalar(u8, value, '\n') != null or value.len > 68;
    if (!multiline) {
        try writer.print("{s} \"", .{keyword});
        try writePoEscaped(writer, value);
        try writer.writeAll("\"\n");
        return;
    }
    try writer.print("{s} \"\"\n", .{keyword});
    var chunks: std.ArrayList([]const u8) = .empty;
    var start: usize = 0;
    var i: usize = 0;
    while (i < value.len) {
        if (value[i] == '\n') {
            try chunks.append(allocator, value[start .. i + 1]);
            i += 1;
            start = i;
            continue;
        }
        if (i - start >= 76) {
            if (std.mem.lastIndexOfScalar(u8, value[start..i], ' ')) |relative| {
                const cut = start + relative + 1;
                try chunks.append(allocator, value[start..cut]);
                start = cut;
                i = start;
                continue;
            }
        }
        i += 1;
    }
    if (start < value.len) try chunks.append(allocator, value[start..]);
    if (chunks.items.len == 0) {
        try writer.writeAll("\"\"\n");
        return;
    }
    for (chunks.items) |chunk| {
        try writer.writeByte('"');
        try writePoEscaped(writer, chunk);
        try writer.writeAll("\"\n");
    }
}

fn writePoEscaped(writer: *std.Io.Writer, bytes: []const u8) !void {
    for (bytes) |c| {
        switch (c) {
            '"' => try writer.writeAll("\\\""),
            '\\' => try writer.writeAll("\\\\"),
            '\n' => try writer.writeAll("\\n"),
            '\r' => try writer.writeAll("\\r"),
            '\t' => try writer.writeAll("\\t"),
            else => try writer.writeByte(c),
        }
    }
}

fn parsePo(allocator: std.mem.Allocator, bytes: []const u8, what: []const u8) !PoFile {
    if (!std.unicode.utf8ValidateSlice(bytes)) return parseError(what, 1, "not valid UTF-8");
    var entries: std.ArrayList(PoEntry) = .empty;
    var partial: PartialEntry = .{};
    var field: Field = .none;
    var pending_fuzzy = false;
    var line_iter = std.mem.splitScalar(u8, bytes, '\n');
    var line_no: usize = 0;
    while (line_iter.next()) |raw_line| {
        line_no += 1;
        const line = if (raw_line.len > 0 and raw_line[raw_line.len - 1] == '\r') raw_line[0 .. raw_line.len - 1] else raw_line;
        const trimmed = std.mem.trim(u8, line, " \t");
        if (trimmed.len == 0) {
            if (partial.has_msgid or partial.has_msgstr) finalizeEntry(allocator, &entries, &partial, what) catch |err| return err;
            field = .none;
            continue;
        }
        if (std.mem.startsWith(u8, trimmed, "#~")) continue;
        if (trimmed[0] == '#') {
            if (partial.has_msgid or partial.has_msgstr) {
                try finalizeEntry(allocator, &entries, &partial, what);
            }
            field = .none;
            if (std.mem.startsWith(u8, trimmed, "#,")) {
                var flags = std.mem.splitScalar(u8, trimmed[2..], ',');
                while (flags.next()) |flag| {
                    if (std.mem.eql(u8, std.mem.trim(u8, flag, " \t"), "fuzzy")) pending_fuzzy = true;
                }
            }
            continue;
        }
        if (std.mem.startsWith(u8, trimmed, "msgctxt")) {
            return parseError(what, line_no, "message contexts are not supported");
        }
        if (std.mem.startsWith(u8, trimmed, "msgid_plural") and
            (trimmed.len == "msgid_plural".len or std.ascii.isWhitespace(trimmed["msgid_plural".len]) or trimmed["msgid_plural".len] == '"'))
        {
            if (!partial.has_msgid) return parseError(what, line_no, "msgid_plural without msgid");
            const value = try parseQuotedLine(allocator, trimmed, "msgid_plural".len, what, line_no);
            try partial.msgid_plural.appendSlice(allocator, value);
            partial.has_plural = true;
            field = .msgid_plural;
            continue;
        }
        if (std.mem.startsWith(u8, trimmed, "msgid") and
            trimmed.len > 5 and (std.ascii.isWhitespace(trimmed[5]) or trimmed[5] == '"'))
        {
            if (partial.has_msgid or partial.has_msgstr) try finalizeEntry(allocator, &entries, &partial, what);
            partial.line = line_no;
            partial.fuzzy = pending_fuzzy;
            pending_fuzzy = false;
            partial.has_msgid = true;
            const value = try parseQuotedLine(allocator, trimmed, 5, what, line_no);
            try partial.msgid.appendSlice(allocator, value);
            field = .msgid;
            continue;
        }
        if (std.mem.startsWith(u8, trimmed, "msgstr")) {
            var index = trimmed["msgstr".len..];
            var plural_index: usize = 0;
            var had_index = false;
            if (index.len > 0 and index[0] == '[') {
                const close = std.mem.indexOfScalar(u8, index, ']') orelse return parseError(what, line_no, "unterminated msgstr index");
                plural_index = std.fmt.parseInt(usize, index[1..close], 10) catch return parseError(what, line_no, "invalid msgstr index");
                index = index[close + 1 ..];
                had_index = true;
            }
            if (index.len == 0 or (!std.ascii.isWhitespace(index[0]) and index[0] != '"')) {
                return parseError(what, line_no, "invalid msgstr");
            }
            if (!partial.has_msgid) return parseError(what, line_no, "msgstr without msgid");
            if (had_index != partial.has_plural) {
                return parseError(what, line_no, if (partial.has_plural) "plural msgstr needs [n]" else "msgstr index on singular message");
            }
            if (!partial.has_plural and partial.msgstrs.items.len > 0) {
                return parseError(what, line_no, "duplicate msgstr");
            }
            const value = try parseQuotedLine(allocator, trimmed, "msgstr".len + if (had_index) blk: {
                const rest = trimmed["msgstr".len..];
                break :blk (std.mem.indexOfScalar(u8, rest, ']') orelse 0) + 1;
            } else 0, what, line_no);
            try partial.msgstrs.append(allocator, .{ .index = plural_index, .bytes = blk: {
                var list: std.ArrayList(u8) = .empty;
                try list.appendSlice(allocator, value);
                break :blk list;
            } });
            partial.has_msgstr = true;
            field = .msgstr;
            continue;
        }
        if (trimmed[0] == '"') {
            const value = try parseQuotedLine(allocator, trimmed, 0, what, line_no);
            switch (field) {
                .msgid => try partial.msgid.appendSlice(allocator, value),
                .msgid_plural => try partial.msgid_plural.appendSlice(allocator, value),
                .msgstr => try partial.msgstrs.items[partial.msgstrs.items.len - 1].bytes.appendSlice(allocator, value),
                .none => return parseError(what, line_no, "string continuation without a field"),
            }
            continue;
        }
        return parseError(what, line_no, "unrecognized PO line");
    }
    if (partial.has_msgid or partial.has_msgstr) try finalizeEntry(allocator, &entries, &partial, what);
    try finalizePo(allocator, &entries, what);
    const header_index = try findHeader(entries.items, what);
    return .{ .entries = try entries.toOwnedSlice(allocator), .header_index = header_index };
}

fn finalizePo(allocator: std.mem.Allocator, entries: *std.ArrayList(PoEntry), what: []const u8) !void {
    if (entries.items.len == 0) return parseError(what, 1, "empty catalog");
    var seen = std.StringHashMapUnmanaged(void).empty;
    for (entries.items) |entry| {
        if (seen.contains(entry.msgid)) return parseError(what, entry.line, "duplicate msgid");
        try seen.put(allocator, entry.msgid, {});
    }
}

fn parseError(what: []const u8, line: usize, message: []const u8) error{InvalidPo} {
    report("{s}:{d}: {s}\n", .{ what, line, message });
    return error.InvalidPo;
}

fn parseQuotedLine(
    allocator: std.mem.Allocator,
    line: []const u8,
    after_keyword: usize,
    what: []const u8,
    line_no: usize,
) ![]const u8 {
    var i = after_keyword;
    while (i < line.len and (line[i] == ' ' or line[i] == '\t')) i += 1;
    if (i >= line.len or line[i] != '"') return parseError(what, line_no, "expected quoted string");
    i += 1;
    var out: std.ArrayList(u8) = .empty;
    var closed = false;
    while (i < line.len) {
        const c = line[i];
        if (c == '"') {
            i += 1;
            closed = true;
            break;
        }
        if (c != '\\') {
            try out.append(allocator, c);
            i += 1;
            continue;
        }
        i += 1;
        if (i >= line.len) return parseError(what, line_no, "truncated escape");
        const escape = line[i];
        i += 1;
        switch (escape) {
            'n' => try out.append(allocator, '\n'),
            'r' => try out.append(allocator, '\r'),
            't' => try out.append(allocator, '\t'),
            'a' => try out.append(allocator, 0x07),
            'b' => try out.append(allocator, 0x08),
            'f' => try out.append(allocator, 0x0c),
            'v' => try out.append(allocator, 0x0b),
            '\\' => try out.append(allocator, '\\'),
            '"' => try out.append(allocator, '"'),
            '\'' => try out.append(allocator, '\''),
            'x' => {
                var digits: usize = 0;
                var value: u8 = 0;
                while (i < line.len and digits < 2 and std.ascii.isHex(line[i])) : (digits += 1) {
                    value = value * 16 + (std.fmt.charToDigit(line[i], 16) catch unreachable);
                    i += 1;
                }
                if (digits == 0) return parseError(what, line_no, "invalid hex escape");
                try out.append(allocator, value);
            },
            '0'...'7' => {
                var value: u16 = escape - '0';
                var digits: usize = 1;
                while (i < line.len and digits < 3 and line[i] >= '0' and line[i] <= '7') : (digits += 1) {
                    value = value * 8 + (line[i] - '0');
                    i += 1;
                }
                if (value > 255) return parseError(what, line_no, "octal escape out of range");
                try out.append(allocator, @intCast(value));
            },
            else => return parseError(what, line_no, "unknown escape"),
        }
    }
    if (!closed) return parseError(what, line_no, "unterminated string");
    while (i < line.len and (line[i] == ' ' or line[i] == '\t')) i += 1;
    if (i != line.len) return parseError(what, line_no, "trailing text after string");
    return out.toOwnedSlice(allocator);
}

fn finalizeEntry(
    allocator: std.mem.Allocator,
    entries: *std.ArrayList(PoEntry),
    partial: *PartialEntry,
    what: []const u8,
) !void {
    defer partial.reset();
    if (!partial.has_msgid or !partial.has_msgstr or partial.msgstrs.items.len == 0) {
        return parseError(what, partial.line, "incomplete message");
    }
    var forms: []?[]const u8 = try allocator.alloc(?[]const u8, 16);
    for (forms) |*form| form.* = null;
    var max_index: usize = 0;
    for (partial.msgstrs.items) |*builder| {
        if (builder.index >= forms.len) return parseError(what, partial.line, "too many plural forms");
        if (forms[builder.index] != null) return parseError(what, partial.line, "duplicate msgstr index");
        forms[builder.index] = try builder.bytes.toOwnedSlice(allocator);
        if (builder.index > max_index) max_index = builder.index;
    }
    if (!partial.has_plural and max_index != 0) return parseError(what, partial.line, "plural forms on singular message");
    if (partial.has_plural and max_index == 0 and partial.msgstrs.items.len > 1) return parseError(what, partial.line, "missing plural forms");
    const count = max_index + 1;
    const msgstr = try allocator.alloc([]const u8, count);
    for (0..count) |i| msgstr[i] = forms[i] orelse return parseError(what, partial.line, "missing plural form");
    try entries.append(allocator, .{
        .msgid = try partial.msgid.toOwnedSlice(allocator),
        .msgid_plural = if (partial.has_plural) try partial.msgid_plural.toOwnedSlice(allocator) else null,
        .msgstr = msgstr,
        .fuzzy = partial.fuzzy,
        .line = partial.line,
    });
}

fn findHeader(entries: []const PoEntry, what: []const u8) !usize {
    var found: ?usize = null;
    for (entries, 0..) |entry, index| {
        if (entry.msgid.len != 0) continue;
        if (entry.msgid_plural != null) return parseError(what, entry.line, "plural header");
        if (found != null) return parseError(what, entry.line, "duplicate header");
        found = index;
    }
    return found orelse parseError(what, 1, "missing header");
}

fn validateHeader(allocator: std.mem.Allocator, po: PoFile, what: []const u8) ![]const u8 {
    const header = po.entries[po.header_index];
    if (header.msgstr.len != 1) return parseError(what, header.line, "invalid header");
    if (std.ascii.findIgnoreCase(header.msgstr[0], "charset=utf-8") == null) {
        return parseError(what, header.line, "header needs Content-Type charset=UTF-8");
    }
    _ = allocator;
    return header.msgstr[0];
}

fn buildMo(allocator: std.mem.Allocator, bytes: []const u8, what: []const u8) ![]u8 {
    const po = try parsePo(allocator, bytes, what);
    _ = try validateHeader(allocator, po, what);
    var records: std.ArrayList(MoRecord) = .empty;
    try records.append(allocator, .{
        .original = "",
        .translation = po.entries[po.header_index].msgstr[0],
    });
    for (po.entries, 0..) |entry, index| {
        if (index == po.header_index) continue;
        if (entry.fuzzy) continue;
        if (entry.msgid_plural) |plural| {
            var any = false;
            for (entry.msgstr) |form| if (form.len > 0) {
                any = true;
                break;
            };
            if (!any) continue;
            for (entry.msgstr, 0..) |form, form_index| {
                if (form.len == 0) continue;
                const source = if (form_index == 0) entry.msgid else plural;
                if (!pearl_i18n.format.compatible(source, form)) {
                    report("{s}:{d}: placeholders do not match msgid \"{s}\"\n", .{ what, entry.line, source });
                    return error.PlaceholderMismatch;
                }
            }
            var original: std.ArrayList(u8) = .empty;
            try original.appendSlice(allocator, entry.msgid);
            try original.append(allocator, 0);
            try original.appendSlice(allocator, plural);
            var translation: std.ArrayList(u8) = .empty;
            for (entry.msgstr, 0..) |form, form_index| {
                if (form_index > 0) try translation.append(allocator, 0);
                try translation.appendSlice(allocator, form);
            }
            try records.append(allocator, .{
                .original = try original.toOwnedSlice(allocator),
                .translation = try translation.toOwnedSlice(allocator),
            });
        } else {
            const form = entry.msgstr[0];
            if (form.len == 0) continue;
            if (!pearl_i18n.format.compatible(entry.msgid, form)) {
                report("{s}:{d}: placeholders do not match msgid \"{s}\"\n", .{ what, entry.line, entry.msgid });
                return error.PlaceholderMismatch;
            }
            try records.append(allocator, .{ .original = entry.msgid, .translation = form });
        }
    }
    std.mem.sort(MoRecord, records.items, {}, struct {
        fn lessThan(_: void, a: MoRecord, b: MoRecord) bool {
            const a_key = a.original[0 .. std.mem.indexOfScalar(u8, a.original, 0) orelse a.original.len];
            const b_key = b.original[0 .. std.mem.indexOfScalar(u8, b.original, 0) orelse b.original.len];
            return std.mem.order(u8, a_key, b_key) == .lt;
        }
    }.lessThan);
    for (records.items[1..], 1..) |record, index| {
        const previous = records.items[index - 1];
        const prev_key = previous.original[0 .. std.mem.indexOfScalar(u8, previous.original, 0) orelse previous.original.len];
        const this_key = record.original[0 .. std.mem.indexOfScalar(u8, record.original, 0) orelse record.original.len];
        if (std.mem.eql(u8, prev_key, this_key)) return error.DuplicateMessage;
    }
    const count = records.items.len;
    if (count > max_messages) return error.TooManyMessages;
    const header_size: usize = 28;
    const original_table = header_size;
    const translation_table = original_table + count * 8;
    var data_offset = translation_table + count * 8;
    const original_offsets = try allocator.alloc(u32, count);
    const translation_offsets = try allocator.alloc(u32, count);
    var data_len: usize = 0;
    for (records.items, 0..) |record, index| {
        original_offsets[index] = @intCast(data_offset + data_len);
        data_len += record.original.len + 1;
        translation_offsets[index] = @intCast(data_offset + data_len);
        data_len += record.translation.len + 1;
    }
    const total = data_offset + data_len;
    if (total > std.math.maxInt(u32)) return error.CatalogTooLarge;
    const out = try allocator.alloc(u8, total);
    @memset(out, 0);
    std.mem.writeInt(u32, out[0..4], 0x950412de, .little);
    std.mem.writeInt(u32, out[4..8], 0, .little);
    std.mem.writeInt(u32, out[8..12], @intCast(count), .little);
    std.mem.writeInt(u32, out[12..16], @intCast(original_table), .little);
    std.mem.writeInt(u32, out[16..20], @intCast(translation_table), .little);
    std.mem.writeInt(u32, out[20..24], 0, .little);
    std.mem.writeInt(u32, out[24..28], 0, .little);
    var cursor = data_offset;
    for (records.items, 0..) |record, index| {
        std.mem.writeInt(u32, out[original_table + index * 8 ..][0..4], @intCast(record.original.len), .little);
        std.mem.writeInt(u32, out[original_table + index * 8 + 4 ..][0..4], original_offsets[index], .little);
        std.mem.writeInt(u32, out[translation_table + index * 8 ..][0..4], @intCast(record.translation.len), .little);
        std.mem.writeInt(u32, out[translation_table + index * 8 + 4 ..][0..4], translation_offsets[index], .little);
        @memcpy(out[cursor..][0..record.original.len], record.original);
        cursor += record.original.len + 1;
        @memcpy(out[cursor..][0..record.translation.len], record.translation);
        cursor += record.translation.len + 1;
    }
    _ = &data_offset;
    _ = pearl_i18n.catalog.Catalog.parse(out) catch return error.InvalidCatalog;
    return out;
}

const test_pot_header =
    \\msgid ""
    \\msgstr ""
    \\"Content-Type: text/plain; charset=UTF-8\n"
    \\"Plural-Forms: nplurals=2; plural=(n != 1);\n"
    \\
;

test "extract keys from tr and format calls and ignore non-calls" {
    const allocator = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const source =
        \\// i18n.tr("commented out")
        \\const text = "i18n.tr(\"inside a string\")";
        \\const first = i18n.tr("Settings");
        \\const second = i18n.format(&buffer, "Playlist ({count})", &.{});
        \\const third = i18n.tr("Settings");
        \\const fourth = tr("Bare key");
    ;
    var out: std.ArrayList(KeyOccurrence) = .empty;
    try scanSource(a, source, "src/test.zig", &out);
    try std.testing.expectEqual(@as(usize, 4), out.items.len);
    try std.testing.expectEqualStrings("Settings", out.items[0].key);
    try std.testing.expectEqualStrings("Playlist ({count})", out.items[1].key);
    try std.testing.expectEqualStrings("Settings", out.items[2].key);
    try std.testing.expectEqualStrings("Bare key", out.items[3].key);
}

test "non literal keys are rejected" {
    const allocator = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var out: std.ArrayList(KeyOccurrence) = .empty;
    try std.testing.expectError(error.NonLiteralKey, scanSource(a, "i18n.tr(key)", "src/test.zig", &out));
}

test "po parsing compiles plural messages and skips fuzzy entries" {
    const allocator = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const po =
        \\msgid ""
        \\msgstr ""
        \\"Content-Type: text/plain; charset=UTF-8\n"
        \\"Plural-Forms: nplurals=2; plural=(n != 1);\n"
        \\
        \\#. translator comment
        \\#: src/app.zig
        \\msgid "Play/Pause"
        \\msgstr "Reproduzir/Pausar"
        \\
        \\#, fuzzy
        \\msgid "Muted"
        \\msgstr "Silenciado"
        \\
        \\msgid "Track {id}"
        \\msgstr "Faixa {id}"
        \\
        \\msgid "{count} file"
        \\msgid_plural "{count} files"
        \\msgstr[0] "{count} arquivo"
        \\msgstr[1] "{count} arquivos"
        \\
    ;
    const mo = try buildMo(a, po, "test.po");
    const parsed = try pearl_i18n.catalog.Catalog.parse(mo);
    try std.testing.expectEqualStrings("Reproduzir/Pausar", parsed.translate("Play/Pause", null).?);
    try std.testing.expect(parsed.translate("Muted", null) == null);
    try std.testing.expectEqualStrings("Faixa {id}", parsed.translate("Track {id}", null).?);
    try std.testing.expectEqualStrings("{count} arquivo", parsed.translate("{count} file", 1).?);
    try std.testing.expectEqualStrings("{count} arquivos", parsed.translate("{count} file", 2).?);
}

test "placeholder mismatches fail compilation" {
    const allocator = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const po =
        \\msgid ""
        \\msgstr ""
        \\"Content-Type: text/plain; charset=UTF-8\n"
        \\
        \\msgid "Track {id}"
        \\msgstr "Pista"
        \\
    ;
    try std.testing.expectError(error.PlaceholderMismatch, buildMo(a, po, "test.po"));
}

test "pot rendering preserves header and escapes strings" {
    const allocator = std.testing.allocator;
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const entries = [_]PotEntry{
        .{ .key = "Volume: {value}%", .files = &.{"src/app.zig"} },
        .{ .key = "Line one\nLine \"two\"", .files = &.{"src/ui.zig"} },
    };
    const rendered = try renderPot(a, test_pot_header, &entries);
    try std.testing.expect(std.mem.indexOf(u8, rendered, "msgid \"Volume: {value}%\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, rendered, "\\\"two\\\"") != null);
    const parsed = try parsePo(a, rendered, "test.pot");
    try std.testing.expectEqual(@as(usize, 3), parsed.entries.len);
}
