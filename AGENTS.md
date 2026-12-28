# Project instructions

onda is a GTK 4 video player in Zig, built on libpearl and libmpv. These instructions apply throughout the repository.

## Build and test

- Clone libpearl next to this repository; `build.zig.zon` reads it from `../libpearl`.
- Test with `zig build test -Dsystem-core=false` and build with `zig build -Dsystem-core=false`. Without that option, the build links the installed libpearl.
- CI also runs `zig fmt --check build.zig src tools` and requires the Zig version in `.zigversion`. It has no display, so tests must not need one.
- Add each new source file to the `test` block in `src/main.zig`. Tests in a file missing there can be skipped without an error.
- Try a build with `zig-out/bin/onda --config-dir=DIR FILE` to leave the user's settings alone. Close a running onda first, or it opens the file instead.
- Change the `gobject` and `translate_c` versions in `build.zig.zon` only together with libpearl's, so both use the same copy.

## Layout

| Path | Holds |
|---|---|
| `src/app.zig` | The application: window, events, startup and shutdown order |
| `src/player/` | libmpv wrapper: options, commands and events |
| `src/controller/` | State and logic without widgets: mpv state, settings, preferences, seekbar, theme |
| `src/ui/` | Widgets, key and pointer input, and the video surface |
| `src/bootstrap/` | Command line, translations, and files waiting for the video surface |
| `src/mpris.zig` | Desktop media controls |
| `po/`, `tools/i18n.zig` | Translations, and the tool that extracts, checks and compiles them |

## Language policy

- Write all implementation code in Zig, including new features, application logic, utilities, and build tooling wherever possible.
- Use Zig for tests where appropriate. Python may be used for testing, test harnesses, and validation scripts as needed; do not use Python for application implementation.
- HTML, CSS, and JavaScript are allowed for design mockups and interactive prototypes. This exception does not change the Zig policy for production application code.
- Outside the testing and mockup exceptions above, use any other language only when absolutely necessary because a required platform, dependency, or integration cannot reasonably be supported in Zig.
- Keep non-Zig integration code minimal, limit it to the required integration boundary, and document why it is necessary.
- Existing code in another language is not a reason to introduce more of it. Prefer Zig for new implementation and changes whenever feasible.

## Player rules

- Follow the fidelity principle: mpv owns playback; onda is a read-only projection and a sender of standard mpv commands. Do not add playback features that mpv lacks.
- Never call mpv or GTK from mpv callbacks; callbacks only schedule coalesced work on the main loop.
- Free the render context before calling `mpv_terminate_destroy`.
- mpv owns the key and mouse bindings. onda keeps only `Ctrl+O`, `Ctrl+Q` and `Ctrl+,`; do not add playback shortcuts.
- Options that `mpv.conf` must not change go in `option_overrides` in `src/player/player.zig`. Leave the rest at mpv's defaults.

## Repository workflow

- Never commit or push changes. Commits are made only through explicit user intent.
- Agents never merge pull requests. Leave changes in the working tree for the user to review and commit.
- When asked to investigate or diagnose, report findings and a proposed fix only; wait for an explicit request before editing files.
- Keep changes scoped to the request. Do not add local notes or personal paths/emails to tracked files.

## Translation catalogs

- Wrap user-facing strings in `i18n.tr` or `i18n.format` from `src/bootstrap/i18n.zig`. English is the source text.
- After changing a string, run `zig build extract-translations -Dsystem-core=false`. The tests fail while `po/onda.pot` is out of date.
- Do not hand-edit generated `.pot` files or translator-owned `.po` files once translation catalogs exist.
