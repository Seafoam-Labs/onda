// SPDX-License-Identifier: GPL-3.0-only

const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const system_core = b.option(bool, "system-core", "Link the installed libpearl-1 core instead of building it in-tree") orelse true;
    const libpearl = b.dependency("libpearl", .{
        .target = target,
        .optimize = optimize,
        .@"system-core" = system_core,
    });
    const libpearl_i18n = b.dependency("libpearl_i18n", .{
        .target = target,
        .optimize = optimize,
    });
    const pearl_module = libpearl.module("libpearl");
    const i18n_module = libpearl_i18n.module("libpearl-i18n");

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
