# onda review record

Sign-off record for specification and architecture reviews. This file does not
override `docs/IMPLEMENTATION_PLAN.md`; the specification is normative.

## Window buttons amendment: proposed December 27, 2026

- Reviewer: pending
- Change: a compositor can ask every app to leave out its window buttons, but has
  no way to except one app. `interface.window_buttons` shows Onda's buttons there
  anyway. It is off by default, and its switch is hidden under other compositors.
- Sections updated: §3 item 16, §9.1
- Diagram: unchanged

## Settings layout amendment: proposed December 27, 2026

- Reviewer: pending
- Change: the settings screen takes the layout of Pearl's own settings and covers
  the whole window, with its own back and Close buttons instead of the player's top
  bar. The opacity slider previews in two small pictures, the player and settings.
  The pages and what they store stay the same.
- Sections updated: §9.1
- Diagram: unchanged

## Top bar over the video amendment: proposed December 27, 2026

- Reviewer: pending
- Change: the windowed titlebar and its fullscreen copy become one top bar over
  the video that hides with the control strip, so the video fills the window and
  the bar follows Controls opacity everywhere. Bars that never hide sit above and
  below the video instead. Dragging the video moves the window, as in mpv, because
  the bar is not always there to drag.
- Sections updated: §7.2, §7.6, §9.1, §12 Phase 5
- Diagram: updated input node

## Video offload amendment: proposed December 27, 2026

- Reviewer: pending
- Change: the video sits in a `GtkGraphicsOffload`, so the compositor can show it
  without GTK drawing it again. It is on only at 100 percent Controls opacity,
  because compositors may blend translucent controls differently from GTK.
- Sections updated: §9.1
- Diagram: unchanged

## Hardware decoding default amendment: proposed December 27, 2026

- Reviewer: pending
- Change: Onda starts with `hwdec=auto-safe` instead of libmpv's `no`. It is set
  before `mpv_initialize` and not re-applied, so `mpv.conf` and Preferences can
  change it. mpv keeps hardware decoding off by default for reliability: some
  driver and codec combinations misbehave, and CPU video filters do not work on
  hardware-decoded video.
- Sections updated: §1.1, §2, §5.1, §6.6, §12 Phase 1, §14
- Diagram: updated mpv core node

## Compositor decorations amendment: proposed December 27, 2026

- Reviewer: pending
- Change: Onda drew window buttons even when the compositor asked for none,
  because GTK ignores that request for a window with a custom titlebar. The top
  bar now becomes window content without window controls in that case. Aqueous
  asks for it only with `force_ssd`, and then draws no title bar for GTK windows,
  so Close is left to its shortcut. A compositor that draws one, such as KWin,
  shows it above the top bar.
- Sections updated: §9.1
- Diagram: unchanged

## Controls opacity amendment: proposed December 27, 2026

- Reviewer: pending
- Change: `interface.controls_opacity` lets the video show through the control
  strip, the playlist panel and the fullscreen top bar, down to 0 percent.
  Surfaces with more text, such as settings and menus, stay halfway to solid. A
  soft shadow keeps text and icons readable at low values. The default of 100
  percent keeps everything solid. A picture of the player below the slider shows
  the value before it is saved.
- Sections updated: §3 item 16, §9.1
- Diagram: unchanged

## Waterline layout amendment: proposed December 26, 2026

- Reviewer: pending
- Change: the floating control card becomes a solid strip whose top edge is the
  seek line, the top bar shows the media title instead of the brand, an idle
  window shows a welcome screen instead of black, and the playlist becomes a
  drawer without its own Close button. The played part of the line ripples
  during playback unless `interface.seek_wave` is off. Text subtitles move above
  the strip while it is visible. New glyphs come from libpearl, so this needs a
  libpearl release that has them.
- Sections updated: §3 item 16, §9.1, §12 Phase 3
- Diagram: updated interface node

## Keyboard button activation amendment — proposed December 24, 2026

- Reviewer: pending
- Change: `Enter` and `Space` press a player button reached with `Tab` instead
  of going to mpv, so the buttons work without a pointer. A click ends this
  until the next `Tab`, which keeps `SPACE` working after clicking a control.
- Sections updated: §1.2, §3 item 8, §7.2, §7.4
- Diagram: updated input node and forwarding edge

## MPV config isolation amendment — accepted December 24, 2026

- Reviewer: project maintainer
- Change: mpv configuration is loaded from
  `$XDG_CONFIG_HOME/onda/mpv` only via `config-dir`; global `/etc/mpv`,
  `~/.config/mpv`, and `MPV_HOME` are ignored. `config=yes` remains so
  Onda-scoped `mpv.conf`, `input.conf`, and scripts are available. The
  non-`config-dir` §5.1 overrides are applied before `mpv_initialize` and
  re-applied as properties afterward, so scoped config cannot override the
  embedding or presentation contract. `config-dir` is reserved from
  Settings → Advanced and preferences files.
- Sections updated: §1, §1.1, §2, §3, §5.1, §6.1, §7.4, §9.1, §10.2, §14
- Diagram: updated config/scoping labels and the player startup edge

## Environment pins and version option amendment — accepted December 22, 2026

- Reviewer: project maintainer
- Change: §2 now records the verified GTK **4.24.1** and GLib **2.91.0**
  environment instead of 4.24.2/2.90.2. §11.2 documents the existing
  `-Dversion` build option: it defaults to `build.zig.zon` and the Devario
  PKGBUILDs pass `-Dversion="$pkgver"` for package builds.
- Sections updated: §2, §11.2
- Diagram: unchanged

## MPRIS stop playlist retention amendment — accepted December 22, 2026

- Reviewer: project maintainer
- Change: GUI and MPRIS Stop now issue `stop keep-playlist`, retain the last
  active playlist entry, and let MPRIS Play restart that entry. This satisfies
  MPRIS 2.2's Play-after-Stop requirement while keeping mpv as the playlist and
  playback owner. The published-palette decision was resolved by following
  §9.5: invalid, oversized, or unreadable palette files fall back to stock
  Pearl, so no specification change was needed for appearance.
- Sections updated: §5.2, §12 Phase 5
- Diagram: unchanged

## Probe 11 resolution — accepted December 21, 2026

- Reviewer: project maintainer
- Change: resolve probe 11 after a manual Aqueous floating-mode resize through
  the small-window range; the GTK top bar, control bar and content remained
  laid out and usable with no clipping or crash. The initial 1280×720
  aspect-preserving cap remains covered by `src/controller/window_sizing.zig`
  unit tests. Remove probe 11 from the open verification list.
- Sections updated: §13
- Diagram: unchanged

## Phase 5 top bar and dedicated settings screen amendment — accepted December 18, 2026

- Reviewer: project maintainer
- Change: supersede the floating top-left Preferences entry point and overlay
  panel with a solid `GtkHeaderBar` top bar in windowed mode (native titlebar
  carrying the `onda` brand plus Open, Playlist, and Preferences actions) and a
  matching in-window overlay `GtkHeaderBar` in fullscreen without window
  controls that follows controls visibility. Settings becomes a dedicated
  full-content screen below the top bar with a `Player` (Playback, Video,
  Audio, Subtitles) / `Application` (Interface, Advanced) sidebar, page header,
  scrollable content, and persistent error/Cancel/Save footer.
- Settings opens from the top-bar toggle or `Ctrl+,` (toggles closed), reloads
  saved overrides over mpv effective values, pauses active playback with
  `set pause yes` and resumes only if settings paused it, discards edits on
  Cancel, hides controls and playlist, pins the fullscreen top bar, holds the
  cursor visible, and returns focus to the video on close. While settings is
  open keyboard events stay with GTK widgets for text entry and focus
  navigation; opening releases held forwarded keys, Escape closes the screen,
  and reserved `Ctrl+O`/`Ctrl+Q` still apply. Bottom-bar and fullscreen top-bar
  visibility follow the Interface `controls_hide` preference
  (`always`/`fullscreen_only`/`never`).
- Sections updated: §1.2, §3 item 8, §7.2, §7.3, §7.4, §9.1, §12 Phase 5
- Diagram: updated Interface, Input and Bootstrap nodes plus settings/user
  action edges

## Phase 5 settings schema v2 and six-page options amendment — accepted December 18, 2026

- Reviewer: project maintainer
- Change: extend `preferences.json` to strict schema v2 with optional typed
  `playback`, `video`, `audio`, `subtitles`, and `interface` sections alongside
  raw `mpv_options`; v1 files migrate automatically preserving `mpv_options`;
  validation rejects invalid values, duplicates, reserved options and
  typed-vs-Advanced conflicts (UI errors name the conflicting/duplicate option);
  defaults are omitted, saves are atomic, and `last-good.json`/defaults recovery
  is preserved.
- Player settings are explicit overrides over mpv's effective values and
  `mpv.conf`: untouched controls are not persisted, non-toggle controls
  (dropdowns, sliders, spin buttons, text) have reset/clear-override actions
  restoring catalog defaults, unrecognized effective choices display as
  `Current mpv value (...)` and are preserved unless changed, and empty
  language-list text is an explicit override distinct from Reset. Save applies
  changed runtime-capable options, restores cleared typed defaults, skips
  unchanged Advanced options, reports restart-required/removed options via the
  save toast, and reports rejected options in the footer error line. Advanced
  rows reload on open and support add/remove up to the schema limit.
- Six pages are implemented with standard mpv options: Playback (`keep-open`,
  `keep-open-pause`, `pause`, `shuffle`, `hr-seek`), Video (`hwdec`,
  `deinterlace`, `video-rotate`, `interpolation`, brightness/contrast/gamma/
  saturation/hue), Audio (`alang`, `audio-pitch-correction`,
  `audio-normalize-downmix`, `audio-delay`, `audio-channels`, `volume-max`),
  Subtitles (`sub-auto`, `slang`, `embeddedfonts`, `sub-font-size`, `sub-pos`,
  `sub-delay`), Interface (theme modes, bottom-bar visibility, Start fullscreen,
  cursor auto-hide), and Advanced (extra `mpv_options`).
- Align the §5.3 property observer table with the implemented observer set:
  add `metadata`, `loop-file`, `loop-playlist`, `shuffle`, `cursor-autohide`,
  and `cursor-autohide-fs-only`; remove stale unobserved entries
  (`chapter-list`, `chapter`, `hwdec-current`, `width`/`height`,
  `demuxer-cache-state`).
- Sections updated: §3 item 16, §5.3, §9.1, §12 Phase 5, §12.4
- Diagram: updated Controller node (effective settings/preferences schema v2)
  and UI/controller settings edges

## Phase 5 interface preferences and theme modes amendment — accepted December 18, 2026

- Reviewer: project maintainer
- Change: add Interface app preferences `theme` (`follow_pearl` default,
  `light`, `dark`, `native_gtk`) and `controls_hide` (`always` default,
  `fullscreen_only`, `never`), plus mpv-backed overrides `cursor-autohide`
  (`no`/1s/2s/3s/5s), `cursor-autohide-fs-only`, and `fullscreen` (Start
  fullscreen). Theme modes match Phyto/Dome: Follow Pearl uses the published
  palette/portal with GTK prefer-dark fallback; Light/Dark force stock Pearl
  palettes and ignore published/portal color-scheme; System GTK theme
  (`native_gtk`) selects the GTK variant for onda-local overlay CSS variables
  and calls `Style.setWidgets(false)` so stock GTK controls follow the desktop
  theme. Reduced motion continues to follow the portal in every mode, and
  theme/interface changes apply live after Save.
- Sections updated: §2 (libpearl 0.1.3), §9.1, §9.5, §12 Phase 5, §15
  (`Style.setWidgets`)
- Diagram: updated libpearl node (0.1.3 provider priorities), Controller theme
  modes/effective settings, and Interface settings description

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
