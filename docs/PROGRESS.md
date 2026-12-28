# onda implementation progress

Dated evidence log, newest entries first. Record only what was actually built,
measured, or verified. Include files and commands, observed results, and any
checks not run with the reason. The normative specification is
[`IMPLEMENTATION_PLAN.md`](IMPLEMENTATION_PLAN.md).

## Brazilian Portuguese translation and autonyms, December 28, 2026

- `po/pt_BR.po`: completed the Brazilian Portuguese catalog in two review
  batches, with the `pt_BR` header, `X-Language-Name: Português (Brasil)` and
  `Plural-Forms: nplurals=2; plural=(n > 1);`. All messages are translated;
  the theme description clarifies that the system GTK theme uses the active
  GTK theme's colors.
- Language selector autonyms: `English` is kept untranslated in the language
  dropdown like other language names. Removed the now-unused `English`
  message from `po/onda.pot` and `po/pt_BR.po`; template and catalog have 253
  messages.
- Packaging: no PKGBUILD changes are required. `zig build install` compiles
  `po/*.po` through `tools/i18n.zig` and installs
  `share/locale/pt_BR/LC_MESSAGES/onda.mo`; `zig build test` already runs
  `check-translations`. A clean `git archive` build installed the `.mo` file.
  `shelly build --review-only` reported no findings for `onda` and only the
  pre-existing dynamic `pkgver()` warning for `onda-nightly`.
- Checks actually run:
  - `zig build check-translations`: pass.
  - `msgfmt --check --statistics --output-file=/dev/null po/pt_BR.po`: 253
    translated, 0 untranslated.
  - `zig fmt --check build.zig src tools`: clean.
  - `zig build test`: pass.
  - `git diff --check`: clean.
- Not run: live GUI visual check of the translated language selector/restart
  flow.

## Interface language selector, December 27, 2026

- `src/controller/preferences.zig`, `src/controller/settings.zig`: added
  `interface.language` (locale code, omitted for system default) in schema v4.
  Files without a language still serialize as v2/v3; invalid codes are rejected.
- `src/bootstrap/i18n.zig`: added `initWithLanguage` for the saved startup
  choice and `discoverLanguages`, which lists System default, English and
  installed `onda.mo` catalogs from the XDG data dirs. Labels use
  `X-Language-Name` from the catalog header and fall back to the locale code.
  `src/app.zig` applies the saved language before building the UI;
  `po/onda.pot` and `po/README.md` document the header field, and the extractor
  also sees bare `tr` calls used inside `i18n.zig`.
- `src/ui/settings_screen.zig`: Language dropdown on the Interface page. Saving
  a different selection marks that a restart is needed and the existing save
  toast reports it; the UI is not retranslated live.
- Checks actually run:
  - `zig build test -Doptimize=safe -Dsystem-core=false -Dcpu=baseline
    --summary all`: pass (142 app tests and 5 tool tests).
  - `zig build check-translations`: pass.
  - `zig fmt --check build.zig src tools`: clean; `git diff --check`: clean.
  - Startup with a temporary `po/de.po`, a saved `interface.language = "de"`
    preference and `LANGUAGE=en`: `onda --help` printed the translated German
    help and exited 0. Temporary catalog removed.
- Not run: live GUI visual check of the dropdown and restart flow.

## Translation catalogs, December 27, 2026

Adds the gettext catalog structure behind the existing libpearl-i18n runtime
(§3.15), shipping English source strings as the fallback.

- `po/onda.pot`: generated template with all 250 user-facing messages from
  `i18n.tr` and `i18n.format` calls, plus `po/README.md` for the translator
  workflow. New languages are added as `po/<locale>.po`; the Brazilian
  Portuguese catalog followed.
- `tools/i18n.zig`: pure-Zig extraction, validation and PO-to-MO compiler (no
  GNU gettext build dependency). `extract` scans `src/` and preserves the
  template header; `check` verifies the template is current and every catalog
  has known message ids and compatible placeholders; `compile` parses PO
  headers, singular/plural messages and fuzzy flags, validates placeholders with
  libpearl-i18n, and writes GNU MO files verified with libpearl-i18n's catalog
  parser.
- `build.zig`: `zig build extract-translations` and
  `zig build check-translations`; `zig build test` runs the template check and
  the tool tests. Any `po/<locale>.po` found is compiled to MO and installed as
  `share/locale/<locale>/LC_MESSAGES/onda.mo`, matching the runtime search paths
  in `src/bootstrap/i18n.zig`. `build.zig.zon` package paths include `po` and
  `tools`; CI formatting covers `tools`.
- `src/bootstrap/i18n.zig`: added `render` for templates already passed through
  `i18n.tr`; `src/app.zig` and `src/main.zig` were adjusted so every
  translatable key appears as a literal argument of `i18n.tr`/`i18n.format` and
  is visible to the extractor.
- Checks actually run:
  - `zig build extract-translations`: generated `po/onda.pot` with 250
    messages; `msgfmt --check --output-file=/dev/null po/onda.pot` passed with
    only standard untranslated-template header warnings.
  - `zig build check-translations`: pass.
  - `zig build test --summary all`: pass, **145/145** (140 app + 5 tool tests).
  - `zig fmt --check build.zig src tools`: clean.
  - Build/install with a temporary `po/de.po`: installed
    `share/locale/de/LC_MESSAGES/onda.mo`, readable with `msgunfmt`; running
    `LANGUAGE=de XDG_DATA_DIRS=<prefix>/share <prefix>/bin/onda --help` printed
    the translated German help and exited 0. Temporary catalog and prefix were
    removed.
- Not run at this scaffolding stage: live GUI string translation.

## libpearl 0.1.5 requirement, December 27, 2026

- Both Devario recipes now require `libpearl>=0.1.5`, the release with the
  player icons from [libpearl#11](https://github.com/Seafoam-Labs/libpearl/pull/11).
- Checks actually run: `bash -n` on both PKGBUILDs and `git diff --check`.

## Window buttons, December 27, 2026

Implements the proposed Window buttons amendment (§3, §9.1), which still needs
review.

- `interface.window_buttons` in the settings schema, preferences file and Interface
  page; off by default. A file that turns it on is written as schema v3.
- `src/app.zig`, `src/ui/window_controls.zig`: the top bar shows the buttons the
  compositor supports, except in fullscreen.
- Checks actually run: unit tests; headless with `force_ssd`, off and on through
  Settings, and without it, where the switch is not offered.
- Not run: KWin, GNOME.

## Settings layout, December 27, 2026

Implements the proposed Settings layout amendment (§9.1), which still needs review.

- `src/ui/settings_screen.zig`, `src/ui/overlay_style.zig`: sidebar and page panel
  after Pearl's settings, with a fixed page header, a Close button, and margins
  that shrink with the window. The cursor settings share a card with the window and
  controls.
- `src/ui/opacity_sample.zig`: draws the player and settings at full size and
  scales them down, side by side or stacked in a narrow window.
- Checks actually run: unit tests; headless in light and dark at 0, 20, 60 and 100
  percent opacity, from 620x760 to 1918x1046, windowed, fullscreen and floating;
  the slider changes only the pictures until Save; Close, Cancel, Save, Escape and
  the back button; dragging the window by both headers; the playlist returns
  after closing. The Interface page fits at 1918x1046 without scrolling.
- Not run: screen reader, high contrast, touch.

## Top bar over the video, December 27, 2026

Implements the proposed Top bar over the video amendment (§7.2, §9.1), which still
needs review.

- `src/ui/top_bar.zig`, `src/app.zig`: one bar replaces the titlebar and its
  fullscreen copy. It hides with the control strip.
- Bars that never hide are solid and the video sits between them. The window size
  then includes them; otherwise it is the size of the video.
- `src/ui/input.zig`: dragging the video moves the window, unless it is fullscreen
  or mpv's `window-dragging` is off.
- `src/ui/playlist_panel.zig`: the panel ends at both translucent bars.
- Checks actually run: unit tests; headless in light and dark, windowed,
  fullscreen and floating, with hidden, shown and permanent bars, the playlist,
  settings and Stop, with and without `force_ssd`; window sizes for a 720p video;
  dragging, `window-dragging=no`, and clicks bound to pause before and after a
  drag.
- Not run: KWin, GNOME, X11, touch.

## Video through the compositor, December 27, 2026

Implements the proposed Video offload amendment (§9.1), which still needs review.

- `src/app.zig` puts the video in a `GtkGraphicsOffload`, so the compositor can
  show it without GTK drawing it again. It is on only while Controls opacity is
  100, because compositors may blend translucent controls differently from GTK.
- Measured on an Intel GPU at 1080p24, player plus compositor, in million GPU
  cycles per second, good to about 20%: 108 to 71 with the controls hidden, 141
  to 64 with them visible.
- Checks actually run: unit tests; headless at 40 and 100 percent opacity, Stop,
  Play, fullscreen and software rendering; by hand on Umbriel 1.1.0, no flicker.
- Not run: NVIDIA, AMD, fractional scaling, other compositors.

## Hardware decoding by default, December 27, 2026

Implements the proposed Hardware decoding default amendment, which still needs
review.

- Onda starts mpv with `hwdec=auto-safe` (`option_defaults` in
  `src/player/player.zig`, spec §5.1). `mpv.conf` and Preferences still win.
- Measured on an Intel GPU with VA-API, CPU in percent of one core: 1080p60
  H.264 61 to 14, 4K60 HEVC 10-bit 181 to 17.
- Checks actually run: unit tests; headless on the Intel GPU, `hwdec-current` is
  `vaapi` by default and `no` with Off in `mpv.conf`, in a saved preference, after
  Ctrl+H, and after saving Off while playing.
- Not run: NVIDIA and AMD.

## Playlist track changes, December 27, 2026

- mpv sends the whole playlist again on every track change, and the panel
  rebuilt every row for it. `src/ui/playlist_panel.zig` keeps the rows when the
  entries are the same and only moves the marker. A reorder or a changed title
  still rebuilds all rows.
- Measured with 1000 files: about 150 to 30 ms of main-thread time per track
  change.
- Checks actually run: unit tests; headless with four files: next, previous,
  reorder, click and remove show the right rows and marker.

## Compositor decorations, December 27, 2026

Implements the proposed Compositor decorations amendment (§9.1), which still
needs review.

- `src/ui/window_controls.zig`: `compositorDecorates` realizes a plain window and
  reads whether GTK gave it a title bar. GTK 4.24.2 keeps the default mode of
  `org_kde_kwin_server_decoration_manager` private.
- `src/app.zig`, `src/ui/top_bar.zig`: in that case the top bar is the first row
  of the window, without window buttons, and is hidden in fullscreen.
- Startup to the main window in a headless session on an Intel GPU, three runs
  each: 114 to 120 ms with the check, 93 to 113 ms without.
- Checks actually run: unit tests; headless, unchanged by default, and with
  `force_ssd` no window buttons, while the playlist, settings and Stop work,
  windowed and in fullscreen.
- Not run: KWin, moving the window by the embedded top bar.

## Controls opacity, December 27, 2026

Implements the proposed Controls opacity amendment (§3, §9.1), which still needs
review.

- `interface.controls_opacity` (0 to 100 percent, default 100) in the settings
  schema and preferences file, with a slider on the Interface page. A file with
  a value below 100 is written as schema v3.
- `src/ui/overlay_style.zig` publishes the value as CSS variables, so every
  see-through surface follows one setting. Surfaces with more text use a value
  halfway to solid.
- `src/ui/seek_line.zig`, `src/ui/welcome.zig`: draw the control strip at that
  opacity. The seek line, text and buttons stay solid and get a shadow below 60%.
- `src/ui/playlist_panel.zig`: the panel ends above a translucent strip.
- `src/ui/opacity_sample.zig`: the player over a stand-in picture, below the
  slider, shows the unsaved opacity. The player changes on Save.
- Slider values are right-aligned on every settings page, and the slider track no
  longer has the card's color.
- Checks actually run: unit tests; headless in light and dark at 0, 20 and 100
  percent, windowed and fullscreen, with the playlist, hidden controls, settings,
  Stop and Play; the slider followed by Cancel and Save; a start from a saved 20%.
- Not run: System GTK theme mode, high contrast, touch, GTK before 4.22.

## CI dependency downloads, December 27, 2026

- `.github/actions/build-test` keeps `zig-pkg` between runs, keyed on
  `build.zig.zon`, and fetches dependencies in their own step with three tries.
  Codeberg, which hosts a dependency of `translate_c`, times out at times.
- Checks actually run: a build without network from a filled `zig-pkg`; both CI
  jobs, one of them from the saved copy.

## Waterline layout, December 26, 2026

Implements the proposed Waterline amendment (§9.1), which still needs review.

- `src/ui/seek_line.zig`, `src/controller/waterline.zig`: draw the control strip,
  the seek line and its wave. The line is filled as a thin band, which costs
  cairo less than stroking the same curve.
- `src/ui/control_bar.zig`: full-width strip with the `GtkScale` as a transparent
  input layer, elapsed and total time, and a narrow layout without Stop and the
  volume slider. Dragging the seekbar follows the pointer: the claimed press kept
  motion events from the hover controller, so only clicks worked.
- `src/ui/welcome.zig`: idle screen with the app icon's wave and Open files.
- `src/ui/top_bar.zig`, `src/app.zig`: the media title replaces the brand, and the
  window title follows it. Stop no longer shows an audio track toast.
- `src/app.zig`: `sub-margin-y-offset` keeps text subtitles above the visible
  strip. It is set only once playback has started: mpv redraws for it, which
  holds up the first frame while the window is not drawing yet.
- `src/ui/playlist_panel.zig`: drawer layout, playing marker, row actions on hover
  or focus.
- `src/ui/overlay_style.zig`: window buttons lose Onda's square hover behind
  libpearl's round one.
- `interface.seek_wave` in the settings schema, preferences file and Interface
  page; on by default. A file that turns it off is written as schema v3, which
  0.1.1 leaves alone instead of resetting.
- Checks actually run:
  - `zig build test -Doptimize=safe -Dsystem-core=false`: pass;
    `zig fmt --check build.zig src`: clean.
  - Headless Aqueous session, dark and light: launch, playback, seek hover, click
    and drag, pause, Stop and Play, audio menu, playlist, fullscreen, hidden
    controls, failed file, a narrow tile, a 12 hour file, `Tab` through the launch
    screen past the hide delay, removing a row, the wave on and off through
    Settings, and the wave held still by a test portal that reports reduced
    motion.
  - Headless: text subtitles with shown and hidden controls, and in the next file.
  - CPU for audio only on an Intel GPU, at 80% of the track with the controls
    visible: 15% of one core with the wave, 4% without.
  - Desktop session with hardware rendering: works.
- Not run: touch input, screen reader, high contrast. The new icons are not
  in a libpearl release yet; the build used a libpearl branch that has them.

## Keyboard access to player buttons, December 24, 2026

- `src/ui/control_bar.zig`: the seek slider clears can-focus instead of
  focusable. An unfocusable `GtkScale` still claimed focus, so `Tab` never left
  the video.
- `src/ui/input.zig`: `Enter` and `Space` press a button reached with `Tab`
  (§7.2). A click returns them to mpv, and buttons in hidden overlays are
  ignored.
- Checks actually run:
  - `zig build` and `zig build test` with `-Doptimize=safe
    -Dsystem-core=false`: pass, **128/128**; `zig fmt --check src`: clean.
  - Headless Aqueous session with software rendering: `Tab` through the control
    bar, top bar and playlist; Stop, Pause, fullscreen, track menu, settings and
    playlist close from the keyboard; `SPACE` after clicking a button, on the
    volume slider, with hidden controls and after closing the playlist; seek
    click.
- Not run: hardware rendering, screen reader.

## CI on Devario and Arch, December 24, 2026

- `.github/workflows/ci.yml` checks pull requests and `main` in a Devario and an
  Arch container, using the packaged libpearl from the `devario-core` and
  `seafoam-labs` repositories.
- `.github/actions/build-test` holds the shared steps: Zig version, formatting,
  build and unit tests with the Devario recipe's options, desktop entry and
  metainfo validation.
- The Devario job installs `libatomic` itself: a packaged dependency loads it
  without declaring it, and the unit tests could not start without it.
- Checks actually run: both jobs on the pull request.

## Playback, theme and settings fixes, December 24, 2026

- `src/ui/targetable.zig`: can-target patches hold a widget reference, because
  track menu rows can be destroyed before the restore. This crashed after a
  fullscreen toggle, a file change and quit.
- `src/app.zig`: Play/Pause and MPRIS PlayPause restart the retained entry when
  idle, as MPRIS Play does, and clear a pause left from before Stop.
- `src/controller/theme_observer.zig`: portal values unwrap through nested
  variants; `Settings.Read` nests its value twice, so dark was ignored at
  startup.
- `src/main.zig`: startup failures return a non-zero exit status.
- `src/ui/settings_screen.zig`: a save error no longer pushes the footer out of
  view.
- `src/controller/preferences.zig`: Save refuses to overwrite preferences with a
  newer schema version.
- Checks actually run:
  - `zig build` and `zig build test` with `-Doptimize=safe
    -Dsystem-core=false`: pass, **127/127**; `zig fmt --check src`: clean.
  - Headless Aqueous session with software rendering, against the previous
    build: crash sequence, Stop then Play, startup theme, exit status and
    refused saves.
- Not run: hardware rendering.

## MPV config isolation, December 24, 2026

- `src/controller/preferences.zig`: `Paths` now owns
  `$XDG_CONFIG_HOME/onda/mpv` as `mpv_config`; allocation/free follows the
  preference paths.
- `src/player/player.zig`: sets `config-dir` before `mpv_initialize`, reserves
  `config-dir` from extra options, and re-applies all §5.1 overrides via
  `mpv_set_property_string` immediately after initialization. Global mpv
  configuration and `MPV_HOME` are ignored; Onda-scoped config remains
  available.
- `src/app.zig`: passes the app-owned mpv directory into `Player.init`.
- Spec/docs: §1, §1.1, §2, §3, §5.1, §6.1, §7.4, §9.1, §10.2, and §14
  updated; REVIEW amended; `docs/ONDA.mmd` labels and startup edge updated.
- Headless libmpv probes confirmed:
  - a global `mpv.conf` with `vo=gpu-next` overrides pre-init `vo=libmpv`;
  - `config-dir` pointing at an Onda-owned directory ignores that global config;
  - all seven non-`config-dir` §5.1 options accept
    `mpv_set_property_string` after initialization and report the Onda value
    afterward.
- Checks actually run:
  - `zig build test -Dversion=0.1.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass, **125/125**.
  - `zig build -Dversion=0.1.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass.
  - `zig fmt --check build.zig src`: clean.
  - `git diff --check`: clean.
- Not run: live GUI verification with a global `mpv.conf` and with an
  Onda-scoped `mpv.conf`/`input.conf`; left for the manual smoke pass.

## Spec alignment: environment pins and version option, December 22, 2026

- §2 now records the installed GTK **4.24.1** and GLib **2.91.0** versions
  (previously 4.24.2/2.90.2), matching `pkg-config`.
- §11.2 now documents the existing `-Dversion` build option: it defaults to
  `build.zig.zon` and is passed by both Devario PKGBUILDs as
  `-Dversion="$pkgver"`.
- REVIEW records the specification amendment.
- Checks actually run:
  - `pkg-config --modversion gtk4 glib-2.0`: `4.24.1` / `2.91.0`.
  - `zig build --help`: lists `-Dversion=[string] Version reported by onda`.
  - No code changed; existing build/test result remains **124/124 passed**.
- Diagram unchanged.

## Spec decisions: MPRIS stop retention and palette fallback, December 22, 2026

- MPRIS Stop now uses `stop keep-playlist`, retains the last active playlist
  entry in the app, and MPRIS Play restarts it. GUI Stop uses the same command
  so local and remote stop share one behavior. `MPRIS Stop` therefore satisfies
  the MPRIS 2.2 Play-after-Stop expectation while mpv remains the playlist and
  playback owner.
- An mpv 0.42 headless IPC probe confirmed `stop keep-playlist` keeps the
  playlist and sets `playlist-pos` to `-1`; `playlist-play-index` then restarts
  the selected entry.
- Published appearance files now follow §9.5 exactly: missing, invalid,
  oversized, unreadable, or malformed palettes clear the custom palette and use
  the stock Pearl light/dark fallback; previously the last valid palette was
  retained.
- Checks actually run:
  - `zig build test -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass, **124/124** (new playlist index lookup and invalid
    palette fallback checks).
  - `zig build -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass.
  - `zig fmt --check src`: clean.
- Not run: live MPRIS Stop/Play and palette-file replacement in the GUI; left
  for the manual release smoke pass.
- Spec/record updates: §5.2 command table and §12 Phase 5 updated; REVIEW entry
  added. Diagram unchanged.

## MPRIS, theme and playlist hardening, December 22, 2026

- Added `src/controller/bounded_file.zig`: shared preference/theme reads now
  require a regular file, cap reads at the caller's limit while the file may
  grow, distinguish missing files from I/O failures, and preserve
  `OutOfMemory`. `preferences.zig` now uses it without changing its recovery
  behavior.
- `src/ui/playlist_panel.zig`: playlist labels are repaired with
  `g_utf8_make_valid` before creating `GtkStringObject`, so non-UTF-8 filenames
  cannot reach GTK's string model.
- `src/controller/theme_observer.zig`: published palette reads use the bounded
  regular-file helper. Portal `SettingChanged` events invalidate in-flight
  `Read` replies with a per-slot generation, so a stale asynchronous reply
  cannot overwrite a newer color-scheme or reduced-motion value.
- `src/mpris.zig`, `src/app.zig`: `SetPosition` carries the requested track id
  through the action and revalidates it against the current playlist entry
  before dispatching the seek. MPRIS metadata strings are bounded to 1,024
  bytes (UTF-8 boundary preserving), artist entries are capped, and both
  snapshot construction and metadata export enforce the limits.
- The published-palette retention behavior for invalid/oversized files is
  unchanged: the last valid palette is retained until the §9.5 decision is
  recorded.
- Checks actually run:
  - `zig build test -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass, **123/123** (new MPRIS metadata-cap and
    current-track-id checks).
  - `zig build -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass.
  - `zig fmt --check src`: clean.
- Not run: live MPRIS `SetPosition`, portal theme changes, or non-UTF-8
  playlist filenames in the GUI; left for the manual release smoke pass.

## Settings, preferences and MPRIS hardening, December 22, 2026

- `src/controller/settings.zig`: startup-only `pause`/`fullscreen` effective
  values now come from the saved preference override (or the catalog default),
  not the transient live mpv property; added `StartupBaselines` and a unit
  test.
- `src/player/player.zig`: restart-only options are classified before the live
  `mpv_set_property_string` call, so saving one cannot mutate the running
  player before the restart notice is chosen.
- `src/controller/preferences.zig`: preference reads now reject non-regular
  files, cap reads by `max_file_bytes` while the file is growing, distinguish
  not-found from other I/O failures, and preserve `OutOfMemory` from read and
  parse instead of treating it as invalid content. `LoadResult` reports
  `ReadProblem` (`io`, `too_large`, `not_regular`).
- `src/app.zig`: OOM while loading preferences aborts startup with cleanup;
  unreadable preference files use distinct notices, and MPRIS pause/play/
  play-pause/stop clears the settings-open resume intent so closing Settings
  cannot resume playback the user explicitly paused remotely.
- `src/ui/settings_screen.zig`: flag rows now have the same clear-override
  action as other mpv-backed controls; text entries enforce the byte limits for
  language lists and custom option names/values instead of relying on
  `GtkEntry:max-length` characters. `GtkDropDown` keeps ownership of its
  `GtkStringList` model (the constructor takes a full reference); an attempted
  manual unref was removed after it caused a shutdown use-after-free.
- `src/ui/track_menu.zig`: shutdown now unparents each menu popover from its
  button before window destruction, removing the “Finalizing GtkButton ... but
  it still has children left: GtkPopover” warnings from the audio and subtitle
  menus.
- Checks actually run:
  - `zig build test -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass, **121/121** (new startup-baseline, UTF-8 entry
    limit, non-regular/oversized preference, and OOM propagation checks).
  - `zig build -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass.
  - `zig fmt --check src`: clean.
- Not run: live GUI checks for flag clearing, byte-limited paste/typing, and
  the new unreadable-preferences notices; left for the manual release smoke
  pass per the maintainer's request.

## Window and input lifecycle hardening, December 22, 2026

- `src/app.zig`:
  - Disconnect the `GdkSurface` capabilities handler on window `unrealize`,
    before GTK destroys the surface; `realize` reconnects it.
  - Added a window-level capture key controller so Escape closes settings even
    when focus is on the video area or the fullscreen top bar. Modified Escape
    combinations still pass through.
  - Guarded `showWindow`, `onActivate`, `onCommandLine` and `onSurfaceContext`
    with `shutting_down`.
  - Included a hovered fullscreen top bar in the pointer-suppression decision
    when entering or leaving fullscreen.
- `src/ui/top_bar.zig`: pointer suppression now disables the fullscreen
  overlay's targetability/focus alongside the control bar and playlist panel,
  and restores it on the next real pointer motion.
- `src/ui/control_bar.zig`, `src/controller/seekbar.zig`: handle
  `GtkGesture::cancel`; a cancelled seek drag is abandoned without issuing a
  seek and reverts the display to the last observed playback position.
- Checks actually run:
  - `zig build test -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass, **118/118** (new seek-cancel test).
  - `zig build -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass.
  - `zig fmt --check src`: clean.

## MPRIS loop-playlist force mapping, December 21, 2026

- `src/mpris.zig`: `loopValueInfinite()` now recognizes mpv's `force` endless
  loop mode alongside `inf`/`always`/`yes`. `loop-playlist=force` therefore
  projects as MPRIS `LoopStatus.Playlist` instead of `None`, and a later
  `Set(LoopStatus, "None")` can disable it.
- Checks actually run:
  - `zig build test -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass, **117/117** (new force mapping test).
  - `zig fmt --check src/mpris.zig`: clean.
- Not run: a repeat of the headless D-Bus `force` reproducer; the pure mapping
  is now covered by the unit test.

## Start paused is next-start only, December 21, 2026

- `src/controller/settings.zig`: added `isStartupOnlyOption("pause")`; `pause`
  backs the “Start paused” setting and mirrors transient playback state.
- `src/app.zig`: settings saves skip live `mpv_set_property_string` for
  startup-only options, so toggling “Start paused” cannot pause or unpause the
  video that was playing when settings opened. The value is still persisted
  for the next start, including removal of an old override. `fullscreen` is
  not included; it remains a live Interface preference per §12.
- Checks actually run:
  - `zig build test -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass, **116/116** (new startup-only option test).
  - `zig fmt --check src/controller/settings.zig src/app.zig`: clean.
- Not run: live settings save while paused. The code path is covered by the
  startup-only classification test; a GUI save/close check remains for the
  release smoke pass.

## Devario stable/nightly packaging variants, December 21, 2026

- Replaced `packaging/Devario/onda-git/PKGBUILD` with the libpearl-style
  variants:
  - `packaging/Devario/onda-nightly/PKGBUILD` tracks
    `#tag=v$pkgver-nightly`, hardcodes the `0.0.0` version base in `pkgver()`,
    provides `onda=$pkgver`, and conflicts with `onda` and the legacy
    `onda-git` package.
  - `packaging/Devario/onda/PKGBUILD` builds the immutable `v$pkgver` archive
    with the same version base and conflicts with `onda-nightly`/`onda-git`.
  - Both `replaces=('onda-git')` so the installed development package can be
    replaced cleanly. `packaging/release.json` and the `-git` recipe were
    removed; the version base now lives in each PKGBUILD, as in libpearl.
- Current limitation: the repository has no `v0.0.0`, `v0.0.0-nightly` tag or
  nightly workflow, so neither recipe can fetch its source yet. The installed
  `onda-git 0.0.0.r69.g0333ee5-1` remains the usable package until the first
  tag is published. The first stable release likely wants a higher version
  (e.g. 0.1.0) so it sorts above the installed git package.
- Checks actually run:
  - `bash -n packaging/Devario/onda/PKGBUILD` and
    `bash -n packaging/Devario/onda-nightly/PKGBUILD`: pass.
  - `shelly build --review-only` on both recipes: pass; the nightly `pkgver()`
    still reports the expected dynamic-command warnings. No source fetch/build
    is possible until the tags exist.
  - `git diff --check`: clean.

## Primary-only player and MPRIS startup, December 21, 2026

- `src/app.zig`: `App.init` now registers the `GtkApplication` before creating
  the libmpv client, theme observer, preferences or MPRIS owner. A remote
  second instance returns immediately after registration and only forwards its
  command line; `App.deinit` skips primary teardown for that process.
- This removes the second-instance side effects found in review: no second
  libmpv instance, no duplicate MPRIS name request/name-lost warning, and no
  transient `Stopped` MPRIS player without a window.
- Checks actually run:
  - `zig build -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass.
  - `zig build test -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass, **115/115**.
  - Headless `dbus-run-session` + `gtk4-broadwayd` smoke: primary started,
    second instance exited 0, second log was empty (no MPRIS name
    acquired/lost), and the primary received the second instance's forwarded
    file argument. Broadway has no OpenGL, so the primary logged its expected
    `GtkGLArea` context error; the command-forwarding and startup path still
    ran.
- Not run: live Wayland second-instance verification with a real display; the
  headless private-bus run covers the single-instance/MPRIS ordering path.

## Packaging provides metadata, December 21, 2026

- Moved `provides=('onda')` out of `package()` and into the top-level PKGBUILD
  metadata. `makepkg` and generated `.SRCINFO` read provides there for
  non-split packages; Shelly already emitted the provide from the built
  package, but the top-level form is portable. `conflicts=('onda')` is
  unchanged, and `shelly build --review-only` passes.
- The built package's `onda-git-0.0.0.r69.g0333ee5-1` `.PKGINFO` previously
  contained `provides = onda=...`; a future rebuild is required to pick up the
  unversioned top-level provide.

## Preferences save/load size invariant, December 21, 2026

- Settings review found that the schema maximum could serialize to more than
  the 65,536-byte loader bound: 64 options with 512-byte values containing JSON
  escapes exceed the limit, so a successful save could be rejected on the next
  start and silently fall back to defaults.
- Raised `max_file_bytes` to 131,072 and made `serialize` reject any output
  larger than the bound with `FileTooLarge` before a caller writes it. Added a
  max-schema test using 64 options with quote-filled 512-byte values and a
  serialize/parse round-trip.
- Checks actually run:
  - `zig build test -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass, **115/115**.
  - `zig fmt --check src/controller/preferences.zig`: clean.

## Probe 11 live validation, December 21, 2026

- Aqueous floating mode, manual window resize: resized the window visually
  down through the small-window range; the GTK top bar, control bar and
  content remained laid out and usable, with no clipping or crash observed.
- The initial 1280×720 aspect-preserving size cap remains covered by the
  `src/controller/window_sizing.zig` unit tests.
- Local package validation: `shelly build` from `dev-phase5` produced
  `onda-git-0.0.0.r69.g0333ee5-1`; it installed as a tracked ALPM package with
  `/usr/bin/onda`, desktop entry, icon, metainfo and license. `onda --version`
  reports `onda 0.0.0.r69.g0333ee5`.
- `docs/PROBES.md` probe 11 is marked `Resolved` with this observation; the
  normative §13 amendment is recorded in `docs/REVIEW.md`.

## Capability-aware CSD window controls, December 21, 2026

- Compared the Pearl applications' titlebar handling:
  - Phyto, Dome and Coral use a plain `GtkHeaderBar` plus
    `gtk_window_set_titlebar` and leave the window-control layout to the
    desktop setting. With
    `org.gnome.desktop.wm.preferences button-layout='appmenu:close'`, GTK's
    effective `gtk-decoration-layout` is `menu:close`, so only Close appears.
  - Pearl Settings explicitly uses `GtkWindowControls` with
    `menu:minimize,maximize,close` and updates the layout from
    `GdkToplevel` capabilities (`notify::capabilities`), omitting unsupported
    buttons.
- Added `src/ui/window_controls.zig` with the same capability matrix
  (minimize + maximize, minimize only, maximize only, close only) and a
  `GtkHeaderBar` apply helper.
- `src/app.zig`: on window realize, query the `GdkToplevel` capabilities,
  apply the layout to the windowed titlebar, and subscribe to
  `notify::capabilities`; disconnect on teardown and clear on destroy.
- `src/main.zig`: include the new module in the unit-test root.
- Checks actually run:
  - Staged `zig build -Dversion=0.0.0 -Dsystem-core=true
    -Doptimize=safe -Dcpu=baseline` with the cached `mpv-full`: pass.
  - `zig build test -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
    -Dcpu=baseline`: pass, **114/114** (new window-control layout test).
  - `zig fmt --check build.zig src`, `git diff --check`: clean.
- Not run: live GUI verification. The minimize/maximize buttons should be
  checked visually under Aqueous after install; capability changes while
  tiling are handled by the `notify::capabilities` connection.

## Stable recipe deferred until tagged release, December 21, 2026

- Removed `packaging/Devario/onda/PKGBUILD` from the working tree: a stable
  package needs the immutable `v$pkgver` archive, and no release tag exists
  yet. The recipe was validated before removal and will return with the first
  tagged release.
- `packaging/Devario/onda-git/PKGBUILD` remains the installable pre-release
  package; `packaging/release.json` remains its version base.
- Updated README packaging references to the Git recipe only.
- Checks actually run on the remaining recipe:
  - `bash -n packaging/Devario/onda-git/PKGBUILD`: pass.
  - `shelly build --review-only packaging/Devario/onda-git/PKGBUILD`: pass;
    two expected dynamic-command warnings from `pkgver()`.
  - `zig fmt --check build.zig src`, `git diff --check`: clean.

## Desktop integration and Devario packaging, December 20, 2026

- Added the desktop identity already required by spec §11.2 (no specification
  change was needed):
  - `resources/org.aqueous.Onda.svg`: 128×128 scalable icon in the Pearl
    application-icon family (inset rounded `#4f378b` tile, a `#eaddff`
    breaking-wave curl over a 40 px waterline, 7 px round line work like
    Coral/Dome). The glyph represents the name (onda = wave), not a video
    control; the waterline echoes Coral/Dome's base line.
  - `packaging/org.aqueous.Onda.desktop`: `Exec=onda %U`, icon
    `org.aqueous.Onda`, `AudioVideo;Video;Player;GTK`, common video/audio
    MIME types, `StartupNotify=true` and `StartupWMClass=org.aqueous.Onda`.
  - `packaging/org.aqueous.Onda.metainfo.xml`: AppStream component for the
    same desktop ID.
  - `build.zig` installs the three files under `share/applications`,
    `share/icons/hicolor/scalable/apps` and `share/metainfo`;
    `build.zig.zon` `.paths` now includes `resources` and `packaging`.
- Added the Devario stable/Git recipe pair, mirroring Pearl's
  `packaging/Devario/pearl` and `pearl-git` layout (the stable recipe was
  later removed; see the December 21 entry):
  - `packaging/Devario/onda/PKGBUILD` builds the immutable release archive
    from `v$pkgver` (`pkgver=0.0.0`, matching `build.zig.zon` and
    `packaging/release.json`; the tag is not published yet) and conflicts with
    `onda-git`.
  - `packaging/Devario/onda-git/PKGBUILD` tracks the default `main` branch;
    `pkgver()` reads `arch_pkgver` from `packaging/release.json` and appends
    the revision count and short hash, versioned `provides=("onda=$pkgver")`,
    and conflicts with `onda`, matching `pearl-git`.
  - Both keep the stable `org.aqueous.Onda` identity and are mutually
    exclusive; Pearl-git's separate `.Git` binary/app-id identity was not
    adopted because spec §11.2 fixes the application ID, and a distinct dev
    identity would need a specification change.
  - Both `prepare()` functions create the sibling `$srcdir/libpearl` symlink
    from `${LIBPEARL_PREFIX:-/usr/share/zig/libpearl}` per §11.2 and warm the
    URL-pinned Zig dependencies with `zig build --fetch=all`.
  - Both run `build()`, `check()` and `package()` with `-Dversion="$pkgver"
    -Dsystem-core=true -Doptimize=safe -Dcpu=baseline`; only the Git recipe
    has `git` in `makedepends`. `checkdepends` adds `desktop-file-utils` and
    `appstream`, and `check()` validates the desktop file and metainfo.
    `options=('!strip' '!debug')` mirrors the Pearl application recipes.
  - Runtime `depends` (`libpearl>=0.1.3`, `mpv>=0.42.0`, `gtk4`, `glib2`,
    `libepoxy`) mirror the executable's direct `DT_NEEDED` entries;
    `optdepends` recommends `yt-dlp` for streaming-site extraction.
- Added the `-Dversion` build option (default `build.zig.zon` version) and
  `src/version.zig`; `src/app.zig` now reports the injected version through
  `GApplication.setVersion`, and both recipes pass the package version.
- Added `packaging/release.json` (`version`/`arch_pkgver` 0.0.0) as the VCS
  version base shared by the Git recipe.
- Checks actually run:
  - `desktop-file-validate packaging/org.aqueous.Onda.desktop`: pass.
  - `appstreamcli validate --no-net packaging/org.aqueous.Onda.metainfo.xml`:
    pass; two pedantic notes (uppercase component ID, missing release info),
    both matching the existing Pearl application entries.
  - Staged the recipe stages in a clean source copy with the cached Devario
    `mpv-full` 1:0.42.0 headers/library extracted under `/tmp` (host mpv is
    not installed):
    - `zig build --fetch=all`: pass.
    - `zig build -Dversion=9.9.9 -Dsystem-core=true -Doptimize=safe
      -Dcpu=baseline`: pass; `strings zig-out/bin/onda` contains `9.9.9`,
      confirming the injected version.
    - `zig build test -Dversion=0.0.0 -Dsystem-core=true -Doptimize=safe
      -Dcpu=baseline`: pass; the test binary reports **113/113**.
    - `zig build install --prefix /tmp/.../usr -Dversion=0.0.0
      -Dsystem-core=true -Doptimize=safe -Dcpu=baseline`: pass. Installed
      tree: `bin/onda`, `share/applications/org.aqueous.Onda.desktop`,
      `share/icons/hicolor/scalable/apps/org.aqueous.Onda.svg`,
      `share/metainfo/org.aqueous.Onda.metainfo.xml`.
  - Recipe `check()` validation commands: `desktop-file-validate` and
    `appstreamcli validate --no-net` pass on the installed desktop/metainfo.
  - VCS `pkgver()` reads `arch_pkgver` (`0.0.0`) from
    `packaging/release.json` and appends the revision count and short hash;
    the stable recipe targets the matching `v0.0.0` tag, which is not
    published yet.
  - `readelf -d` on the built executable, direct `NEEDED`: `libepoxy.so.0`,
    `libgtk-4.so.1`, `libgio-2.0.so.0`, `libgobject-2.0.so.0`,
    `libglib-2.0.so.0`, `libpearl-1.so.0`, `libmpv.so.2`, `libc.so.6`.
  - `zig build test -Doptimize=ReleaseSafe`: pass, **113/113**.
  - `shelly build --review-only` on both Devario recipes: pass. The stable
    recipe has no findings; the Git recipe reports two dynamic-command
    warnings in `pkgver()` (the `sed` version read and `git` substitutions),
    inherent to VCS versioning.
  - `bash -n` on both Devario recipes, `zig fmt --check build.zig src`,
    `git diff --check`: clean.
  - Icon rasterized with `rsvg-convert` at 16, 24, 32, 48, 64, 96 and 128 px
    and visually checked against Coral, Dome, Phyto and Settings: the wave
    curl and waterline read at 32 px and above; fine detail softens at 16 px,
    as expected for a scalable line icon.
- Not run: `makepkg`/`shelly build` end-to-end, because this host has no
  `makepkg` and `mpv-full` is not installed system-wide; the recipe stages
  were reproduced manually against the cached package. The stable recipe also
  awaits the matching release tag. No live GUI/desktop launch was performed.

## Settings copy clarification, December 19, 2026

- Clarified the settings screens without changing their data models or adding
  new option-editing behavior:
  - removed engine-specific language from regular playback/video/audio setting
    descriptions and the Playback card intro so they describe onda behavior
    instead of naming mpv;
  - reworked the Advanced screen copy: page subtitle "Power-user options for
    the player", card title "Custom options", description explaining that
    options are passed to the player engine using mpv.conf-style names/values,
    are saved only in onda's preferences, managed options belong on their own
    pages, and restart-only/removed options apply after restart;
  - kept the concrete `speed` / `1.25` example and visible Option name / Option
    value column headings above the existing row editor;
  - aligned user-facing validation, recovery, and reload messages with "custom
    options" terminology.
- Checks actually run:
  - `zig build`: pass.
  - `zig build test`: pass, **113/113**.
  - `zig build test -Doptimize=ReleaseSafe`: pass.
  - `zig fmt --check src`: clean.
  - `git diff --check`: clean.
- No live GUI verification was performed for this copy/layout change.

## Code review fixes Batch 5: final robustness cleanup, December 18, 2026

- `src/controller/preferences.zig`:
  - `readFileBounded` queries `standard::size` before reading and rejects
    oversized files before allocating their contents; missing main files now
    resolve directly to defaults instead of silently reviving
    `last-good.json`;
  - `validatePreferences` now revalidates typed section values (numeric
    ranges/finiteness, language-list text, choice values and rotation) during
    serialization as well as parsing;
  - added tests for missing-main defaults and invalid typed serialization.
- `src/controller/settings.zig`: added `validValue` catalog validation helper
  used by preference validation.
- `src/controller/theme_observer.zig`: `refreshPublished` queries file size
  before reading so oversized `appearance.json` files are ignored without
  unbounded allocation, while retaining the last valid palette.
- `src/mpris.zig`: MPRIS `LoopStatus` now reports `Track`/`Playlist` only for
  unbounded loops (`inf`/`always`), rather than finite loop counts; tests
  updated.
- Checks actually run:
  - `zig build`: pass.
  - `zig build test`: pass, **113/113**.
  - `zig build test -Doptimize=ReleaseSafe`: pass.
  - `zig fmt --check src`: clean.
  - `git diff --check`: clean.
- No live GUI verification was performed for these fixes.

## Code review fixes Batch 4: playlist drag/animation and input repeats, December 18, 2026

- `src/ui/playlist_panel.zig`:
  - playlist move handler now returns success/failure; row drops set
    `pending_move`/`drag_handled` only after the command is accepted, and a
    timeout clears stale pending animation state if no playlist update arrives;
  - drag payloads use a private prefixed token containing the stable mpv
    playlist entry id (falling back to generation-tagged index when ids are
    absent), so rebuilds during a drag resolve the current source entry instead
    of applying a stale index; external plain-text drops are rejected;
  - pending move timeout source is cancelled on shutdown/rebuild/new drag;
  - row tracking records mpv entry ids, logs allocation failures, clears stale
    index labels, and removes drag CSS class on unbind;
  - added a unit test for drag payload id/generation resolution.
- `src/app.zig`: playlist move handler reports command failure and returns
  false instead of leaving stale panel animation state.
- `src/ui/input.zig`:
  - reserved shortcuts are tracked in the held-key set so auto-repeat keydown
    events do not repeatedly toggle settings or re-fire open/quit;
  - released reserved shortcuts never emit mpv `keyup`; forwarding release only
    emits keyup when a forwarded key or mouse button was held;
  - key release still removes reserved tracking while settings-screen key
    forwarding is paused.
- Checks actually run:
  - `zig build`: pass.
  - `zig build test`: pass, **112/112**.
  - `zig build test -Doptimize=ReleaseSafe`: pass.
  - `zig fmt --check src`: clean.
  - `git diff --check`: clean.
- No live GUI verification was performed for these fixes.

## Code review fixes Batch 3: theme, top bar, and controls visibility, December 18, 2026

- `src/controller/theme_observer.zig`:
  - palette monitoring now watches `$XDG_RUNTIME_DIR/pearl` when it exists and
    falls back to watching `$XDG_RUNTIME_DIR` until `pearl` is created, then
    re-arms the directory monitor; if `pearl` is removed it reverts to the
    parent watch and refreshes;
  - directory events now inspect both `file` and `other_file` so Pearl's atomic
    `appearance.json.tmp` → `appearance.json` renames trigger palette reloads;
  - transient parse/read errors retain the last valid published palette while a
    genuinely missing/deleted file clears it;
  - portal startup is asynchronous: `gio.busGet` plus async `Read` calls for
    `color-scheme`/`reduced-motion` with a `GCancellable` instead of blocking
    `App.init` on synchronous portal calls; results notify through the normal
    theme callback path.
- `src/ui/overlay_style.zig`: added `pearl-reduced-motion` overrides disabling
  transitions/animations on the top-bar overlay, control bar, playlist panel,
  and settings screen at the app-sheet priority.
- `src/app.zig`:
  - entering fullscreen refreshes controls activity so `fullscreen_only`
    visibility does not start hidden;
  - opening settings syncs the top-bar Playlist toggle to hidden and closing
    restores it; playlist visibility changes while settings is open keep the
    top-bar toggle consistent.
- Headless private-bus smoke re-run with isolated runtime dir and no `pearl`
  directory: startup/MRPIS succeeded with no GLib criticals.
- Checks actually run:
  - `zig build`: pass.
  - `zig build test`: pass, **111/111**.
  - `zig build test -Doptimize=ReleaseSafe`: pass.
  - `zig fmt --check src`: clean.
  - `git diff --check`: clean.
- No live GUI verification was performed for these fixes.

## Code review fixes Batch 2: MPRIS and player options, December 18, 2026

- `src/player/player.zig`:
  - classify known startup-only options (`gpu-api`, `load-scripts`,
    `audio-client-name`, etc.) as `.requires_restart` even when mpv accepts the
    property write, so Save shows the restart notice instead of claiming live
    application;
  - restrict `.requires_restart` fallback to
    `PropertyUnavailable`/`Unsupported`/`NotImplemented`; other errors
    (`OutOfMemory`, `PropertyError`, etc.) are reported as rejections;
  - added a unit test for restart-only option classification.
- `src/mpris.zig`:
  - snapshot construction now skips non-UTF-8 metadata strings (title, artists,
    album, filename fallback) before creating GVariant strings;
    `buildMetadata`/`newStringArray` defensively filter invalid strings, and
    string arrays no longer truncate at 16 entries;
  - metadata projection no longer requires an active playlist index; title,
    artist, album and duration are projected whenever state has them, while
    `mpris:trackid` is added only when an active entry exists;
  - `CanPlay` is true for idle players retaining playlist entries, and app
    `Play` restarts the retained playlist from index 0;
  - `mute` is observed and folded into MPRIS `Volume` (muted reports `0.0`);
  - `Fullscreen` property sets dispatch unconditionally; app handler uses
    absolute `set fullscreen yes/no` rather than `cycle fullscreen`;
  - `OpenUri` validates URI schemes against `SupportedUriSchemes`, returns
    `org.freedesktop.DBus.Error.NotSupported` for unsupported schemes, and
    dispatches before replying success; app handler routes the URI through the
    pending load queue instead of calling `loadFile` directly;
  - `methodStringArgCopy` duplicates D-Bus string arguments before child
    variant unref; `SetPosition`/`OpenUri` free the copies;
  - unknown Player/root properties return `UnknownProperty` instead of
    `PropertyReadOnly`;
  - added tests for URI schemes, read-only property classification, retained
    idle playlist playability, muted volume projection, and non-UTF-8 metadata
    filtering.
- `src/app.zig`: MPRIS `Play` restarts retained idle playlists, MPRIS volume
  changes unmute when setting a positive volume, MPRIS fullscreen uses absolute
  `set fullscreen`, and `OpenUri` uses `Pending` (preserving replace/readiness
  ordering).

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **111/111**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

No live GUI verification was performed for these fixes.

## Code review fixes Batch 1: settings and preferences, December 18, 2026

- `src/app.zig`:
  - settings Save is now transactional for runtime option changes: each
    runtime-applied option records its previous value via
    `Player.getPropertyString`, and any later rejection, allocation failure,
    or `preferences.save` failure rolls back previously applied options in
    reverse order; previous-value strings are freed on all paths;
  - validation errors for reserved options now name the offending option;
  - collection failures report section-specific invalid-value messages
    (including the 256-byte language-list limit) instead of generic
    "Unable to read preferences." errors, and OutOfMemory errors are reported
    distinctly;
  - startup option-issue notices combine with recovery/reset notices and always
    consume the recovery/reset flags so neither warning is silently dropped.
- `src/controller/preferences.zig`:
  - `validateOptions`/`validatePreferences` now reject reserved §5.1 option
    names during parsing/serialization (`error.ReservedOption`), so invalid
    preference files fall back through `last-good.json`/defaults instead of
    loading a reserved Advanced row that blocks every later Save;
  - added `reservedOptionName` helper and parser tests for reserved v1/v2
    files.
- `src/controller/settings.zig`:
  - `loadEffectiveSpec` no longer reads transient `pause`/`fullscreen`
    properties as effective values for the `playback_start_paused` and
    `interface_start_fullscreen` startup preferences; untouched controls use
    the catalog default baseline instead of mirroring current playback/window
    state;
  - text `valueEql` compares trimmed language-list text so whitespace-only edits
    do not create explicit overrides or defeat Reset; added assertions.
- `src/ui/settings_screen.zig`:
  - `reloadRows` now propagates OOM for effective-text copies instead of
    retaining a dangling pointer into the temporary `Effective`, and resets
    each row's effective baseline before reloading;
  - Reset keeps its clear button available for repeated edits instead of
    hiding it permanently, and its tooltip now accurately says it restores the
    default value;
  - language descriptions document the 256-byte limit;
  - numeric label updates include Interface rows for future sliders/spins.
- Checks actually run:
  - `zig build`: pass.
  - `zig build test`: pass, **107/107**.
  - `zig build test -Doptimize=ReleaseSafe`: pass.
  - `zig fmt --check src`: clean.
  - `git diff --check`: clean.
- No live GUI verification was performed for these fixes.

## Phase 5 settings Batch 6: Advanced integration, polish, and wrap-up, December 18, 2026

- `src/controller/preferences.zig`: added `duplicateOptionName` and
  `conflictingOptionName` helpers; `validatePreferences` now uses the shared
  conflict lookup. Added tests that report duplicate and typed-vs-Advanced
  managed option names.
- `src/app.zig`:
  - validation errors for typed-vs-Advanced conflicts and duplicate extra
    options now name the offending option in localized footer messages
    (falling back to the generic message if no name is found);
  - settings Save skips unchanged Advanced options, applies changed ones, and
    flags removed Advanced options as requiring a restart (their runtime value
    remains until next start), so the save toast accurately reports
    restart-required/removed options;
  - `Ctrl+,` now toggles the settings screen closed as well as opening it;
  - opening settings disables keyboard forwarding to mpv and closing restores
    it; Escape closes/cancels the settings screen without saving.
- `src/ui/input.zig`: added `setKeyForwardingEnabled`; disabling forwarding
  releases held forwarded keys (`keyup ""`) so mpv does not keep keys stuck
  down. Reserved combos are still handled first while forwarding is paused;
  keyboard events otherwise reach GTK widgets for text entry, dropdowns,
  switches, and focus traversal. Added a unit test for the toggle.
- `src/ui/settings_screen.zig`:
  - confirmed refresh-on-open/discard-on-cancel behavior for both typed rows
    and Advanced rows; Advanced reload rebuilds rows from saved
    `mpv_options`;
  - Advanced editor disables Add at the schema limit, reports the limit if
    reached, focuses the new name entry after adding, sets accessible names on
    name/value entries, and keeps the remove/name/value layout;
  - added bubble-phase key controller on the settings root for Escape-to-close;
  - removed the unused `buildPlaceholderPage` helper and stale placeholder CSS
    from `src/ui/overlay_style.zig`;
  - set max-width hints on long card descriptions so they wrap cleanly in the
    scrollable pages.
- Documentation wrap-up:
  - `docs/IMPLEMENTATION_PLAN.md`: updated §2 libpearl 0.1.3 environment and
    provider priorities, §3 input/settings ledger items, §5.3 observer table,
    §7.2/§7.3/§7.4 keyboard/cursor/settings behavior, §9.1 top bar + dedicated
    six-page settings screen layout and override semantics, §9.5 theme modes and
    native GTK, §12 Phase 5 acceptance and test scope, and §15 facade
    `Style.setWidgets`;
  - `docs/REVIEW.md`: recorded accepted top-bar/settings-screen, schema v2/six
    pages/property-observer, and interface/theme-modes amendments;
  - `docs/ONDA.mmd`: updated libpearl 0.1.3 provider priorities, top bar,
    settings screen, theme modes/controller effective settings, and input
    forwarding edges;
  - `docs/PROBES.md`: probe 11 remains in progress pending approved live GUI
    verification.
- Headless private-bus smoke verification re-run (isolated `dbus-run-session`,
  isolated XDG dirs, headless Broadway service mode with `ao=null`, v2
  Interface preferences file): startup succeeded with no rejected-option
  errors and MPRIS reported `PlaybackStatus = Stopped`.
- No live GUI verification was performed; visual/focus/keyboard checks remain
  for an approved maintainer session, and probe 11 remains in progress.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **107/107**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.
- Headless private-bus smoke (v2 Interface preferences): pass, MPRIS
  `PlaybackStatus = Stopped`, no rejected-option errors in log.

## Phase 5 settings Batch 5: Interface, December 18, 2026

- Extended `src/controller/appearance.zig` with the Phyto/Dome-compatible theme
  modes `follow_pearl`, `light`, `dark`, and `native_gtk`, plus pure theme
  resolution:
  - Follow Pearl keeps the existing published-palette/portal behavior;
  - Light/Dark force stock Pearl palettes and ignore published/portal color
    schemes;
  - System GTK theme (`native_gtk`) uses the GTK prefer-dark variant and
    disables libpearl component widget styling through `Style.setWidgets(false)`
    so stock GTK controls are drawn by the desktop theme;
  - reduced motion continues to follow the portal in every mode.
- Extended `src/controller/settings.zig`:
  - added interface mpv specs: `cursor-autohide` (no / 1s / 2s / 3s / 5s),
    `cursor-autohide-fs-only`, and `fullscreen` (start fullscreen);
  - added app-level `Interface` preferences: `theme` (default Follow Pearl) and
    `controls_hide` (`always` default / `fullscreen_only` / `never`);
  - added effective loading, option projection, validation, and tests for the
    Interface catalog.
- Extended `src/controller/preferences.zig` schema v2 with the optional
  `interface` section, strict validation, conflict checks against
  `mpv_options`, default omission, and round-trip/invalid-value tests.
- Extended `src/ui/settings_screen.zig` Interface page:
  - Appearance card with an actual theme dropdown menu (`Follow Pearl`, `Light`,
    `Dark`, `System GTK theme`), consistent with Phyto/Dome modes;
  - Window and controls card with a bottom-bar visibility menu
    (`Auto-hide controls`, `Auto-hide in fullscreen only`, `Always visible`) and
    the Start fullscreen toggle;
  - Cursor card with auto-hide delay dropdown and fullscreen-only toggle;
  - clear-override actions remain limited to non-toggle mpv-backed controls;
    app-level menus persist their selected values directly.
- Extended `src/app.zig`:
  - theme resolution/native GTK styling applied on startup and immediately
    after saving preferences;
  - bottom-bar visibility follows the Interface setting in windowed and
    fullscreen modes, with control visibility refreshed on fullscreen changes;
  - startup/save paths now include Interface mpv overrides and default
    restoration when an override is cleared.
- Headless private-bus smoke verification (isolated `dbus-run-session`, isolated
  XDG dirs, headless Broadway service mode with `ao=null`): a v2 preferences
  file containing theme `native_gtk`, controls `fullscreen_only`, cursor and
  fullscreen overrides started successfully with no rejected-option errors and
  MPRIS functional.
- No live GUI verification was performed; probe 11 remains in progress.
  Normative specification, diagram, and review record remain for Batch 6
  wrap-up.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **105/105**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## Phase 5 settings Batch 4: Subtitles, December 18, 2026

- Extended `src/controller/settings.zig`:
  - added Subtitles specs: `sub-auto` (no / exact / fuzzy / all), `slang`
    (preferred subtitle language list), `embeddedfonts`, `sub-font-size`
    (1–9000, spin control), `sub-pos` (0–150 slider), and `sub-delay` (seconds,
    spin control).
  - added owned subtitle language-list storage with the shared language-list
    validation, explicit empty override support, and cleanup in
    `Subtitles.deinit`.
  - effective loading maps Subtitles options into `settings.Effective` using
    the shared flag/choice/number/text loaders; raw unknown choice handling
    remains available for future subtitle options.
- Extended `src/controller/preferences.zig` schema v2 with the optional
  `subtitles` section, serialization, strict validation, conflict checks, and
  round-trip/migration/invalid-value tests. `Preferences.deinit` now releases
  subtitle language strings as well.
- Extended `src/ui/settings_screen.zig`:
  - replaced the Subtitles placeholder with Loading, Appearance, and Timing
    cards;
  - reused the existing text entry, toggle, dropdown, spin button, and
    live-labeled slider controls; clear-override actions remain limited to
    non-toggle controls;
  - generalized reload, reset, numeric label updates, collection, and cleanup
    across Subtitles rows.
- Extended `src/app.zig` startup/save handling to include Subtitles overrides
  and runtime default restoration when an override is cleared.
- Headless private-bus smoke verification (isolated `dbus-run-session`, isolated
  XDG dirs, headless Broadway service mode with `ao=null`): a v2 preferences
  file containing all Subtitles overrides started successfully with no
  rejected-option errors and MPRIS reported `PlaybackStatus = Stopped`.
- No live GUI verification was performed; probe 11 remains in progress.
  Normative specification, diagram, and review record are unchanged for this
  batch.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **101/101**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## Phase 5 settings Batch 3: Audio, December 18, 2026

- Extended `src/controller/settings.zig`:
  - added Audio specs: `alang` (preferred audio language list), `audio-pitch-correction`, `audio-normalize-downmix`, `audio-delay` (seconds, spin control), `audio-channels` (auto-safe / auto / mono / stereo / 5.1), and `volume-max` (100–1000%, spin control).
  - added text values (`Value.text`) and owned language-list storage in `Audio`, with trimming, UTF-8/control-character/length validation, allocator-aware `setValue`, and cleanup in `Audio.deinit`.
  - explicit empty language overrides are representable (overriding `mpv.conf` to an empty list), while UI reset still removes the override and restores the catalog default.
  - effective loading maps Audio options into `settings.Effective`, including raw unrecognized `audio-channels` values from `mpv.conf`.
- Extended `src/controller/preferences.zig` schema v2 with the optional `audio` section, serialization, strict validation, conflict checks, and round-trip/migration/invalid-value tests. `Preferences.deinit` now releases owned language strings.
- Extended `src/ui/settings_screen.zig`:
  - replaced the Audio placeholder with Track defaults, Processing, and Sync and volume cards;
  - added text-entry support for language lists, numeric spin buttons (`GtkSpinButton`) for delay and maximum volume, dropdowns and toggles, with clear-override actions only on non-toggle controls;
  - generalized setting sections/rows across Video and Audio, with stable owned effective-text copies for diffing and cleanup on reload/shutdown.
- Extended `src/app.zig` startup/save handling to include Audio overrides and runtime default restoration when an override is cleared.
- Headless private-bus smoke verification (isolated `dbus-run-session`, isolated XDG dirs, headless Broadway service mode with `ao=null`): a v2 preferences file containing all Audio overrides started successfully with no rejected-option errors and MPRIS reported `PlaybackStatus = Stopped`.
- No live GUI verification was performed; probe 11 remains in progress.
  Normative specification, diagram, and review record are unchanged for this batch.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **98/98**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## Phase 5 settings Batch 2: Video, December 18, 2026

- Extended `src/controller/settings.zig`:
  - added Video specs: `hwdec` (no / auto-safe / auto / auto-copy),
    `deinterlace` (no / auto / yes), `video-rotate` (0 / 90 / 180 / 270),
    `interpolation`, and picture adjustments (`brightness`, `contrast`,
    `gamma`, `saturation`, `hue`, each -100..100).
  - added numeric `Value` support, owned formatted mpv option values with
    `deinitMpvOptions`, and unified effective loading via `settings.Effective`.
  - unrecognized effective choice values from `mpv.conf` (for example custom
    `hwdec` identifiers or non-90° `video-rotate`) are retained as raw choices
    so the UI can display and preserve them.
- Extended `src/controller/preferences.zig` schema v2 with the optional `video`
  section, strict value/range validation, conflict checks against
  `mpv_options`, and round-trip/migration tests.
- Extended `src/ui/settings_screen.zig`:
  - generalized player rows across Playback/Video and replaced the placeholder
    Video page with Decoding, Transform, and Picture cards;
  - added dropdowns, toggle, and numeric sliders with live value labels for the
    picture adjustments; sliders set `GtkRange` round digits and snap values to
    the catalog decimal precision on load, change, read and save, with fixed
    decimal labels (fixes fractional pointer-drag values such as
    `15.476190476190466`); clear-override actions remain limited to dropdowns
    and sliders (not toggles);
  - dropdowns now use dynamic `GtkStringList` models so an unrecognized
    effective `mpv.conf` value appears as a “Current mpv value (...)” entry and
    is preserved unless the user picks another value.
- Extended `src/app.zig` startup/save handling to include Video overrides and
  runtime default restoration when an override is cleared.
- No live GUI verification was performed; probe 11 remains in progress.
  Normative specification, diagram, and review record are unchanged for this
  batch.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **95/95**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## Phase 5 settings Batch 1: schema v2 foundation + Playback, December 18, 2026

- Added `src/controller/settings.zig`: typed settings catalog foundation
  (`SettingId`, `OptionSpec`, `Value`) with the Playback specs
  (`keep-open`, `keep-open-pause`, `pause`, `shuffle`, `hr-seek`), validation,
  mpv option conversion, effective-value parsing, default lookup, and pure
  override-persistence decisions (`shouldPersistValue`), with unit tests.
- Extended `src/controller/preferences.zig` to schema v2:
  - version 1 files migrate automatically while preserving `mpv_options`;
  - optional typed `playback` overrides serialize without null fields;
  - strict validation rejects invalid choices and conflicts between typed
    playback overrides and duplicate raw `mpv_options`;
  - existing `last-good.json`/defaults recovery remains unchanged.
- Extended `src/ui/settings_screen.zig`:
  - Playback page uses libpearl cards/form rows with `GtkDropDown`/`GtkSwitch`
    controls, localized labels/descriptions, and a reset action for dropdown
    rows with persisted overrides (toggles have no redundant clear action);
  - opening settings reloads typed controls from saved overrides plus mpv's
    effective option values; Cancel re-discards edits on next open; Advanced
    rows now also reload from saved preferences;
  - collect/save only persists typed controls changed from effective mpv values
    or already carrying an override; reset clears the override.
- Extended `src/app.zig`:
  - startup merges typed playback overrides before Advanced `mpv_options` into
    the pre-initialize `ExtraOption` list;
  - settings save validates first, applies changed playback options via
    `applyRuntimeOption`, restores the catalog default at runtime when an
    override is cleared, reports restart-required/rejected options, and saves
    schema v2;
  - the existing settings-open pause/resume behavior is preserved.
- Headless private-bus smoke verification (isolated `dbus-run-session`, isolated
  XDG dirs, headless Broadway service mode with `ao=null`):
  - a v2 preferences file with `playback.shuffle = true` started with MPRIS
    `Shuffle = true` and `LoopStatus = None`;
  - a v1 preferences file with raw `loop-file = inf` migrated/loaded and started
    with MPRIS `LoopStatus = Track`, confirming preservation of v1
    `mpv_options`.
- No live GUI verification was performed; probe 11 remains in progress.
  Normative specification, diagram, and review record are unchanged for this
  batch (Batch 6 wrap-up will handle accepted amendments).

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **90/90**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## Phase 5 MPRIS, December 18, 2026

- Added `src/mpris.zig`: GDBus through the existing `gio2`/`glib2` bindings on
  the GLib main context, with no new thread zone. Owns
  `org.mpris.MediaPlayer2.onda` at `/org/mpris/MediaPlayer2` and implements
  `org.mpris.MediaPlayer2` (`Raise`, `Quit`, `CanQuit`, `CanRaise`,
  `Fullscreen`, `CanSetFullscreen`, `HasTrackList`, `Identity`,
  `DesktopEntry`, `SupportedUriSchemes`, `SupportedMimeTypes`) and
  `org.mpris.MediaPlayer2.Player` (`Next`, `Previous`, `Pause`, `PlayPause`,
  `Stop`, `Play`, `Seek`, `SetPosition`, `OpenUri`, `Seeked`,
  `PlaybackStatus`, `LoopStatus`, `Rate`, `Shuffle`, `Metadata`, `Volume`,
  `Position`, `MinimumRate`, `MaximumRate`, and the `Can*` properties).
  PropertiesChanged is emitted only for changed projected properties; Position
  is read live from the cache and reported via Seeked after seek completion.
- Added `src/controller/metadata.zig` and extended
  `src/controller/state.zig`: observe and cache `metadata` (title, artist,
  album), `loop-file`, `loop-playlist`, and `shuffle` in addition to the
  existing MPRIS-relevant properties. Playlist entries remain the source for
  track ids (`/org/aqueous/Onda/Track/<entry-id>`); stopped state reports empty
  Metadata and Navigation/Seek capabilities follow mpv state.
- `src/app.zig`: initializes MPRIS with the read-only state cache and maps
  remote actions to standard mpv commands (`playlist-next`, `playlist-prev`,
  `set pause`, `cycle pause`, `stop`, `seek relative`/`absolute`,
  `loadfile replace`, `set volume`, `set speed`, `set loop-file`/
  `loop-playlist`, `set shuffle`/`playlist-shuffle`, `cycle fullscreen`);
  Raise presents the window, Quit exits, relevant state changes call sync, and
  teardown unowns/unregisters MPRIS before destroying the player/cache.
- Added unit tests for metadata parsing, the new state reducers, MPRIS state
  projection, loop/rate/volume/time conversions, and snapshot-relevant property
  filtering.
- Headless private-bus smoke verification (isolated `dbus-run-session`, isolated
  XDG dirs, headless Broadway service mode with `ao=null`): bus introspection
  exposed both MPRIS interfaces; initial state reported Stopped with empty
  Metadata and disabled capabilities; `OpenUri` of a tagged MP3 reported Playing
  plus Metadata (`mpris:trackid`, `mpris:length`, `xesam:title`,
  `xesam:artist`, `xesam:album`); Pause/Play, relative Seek, SetPosition,
  Volume, Rate, LoopStatus (Track/Playlist), Shuffle, Stop, and Quit all took
  effect. `PropertiesChanged` was observed for playback, metadata, seekability,
  volume, loop, shuffle, and stop transitions; `Seeked` was observed after
  seek completion.
- No live GUI verification was performed; probe 11 remains in progress.
  Normative specification, diagram, and review record are unchanged.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **85/85**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## Phase 5 playlist reordering and removal, December 18, 2026

- `src/controller/playlist.zig`: added pure `dropIndex` and `moveTarget`
  helpers mapping row before/after drops to final indices and libmpv's
  `playlist-move` target semantics (the target is the original entry index to
  insert before; `count` appends), with unit tests for upward/downward moves,
  no-ops, and boundary cases.
- `src/ui/playlist_panel.zig`: playlist rows now have a drag handle and
  remove button. Rows use `GtkDragSource`/`GtkDropTarget` with row indices
  transported as strings, before/after drop indicators, drag visual state, and
  selection restoration after cancelled drags. Row playback now runs from
  `GtkListView` single-click activation instead of selection change, avoiding
  playback starts during drags and mpv echo model rebuilds; unbound rows clear
  their stored indices/indicators. Completed moves animate affected rows from
  their previous offsets into place via a transient display CSS keyframe
  provider (skipped with `pearl-reduced-motion`), cleaned up on timeout and
  shutdown.
- `src/app.zig`: playlist panel handlers issue standard mpv
  `playlist-move` and `playlist-remove` commands; `src/ui/overlay_style.zig`
  styles drag handles and drop markers.
- Playlist panel header `+` button opens the multi-select chooser in append
  mode (`Add to Playlist` / `Add`). `src/bootstrap/pending.zig` now carries
  `replace`, `append`, or `append_play` per queued entry; Add uses
  `append+play` for the first selected file and `append` for the rest, while
  Open/Ctrl+O and the Open chooser still use replace. Added pending-queue test.
- No live GUI verification was performed; static and unit checks passed.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **78/78**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## libpearl 0.1.3 styling compatibility, December 18, 2026

- libpearl 0.1.3 moved its component stylesheet from priority 601 to
  `GTK_STYLE_PROVIDER_PRIORITY_USER + 1` (801) and added layers at 803. Onda's
  overlay provider was still 602, so libpearl's opaque `.pearl-card` rule won
  over `.onda-control-bar`/`.onda-playlist-panel` alpha backgrounds and
  libpearl's button rules won over the settings sidebar nav styling.
- `src/ui/overlay_style.zig`: moved the overlay provider to
  `GTK_STYLE_PROVIDER_PRIORITY_USER + 2` (802), the app-sheet slot between
  libpearl components and layers. Settings sidebar nav items now use the
  libpearl `flat` class and control-radius/control-outline tokens.
- Updated spec §9.1, `docs/REVIEW.md`, and `docs/PROBES.md` probe 8 note.
- No live GUI verification was performed; static and unit checks passed.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **75/75**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## Phase 5 settings screen fixes (draft), December 18, 2026

- `src/app.zig`: opening settings now pauses active playback via standard mpv
  `set pause yes` and remembers whether playback was running; closing settings
  resumes it with `set pause no` only if settings initiated the pause. Internal
  pause/resume transitions suppress the corresponding pause feedback toast
  while settings is open or immediately after resuming.
- `src/app.zig`: closing settings always reapplies controls visibility after
  restoring `settings_visible`, fixing the bottom control bar remaining hidden
  when settings was closed through the gear toggle while the visibility timer
  still considered controls visible.
- No live GUI verification was performed for these fixes; static and unit
  checks passed.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **75/75**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## libpearl dependency resolution, December 18, 2026

- `build.zig.zon`: added sibling path dependencies `.libpearl = .{ .path =
  "../libpearl" }` and `.libpearl_i18n = .{ .path = "../libpearl/i18n" }`.
- `build.zig`: switched to libpearl's own build modules via
  `b.dependency("libpearl", .{ .target, .optimize, .@"system-core" =
  system_core })`, `libpearl.module("libpearl")`, and
  `b.dependency("libpearl_i18n", ...).module("libpearl-i18n")`. Removed the
  manual `libpearl_pure`/facade/i18n module construction and the
  `-Dlibpearl-prefix` option. Added libpearl's `-Dsystem-core` option with
  onda default `true`, so plain builds link the installed shared
  `libpearl-1` core; `-Dsystem-core=false` builds the core in-tree.
- Dev workspace and packaging convention: sibling `../libpearl` symlink to
  `/usr/share/zig/libpearl` (created locally, untracked).
- Updated spec §3 item 1, §11.1–§11.3, §12 Phase 1, `docs/REVIEW.md`, and
  `docs/PROBES.md` probe 6 note.

Checks actually run:

- `zig build`: pass; `ldd zig-out/bin/onda` and `readelf -d` show
  `libpearl-1.so.0` from `/usr/lib/libpearl-1.so.0`.
- `zig build test`: pass, **75/75**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig build -Dsystem-core=false`: pass; `ldd` has no `libpearl-1` dependency.
- `zig build test -Dsystem-core=false`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## Phase 5 settings screen layout refactor (draft), December 18, 2026

- Replaced the floating preferences panel with `src/ui/settings_screen.zig`, a
  dedicated full-content screen that takes over the video area below the top
  bar. Windowed uses the native titlebar; fullscreen pins the overlay top bar
  and offsets the settings screen below it.
- Layout: left sidebar (`Settings` heading, grouped navigation under `Player`
  and `Application` with Playback, Video, Audio, Subtitles, Interface,
  Advanced), right main column with page header, scrollable page stack, and a
  persistent footer containing the error line plus Cancel/Save actions.
- Placeholder pages use a quiet card for the sections that will receive
  options next; Advanced keeps the existing extra-mpv-options editor, moved
  into the new card layout. The top-bar Preferences button is now an active
  toggle, and opening Open/Playlist while settings are visible leaves the
  screen first.
- While settings are visible, player controls and the playlist panel are
  hidden, cursor autohide holds the cursor visible, and fullscreen top-bar
  overlay visibility is pinned. The settings layout uses Pearl palette tokens
  (`low` sidebar, `container` surface, `high` cards, primary selection).
- Specification, diagram, and review record remain intentionally untouched
  while the layout is being evaluated live. No live GUI verification was
  performed; static and unit checks passed.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **75/75**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## Phase 5 layout experiment (draft): solid top bar, December 18, 2026

- Replaced the floating top-left Preferences button with a solid top bar in
  windowed mode, built as a native `GtkHeaderBar` titlebar via
  `window.setTitlebar` (the Phyto/Dome decoration pattern). It carries the
  `onda` brand plus Open, Playlist, and Preferences actions; the bottom control
  bar now contains only player controls (seek/time, transport, volume/mute,
  track menus, fullscreen).
- Fullscreen uses a matching in-window `GtkHeaderBar` overlay without window
  controls because GTK hides the native CSD titlebar in fullscreen. It follows
  the existing pointer-idle visibility state with the same slide/fade
  treatment, so the top bar is persistent windowed but hides/reveals with the
  controls in fullscreen.
- Playlist and Preferences panels and the toast offset their top inset for the
  fullscreen top-bar overlay; Preferences opens directly below the top bar.
  Minimum window size, initial video sizing, and `window-scale` account for
  the titlebar height. Brand/action buttons and window buttons use Pearl palette
  variables in the onda-local provider.
- Specification, diagram, and review record are intentionally untouched while
  the layout is being evaluated live. No live GUI verification was performed;
  static and unit checks passed.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **75/75**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig fmt --check src`: clean.
- `git diff --check`: clean.

## Phase 5 batch 2: Live theming support, December 18, 2026

- Extended `src/controller/appearance.zig`: validates and parses Pearl’s
  published appearance JSON (`version` 1, full 13-role palette, strict schema,
  hex/contrast validation), maps portal `org.freedesktop.appearance`
  color-scheme/reduced-motion values, and compares palettes.
- Added `src/controller/theme_observer.zig`: on the GLib main context, reads and
  monitors `$XDG_RUNTIME_DIR/pearl/appearance.json` (directory monitor with file
  monitor fallback, `watch_moves`) and subscribes to portal `SettingChanged`
  through GIO/GDBus; reads initial portal color-scheme and reduced-motion values
  with a bounded timeout and falls back when unavailable.
- `src/app.zig`: initializes the observer before initial appearance application,
  applies custom palettes with `pearl-custom` scope (stock dark/light fallback),
  toggles `pearl-reduced-motion` live, and tears the observer down on shutdown.
- Updated spec §9.5/§12, `docs/REVIEW.md`, `docs/ONDA.mmd`, and
  `docs/PROBES.md` probe 5 note.
- No live GUI verification was performed for this batch; static and unit checks
  passed.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **74/74**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `git diff --check`: clean.

## Phase 5 batch 1: Probes, preferences storage, and extra mpv options, December 18, 2026

- Resolved probes 9 and 10 with evidence in `docs/PROBES.md`, recorded the
  review in `docs/REVIEW.md`, updated §12 Phase 5/§13, and refreshed the
  `docs/ONDA.mmd` MPRIS node.
  - MPRIS: GDBus via existing `gio2`/`glib2` bindings; bus name
    `org.mpris.MediaPlayer2.onda` for single-instance GApplication; no new
    thread zone or external D-Bus library.
  - Settings: `$XDG_CONFIG_HOME/onda/preferences.json` and `last-good.json`,
    versioned typed JSON with validation, defaults, atomic replacement, and
    last-known-good recovery, using `glib.getUserConfigDir()`.
- Added `src/controller/preferences.zig`: strict schema v1 parser/serializer
  (`mpv_options` array of `{name, value}`), validation limits, XDG path helper,
  atomic save, and startup load with last-good/defaults recovery; unit tests
  cover round-trip, rejection cases, persistence, recovery, and reset.
- Extended `src/player/player.zig`: startup `ExtraOption` application before
  `mpv_initialize` (reserved §5.1 names and rejected options are recorded without
  preventing startup), plus runtime option application distinguishing live
  application, restart-required, rejected values, and unknown options.
- Added `src/ui/preferences_panel.zig` and wired `Ctrl+,`: in-window overlay
  preferences panel for extra mpv options with add/remove rows, save/cancel,
  validation errors, and localized strings. The panel stays mapped and toggles
  an `.onda-preferences-hidden` CSS class with playlist-style slide/fade
  transitions; `src/app.zig` loads/saves preferences, reports recovered/reset
  files and rejected options, and frees owned state.
- Added a floating circular Preferences button at the top left, outside the
  control bar (`pearl-emblem-system-symbolic`, localized tooltip), toggling the
  overlay panel; the panel opens below it with matching slide/fade animation.
  The button shares the control bar’s `.onda-controls-hidden` visibility state
  (fade/slide out on idle, restored by pointer/key activity) and contributes to
  pointer-over-controls hold/cursor-exemption tracking. Spec §9.1 updated and
  recorded in `docs/REVIEW.md`.
- Added `.onda-preferences-error` overlay CSS; refreshed `src/main.zig` test
  imports.
- No live GUI verification was performed for this batch; static and unit checks
  passed.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **71/71**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `git diff --check`: clean.

## Seek toast removal, December 18, 2026

- Amended specification §5.7 and §9.4 (recorded in `docs/REVIEW.md`) to remove
  seek feedback toasts. The seekbar and elapsed/remaining time labels already
  display position; seek toasts were redundant. Volume/mute/pause/speed/track
  and error feedback remain.
- `src/app.zig`: removed `external_seek_pending`, seekbar-release
  `showSeekFeedback()` calls, external-seek `PLAYBACK_RESTART` toast, and the
  `Seek: {time}` helper. Kept seekbar latch/restart handling for stale
  `time-pos` suppression.
- No live GUI verification was performed for this change; static and unit
  checks passed.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **67/67**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `git diff --check`: clean.

## Phase 4 code review fixes, December 18, 2026

- `src/controller/feedback.zig`: added `Snapshot.eof_reached` and
  `Feedback.endFile()`, and suppressed track feedback while loading, idle, at
  EOF, or after end-of-file. Prevents mpv clearing `track-list` on normal
  EOF/stop from producing a spurious `Audio: Off`/`Subtitles: Off` toast;
  intentional track-off changes during playback still report. Added tests for
  EOF/end-of-file suppression and intentional track-off feedback.
- `src/controller/media_filter.zig`: accepted the known GIO MIME types for
  listed extensions `rm`, `rmvb`, `asf`, and `xspf`
  (`application/vnd.rn-realmedia`, `application/vnd.rn-realmedia-vbr`,
  `application/vnd.ms-asf`, `application/xspf+xml`) and added assertions for
  them.
- `src/ui/targetable.zig`: added a small `Patch` helper that records and
  restores prior `can_target` values instead of assuming every descendant was
  originally targetable.
- `src/ui/control_bar.zig`, `src/ui/playlist_panel.zig`, `src/app.zig`:
  switched control-bar pointer suppression to `targetable.Patch` (recording
  prior `can_target` values); extended fullscreen layout-change suppression and
  the overlay click guard to the visible playlist panel when the pointer is over
  it, and restore both on real pointer motion. `ControlBar` initialization now
  receives the app allocator for patch tracking; the playlist panel suppresses
  its root targetability while keeping visibility state authoritative.
- No live GUI verification was performed for these follow-up changes; static
  and unit checks passed.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **67/67**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `git diff --check`: clean.

## Fullscreen control-bar pointer stability fix, December 18, 2026

- Maintainer reported that toggling fullscreen while the pointer was over the
  control bar could let the stationary pointer drift onto the adjacent Open
  button after the window expanded, selecting/opening the file picker on a
  second quick press. A captured screenshot showed the pointer still over the
  fullscreen icon while Open had the hover highlight.
- Root cause: GTK's synthetic post-layout motion event uses the widget-local
  pointer coordinates cached before the window resized, so after the fullscreen
  layout change pointer focus lands on the control that moved under those stale
  coordinates (Open). A subsequent press is dispatched to that stale focus
  target rather than re-picked from the new press coordinates.
- `src/ui/control_bar.zig`: added `setPointerSuppressed()`, which keeps the bar
  itself targetable while making all controls except the fullscreen button
  non-targetable, preventing hover/click drift onto neighboring controls.
  Added `fullscreenContains()` to hit-test the fullscreen button's current
  allocation.
- `src/app.zig`: applies suppression on fullscreen layout changes when the
  pointer is over the controls. An overlay motion controller ignores GTK's
  synthetic motion event (`GDK_CURRENT_TIME`/timestamp 0) and clears
  suppression only on real pointer motion. A capture-phase click gesture on the
  overlay swallows clicks while suppressed and redirects a click whose press
  and release both land on the fullscreen button's current bounds, so an
  immediate same-spot click still toggles fullscreen back.
- `build.zig`: exposed the existing `graphene1` module to the app root for
  `GtkWidget.computeBounds` hit-testing.
- Maintainer confirmed live that entering fullscreen from the icon and
  immediately clicking the same spot again works as intended, including normal
  pointer-motion re-arming.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **64/64**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `git diff --check`: clean.

## Phase 4 batch 5: Acceptance wrap-up and verification, December 18, 2026

- Live maintainer confirmations recorded across Phase 4:
  - Playlist panel list/next/prev/highlight behavior works.
  - Playlist panel slide animation works and CSS animations are smooth during
    playback after the render main-loop fix.
  - Toast timing and EOF behavior work as intended.
  - Batch 4 open chooser, drag-and-drop, reserved-key handling, and
    playback-undisturbed non-media drop rejection work.
  - Light/dark fallback remains confirmed from Phase 3.
- Added final edge-case tests: dropped audio-only files before render readiness
  load append-only (no replace), and directory paths are rejected by the media
  pre-check (`/tmp`).
- Probe 11 remains `In progress` pending explicit runtime small-window/fullscreen
  layout metrics with the expanded control bar (playlist, audio, subtitle, open
  buttons); the measured control-bar minimum still drives window minimum size
  and the playlist panel bottom inset.
- No specification changes were required for Phase 4.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **64/64**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- Full `overlay_style.zig` stylesheet parsed with headless GTK `CssProvider`:
  zero errors.
- `git diff --check`: clean.

## Phase 4 batch 4: Open chooser, drag-and-drop, and reserved keys, December 18, 2026

- `src/ui/input.zig`: added a `ReservedHandler` callback so reserved GUI keys
  dispatch to the app instead of handling quit inside `Input`; `Ctrl+O` opens
  the chooser, `Ctrl+Q` quits through mpv, and `Ctrl+,` remains consumed for
  Phase 5. All non-reserved keys continue forwarding to mpv, with only
  `Tab`/`Shift+Tab` deferred to GTK focus traversal.
- `src/ui/control_bar.zig`: added the localized open button
  (`document-open-symbolic`) and `open_file` handler.
- `src/app.zig`: added `GtkFileChooserNative` opening (modal/transient,
  multiple selection; first selected replace, rest append; local paths or
  non-local URIs via `GFile`) with response/teardown cleanup. Added a
  `GtkDropTarget` accepting `GFile` and `GdkFileList` drops; dropped files are
  append-only through the pending queue, pre-checked before any mpv command,
  and rejected non-media files are reported by toast without disturbing
  playback. Reserved actions, open-button action, and chooser file gathering
  are wired.
- `src/bootstrap/pending.zig`: queue entries now carry replace/append intent;
  `accept` preserves CLI/chooser replace semantics while `acceptAppend` queues
  or loads drops as append-only, including before render readiness. Added tests
  for queued/direct drops and CLI replace ordering.
- `src/controller/media_filter.zig`: GIO content-type + extension fallback
  pre-check with local-directory rejection and unit tests for media,
  playlists, URLs, and non-media files.
- No live GUI interaction was performed; native chooser behavior, drag-and-drop
  from the desktop, reserved-key behavior, and playback-undisturbed rejection
  remain for live verification.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **63/63**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- Full `overlay_style.zig` stylesheet parsed with headless GTK `CssProvider`:
  zero errors.
- `git diff --check`: clean.

## Phase 4 batch 3: Loading/error states and feedback toasts, December 18, 2026

- Added `src/ui/status_overlay.zig`: prebuilt Pearl `status(.pending)` and
  `status(.failure)` overlays, non-targetable and excluded from window
  measurement, with pending/failure/hidden state transitions.
- Added `src/ui/toast.zig`: minimal Pearl-styled transient overlay (libpearl
  0.1.1 has no toast widget) with a 2 s tick-driven lifetime, localized text,
  non-interactive presentation, and shutdown safety.
- Added `src/controller/feedback.zig`: pure feedback reducer for volume, mute,
  pause, speed, and audio/subtitle track changes, with baseline resets around
  file loads, suppression of load/idle pause and track transitions, and tests.
- Wired `src/app.zig`: `START_FILE` shows the static pending status; successful
  `FILE_LOADED` clears status; `END_FILE`/`IDLE` clear pending state and blank
  the surface; `END_FILE` error shows localized `status(.failure)` with
  `mpv_error_string`; context-creation failure preserves the video-output
  failure status. Failed playlist items report failure through a toast when
  another playlist entry follows, relying on mpv’s upstream auto-advance.
  Command/load rejection logs and reports through toasts. EOF remains driven by
  `eof-reached`/`idle-active` with no `keep-open` override.
- Added feedback toasts for pause/mute/volume/speed/track changes, seekbar seek
  releases, and external mpv seeks (`MPV_EVENT_SEEK` → `PLAYBACK_RESTART`).
  Volume/mute/pause/speed/track messages come from cache changes; seek messages
  use the seek target/updated time. All strings route through
  `i18n.tr`/`i18n.format`.
- Extended `src/controller/playlist.zig` with `hasNextAfterId` (with active-index
  fallback) and test coverage, and added toast styling to
  `src/ui/overlay_style.zig`.
- Maintainer confirmed live that toast timing and EOF behavior work as
  intended. Pending/failure visuals (including light/dark readability) and
  failed-playlist auto-advance reporting remain for live verification.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **60/60**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- Full `overlay_style.zig` stylesheet parsed with headless GTK `CssProvider`:
  zero errors.
- `git diff --check`: clean.

## Playback render main-loop fix, December 18, 2026

- `src/ui/surface.zig`: pass `MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME = 0` to
  `mpv_render_context_render()` from `GtkGLArea::render`. With mpv's default
  (blocking enabled) and `--video-timing-offset=0.05`, each video frame could
  block the GTK main thread until the frame's target display time, stalling
  GTK frame-clock work such as CSS transitions while video played. Disabling
  the blocking wait keeps video rendering on the GTK render signal without
  sleeping the main loop; the option override set (§5.1) is unchanged.
- Maintainer confirmed live that CSS animations are smooth while video is
  playing with this fix. A/V sync remains for the maintainer to verify in normal
  playback.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **55/55**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `git diff --check`: clean.

## Phase 4 batch 2: Audio and subtitle track menus, December 18, 2026

- Added `src/controller/tracks.zig`: owns audio and subtitle track mirrors parsed
  from mpv's `track-list` NODE (`id`, `title`, `lang`, `codec`, `selected`,
  `external`, `forced`, `default`), ignoring video tracks per the Phase 4
  audio+subtitle scope. Labels prefer title, then language, then codec, with
  `selectedId(kind)` and ownership/clear paths covered by unit tests.
- Extended `State` (`src/controller/state.zig`) with the `track-list` (NODE)
  observer, startup seeding, and NONE/invalid clearing; tests build a mixed
  video/audio/subtitle node tree and verify parsing and selected-track lookup.
- Added `src/ui/track_menu.zig`: reusable popover menu for a track kind with an
  icon button, Pearl `menuItem` rows, selected check glyph, localized
  `No audio` / `No subtitles` / `Track {id}` fallbacks, and click dispatch by
  track ID. Popovers attach to their button, appear above the control bar
  without an unstyled arrow, autohide, and are closed on shutdown/control hide.
- Wired audio and subtitle buttons into `ControlBar` (`src/ui/control_bar.zig`,
  `pearl-audio-headphones-symbolic` / `media-view-subtitles-symbolic`,
  `Audio track` / `Subtitles` tooltips); buttons are insensitive when the
  current file has no tracks of that kind, and menus refresh on every
  `track-list` update. App (`src/app.zig`) issues standard
  `set aid <id>` / `set sid <id>` commands, including `aid no` / `sid no` for
  the off choice, reports rejected commands through the existing failure path,
  and holds the control bar/cursor visible while a menu is open.
- Added check-icon color styling in `src/ui/overlay_style.zig`. All new strings
  go through `i18n.tr`/`i18n.format`. No live GUI interaction was performed;
  popover styling/position, track switching with a multi-track file, and
  light/dark readability remain for live verification.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **55/55**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- Full `overlay_style.zig` stylesheet parsed with headless GTK `CssProvider`:
  zero errors.
- `git diff --check`: clean.

## Phase 4 playlist panel slide animation, December 18, 2026

- `src/ui/playlist_panel.zig`: the panel stays mapped like the control bar and
  toggles the `.onda-playlist-hidden` class instead of `GtkWidget:visible`,
  with `can-target`/`can-focus` disabled while hidden. This allows GTK CSS
  transitions to run on open/close and keeps the panel's keyboard/pointer
  targetability in sync with visibility.
- `src/app.zig`: marked the panel as not measured by the overlay
  (`gtk_overlay_set_measure_overlay(panel, 0)`) so the mapped-offscreen panel
  does not raise the window's minimum layout size.
- `src/ui/overlay_style.zig`: added matching directional slide transitions for
  the right-side panel. Visible state eases in from `translateX(360px)` to 0
  over `250ms cubic-bezier(0.25, 1, 0.5, 1)` with opacity `200ms ease`; the
  hidden class slides out over `200ms cubic-bezier(0.4, 0, 1, 1)` with
  opacity `160ms ease-in`. Light/dark shadow rules remain on the panel.
- No live GUI interaction was performed here; the animation remains for the
  maintainer to verify visually.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **51/51**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- Full `overlay_style.zig` stylesheet parsed with headless GTK `CssProvider`:
  zero errors.
- `git diff --check`: clean.

## Phase 4 batch 1: Playlist mirror and side panel, December 18, 2026

- Added `src/controller/playlist.zig`: owns the mirrored playlist entries
  parsed from mpv's `playlist` NODE (`filename`, optional `title`, `id`,
  `current`, `playing`), current position, and count. Display labels prefer a
  non-empty title and otherwise use the local filename basename (URLs stay
  intact). `Mirror.activeIndex` validates the current position against the
  entries; replacement/clear ownership and display fallback are unit-tested.
- Extended `State` (`src/controller/state.zig`) with observers and reducers for
  `playlist` (NODE), `playlist-pos` (INT64), and `playlist-count` (INT64)
  (§5.3), including startup seeding and NONE clearing; tests cover parsing the
  playlist node and caching position/count.
- Added `src/ui/playlist_panel.zig`: right-side overlay panel using a Pearl
  card, localized title with count and close button, empty state, and a
  `Gio.ListStore` of `Gtk.StringObject` items with its own
  `GtkSignalListItemFactory` (index + title rows using Pearl row styling, not
  `libpearl.listBind`). A `GtkSingleSelection` supplies the current-item
  highlight from `playlist-pos`; row activation issues
  `playlist-play-index <n>`; the current row scrolls into view when the panel
  opens; callbacks are shutdown-guarded.
- Wired the panel into `App` (`src/app.zig`) with playlist property-change
  updates, control-bar playlist toggle (`src/ui/control_bar.zig`,
  `view-list-symbolic` with active/tooltip sync), pointer hover/cursor
  exemption for the panel region, and a bottom margin above the control bar.
  Next/previous transport commands and mpv-owned playlist replace/append
  semantics remain unchanged.
- Added panel styling to `src/ui/overlay_style.zig` matching the control-bar
  translucent container, border, and light/dark shadow, plus list-index and
  selected-row text contrast. GTK CSS rejects `2ch`, so the index column uses
  `min-width: 24px`.
- All new strings go through `i18n.tr`/`i18n.format`. No live GUI interaction
  was performed (desktop interaction avoided); visual layout, click-to-play,
  highlight updates, light/dark readability, and small-window fit remain for
  live verification.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **51/51**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- Full `overlay_style.zig` stylesheet parsed with headless GTK `CssProvider`:
  zero errors.
- `git diff --check`: clean.

## Phase 3 code review fixes, December 18, 2026

- `src/app.zig`: `applyVideoSizing` now clears `applied_video_width`/
  `applied_video_height` when cached video dimensions are unavailable or
  invalid, and the start/end/idle event path resets them so a following file
  with the same resolution still receives initial sizing after a window resize.
- `src/main.zig`: initialize i18n before early `--config-dir` parsing and route
  the `--config-dir` error messages through `i18n.tr`; early failures still log
  an error and exit 2.
- `src/app.zig`: read `gtk-application-prefer-dark-theme` through a boolean
  `GValue` instead of relying on an implicit boolean-to-int conversion.
- `src/ui/control_bar.zig`: added a `shutting_down` guard and `shutdown()`
  method, called from App teardown; control-bar event callbacks now stop
  touching widgets/handlers after shutdown.
- Maintainer confirmed live that the light/dark appearance fallback works
  appropriately. Runtime overlay/cursor/probe 11 checks remain as previously
  recorded.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **47/47**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `onda --config-dir=` exits 2 with the localized error message.

## Test-only `--config-dir` override, December 18, 2026

- Added `--config-dir=DIR` parsing in `src/bootstrap/cli.zig` and applied in
  `src/main.zig` before `gtk.init()`/`pearl.init()`/mpv initialization: sets
  `XDG_CONFIG_HOME` for this process only after resolving `DIR` against the
  process cwd, so GTK settings/theme and mpv user config can be tested from a
  temporary directory without modifying `~/.config`.
- Empty values and resolution/export failures log an error and exit nonzero.
  `--` still ends option parsing, and `cli.parse` recognizes the option without
  reporting it as unknown. Updated `--help` usage text.
- Updated spec §10.2, `docs/ONDA.mmd`, and recorded the amendment in
  `docs/REVIEW.md`.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **47/47**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- Runtime GUI verification not run (no display/config mutation); the override is
  ready for the maintainer to test light mode with a temporary config dir.

## Phase 3 batch 5: Light/dark appearance fallback, December 18, 2026

- Added `src/controller/appearance.zig`: pure mapping from GTK's
  `gtk-application-prefer-dark-theme` setting to Pearl's `pearl-dark` /
  `pearl-light` scope and `theme.dark` / `theme.light` palette.
- App now reads `Gtk.Settings:gtk-application-prefer-dark-theme` at startup and
  listens for live changes. Applying an appearance calls
  `pearl.Style.setPalette` with the selected scope/palette and swaps the
  window's `pearl-dark` / `pearl-light` classes; the overlay's `--pearl-*`
  tokens inherit the active palette. The initial light appearance is applied
  before the window is created so startup does not flash the dark palette.
- Added a light-scope dark outline shadow to `.onda-control-bar` so the
  floating bar remains distinguishable over bright video; all other overlay
  colors still come from Pearl palette tokens.
- Per spec §9.5 / probe 5 fallback, this uses GTK's prefer-dark setting instead
  of the unavailable committed-appearance accessor. Following the user's custom
  Pearl/GTK palette and live committed appearance (`appearance_client`) is
  deferred to the next phase along with menus and the rest of MVP polish.
- No runtime GUI visual check performed (desktop interaction avoided); live
  verification of both appearances and overlay readability remains for the
  user.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **46/46**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- Final overlay stylesheet parsed with zero headless GTK `CssProvider` errors
  (including the new light scope selector).

## Phase 3 batch 4: Cursor autohide, December 17, 2026

- Added `src/controller/cursor_autohide.zig`: pure cursor-autohide state
  machine implementing mpv's `cursor-autohide` policy (`no`, `always`, or a
  delay in milliseconds) plus `cursor-autohide-fs-only`, with pointer-activity
  resets, control-region hold, backward-clock safety, and unit tests.
- Extended `State`/`property_specs` to seed and observe `cursor-autohide`
  (`MPV_FORMAT_STRING`) and `cursor-autohide-fs-only` (`MPV_FORMAT_FLAG`).
  Verified with mpv 0.42/libmpv that `cursor-autohide` reports `"1000"`,
  `"no"`, `"always"`, or a numeric millisecond string and that fs-only is a
  flag.
- `Input` now reports pointer-specific activity (video enter, coordinate-
  changing motion, button press/release, scroll) separately from keyboard
  activity. App syncs the cursor state on the existing 16 ms poll and on
  pointer/fullscreen/option changes, setting the video surface's cursor to
  `"none"` while hidden and clearing it when visible. Because the hidden cursor
  is applied only to the video widget, the control bar keeps its normal cursor;
  cursor state is also held visible while the pointer is over controls or the
  seekbar is dragging.
- No runtime GUI visual check performed (desktop interaction avoided);
  fullscreen/windowed autohide and the controls exemption remain for the user
  to verify live.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **45/45**.
- `zig build test -Doptimize=ReleaseSafe`: pass.

## Seekbar visual responsiveness, December 17, 2026

- Lowered `seekbar.throttle_ms` from 100 ms to 50 ms (~20 Hz) and added
  `tick_poll_ms = 16`; App's seek tick now polls at 16 ms while the seekbar
  still enforces the 50 ms publish interval. Updated seekbar throttle test.
- Updated spec §3 item 7/§9.2 and recorded the amendment in
  `docs/REVIEW.md`; no runtime GUI verification run (no desktop interaction).

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **38/38**.
- `zig build test -Doptimize=ReleaseSafe`: pass.

## Keyboard routing change, December 17, 2026

- Updated `src/ui/input.zig`: keyboard events are now forwarded to mpv
  regardless of which GTK control widget has focus; only unmodified
  `Tab`/`Shift+Tab` (including keypad Tab) defer to GTK focus traversal.
  Pointer routing remains bounded by the video surface/control-bar hit areas.
  Added unit test for the Tab traversal key predicate.
- Updated spec §1.2, §3 item 8, §7.2, §7.4, `docs/ONDA.mmd`, and
  `docs/REVIEW.md`.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **38/38**.
- Runtime GUI verification not run (no desktop interaction); keyboard behavior
  remains to be checked in an approved session.

## Phase 3 batch 3 follow-up: CSS transform transition, December 17, 2026

- Replaced the `GtkRevealer` wrapper with a CSS class transition on the
  control-bar island: `.onda-control-bar` transitions `transform 250ms
  cubic-bezier(0.25, 1, 0.5, 1)` and `opacity 200ms ease`; adding
  `.onda-controls-hidden` moves it down 260px and fades it to 0. GTK's CSS
  parser rejects percentages/`calc()` in `translateY()` (verified with
  `CssProvider` parsing-error), so the hidden offset uses a fixed distance plus
  opacity.
- Split entry and exit timing because GTK applies the transition from the
  destination style: the visible state keeps the ease-out entry, while
  `.onda-controls-hidden` declares `transform 200ms cubic-bezier(0.4, 0, 1, 1)`
  and `opacity 160ms ease-in`. The shared ease-out curve moved the bar fully
  below the viewport in about 29ms, making hiding look instant; ease-in keeps
  the exit slide visible for roughly 110ms before it clears the viewport.
- Control-bar root stays in the overlay with its original margins/alignment and
  remains mapped; show/hide toggles the CSS class plus `can-target`/`can-focus`
  (hidden widgets don't intercept pointer input or receive Tab focus), and
  hiding returns focus to the video. Repeated toggles no longer depend on
  `GtkRevealer` child visibility state.
- Fixed pointer-over-controls latching after pointer interaction: GTK updates
  `GtkEventControllerMotion:contains-pointer` after emitting `leave`, so the
  previous `containsPointer()` check in `onControlsLeave` observed stale true
  and disabled auto-hide. `leave` now clears pointer-over-controls
  unconditionally.
- Verified the final stylesheet parses with zero `CssProvider` errors (including
  the split exit transition).
- No runtime GUI visual check performed (desktop interaction avoided); live
  verification of the auto-hide timer and entry/exit animation remains for the
  user.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **41/41**.
- `zig build test -Doptimize=ReleaseSafe`: pass.

## Phase 3 batch 3: Floating controls hide on pointer idle, December 17, 2026

- Added `src/controller/overlay_visibility.zig`: pure idle-visibility state
  machine with 2500 ms timeout, pointer-over-controls hold, seek-drag hold,
  activity/show transitions, backward-clock safety, and unit tests.
- App now tracks pointer/key/scroll/click activity (via `Input` activity
  handler and control-bar motion controller), runs the visibility tick from the
  16 ms timer, hides the control bar when idle (removing pointer targeting and
  focus), and restores it on activity. Seek dragging keeps controls visible;
  pointer-over-controls keeps them visible.
- `Input` reports coordinate-changing pointer motion, button press/release,
  scroll, and key presses as activity; duplicate stationary motion events do
  not reset the idle timer.
- No new spec change required (Phase 3 acceptance already requires pointer/key
  restore and floating controls hiding on pointer idle).

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **41/41**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- Runtime GUI verification not run (no desktop interaction); restored-controls
  behavior in windowed/fullscreen remains for an approved session.

## Phase 3 batch 2: Window sizing, layout, and fullscreen, December 17, 2026

- Added `src/controller/window_sizing.zig`: initial window sizing from video
  display dimensions with a 1280×720 cap preserving aspect ratio, plus
  `atLeast` minimum clamping; unit tests cover common resolutions and invalid
  inputs.
- Extended state cache to observe `video-params` (NODE, id 17), parse `dw`/`dh`
  into `video_display_width`/`height`, seed from `getPropertyNode`, clear on
  `MPV_FORMAT_NONE`, and handle reducer parsing; added reducer test.
- App now derives the minimum window size from the control bar's measured
  minimum (`GtkWidget.measure`, including margins), applies it with
  `gtk_widget_set_size_request`, and applies initial/default window size from
  cached video display dimensions on load, `VIDEO_RECONFIG`, and
  `video-params` property changes when dimensions change (clamped to the
  minimum). Existing fullscreen/window-scale/minimize/maximize bridges remain.
- Probe 11: cap chosen as 1280×720; minimum layout metric is derived from the
  control bar measurement rather than hard-coded. Runtime visual verification
  of small-window and fullscreen transitions was not run in this session
  (desktop interaction avoided); recorded as in progress in `docs/PROBES.md`.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **37/37** (adds window-sizing tests, state
  `video-params` reducer assertions, and main test import).
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig build -Doptimize=ReleaseSafe`: pass.

## Phase 3 batch 1: UI shell, overlay styling, and fullscreen button, December 17, 2026

- Extracted the control bar widget tree, local widget state caching, and
  callback wiring into `src/ui/control_bar.zig`; App keeps playback/seekbar
  state and command execution behind a handler table.
- Added `src/ui/overlay_style.zig`: onda-local CSS provider at priority 602
  (above libpearl's component provider 601) styling `.onda-control-bar` with a
  translucent Pearl container background, border, radius, padding, shadow, and
  readable secondary text; removed in App teardown.
- Added the fullscreen icon button (`cycle fullscreen`) with dynamic
  `view-fullscreen-symbolic`/`view-restore-symbolic` icon, tooltip, and
  accessible name following the cached `fullscreen` property. Pearl 0.1.1 has
  no fullscreen icon; both standard symbolic names are present in the system
  icon themes (`Adwaita/symbolic/actions/`, `char-white/actions/symbolic/`).
- Updated spec §9.1/§12 Phase 3, `docs/ONDA.mmd`, and `docs/REVIEW.md` for the
  fullscreen button and overlay CSS priority.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **35/35** (adds compile tests for
  `ui/control_bar.zig` and `ui/overlay_style.zig`).
- `zig build test -Doptimize=ReleaseSafe`: pass.
- Runtime GUI verification not run (no desktop interaction); visual check of
  overlay styling/icon rendering remains for an approved session.

## Repository layout cleanup, December 17, 2026

- Reorganized `src/` into architecture-aligned subdirectories:
  - root: `main.zig`, `app.zig`
  - `bootstrap/`: `cli.zig`, `i18n.zig`, `pending.zig`
  - `player/`: `player.zig`, `events.zig`, `mpv_node.zig`
  - `controller/`: `state.zig`, `seekbar.zig`, `window_bridge.zig`
  - `ui/`: `input.zig`, `surface.zig`
- Updated all local `@import` paths, `src/main.zig` test imports, and
  documentation path references.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **33/33**.
- `zig build test -Doptimize=ReleaseSafe`: pass.

## Phase 2 batch 6: Stability wrap-up and code review, December 17, 2026

Code-review fixes:

- `src/controller/seekbar.zig`: `formatTime` now rejects finite values beyond the
  `u64` range before `@intFromFloat`, avoiding a panic; added a regression
  assertion for very large durations.
- `src/app.zig`:
  - Cache rendered play/pause icon state, volume slider value/sensitivity, and
    volume icon state so high-frequency playback events do not call GTK setters
    when nothing changed.
  - Remove the 100 ms seek-tick timeout source in `beginTeardown`; the tick
    callback also returns `SOURCE_REMOVE` once shutting down.
  - Track the first `window-scale` observer notification separately from
    later changes so a repeated same-value binding (`set window-scale 1`) still
    resizes the window after manual resize.
  - Track render-surface readiness and clear the failure overlay on
    `FILE_LOADED` when video output is available, so recovery from a playback
    error does not leave a stale failure status; context-failure status remains
    visible when video output is unavailable.
- Housekeeping: updated README implementation status; added SPDX headers to
  `build.zig`, `build.zig.zon`, and `bindings/mpv.h`.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **32/32**.
- `zig build test -Doptimize=ReleaseSafe`: pass.
- `zig build -Doptimize=ReleaseSafe`: pass.
- `./zig-out/bin/onda --help` loop: **80/80** iterations exited 0 with
  `Usage: onda` and no main-context ownership race warning.
- Maintainer runtime verification: multiple 6–8 minute playback sessions
  completed with no issues.

## Phase 2 batch 5: Mouse/wheel forwarding and window bridges, December 17, 2026

- Input forwarding (`src/ui/input.zig`):
  - GLArea `GtkEventControllerMotion` forwards `mouse <x> <y>` in VO-space
    physical pixels using the same GTK integer scale factor as the render
    viewport; duplicate coordinates are suppressed.
  - `GtkGestureClick` forwards raw button down/up via `keydown`/`keyup MBTN_*`
    after `mouse <x> <y>` (focus is grabbed on press); GDK double-click events
    are not forwarded and mpv synthesizes `MBTN_*_DBL` from consecutive downs.
    GDK button numbers map to mpv `MBTN_*` names including back/forward and
    extra buttons; modifiers are preserved.
  - `GtkEventControllerScroll` forwards `keypress WHEEL_UP|DOWN|LEFT|RIGHT
    <scale>` with modifiers; wheel-unit detents pass through 1:1 and
    surface-unit touchpad deltas are normalized by `/10` (clamped to 1, matching
    mpv's Wayland VO axis handling).
  - Added pure helper unit tests for button numbering, logical→physical
    rounding, wheel normalization, and modified key names.
- Window bridges (`src/controller/state.zig`, `src/app.zig`, `src/controller/window_bridge.zig`):
  - Added observe/seed/cache/reducer support for `window-scale` (DOUBLE),
    `window-minimized`, and `window-maximized` (FLAG); property changes drive
    GTK, with applied-state tracking so unchanged initial notifications do not
    re-apply actions.
  - `window-scale` computes window size from mpv `dwidth`/`dheight` × scale and
    calls `gtk_window_set_default_size`; `window-minimized`/`window-maximized`
    call GTK minimize/unminimize and maximize/unmaximize.
  - `ontop` is not supported: GTK4 has no keep-above API and review decided not
    to add X11-only EWMH support (Pearl/Devario target Wayland); it is an
    accepted no-op ceiling on both backends (§7.6). Removed the earlier
    `src/x11_ontop.zig`/`X11` link. Spec §5.3, §7.5, §7.6 and `docs/ONDA.mmd`
    were updated; review recorded in `docs/REVIEW.md`.
- Probe 3 resolved (`docs/PROBES.md`):
  - mpv 0.42 `mouse <x> <y> [<button> [<mode>]]` supports `mode=single|double`
    only; with a button it dispatches a complete artificial click, not raw
    down/up. Raw down/up + mpv double-click synthesis use `mouse <x> <y>` +
    `keydown`/`keyup MBTN_*`. This conflicts with §7.1's wording ("raw down/up
    via mouse ... <mode>"); reported, spec left unchanged.
  - Coordinate mapping verified: DP-2 (scale 1.0), pointer global (984,550) in
    window (58,10) → widget logical (926,540) → mpv `mouse x=926 y=540`.
    HDMI-A-1 (scale 1.300781), window (1978,10) 1409×811,
    `gtk_widget_get_scale_factor()=2`, `gdk.Surface.getScale()=1.300781`;
    pointer (2800,200) → logical (822,190) → physical (1644,380) logged as
    `Run command: mouse ... x="1644" y="380"`; FBO 2818×1622 = allocation×2.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **32/32**.
- Runtime on Wayland (`wlrctl`, screenshots, mpv log with test bindings):
  - Motion forwarded `mouse` commands; left/right clicks logged
    `keydown`/`keyup MBTN_LEFT`/`MBTN_RIGHT` and ran bound `cycle pause`/`set
    volume`; two left clicks 80ms apart fired `MBTN_LEFT_DBL` binding; wheel
    scroll logged `keypress WHEEL_DOWN` and mpv processed it.
  - Pointer motion/click over the control bar produced no mpv input forwarding.
  - Floating window (640×360 video): initial 800×450; `set window-scale 0.5`
    → 320×180; `set window-scale 1` → 640×360; `cycle window-maximized` →
    maximized 1868×1076 and second cycle → floating; `cycle window-minimized`
    → minimized; global unminimize + second cycle restored.
- SIGTERM/window close exited 0; no command/timer/GL errors in app output.

## Phase 2 batch 4: Control bar controls and seekbar UI, December 17, 2026

- Control bar now has a seekbar row (custom `GtkScale`, elapsed/remaining time
  labels, reserved hover-target label row) and a transport row with dynamic
  play/pause icon, mute button, and a 0–100 volume `GtkScale` beside the
  existing prev/next/stop buttons.
- Seekbar UI is wired to `seekbar.Seekbar`: pointer click/drag uses claimed
  click gesture + motion controller, suppresses observed time while dragging,
  seeks on release via `seek <percent> absolute-percent`, throttles updates at
  100 ms via a 100 ms GLib tick source, disables when unseekable/duration
  unknown, and shows the hover/drag target time in the viewfinder row near the
  pointer.
- Dynamic state updates: play/pause glyph follows `pause`/`idle-active`;
  volume glyph uses Pearl `volumeSymbol` and follows `mute`/`volume`; controls
  send standard mpv commands (`cycle pause`, `cycle mute`, `set volume`,
  `seek`, playlist/stop commands) with existing rejected-command reporting.
- Added time formatting helper/tests in `src/controller/seekbar.zig`; fixed mute command
  argument list to pass `"cycle"` and `"mute"` separately.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **29/29**.
- Runtime with pointer injection (`wlrctl pointer`, screenshots, mpv log):
  - Hovering seekbar displayed target `00:15` at ~50% and click issued a seek
    to the clicked position.
  - Play/pause button toggled `cycle pause`, mute button logged `cycle mute`,
    volume click logged `set volume 54`; icons/progress updated.
  - Close window, SIGTERM, and Ctrl+Q while playing exited 0 with no timer/GL
    warnings.

Follow-up seekbar transition fix: changed the seekbar release command to
`seek <seconds> absolute` (allowed by §5.2). mpv's `absolute-percent` defaults
to keyframe seeks, so the test video (keyframes at 8.33/16.67/25 s) jumped to
8.33 s for a 15 s click; `absolute` is exact by default. Also added a
post-release seek latch (`seek_latched`/`seek_restarted`) that suppresses stale
pre-seek `time-pos` events until `MPV_EVENT_SEEK` → `PLAYBACK_RESTART` → a new
`time-pos` change, preventing the seekbar/time labels from snapping back to
the old position. Verified click at 50% logged
`seek target="15.000000" flags="absolute"`, playback restarted at 15.000000,
and the UI showed 00:15 at the clicked position.

Stop/idle frame cleanup: `Surface` now holds a `blank` flag; `App` sets it on
`END_FILE`/`IDLE` and clears it on `START_FILE`. `areaRender` clears the bound
FBO to black when blank, and queues a render on the transition. Verified with
screenshots: Stop clears the previous video frame to black, and loading a new
file afterwards renders normally. The apparent stop-button "freeze" was
investigated: `mpv_command("stop")` returned in 0 ms and Ctrl+Q/window-close
after Stop exited in ~330 ms with local h264/nvdec + PipeWire. It is the
intentional §7.2 focus guard: clicking a GTK button moves focus to it, so mpv
binding `q` is not forwarded until the video surface is focused again;
reserved `Ctrl+Q` remains the global quit shortcut.

## Phase 2 batch 3: Seekbar state machine, December 17, 2026

- Added `src/controller/seekbar.zig` (display-free pure state machine for §9.2):
  - Enables only when duration is known/finite/positive and `seekable` is true; disables/cancels drags otherwise.
  - Throttles observed `time-pos` display updates to 100 ms with `tick(now_ms)` for pending flush; publishes enable/duration/EOF changes immediately.
  - Drag latch: `beginDrag`/`dragTo` suppress observed time updates and update display fraction/time immediately; `endDrag` returns the release fraction for `seek <percent> absolute-percent`.
  - Tracks `eof_reached` without disabling seeking; exposes `view()` and `timeForFraction()` for the batch 4 seekbar/viewfinder UI.
- Added unit tests for enable rules, throttling/tick, drag latch/release, disable-while-dragging, and EOF.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **28/28**.

Follow-up startup race fix: `Player.wakeupCallback` and `Surface.updateCallback`
now schedule with `glib.idleAdd` instead of `g_main_context_invoke`.
`g_main_context_invoke` could acquire the default context and run directly on
the mpv thread before `g_application_run` owned it, producing
`g_application_run() cannot acquire the default main context because it is
already acquired by another thread!` (reproduced 12/80 `--help` runs before
fix; 0/80 after; `zig build run` starts and exits cleanly). Spec §8.1–§8.4
updated to require `g_idle_add` and record the ownership rationale (see
`docs/REVIEW.md`).

## Phase 2 batch 2: State cache and event wiring, December 17, 2026

- Added `src/controller/state.zig`: display-free read-only cache/reducer with Phase 2
  scalar fields (`pause`, `time-pos`, `duration`, `eof-reached`, `idle-active`,
  `seekable`, `volume`, `mute`, `speed`, `fullscreen`), owned
  filename/path/media-title strings, loading/seeking flags, and 13 property
  observer descriptors. Supports seeding from sync `Player` getters, property
  change reduction (including `MPV_FORMAT_NONE` clearing and format checks),
  and lifecycle event reduction (start/loaded/idle/seek/restart/end-file).
- Wired `App`: registers all Phase 2 observers before first load, seeds cache,
  routes `onPlayerEvent` through `events.zig` + `state.zig`, keeps fullscreen
  bridge driven by cached state, logs mpv warn/error log events and queue
  overflow, and reports `END_FILE` errors/rejected commands via the existing
  Pearl failure status overlay. Added translated failure strings.
- Added state reducer and descriptor unit tests.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **24/24**.
- Runtime: normal video playback and `q` exit 0; `f`/`Escape` fullscreen
  property bridge works through cache; missing file produces `END_FILE` error
  log, keeps app alive, and closes cleanly; temporary instrumentation (removed)
  confirmed cache updates for `pause`, `duration`, `time-pos`, and `filename`.

## Phase 2 batch 1: Player property/event foundation, December 17, 2026

- Added `src/player/mpv_node.zig`: recursive `mpv_node` parser into owned Zig tagged
  union values (`none`, `string`, `flag`, `int64`, `double`, `array`, `map`,
  `bytes`), string/key copies via the player allocator, depth/item/byte bounds,
  `parseAndFree` using `mpv_free_node_contents`, idempotent `deinit`, and
  borrow-style `mapGet`.
- Added `src/player/events.zig`: typed event decoders for `PROPERTY_CHANGE` (with
  format-checked `flag`/`int64`/`double`/`string`/`node` accessors),
  `LOG_MESSAGE`, `START_FILE`, `END_FILE`, `CLIENT_MESSAGE`, `COMMAND_REPLY`,
  and `eventName`.
- Extended `src/player/player.zig`: typed property getters
  (`getPropertyFlag`/`Int64`/`Double`/`String`/`Node`), setters
  (`setPropertyFlag`/`Int64`/`Double`/`String`), `unobserveProperty`, active
  handle checks, and owned-string/node return contracts. `getPropertyString`
  copies mpv strings before `mpv_free`; `getPropertyNode` parses and frees mpv
  node contents.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **21/21**, including owner-copy/deinit tests for
  maps/arrays/bytes/error paths and property/file/client/log event decoding.
- Runtime smoke: video playback + `q` exit 0; `--help` exit 0.

## Phase 1 review fixes and localization, December 17, 2026

Applied fixes for the pre-merge review findings:

- `Pending`: preserve FIFO and CLI playlist semantics with audio-only exemption.
  An audio-only file is loaded immediately only when no earlier file is queued;
  queued files append after an exempt load, and when a video precedes an
  audio-only file both stay queued in order. Added mixed-order test.
- `Player.drain`: re-arm with `glib.idleAdd` instead of `g_main_context_invoke`;
  the latter calls directly when the main thread owns the default context,
  defeating the bounded-drain return. Wakeup callback still uses invoke.
- `Surface`: make the GLArea context current before render API cleanup
  (`set_update_callback`/`render_context_free`) in unrealize and teardown,
  queue an initial render after context creation, and log if current context
  cannot be established.
- `Surface`/`App`: context-creation failure now passes its error detail to
  `App`, which shows a Pearl `status(.failure, ...)` overlay with translated
  title/detail (hidden if a later context creation succeeds).
- `Input`: held keys store/match hardware `keycode` (with keyval fallback), so
  modifier changes between press/release do not strand `keyup`; send release-all
  on toplevel `is-active` loss as well as area focus leave. Added keycode test.
- Localization: added `src/bootstrap/i18n.zig` using the installed libpearl-i18n module
  (`pearl_i18n`: `catalog`, `locale`, `format`) wired in `build.zig`; loads
  `onda.mo` from user/XDG data dirs in locale preference order and falls back
  to English source strings. Routed CLI help, unknown-option error, control-bar
  tooltips, and context-failure status strings through `i18n.tr`/`i18n.format`.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **17/17** (including i18n fallback/format and mixed
  pending-order/keycode tests).
- Runtime: video/audio playback + `q`/`Ctrl+Q`/window close/SIGTERM exit 0;
  `SPACE` forwarded and mpv `pause` set to 1; no GL-current warnings.
- Context failure UI simulated with a temporary patch (removed): app stayed
  alive and exited cleanly on window close.
- Localization verified with a temporary pt_BR `.mo` in a temporary
  `XDG_DATA_DIRS`: `--help` and unknown-option message rendered translated;
  catalog removed afterwards. English fallback printed original text.
- Packaging remains deferred by maintainer decision.

## Phase 1 batch 6: Audio-only pre-realize exemption, December 17, 2026

Implemented the §10.3 load gate in a new display-free module and wired it into `App`:

- `src/bootstrap/pending.zig`: FIFO pending queue and `Loader` callback interface.
  `isAudioOnly` uses GIO content-type guessing (`g_content_type_guess` by
  filename/URL, stripping URL query/fragment) — MIME/extension pre-check, no
  file read and no mpv touch; accepts only certain `audio/*` types, excluding
  audio playlist types (`audio/x-mpegurl`, `audio/x-scpls`, `audio/x-ms-asx`);
  ambiguous/uncertain types wait for context (conservative, never stranded).
- `Pending.accept`: loads audio-only files immediately when context is not
  ready, queues everything else FIFO; first actual load of an invocation uses
  `replace`, later ones `append`. `Pending.release` drains queued files in FIFO
  order on context ready or context-creation failure and marks the gate open.
  App now delegates pending handling to `Pending`; removed the duplicate
  `context_ready` field and manual drain loop.
- Resolves the batch 3 known gap.
- Added 3 pending tests (audio-only classification, FIFO exemption/release,
  direct loading once ready).

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, **14/14**.
- Delayed-context runtime checks with temporary instrumentation (removed):
  - audio-only CLI file loaded immediately before context creation
    (`replace=true`), then context created; exit 0.
  - video CLI file waited; loaded `replace=true` only after context ready;
    exit 0.
  - mixed video+audio CLI: audio loaded immediately, video released after
    context ready; exit 0.
  - context failure (`ready=false`) released queued video; exit 0.
- Normal startup with audio-only and video files exits 0 on `q`.

## Phase 1 batch 5: Teardown and probe wrap-up, December 17, 2026

Implemented the §10.4 teardown sequence and wired all triggers:

- `Player`: split into `beginShutdown`, `clearWakeupCallback`,
  `invalidateIdles` (`glib.Source.removeByUserData`), and `terminate`;
  `deinit` composes them. `Surface` similarly exposes `beginShutdown`,
  `clearUpdateCallback`, `invalidateIdles`, `releaseRenderContext`, and
  `deinit`; unrealize clears the update callback and removes pending render
  idles before freeing the render context (§6.5, §8.4).
- `App`: added `beginTeardown` (stops input, sets player/surface shutting-down
  flags), `requestShutdown` for window close/`MPV_EVENT_SHUTDOWN`/SIGTERM
  (`glibunix2` signal source), and ordered teardown in `deinit`: clear mpv
  wakeup callback → clear render update callback → remove drain/render idles →
  free render context → `mpv_terminate_destroy` → destroy window/input, free
  pending, `Style.deinit`, unref GApplication. Window close-request is
  cancelled so GTK's window destruction happens at the end of the ordered
  sequence; a destroy handler clears the window pointer.
- `Input`: `shutdown` flag/stop; callbacks ignore events after teardown starts.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass (11/11).
- Runtime trigger checks with `/tmp/opencode/onda-long.mp4` (active playback):
  window close (`wlrctl toplevel close`), `q`, `Ctrl+Q`, and SIGTERM all
  exited with status 0. Temporary instrumentation (removed) confirmed the
  exact order: begin → clear wakeup → clear update callback → invalidate
  idles → free render context → terminate mpv → destroy window →
  Style/GApplication release, for SIGTERM, window close, and `q`.
- `--version`, `--help`, and unknown-option startup still behave as before.
- hwdec criterion: with `MPV_HOME=/tmp/opencode/mpv-hwdec` containing
  `hwdec=auto-safe`, log showed `Using hardware decoding (nvdec)`,
  `VO: [libmpv] 320x240 cuda[nv12]`, and temporary property probe reported
  `hwdec-current=nvdec`; without it, `hwdec-current=no`. (RTX 4070 SUPER,
  Wayland/GLES 3.2; no fallback needed here.)
- Fractional-scale check: moved an actively playing window from DP-2
  (scale 1.0) to HDMI-A-1 (scale 1.300781) with `aqueousctl window move`.
  Allocation 1409×811, `gtk_widget_get_scale_factor()=2`,
  `gdk.Surface.getScale()=1.3`, GtkGLArea resize/GL viewport 2818×1622 =
  allocation × integer scale factor; frames re-rendered and `q` exited 0.
- Probe wrap-up: ledger updated (5, 8, 12 resolved; 3 note); spec §6.4, §6.6,
  §9.1, §9.5, §13 amended and recorded in `docs/REVIEW.md`; diagram L node
  updated. §9.1 priority conflict reported: GTK APPLICATION priority is 600,
  below libpearl's component provider 601.

Deferred, not in this batch: §10.3 audio-only pre-realize exemption and mouse/
wheel forwarding (probe 3 coordinate mapping, Phase 2).

## Phase 1 batch 4: Input and window behavior, December 17, 2026

Added `src/ui/input.zig` and wired it into `App`:

- Explicit keyval→mpv key-name mapping (`keyName`): modifiers, special keys,
  F1–F24, keypad, printable Unicode text; modifier-only keys and unmappable
  keys dropped; unit tests for mapping/modifiers/reserved keys.
- Window-level `GtkEventControllerKey` in capture phase with focus guard
  (`area.hasFocus()`); GDK key press/release → `keydown`/`keyup`; held-key set
  drops GDK autorepeat; focus leave sends `keyup` release-all; pointer press on
  video grabs focus.
- Reserved GUI keys: `Ctrl+Q` sends mpv `quit` (app exits via
  `MPV_EVENT_SHUTDOWN`); `Ctrl+O` and `Ctrl+,` are consumed placeholders until
  Phases 4/5.
- `Player.observeProperty` / `Player.getPropertyFlag`; `fullscreen` property
  observer bridged to `gtk_window_fullscreen` / `unfullscreen`.
- `Surface`: GLArea resize queues render; window retains focus on initial
  present (`setFocus` + `grabFocus`).
- Discovered and recorded libmpv API defaults (`config=no`,
  `input-default-bindings=no`); added `config=yes` and
  `input-default-bindings=yes` overrides so user config/default bindings load.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass (11/11, including 3 new input tests).
- Runtime with temporary instrumentation + `wtype`/`wlrctl`:
  - `SPACE` → `pause` property changed `false`→`true`; key down/up forwarded.
  - `f` → `fullscreen` property true; `wlrctl toplevel find ... state:fullscreen`
    returned success; `Escape` reverted fullscreen (find failed).
  - `Ctrl+Q` exited the app with status 0.
  - Compositor maximize/unmaximize resize kept the app alive.
  - Temporary hide/show of the GLArea kept the app alive; focus moved to a
    control-bar button and `SPACE` activated the button instead of mpv (focus
    guard).
  - Mouse/wheel forwarding remains Phase 2 scope (§12).

## Phase 1 batch 3: Bootstrap, CLI and minimal UI, December 17, 2026

Added `src/app.zig` and `src/bootstrap/cli.zig`; `src/main.zig` now passes the real
`std.process.Init` argv to GApplication.

- App: GApplication `org.aqueous.Onda` with `handles_command_line` and
  `setVersion("0.0.0")`; window with libpearl Style, `GtkOverlay` (GtkGLArea
  main child + Pearl control bar overlay with previous/play-pause/next/stop
  icon buttons wired to standard mpv commands).
- Pending queue: files arriving before render-context readiness are queued FIFO;
  `Surface` now reports context ready/failure through a callback, and the queue
  is released on either outcome (first file `replace`, rest `append`).
- CLI: pure parser in `cli.zig` resolves relative paths against the command
  line's `cwd`, keeps URLs intact, reports unknown options to the caller's
  stderr and still starts, honors `--`, and detects `--help`/`-h`.
  `--version` is handled by GApplication.
- Added cli unit tests (relative path/URL, unknown options/`--`, help flag).
- Known gap: the §10.3 audio-only pre-realize exemption is not implemented yet;
  all files arriving before context readiness wait for the context result
  (context-failure release is implemented).

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, 8/8 tests.
- `./zig-out/bin/onda --version`: prints `onda 0.0.0`, exits 0.
- `./zig-out/bin/onda --help`: prints usage, exits 0 without opening a window.
- Temporary instrumentation (not committed) verified: file before realize queued
  then loaded `replace` after context ready; two files loaded `replace` then
  `append`; relative path from `/tmp/opencode` resolved to absolute; second
  instance invoked while primary ran exited 0 and primary loaded its files
  (`replace`/`append`); unknown option prints error and keeps running.

## Phase 1 batch 2: Surface render spike, December 17, 2026

Added `src/ui/surface.zig` implementing spec §6:

- `GtkGLArea` with both GL and GLES allowed, auto-render off, realize/unrealize/
  render signals connected.
- Render context creation on realize after `makeCurrent`; backend display handle
  via `gdkwayland4.WaylandDisplay.getWlDisplay` or
  `gdkx114.X11Display.getXdisplay`; `epoxy_eglGetProcAddress` callback;
  update callback coalescing to `g_main_context_invoke` -> `queueRender`.
- Render signal: `mpv_render_context_update`, query bound FBO via
  `epoxy_glGetIntegerv(GL_FRAMEBUFFER_BINDING)`, physical-pixel viewport from
  allocation × scale factor, `mpv_opengl_fbo{GL_RGBA8}`, `FLIP_Y=1`.
- Unrealize clears update callback before freeing the render context; pending
  render idles check `rc == null`/`shutting_down`.

Also fixed two runtime requirements discovered by the probe:

- `Player.init` sets `LC_NUMERIC=C` before `mpv_create` (libmpv refuses to create
  under a non-C numeric locale); this fixed `CreateFailed` on the local pt_BR
  environment.
- Added `vo=libmpv` as an explicit option override (§5.1) — without it mpv
  0.42 auto-probed `gpu-next` and opened a standalone VO instead of using the
  render context.

Temporary render probe (not committed) on the local Wayland session and under
`GDK_BACKEND=x11`:

- GtkGLArea realized with GLES 3.2 (`api.gles=true`); desktop-GL-only failed
  (`could not create GL context`).
- `mpv_render_context_create` succeeded; `VO: [libmpv]` and frames rendered
  (`surface.rc != null`, `surface.has_frame == true`); no unresolved GL proc
  logged.
- `mpv 0.42` render backend logs `libmpv_render` / legacy `gpu` renderer, no
  `gpu-next` logs.

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass (5/5 after adding surface declaration test).

## Phase 1 batch 1: Player wrapper, December 17, 2026

Added `src/player/player.zig` with the libmpv wrapper skeleton from spec §5 and
§8.1–§8.2:

- `Player.init` creates libmpv, applies exactly the four §5.1 overrides, calls
  `mpv_initialize`, sets the wakeup callback, and requests `"warn"` log level.
- Sync `Player.command` accepts arbitrary `[:0]const u8` argv, builds the
  NULL-terminated array, and maps mpv error codes to `MpvError` (full
  `MPV_ERROR_*` set plus `Unknown`); `errorString` wraps `mpv_error_string`.
- Wakeup callback only sets the atomic `drain_pending` flag and schedules
  `g_main_context_invoke`; `Player.drain` is the bounded main-thread drain
  (256 events) with re-arm. Callback idles check `shutting_down`.
- `Player.deinit` sets `shutting_down`, clears the wakeup callback, and calls
  `mpv_terminate_destroy` (render-context teardown comes with Surface).

Checks actually run:

- `zig build`: pass.
- `zig build test`: pass, 4/4 tests (option override set, error mapping,
  error strings, test-root import).
- Temporary runtime smoke (`Player.init` with the four overrides, `cycle pause`
  command, `Player.deinit`) passed locally; not retained in the test suite
  because §12.4 test scope is display-free pure logic.
- Player is not yet wired into the GApplication/window; no playback check yet.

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
