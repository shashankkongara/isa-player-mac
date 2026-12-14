---
name: isa-player
description: Build, debug, change or explain ISA Player, the user's custom macOS video player (Swift/AppKit app on a custom libmpv from mpv master + libplacebo 7.387). Repo github.com/shashankkongara/isa-player-mac, Mac working copy ~/Documents/Projects/ISAPlayer, app /Applications/ISA Player.app. Use when the user mentions ISA Player, isa-player-mac, black bars / letterbox / fill screen, Dolby Vision or HDR colours (violet/green picture), 4K or 60 fps stutter or dropped frames, subtitle size, audio/subtitle track buttons, online subtitle search, the player icon, or rebuilding/reinstalling the player or its engine.
---

# ISA Player – how it works and everything learned building it

Read this fully before changing anything. Most "obvious" approaches were tried and failed for the
reasons written here. The README (`README.md`) has the same architecture with rendered diagrams and
the drawings in `docs/images/` (`player-window.svg`, `crop-and-fill.svg`, `detector.svg`,
`subtitles.svg`, `icon.svg`).

## Current state (2026-11-30)

| | |
|---|---|
| Repo | `https://github.com/shashankkongara/isa-player-mac`, branch `main` (public). Full upstream history + ISA commits on top. |
| Mac working copy | `~/Documents/Projects/ISAPlayer` – a git checkout tracking `origin/main`. Branch `backup/before-github` holds the pre-GitHub local history (it had the compiled libraries committed). |
| Installed app | `/Applications/ISA Player.app`, bundle id `com.isaplayer.app`, prefs domain `com.isaplayer.app`. |
| Base | Upstream (github.com/iina/iina, GPLv3) tag `v1.5.1` + upstream commit `171334e` (choppy full-screen animation fix). Licence and copyright headers of upstream code stay as they are. |
| Engine | libmpv from mpv master `isa-build/MPV_COMMIT` (33b4c05…) + `isa-build/mpv-subtitle-crop-fix.patch` + `isa-build/mpv-subtitle-upload-fix.patch`, libplacebo `v7.387.0` + `isa-build/libplacebo-rect-texture-fix.patch`. Everything else: the upstream prebuilt dylibs (FFmpeg 9.0.1, libass 0.17.5, …), pinned by `isa-build/libs.sha256`. |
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
   `ps -axo comm | grep -E "ISA Player|upstream|Movist|Infuse|VLC"`. Test with the *build* copy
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
6. Don't reverse-engineer or copy other players' binaries (Movist Pro is closed source; upstream is GPLv3
   so forking it is fine).
7. Keep GitHub, the README (with diagrams) and this skill up to date after every change.
8. The user wants Claude to do everything and doesn't want Terminal steps. Explain *why* when
   something can't be done, and give the one smallest action they need to take.

## Architecture

```mermaid
flowchart TB
    subgraph APP["ISA Player.app (Swift/AppKit · module ISAPlayer)"]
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
| `com.isaplayer.app.controller` queue | `MPVController.handleEvent` – reads mpv events, then hops to main (`DispatchQueue.main.async { player.fileLoaded() }`). |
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
at render time through mpv properties, so **hardware decoding is never turned off**. (the upstream own Crop
menu inserts an FFmpeg `crop` filter, which needs software decoding – avoid it for 4K.)

## Dolby Vision

- Streaming DV releases are usually **profile 5**: the picture is stored in Dolby's IPTPQc2 colour
  space and every frame carries an RPU (reshaping metadata). Ignoring it gives a **violet/green**
  picture. Profile 8 files have an HDR10 base layer and look roughly right even without DV support.
- FFmpeg parses the RPU into frame side data; mpv maps it (`pl_map_avdovi_metadata`) and **libplacebo
  applies the reshaping – only in the `gpu-next` renderer**.
- Upstream 1.5.1's libmpv (mpv 0.41) gives embedding apps only the old `gpu` renderer through the render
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

It builds only libplacebo and libmpv, against the upstream prebuilt dylibs in `deps/lib`, using headers
from matching sources. Gotchas, each one hit for real:

| Problem | Fix (all automated in the script) |
|---|---|
| mpv exits at launch with no window, no crash report, exit code 0: `libavcodec: build version 63.1.102 incompatible with runtime version 63.1.101` (found with `lldb` breakpoint on `exit` – `check_library_versions`) | Built against FFmpeg 9.0.2 headers but the dylibs are 9.0.1. The script rewrites every `*_VERSION_MICRO` in the staged headers to `101`. |
| `libavutil/ffversion.h` missing (generated file) | Script writes it (`FFMPEG_VERSION "9.0.1"`). |
| `libbluray/log_control.h` missing | Copy `util/log_control.h` and `file/filesystem.h` from libbluray sources. |
| the upstream dylib set has no libjpeg-dev headers handy | `-Djpeg=disabled` (screenshots use other formats). |
| `pkg-config` must only see the staging prefix | `PKG_CONFIG_LIBDIR=$PFX/lib/pkgconfig`, pkgconf from `pip --user`. |
| Install names point at the build folder | `install_name_tool -id/-change` to `@rpath/libplacebo.387.dylib`, ad-hoc sign. |
| Xcode project referenced `libplacebo.360` and `libjxl.0.11` | `project.pbxproj` updated to `libplacebo.387.dylib`, `libjxl*.0.13.dylib`. |
| The upstream download script insisted on the old folder name | Now `isa-build/download-libs.sh`; finds the root as the parent of `isa-build/`. |
| the upstream download URL always serves its *latest* libraries | `setup.sh` checks them against `libs.sha256` and stops with an explanation if upstream changed them. |
| Subtitles vanished with black bars removed on files with built-in bars | `mpv-subtitle-crop-fix.patch` (see Subtitles). |
| Subtitles flickered on every line change (one frame of mixed letters) | `mpv-subtitle-upload-fix.patch` (see Subtitles → The flicker bug). |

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
- Measured (Dec 2026, bbtest): 2.0 s for the 4K DV clip, 7 s for a 4K HEVC file on ISA Mount, 11 s
  for another (network reads); 0.2–0.3 s for 1080p. The old "0.04–0.1 s" note was wrong.
  `skip_frame = AVDISCARD_NONKEY` was tried and **breaks detection** (open-GOP files give no frames →
  nil): don't.
- **Found before the click (14 Dec)**: `isaPrefetchBlackBars` runs 2 s after `fileLoaded`
  (`isaBlackBarsPrefetchDelay`, off with `isaBlackBarsPrefetch NO`) on a `.utility` queue with 2 decoder
  threads (`detectInFile:samples:threads:`); results also go to `ISABlackBarDiskCache`
  (`~/Library/Caches/<bundle>/blackbars.json`, key path|size|mtime). Concurrent askers share one
  detection (`state.waiting`). B with a known result: 3–38 ms to the first picture change (was 2.1 s);
  pressed in the first seconds it finishes the check at full speed. 0 dropped frames on the 4K DV
  clip while it runs. Measure with `isa-build/tools/barstime.py <app> <video> <wait> <fullscreen 0|1>`.

### The zoom itself (14 Dec, round 8: "it flickers for a split second")

- **What was wrong** (recorded frame by frame, not guessed): while a film plays, mpv only takes a
  new `video-zoom` when its video thread wakes for the next film frame (it sleeps until each frame's
  time, uninterruptibly), and every zoom change made the core re-read `current-window-scale`
  (observed by mpv's own `stats.lua` and by upstream), which waits for that same thread: so the zoom
  moved ~20 times a second in uneven steps, the main thread stalled up to 58 ms per step, and the
  extra forced redraws sometimes drew a fully **black frame** (a redraw of an older frame after newer
  ones were queued). Paused it was smooth (vo thread idle). `MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME`
  also blocks our GL queue after every new frame until its display time, so no extra draws fit.
- **Fix, full screen** (`isaLayerZoom`): the picture is moved by the video layer's `transform` at
  120 Hz on the main thread (no mpv calls per step, no extra redraws); mpv's crop/fill changes only
  once: off→on, the crop is set at the start (invisible: with fill 0 a letterbox crop only removes
  rows that are off the picture anyway, `cropIsInvisible`), the fill at the end; on→off, the fill
  goes to 0 at the start and the crop is removed after. Fill changes land on the right frame via
  `ViewLayer.isaQueueHandover`: drawing held while the settings change, then the next frame is drawn
  one pixel wider - **libmpv re-reads the vo options (`m_config_cache_update`) whenever the target
  size changes** - and gets the transform in the same transaction. The crop goes through a video
  reconfig instead (~0.15 s later, seen in `video-out-params/crop-h`), so the fill waits for it.
  Sine ease in-out, 0.5 s.
- Window recordings (`ScreenCaptureKit` window capture) sometimes show the transform one refresh
  before the new picture at the end; display recordings (`ISA_ZOOMREC_DISPLAY=1`) never did in 12
  runs: window capture composes the layers itself. Use the display mode to judge.
- Not used when windowed (the window reshapes), paused, zoomed/panned by hand, or for pillarbox
  crops: there the old mpv `video-zoom` path runs, now with `window-scale` unobserved for the half
  second (`MPVController.isaHoldWindowScale`, own reply id), async sets
  (`isaSetDoubleAsync`), sizes from the view, and forced redraws only when paused.
- Measured (`isa-build/tools/zoomrec.swift`, test window on the built-in screen via
  `isa-ui tobuiltin`): DV clip 40-100 picture steps per second, steps 3-5 px, 0 black frames,
  0 backward steps, 0 dropped frames; same on Aaryan (4K HDR) and Amaran (SDR) from ISA Mount.
  Before: 9-12 steps over 0.5 s, steps up to 90 px, a black frame in 1 of 2 runs.

### Applying (`ISABlackBars.swift`)

- State per player in `PlaybackInfo.isaBlackBars` (`ISABlackBarState`: `enabled`, `generation`,
  per-path `cache`). `generation` discards late detection results after a toggle or file change.
- On: `video-crop = WxH+X+Y` and `panscan = 1` (fill) or `0` (Keep Whole Picture). Off:
  `video-crop = ""`, `panscan = 0`. Streams (network) skip detection and just fill.
- Every `fileLoaded` resets crop/panscan first (never carry a crop to the next file), then re-applies
  if removal is on or "automatically" is set (`isaAutoRemoveBlackBars`).
- `panscan` is relative to the window, so it adapts to laptop vs monitor and full screen by itself.
  **Windowed**, upstream resizes the window to the cropped aspect, so there are no bars either – the
  window gets wider/shorter. (A screenshot taken right after toggling can catch the window
  mid-resize; wait ~1 s.)
- `video-crop`, `panscan` and `video-zoom` are removed from mpv `watch-later-options` in
  `MPVController.mpvInit`, so resuming a movie never restores an old zoom.
- **14 Dec: mpv master sometimes drops a `video-crop` change made during playback** (the option reads
  the new value, the picture stays uncropped, ~5 of 16 presses on a test film; this was the "B doesn't
  bring the bars back / over-zoomed" report on Hridayapoorvam). Re-setting the same value does nothing.
  `isaSetVideoCrop` (all three set sites) checks `video-out-params/crop-w/h` at 0.2/0.5/1.0 s
  (`video-params/crop-*` is the decoder's own value, without the user crop) and nudges with
  `video-aspect-override` = dw/dh and back (or `seek 0 relative+exact`), which applies it at once.
  The zoom's rest value is always 0 (it used to take the current `video-zoom`, so a stray zoom became
  permanent), and both zoom timers give up after 1.5 s and snap to the end state. Paused: the zoom waits
  for the crop reconfig (`video-out-params/crop-h`) before starting, else the forced redraw shows black.
- **Test copies have their own bundle id** (`com.isaplayer.app.test`, set by build.sh whenever
  `ISA_DERIVED` is not build.noindex; such a copy can't be `--install`ed). Before 14 Dec they shared
  `com.isaplayer.app` with his player, so a settings-panel test that toggled "Keep the whole picture" left it
  on in his real preferences (and hardware decoding off, auto-remove on): B then only trimmed the bars in
  full screen and he thought the fill was broken. uitest/perftest/subtest.sh and the Python tools
  (`testcopy.require_test_copy`) refuse any other copy. Launch arguments go to the argument domain, but
  `Preference.set` from a clicked setting writes the app domain, so isolation by bundle id is the only safe way.
- **Second zoom (14 Dec, his report "it zooms in, then zooms in again").** A new crop reaches the screen
  only with new film frames. The layer zoom gave up waiting after 1.0 s (and the watchdog after 1.5 s)
  and applied the fill anyway; with the crop not there yet the fill draws the uncropped 16:9 frame,
  which on his 16:9 monitor is the letterboxed picture again, and the late crop then zooms it a second
  time. The mpv (window/paused) path did the same after 0.6 s. Now both hold the zoom until the crop is on
  the picture (up to `isaCropWaitLimit` = 10 s), the mpv path sets the crop first and the zoom only once it
  shows (when the crop alone changes nothing on screen), and the "crop dropped" nudge only fires after the
  film has moved on 6+ frames without it (a buffering stream isn't nudged). Not reproduced on the test copy
  (crop arrived in 0.15 s every time); this was the one code path that could zoom twice. zoomsuite now
  records 6 s per press and fails on a second move (`zoommoves.py`); `key|button|click` input
  (`isa-ui clickbars` = the button's own action; `click` moves the real pointer, only when he is away).
- zoomsuite also checks the fill: after B with Keep whole off, the window capture must have 0 black rows
  (`edgebars.py`). Its motion verdict comes from content edges; a dark scene can fake a "jump back" on one edge
  (Hridayapoorvam ~5415 s): check the other edge in `r<n>.txt` before calling it a bug.
- Acceptance list and results: `isa-build/ACCEPTANCE.md`. Tools: `regress.py` (per-file pass, 20+ checks),
  `subcheck.py`, `barsedge.py`, `zoomsuite.sh <file> fixed|window|full YES|NO <n> [play|pause]`.
- UI: `Preference.ToolBarButton.blackBars` (icon `rectangle.expand.vertical`, highlighted
  `rectangle.inset.filled`), `ISACommand.toggleBlackBars` = `toggle-black-bars` bound to **B** via
  `#@iina b toggle-black-bars` in `ISAPlayer/config/default-input.conf`, Video menu items added in
  code by `ISAMenuActions.install` (after the Crop submenu) with states refreshed in
  `MenuController.updateVideoMenu`.

## Frame timing and smoothness

| Test (6K display, full screen) | video-sync | drops entering FS | steady drops |
|---|---|---|---|
| 4K60 HEVC 10-bit, 80 Mbps | audio (upstream default) | 17–40 | 0–4 per 15 s |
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
| font / size / outline / shadow / margin | Helvetica Neue / 36 (≈5% of window height) / 1.6 / 0.6 / 30 | the upstream 55/3 looked "very big and bumpy" to the user. |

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

### The flicker bug and its patch (13 Dec 2026)

User report: subtitles flicker when one line changes to the next, on every video, embedded or external.
Measured on Suits S04E06 (1080p h264 remux, embedded SRT): 47 bad frames in 170 s; after the fix 0.

**Cause 1 (engine).** mpv's gpu-next `upload_overlay_tex()` gave `pl_tex_upload` a completion
*callback*. With a callback, libplacebo's OpenGL backend sends uploads ≥ 32 KiB through a temporary
PBO, and on Apple's OpenGL that partial texture update only becomes visible **one frame late**. mpv
re-uploaded the subtitle atlas for every video frame into one recycled texture, so a steady line looked
fine, but the first frame of each new line was drawn with the new positions and the *previous* line's
pixels (smeared, mixed letters; blank when the texture had just grown). The same thing produced the
blank / mixed frames when restyling while paused and the "garbled at size ≥ 52" item – both gone now.
(An earlier attempt, "fresh texture per upload", failed because it kept the callback.)

`isa-build/mpv-subtitle-upload-fix.patch` (`video/out/gpu_next/video.c`):
- no callback → plain synchronous `glTexSubImage2D`, pixels are there before the frame is drawn;
- subtitle textures are **shared between frames**: keyed by (render index, `change_id`, packed size,
  format) with a reference count, so the atlas is uploaded once per subtitle change (about 14 per
  minute, 0.4–2 ms each) instead of once per video frame; a new line goes into the longest-idle
  texture (≥ 4 in rotation) so frames still queued keep their own pixels;
- frees the per-frame `parts` / `overlays` arrays in `unmap_frame` (upstream leaked them).
The OSD path (`p->osd_state`) is unchanged apart from the missing callback.

**Cause 2 (subtitle files).** Many SRT files leave a 1-frame hole between two lines (e.g. 94.059 →
94.094), which shows as one frame without subtitle. `MPVController.mpvInit` sets
`sub-fix-timing=yes` (mpv closes gaps < 210 ms on plain text lines).

With the engine fixed, a paused frame redraws correctly by itself on every subtitle option change, so
`ISASubtitleStyle` no longer does a zero seek per slider step (`scheduleRedraw` and
`isaRedrawSubtitlesIfPaused` were removed). Bars / track cycling still use `isaRedrawBlendedSubtitles()`.

**How to measure flicker** (works with the test window covered; it renders offscreen then):
1. `zsh isa-build/tools/uitest.sh <video>`, select the track / `sub-add`, seek.
2. `ipc.py /tmp/isat.sock '["script-message","isa-ui","subprobe","/path/out.bin"]'` – every rendered
   frame's lower 40 % (grey, half size) + `time-pos` + `sub-text` is appended to the file
   (`ViewLayer.isaSubtitleProbe`, test-only, costs frames at 4K60 – never judge drops with it on).
   Stop with `subprobe off`.
3. `python3 isa-build/tools/subflicker.py out.bin` lists per-frame text-edge counts and "suspect
   frames" (two jumps within 3 frames next to a `sub-text` change); `… out.bin png <dir> <a> <b>`
   writes those frames as PNG. **Look at every suspect** – bright moving film content is also flagged.
Compare against the old engine by swapping `Contents/Frameworks/libmpv.2.dylib` in the *build copy*.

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
  the upstream `showSubChooseMenu` + "Search Subtitles Online…" (`isaAddOnlineSearch`).
- Keys (default input config): `a script-message isa-cycle-audio` → `isaCycleAudio()` (next audio
  track, wraps, never off – mpv's `cycle audio` includes off); `v script-message isa-cycle-sub` →
  `isaCycleSubtitles()` (next track, then off; turns `sub-visibility` back on and redraws the paused
  frame); `s cycle sub`; `Ctrl+v cycle sub-visibility`. Both handlers are in `ISABlackBars.swift`, the
  script-message dispatch in `MPVController` (`MPV_EVENT_CLIENT_MESSAGE`).
- Subtitle button pop-up extras (`isaAddOnlineSearch`): Search Subtitles Online…, Subtitle Style…,
  Get English Subtitles from Subtitlecat, Generate English Subtitles (Apple) / Stop Generating.
- Online search is the upstream OpenSubtitles REST client (`OpenSubClient.swift`, `OpenSubSubtitle.swift`):
  hash (first/last 64 KB + size) + cleaned file name + languages; results shown in
  `SubChooseViewController` inside the player OSD; download → temp folder → `sub-add`. Default
  language changed to `en` (`subLang`), otherwise upstream asks first. Account login (Settings →
  Subtitles) raises the daily quota.

### Generate English subtitles (`ISAAutoSubtitles.swift`, `ISAAutoSubtitleEngine.swift`, `ISAAudioExtractor.m`)

Subtitles menu → Generate English Subtitles → Apple (fast) (also Stop Generating, Start Automatically
for Japanese Audio; IPC `script-message isa-autosubs generate apple|cancel|clear-saved`). macOS 26.4+.
- `ISAAudioExtractor` (FFmpeg + swresample) decodes the chosen audio stream to 16 kHz mono float.
- `ISAAutoSubtitleEngine`: `SpeechTranscriber` (ja-JP, `audioTimeRange` attributes) via `SpeechAnalyzer`,
  results split into lines (。？！, pauses > 0.6 s, > 6 s / 32 chars), translated with
  `TranslationSession(.highFidelity)`. A prewarmed spare engine makes a restart after a seek fast.
- **Timestamps must be whole samples and contiguous**: `feed()` stamps each buffer in samples of the
  buffer actually fed and never before the previous end. Millisecond `CMTime`s overlapped by a
  fraction and the analyzer stopped ("Audio input timestamp overlaps or precedes prior audio input").
  A job that hit an error is never marked complete.
- Whole-file job: from the playhead to the end, then the start; a seek into an undone part moves the
  work there. Network files (non-apfs/hfs) stay ≤ 240 s ahead while playing. 5-min local clip ≈ 16 s.
- Progress pill (`ISAProgressPill`) at the top of the window; lines near the playhead are written at
  once (SRT + `sub-reload`), the rest batched. Diagnostics: `/tmp/isa-autosubs.log`.
- Cache: `~/Library/Caches/com.isaplayer.app/auto-subtitles/<name-size>/apple/` (SRT + transcript.json).
- Quality: good sentences; names translated literally (翼 Tsubasa → "wings"), pronouns per sentence.
- Bake-off (`isa-lab/bakeoff/`, WhisperKit large-v3 / turbo vs Apple on 3 S.And.X clips, scored
  against Netflix subs): Apple chosen for speed; Whisper engines deferred by the user. WhisperKit's
  models were downloaded to `~/Documents/huggingface` for the bake-off – a sandbox-less app reading
  ~/Documents triggers a TCC prompt, so put models under Application Support if Whisper is added.

### Clear Saved Subtitles (`ISASubtitleCache.swift`)

Subtitles menu item and a menu bar icon (`ISAStatusMenu`, SF Symbol `captions.bubble`, installed in
`applicationDidFinishLaunching`) → deletes `auto-subtitles/` and `subtitlecat/` from the app's cache,
stops any generation and forgets in-memory transcripts. The menu shows count and size.

### Subtitlecat (`ISASubtitleCat.swift`)

"Get English Subtitles from Subtitlecat" (subtitle button pop-up and Subtitles menu; IPC:
`script-message isa-subcat search`). No API – it reads subtitlecat.com's HTML:
- Search `index.php?search=<code>`; rows are `<td><a href="subs/<n>/<name>.html">title</a> (translated
  from X)</td>` + download count. Result page: English is `href="/subs/<n>/<name>-en.srt"`; other
  languages may be `translate_from_server_folder('xx', '<name>-orig.srt', '/subs/<n>/')` buttons –
  with no English file the app downloads the orig and translates it with Apple Translation.
- **Rule (from the user): only the exact code.** `bkd-322-4k.mp4` → `BKD-322`; the site's search is
  fuzzy (returns BKD-194, BKD-117…) and those must never be offered or downloaded. Match on letters +
  digits with no extra digit after (BKD-3221 ≠ BKD-322); suffixes like `BKD-322un`, `BKD-322-C`,
  `BKD-322 eng` are the same video. Junk words (4k, 1080p, x265, HDR10…) are stripped first.
- One match loads at once; several → sheet with a drop-down (a pop-up NSMenu closed itself when the
  window lost focus). Files cached in `~/Library/Caches/<bundle id>/subtitlecat/`.
- Works without Cloudflare/captcha as of Nov 2026. The cloud session can't reach the site; test from the Mac.
- **Dec 2026: the site's search became whole-word.** "BKD-322" returns 0 rows although "BKD-322un" exists.
  When the code finds no exact-code row, `search` also asks for `<code>un`, `-un`, `-C`, `C`,
  `-uncensored`, `_whisper`, `-leak` in parallel, merges, dedupes by page and keeps exact-code titles only.
  Checked: BKD-322 → 1 match (BKD-322un), English loads; MEYD-532 → 7.

## Rebrand – what changed and what deliberately didn't

- Changed: `PRODUCT_NAME = ISA Player`, `PRODUCT_BUNDLE_IDENTIFIER = com.isaplayer.app`
  menu titles, welcome window label, Sparkle
  removed (see round 9 below), new icon (`ISAPlayer/ISAPlayer.icon`, Icon Composer:
  ring/orbit/play/spark SVG layers + `icon.json`; `docs/images/icon.svg` is a flat copy for docs).
- Module, folders, project and targets were renamed in round 10 (below). Logs: `~/Library/Logs/com.isaplayer.app/` (enable logging in Settings →
  Advanced); settings: `defaults read com.isaplayer.app`.
- **14 Dec, round 9 – no upstream name anywhere a user can see** (the user: the app is his own; the
  upstream name must not appear in the app). Removed: the welcome window's orange (i) "beta version"
  button and popover, the Sparkle updater (controller object, "Check for Updates…" menu item, both
  Settings update rows; the framework is still linked but never started), Help → Release Highlights
  and Website, the highlights window on first launch. Version is ISA Player's own: `MARKETING_VERSION
  = 1.0`, `CURRENT_PROJECT_VERSION` = build date (`Configs/Deployment.xcconfig`; the bundled
  OpenSubtitles plugin wants build >= 140). Welcome window shows the version only. Key binding
  preset renamed "ISA Player Default" (a saved choice of the old preset name is migrated at launch). URL scheme
  `isaplayer://` (Safari extension too). Help → ISA Player Help / GitHub open this repo.
  All user-visible text: `python3 isa-build/tools/rebrand.py` rewrites values in every `.strings`
  (all languages; keys untouched) and titles/text in `.xib`s; it keeps the Crowdin translators credit.
  Check a build: `zsh isa-build/tools/brandscan.sh <app>` (Info.plists, string values, nibs, rtf) and
  `script-message isa-ui uitext <file>` (every menu, both Settings windows page by page, About and the
  welcome window, as text). Deliberately left: the About window's License tab (`Contribution.rtf`,
  GPL notice with the upstream copyright) and Contributors tab (upstream contributors and
  translators), Finder Get Info copyright (`NSHumanReadableCopyright` in `InfoPlist.strings`), the
  bundled plugins' own names/authors, the OpenSubtitles user agent (registered with the API key) and
  Keychain item names (renaming would lose saved logins).
- **14 Dec, round 10 – the code's own names.** Source folder `ISAPlayer/`, project
  `ISAPlayer.xcodeproj`, target/scheme/module `ISAPlayer` (`ISAPlayer-Swift.h`,
  `ISAPlayer-Bridging-Header.h`, `ISAPlayer.entitlements`, `ISAPlayer.icon`), `Configs/ISAPlayer.xcconfig`,
  `ISAPlayer/config/default-input.conf`, `ISACommand.swift`; identifiers `iina…`/`IINA…` → `isa…`/`ISA…`;
  notification names, queue labels and drag types → `com.isaplayer.app.*`; Info.plist build keys
  `com.isaplayer.app.build.*` (InfoDictionary reads `<bundle id>.build.*`, so the build type is now
  read correctly). History files from before name the class `IINA.PlaybackHistory`:
  `HistoryController.read()` maps it (`NSKeyedUnarchiver.setClass`). Removed as unused: the Safari
  extension (OpenInIINA), the `iina-cli` and `iina-plugin` tools, browser extensions, upstream
  `.github`, crowdin, CONTRIBUTING, `plugins.json` and `other/` scripts (`download_libs.sh` →
  `isa-build/download-libs.sh`, `iina-dylibs.sha256` → `libs.sha256`). Deliberately kept, because
  they are saved data or outside interfaces: preference keys (`iinaLastPlayedFilePath`…), history
  coder keys (`IINAPH*`), window autosave names, `.strings` keys (`iina.<command>`,
  `settings.subAutoLoadIINA…`, looked up from saved key names), the `#@iina` key-binding command
  prefix in input.conf files, the plugin JS API (`iina.*`, `io.iina.*` ids, `.iinaplgz`), document
  type ids `io.iina.*`, Keychain item names, the OpenSubtitles user agent, licence/copyright lines.
  The prebuilt libraries and bundled plugins still come from the upstream project's servers.
- If the Dock shows the old icon: remove from Dock and add again (icon cache).

## Default video player

- **Only one ISA Player in Finder's Open With.** Launching or building any .app registers it with Launch
  Services, `.noindex` only keeps it out of Spotlight. On 14 Dec Open With showed three ISA Players (the
  build.noindex and build-test.noindex copies, plus stale entries for deleted clean-clone builds).
  `isa-build/tools/unregister.sh` (`lsregister -u`) now runs after every build and when the test tools
  quit their copy; `unregister.sh --all` clears every copy outside /Applications. "IINA" in the list is
  the real IINA app (`com.colliderli.iina`, /Applications/IINA.app), not ours.

`swift isa-build/tools/setdefault.swift` makes ISA Player the default app for every extension in its
video document types (37 on Nov 2026: mkv, mp4, mov, avi, wmv, webm, ts/m2ts/mts, flv, vob, rmvb, …);
audio, gif, playlists stay as they are; `--check` lists current defaults. Uses
`NSWorkspace.setDefaultApplication(at:toOpen:)` – no dialog was shown. The old
`LSSetDefaultRoleHandlerForContentType` returns noErr on macOS 27 but changes nothing (tried). Done for
the user on 2026-11-30 (before: mostly VLC and QuickTime, WebM → Chrome, SWF → Movist).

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

1. v1: fork of upstream 1.5.1 (newest tag matching the upstream prebuilt dylibs), rebrand, black bars, track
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
6. Nov 2026, built in a separate "ISA Player Beta" app (bundle `com.isaplayer.beta`, `build.sh --beta`)
   and moved into the main app once the user approved; the Beta app, its data and the `--beta` option
   were then removed: generate English subtitles (Apple), Subtitlecat (exact-code rule from the
   user), Clear Saved Subtitles + menu bar icon, Subtitle Style panel (snap sliders), V/A keys.

7. Dec 2026, again built in a separate Beta app first, then merged into main on the user's word
   (13 Dec) and every Beta trace removed (`--beta`, `build-beta.noindex`, the Beta app and its
   `com.isaplayer.beta` data): seek-bar previews, the new control bar with styled panels, smooth
   black bar zoom, track defaults, streaming boost for network drives.

8. 13 Dec 2026: subtitle flicker on line changes (user: "annoying me so much", named Suits S04E06).
   Root cause = late PBO texture upload in gpu-next on Apple OpenGL → `mpv-subtitle-upload-fix.patch`
   (shared subtitle textures, synchronous upload) + `sub-fix-timing=yes`. Lesson: the user's messages
   in a thread are not always delivered – re-read the thread during long work; and a crash of the
   *test copy* still shows him a "quit unexpectedly" dialog, so say so when it happens and show
   before/after pictures from the file he named, not only numbers.

## Seek previews, control bar, track defaults, streaming (Dec 2026)

- **Track defaults (`ISATrackDefaults.swift`)**: `isaApplyTrackDefaults()` runs in `PlayerCore.fileLoaded`:
  `sid=no` (V turns subtitles on), audio = first match of English → Telugu → Hindi by language code
  (`en/eng`, `te/tel`, also `te-IN`) or the word anywhere in the track title; file default wins among equals; no match →
  file's choice. `aid`/`sid` removed from `watch-later-options` so resuming doesn't restore old tracks. the upstream
  auto-loaded external subs and saved generated subs are added without being selected. Settings (defaults
  only): `isaSubtitlesOffByDefault`, `isaPreferredAudio` ("english,telugu,hindi"; order changed from Telugu-first on 14 Dec 2026 at the user's request).
  Checked: Suits started with `--mpv-aid=2` (Hindi) switches to English; Raja Saab (no English) picks Telugu over Hindi.
- **Seek previews (`ISAPreviewRenderer.swift`, `ISAPreviews.swift`)**: a second small mpv instance (vo=libmpv,
  own offscreen CGL context + FBO, `hr-seek=no`, no audio/subs, `cache=no`, 8 MiB demuxer) seeks to a key frame
  and renders 1024 px wide through gpu-next → Dolby Vision P5 / HDR look right (verified on The Raja Saab DV).
  Timeline in 10 s slots; the slot under the mouse is fetched first (newest wins), a background pass fills
  every 5 min → 2.5 min → 1 min (local files: every slot). On a non-local volume (ISA Mount is NFS/FUSE-T) the
  background pass runs only ≥ 8 s after open, ≥ 6 s after a seek, with `demuxer-cache-duration` ≥ 15 s, not
  `paused-for-cache`, no new dropped frames, one picture per 1.5 s. JPEGs in
  `~/Library/Caches/<bundle>/previews/<name-size>/s10-w1024/<slot>.jpg` (~70 KB each, 2 GB cap, oldest film first).
  Measured: 20 ms per picture locally; 0.45–1.5 s on ISA Mount (one 4 MB block each) while another film was
  streaming; 0 dropped frames on 4K60 with or without. Engine is freed after 2 idle minutes. Settings:
  `isaPreviews`, `isaPreviewBackgroundOnNetwork`, `isaPreviewCacheMB`, `isaPreviewLog` (→ /tmp/isa-preview.log),
  `isaPreviewHwdec`.
- **Control bar (`ISAControlBar.swift`)**: one bar over the bottom of the picture (seek bar with times; play,
  ±15 s, volume; title; audio, subtitles, black bars, speed, settings, full screen). All sizes =
  `scale = clamp(window width / 1150, 0.8, 2.0)`, recomputed in `layout()`/`windowDidResize`. Registered in
  `fadeableViews`, `currentControlBar` points at it, the upstream OSC views are forced hidden. Seek bar click =
  async key frame seek (`seek <t> absolute+keyframes`); dragging shows the preview and seeks on release. Preview is ~25 % of the
  window width, cropped like the picture when black bars are removed. `isaModernControls -bool NO` brings
  the upstream floating panel back.
- **Testing without the mouse / without disturbing the user**: `zsh isa-build/tools/uitest.sh <file> [--mpv-…]`
  starts the build copy (build.noindex) as a second instance, muted, with `open -n -g` (no focus);
  `ipc.py /tmp/isat.sock '["script-message","isa-ui","hover","0.4"]'`
  shows the controls with the preview at 40 % (`isa-ui show|hide|bars|winid <file>`,
  `isa-preview dump <sec> <jpg>|stats`); `uitest.sh --shot out.png` captures the window even on another Space;
  `--quit` stops it. NOT tested by Claude: real mouse hover/click/drag and full screen (the user was watching a
  film) – the user tests these.
- **Found while testing**: the main app's prefs had `hardwareDecoder = 0` (hardware decoding OFF, unknown
  since when). Set to 1 (auto) with the user's OK on 13 Dec 2026.
- Test clip: `/Users/Shared/ISA Player test/RajaSaab-DV-head.mkv` = first 640 MB of the DV P5 film (header says
  3 h, data ends at ~5 min; previews past that fail by design).

## AI assistant, Isa (built in a Beta 14 Dec 2026, merged into main the same day)

Built in a separate Beta app first (rounds 1–6 below mention it); on the user's word ("replace it with a
stable app … delete all the instances of the beta app") it moved into the main app and every Beta
trace went: `--beta`, `build-beta*.noindex`, the app and its data (moved to
`~/.Trash/ISA Player Beta removed 2026-12-14`), LaunchServices entries. Settings (`isaAssistant*`) and
the 9 chats were copied to `com.isaplayer.app` by hand. Keys: `ISAAssistantKeychain` reads the old
`com.isaplayer.beta.assistant` item the first time a key is needed, saves it under
`com.isaplayer.app.assistant` and deletes the old one (macOS may ask once). Test copies:
`ISA_DERIVED=build-test.noindex zsh isa-build/build.sh` (same bundle id, so pass every test setting as
a launch argument; tests touch his `MainWindowLastPosition`/`iinaLastPlayedFile*` – put them back).
- Sparkle button on the bar → right-side panel (the `I` key was removed in round 3) (`ISAAssistantPanel.swift`); chips, streamed
  markdown, sources, "Watching: <title> · <time>" (click to correct; saved per file in `isaAssistantTitles`).
- Providers (`ISAAssistantProviders.swift`): Claude (Messages API, `web_search_20260318`, `fallbacks:"default"`,
  pause_turn resume, refusal), OpenAI (Responses API, `web_search`), Gemini (`streamGenerateContent`, `google_search`).
  Optional TMDB (title/plot/cast, runtime-checked, cached in Caches/<bundle>/assistant/tmdb) and Google Cloud
  Vision WEB_DETECTION (reverse image lookup for "who is this").
- Keys only in the Keychain (service `<bundle id>.assistant`), typed in the panel's gear page. Never in defaults.
- Context (`ISAAssistantContext.swift`): file-name parse (release codes kept as written), subtitles from 2 min
  before to 10 s after (`ISASubtitleExtractor.m`, no need to turn subtitles on), exact frame through a second
  offscreen mpv (`ISAPreviewRenderer(exact: true)`, 1280 px, bars cropped, DV-correct).
- Testing without real keys: `python3 isa-build/tools/assistant_stub.py` (port 8765) and
  launch arguments `-isaAssistantBaseURL.<anthropic|openai|gemini|tmdb|vision> http://127.0.0.1:8765`
  (a test key is used only while an override is set; `isaAssistantTestKey bad` gives the bad-key path). Drive
  with `ISA_DERIVED=build-test.noindex uitest.sh <file>` and `script-message isa-assistant open|ask <q>|askframe <q>|chip <n>|dump <file>|frame <file>|context <file>|models [file]|selftest <file>`.
  Never run `uitest.sh`/`perftest.sh`/`subtest.sh` while the user watches: they `pkill` every
  `Release/ISA Player.app` (the auto-mode guard refuses them too).
- Round 2 (14 Dec): the assistant is called **Isa** (`ISAAssistant.displayName`). The sparkle button opens
  a glowing orb (`ISAAssistantOrb.swift`, Core Animation only: idle/listening/thinking/answering/error) and a
  compact bar (frame toggle, field, mic, send); the orb moves to the header once there is a chat. Chips are one
  quiet row, only while the chat is new and the field empty. Answers end with "Sources ▸" (collapsed, site
  names only), "Search deeper" and the friendly model name (`prettyModel`). Settings are custom dark controls
  (`ISAAssistantSettingsView.swift`): on/off, provider, key, model menu (fast/best hints, Refresh, Other…),
  Speak answers, TMDB and Vision keys.
- Speed: quick answers by default (`request.fast`): Claude `output_config.effort` low + 2 searches, OpenAI
  `reasoning.effort` low, Gemini `thinkingLevel` low (Gemini 4 / 3.8 Flash have no "minimal"); "Search deeper" =
  high + 6 searches. Frame, dialogue and TMDB run in parallel; the frame is drawn ahead when paused. Measured
  with his Gemini key: first words 14–22 s → 8.4 s. Timings (no content) go to `/tmp/isa-assistant-timings.log`.
  Turning search off made Gemini invent cast; keep it on.
- Prompt rule: name only clearly visible faces, `**Actor** as Character`, one line each, no confidence labels.
- Voice (`ISAAssistantVoice.swift`): mic or orb click (sends after a short pause; `i` is not in
  `default-input.conf`). On-device SpeechTranscriber (macOS 26; en, also te-IN/hi-IN/ta-IN available).
  The film is turned down to 25 % while listening and restored exactly. Spoken questions get spoken answers
  (AVSpeechSynthesizer, best English voice). Needs `NSMicrophoneUsageDescription` and the
  `com.apple.security.device.audio-input` entitlement (hardened runtime).
- **Exact frame grab lesson:** after a seek with hr-seek the libmpv output signals several frame updates
  (the old picture, then decoded frames on the way to the target). Rendering on the first signal gave the
  previous picture. `render()` now waits until updates stop for 120 ms (exact only; thumbnails still take the
  first). Prove it with md5 of grabs at far-apart times, not with the reported time.
- Black borders inside the picture (network files without a crop) are trimmed by `contentRect`.
- Test hooks added: `orb <state> [level]`, `listen [hold]`, `listenstop [send]`, `sources <i>`, `deeper <i>`,
  `transcribe <audio> <out>`, `voices <file>`, `speak <text>`; `isa-ui winsize <w> <h>`. To test while the
  user has the Beta open, build to another folder: `ISA_BETA_DERIVED=build-beta-dev.noindex build.sh --beta`,
  and pass the test URLs as launch arguments (`open -n ... --args -isaAssistantBaseURL.gemini http://...`) so
  nothing is written to his defaults. A rebuilt ad-hoc-signed Beta makes macOS ask once for his Keychain
  password before reading a saved key (Always Allow).
- Round 3 (14 Dec), what was wrong and the lessons:
  - **Typing leaked into the player.** upstream copies key bindings (Space, F, M, arrows…) onto menu items as
    plain-key equivalents (`MenuController.updateKeyEquivalentsFrom`). AppKit offers a key to
    `window.performKeyEquivalent` and the main menu *before* the text field, and `MainWindow.performKeyEquivalent`
    returned false for a focused panel field, so the menu won. Fix: `MainWindow.isaPanelHasTextFocus` → keyDown
    returns early, performKeyEquivalent sends any non-⌘ key straight to the first responder. `windowDidBecomeKey`
    no longer steals focus from the field (`panel.hadTextFocus`). Hold-I/I removed. Proof: `typetest
    input|key|video <out> <text>` types real NSEvents in AppKit's order and asserts text exact, no pause/seek/
    mute/track/fullscreen change; the old build gave "Whoiinthira?…" and 30+ "menu took" lines.
  - **Mic heard nothing.** AVAudioEngine's input on macOS builds an input+output aggregate; the film's audio
    output changes its configuration ~0.1 s after start, the engine stops, no buffers ("_StartIO error 35").
    Now `ISAMicCapture` = AudioQueue input only (16 kHz Int16 mono, 0.1 s buffers), buffers kept until the
    recogniser is ready. Watchdog: no buffers 2.5 s → noAudio; words + 1.5 s quiet → send; 7 s nothing →
    "Didn't catch that". Typed `ISAVoiceError` with System Settings links shown in a banner with a button.
    `/tmp/isa-voice.log` has events and numbers only. SpeechAnalyzer order: results reader → `prepareToAnalyze`
    → `start(inputSequence:)` (Apple's order). Hooks: `mictest <s> <out>` (real mic), `voicefile <audio>`
    (a recording through the mic's exact format and the panel's flow), `voiceerror mic|speech|noaudio|nothing`.
    The user confirmed live recognition. Fed from a file in real time the recogniser sometimes holds results
    until input ends; with the real mic it streams.
  - **Orb** = Metal shader compiled at runtime (`ISAAssistantOrb.swift`): glass sphere, 8-step march through 3
    light ribbons, fresnel rim, halo outside the view (`haloFraction`), SDR only (bgra8, no EDR). Runs on a
    display link only while visible; ~0.35–0.6 ms GPU. Themes ISA (default) / Ocean / Aurora / Sunset /
    Match the scene (`ISASceneColours`: a 64 px key frame every 2 s from its own `ISAPreviewRenderer`, 3 vivid
    hues, falls back to ISA on grey/black). Glow subtle/normal/strong (default subtle). Render tiles offline
    with a small Metal harness to tune it; judge by eye.
  - **Opening**: everything is in its final state first; the round reveal from the sparkle button, orb fade and
    bar rise are only decoration, ~0.3 s, and `settle()` removes them after 0.5 s whatever happens. No burst
    (it looked like a flash). Test: `openprobe <out>` samples opacity/mask/scale every 50 ms;
    `-isaAssistantSlowMotion 10` (launch argument) for frame-by-frame stills. A test window left in slow motion
    on his screen looked to him like an empty panel: close test copies promptly.
  - Header: new chat and clear chat (trash) (round 5: the old chat goes to the history, no chip). Three chips: one row
    spanning exactly the input bar when they fit, else stacked full width. Appearance (live, saved):
    Background 5 steps (tint over the blur, default 2), Panel size, Text size, Orb colour, Glow; settings are in
    sections Model / Voice / Appearance / Extra keys. Launch-argument values are strings: read ints with
    `integer(forKey:)`, not `as? Int`.
  - Never run `perftest.sh` while his main build copy is open: its `pkill` pattern matches it. Measure the test
    copy over its own IPC socket instead.

- Round 4 (14 Dec), Isa as an agent, and the lessons:
  - **"What did they just say?" gave lines from another scene.** Root cause: on a network drive (ISA Mount,
    `volumeIsLocal` false) `ISAAssistantDialogue.gather` skipped built-in subtitle tracks, so no dialogue was
    sent and the model answered from web search / memory of the show. The part just played is in ISA Mount's
    cache: reading 30 s of the Suits S04E04 track at 32:48 took 0.28 s. Now network files read newest 30 s
    first, then older pieces, each with a 2.5 s limit (5 s total). The extractor also subtracts the container's
    `start_time` (mpv shows times from 0; a cut that starts at 29:59 proved it). Dialogue questions
    (`isDialogueQuestion`) send no web search tool, get the last ~40 s with a "playhead" marker line, and the
    prompt forbids lines from memory and invented speaker names. No text subtitles → `ISAAudioTranscript`
    transcribes the last 30 s with SpeechTranscriber in the audio's language (installed locales only).
    `/tmp/isa-assistant-debug.log` records what dialogue and tool results were sent (no keys).
  - **Tools** (`ISAAssistantTools.swift`): look_at_frame, get_dialogue, search_dialogue, get_playback_state,
    identify_people_in_frame (Vision key only), play_pause, seek, set_volume, set_speed, set_subtitles,
    set_audio_track, set_black_bars, set_fullscreen, go_to. Only this window and video; results are data.
    The loop lives in each client's `stream` (max 6 rounds, then tool_choice none / mode NONE):
    Anthropic tool_use → tool_result blocks (image blocks inside); OpenAI Responses function_call →
    function_call_output (array with input_image), `store:false` so output items go back as input (reasoning
    with `reasoning.encrypted_content`, ids of messages/calls dropped, web_search_call items left out);
    Gemini functionCall → functionResponse with `parts:[inlineData]`, model parts sent back unchanged
    (thought signatures), Google Search beside functions via `toolConfig.includeServerSideToolInvocations`;
    if a model refuses the mix, `cannotCombine` and a `search_web` function that runs a separate grounded call.
    Chips 0/1 still attach the frame up front (one round); free questions let the model call look_at_frame.
    The chat never shows tool names, calls or results (he saw stub "Tool results:" text and rejected it):
    only a passing status while working, then Isa's own short reply. agenttest checks the rendered chat.
  - **Panel came back open**: closing the window doesn't quit the app; upstream reuses the window and its
    `ISAControlBar` for the next file. `windowWillClose` and `showWindow` (window not yet visible) close it.
  - While Isa is open the control bar is `.alwaysShown` in `fadeableViews` and the pointer doesn't hide; the
    centre buttons keep fading (they sit on the picture). Closing Isa restores the timer (or fades the bar).
  - Panel title: "Suits · S4 E4" (a series' first-air year isn't the episode's); the title field ends editing
    on Return / Esc / click away.
  - Tests: `selftest` (tool bodies and parsers for all three providers from doc-shaped samples),
    `isa-build/tools/agenttest.py <app> <video> <start> <lines…>` (stub providers script tool calls; checks
    the player really paused/seeked/switched subtitles, images went back, dialogue lines were sent with no web
    search). Hooks: `uistate <out>`, `closewindow`. A 5-minute cut is made with a small libavformat remux.

- Round 5 (14 Dec), fresh chats, history, dictation pauses, a natural voice, and the lessons:
  - **Fresh chat on every opening** (also the same file again in a reused window): `PlayerCore.fileLoaded`
    always calls `isaAssistant.fileOpened()` (persist, then empty). The per-run `histories` cache and the
    "↩ Previous chat" chip are gone; old chats live in the history.
  - **History** (`ISAAssistantHistory.swift`): one JSON per chat in `Application Support/<bundle id>/Isa History`
    (240 px JPEG thumbnails, sources, model), saved after each answer / stop / new chat / file change, only with
    a question and "Save chat history" on; ≤ 500 chats / 60 MB, oldest pruned. Page inside the panel (clock
    button, push transition): search (all words, title + every message), Today / Yesterday / weekday / date
    groups, rows = title · first question · time, trash on hover, "Clear all history" with a sheet. A chat opens
    read-only (no Search deeper); "Continue this chat" and clickable frame times only when its video is open.
    Not merged into "Clear Saved Subtitles" (different data). Tests use `-isaAssistantHistoryDir <dir>` so test
    chats never reach his real history (agenttest once wrote 3 there; moved out).
  - **Dictation cut him off**: the old rule sent 1.5 s after the recogniser's text last changed, and its
    updates come in bursts. `ISAPauseDetector` (`ISAAssistantSpeech.swift`) sends after 2/3/5 s (setting,
    default 3) of quiet judged from the mic level (adaptive noise floor) plus no new words; recogniser text
    arrives 1–2.5 s late, so words heard while the level showed voice are dated to that voice, not to now
    (otherwise a 3.5 s pause looked like 1 s and didn't send). Steady noise: text unchanged for pause + 3 s
    sends. 5 min hard cap. The send button lights up in the last second (`onSendSoon`).
    Proved with recordings through `voicefile`: 1 s + 2 s pauses → one question; 3.5 s pause → sent after
    part one; 41 s dictation → one question.
  - **Voice** (`ISAAssistantSpeaker`, new): sentence-by-sentence (first sentence alone), engines Gemini TTS
    (default when a Gemini key exists: `gemini-3.8-flash-tts` "Most natural", or `gemini-3.8-flash-lite-tts`
    "Quickest start"), ElevenLabs (`eleven_v4_turbo`, pcm_24000, optional key under Extra keys), Mac
    (best Premium/Enhanced/Siri voice, ~0.9× rate, button to Spoken Content if only compact voices). OpenAI TTS
    skipped: tts-1/gpt-4o-mini-tts retire 6 Jan 2027. Output-only AVAudioEngine (player → time-pitch → mixer,
    same default output as the film), meter tap → orb level; film ducked to 33 % while speaking, restored on
    stop / new question / mic / close. Cloud error → Mac voice for the rest of the answer. `ISASpokenText`
    strips Markdown, links, URLs, [n], "Sources:" and says "S4E4" as "season 4, episode 4".
    Measured with his key (Dec 2026), in the app (one sentence first): flash-tts first sound 0.72 s,
    flash-lite-tts 0.43 s. A whole 12 s answer in one request took 11.8 s to start on flash-tts (it returns
    long clips whole), which is why the first sentence goes alone. Price: flash $9 / 1M audio tokens
    (25 tok/s) = $0.0135 per minute ($0.027 from 1 Jan 2027); lite $0.009 ($0.018).
  - Real Gemini 3.8 Flash checks (through a local relay that adds his test key, test copy only): "can't you see
    the frame?" → named Amy (Melanie Papalia) with Mike from behind, 5.4 s; "what did they just say?" → the
    exact four subtitle lines, 2.3 s; "go back 30 seconds" → 179.1 → 153.2 s, "Back 30 seconds.", 4.2 s.
    The model wrote "[1]" marks; the chat now hides numbered citation marks. Stub replies start with
    "[Test server, not a real answer] You asked: …" so he never mistakes them for Isa (he saw "Prabhas" every time).
  - Sources row only when the answer has real web links (not suggestions alone); prompt: search the web only
    when needed. Gemini default model `gemini-3.8-flash`.
  - Tests: `isa-build/tools/round5test.py <app> <video> <dv video> <voice dir> <shots dir>` (fresh chat,
    history page, dictation recordings, stub Gemini voice, ducking, stop, DV frames while speaking); hooks
    `history [search]`, `historyopen <i>`, `historyback`, `historydump <out>`, `historydelete <i>`,
    `historyclear`, `continue`, `previewvoice <engine> <voice>`, `speakstats <out>`, `speakstop`. The stub
    answers `*-tts:streamGenerateContent` and `/v1/text-to-speech/` with a tone.

## Ideas / open items

- Optional HDR → SDR tone-mapping presets for the built-in display vs the 6K monitor.
- Remember "Keep Whole Picture" per display.
- Black bars for streams (detect from mpv's own frames via `screenshot-raw` instead of FFmpeg).
- Track upstream releases: rebase onto a new tag, re-pin `libs.sha256`, rebuild the engine.
- Whisper engines (large-v3, turbo + Apple Translation) for Generate English Subtitles.
- Test media: `/Users/Shared/ISA Player test/` (bkd-322 and MEYD-532 5-minute clips, `RajaSaab-DV-head.mkv`,
  `Suits-S04E06-head.mkv` = first 900 MB of the ISA Mount files, cut with `head -c`; /Users/Shared
  avoids the TCC Documents/Downloads prompt). Cut clips with `avconvert --preset PresetPassthrough
  --start 0 --duration 300`.

### Subtitle Style panel (`ISASubtitleStyle.swift`)

Subtitle button / Subtitles menu → "Subtitle Style…" (IPC: `script-message isa-substyle show|preset <name>`).
Writes the upstream own subtitle prefs (`subTextFont`, `subTextSize`, `subBorderSize`, `subBorderStyle`,
`subShadowColorString` → `sub-back-color`, …) plus `isaSub*` keys; the upstream KVO observers push each change
to mpv live and it is saved for every video. Background box = `sub-border-style=background-box` with
`sub-back-color` (alpha = opacity); the outline size is then the box padding. While paused the engine
redraws the frame itself on each change (since the upload fix, 13 Dec 2026). Presets approximate Netflix / Prime /
Apple TV+ / YouTube / Disney+ with fonts every Mac has (Netflix Sans, Amazon Ember, SF Pro, Roboto are
not installed). A box is hard to see on dark scenes – judge styles on a bright one (bkd clip at 0:44).
Captures: `isa-build/tools/stylecap.py <window-id> <sec> <out> "Netflix" "Prime" …`.

**Live redraw findings (Nov 2026) – history; all of it was the late texture upload, fixed 13 Dec 2026
(see Subtitles → The flicker bug). Style drag 30→60→30 now shows all 61 steps, none blank or mixed.** Recorded with `isa-build/tools/dragrec.py <window-id> <out>`
(drives "isa-substyle set size N" 30→60→30 every 30 ms while `winrec.swift` records the window at 60 fps
with ScreenCaptureKit – the window must be visible, a covered window is not redrawn). Paused frame:
- `seek 0` redraw (shipped): clean frames, ~7–20 updates/s, occasionally one frame without subtitle.
- mpv's own redraw on option change (no seek): every step shown but alternate frames blank / letters mixed.
- `blend-subtitles=no` (overlay) while paused: every step shown, no blanks, but garbled at some sizes.
- Always uploading / fresh OSD textures in gpu-next `upload_overlay_tex` did NOT help (tried, reverted).
- Writing only the settings that changed (typed compare in `ISASubtitleStyle.save`) – a burst of ~12
  option writes per slider step made it worse.
- (was OPEN, fixed by the upload patch) at sizes ≳52 the two-line MEYD-532 line at 0:29 ("- Everyone, please give me some time. / - Yes.")
  is garbled even on clean redraws and identical every time ("tim" cut, stray "- Y") – a layout/packing
  problem – it was the stale texture after the atlas grew.

### Smooth black bar zoom (13 Dec 2026)

- `PlayerCore.isaSetPictureGeometry(crop:panscan:animated:)` in `ISABlackBars.swift` is now the only
  place that sets `video-crop`/`panscan` for black bars. Animated (user pressed the button / B /
  menu; never on file load): sets the new crop at once with a `video-zoom` that cancels the size
  change, then eases `video-zoom` back over 0.5 s on a 60 Hz main-thread timer. No decoder or
  renderer change, hardware decoding stays on.
- Windowed, upstream reshapes the window to the new picture shape (blocking the main thread), so the
  picture is held still (panscan parked at 0 or 1, whichever matches the size on screen) until the
  window has the new shape; the visible effect there is the window reshaping around a still picture.
  The real zoom is seen in full screen.
- `isaFinishPictureZoom()` is called before watch-later is written, so a cut-short animation's
  `video-zoom` is never saved. Off switch: defaults key `isaSmoothZoom` = NO.
- Checked with `isa-build/tools/zoomtrace.py` (picture size on screen every ~15 ms) on the DV P5
  clip, windowed, both directions: steady picture, 0 dropped frames. NOT yet seen in full screen
  (user was watching); full screen and "Keep whole picture" need his eyes.


### Seek bar animation (13 Dec 2026)

- `ISABarSlider` eases everything it draws (`grow`, `press`, `shown`, `ripple`) on a 60 Hz timer that
  runs only while something moves: track thickens and knob grows in on hover, knob swells with a
  glow and bright centre while held, the played part (orange to warm pink gradient,
  `ISAControlBar.accentHot`) glides to a new position, and a ring spreads from the knob on release.
  The drag loop uses periodic events so it keeps animating while the mouse is held still.
- The slider's frame is larger than the bar by `bleed` so the glow and ring are not clipped; the
  mouse only counts inside `band` (hitTest + tracking area). Off switch: `isaBarAnimations` = NO.
- Test hooks: `isa-ui hover|press|release <fraction>`. Seen in window captures only; real mouse
  feel needs the user.

### Bar polish round 2 (13 Dec 2026)

- Black bar zoom: in full screen, turning bars on used to freeze 0.8 s (it waited for a window
  reshape that never comes in full screen) and then jump; now it only waits when windowed. During
  the zoom the video layer is redrawn on each timer step (`videoLayer.update(force: true)`).
  Measured with `isa-build/tools/zoomprobe.py` (reads the picture's edges from every drawn frame
  via `isa-ui probe <file>`): 0 black or wrong-size frames, ~30 drawn frames/s in a background test
  window (it follows the film's 24 fps there; may be higher on screen, not verified).
  `isaTestFixedWindow` = YES keeps the window shape fixed (stands in for full screen in tests).
- Seek bar: a click glides the knob from the old spot to the new one (0.28-0.55 s, ease in/out,
  60 fps); dragging still follows the pointer directly. The control bar holds the clicked spot
  (`pendingSeek`) until the player gets there, so the knob never snaps back first.
- Playlist button removed from the bar. Audio, subtitles and speed open `ISAMenuPanel`
  (ISAMenuPanel.swift): dark translucent panel in the bar's style, scales with the bar, springs
  out of the button, closes on pick / outside click / Esc / window resize; controls stay up while
  open (`hideUI` guard). Subtitles panel also lists unloaded subtitle files in the folder and the
  actions (SubtitleCat, generate English, search online, load file, style).
- Buttons ease hover / press / "on" with a round backdrop; icons cross-fade; speed button shows
  "1.5×" when not normal. Test hooks: `isa-ui panel audio|subs|speed|close`.

### Round 3 (13 Dec 2026): seek bar on Core Animation, Settings panel, streaming boost

- User video showed the knob freezing halfway on ISA Mount: the timer-drawn glide ran on the main
  thread, which a synchronous `seek` (waiting on the network) held up. Now `ISABarSlider` is all
  CALayers with CABasicAnimation glides (compositor-driven, survive a busy main thread), the bar's
  seek is async, and the knob sets off on mouse down (nothing lights up at the old spot). Small
  landing corrections finish after the glide instead of re-aiming it. `isa-ui knobtrace <file> <s>`
  logs the knob's on-screen position at 120 Hz.
- Clicks land on the previewed frame when its picture exists (`ISAPreviews.landingTime`): those
  bytes are already in ISA Mount's cache; measured first frame 0.09 s after the click.
- Settings button opens an `ISAMenuPanel` (black bar toggles, subtitle size/timing and audio timing
  steppers, keep on top, PiP, screenshot, "All settings…" = old sidebar). Panels support
  `staysOpen` items, steppers and `rebuild` (refresh in place).
- `ISAStreamBoost.swift`, non-local volumes only (normal values restored for local files): demuxer
  2 GiB ahead / 512 MiB back, `cache-pause-wait=2`, `cache-pause-initial=yes` (hold the first frame
  until ~2 s are buffered instead of play-freeze-play after every seek), and a prefetcher reading
  4 MB chunks 6 in parallel up to 384 MB ahead of `stream-pos` right after a jump or while the
  buffer is under 60 s. Off switch `isaStreamBoost` = NO.
- Measured on the 81 GB 4K60 Dhurandhar from ISA Mount (`isa-build/tools/streamtest.py`): before,
  150 MB cap (≈25 s ahead), seeks 0.3-6 s and a 0.4-0.9 s stall right after nearly every seek.
  After: 60 s+ ahead and growing, 0 stalls in play, seek = first frame 0.6-1.1 s then one ~1 s
  hold, then smooth.
- Hover previews have their own renderer (`hoverRenderer`), so pointing never waits behind a
  background picture; 0.5-1.2 s per new spot on ISA Mount (one block from Google). Background gap
  0.3 s once playback has 90 s buffered.

### Centre buttons (14 Dec 2026)

- `ISACenterControls` + `ISACenterButton` at the end of `ISAControlBar.swift`: back 15 s, play / pause,
  forward 15 s in the middle of the picture (user asked for 10, then changed it to 15; the bar's own
  skip buttons follow the same setting). Owned by the bar (`ISAControlBar.center`), a full-window view added
  just below the bar, registered in `fadeableViews` so it fades with the bar; its `hitTest` returns only
  the discs, so clicks elsewhere still reach the picture (single click / double click full screen).
  The discs count in `mouseActionDisabledViews` and in the hide-timer check only while shown.
- Look: dark see-through disc (black 22 % by default, light top gradient, fine white edge), white SF Symbol
  (`gobackward.15` / `goforward.15`) with a soft shadow; hover grows it, press shrinks it, a click turns
  the arrow 28° its own way and sends out a ring. No blur on purpose (a blur would re-filter every 4K
  frame). Sizes follow the bar's scale (play 78 pt, skip 60 pt at scale 1); hidden below 340×220 pt and
  when nothing is loaded.
- Settings (user asked for them the same day, plus "a bit more transparent"): Settings panel →
  "Centre buttons": Show centre buttons (`isaCenterControls`), Skip 5/10/15/30 s (`isaSkipSeconds`, also
  the bar's skip buttons and their icons `gobackward.N`), Size Small/Medium/Large (`isaCenterSize`
  0.75/1/1.25), Background 0-60 % in 5 % steps (`isaCenterBackdrop`, default 22 %, 0 = icons only).
  All read live; `ISAControlBar.skipSettingsChanged()` refreshes every open window. The view is always
  created; switched off it just hides its row. Checked: skip 30 jumps +30 s, icons-only, off.
- Test hook: `isa-ui center back|play|forward`. Checked on the DV clip: +15 / -15 s land right, play
  toggles, 0 dropped frames. Real mouse hover/click feel needs the user.

- Round 6 (14 Dec), header buttons, the jumping chat, follow-up memory:
  - **Header**: New chat is always enabled and leaves History/Settings for an empty chat; the trash is
    hidden (not greyed) when there is no chat or another page is open. Hidden buttons are skipped in
    layout. The small header orb shows on chat, History and Settings (big orb only on an empty chat).
  - **Scrolling**: the cause was `render()` re-setting the whole attributed string on every streamed
    token and only re-scrolling when "at bottom" was measured *before* the reflow, plus layout passes
    (input field, chips, banner) and the text view's own lazy growth changing the height without a
    re-scroll. Now `followLatest` (set on a new question, cleared when he scrolls up, set again at the
    bottom; `boundsDidChange` on the clip view, ignored while `programmaticScroll`) decides: follow →
    scroll to end in render, in layout and on the text view's `frameDidChange`; not following → the exact
    offset is restored (clamped).
  - **Follow-ups**: history already carried earlier text turns on all three providers, but no picture.
    Now the user message keeps the JPEG it was sent with (`frameJPEG`/`frameJPEGTime`, memory only); the
    newest one goes back in the history with "[Picture: the frame at …]", older ones dropped. A question
    at the same moment (|Δt| < 0.75 s) grabs no new frame and shows no new thumbnail; the context says
    the earlier picture is still on screen. A new frame clears pictures from the history (one image per
    request). Same-role turns are merged (`ISAAssistant.alternate`). Prompt: short follow-ups refer to
    earlier turns; read through typos.
  - Tests: `isa-build/tools/round6test.py <app> <video>` (19 checks: header on every page, 16-message
    chat with real wheel events during a slow stub answer, follow-up request shape). Hooks: `header <out>`,
    `click new|history|trash|gear`, `wheel <px>`, `scrollstate <out>`. The stub streams slowly when the
    question contains "slowly", and its [Question] regex now handles the escaped newline.
  - Real gemini-3.8-flash: paused frame question then "what doe si tmena": second request was
    [user+picture, model, user] with no new picture, no second thumbnail, answer used the context.

- Round 7 (14 Dec), titles, instant black bars, the merge:
  - **Stale title**: he watched S04E09 then opened S04E10 from Finder and the top still said E09. Cause:
    the upstream default `alwaysOpenInNewWindow = true` → a second player window for E10 while the E09 window
    (full screen, title E09) stayed. ISA default is now `false` (Preference.swift): a file opened from
    Finder replaces the one playing. The control bar title also refreshes in `updateTitle`.
    Test: `isa-build/tools/titletest.py <app> <A> <B>` (loadfile, playlist-next, Open With path via
    `script-message isa-assistant openwith <path>`, full screen, Isa open; one window). Real files:
    `~/ISA Mount/Suits (2011) S04E09 …` / `S04E10 …`.
  - History entries were saved with the *next* file's name (persist runs after the URL changed): the
    chat now keeps its own `fileURL`.
  - Black bars: see Black bar removal → "Found before the click".
  - Pre-existing, not from these changes: 3–17 dropped frames *while entering full screen* on the 4K DV
    clip (same with background detection off); 0 in steady playback.

## Fill screen (rebuilt 14 Dec 2026, branch fill-screen, Beta app)

His words: "the idea is not to remove the black bars. The idea is expand the video and fill the
screen, whichever screen it is, monitor or laptop ... slowly zoom in from the center to the point
where it reaches the end of the screen on all sides." The old black bar removal (video-crop + panscan,
crop checks, nudges, watchdogs, "Keep whole picture") is gone. `ISAFillScreen.swift`:
- Never crops. Filled = mpv `video-zoom` = log2(k) and `video-pan-x/y` centring the real picture, where
  k = max(viewW/(picW·fit), viewH/(picH·fit)), fit = mpv's fit of the whole frame, pic = detected picture
  (bars left out; whole frame until detection finishes, then one more glide if it differs).
- The motion is the video layer's transform (screen refresh rate), from wherever the picture is,
  ~0.5 s sine ease, zoom even in log space. mpv changes only at rest, through the same-frame hand-over
  (ViewLayer.isaQueueHandover); a hand-over not drawn in 0.6 s is shown anyway (`isaForceHandover`).
- A press while moving reverses from the current position. View changes (full screen, window resize,
  other display, backing scale) recompute k at once. New file: normal, then filled again if on.
- Subtitles (blended into the frame): while filled `sub-scale` = user/k and `sub-margin-y` raised to the
  lowest row on screen, so they look as they do normally. `isaUserSubScale` is the user's size.
- Not saved for resume: video-zoom/pan, sub-margin-y, sub-scale (watch-later-options).
- Settings: "Fill screen" (B) and "Fill screen automatically" (old key isaAutoRemoveBlackBars kept).
- Beta: `zsh isa-build/build.sh --beta --install` → /Applications/ISA Player Beta.app (com.isaplayer.beta).
