# onda implementation progress

Dated evidence log, newest entries first. Record only what was actually built,
measured, or verified. Include files and commands, observed results, and any
checks not run with the reason. The normative specification is
[`IMPLEMENTATION_PLAN.md`](IMPLEMENTATION_PLAN.md).

## Phase 1 build wiring, December 16, 2026

Added `.zigversion` (`0.17.1`), `build.zig.zon`, `build.zig`, `bindings/mpv.h`,
and a minimal `src/main.zig` bootstrap (GApplication `org.aqueous.Onda` with
`handles_command_line`, libpearl Style, and smoke references to libmpv/epoxy).

Build wiring notes:

- Zig 0.17.1 rejects absolute paths in `build.zig.zon` (`expected path relative
  to build root; found absolute path`), and package paths are intended to be
  build-root relative. Spec §11 was amended to consume the installed libpearl
  source tree from host-system paths in `build.zig` (`-Dlibpearl-prefix`, default
  `/usr/share/zig/libpearl`) by constructing the `libpearl_pure` and facade
  modules directly and linking `pearl-1`; no symlink and no manifest libpearl
  dependency. See `docs/REVIEW.md`.
- `gtk.Application.new("org.aqueous.Onda", .{ .handles_command_line = true })`
  compiles against the pinned gobject 0.3.2 bindings.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass (no unit tests yet).
- `zig build` binary `ldd` contains `libpearl-1.so.0`, `libgtk-4.so.1`,
  `libmpv.so.2`, `libepoxy.so.0`.
- GUI window not launched yet; render spike and remaining probes pending.

## Repository baseline, December 16, 2026

Specification v1 (locked) is committed with the architecture diagram, README,
license, and governance documents. No implementation code exists yet and Phase 1
has not started.
