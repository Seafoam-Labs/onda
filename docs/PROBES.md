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
| 1 | Renderer used by vo=libmpv on mpv 0.42 (gpu vs gpu-next); pin if needed | Open | |
| 2 | `epoxy_eglGetProcAddress` resolves every mpv-required proc; fallback if not | Open | |
| 3 | `mouse` command `mode` choices; VO-space coordinate mapping under fractional scale | Open | |
| 4 | GL API forcing (`gtk_gl_area_set_allowed_apis`) — desktop GL vs GLES requirement | Open | |
| 5 | Appearance Snapshot acquisition outside Pearl shell (`selection`/`wire`); fallback | Open | |
| 6 | zig-gobject `Application` flags field for `HANDLES_COMMAND_LINE`; backend display-getter module/extern wiring | In progress | Verified: `gio.ApplicationFlags` field is `handles_command_line`; `gtk.Application.new(..., .{ .handles_command_line = true })` compiles. Backend getters exist as gobject modules `gdkwayland4` (`WaylandDisplay.getWlDisplay`) and `gdkx114` (`X11Display.getXdisplay`); not yet exercised in-app. (Former `-Dsystem-core` dependency-option sub-probe removed by the 2026-12-16 build-wiring spec amendment.) |
| 7 | `mpv_request_log_messages` min level string | Resolved | `/usr/include/mpv/client.h` documents valid levels as `no fatal error warn info v debug trace`; `"warn"` is valid and is used by `Player.init` (`src/player.zig`). |
| 8 | Overlay style tokens from libpearl (else onda-local CSS fallback) | Open | |
| 9 | MPRIS D-Bus binding (Phase 5) — no new thread zone | Open | |
| 10 | Settings storage convention (Phase 5) | Open | |
| 11 | Initial window-size cap + small-window layout metrics | Open | |
| 12 | Fractional-scale test setup + pass definition | Open | |
