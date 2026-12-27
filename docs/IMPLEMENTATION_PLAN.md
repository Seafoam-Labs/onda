# onda implementation plan

Status: implementation specification (v1, locked), December 16, 2026.
Name: onda. Application ID: `org.aqueous.Onda`.

This document is the build contract for a coding model. Every interface, option,
property, event, sequence and signature below is either verified against the
installed system / libpearl source, or explicitly marked **[PROBE]** as a Phase 1
verification task. Do not invent APIs that are not listed here; see §14.

---

## 1. Guiding principle — fidelity first

onda is **only an mpv wrapper**. It embeds libmpv in-process and presents a
libpearl (Pearl) interface. It holds **no playback logic**.

- **mpv owns all playback semantics**: decoding, hwdec, subtitles, audio sync,
  seeking, playlist behaviour, key/mouse bindings, scripts, Onda-scoped user
  configuration.
- **onda is a projection + command sender**: the GUI reads mpv state (read-only
  cache) and issues *standard mpv commands*. It never reimplements or alters what
  mpv does.
- **Support all mpv functionality**: the wrapper exposes a generic
  command/property/option passthrough, so any mpv capability is reachable — through
  the GUI projection, through mpv's own console/scripts (kept loaded), or through
  the Onda-scoped `input.conf`. The GUI is a *phased projection*, not a ceiling on
  capability. Unprojected features remain available via mpv itself.
- **Never create new player functionality**: no seekbar previews, no chapter
  auto-skip, no resume-position logic, no custom playlist semantics, no Haruna/
  Celluloid extras. If mpv does not do it, onda does not do it.

### 1.1 The only deliberate deviations (all documented)

| Class | Deviation | Why |
| --- | --- | --- |
| Embedding essentials | `idle=yes`, `terminal=no`, `vo=libmpv`, `config=yes`, `input-default-bindings=yes` | A GUI player must survive EOF/no-file, has no terminal, and the render API requires the libmpv VO. libmpv disables config and default bindings by default; Onda restores them within its scoped config directory. |
| Config isolation | `config-dir=$XDG_CONFIG_HOME/onda/mpv`; global mpv config ignored; non-`config-dir` §5.1 overrides re-applied after init | CLI-oriented `mpv.conf` must not break the embedded GUI or open a standalone mpv window. Onda-scoped config files remain available as an explicit opt-in. |
| Presentation substitution | `osc=no`, `osd-level=0`; libpearl chrome + Pearl feedback toasts | "Pragmatic Pearl": replace mpv's drawn-in-video OSC/OSD with Pearl widgets. |
| Playback default | `hwdec=auto-safe`, set before init and not re-applied | Software decoding of 4K60 video takes about two CPU cores. mpv falls back to software where hardware decoding is unavailable; Onda-scoped config and Preferences can change it. |
| GUI-only accelerators | Tiny reserved key set (§7.4) | mpv binds nothing for open/prefs/quit-GUI; these are onda's own GUI actions. |
| GUI lifecycle | Single instance, CLI forwarding, pending queue (§10) | Process/window management is the embedder's job, not mpv's. |

Everything else — playback, bindings, scripts, keep-open,
volume-max, ytdl — stays at **upstream defaults** unless changed by mpv config in
Onda's scoped directory. Onda loads `mpv.conf`, `input.conf`, and scripts only
from `$XDG_CONFIG_HOME/onda/mpv`; the global CLI mpv configuration (`/etc/mpv`,
`~/.config/mpv`, `MPV_HOME`) is ignored. Configuration in Onda's directory may
change non-reserved behavior, but the §5.1 overrides remain authoritative.

### 1.2 Visual identity boundary (Pragmatic Pearl)

| Surface | Drawn by | Styled by | Input |
| --- | --- | --- | --- |
| Top bar, bottom transport bar, seekbar, volume, play/pause, track menus, playlist panel, settings screen, dialogs, error/loading, feedback toasts | **GTK (libpearl widgets)** | **libpearl** | GTK for pointer activation and for Enter/Space on a button reached with Tab; other keys still forwarded to mpv except Tab traversal (and while the settings screen is open) |
| Video frame | mpv render API | mpv | mpv bindings (keyboard forwarded except Tab, Enter/Space on a button reached with Tab, and while settings is open; mouse over video) |
| Subtitles | mpv (into video) | mpv / user sub options | — (content; never restyled) |
| mpv console (`), stats (i), select (g-…), their OSD | **mpv (kept loaded)** | **mpv** | mpv (passthrough) |

Video and subtitles are **content**, not player identity — they stay mpv-rendered.
mpv's console/stats/select are kept as mpv-styled power tools (Pragmatic Pearl);
reimplementing them in Pearl is **out of scope** (deferred, would be new UI +
fidelity cost). `osc=no` + `osd-level=0` remove mpv's OSC and OSD text so the
persistent chrome and common feedback are Pearl.

---

## 2. Verified environment (do not re-guess)

- Zig **0.17.1**, distro pin `zig=0.17.1`.
- GTK **4.24.1**, GLib **2.91.0**, `glib-compile-resources` present.
- mpv **0.42.0**, libmpv client API **2.6.0**; headers `/usr/include/mpv/{client,render,render_gl}.h`.
- **gpu-next is the default standalone VO since mpv 0.41**, but `vo=libmpv`
  must be set explicitly and uses the legacy `gpu` renderer on 0.42 / client API
  2.6; verified in the Phase 1 render probe (see §6.1).
- libmpv 0.42 API defaults differ from the CLI: `config=no`,
  `input-default-bindings=no`, `input-vo-keyboard=no`; `hwdec=no`,
  `keep-open=no`, `ytdl=yes`, `volume-max=130`, `load-scripts=yes`. onda sets
  `config=yes`, `config-dir=$XDG_CONFIG_HOME/onda/mpv`, and
  `input-default-bindings=yes` (§5.1) so Onda-scoped config files, scripts and
  default bindings load while the global CLI mpv configuration is ignored;
  default key bindings remain inert without `input-default-bindings=yes`.
  onda also starts with `hwdec=auto-safe` (§5.1).
- libpearl **0.1.3** installed (seafoam-labs repo):
  - core: `/usr/lib/libpearl-1.so.0.1.0` (soname `libpearl-1.so.0`)
  - data: `/usr/share/libpearl/1/{style.css,icons}`
  - **facade source tree (installed): `/usr/share/zig/libpearl/`**
  - provider priorities: components at `GTK_STYLE_PROVIDER_PRIORITY_USER + 1`
    (801), app sheet at `USER + 2` (802), layers at `USER + 3` (803)
- libpearl pins (its `build.zig.zon`, reuse **exactly**):
  - gobject: `https://github.com/ghostty-org/zig-gobject/releases/download/0.11.0-zig-0.17.0-2026-10-02-38-1/ghostty-gobject-0.11.0-zig-0.17.0-2026-10-02-38-1.tar.gz`
    hash `gobject-0.3.2-Skun7LuIogBbEh-6WrLeEzMaRCnOMB3eOf__RaPYSMCZ`
  - translate_c: `https://codeberg.org/ziglang/translate-c/archive/2.0.2.tar.gz`
    hash `translate_c-2.0.2-Q_BUWvBNBwBgPKQJPblip6M7AHNK_IPNPmyv4rSIQMQc`
- epoxy **1.5.10**. Exports `epoxy_eglGetProcAddress`, `epoxy_glXGetProcAddress`,
  `epoxy_glXGetProcAddressARB`. **Does NOT export `epoxy_glGetProcAddress`.**
- GTK4 `GdkGLContext` has **no** public `get_proc_address`. `GtkGLArea` **does**
  have `gtk_gl_area_set_allowed_apis` / `gtk_gl_area_get_context` /
  `gtk_gl_area_queue_render`. `GdkGLAPI`: `GDK_GL_API_GL = 1<<0`, `GDK_GL_API_GLES = 1<<1`.
- App-ID pattern on this system: `org.aqueous.{Coral,Dome,Phyto,Pearl.Settings}`.
  Shelly is the outlier (`com.shellyorg.shelly`). onda follows `org.aqueous.Onda`.

---

## 3. Decision ledger (locked)

1. Resolve libpearl through `build.zig.zon` path dependencies to the sibling
   installed source tree (`../libpearl` and `../libpearl/i18n`; dev/packaging
   links `/usr/share/zig/libpearl/` as the sibling `libpearl` directory),
   consuming libpearl's own build modules `libpearl` and `libpearl-i18n` instead
   of duplicating their module wiring in onda. Use libpearl's `-Dsystem-core`
   option, defaulting to `true` for onda so plain builds link the installed
   shared `libpearl-1` core while `false` builds the core in-tree. Reuse
   libpearl's exact gobject + translate_c pins.
2. **Fidelity principle** (§1). Supersedes the earlier Celluloid-baseline framing.
3. **Load Onda-scoped mpv configuration**: libmpv defaults `config=no` and
   `input-default-bindings=no`; onda overrides both to `yes` and sets
   `config-dir=$XDG_CONFIG_HOME/onda/mpv` (§5.1) so Onda-scoped `mpv.conf`,
   `input.conf`, scripts and default key bindings are active. The global CLI mpv
   configuration and `MPV_HOME` are ignored.
4. **Minimal option overrides** (§5.1) + presentation overrides (`osc=no`,
   `osd-level=0`). Everything else upstream default unless changed by
   Onda-scoped config. The §5.1 overrides are re-applied after `mpv_initialize`
   so scoped config cannot override them. (Supersedes locked Celluloid bundle.)
5. **Render path**: port Celluloid's GtkGLArea + render-API mechanics (§6).
6. **Sync commands** + Zig error-set mapping; failures via libpearl `status(.failure)`;
   `log-message` observer for diagnostics.
7. **Seekbar**: drag latch, seek on release, ~20 Hz `time-pos` throttle, disabled
   when duration unknown.
8. **Input**: mpv owns all playback bindings + mouse; while the settings screen
   is closed keyboard is forwarded regardless of which control widget has focus,
   reserving only Tab/Shift+Tab for GTK focus traversal and Enter/Space for a
   button reached with Tab; while the settings
   screen is open keyboard events stay with GTK widgets for text entry and focus
   navigation, while reserved GUI combos (§7.4) and Escape still work; pointer
   input is bounded by overlay/widget hit areas; tiny reserved GUI key set (§7).
   (Supersedes locked onda-owned shortcuts.)
9. **Playlist**: mpv is truth via NODE observers; open replaces, drop and the playlist Add chooser append (the first added item uses `append+play` so an idle player starts);
   custom GListModel + own row factory.
10. **File chooser**: `GtkFileChooserNative` (portal; avoids the known GVFS abort).
11. **Instance/lifecycle**: single instance, `HANDLES_COMMAND_LINE`, second launch
    forwards files; pending FIFO until first realize; audio-only/context-failure
    exempt from the load gate.
12. **App ID** `org.aqueous.Onda`; desktop/icon derive; MPRIS Phase 5.
13. **Pragmatic Pearl** identity (§1.2).
14. **URLs**: direct http(s) media URLs work in MVP (mpv handles them). `ytdl` stays
    upstream default (yes); site extraction depends on upstream ytdl + yt-dlp
    availability — not onda's concern, not overridden.
15. **i18n**: route user-facing strings through libpearl-i18n catalogs from day one;
    ship English only initially. (Proposed default; cheap now, expensive to retrofit.)
16. **Settings storage**: `$XDG_CONFIG_HOME/onda/preferences.json` and
    `last-good.json`; strict schema v2 with typed optional player overrides plus
    raw `mpv_options`, v1 migration preserving `mpv_options`, validation,
    atomic save, and last-known-good/defaults recovery (probe 10 resolved).
    Schema v3 adds `interface.seek_wave`, `interface.controls_opacity` and
    `interface.window_buttons` and is written only when one of them differs from
    its default, so v2 builds can still read every other file.

---

## 4. Architecture & thread zones

One process, two thread zones (see `docs/ONDA.mmd`). Modules:

- **Bootstrap** — GApplication, window, CLI, libpearl init/Style.
- **Player** — libmpv wrapper: options, sync commands, property observers, event drain.
- **Surface** — GtkGLArea + mpv render context lifecycle.
- **Controller** — read-only state cache; bridge UI ↔ Player; playlist mirror;
  feedback toasts; property bridges (fullscreen/window-scale/etc.).
- **UI modules** — controls, playlist, track menus, dialogs, settings, error/loading,
  input forwarding.
- **MPRIS** — Phase 5, D-Bus.

### Rules (hold in every phase)

1. All GTK, libpearl and libmpv calls happen on the **main thread**.
2. The two mpv notification callbacks (`wakeup`, render `update`) run on **mpv's
   threads**. They never call any API; they only schedule work on the main loop
   (§8).
3. The render context is created only once the GL area is **realized** and GTK's GL
   context is **current**. The update callback is registered immediately after.
4. No **video** file is loaded until the render context exists; earlier files stay
   pending (§10.3). Audio-only and context-creation-failure are exempt.
5. On unrealize, the render context is freed and recreated on next realize (§6.5),
   with pending-callback invalidation.
6. The event queue is drained on every wakeup with a **bounded** loop (§8.2);
   rendering happens only when `mpv_render_context_update()` reports
   `MPV_RENDER_UPDATE_FRAME`.

---

## 5. mpv contract

### 5.1 Option overrides (the complete set)

Set via `mpv_set_option_string` **before** `mpv_initialize`. `config-dir` is
consumed during initialization; the remaining overrides are re-applied with
`mpv_set_property_string` immediately afterward because mpv parses config files
during initialization. Nothing else is fixed; Onda-scoped config may change the
remaining options.

`hwdec=auto-safe` is a default, not an override: it is set the same way before
`mpv_initialize` but not re-applied, so `mpv.conf` and Preferences can change it.

| Option | Value | Class |
| --- | --- | --- |
| `config-dir` | `$XDG_CONFIG_HOME/onda/mpv` | embedding |
| `idle` | `yes` | embedding |
| `terminal` | `no` | embedding |
| `osc` | `no` | presentation |
| `osd-level` | `0` | presentation |
| `vo` | `libmpv` | embedding |
| `config` | `yes` | embedding |
| `input-default-bindings` | `yes` | embedding |

`config-dir` forces mpv to load configuration only from Onda's directory; the
global `/etc/mpv`, `~/.config/mpv`, and `MPV_HOME` directories are ignored.
`config=yes` then loads Onda-scoped `mpv.conf`, `input.conf`, and scripts. The
directory is optional; create `$XDG_CONFIG_HOME/onda/mpv` to supply scoped
files. `config-dir` is reserved and cannot be set from Settings → Advanced or a
preferences file.

`vo=libmpv` must be set explicitly: on mpv 0.42, auto-probing skips `libmpv`
outside macOS and would create a standalone VO even with a render context
(§6.1). The post-init reapplication keeps `vo` and the other overrides
authoritative even if an Onda-scoped config tries to change them.
`config=yes` and `input-default-bindings=yes` restore config-file and default
binding loading within Onda's scoped directory, undoing libmpv API defaults
(§2, §3.3). Do not set any other `vo`, and **do not** set `config=no`,
`input-default-bindings=no`, `keep-open`, `ytdl`, `volume-max`,
`input-cursor`, `load-scripts=no` — these stay upstream unless changed through
Onda-scoped configuration.

### 5.2 Command API (sync)

```
// Player wrapper — main thread only. args is a NULL-terminated string array.
fn command(args: []const [:0]const u8) MpvError!void
```
- Backed by `int mpv_command(mpv_handle*, const char** args)` (client.h:908).
- Return `mpv_error` maps to a Zig error set (§5.5). `MPV_ERROR_SUCCESS == 0`.
- **Sync only** for MVP. No `mpv_command_async` / reply correlation needed.
  (`MPV_EVENT_COMMAND_REPLY` may still arrive from scripts; handle generically,
  do not block on it.)

Standard commands onda issues (exact syntax from `mpv --input-cmdlist`):

| GUI action | Command args |
| --- | --- |
| Open (CLI/chooser) | `loadfile <url> replace` |
| Drop (append, don't interrupt) | `loadfile <url> append` |
| CLI extra files | `loadfile <url> append` |
| Play/pause | `cycle pause` |
| Seek (release) | `seek <fraction*100> absolute-percent` (or `seek <sec> absolute`) |
| Volume slider | `set volume <value>` |
| Mute | `cycle mute` |
| Next / prev | `playlist-next` / `playlist-prev` |
| Play index | `playlist-play-index <n>` |
| Select track | `set vid <id>` / `set aid <id>` / `set sid <id>` |
| Fullscreen (GUI) | `cycle fullscreen` (mpv property → GTK bridge, §7.5) |
| Stop | `stop keep-playlist` (retains the playlist for MPRIS Play) |
| Quit (GUI) | `quit` |

Generic passthrough: the wrapper must allow **any** mpv command string (for future
GUI/console use). Do not hard-code a closed command enum.

### 5.3 Property observers

Register with `mpv_observe_property(ctx, reply_userdata, name, format)` after
`mpv_initialize`, before first load. Seed initial values with sync
`mpv_get_property`. Formats from client.h: `MPV_FORMAT_FLAG=3`, `INT64=4`,
`DOUBLE=5`, `STRING=1`, `NODE=6`.

| Property | Format | Use |
| --- | --- | --- |
| `pause` | FLAG | play/pause button |
| `time-pos` | DOUBLE | seekbar position (throttled, §9.2) |
| `duration` | DOUBLE | seekbar range; unknown → disable |
| `eof-reached` | FLAG | end-of-file UI |
| `idle-active` | FLAG | idle state |
| `seekable` | FLAG | enable/disable seekbar |
| `volume` | DOUBLE | volume slider |
| `mute` | FLAG | mute icon (`widgets.volumeSymbol`) |
| `speed` | DOUBLE | feedback toast |
| `playlist` | NODE | playlist mirror (§9.3) |
| `playlist-pos` | INT64 | current highlight |
| `playlist-count` | INT64 | playlist size |
| `track-list` | NODE | audio/sub/video menus |
| `fullscreen` | FLAG | GTK fullscreen bridge (§7.5) |
| `window-scale` | DOUBLE | GTK resize bridge |
| `window-minimized` / `window-maximized` | FLAG | GTK bridges |
| `video-params` | NODE | initial window sizing (w/h/dw/dh) |
| `cursor-autohide` | STRING | cursor auto-hide policy (onda timer, §7.3) |
| `cursor-autohide-fs-only` | FLAG | cursor auto-hide fullscreen restriction |
| `filename` / `path` / `media-title` | STRING | title, playlist labels |
| `metadata` | NODE | title/artist/album (MPRIS Phase 5) |
| `loop-file` / `loop-playlist` | STRING | MPRIS loop status and playback state |
| `shuffle` | FLAG | MPRIS shuffle state and playback state |

NODE properties arrive as `mpv_node` trees (§5.4). `MPV_EVENT_PROPERTY_CHANGE`
carries `mpv_event_property{name, format, data}`; `data` is `mpv_node*` for NODE,
else a pointer to the scalar. `format==MPV_FORMAT_NONE` means the property is
unavailable — clear the cache field, do not read `data`.

### 5.4 mpv_node parsing & ownership (hallucination hotspot)

```
typedef struct mpv_node { mpv_format format; union { char *string; int flag;
  int64_t int64; double double_; mpv_node_list *list; } u; } mpv_node;
typedef struct mpv_node_list { int num; mpv_node *values; char **keys; } mpv_node_list;
```
- `MPV_FORMAT_NODE_ARRAY=7`: `list.values[0..num]`, `keys==NULL`.
- `MPV_FORMAT_NODE_MAP=8`: `list.values[i]` paired with `list.keys[i]` (sentinel strings).
- Write a **recursive** parser into a Zig tagged union. Copy strings into owned
  memory (allocator, §5.6).
- After parsing a node returned by mpv, call **`mpv_free_node_contents(&node)`**
  (client.h:857). Never free mpv strings with the Zig allocator; never double-free.
- For nodes onda constructs to *send* (e.g. `mpv_command_node`), onda owns the
  memory and must **not** call `mpv_free_node_contents` on them.

### 5.5 Error mapping

`mpv_error` (client.h) → Zig error set, at minimum:
`SUCCESS=0`, `NOMEM=-2`, `UNINITIALIZED=-3`, `INVALID_PARAMETER=-4`,
`PROPERTY_NOT_FOUND=-8`, `PROPERTY_FORMAT=-9`, `PROPERTY_UNAVAILABLE=-10`,
`PROPERTY_ERROR=-11`, `COMMAND=-12`. Use `mpv_error_string(err)` for human text.
- A rejected GUI command → log + Pearl feedback toast / `status(.failure)` (§9.4).
- A failed file → `MPV_EVENT_END_FILE` reason `ERROR`, `mpv_event_end_file.error`
  → `status(.failure)` with `mpv_error_string`. Player stays usable (idle/next).

### 5.6 Allocators

- Use `std.heap.c_allocator` for GTK/libpearl interop (matches libpearl demo).
- mpv-allocated strings: free with `mpv_free`. mpv nodes: `mpv_free_node_contents`.
- libpearl-returned allocated strings (`widgets.readable`): the facade already
  copies into the passed allocator and `g_free`s the boundary string — caller owns
  the returned slice per its allocator. Static strings (icon names): never free.
- GTK objects from libpearl constructors are **floating refs**; the parent widget
  takes ownership on append. Do not unref them manually after parenting.

### 5.7 Event map

Drain `mpv_wait_event(ctx, 0)`; dispatch by `mpv_event_id` (client.h:1250+):

| Event | id | onda action |
| --- | --- | --- |
| `MPV_EVENT_SHUTDOWN` | 1 | begin teardown (§10.4) |
| `MPV_EVENT_LOG_MESSAGE` | 2 | `mpv_event_log_message{prefix,level,text}`; warn/error → diagnostics; error text may feed status |
| `MPV_EVENT_START_FILE` | 6 | loading state (`status(.pending)`) |
| `MPV_EVENT_END_FILE` | 7 | `mpv_event_end_file{reason,error}`; EOF→eof UI; ERROR→failure; STOP/QUIT→idle; REDIRECT→follow |
| `MPV_EVENT_FILE_LOADED` | 8 | loaded; seed props; size window from video-params |
| `MPV_EVENT_IDLE` | 11 | idle state |
| `MPV_EVENT_VIDEO_RECONFIG` | 17 | re-read dimensions; resize |
| `MPV_EVENT_SEEK` | 20 | seeking state / seekbar latch |
| `MPV_EVENT_PLAYBACK_RESTART` | 21 | resume UI after seek |
| `MPV_EVENT_PROPERTY_CHANGE` | 22 | update cache (§5.3) |
| `MPV_EVENT_QUEUE_OVERFLOW` | 24 | log warning (drain too slow, §8.2) |
| `MPV_EVENT_CLIENT_MESSAGE` | 16 | scripts (e.g. osc visibility); handle/ignore per fidelity |
| `MPV_EVENT_COMMAND_REPLY` | 5 | generic; not used for sync MVP |

`MPV_END_FILE_REASON_{EOF=0,STOP=2,QUIT=3,ERROR=4,REDIRECT=5}`.
Request log messages: `mpv_request_log_messages(ctx, "warn")` — verified
`"warn"` is a valid level (client.h lists `no fatal error warn info v debug
trace`).

---

## 6. Render contract (Surface)

Reference: **port Celluloid's GtkGLArea + render-API mechanics**. Verified facts
below; anything unverified is **[PROBE]**.

### 6.1 Backend & VO

- Render API type string: `MPV_RENDER_API_TYPE_OPENGL` (`"opengl"`), via
  `MPV_RENDER_PARAM_API_TYPE=1`. OpenGL only (`render_gl.h`); no software fallback.
- Set **`vo=libmpv`** explicitly in the §5.1 option overrides. On mpv 0.42,
  creating a render context alone does not select it; auto-probing picks
  `gpu-next` and opens a standalone VO.
- On mpv 0.42 / client API 2.6, `vo=libmpv` uses the legacy **`gpu`** renderer
  (`gl_video` via `libmpv_gpu`), not `gpu-next`; no option pin is needed.
  Verified in the Phase 1 render probe (logs: `VO: [libmpv]`,
  `libmpv_render`, no `vo/gpu-next`).
- `MPV_RENDER_PARAM_ADVANCED_CONTROL=10` stays **off** (default). With it off,
  `mpv_render_context_update()` is optional but onda calls it to check
  `MPV_RENDER_UPDATE_FRAME` before rendering.
- `vo=libmpv` is set before initialization and reasserted after
  `mpv_initialize`, before any file load, because Onda-scoped mpv config is
  parsed during initialization (§5.1).

### 6.2 GL area setup

- `gtk_gl_area_set_allowed_apis(area, GDK_GL_API_GL | GDK_GL_API_GLES)` (allow
  both; do not force desktop GL alone). On Wayland/NVIDIA GTK 4.24, GL-only
  fails context creation; GTK then selects GLES 3.2, which mpv's render API
  supports. `gtk_gl_area_set_use_es` is deprecated in 4.12 for `set_allowed_apis`.
- `gtk_gl_area_set_auto_render(area, FALSE)` — onda drives renders from mpv's
  update callback, not GTK's auto-render.
- Connect `realize`, `unrealize`, `render` (and `create-context` if needed).

### 6.3 Context creation (on realize, GL current)

`mpv_render_context_create(&rc, mpv, params[])` with:
- `MPV_RENDER_PARAM_API_TYPE` → `"opengl"`.
- `MPV_RENDER_PARAM_OPENGL_INIT_PARAMS=2` → `mpv_opengl_init_params{
  .get_proc_address = cb, .get_proc_address_ctx = ... }`.
  - **cb backs onto `epoxy_eglGetProcAddress(name)`** (GTK4 is EGL-based;
    `epoxy_glGetProcAddress` does not exist here, §2). Verified: it resolves all
    procs requested by mpv 0.42's render backend; no fallback needed. Note epoxy
    exports these as function-pointer variables (`extern var epoxy_...`).
- `MPV_RENDER_PARAM_WL_DISPLAY=9` (Wayland) or `MPV_RENDER_PARAM_X11_DISPLAY=8`
  (X11) — native display handle for hwdec interop. Detect backend at runtime via
  `gobject.ext.cast` to the pinned gobject modules `gdkwayland4.WaylandDisplay`
  (`getWlDisplay`) or `gdkx114.X11Display` (`getXdisplay`). Both paths verified
  in the Phase 1 render probe. The display must stay valid for the context lifetime.
- Immediately after create: `mpv_render_context_set_update_callback(rc, cb, ctx)`.
- Then release pending files (§10.3).

### 6.4 Render signal

On `GtkGLArea::render` (main thread, GTK GL context current):
1. If shutting down / no context → return FALSE.
2. `flags = mpv_render_context_update(rc)`; if `!(flags & MPV_RENDER_UPDATE_FRAME)`
   → still redraw last frame if needed, else skip.
3. Query the **current FBO**: `glGetIntegerv(GL_FRAMEBUFFER_BINDING, &fbo)` — GTK4
   renders into its **own FBO, not 0**. Do not assume 0.
4. Viewport in **physical pixels**: `w = allocation.width * scale_factor`,
   `h = allocation.height * scale_factor` (`gtk_widget_get_scale_factor`).
   `gtk_widget_get_scale_factor` returns the next-larger integer (2 on the
   1.300781-scale test output); GTK's GLArea FBO/resize uses that same integer
   multiplier, not `gdk.Surface.getScale` (1.3).
5. `mpv_render_context_render(rc, params[])` with:
   - `MPV_RENDER_PARAM_OPENGL_FBO=3` → `mpv_opengl_fbo{ .fbo=fbo, .w=w, .h=h,
     .internal_format=GL_RGBA8 (or queried) }`.
   - `MPV_RENDER_PARAM_FLIP_Y=4` → `int 1` (GL origin bottom-left).
6. Return TRUE (handled).

### 6.5 Unrealize / recreate (lifecycle)

- On `unrealize`: invalidate pending update-callback idles (generation counter or
  remove sources, §8.4) **before** `mpv_render_context_free(rc)`. Set `rc=null`.
- Only **one** render context per mpv handle; never create a second before freeing.
- On next `realize`: recreate (§6.3). hwdec interop re-inits with the new context.
- Audio continues while unrealized (mpv keeps playing) — intended.
- **Use-after-free guard**: an update-callback idle scheduled before free must
  no-op after free (check generation / `rc==null`).

### 6.6 Failure & scaling paths

- Context creation fails (no GL / driver blocklist): **exempt from load gate** —
  load pending files anyway (audio plays), show `status(.failure)` for video,
  log the error. No crash, no stranded pending file.
- Fractional scaling / monitor move: scale factor changes → recompute viewport;
  GTK may unrealize/realize → §6.5 must survive mid-playback. Test setup:
  local DP-2 at scale 1.0 and HDMI-A-1 at fractional scale 1.300781; move the
  window between outputs mid-playback and check the viewport matches
  allocation × GTK scale factor (1409×811 → scale factor 2 → 2818×1622), the
  frame keeps its aspect without crashing, and mouse coordinates (Phase 2)
  map into VO-space physical pixels.
- hwdec: Onda default `auto-safe` (§5.1), upstream default `no`.
  Phase 1 verified `hwdec=auto-safe` via user
  config on the local NVIDIA RTX 4070 SUPER / Wayland / GLES 3.2 setup:
  `hwdec-current=nvdec`, mpv logged `Using hardware decoding (nvdec)` and
  `VO: [libmpv] ... cuda[nv12]`, and frames rendered. Criterion remains
  **conditional** on GPU/codec support (§12); fallback to software is accepted
  where interop is unavailable.

---

## 7. Input contract

mpv owns all playback bindings + mouse. onda is a transparent forwarder plus GUI
buttons that issue standard mpv commands.

### 7.1 Forwarding mechanics (verified from mpv input.c)

- **Keys**: GDK press → `keydown <name>`; GDK release → `keyup <name>`
  (`keyup` with no name = release all). **Drop GDK autorepeat events** — mpv
  generates its own repeats from held state (`input-ar-delay`/`input-ar-rate`)
  and ignores repeated downs for the same key.
- **Mouse buttons**: forward raw down/up via `mouse <x> <y> <button> <mode>`.
  **Do not** forward GDK double-click as a dbl event — mpv synthesizes
  double-clicks from two left-downs within `input-doubleclick-time` (300ms) and
  ignores system dbl events. **[PROBE]** exact `mouse` mode choices
  (`--input-cmdlist` shows `[mode=Choice]`; confirm down/up/click values).
- **Mouse motion**: `mouse <x> <y>` (no button). Coordinates in **VO-space
  physical pixels**; convert GDK logical → physical (× scale factor) and verify
  against the render viewport **[PROBE]** Phase 1.
- **Wheel**: `keypress WHEEL_UP|WHEEL_DOWN|WHEEL_LEFT|WHEEL_RIGHT [scale=<delta>]`.
  `keypress` carries `scale` (verified), so smooth touchpad scroll forwards
  faithfully; mpv's wheel preprocessor (deadzone/accumulation) applies.
- **keyval → mpv key-name table**: onda owns an explicit mapping (modifiers
  `Ctrl+/Alt+/Shift+/Meta+`, special keys, keypad, printable unicode). Unmapped
  keys: forward as unicode keypress where possible, else drop + log. **[PROBE]**
  IME/dead-key commit forwarding (console typing); preedit is out of scope.

### 7.2 Input routing and focus (mandatory)

- Pointer events go to **mpv only when the pointer is over the video surface**;
  overlay/widget hit-testing: the control bar captures pointer input only on its
  widget bounds; empty/transparent areas pass through to the video (§9.1).
- Dragging the video with the primary button moves the window, which mpv does
  itself where it owns the window. mpv's `window-dragging` option turns it off, and
  it does nothing in fullscreen. mpv sees the drag as pointer movement, not as a
  click.
- While the settings screen is closed, keyboard events are forwarded to mpv
  **regardless of which GTK control widget has focus**, so
  transport/navigation bindings (`LEFT`/`RIGHT`, `SPACE`, `f`, `q`, etc.) keep
  working after clicking or activating a control.
- While the settings screen is open, keyboard events are **not** forwarded to
  mpv: GTK widgets receive them for text entry, dropdowns, switches, keyboard
  activation and focus traversal. Opening settings releases any held forwarded
  keys so mpv does not keep a key stuck down. Reserved combos (§7.4) still run
  first; `Ctrl+,` toggles settings closed, `Ctrl+O` closes settings and opens the
  chooser, `Ctrl+Q` quits, and Escape cancels/closes the settings screen.
- `Tab` and `Shift+Tab` (without Ctrl/Alt/Meta) are reserved for GTK focus
  traversal and are not forwarded to mpv. GUI-only reserved combos (§7.4) are
  checked before forwarding.
- When the settings screen is closed, `Enter` and `Space` (main or keypad,
  without modifiers) press the focused button if it was reached with `Tab`, and
  are not forwarded to mpv. A click anywhere in the window ends this until the
  next `Tab`, so `SPACE` still reaches mpv after clicking a control. Buttons in
  hidden overlays are never pressed. All other keys, and all keys while a
  slider, a playlist row or the video has focus, still reach mpv.
  Settings-screen controls are keyboard accessible because forwarding is paused
  there.

### 7.3 Cursor autohide

- mpv's `cursor-autohide` policy is VO-side; under libmpv **onda implements** the
  hide timer using mpv's policy value, **exempting the control region** (cursor
  stays visible over Pearl controls) and holding the cursor visible while the
  settings screen is open. Read the observed `cursor-autohide` /
  `cursor-autohide-fs-only` values; do not hard-code them.

### 7.4 Reserved GUI key set (the only key-level deviation)

GUI-only actions mpv does not bind. Checked **first** for keyboard events;
everything else follows §7.2 (forwarded to mpv except `Enter`/`Space` on a
button reached with `Tab`, `Tab`/`Shift+Tab` focus
traversal and while the settings screen is open). Combos verified unbound in mpv
defaults:

| Key | GUI action |
| --- | --- |
| `Ctrl+O` | open file (`GtkFileChooserNative`) |
| `Ctrl+Q` | quit (`quit`) |
| `Ctrl+,` | toggle settings screen (Phase 5) |

- Documented collision risk: an Onda-scoped `input.conf` binding these combos
  loses them to the GUI. Acceptable, minimal. Keep the set tiny; do not add
  playback shortcuts.
- `Tab`/`Shift+Tab` remain GTK focus traversal; all other keys follow §7.2.

### 7.5 Property bridges (mpv binding → GTK window action)

mpv bindings change properties; onda observes and drives GTK:
- `fullscreen` FLAG → `gtk_window_fullscreen` / `unfullscreen`.
- `window-scale` DOUBLE → resize window.
- `window-minimized` / `window-maximized` → GTK equivalents.
`ontop` is not bridged; it is an accepted no-op ceiling (§7.6).
The binding stays mpv's; the window action is onda's projection.

### 7.6 Accepted ceilings (document, do not work around)

| Limit | Cause |
| --- | --- |
| `ontop` (all backends) | GTK4 removed keep-above; Pearl/Devario target Wayland and onda adds no backend-specific X11/EWMH path. No-op on Wayland and X11; X11 compatibility remains intact otherwise. |
| Touch / tablet | No libmpv input commands for touch points/tablet. Emulate touch as mouse, or drop. |
| IME preedit | mpv receives unicode key events, not preedit. Commit-only forwarding. |
| Media keys | Linux routes via MPRIS; work once MPRIS lands (Phase 5). |

---

## 8. Threading & main-loop mechanics

### 8.1 Wakeup scheduling (coalesced)

- `mpv_set_wakeup_callback(ctx, cb, user)` — cb runs on an mpv thread.
- cb: set an atomic `drain_pending` flag; if it was already set, return (coalesce).
  Otherwise schedule `drain_idle` with `g_idle_add(drain_idle, user)` (Zig:
  `glib.idleAdd`), which always attaches an idle source to the default context
  and is safe from worker threads.
- Do **not** use `g_main_context_invoke`: it can acquire the default context and
  call the function **directly on the calling mpv thread** (before
  `g_application_run` owns it), racing with main-context acquisition and
  violating the main-thread-only rule. Verified on GLib 2.90: this caused
  `g_application_run() cannot acquire the default main context because it is
  already acquired by another thread!`
- cb never calls mpv/GTK APIs; never passes stack pointers across threads.

### 8.2 Bounded drain (livelock guard)

`drain_idle` (main thread):
1. Clear `drain_pending`.
2. Loop `mpv_wait_event(ctx, 0)` until `MPV_EVENT_NONE`, **bounded** (e.g. max 256
   iterations). Dispatch each event (§5.7) to the Controller.
3. If the bound is hit with events remaining, re-arm with
   `g_idle_add(drain_idle, user)` rather than spinning or using
   `g_main_context_invoke` (which may run inline on the main thread) — prevents
   `time-pos`/command-reply churn from starving render/UI. Log on
   `MPV_EVENT_QUEUE_OVERFLOW`.
4. Dispatch may issue sync commands that generate new events; the bound + re-arm
   keeps this terminating.

### 8.3 Render scheduling

- `mpv_render_context_set_update_callback(rc, cb, user)` — cb on mpv thread.
- cb: schedule `render_idle` with `g_idle_add(render_idle, user)` (coalesce with
  a `render_pending` flag), for the same reason as §8.1. `render_idle` →
  `gtk_gl_area_queue_render(area)`.
- The actual `mpv_render_context_update`/`render` happens in the GLArea render
  signal (§6.4), **not** in the callback.
- Ordering: drain and render are both main-thread idles; render must no-op when
  `rc==null` / shutting down (§6.5). No GL calls outside the render signal.

### 8.4 Callback invalidation

- Use a generation counter or explicit source removal (`g_source_remove_by_user_data`
  / Zig `glib.Source.removeByUserData`) so idles scheduled before
  unrealize/free/teardown no-op afterwards. Every idle checks `rc!=null` and
  `!shutting_down` before touching mpv/GL.

---

## 9. Controller / state cache & UI

### 9.1 Layout

- Window: `GtkApplicationWindow` (libpearl `Style.apply`). Central `GtkOverlay`:
  main child = `GtkGLArea` (video) in a `GtkGraphicsOffload`, enabled only at 100
  percent Controls opacity; overlay = welcome screen, optional playlist
  panel (side), control strip (bottom), top bar, status/toast, and the dedicated
  settings screen. Overlay children capture input only on their bounds; the rest
  passes to the video (§7.2).
- Top bar: one `GtkHeaderBar` over the video, in a window and in fullscreen, with
  the ellipsized `media-title` (`Onda` while idle), which the window title also
  follows, and Open, Playlist toggle, and Preferences button
  (`pearl-emblem-system-symbolic`, localized tooltip). It shows and hides with the
  control strip, with the same slide/fade treatment, and is hidden while settings
  is open. The window's titlebar is a hidden placeholder, so GTK adds none of its
  own.
  The bar has the window controls, except in fullscreen and when a Wayland
  compositor asks for server-side decorations by default; the compositor then
  draws a title bar or leaves it out. This is decided once, when the window is
  created. `interface.window_buttons` (default off) shows the window controls
  anyway, and its switch is only offered under such a compositor.
- Control strip: a strip across the full window width whose top edge is
  the seek line. It holds Pearl `iconButton`s (prev, play/pause as the filled
  primary button, next, stop, volume/mute, fullscreen), elapsed and total time,
  and track menus (`menuItem`/popover). When the window is too narrow for all of
  them, Stop and the volume slider are hidden. A `GtkDrawingArea` draws the strip
  and the line; a transparent **custom `GtkScale`** over the line (NOT
  `widgets.slider`, which is fixed 0–100 step 1 with a title label, unsuitable
  for a seekbar) keeps input and accessibility. Hovering or dragging shows that
  position's time above the line.
  With `interface.seek_wave` (default on) the played part of the line ripples
  during playback. It is flat while paused, dragging, idle, or under reduced
  motion, and frames are requested only while the ripple is visible.
  While the strip is visible, `sub-margin-y-offset` keeps text subtitles above
  it, as mpv's own OSC can; it is 0 otherwise. Styled ASS and image subtitles
  stay where the file puts them.
  The fullscreen button toggles `cycle fullscreen` and follows the cached
  `fullscreen` property. The visibility of the top bar and the strip follows
  `interface.controls_hide`: `always` (default auto-hide),
  `fullscreen_only` (auto-hide only in fullscreen), or `never` (always
  visible). While they never hide, both are solid and the video sits between them
  instead of under them.
  `interface.controls_opacity` (0 to 100 percent, default 100) sets the opacity
  of the backgrounds of the strip, the playlist panel and the top bar.
  Settings, track menus, the error card and toasts hold more text and stay halfway
  between that value and solid, while the cards in settings are always solid. GTK
  4.22 and newer blur the video behind settings and the top bar. The seek line,
  text and buttons stay solid, with a soft shadow below 60 percent to keep them
  readable.
- Welcome screen: covers the video while `idle-active` and no failure is shown.
  It draws the seek line at about 60% of the height with the app icon's wave on
  it, one line of text, and an Open files button. The line falls to the control
  strip when a file starts and rises again after Stop; reduced motion skips the
  movement. The control strip is hidden while the playlist is empty and stays
  visible while it is not, so Play can start the current entry.
- Playlist panel: a drawer on the right between the top bar and the control
  strip. The playing row shows a wave glyph in place of its index and an accented
  title; the drag handle and Remove appear when a row is hovered or focused. The
  top-bar toggle closes the panel.
- Preferences: opened from the top bar's Preferences button or `Ctrl+,` (toggles
  closed). A dedicated `settings_screen.zig` overlay in the style of Pearl's own
  settings covers the whole window: a sidebar with a back button and the `Player`
  (Playback, Video, Audio, Subtitles) and `Application` (Interface, Advanced)
  navigation groups, and a panel with a fixed page header, a Close button, a
  scrollable page area, and a persistent footer with the error line plus
  Cancel/Save. The sidebar and page headers move the window. Small windows get
  thinner margins, and windows under 680 px wide a sidebar of icons.
  Opening settings pauses active playback with standard mpv `set pause yes` and
  resumes with `set pause no` on close only if settings paused it; while open,
  the bars and the playlist are hidden, the cursor
  stays visible, and keyboard input goes to GTK widgets (§7.2). Opening reloads
  every page from saved preferences plus mpv's effective values; Cancel
  discards edits on the next open. Save validates first (including duplicate,
  reserved, and typed-vs-Advanced conflicts with localized named errors),
  applies changed mpv options at runtime when possible, reports restart-required
  and rejected options via error line/toast, saves schema v2 atomically, applies
  theme/interface preferences live, and closes.
  Small pictures of the player and of settings below the Controls opacity slider
  show the unsaved opacity; the app changes on Save.
- Settings pages: Playback (`keep-open`, `keep-open-pause`, `pause`, `shuffle`,
  `hr-seek`), Video (`hwdec`, `deinterlace`, `video-rotate`, `interpolation`,
  brightness/contrast/gamma/saturation/hue), Audio (`alang`,
  `audio-pitch-correction`, `audio-normalize-downmix`, `audio-delay`,
  `audio-channels`, `volume-max`), Subtitles (`sub-auto`, `slang`,
  `embeddedfonts`, `sub-font-size`, `sub-pos`, `sub-delay`), Interface (theme
  modes, Controls opacity, player bar visibility, Window buttons,
  Seekbar wave, Start fullscreen,
  cursor auto-hide) and
  Advanced (extra `mpv_options` editor). Player settings are explicit overrides
  over mpv effective values/Onda-scoped `mpv.conf`; untouched controls are not
  persisted; non-toggle controls (dropdowns, sliders, spin buttons, text) have a
  reset/clear-override action restoring catalog defaults; unrecognized effective
  choice values from Onda-scoped `mpv.conf` display as `Current mpv value (...)`
  and are preserved unless changed; empty language-list text is a valid explicit
  override distinct from Reset.
- libpearl has no overlay style tokens (`theme/style.zig` Tokens covers
  component radii/borders/padding/shadow/motion only). Fallback: onda-local CSS
  provider at `GTK_STYLE_PROVIDER_PRIORITY_USER + 2` (802), above libpearl
  0.1.3's component provider at `USER + 1` (801) and below its layers at
  `USER + 3` (803), styling the top bar, control strip, welcome screen, playlist panel,
  toasts and settings screen for readability over video. Adopt libpearl overlay
  tokens when shipped.

### 9.2 Seekbar state machine

- Cache `time-pos`/`duration`; throttle UI updates to ~20 Hz (50 ms minimum
  interval, with ~16 ms tick polling for pending updates), not per frame.
- **Drag latch**: while the user drags, suppress observed `time-pos` → UI updates
  (avoid feedback fight). On release, `seek <fraction*100> absolute-percent`.
- `duration` unknown/≤0 or `seekable==false` → disable/hide seekbar.
- `eof-reached` → end state; seeking back resets it (mpv handles).

### 9.3 Playlist mirror

- mpv playlist is the **single source of truth**. Observe `playlist` (NODE),
  `playlist-pos`, `playlist-count`.
- View: custom `GListModel` (e.g. `Gio.ListStore` of a custom item) + **own
  `GtkSignalListItemFactory`**. libpearl `listSetup`/`listBind` are hardwired to a
  `GtkStringObject` row with a fixed executable icon — **insufficient** (no
  highlight/duration/index). Use libpearl row styling primitives, not its listBind.
- Current item highlight from `playlist-pos` (or `playlist-playing-pos`).
- Open replaces (`loadfile replace`); drop appends (`loadfile append`); CLI first
  replace, rest append. The playlist panel's Add button opens the multi-select
  chooser in append mode: selected files are added in order with
  `loadfile <url> append+play` for the first item (starts only when nothing is
  currently playing) and `append` for the rest. View edits (Phase 5) →
  `playlist-move`/`playlist-remove`; suppress echo (mpv events re-update the
  view) mid-edit.

### 9.4 Error / loading / feedback

- Loading: `status(.pending)` — libpearl's pending is **deliberately static** (no
  spinner). Accept that; do not invent a spinner widget.
- Error: `status(.failure, title, detail)` with `mpv_error_string` /
  `end_file.error` / log text. Player stays usable (idle or next item).
- Feedback toasts (Pragmatic Pearl, `osd-level=0`): Pearl transient labels for
  volume/mute/pause/speed/track changes, driven by the cache/commands. Seek
  position is shown by the seekbar/time labels only; no seek toast.
  **[PROBE]** libpearl has no toast widget — build a minimal Pearl-styled transient
  overlay (presentation substitution, bounded). Mirror common mpv OSD feedback;
  this approximates mpv's internal OSD triggers (documented presentation deviation).
- Failed playlist item → mpv auto-advances (upstream); onda reports the failure
  (toast/status) without inventing retry logic.

### 9.5 Appearance (theme modes, published palette and native GTK)

- libpearl `Style` (facade): `Style.init(display) Style` (by value),
  `Style.apply(widget)`, `Style.setPalette(scope, palette)`,
  `Style.setWidgets(enabled)`, `Style.refresh()`, `Style.deinit()`. Default
  scope `"pearl-dark"`, palette `theme.dark`. Custom palettes use scope
  `"pearl-custom"` with the 13-role `theme.Palette` values.
- Live theming follows Pearl's published committed palette at
  `$XDG_RUNTIME_DIR/pearl/appearance.json` (version 1, 13-role palette) with a
  `GFileMonitor` for changes, and the XDG portal
  `org.freedesktop.portal.Settings` interface (`org.freedesktop.appearance`
  `color-scheme` and `reduced-motion`, plus its `SettingChanged` signal).
  Reduced motion adds the `pearl-reduced-motion` class to the window.
- `interface.theme` selects one of four modes (applied live on Save):
  - `follow_pearl` (default): uses the published committed palette when valid
    (scope `"pearl-custom"`), portal `color-scheme` else GTK
    `gtk-application-prefer-dark-theme` for the light/dark variant, and portal
    `reduced-motion`.
  - `light` / `dark`: force the stock Pearl `pearl-light` / `pearl-dark` palette
    and ignore published/portal color scheme selections; reduced motion still
    follows the portal.
  - `native_gtk` (`System GTK theme`): selects the light/dark scope from GTK
    `gtk-application-prefer-dark-theme` for onda-local overlay CSS variables and
    calls `Style.setWidgets(false)` so libpearl's component stylesheet no longer
    draws stock controls — GTK widgets follow the desktop GTK theme. Reduced
    motion still follows the portal.
- When the published palette or portal is unavailable or invalid, GTK
  `gtk-application-prefer-dark-theme` selects the stock Pearl
  `pearl-dark`/`pearl-light` palette. No shell settings-socket identity client
  is required.

### 9.6 Window sizing & fullscreen

- Initial size from `video-params` (dw/dh) with a sane cap; minimum size; re-read on
  `VIDEO_RECONFIG`. Aspect on resize handled by mpv's render (panscan/align upstream).
- Fullscreen owned by GTK via the `fullscreen` property bridge (§7.5); `f`/`ESC`
  mpv bindings drive it. **[PROBE]** initial-size cap + small-window layout metrics.

---

## 10. Lifecycle

### 10.1 Startup sequence

1. `gtk.init()`; `pearl.init()`; `Style.init(display)`; register icon resource path
   (`/org/libpearl/icons`) per libpearl demo.
2. `GApplication` id `org.aqueous.Onda`, **HANDLES_COMMAND_LINE**, single instance.
   Use `gtk.Application.new("org.aqueous.Onda", .{ .handles_command_line = true })`
   (`gio.ApplicationFlags.handles_command_line` verified in the pinned bindings).
3. `mpv_create` → set overrides (§5.1) → `mpv_initialize`.
4. `mpv_set_wakeup_callback`; `mpv_observe_property` (§5.3); `mpv_request_log_messages`.
5. Build UI + GLArea; connect realize/unrealize/render.
6. On realize: create render context (§6.3), set update callback, release pending.
7. `command-line` handler: parse files/URLs → pending queue (if not realized) or
   `loadfile`. Second instance → primary's `command-line` signal forwards files.

### 10.2 CLI contract

- Multiple files: first `loadfile replace`, rest `append`. URLs accepted (direct
  media; site URLs via upstream ytdl). Relative paths resolved against the
  command line's `cwd`. `--version` is handled by GApplication (`setVersion`).
  `--help` is handled by onda's command-line handler (with
  `HANDLES_COMMAND_LINE` and no registered main options, GApplication disables
  built-in help and forwards it). Unknown options → error printed to the
  caller's stderr, still start.
- `--config-dir=DIR` test override: parsed before `gtk.init` and exported as
  `XDG_CONFIG_HOME` for this process only (resolved against the process `cwd`)
  so GTK settings/theme, Onda preferences, and Onda-scoped mpv config are read
  from `DIR` without touching the user's config. Empty `DIR` or
  resolution/export failure prints an error and exits nonzero. `--` ends option
  parsing; recognized option is not reported as unknown.

### 10.3 Pending queue (load gate)

- FIFO of files arriving before first realize. Released in order once the render
  context exists.
- **Exempt**: audio-only files, and context-creation failure → load anyway (audio
  plays; video error surfaced). No file is ever stranded.

### 10.4 Teardown sequence (exact order)

1. Set `shutting_down`; stop accepting input.
2. `mpv_set_wakeup_callback(ctx, NULL, NULL)`.
3. `mpv_render_context_set_update_callback(rc, NULL, NULL)`.
4. Invalidate/remove pending drain & render idles (§8.4) so they no-op.
5. `mpv_render_context_free(rc)` (main thread; **before** core destroy — render.h).
6. `mpv_terminate_destroy(ctx)` (blocks until mpv threads join; **never** from a
   callback).
7. Destroy GTK widgets/window; `Style.deinit()`; release GApplication hold.

Triggers: window close, GUI quit, `MPV_EVENT_SHUTDOWN`, SIGTERM. Closing the window
during playback exits cleanly via this sequence.

---

## 11. Build contract

### 11.1 `build.zig.zon`

- name `onda`, version `0.1.1`, `minimum_zig_version = "0.17.1"`, fingerprint.
- dependencies:
  - `gobject`: identical url+hash to libpearl's (§2) so instances unify.
  - `translate_c`: identical url+hash to libpearl's (§2).
  - `libpearl`: path `../libpearl` (sibling `libpearl` directory/symlink to
    the installed source tree `/usr/share/zig/libpearl/`).
  - `libpearl_i18n`: path `../libpearl/i18n`.

### 11.2 `build.zig`

- `version = b.option([]const u8, "version", "Version reported by onda") orelse
  @import("build.zig.zon").version`, exposed to the executable through the
  `onda_version` options module. The Devario PKGBUILDs pass
  `-Dversion="$pkgver"`; the default remains `build.zig.zon`.
- `system_core = b.option(bool, "system-core", "Link the installed libpearl-1
  core instead of building it in-tree") orelse true`.
- `libpearl = b.dependency("libpearl", .{ .target = target, .optimize =
  optimize, .@"system-core" = system_core })`; import
  `libpearl.module("libpearl")` into onda as `pearl`.
- `libpearl_i18n = b.dependency("libpearl_i18n", .{ .target = target,
  .optimize = optimize })`; import `libpearl_i18n.module("libpearl-i18n")` as
  `pearl_i18n`.
- `system-core=true` links the installed shared core `pearl-1` (default for
  onda so compatible core updates apply without rebuilding); `false` embeds
  libpearl's static in-tree core. Dev/packaging provides the sibling `libpearl`
  link to `/usr/share/zig/libpearl/`; do not copy the tree into the repo.
- GTK modules from the **same** gobject instance:
  `b.dependency("gobject", .{...}).module("gtk4"|"gdk4"|"gio2"|"glib2"|"gobject2")`.
  Add them as imports to onda's root module. Do **not** add a second gobject copy.
- mpv bindings: translate_c `Translator` over a wrapper header
  `bindings/mpv.h` including `<mpv/client.h>`, `<mpv/render.h>`, `<mpv/render_gl.h>`;
  `linkSystemLibrary("mpv", .{ .use_pkg_config = .yes })`.
  **Do not use `@cImport`** — Zig 0.17.1 uses the translate_c package (libpearl's
  pattern).
- epoxy: `linkSystemLibrary("epoxy", pkg-config)`; bind `epoxy_eglGetProcAddress`
  (translate_c header `<epoxy/gl.h>` or extern decl).
- GDK backend display getters: add gobject modules `gdkwayland4` and `gdkx114`
  from the same dependency instance (no translate_c headers needed); verified in
  the Phase 1 render probe on both backends.
- libpearl's facade module supplies its own GTK/libpng/libarchive/libcurl/core
  dependencies; onda imports the module without duplicating them.
  `glib-compile-resources` runs inside libpearl's build when needed.
- Executable `onda`; install desktop `org.aqueous.Onda.desktop`, icon
  `org.aqueous.Onda`, metainfo. `zig build test` (§12.4).

### 11.3 Module import names (verified)

- Facade module name is **`libpearl`** (libpearl `build.zig:88`); the demo aliases it
  `pearl`. onda chooses the alias explicitly in `build.zig`; do not guess.
- i18n module name is **`libpearl-i18n`** (libpearl `i18n/build.zig`); onda
  aliases it as `pearl_i18n`.
- GTK module names: `gtk4`, `gdk4`, `gio2`, `glib2`, `gobject2` (zig-gobject).

---

## 12. Phases & acceptance criteria (corrected)

### Phase 1 — wiring & render spike
Build against installed libpearl via sibling path dependencies (`../libpearl`
and `../libpearl/i18n`, linked to `/usr/share/zig/libpearl/`) with the default
dynamic `-Dsystem-core=true`, plus mpv on Zig 0.17.1; play video in a
libpearl-styled window with a Pearl control bar overlay.
- Builds; dependency instances unify (no duplicate gobject).
- Video renders (correct FBO/flip/viewport); resize, fullscreen toggle, hide/show
  video area cause no crash; a second file plays afterwards.
- **hwdec criterion is conditional**: with `hwdec=auto-safe`,
  `hwdec-current` non-empty **on GPUs/codecs that support it**; fallback documented
  where unsupported (VM, NVIDIA nvdec limits).
- **Key-forwarding probe is observable**: forward a key bound to an observable
  effect (e.g. `SPACE`→`pause` property flips, or `--input-test`-style log), since
  default bindings alone give no visible proof.
- Clean shutdown via §10.4.
- **[PROBE]** tasks resolved: renderer under vo=libmpv; `epoxy_eglGetProcAddress`
  resolves all procs; mouse coordinate space; `mouse` mode choices; GL API forcing;
  appearance Snapshot acquisition; zig-gobject flag/option keys; fractional-scale
  setup. Record results; raise libpearl gaps with the team.
- Time-box: 1–2 weeks part-time.

### Phase 2 — playback controls
Transport, seekbar (§9.2), volume/mute, state cache, input forwarding (§7).
- Controls always show mpv's actual state; sync commands; rejected commands reported.
- UI responsive during playback; no freeze/hang, bounded memory (no growth
  leak), no `QUEUE_OVERFLOW` spam.
- Close window during playback → clean exit.
- Provides measured pace for later estimates.

### Phase 3 — interface
Window layout, Pearl control strip that hides on pointer idle, fullscreen, both
appearances. Overlay styling: libpearl tokens if shipped, else onda-local CSS (§9.1).
- Fullscreen button reflects `fullscreen` and cycles fullscreen.
- Light & dark correct; controls readable over bright/dark video.
- Pointer move / key press restores hidden controls (windowed + fullscreen).
- Small-window resize and fullscreen transitions leave layout intact.
- Cursor autohide exempts controls (§7.3).

### Phase 4 — MVP complete
Basic playlist (list/next/prev/highlight), audio+sub track selection, reserved GUI
keys + forwarding, loading/error states, open via chooser
(`GtkFileChooserNative`)/DnD/CLI. `keep-open` stays upstream (`no`); EOF via
`eof-reached` + `idle-active`. Failed files → `status(.failure)`, player usable.
- Every named feature works.
- Unreadable/unsupported file → error state, player usable.
- Failed playlist item → mpv auto-advances, failure reported.
- Non-media drop refused **before** touching mpv (MIME/extension pre-check), without
  disturbing playback.

### Phase 5 — beyond MVP (chosen after review)
MPRIS (D-Bus via GIO/GDBus through the pinned zig-gobject bindings; no new thread
zone violating Rule 1), preferences + settings storage (`$XDG_CONFIG_HOME/onda/preferences.json`
and `last-good.json`), dedicated six-page settings screen with schema v2 typed
player overrides and interface preferences, theme modes (Follow Pearl / Light /
Dark / System GTK theme plus published palette + portal appearance), playlist
reorder/remove and add-to-playlist append action, extra mpv options
(format/validation/init-vs-runtime; rejected option reported, onda still
starts).
- MPRIS bus name `org.mpris.MediaPlayer2.onda` (single-instance GApplication; no
  instance suffix); remote control + track/state visible to other apps. Stop
  retains the playlist and MPRIS Play restarts the last active entry.
- Preferences survive restart; invalid value refused/corrected. Schema v1 files
  migrate preserving `mpv_options`; strict schema v2 validation rejects invalid
  values, duplicate/reserved options, and extra options that conflict with typed
  Playback/Video/Audio/Subtitles/Interface overrides (naming the option in UI
  errors). Invalid files fall back through `last-good.json` to defaults with a
  notice; a rejected startup option is reported without preventing startup.
- Six-page settings screen (`Player`: Playback, Video, Audio, Subtitles;
  `Application`: Interface, Advanced) opens from the top bar or `Ctrl+,`, reloads
  saved overrides over mpv effective values, discards edits on Cancel, pauses
  playback while open and resumes if it paused it, and saves atomically after
  applying runtime-capable options. Untouched controls are not persisted;
  non-toggle rows can clear their override; unknown effective mpv choices are
  preserved; Advanced edits reload on open and support add/remove up to the
  schema limit.
- Interface preferences apply live after Save: theme modes (`follow_pearl`,
  `light`, `dark`, `native_gtk` with `Style.setWidgets(false)`), player bar
  visibility (`always`, `fullscreen_only`, `never`), and mpv-backed
  `cursor-autohide`, `cursor-autohide-fs-only`, and `fullscreen` (start
  fullscreen) overrides. Restart-required/removed options are reported via the
  save toast and apply on next start.
- Deferred (not new functionality): seekbar previews, yt-dlp site extraction
  (upstream ytdl already loads), resume position (upstream watch-later),
  screenshots/chapters GUI (mpv commands already reachable), audio device selection,
  translations beyond English, Pearl console/stats/select reimplementation.

### 12.4 Test scope (`zig build test`)
Unit-test the pure logic that does not need a display: keyval→key-name mapping,
mpv_node parser (+ ownership/free paths), state-cache reducers, seekbar state
machine (drag latch/throttle/unknown-duration), CLI parsing, pending-queue gate,
settings catalog validation/effective values/override persistence, preferences
schema v2 round-trip/migration/conflict checks, theme-mode resolution, and
input key-forwarding toggles. Render/GL lifecycle and hwdec are manual Phase 1
gates (no headless GL assumption).

---

## 13. Open verification tasks ([PROBE] consolidated)

Resolved probes are recorded with evidence in `docs/PROBES.md`; numbering is
retained. No verification tasks are open.

---

## 14. Do NOT invent (hallucination traps → correct facts)

- **`@cImport`** on Zig 0.17.1 → use the **translate_c** package (libpearl's pattern).
- **`epoxy_glGetProcAddress`** → does not exist here; use **`epoxy_eglGetProcAddress`**.
- **`gdk_gl_context_get_proc_address`** → not public in GTK4; use epoxy.
- **Render to FBO 0** → GTK4 GLArea uses its **own FBO**; query `GL_FRAMEBUFFER_BINDING`.
- **Logical-pixel viewport** → use **physical pixels** (× scale factor); set `FLIP_Y`.
- **`widgets.slider` for the seekbar** → it is fixed 0–100 step 1 with a title; use a
  **custom GtkScale**.
- **`widgets.listBind` for the playlist** → hardwired StringObject + executable icon;
  use a **custom model + factory**.
- **libpearl toast/snackbar** → none exists; build a minimal Pearl transient overlay.
- **libpearl settings page / window / menu constructors** → only primitives
  (disclosure/formRow/section/menuItem); assemble pages yourself.
- **`config=no` / `input-default-bindings=no` / `keep-open=always`
  / `ytdl=no`** → NOT set; `config=yes`, `config-dir=$XDG_CONFIG_HOME/onda/mpv`,
  and `input-default-bindings=yes` isolate config to Onda and keep default
  bindings active (§5.1). Only §5.1 overrides are authoritative.
- **Global `~/.config/mpv` / `/etc/mpv` / `MPV_HOME`** → not loaded; `config-dir`
  scopes mpv configuration to Onda. Do not set `config=no`; Onda-scoped
  `mpv.conf`, `input.conf`, and scripts remain supported.
- **onda shortcut table / onda mouse gestures** → mpv owns bindings; onda forwards
  (§7) + tiny reserved GUI set only.
- **GDK autorepeat / double-click forwarded as-is** → drop autorepeat (mpv repeats);
  forward raw button down/up (mpv synthesizes dbl).
- **`mpv_render_context_free` after `mpv_terminate_destroy`** → free **before** destroy.
- **Calling mpv/GTK from wakeup/update callbacks** → callbacks only schedule idles.
- **Unbounded drain loop** → bound + re-arm (§8.2).
- **Second gobject dependency instance** → reuse libpearl's exact pin (§11).
- **A standalone VO with a render context** → render API requires **`vo=libmpv`**
  set explicitly in the §5.1 overrides; auto-probing does not select it on mpv 0.42.
- **Restyling subtitles / reimplementing mpv console/stats/select** → out of scope
  (content / Pragmatic Pearl keeps them mpv-styled).
- **New player features** (previews, auto-skip, resume logic) → forbidden (§1).

---

## 15. libpearl facade API reference (verified, `/usr/share/zig/libpearl/src/facade.zig`)

```
pearl.init() void
pearl.scope(widget: *gtk.Widget, classes: []const [:0]const u8) void
pearl.styleCss() []const u8            // process-lifetime; do not free
pearl.Style.init(display: *gdk.Display) Style   // by value
Style.apply(widget: *gtk.Widget) void
Style.setPalette(scope: [:0]const u8, palette: theme.Palette) void
Style.setWidgets(enabled: bool) void
Style.refresh() void ; Style.deinit() void
pearl.theme.{Palette, dark, light} ; pearl.appearance.Snapshot ; pearl.selection.{Variant,Mode}
pearl.widgets:
  label(text: [*:0]const u8, class: ?[*:0]const u8) *gtk.Label
  column(spacing: c_int) *gtk.Box ; row(spacing: c_int) *gtk.Box
  icon(symbol: [*:0]const u8) *gtk.Image
  iconButton(symbol, tooltip: [*:0]const u8) *gtk.Button
  menuItem(symbol: ?[*:0]const u8, text: [*:0]const u8) MenuItem{button,label}
  card() *gtk.Box ; section(title,detail,trailing) *gtk.Box
  disclosure(title, summary: ?[*:0]const u8) Disclosure{expander,heading,summary}
  formRow(host: *gtk.Box, title: [:0]const u8, description: ?[:0]const u8, control: *gtk.Widget) void
  formLine(...) *gtk.FlowBox ; clamp(comptime maximum: c_int, child) *gtk.Widget
  tile(symbol, title, subtitle, active: bool) Tile{button,subtitle}
  pill(text, active: bool) *gtk.ToggleButton
  slider(title: *gtk.Label, symbol: [*:0]const u8, value: f64) {box,scale,symbol}  // 0–100 step 1
  volumeSymbol(muted: bool, percent: u8) [*:0]const u8
  status(kind: Status{empty,failure,pending}, title, detail: *gtk.Label) *gtk.Box
  listSetup / listBind   // StringObject-only; NOT for the playlist (§9.3)
```
Ownership: constructors return floating GTK refs (parent owns on append);
`readable` copies into the passed allocator; static icon strings never freed.
All libpearl calls on the GTK main thread (ABI contract).
