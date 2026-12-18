# onda review record

Sign-off record for specification and architecture reviews. This file does not
override `docs/IMPLEMENTATION_PLAN.md`; the specification is normative.

## libpearl 0.1.3 provider priority amendment — accepted December 18, 2026

- Reviewer: project maintainer
- Change: raise onda's overlay CSS provider from priority 602 to
  `GTK_STYLE_PROVIDER_PRIORITY_USER + 2` (802) to follow libpearl 0.1.3's
  priority contract (component `USER + 1` = 801, app sheet `USER + 2` = 802,
  layers `USER + 3` = 803). This restores translucent overlay panels and the
  settings sidebar/nav-button styling that libpearl component rules had
  overridden after the update. Settings nav buttons use the libpearl `flat`
  class and control-radius token.
- Sections updated: §9.1
- Diagram: unchanged

## libpearl dependency resolution amendment — accepted December 18, 2026

- Reviewer: project maintainer
- Change: consume libpearl through `build.zig.zon` path dependencies to the
  sibling `../libpearl` and `../libpearl/i18n` trees (dev/packaging links
  `/usr/share/zig/libpearl/` as `libpearl`), delegating module wiring to
  libpearl's own `build.zig`. Restore libpearl's `-Dsystem-core` option,
  defaulting to `true` for onda so plain builds link the installed shared
  `libpearl-1` core while `false` builds the core in-tree. Remove the
  `-Dlibpearl-prefix` host-path module construction. Supersedes the December
  16 build-wiring amendment.
- Sections updated: §3 item 1, §11.1, §11.2, §11.3, §12 Phase 1
- Diagram: unchanged (build wiring only)

## Phase 5 playlist append action amendment — accepted December 18, 2026

- Reviewer: project maintainer
- Change: keep Open/Ctrl+O/chooser as playlist replacement, and add an Add
  button in the playlist panel header that opens the multi-select chooser in
  append mode. Selected files append in order; the first uses `loadfile
  append+play` so it starts only when nothing is playing, and the rest use
  `append`. The pending queue carries the load action so pre-readiness
  enqueuing preserves replace/append/append+play.
- Sections updated: §3 item 9, §9.3, §12 Phase 5
- Diagram: unchanged

## Phase 5 theming support amendment — accepted December 18, 2026

- Reviewer: project maintainer
- Change: complete the deferred §9.5 appearance work by following Pearl's
  published committed palette (`$XDG_RUNTIME_DIR/pearl/appearance.json`) and
  portal `org.freedesktop.appearance` (`color-scheme`, `reduced-motion`) live,
  applying custom palettes with the `pearl-custom` scope and
  `pearl-reduced-motion`; GTK `prefer-dark` remains the fallback when either
  source is unavailable or invalid. No settings-socket identity client is added.
- Sections updated: §9.5, §12 Phase 5
- Diagram: Controller node includes the theming observer

## Phase 5 preferences entry-point amendment — accepted December 18, 2026

- Reviewer: project maintainer
- Change: expose preferences through a floating circular settings button at the
  top left, outside the control bar (`pearl-emblem-system-symbolic`, localized
  “Preferences” tooltip), in addition to the reserved `Ctrl+,` shortcut.
  Preferences render as an in-window overlay panel with playlist-style
  slide/fade transitions rather than a separate modal window.
- Sections updated: §9.1
- Diagram: unchanged

## Phase 5 probe resolutions — accepted December 18, 2026

- Reviewer: project maintainer
- Change: resolve probes 9 and 10. Use GDBus through the existing pinned
  `gio2`/`glib2` bindings without libdbus/sd-bus or a new event loop/thread zone;
  MPRIS bus name is `org.mpris.MediaPlayer2.onda` for the single-instance app.
  Onda settings use `$XDG_CONFIG_HOME/onda/preferences.json` with
  `last-good.json`, following Pearl's versioned typed JSON, validation,
  atomic-save, and last-known-good convention without touching Pearl shell's
  `pearl/preferences.json`.
- Sections updated: §12 Phase 5, §13 (pruned resolved probes 9 and 10)
- Diagram: updated MPRIS node to remove `[PROBE]` and record GDBus via GIO

## Phase 4 seek-toast amendment — accepted December 18, 2026

- Reviewer: project maintainer
- Change: remove the redundant seek feedback toast (both seekbar-release and
  external mpv seek paths). The seekbar and elapsed/remaining time labels are
  the single position display; keep toasts for volume/mute/pause/speed/track
  changes and error reporting.
- Sections updated: §5.7 (`MPV_EVENT_SEEK` action now seeking state/latch),
  §9.4 (remove seek from feedback-toast list and state that seek position is
  shown by the seekbar/time labels only)
- Diagram: unchanged (still lists generic feedback toasts)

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

## Phase 1 probe wrap-up and teardown findings — accepted December 17, 2026

- Reviewer: project maintainer
- Change: record resolved probes and evidence (appearance Snapshot fallback,
  no libpearl overlay tokens and provider-priority conflict, fractional-scale
  viewport verification, hwdec nvdec interop); prune resolved probes from §13
  while retaining numbering. Note `GTK_STYLE_PROVIDER_PRIORITY_APPLICATION` is
  600, below libpearl's component provider 601.
- Sections updated: §6.4, §6.6, §9.1, §9.5, §13; diagram L node update
- Probes updated: 3 note, 5, 8, 12 resolved; hwdec evidence in progress log

## Phase 2 GLib scheduling amendment — accepted December 17, 2026

- Reviewer: project maintainer
- Change: replace `g_main_context_invoke` with `g_idle_add` for mpv wakeup,
  drain re-arm, and render-update scheduling. `g_main_context_invoke` can call
  inline on the calling mpv thread or acquire the default main context before
  `g_application_run` owns it, causing a startup race and violating the
  main-thread-only rule; `g_idle_add` always attaches an idle source. Document
  explicit source removal with `g_source_remove_by_user_data`.
- Sections updated: §8.1–§8.4
- Diagram: unchanged (`coalesced wakeup, bounded drain` and render/update
  callback edges already generic)

## Phase 2 ontop ceiling amendment — accepted December 17, 2026

- Reviewer: project maintainer
- Change: drop the X11-specific `ontop` bridge and make `ontop` an accepted
  no-op ceiling on all backends. GTK4 removed keep-above; Pearl/Devario target
  Wayland, and onda adds no backend-specific X11/EWMH path (X11 compatibility
  otherwise remains intact). Remove the `ontop` observer/bridge entry from the
  contract and delete the X11 helper/link.
- Sections updated: §5.3, §7.5, §7.6; also pruned resolved probe 3
  (`mouse` mode/coordinate mapping, evidence in `docs/PROBES.md`) from the §13
  open-task list while retaining numbering
- Diagram: updated property-bridge edge (ontop listed as ceiling)

## Phase 2 playback stability criterion amendment — accepted December 17, 2026

- Reviewer: project maintainer
- Change: remove the fixed-duration long-session soak threshold from Phase 2
  acceptance; retain responsiveness, no freeze/hang, bounded memory, and no
  `QUEUE_OVERFLOW` spam criteria. Multiple 6–8 minute maintainer playback
  sessions completed successfully and are recorded in `docs/PROGRESS.md`.
- Sections updated: §12 Phase 2
- Diagram: unchanged

## Phase 3 fullscreen button and overlay styling amendment — accepted December 17, 2026

- Reviewer: project maintainer
- Change: add the GUI fullscreen button to the control bar (standard
  `view-fullscreen-symbolic`/`view-restore-symbolic` glyphs because libpearl
  0.1.1 has no fullscreen icon); formalize the onda-local overlay CSS provider
  at priority 602, above libpearl's component provider 601, for readable
  floating controls over video.
- Sections updated: §9.1, §12 Phase 3
- Diagram: updated control-bar description (fullscreen button)

## Phase 3 keyboard routing amendment — accepted December 17, 2026

- Reviewer: project maintainer
- Change: forward keyboard events to mpv regardless of which GTK control widget
  has focus; reserve only `Tab`/`Shift+Tab` for GTK focus traversal. Pointer
  routing remains bounded by the video surface/control-bar hit areas. This
  keeps playback/navigation bindings such as `LEFT`/`RIGHT` working after
  clicking a transport control.
- Sections updated: §1.2, §3 item 8, §7.2, §7.4
- Diagram: updated input node and forwarding edge

## Phase 3 seekbar refresh amendment — accepted December 17, 2026

- Reviewer: project maintainer
- Change: lower the seekbar `time-pos` publish throttle from 100 ms (~10 Hz)
  to 50 ms (~20 Hz) and poll pending updates every 16 ms instead of 100 ms.
  This reduces visible seekbar lag during sustained keyboard seeking while
  keeping UI updates cached and below per-frame cadence.
- Sections updated: §3 item 7, §9.2
- Diagram: unchanged

## CLI --config-dir test override amendment — accepted December 18, 2026

- Reviewer: project maintainer
- Change: add `--config-dir=DIR`, parsed before GTK initialization and exported
  as `XDG_CONFIG_HOME` for the current process only (resolved against the
  process cwd), so appearance and config-dependent tests can use a temporary
  config directory without touching user configuration. Empty or unresolvable
  values fail with an error and nonzero exit; `--` ends option parsing and the
  recognized option is not reported as unknown.
- Sections updated: §10.2
- Diagram: updated Bootstrap node (`--config-dir` override)

## Adding entries

Record each deliberate specification or architecture change with the reviewer,
date, summary of accepted decisions, affected spec sections, and any diagram or
probe updates.
