# onda probe ledger

`docs/IMPLEMENTATION_PLAN.md` §13 is the normative list of open verification
tasks. This file tracks their status and evidence; it does not replace the
specification.

Statuses: `Open`, `In progress`, `Resolved`, `Blocked`.

Do not mark an item `Resolved` without recording the evidence (command, source
reference, or observed behavior). If a probe changes a requirement or reveals an
ambiguity, stop and report it before implementing around it.

| # | Open verification task (spec §13) | Status | Evidence / notes |
| --- | --- | --- | --- |
| 1 | Renderer used by vo=libmpv on mpv 0.42 (gpu vs gpu-next); pin if needed | Resolved | `vo=libmpv` must be set explicitly (auto-probe picked standalone `gpu-next`). With it, mpv 0.42 / client API 2.6 logs `VO: [libmpv]` and `libmpv_render` (legacy `gpu` renderer via `libmpv_gpu`); no `gpu-next` logs, no pin needed. See spec §6.1. |
| 2 | `epoxy_eglGetProcAddress` resolves every mpv-required proc; fallback if not | Resolved | Temporary render probe on Wayland and X11 (`GDK_BACKEND=x11`) logged no unresolved GL procs; render context created and frames rendered. `epoxy_eglGetProcAddress`/`epoxy_glGetIntegerv` are function-pointer data symbols (`extern var` in Zig). |
| 3 | `mouse` command `mode` choices; VO-space coordinate mapping under fractional scale | In progress | `mouse <x> <y> [<button> [<mode>]]` mode choices verified in the mpv manual: `single` (default), `double`. Key forwarding/focus guard verified in batch 4; mouse/wheel forwarding and its fractional-scale coordinate mapping are deferred to Phase 2 (§12), pending probe 12. |
| 4 | GL API forcing (`gtk_gl_area_set_allowed_apis`) — desktop GL vs GLES requirement | Resolved | Desktop-GL-only (`{.gl=true}`) failed GtkGLArea creation on Wayland/NVIDIA GTK 4.24 ("could not create GL context"). Allowing both APIs made GTK select GLES 3.2 (`api.gles=true`); mpv detected GLES 3.2 and rendered correctly. Use both allowed APIs (spec §6.2). |
| 5 | Appearance Snapshot acquisition outside Pearl shell (`selection`/`wire`); fallback | Open | |
| 6 | zig-gobject `Application` flags field for `HANDLES_COMMAND_LINE`; backend display-getter module/extern wiring | Resolved | `gio.ApplicationFlags.handles_command_line` compiles via `gtk.Application.new(..., .{ .handles_command_line = true })`. Backend getters wired through gobject modules `gdkwayland4.WaylandDisplay.getWlDisplay` and `gdkx114.X11Display.getXdisplay`; render context created and frames rendered on Wayland and X11 (`GDK_BACKEND=x11`). (Former `-Dsystem-core` sub-probe removed by the 2026-12-16 build-wiring amendment.) |
| 7 | `mpv_request_log_messages` min level string | Resolved | `/usr/include/mpv/client.h` documents valid levels as `no fatal error warn info v debug trace`; `"warn"` is valid and is used by `Player.init` (`src/player.zig`), which initializes successfully. |
| 8 | Overlay style tokens from libpearl (else onda-local CSS fallback) | Open | |
| 9 | MPRIS D-Bus binding (Phase 5) — no new thread zone | Open | |
| 10 | Settings storage convention (Phase 5) | Open | |
| 11 | Initial window-size cap + small-window layout metrics | Open | |
| 12 | Fractional-scale test setup + pass definition | Open | |
