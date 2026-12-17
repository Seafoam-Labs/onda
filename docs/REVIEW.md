# onda review record

Sign-off record for specification and architecture reviews. This file does not
override `docs/IMPLEMENTATION_PLAN.md`; the specification is normative.

## Specification v1 — accepted December 16, 2026

- Reviewer: project maintainer
- Documents reviewed: `docs/IMPLEMENTATION_PLAN.md` (v1, locked) and
  `docs/ONDA.mmd`
- Decisions accepted: decision ledger §3, items 1–16 (locked)
- Open verification tasks: §13, tracked in `docs/PROBES.md`
- Diagram: `docs/ONDA.mmd` aligned 1:1 with the specification
- PII check: no personal paths or emails in tracked files

## Build wiring amendment — accepted December 16, 2026

- Reviewer: project maintainer
- Change: consume installed libpearl source tree via host-system paths in
  `build.zig` (`-Dlibpearl-prefix`, default `/usr/share/zig/libpearl`) instead of
  a `build.zig.zon` path dependency; remove the `-Dsystem-core` dependency-option
  probe (Zig 0.17.1 path dependencies are relative to the build root and reject
  absolute paths)
- Sections updated: §2, §3 item 1, §11.1, §11.2, §12 Phase 1, §13 item 6
- Diagram: unchanged (build wiring only)

## Phase 1 input/libmpv defaults findings — accepted December 17, 2026

- Reviewer: project maintainer
- Change: libmpv 0.42 API defaults disable `config` and
  `input-default-bindings`; onda explicitly sets both to `yes` in §5.1 to
  restore upstream CLI fidelity and make default key bindings (e.g. `SPACE`)
  work. `vo=libmpv` note updated as previously recorded.
- Sections updated: §1.1, §2, §3 items 3–4, §5.1, §14; diagram BOOT edge update
- Diagram: updated to 7 option overrides

## Phase 1 bootstrap/CLI findings — accepted December 17, 2026

- Reviewer: project maintainer
- Change: `--version` handled by GApplication (`setVersion`); `--help` handled
  by onda's command-line handler because GApplication disables built-in help
  under `HANDLES_COMMAND_LINE` with no registered main options; unknown options
  are reported to the caller's stderr and the app still starts
- Sections updated: §10.2
- Diagram: unchanged

## Phase 1 render surface findings — accepted December 17, 2026

- Reviewer: project maintainer
- Change: set `vo=libmpv` explicitly in the option overrides; record that mpv
  0.42's `vo=libmpv` uses the legacy `gpu` renderer (no pin); allow GL and GLES
  in `GtkGLArea` because desktop-GL-only context creation fails on
  Wayland/NVIDIA GTK 4.24 while GLES 3.2 works; record verified epoxy proc
  resolution, backend display-getter modules (`gdkwayland4`, `gdkx114`), the
  `handles_command_line` flag field, and the `"warn"` log level
- Sections updated: §2, §5.1, §5.7, §6.1–§6.3, §10.1, §11.2, §14
- Diagram: unchanged

## Adding entries

Record each deliberate specification or architecture change with the reviewer,
date, summary of accepted decisions, affected spec sections, and any diagram or
probe updates.
