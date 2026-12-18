// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const libpearl_prefix = b.option([]const u8, "libpearl-prefix", "Installed libpearl source tree") orelse "/usr/share/zig/libpearl";
    const gobject_dep = b.dependency("gobject", .{
        .target = target,
        .optimize = optimize,
    });
    const translate_c_dep = b.dependency("translate_c", .{});

    const mpv_bindings = @import("translate_c").Translator.init(translate_c_dep, .{
        .name = "mpv",
        .c_source_file = b.path("bindings/mpv.h"),
        .target = target,
        .optimize = optimize,
        .link_system_libs = &.{
            .{ .name = "mpv", .options = .{ .use_pkg_config = .yes } },
        },
    });

    const libpearl_pure = b.createModule(.{
        .root_source_file = .{ .cwd_relative = b.pathJoin(&.{ libpearl_prefix, "src/pure.zig" }) },
        .target = target,
        .optimize = optimize,
    });
    const libpearl_test_strings = b.createModule(.{
        .root_source_file = .{ .cwd_relative = b.pathJoin(&.{ libpearl_prefix, "src/testing.zig" }) },
        .target = target,
        .optimize = optimize,
    });
    libpearl_pure.addImport("test_strings", libpearl_test_strings);

    const pearl_module = b.createModule(.{
        .root_source_file = .{ .cwd_relative = b.pathJoin(&.{ libpearl_prefix, "src/facade.zig" }) },
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    for ([_][]const u8{ "gtk4", "gdk4", "gio2", "glib2", "gobject2" }) |name| {
        pearl_module.addImport(name, gobject_dep.module(name));
    }
    pearl_module.addImport("libpearl_pure", libpearl_pure);
    for ([_][]const u8{ "libpng", "libarchive", "libcurl" }) |name| {
        pearl_module.linkSystemLibrary(name, .{ .use_pkg_config = .yes });
    }
    pearl_module.linkSystemLibrary("gtk4", .{ .use_pkg_config = .yes });
    pearl_module.linkSystemLibrary("pearl-1", .{});

    const i18n_module = b.createModule(.{
        .root_source_file = .{ .cwd_relative = b.pathJoin(&.{ libpearl_prefix, "i18n/src/root.zig" }) },
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });

    const root_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    root_module.addImport("pearl", pearl_module);
    root_module.addImport("pearl_i18n", i18n_module);
    for ([_][]const u8{ "gtk4", "gdk4", "gio2", "glib2", "gobject2", "graphene1", "gdkwayland4", "gdkx114", "glibunix2" }) |name| {
        root_module.addImport(name, gobject_dep.module(name));
    }
    root_module.addImport("mpv", mpv_bindings.mod);
    root_module.linkSystemLibrary("epoxy", .{ .use_pkg_config = .yes });

    const exe = b.addExecutable(.{
        .name = "onda",
        .root_module = root_module,
    });
    b.installArtifact(exe);

    const run_step = b.step("run", "Run onda");
    const run_cmd = b.addRunArtifact(exe);
    run_cmd.addPassthruArgs();
    run_step.dependOn(&run_cmd.step);

    const test_step = b.step("test", "Run unit tests");
    const unit_tests = b.addTest(.{ .root_module = root_module });
    test_step.dependOn(&b.addRunArtifact(unit_tests).step);
}
