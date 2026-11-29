---
name: isa-player
description: Build, debug, change or explain ISA Player, the user's custom macOS video player (fork of IINA 1.5.1 with a custom libmpv from mpv master + libplacebo 7.387). Repo github.com/shashankkongara/isa-player-mac, Mac working copy ~/Documents/Projects/ISAPlayer, app /Applications/ISA Player.app. Use when the user mentions ISA Player, isa-player-mac, black bars / letterbox / fill screen, Dolby Vision or HDR colours (violet/green picture), 4K or 60 fps stutter or dropped frames, subtitle size, audio/subtitle track buttons, online subtitle search, the player icon, or rebuilding/reinstalling the player or its engine.
---

# ISA Player – how it works and everything learned building it

Read this fully before changing anything. Most "obvious" approaches were tried and failed for the
reasons written here. The README (`README.md`) has the same architecture with rendered diagrams and
the drawings in `docs/images/` (`player-window.svg`, `crop-and-fill.svg`, `detector.svg`,
`subtitles.svg`, `icon.svg`).

## Current state (2026-11-29)

| | |
|---|---|
| Repo | `https://github.com/shashankkongara/isa-player-mac`, branch `main` (public). IINA's full history + ISA commits on top. |
| Mac working copy | `~/Documents/Projects/ISAPlayer` – a git checkout tracking `origin/main`. Branch `backup/before-github` holds the pre-GitHub local history (it had the compiled libraries committed). |
| Installed app | `/Applications/ISA Player.app`, bundle id `com.isaplayer.app`, prefs domain `com.isaplayer.app`. |
| Base | IINA tag `v1.5.1` + upstream commit `171334e` (choppy full-screen animation fix, IINA #6634). |
| Engine | libmpv from mpv master `isa-build/MPV_COMMIT` (33b4c05…) + `isa-build/mpv-subtitle-crop-fix.patch`, libplacebo `v7.387.0` + `isa-build/libplacebo-rect-texture-fix.patch`. Everything else: IINA's prebuilt dylibs (FFmpeg 9.0.1, libass 0.17.5, …), pinned by `isa-build/iina-dylibs.sha256`. |
| Machine | MacBook Pro M5 Pro, 24 GB, macOS 27.2, Xcode 27.2, built-in display + a 6K monitor. |
| Related | ISA Mount (skill `gdrive-stream-mount`, repo `isa-mount-mac`) streams the user's Google Drive into `~/ISA Mount`. Their movies live there (was `~/StreamMount`). Test DV file: `~/ISA Mount/The.Raja.Saab.2026.2160p…DV.H265-OlaM.mkv` (DV profile 5, 24 fps, 3 h, 24 GB). |

## Rules (learned the hard way – follow them)

1. **Push from the cloud session's clone, never from the Mac.** Claude's GitHub access lives in the
   cloud session (Claude GitHub App). Cloud sessions are not allowed to use the Mac's own git logins
   (keychain, SSH keys, `gh` login), so `git push` on the Mac fails with "could not read Username",
   and installing `gh` there to sign in was blocked by the Mac's safety checks. Workflow: edit/build/
   test on the Mac → bring changed text files into the cloud clone (verify with `shasum -a 256` on both
   sides) → commit and push from the cloud → on the Mac `git fetch origin && git merge --ff-only
   origin/main`. This is exactly how ISA Mount works too.
2. **Keep the repo text only.** No dylibs, no PNG/JPEG. Compiled files can't travel from the Mac to
   the cloud clone (only text passes through), so a repo that needs them can't be pushed. Use SVG for
   images. The engine is rebuilt from source by `isa-build/setup.sh`.
3. **Before quitting or reinstalling the player, check whether the user is watching something**:
   `ps -axo comm | grep -E "ISA Player|IINA|Movist|Infuse|VLC"`. Test with the *build* copy
   (`build.noindex/Build/Products/Release/ISA Player.app`, opened with `open -n`) and only ever kill that
   (`pkill -f "Release/ISA Player.app/Contents/MacOS"` – `perftest.sh`/`subtest.sh` do this). To install
   while the user's copy is open, `rm -rf` + `ditto` the bundle into /Applications without quitting it
   (the running copy keeps its old files; the fix applies on next launch) – `build.sh --install` does
   exactly this and never quits the user's copy.
9. **Build output lives in `build.noindex/`** (Xcode `-derivedDataPath build.noindex`). Spotlight skips
   folders ending in `.noindex`; with the old `build/` folder Spotlight listed two "ISA Player" apps
   (the build copy as "Release" and the installed one). Same trick as ISA Mount's `build/ISAMount.noindex`.
   Don't delete `~/Library/Application Support/com.isaplayer.app/watch_later` – it holds the user's resume
   positions (deleted once by mistake).
4. **Never ship a playback change without playing a real 4K HDR / Dolby Vision file.** The first
   version shipped with DV untested and showed a violet picture. The user was rightly upset.
5. **Measure before and after** (`perftest.sh`, mpv log). Don't tune blindly.
6. Don't reverse-engineer or copy other players' binaries (Movist Pro is closed source; IINA is GPLv3
   so forking it is fine).
7. Keep GitHub, the README (with diagrams) and this skill up to date after every change.
8. The user wants Claude to do everything and doesn't want Terminal steps. Explain *why* when
   something can't be done, and give the one smallest action they need to take.

## Architecture

```mermaid
flowchart TB
    subgraph APP["ISA Player.app (Swift/AppKit · module name still IINA)"]
        UI["MainWindowController · MenuController<br/>control bar, menus, key bindings"]
        PC["PlayerCore (one per window)<br/>PlaybackInfo = state"]
        ISA["ISABlackBars.swift<br/>ISABlackBarDetector.m"]
        VL["ViewLayer : CAOpenGLLayer"]
    end
    subgraph MPV["libmpv (custom, mpv master)"]
        CORE["core thread<br/>demux, decode, A/V sync"]
        RA["render API<br/>gpu-next renderer"]
    end
    subgraph LIB["libraries"]
        FF["FFmpeg 9.0.1 + VideoToolbox"]
        PL["libplacebo 7.387 (patched)"]
        ASS["libass"]
    end
    UI --> PC --> |"mpv_set_property / command<br/>(MPVController)"| CORE
    ISA --> PC
    CORE --> |"events: START_FILE, FILE_LOADED,<br/>PLAYBACK_RESTART…"| PC
    VL --> |"draw(inCGLContext:) →<br/>mpv_render_context_render"| RA --> PL
    CORE --> FF
    CORE --> ASS
```

### Threads

| Thread | What runs there |
|---|---|
| Main thread | All UI, `PlayerCore` methods, ISA feature code (`isaBlackBarsFileLoaded`, toggles). mpv properties are set from here. |
| `com.colliderli.iina.controller` queue | `MPVController.handleEvent` – reads mpv events, then hops to main (`DispatchQueue.main.async { player.fileLoaded() }`). |
| mpv core threads | Demux, decode (VideoToolbox), audio output, timing. |
| CAOpenGLLayer display | `ViewLayer.draw(inCGLContext:)` calls `mpv_render_context_render`; after presenting, `mpv_render_context_report_swap` (so `display-resample` timing works). |
| `com.isaplayer.blackbars` queue | `ISABlackBarDetector.detectInFile` (software decode of 9 frames), result back on main. |

### Opening a file

```mermaid
sequenceDiagram
    participant U as User / Finder
    participant P as PlayerCore (main)
    participant M as mpv core
    participant C as MPVController queue
    U->>P: openURLs([url])
    P->>M: loadfile url
    M-->>C: MPV_EVENT_START_FILE
    C->>P: fileStarted(path:)
    M-->>C: MPV_EVENT_FILE_LOADED
    C->>P: fileLoaded()
    P->>P: info.state = .loaded
    P->>P: isaBlackBarsFileLoaded()
    Note over P: isaTuneVideoSync() → video-sync by fps<br/>isaApplyBlackBarsOnLoad() → reset crop,<br/>re-apply if removal is on / automatic
    M-->>C: MPV_EVENT_PLAYBACK_RESTART
    C->>P: playbackRestarted()
```

### The frame pipeline

`file → FFmpeg demux → VideoToolbox decode (P010 GPU surface, wrapped as an OpenGL rectangle
texture) → libplacebo: Dolby Vision reshape → video-crop → libass subtitles blended into the frame →
scale + panscan → tone/gamut map to the display (EDR on HDR screens) → CAOpenGLLayer`. Everything ISA Player adds happens
at render time through mpv properties, so **hardware decoding is never turned off**. (IINA's own Crop
menu inserts an FFmpeg `crop` filter, which needs software decoding – avoid it for 4K.)

## Dolby Vision

- Streaming DV releases are usually **profile 5**: the picture is stored in Dolby's IPTPQc2 colour
  space and every frame carries an RPU (reshaping metadata). Ignoring it gives a **violet/green**
  picture. Profile 8 files have an HDR10 base layer and look roughly right even without DV support.
- FFmpeg parses the RPU into frame side data; mpv maps it (`pl_map_avdovi_metadata`) and **libplacebo
  applies the reshaping – only in the `gpu-next` renderer**.
- IINA 1.5.1's libmpv (mpv 0.41) gives embedding apps only the old `gpu` renderer through the render
  API. mpv master added `MPV_RENDER_PARAM_RENDERER`; when the app doesn't set it, mpv uses
  `gpu-next` if it initialises on the backend (OpenGL here). So ISA Player's Swift code needed no
  change: swapping in the new libmpv + libplacebo was the fix.
- How to verify in an mpv log (`--mpv-log-file=/tmp/isa-mpv.log`):
  `Using the gpu-next renderer.` and `Decoder format: 3840x2160 … videotoolbox[p010] dolbyvision/bt.2020/pq`.
  Harmless warning on some files: `hevc: Multiple Dolby Vision RPUs found in one AU`.
- libplacebo is built with `-Dlibdovi=disabled`; FFmpeg's RPU parsing is enough for P5 reshaping.

## The engine build (`isa-build/build-engine.sh`)

```mermaid
flowchart LR
    S["pinned sources<br/>(sha256 checked)"] --> H["staging prefix<br/>headers + .pc files<br/>+ links to deps/lib"]
    H --> LP["libplacebo 7.387<br/>+ rect patch"]
    LP --> MP["libmpv (mpv master)"]
    MP --> I["install_name → @rpath<br/>codesign -s -<br/>copy into deps/lib"]
```

It builds only libplacebo and libmpv, against IINA's prebuilt dylibs in `deps/lib`, using headers
from matching sources. Gotchas, each one hit for real:

| Problem | Fix (all automated in the script) |
|---|---|
| mpv exits at launch with no window, no crash report, exit code 0: `libavcodec: build version 63.1.102 incompatible with runtime version 63.1.101` (found with `lldb` breakpoint on `exit` – `check_library_versions`) | Built against FFmpeg 9.0.2 headers but the dylibs are 9.0.1. The script rewrites every `*_VERSION_MICRO` in the staged headers to `101`. |
| `libavutil/ffversion.h` missing (generated file) | Script writes it (`FFMPEG_VERSION "9.0.1"`). |
| `libbluray/log_control.h` missing | Copy `util/log_control.h` and `file/filesystem.h` from libbluray sources. |
| IINA's dylib set has no libjpeg-dev headers handy | `-Djpeg=disabled` (screenshots use other formats). |
| `pkg-config` must only see the staging prefix | `PKG_CONFIG_LIBDIR=$PFX/lib/pkgconfig`, pkgconf from `pip --user`. |
| Install names point at the build folder | `install_name_tool -id/-change` to `@rpath/libplacebo.387.dylib`, ad-hoc sign. |
| Xcode project referenced `libplacebo.360` and `libjxl.0.11` | `project.pbxproj` updated to `libplacebo.387.dylib`, `libjxl*.0.13.dylib`. |
| `other/download_libs.sh` insisted the folder was named `iina` | Now finds the root as the parent of `other/`. |
| IINA's download URL always serves its *latest* libraries | `setup.sh` checks them against `iina-dylibs.sha256` and stops with an explanation if IINA changed them. |
| Subtitles vanished with black bars removed on files with built-in bars | `mpv-subtitle-crop-fix.patch` (see Subtitles). |

Engine builds are cached in `~/Library/Caches/com.isaplayer.build/engine-<hash of MPV_COMMIT +
all isa-build/*.patch + build-engine.sh>/`. A fresh clone → `setup.sh` → `build.sh` was verified end to end
(about 1 minute for the engine on the M5 Pro).

### The libplacebo patch (rectangle textures)

VideoToolbox frames reach OpenGL as `GL_TEXTURE_RECTANGLE` (`sampler2DRect`). libplacebo's scalers
(bicubic, hermite, gaussian, oversample, polar, ortho, distort) emit
`vec2 size = vec2(textureSize(tex, 0));`, and GLSL has no `textureSize(sampler2DRect, int)` overload,
so the pass **failed to compile and silently fell back** (seen as `Failed compiling/linking GLSL
program … textureSize(sampler2DRect, int)` in the mpv log). Rectangle textures already use pixel
coordinates (libplacebo sets `pt = 1`), so the correct `size` there is `vec2(1.0)`. The patch adds
`sample_src_is_rect()` and emits `vec2(1.0)` for rectangle textures. Check after any libplacebo
update: `grep -c 'Failed compiling' /tmp/isa-mpv.log` must be 0.

## Black bar removal

Two kinds of bars: **baked into the file** (2.39:1 picture in a 16:9 frame → must detect and crop)
and **from the screen shape** (2.39:1 on 16:10 → must zoom to fill, trimming the sides).

### Detector (`ISABlackBarDetector.m`)

- Opens the file with FFmpeg (separately from mpv), picks the best video stream, slice-threaded
  software decoder (one frame per packet, no pipeline delay).
- 9 samples evenly between 10% and 90% of the duration (skips intros/credits); seeks with
  `AVSEEK_FLAG_BACKWARD`, takes the first decoded frame (max 400 packets).
- Reads the luma plane directly for planar YUV of any depth (P010/yuv420p10le included, shifting to
  8-bit), else converts to GRAY8 with swscale.
- A row/column is black when `average ≤ black + 14` **and** at most 0.5% of samples are brighter
  than `black + 40` (`black` = 16 for limited range, 0 for full). Scans inward from each edge,
  every 2nd pixel.
- A frame is unusable if the remaining picture is under a quarter of the frame (fades, dark shots).
- Takes the **smallest** bar on each side across usable frames (dark scenes only make bars look
  bigger, so this never cuts into the picture). Needs ≥ 3 usable frames.
- Bars under 1% of the dimension are ignored; real bars get `max(2, height/540)` px extra (hides the
  blended grey edge line); offsets/sizes rounded to even.
- Measured: 0.04–0.1 s for 4K HEVC 10-bit; 3840×2160 with 277 px bars → `3840x1598+0+280`-ish.

### Applying (`ISABlackBars.swift`)

- State per player in `PlaybackInfo.isaBlackBars` (`ISABlackBarState`: `enabled`, `generation`,
  per-path `cache`). `generation` discards late detection results after a toggle or file change.
- On: `video-crop = WxH+X+Y` and `panscan = 1` (fill) or `0` (Keep Whole Picture). Off:
  `video-crop = ""`, `panscan = 0`. Streams (network) skip detection and just fill.
- Every `fileLoaded` resets crop/panscan first (never carry a crop to the next file), then re-applies
  if removal is on or "automatically" is set (`isaAutoRemoveBlackBars`).
- `panscan` is relative to the window, so it adapts to laptop vs monitor and full screen by itself.
  **Windowed**, IINA resizes the window to the cropped aspect, so there are no bars either – the
  window gets wider/shorter. (A screenshot taken right after toggling can catch the window
  mid-resize; wait ~1 s.)
- `video-crop` and `panscan` are removed from mpv `watch-later-options` in `MPVController.mpvInit`,
  so resuming a movie never restores an old zoom.
- UI: `Preference.ToolBarButton.blackBars` (icon `rectangle.expand.vertical`, highlighted
  `rectangle.inset.filled`), `IINACommand.toggleBlackBars` = `toggle-black-bars` bound to **B** via
  `#@iina b toggle-black-bars` in `iina/config/iina-default-input.conf`, Video menu items added in
  code by `ISAMenuActions.install` (after the Crop submenu) with states refreshed in
  `MenuController.updateVideoMenu`.

## Frame timing and smoothness

| Test (6K display, full screen) | video-sync | drops entering FS | steady drops |
|---|---|---|---|
| 4K60 HEVC 10-bit, 80 Mbps | audio (IINA default) | 17–40 | 0–4 per 15 s |
| 4K60 HEVC 10-bit | display-resample | 0–2 | 0 |
| 4K24 DV P5 | audio | 0 | 0 |
| 4K24 DV P5 | display-resample | 2–11 | 0 |

So `isaTuneVideoSync()` picks per file: `container-fps > 40` → `display-resample`, else `audio`.
Other measures: shader + ICC cache (`gpu-shader-cache-dir`, `icc-cache-dir` in
`~/Library/Caches/com.isaplayer.app/`), the upstream full-screen animation fix, the libplacebo patch.
GPU time per 4K60 frame ≈ 7 ms of a 16.7 ms budget (`vo-passes` property). Default scalers:
`scale=lanczos`, `dscale=hermite`.

## Subtitles

```mermaid
flowchart LR
    S["SRT / ASS cue at pts"] --> L["libass renders the text<br/>(coretext font fallback:<br/>Helvetica Neue → Kohinoor for Devanagari)"]
    L --> B["blend-subtitles=yes:<br/>overlay attached to the video frame"]
    B --> P["laid out in the visible picture<br/>(mpv-subtitle-crop-fix.patch)"]
    P --> O["scaled with the frame → screen"]
```

Settings (forced in `MPVController.mpvInit`, defaults in `Preference.swift`):

| Setting | Value | Why |
|---|---|---|
| `blend-subtitles` | `yes` (forced) | The gpu-next **overlay** path in libmpv (new in mpv master, Nov 2026) is broken in ISA Player: real-window captures showed the subtitle from ~8 s earlier, over an old frame, with letters of two lines mixed ("come**m.**" + stray "F"/"A"), and at other moments no subtitle although `sub-text` was set. Blended subtitles are part of the frame – the way VLC works – and were correct in every test. |
| `sub-use-margins`, `sub-ass-force-margins` | `no` (forced; `displayInLetterBox` default false) | With blending, "subtitles in the black bar" placed them outside the picture once it was zoomed, so they vanished. Subtitles now always sit at the bottom of the visible picture. |
| font / size / outline / shadow / margin | Helvetica Neue / 36 (≈5% of window height) / 1.6 / 0.6 / 30 | IINA's 55/3 looked "very big and bumpy" to the user. |

### The crop bug and its patch

Black bar removal sets `video-crop`. mpv's blend path computes the subtitle canvas margins from the
source crop (`mb = (crop.y1 - image_h) * ry` …). With a crop they go **negative**, so libass lays the
subtitle out against the *uncropped* frame. On 16:9 files with **built-in bars** (Hridayapoorvam,
The Raja Saab, Son of Sardaar 2) the subtitle sits at the bottom of that frame – inside the bar that the
crop removes – so it was invisible after pressing B and came back when the bars were restored. Files
stored without bars (Dhurandhar, 3840×1608) get no crop, only panscan, so they always worked.
`isa-build/mpv-subtitle-crop-fix.patch` (in `video/out/gpu_next/video.c`, `mppl_video_render_frame`)
clamps those margins at 0 for `blend-subtitles=yes`, so subtitles are laid out in the visible picture.

When bars are toggled while **paused**, mpv reuses the cached frame and its old subtitle overlay, so
`isaRedrawBlendedSubtitles()` does `seek 0 relative+exact` to redraw at once (toggling `sub-visibility`
does **not** trigger a redraw – tried).

### How to test subtitles (do this for any subtitle or crop change)

`zsh isa-build/tools/subtest.sh "<movie>" <start-s> /tmp/out [crop]` – crop from
`zsh isa-build/tools/bbtest.sh <movie>` (the detector harness, prints the `video-crop` B applies). It opens a test copy full screen,
applies crop + panscan, pauses on the next line (`pause_on_sub.py`) and captures the **real window**
(`screencapture -l`, window found by PID with `winid <pid>`). mpv's own `screenshot-to-file` renders
separately and did **not** show the overlay bug – always check the real window. Test at least: one
movie with built-in bars, one without, one Dolby Vision, an Indic-script track (Dhurandhar has Hindi
tracks 9/10).

## Audio / subtitle buttons and online subtitles

- Control bar default (`controlBarToolbarButtons`): audioTrack, subTrack, blackBars, playlist,
  settings. Audio button → `showAudioChooseMenu` (pop-up of `info.audioTracks`); subtitle button →
  IINA's `showSubChooseMenu` + "Search Subtitles Online…" (`isaAddOnlineSearch`).
- Keys: `a cycle audio`, `s cycle sub` in the default input config.
- Online search is IINA's OpenSubtitles REST client (`OpenSubClient.swift`, `OpenSubSubtitle.swift`):
  hash (first/last 64 KB + size) + cleaned file name + languages; results shown in
  `SubChooseViewController` inside the player OSD; download → temp folder → `sub-add`. Default
  language changed to `en` (`subLang`), otherwise IINA asks first. Account login (Settings →
  Subtitles) raises the daily quota.

## Rebrand – what changed and what deliberately didn't

- Changed: `PRODUCT_NAME = ISA Player`, `PRODUCT_BUNDLE_IDENTIFIER = com.isaplayer.app`
  (Safari extension `com.isaplayer.app.OpenInIINA`), menu titles, welcome window label, Sparkle
  feed removed + automatic checks off (`Info.plist`), new icon (`iina/iina.icon`, Icon Composer:
  ring/orbit/play/spark SVG layers + `icon.json`; `docs/images/icon.svg` is a flat copy for docs).
- Kept: Swift module name `IINA` (`PRODUCT_MODULE_NAME`, so `IINA-Swift.h` and Swift code keep
  working), entitlements file `iina/IINA.entitlements`, internal queue labels, target/scheme name
  `iina`, file names. Logs: `~/Library/Logs/com.isaplayer.app/` (enable logging in Settings →
  Advanced); settings: `defaults read com.isaplayer.app`.
- If the Dock shows the old icon: remove from Dock and add again (icon cache).

## Debugging recipes

- **Drive the engine**: start the app with
  `open -n "<app>" --args --mpv-input-ipc-server=/tmp/isa.sock --mpv-log-file=/tmp/isa-mpv.log <file>`,
  then `python3 isa-build/tools/ipc.py '["get_property","video-crop"]'`. Useful properties:
  `frame-drop-count`, `decoder-frame-drop-count`, `vo-delayed-frame-count`, `hwdec-current`,
  `video-params`, `osd-dimensions`, `vo-passes`, `sub-text`, `current-tracks/sub`.
- **Smoothness**: `zsh isa-build/tools/perftest.sh <file> 20 [--mpv-video-sync=…]`.
- **Screenshots**: mpv `screenshot-to-file <path> window` (picture as rendered; may miss subtitles
  after a seek) or `subtitles` (frame + subtitles). Real window with UI: compile
  `isa-build/tools/winid.swift`, then `screencapture -x -o -l <id> out.png`. Don't capture the whole
  screen – the user's other windows end up in it. The control bar only shows on mouse hover, and
  posting mouse events from a cloud session doesn't work.
- **App quits silently at launch**: run under lldb with breakpoints on `exit` and
  `-[NSApplication terminate:]` (`lldb --batch -o "b exit" -o run -o "bt 25" "<app>/Contents/MacOS/ISA Player"`).
- **New source files**: add to the Xcode project with the `xcodeproj` gem, run with
  `LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8` (otherwise "invalid byte sequence in US-ASCII").
- Quick test clips can be made with ffmpeg (`pip install --user imageio-ffmpeg` gives a binary):
  letterboxed 4K HEVC 10-bit via `testsrc2`/`gradients` + `pad`, `hevc_videotoolbox -profile:v main10`.

## History

1. v1: fork IINA 1.5.1 (newest tag matching IINA's prebuilt dylibs), rebrand, black bars, track
   buttons, online-search entry. Shipped with DV untested → violet picture on the user's movie.
2. DV fix: custom libmpv (mpv master) + libplacebo 7.387 → gpu-next. First build exited silently
   (FFmpeg micro-version check) → pinned header versions.
3. Found and patched libplacebo rectangle-texture shader failures; shader cache; per-fps video-sync;
   upstream full-screen fix; subtitle defaults; new icon.
4. GitHub: first attempt committed 102 MB of dylibs + PNG screenshots on the Mac, which couldn't be
   pushed (Mac has no GitHub login usable by cloud sessions). Redone as a text-only repo pushed from
   the cloud clone; engine built from source by `setup.sh`; verified by a fresh-clone build.
5. Subtitles: user reported mixed-up / missing subtitles. Root cause: libmpv gpu-next overlay path →
   switched to blended subtitles. Then: subtitles vanished after pressing B on movies with built-in
   bars → mpv patch laying subtitles out in the visible picture. User verified and approved.

## Ideas / open items

- Optional HDR → SDR tone-mapping presets for the built-in display vs the 6K monitor.
- Remember "Keep Whole Picture" per display.
- Black bars for streams (detect from mpv's own frames via `screenshot-raw` instead of FFmpeg).
- Track IINA releases: rebase onto a new tag, re-pin `iina-dylibs.sha256`, rebuild the engine.
