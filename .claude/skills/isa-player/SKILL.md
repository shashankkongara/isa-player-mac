---
name: isa-player
description: Build, debug, change or explain ISA Player, the user's custom macOS video player (Swift/AppKit app on a custom libmpv from mpv master + libplacebo 7.387). Repo github.com/shashankkongara/isa-player-mac, Mac working copy ~/Documents/Projects/isa-player-mac, app /Applications/ISA Player.app. Use when the user mentions ISA Player, isa-player-mac, Fill screen / zoom / black bars / letterbox, Dolby Vision or HDR colours (violet/green picture), 4K or 60 fps stutter or dropped frames, subtitle size, audio/subtitle track buttons, online subtitle search, the player icon, or rebuilding/reinstalling the player or its engine.
---

# ISA Player – how it works and what was learned building it

Read this fully before changing anything. It describes the app as it is now, with the lessons that
still apply. The README (`README.md`) has the same architecture with rendered diagrams and the drawings
in `docs/images/`. `isa-build/ACCEPTANCE.md` is the test pass to run before every install.

## Current state (20 Dec 2026)

| | |
|---|---|
| Repo | `https://github.com/shashankkongara/isa-player-mac`, branch `main` (public), upstream history + ISA commits. |
| Mac working copy | `~/Documents/Projects/isa-player-mac`, a git checkout tracking `origin/main`. |
| Installed app | `/Applications/ISA Player.app`, bundle id and prefs domain `com.isaplayer.app`, module `ISAPlayer`. The new playback bar (four layouts) is part of it since 20 Dec, the character themes since 22 Dec; the Betas they were tried in are gone. |
| Base | Upstream (github.com/iina/iina, GPLv3) tag `v1.5.1` + commit `171334e`. Licence and copyright headers of upstream code stay. |
| Engine | libmpv from mpv master `isa-build/MPV_COMMIT` + `mpv-subtitle-crop-fix.patch` + `mpv-subtitle-upload-fix.patch`; libplacebo `v7.387.0` + `libplacebo-rect-texture-fix.patch`. Everything else (FFmpeg 9.0.1, libass 0.17.5, …) is built from source too, by `isa-build/build-libs.sh`, at the versions upstream shipped in Nov 2026. |
| Machine | MacBook Pro M5 Pro (built-in 3024×1964 XDR, 120 Hz) + LG ULTRAGEAR+ 6016×3384 monitor. macOS 27.3, Xcode 27.3. |
| Media | ISA Mount streams his Google Drive into `~/ISA Mount` (a network volume). Test films there: Hridayapoorvam (4K HEVC, built-in bars), Doctor (4K HEVC), Sense and Sensibility 2026 2160p DV (Dolby Vision P5), Suits S04E06/E09/E10. Short clips in `/Users/Shared/ISA Player test/`. |

## Rules (learned the hard way – follow them)

1. **Push from a cloud session's clone, never from the Mac.** Claude's GitHub access lives in the cloud
   session; cloud sessions can't use the Mac's git logins, so `git push` on the Mac fails. Workflow:
   edit/build/test on the Mac → commit there → `git format-patch` → hand the patch to the cloud clone
   (e.g. through his Google Drive, with a SHA-256 to check) → `git am` + push from the cloud → on the Mac
   `git fetch origin && git merge --ff-only origin/main` (or reset to it when the commits are identical).
2. **Keep the repo text only.** No dylibs, no PNG/JPEG, no test media. Use SVG for images. The engine is
   rebuilt from source by `isa-build/setup.sh`.
3. **Check he isn't watching before restarting a player or taking over a screen**:
   `pmset -g assertions | grep -i "playback\|ISA\|VLC"` and `pgrep -lf "ISA Player"`. Full-screen tests
   take over a whole display; wait until he is away or says go. `build.sh --install` replaces the bundle
   without quitting an open player (the new version starts at next launch).
4. **Test with a test copy, never his settings.** `ISA_DERIVED=build-test.noindex zsh isa-build/build.sh`
   builds `com.isaplayer.app.test` (own prefs, caches, history, Keychain items); `build.sh --install`
   refuses a test copy. The Python tools check this (`testcopy.py`). Pass test settings as launch
   arguments (`-isaZoomLog /tmp/isaz.log`), and quit test copies promptly (a test window left on his
   screen confused him once).
5. **Never ship a known risk on a core requirement**: 4K, HDR, Dolby Vision incl. profile 5, HEVC, all
   codecs, lag-free playback. Play a real 4K DV file and count dropped frames (must be 0) for any
   playback, render or zoom change. The first version shipped DV untested and showed a violet picture.
6. **Test where he watches**: real full screen on the laptop *and* the LG monitor, and a window; the ISA
   Mount films above; DV with 0 dropped frames. Measure (recordings of the screen, mpv properties),
   look at the frames, and run `isa-build/ACCEPTANCE.md` before every install.
7. **Experimental features go in a separate Beta app** first (own name, bundle id, build folder, out of
   Spotlight), never touching the main app. Merge into main only on his word, then remove every Beta
   trace (app, its prefs/caches, build folder, build option, LaunchServices entries). To re-create the
   option: in `build.sh` set `NAME="ISA Player Beta"`, `BUNDLE_ID=com.isaplayer.beta`,
   `DERIVED=build-beta.noindex`, and copy his settings over with `defaults export|import`.
   Before removing a Beta, compare its settings with the defaults and look in its Application Support
   folder: films watched there have their resume positions there. Carry those over, move the rest to the Trash.
8. **Build output lives in `*.noindex/`** (Spotlight skips it), and `isa-build/tools/unregister.sh` runs
   after every build so only /Applications' copy is in Finder's Open With.
   Never delete `~/Library/Application Support/com.isaplayer.app/watch_later` (his resume positions).
9. After he has tried a change and said it works, bring this skill, the README, ACCEPTANCE.md and GitHub up to date with the app. Not before.
10. No IINA name anywhere a user can see (`brandscan.sh`, `isa-ui uitext`).
11. He wants Claude to do everything (no Terminal steps for him). Explain in plain language; when he
    asks to "just explain", change nothing. Don't reverse-engineer other players' binaries.
## Architecture

```mermaid
flowchart TB
    subgraph APP["ISA Player.app (Swift/AppKit · module ISAPlayer)"]
        UI["MainWindowController · MenuController<br/>control bar, menus, key bindings"]
        PC["PlayerCore (one per window)<br/>PlaybackInfo = state"]
        ISA["ISAFillScreen.swift · ISABlackBars.swift<br/>ISABlackBarDetector.m"]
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
| Main thread | All UI, `PlayerCore` methods, ISA feature code (`isaBlackBarsFileLoaded`, Fill screen). mpv properties are set from here. |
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
    Note over P: isaTuneVideoSync() → video-sync by fps<br/>reset zoom to normal (files open unzoomed)
    M-->>C: MPV_EVENT_PLAYBACK_RESTART
    C->>P: playbackRestarted()
```

### The frame pipeline

`file → FFmpeg demux → VideoToolbox decode (P010 GPU surface, wrapped as an OpenGL rectangle
texture) → libplacebo: Dolby Vision reshape → libass subtitles blended into the frame →
scale + video-zoom/pan (Fill screen) → tone/gamut map to the display (EDR on HDR screens) → CAOpenGLLayer`. Everything ISA Player adds happens
at render time through mpv properties, so **hardware decoding is never turned off**. (upstream's own Crop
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

## The library and engine build (`isa-build/setup.sh`)

```mermaid
flowchart LR
    S["pinned sources<br/>(sha256 / commit checked)"] --> L["build-libs.sh<br/>28 projects → depbuild/prefix<br/>@rpath names"]
    L --> E["build-engine.sh<br/>libplacebo + rect patch<br/>libmpv + subtitle patches"]
    E --> D["deps/lib<br/>the 44 dylibs Xcode copies"]
    D --> X["download-extras.sh<br/>yt-dlp, plugins"]
```

Until 19 Dec 2026 everything but libplacebo and libmpv came prebuilt from upstream's server, which only
serves its newest set; when that moved on (FFmpeg 9.1, OpenSSL, new dylib numbers), a fresh checkout
could not be set up. Now nothing prebuilt is downloaded. Versions and options in `build-libs.sh` are the
ones of that old set (recipe: github.com/iina/deps-buildscripts, commit `a09c5ca`, with libarchive
3.8.11 and libjxl 0.13.0), so playback did not change.

- **Build tools**: pinned meson, ninja, cmake, pkgconf in `depbuild/tools` (a Python venv). No Homebrew;
  `PATH` is cut down to them and the system's so nothing else on the Mac leaks in.
- **Logs**: `depbuild/log/<library>.log`; a failed library prints the end of its log and stops setup.
- **Caches** in `~/Library/Caches/com.isaplayer.build/`: `sources/` (downloads) and `set-<hash>/` (the 44
  finished dylibs; the hash covers every script, patch and `MPV_COMMIT`). Delete either freely.
- `build-engine.sh` takes the list of dylibs from the Xcode project and refuses a library that loads
  anything outside macOS and the set.
- **Comparing an engine change with the old one**: render the same frames with both library folders through
  the render API (`DYLD_LIBRARY_PATH`) and compare the pixels. Same versions = 0 differing samples.
  Print `time-pos` as well: a file that can't be read further silently shows one early frame again.

Gotchas, each one hit for real:

| Problem | Fix (all automated in the scripts) |
|---|---|
| mpv exits at launch with no window, no crash report, exit code 0: `libavcodec: build version … incompatible with runtime version …` (found with `lldb` breakpoint on `exit` – `check_library_versions`) | libmpv must be built against the headers of exactly the FFmpeg it loads; both now come from `depbuild/prefix`. |
| FFmpeg silently drops the `yadif_videotoolbox` filter: Xcode 27 no longer includes the Metal compiler (`xcodebuild -downloadComponent MetalToolchain`) | `ffmpeg-metal-source.patch`: the shader is embedded as source and macOS compiles it when used. |
| libbs2b's configure script is too old and zimg has none (both would need autotools) | Compiled directly with clang in `build-libs.sh` (zimg with `-DNDEBUG`, or it carries its debug checks). |
| fontconfig reads its settings from the build folder when that exists on this Mac | The build removes `depbuild/prefix/etc`. |
| libvorbis passes a PowerPC linker flag; rubberband's header lacks `<cstddef>` | Edited out / added during the build. |
| `set -e` does nothing inside `if ! ( … )`, so a failed step went on | Recipes run as background jobs, checked with `wait`. |
| Xcode project names exact dylibs (`libplacebo.387`, `libjxl.0.13`, …) | `project.pbxproj` is the list; change it together with a major version. |
| Subtitles laid out against the whole frame instead of what is visible | `mpv-subtitle-crop-fix.patch` (see Subtitles). |
| Subtitles flickered on every line change (one frame of mixed letters) | `mpv-subtitle-upload-fix.patch` (see Subtitles → The flicker bug). |

### The libplacebo patch (rectangle textures)

VideoToolbox frames reach OpenGL as `GL_TEXTURE_RECTANGLE` (`sampler2DRect`). libplacebo's scalers
(bicubic, hermite, gaussian, oversample, polar, ortho, distort) emit
`vec2 size = vec2(textureSize(tex, 0));`, and GLSL has no `textureSize(sampler2DRect, int)` overload,
so the pass **failed to compile and silently fell back** (seen as `Failed compiling/linking GLSL
program … textureSize(sampler2DRect, int)` in the mpv log). Rectangle textures already use pixel
coordinates (libplacebo sets `pt = 1`), so the correct `size` there is `vec2(1.0)`. The patch adds
`sample_src_is_rect()` and emits `vec2(1.0)` for rectangle textures. Check after any libplacebo
update: `grep -c 'Failed compiling' /tmp/isa-mpv.log` must be 0.

## Frame timing and smoothness

| Test (6K display, full screen) | video-sync | drops entering FS | steady drops |
|---|---|---|---|
| 4K60 HEVC 10-bit, 80 Mbps | audio (upstream default) | 17–40 | 0–4 per 15 s |
| 4K60 HEVC 10-bit | display-resample | 0–2 | 0 |
| 4K24 DV P5 | audio | 0 | 0 |
| 4K24 DV P5 | display-resample | 2–11 | 0 |

8K at 60 fps (24 Dec, AV1): mpv decodes each frame when it is needed, and VideoToolbox takes nearly a whole
frame time for one, so ~16 drops a second (~2 with `audio`) with 0 decoder drops and a GPU that is not busy.
`MPVController.isaTuneDecodeAhead()` (an `on_preloaded` hook: mpv reads `vd-queue-enable` only when the decoder
starts) keeps 8 decoded frames ready for video larger than 4096x2304: 0 drops, seeks as fast as before. Off for
everything up to 4K. The drops also show in a hidden window (4K60 there: 0), so this can be measured without
taking a screen over.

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

### The subtitle canvas patch (`mpv-subtitle-crop-fix.patch`)

mpv's blend path computed the subtitle canvas margins from the source crop and they went negative, so
libass laid subtitles out against the uncropped frame (they vanished in the bars on films with built-in
bars). The patch (`video/out/gpu_next/video.c`, `mppl_video_render_frame`) clamps those margins at 0
for `blend-subtitles=yes`. Its effect today: **the subtitle canvas is the visible part of the frame on
screen**, so with `video-zoom` the font follows the visible height. Fill screen's subtitle maths relies
on this.

While **paused**, a Fill screen change reuses the cached frame and its old overlay, so
`isaRedrawBlendedSubtitles()` does `seek 0 relative+exact` (toggling `sub-visibility` does not redraw).
### The flicker bug and its patch

User report: subtitles flicker when one line changes to the next, on every video, embedded or external.
Measured on Suits S04E06 (1080p h264 remux, embedded SRT): 47 bad frames in 170 s; after the fix 0.

**Cause 1 (engine).** mpv's gpu-next `upload_overlay_tex()` gave `pl_tex_upload` a completion
*callback*. With a callback, libplacebo's OpenGL backend sends uploads ≥ 32 KiB through a temporary
PBO, and on Apple's OpenGL that partial texture update only becomes visible **one frame late**. mpv
re-uploaded the subtitle atlas for every video frame into one recycled texture, so a steady line looked
fine, but the first frame of each new line was drawn with the new positions and the *previous* line's
pixels (smeared, mixed letters; blank when the texture had just grown). It also caused blank / mixed frames when restyling while paused. ("Fresh texture per upload" failed:
it kept the callback.)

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

With the engine fixed, a paused frame redraws by itself on every subtitle option change (the Subtitle
Style panel needs no seek). Fill screen and track cycling still use `isaRedrawBlendedSubtitles()`.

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

### How to test subtitles

- `python3 isa-build/tools/subcheck.py <out> <jp-code video> <video with embedded subs>`: subtitle
  features in a test copy with evidence.
- Fill screen / zoom: `subzoomrec.swift` (below). Always check the **real screen or window**
  (ScreenCaptureKit / `screencapture -l`); mpv's own `screenshot-to-file` renders separately and has
  missed real bugs. Test one film with built-in bars, one without, one Dolby Vision, and an Indic track.

## Audio / subtitle buttons and online subtitles

- Audio and subtitle buttons on the control bar open `ISAMenuPanel` panels (see Control bar).
- Keys (default input config): `a script-message isa-cycle-audio` → `isaCycleAudio()` (next audio
  track, wraps, never off – mpv's `cycle audio` includes off); `v script-message isa-cycle-sub` →
  `isaCycleSubtitles()` (next track, then off; turns `sub-visibility` back on and redraws the paused
  frame); `s cycle sub`; `Ctrl+v cycle sub-visibility`. Both handlers are in `ISABlackBars.swift`, the
  script-message dispatch in `MPVController` (`MPV_EVENT_CLIENT_MESSAGE`).
- The subtitles panel also lists unloaded subtitle files in the folder and the actions: Search
  Subtitles Online…, Subtitle Style…, Get English Subtitles from Subtitlecat, Generate English Subtitles.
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
- Apple was chosen over WhisperKit for speed (bake-off on 3 clips); Whisper is deferred by him. If
  added, keep models under Application Support (reading ~/Documents triggers a privacy prompt).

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
- No Cloudflare/captcha (Dec 2026). The cloud session can't reach the site; test from the Mac.
- **The site's search is whole-word.** "BKD-322" returns 0 rows although "BKD-322un" exists.
  When the code finds no exact-code row, `search` also asks for `<code>un`, `-un`, `-C`, `C`,
  `-uncensored`, `_whisper`, `-leak` in parallel, merges, dedupes by page and keeps exact-code titles only.
  Checked: BKD-322 → 1 match (BKD-322un), English loads; MEYD-532 → 7.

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

## Names: ISA Player everywhere a user can see

- Product `ISA Player`, bundle `com.isaplayer.app`, version `MARKETING_VERSION = 1.0`,
  `CURRENT_PROJECT_VERSION` = build date (`Configs/Deployment.xcconfig`). Icon `ISAPlayer/ISAPlayer.icon`
  (Icon Composer; `docs/images/icon.svg` flat copy). URL scheme `isaplayer://`. Help menu opens this repo.
  Sparkle updater never starts; no "beta" button, release highlights or upstream website links.
- Code names: folder/project/target/module `ISAPlayer`, identifiers `isa…`/`ISA…`, notification names
  and queues `com.isaplayer.app.*`. History files from before map `IINA.PlaybackHistory`
  (`HistoryController.read`).
- All user-visible text: `python3 isa-build/tools/rebrand.py` rewrites values in every `.strings` and
  `.xib`. Check a build with `zsh isa-build/tools/brandscan.sh <app>` and `script-message isa-ui uitext
  <file>` (every menu, Settings page, About, welcome window).
- Deliberately kept (saved data or outside interfaces, not shown as a name): preference keys
  (`iinaLastPlayedFilePath`…), history coder keys, `.strings` keys, the `#@iina` input.conf prefix, the
  plugin JS API (`iina.*`, `io.iina.*`), document type ids, Keychain item names, the OpenSubtitles user
  agent, licence/copyright lines (About → License/Contributors, Finder copyright). The bundled
  plugins are upstream's GitHub releases.
- Dock shows an old icon: remove from Dock and add again.

### The app icon (Settings → App Icon)

- 18 icons: nine Gems (`gem` is the one the app is built with, `ISAPlayer.icon`) and nine Eclipses. The artwork is SVG text in
  `ISAPlayer/AppIcons/`, made by `python3 isa-lab/app-icons/make.py` (it also writes `ISAPlayer.icon`'s layer and
  `docs/images/icon.svg`). Change the script, never the SVGs.
- `ISAAppIcon.swift` draws and sets the icon, `ISAIconArt.swift` applies the user's changes (`ISAIconStyle`: hue, glow, light,
  background, size, tilt, animations) to the SVG text, `ISAIconMotion.swift` animates the Dock tile, `SettingsPageIcon.swift` is the page.
  Saved as `isaAppIcon` and, per icon, `isaAppIconStyle.<id>`; both are absent for the unchanged Gem.
- The icon is set on the app bundle (`NSWorkspace.setIcon`, a hidden `Icon\r` file), so it also shows while the app is closed. An
  update removes it and `applySaved` puts it back 2 s after the next launch. While a custom icon is set, `codesign --strict` complains
  and the normal check passes. `build.sh` clears it before building: a rebuild over it once left an app with a blank folder icon.
- The animation only runs while the app is open, and stops (timer too, `mustRest`) while a film is in full screen on any screen, with Reduce Motion and with the screens asleep. One turn is
  drawn ahead (256 px, 15 pictures a second); after that it costs about 4 % of one core.
- Lessons about macOS and SVG: it ignores filters, so glows are many grown shapes on top of each other; a round gradient inside a
  rotated group gets a hard edge, so only the streak of a light turns; draw on the main thread only (stray lines and bands otherwise)
  in short steps; `setIcon` can take 2 s, so it runs on its own queue; after a Dock animation the Dock falls back to the built-in icon
  unless it is told the chosen one again.
- Tests: `script-message isa-ui appicon <id>`, `appiconstyle <json>|reset`, `appiconreport <file>`.

## Default video player

- **Only one ISA Player in Finder's Open With.** Launching or building any .app registers it with Launch
  Services, `.noindex` only keeps it out of Spotlight.  `isa-build/tools/unregister.sh` (`lsregister -u`) now runs after every build and when the test tools
  quit their copy; `unregister.sh --all` clears every copy outside /Applications. "IINA" in the list is
  the real IINA app (`com.colliderli.iina`, /Applications/IINA.app), not ours.

`swift isa-build/tools/setdefault.swift` makes ISA Player the default app for every extension in its
video document types (37 on Nov 2026: mkv, mp4, mov, avi, wmv, webm, ts/m2ts/mts, flv, vob, rmvb, …);
audio, gif, playlists stay as they are; `--check` lists current defaults. Uses
`NSWorkspace.setDefaultApplication(at:toOpen:)` – no dialog was shown. The old
`LSSetDefaultRoleHandlerForContentType` returns noErr on macOS 27 but changes nothing (tried).

## Debugging recipes

- **Drive the engine**: start the app with
  `open -n "<app>" --args --mpv-input-ipc-server=/tmp/isa.sock --mpv-log-file=/tmp/isa-mpv.log <file>`,
  then `python3 isa-build/tools/ipc.py '["get_property","video-zoom"]'`. Useful properties:
  `frame-drop-count`, `decoder-frame-drop-count`, `vo-delayed-frame-count`, `hwdec-current`,
  `video-params`, `osd-dimensions`, `vo-passes`, `sub-text`, `current-tracks/sub`.
- **Smoothness**: `zsh isa-build/tools/perftest.sh <file> 20 [--mpv-video-sync=…]` (test copy).
- **Drive the UI without the mouse**: `zsh isa-build/tools/uitest.sh <file>` starts the test copy muted
  in the background with IPC at `/tmp/isat.sock`; `ipc.py /tmp/isat.sock '["script-message","isa-ui",…]'`
  hooks: `show|hide|bars|hover <f>|press|release|panel audio|subs|speed|close|center back|play|forward|
  winid <file>|winsize <w> <h>|fullscreen|toexternal|uitext <file>|probe <file>|subprobe <file>|off`,
  zoom: `zoominfo <file>|zoomscroll <n> line|precise|zoomslider <v>|zoompress <chars> <keyCode> [shift]|
  zoomkeys <in> <out>`. `isaTestFixedWindow` = YES keeps a window's shape fixed like full screen.
- **Screenshots**: mpv `screenshot-to-file <path> window` (picture as rendered; may miss subtitles
  after a seek) or `subtitles` (frame + subtitles). Real window with UI: compile
  `isa-build/tools/winid.swift`, then `screencapture -x -o -l <id> out.png`. Don't capture the whole
  screen – the user's other windows end up in it.
- **App quits silently at launch**: run under lldb with breakpoints on `exit` and
  `-[NSApplication terminate:]` (`lldb --batch -o "b exit" -o run -o "bt 25" "<app>/Contents/MacOS/ISA Player"`).
- **New source files**: add to the Xcode project with the `xcodeproj` gem, run with
  `LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8` (otherwise "invalid byte sequence in US-ASCII").
- Test clips: a 5-minute cut with `avconvert --preset PresetPassthrough --start <s> --duration 300`
  into `/Users/Shared/ISA Player test/` (avoids the Documents privacy prompt). Check it's the right file.
- The user's messages in a thread are not always delivered during long work: re-read the thread.
  A crash of the test copy still shows him a "quit unexpectedly" dialog: say so when it happens.

## Track defaults, seek previews, control bar

- **Track defaults (`ISATrackDefaults.swift`)**: `isaApplyTrackDefaults()` runs in `PlayerCore.fileLoaded`:
  `sid=no` (V turns subtitles on), audio = first match of English → Telugu → Hindi by language code
  (`en/eng`, `te/tel`, also `te-IN`) or the word anywhere in the track title; file default wins among equals; no match →
  file's choice. `aid`/`sid` removed from `watch-later-options` so resuming doesn't restore old tracks. the upstream
  auto-loaded external subs and saved generated subs are added without being selected. Settings (defaults
  only): `isaSubtitlesOffByDefault`, `isaPreferredAudio` ("english,telugu,hindi", his order).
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
- **Playback bar, four layouts (since 20 Dec)**:
  `pill` (slim pill), `info` (default: title, badges, play in the exact centre, labelled boxes), `panel` (one
  labelled panel), `capsules` (title, grouped capsules). He approved pictures of these four: keep the
  labelled boxes the same width with equal gaps, only a small glow, no live blur over the video.
  - `ISABarDesign.swift`: layouts, buttons, palettes, themes and `ISABarStyle`, saved per layout as JSON
    (`isaBarLayout`, `isaBarStyle.<layout>`); every change posts `isaBarDesignChanged`.
  - `ISABarFace.swift` draws any layout from a plain `State` and knows nothing of the player, so the
    Settings page shows the same view as its pictures. Narrow windows drop buttons in a fixed order, and
    `rowFit` gives a group of boxes one text size (or no names at all).
  - `ISABarParts.swift` (icons, button, surface, glow as a shadow, name tag), `ISABarSlider.swift`
    (seek and volume), `ISABarInfo.swift` (title, season line, badges, "Ends at"; a few mpv reads per file or track change).
  - `ISAControlBar.swift` connects the face to the player: state in `refresh()`, panels, previews, tests. Upstream's OSC is hidden
    (`isaModernControls` = NO brings it back). Only `mouseArea` takes clicks, the film gets the rest.
  - `SettingsBarButtons.swift` (`ISABarArranger`): one tray per group plus Hidden; the drop place is the spot nearest the
    held chip, so wide chips reach every place. `ISABarStyle.place(_:in:at:)` does the move.
  - `SettingsBarColor.swift` (`ISABarMixer`): wheel with a main and a second handle; `customRule` (close, same, contrast,
    opposite, free) sets how the second follows. Kept mixes: `isaBarMyColours`. Behaviour keys for every layout:
    `isaSkipSeconds`, `isaShowRemainingTime`, `isaPreviewSize`; per layout: `liftSubtitles`.
  - The user keeps Settings full width on the LG (about 3000 points): uncapped was too big, 720 far too small; 1200 with two
    layout pictures per row. Check sizes there with `baredit 3000 1570`.
  - Width caps on the Settings page must stay under priority 500, or they squeeze the whole Settings window.
  - `SettingsPageBar.swift`: Settings > Playback Bar. Right-click on the bar opens the quick settings.
  - Subtitles: `isaLiftSubtitles` moves them above the bar while it shows (`lift` 0…1 inside `isaPlaceSubtitles`,
    so it adds up with Fill screen). Read the user's position with `isaUserSubPos`, never sub-pos itself.
  - Hiding all buttons and showing them again in `layout()` ends the hover of the one under the mouse; hide
    only those without a place.
  - Look of the buttons: `ISABarButtonLook` (`buttonLook` for all, `ownLooks[id]` for one that differs, "auto"/nil = as designed)
    is turned into a `Skin` by `ISABarFace.dressed`. Buttons that are on use `litColor` ("accent" by default; the user disliked grey-white).
  - Panels open right above the seek bar: `panelFloor(over:)` only goes higher when the film's name, badges or small buttons are
    under the panel; "Ends at" fades out instead (`panelCovers`).
  - Names on hover (`isaBarNames`) are off by default; the user doesn't want them.
  - Effects (`ISABarButton.effectsOn`: `isaBarAnimations` on and no Reduce Motion): play/pause wave drawn by the button's own timer;
    `ISABarSlider.leap(to:seconds:)` for skips. 15 s of a long film is a few points only, so the dot leaps further and springs back.
    `ISAControlBar.skipped(by:)` shows a skip from the bar, the arrow keys or the menu; it only shows, the caller seeks.
  - Defaults (`ISABarStyle.init(for:)`) are the user's own settings of 20 Dec 2026: info bar first, 1A40FB to 00E0DC, glow 1.2.
  - A button whose icon changes (Full screen and Exit) swaps faces (`startSwap`, 0.42 s); during the full screen move it waits (`holdSwaps`).
  - Tests: `isa-ui barlayout|barset|barreset|barframes|bartip|baredit|barstyle|bardrag|barwheel|barpick <title> <value>|barskip <s>`; `barperf.py` counts drops with the bar up.
  - A file opened from Finder replaces the one playing (`alwaysOpenInNewWindow` default false).
- **Full screen (`glideFullScreen` in MainWindowController)**: the window takes the screen's size at once and its content layer
  glides (bounds, position, scale); on the way back the window shrinks at the end. Resizing the window step by step, as upstream
  does, lays the bar out again for every step and stalled the film. Lessons:
  - The film's GL thread commits its own pictures. Window size, picture and animations must reach the screen in one step with that
    thread held (`ViewLayer.isaInOneStep`), or a far too big or small picture shows for up to 50 ms (seen with 4K, not with 1080p).
  - Below the notch the full screen window ends at `visibleFrame.maxY`, not at the safe area (5 pt off).
  - macOS itself holds the film picture about 0.14 s as it ends the switch; upstream's way has that too.
  - Check with `isa-build/tools/fsrec.swift` (every frame of the display). A low idle time is not enough to know the user is away:
    look at what is on that display first (a film in a browser on the LG was covered for a few seconds on 20 Dec).
- **Seek bar (`ISABarSlider`)**: all CALayers with CABasicAnimation glides, so it keeps moving when
  the main thread is busy (a timer-drawn knob froze on ISA Mount while a seek waited on the network).
  Bar seeks are async (`seek <t> absolute+keyframes`); the knob sets off on mouse down and the bar
  holds the clicked spot (`pendingSeek`). A click lands on the previewed frame when its picture exists
  (`ISAPreviews.landingTime`). Hover grows the track, a press swells the knob, release sends a ring;
  `isaBarAnimations` = NO turns this off. `isa-ui knobtrace <file> <s>` logs the knob at 120 Hz.
- **Panels (`ISAMenuPanel.swift`)**: audio, subtitles, speed and settings open a dark translucent panel
  in the bar's style (springs from the button; closes on pick, outside click, Esc or resize; controls
  stay up while open). Rows can be steppers, `staysOpen` toggles, sliders (`Slider`) and key-record rows
  (`recordKey`); `rebuild` refreshes in place. The Settings panel holds Picture (Fill screen, Zoom slider,
  zoom keys), subtitle size/timing, audio timing, centre buttons, keep on top, PiP, screenshot,
  "All settings…".
- **Centre buttons** (`ISACenterControls` at the end of `ISAControlBar.swift`; on or off per bar layout, off by default): back, play/pause, forward
  in the middle of the picture, fading with the bar; `hitTest` returns only the discs. Settings:
  `isaCenterControls`, `isaSkipSeconds` 5/10/15/30 (default 15, also the bar's skip buttons),
  `isaCenterSize` 0.75/1/1.25, `isaCenterBackdrop` 0–60 % (default 22 %). No blur on purpose (it would
  re-filter every 4K frame).
- **Streaming boost (`ISAStreamBoost.swift`)**, non-local volumes only: demuxer 2 GiB ahead / 512 MiB
  back, `cache-pause-wait=2`, `cache-pause-initial=yes`, and a prefetcher reading 4 MB chunks 6 in
  parallel up to 384 MB ahead right after a jump or while under 60 s buffered. Off switch
  `isaStreamBoost` = NO. Measured on an 81 GB 4K60 film (`streamtest.py`): 0 stalls in play, first
  frame 0.6–1.1 s after a seek.
- Hardware decoding must stay on: his prefs once had `hardwareDecoder = 0` (set back to 1 with his OK).

## Favorite scenes (`ISASceneStore.swift`, `ISAFavoriteScenes.swift`)

- **What it does**: a click on the star starts a scene and the next click ends and saves it; `[` and `]` do the same, `K` marks the last 60 s,
  `⌥]`/`⌥[` next and previous, `⌥K` or a right click on the star the list. A right click on the seek bar marks at that spot (elsewhere on the bar it
  still opens Quick settings). Marking never pauses or moves the film. Not the A-B loop, and it exports nothing.
- **The bar stays clean** (the user, 23 Dec 2026: no distractions while watching, most of all with a theme). On the seek bar are only: the start mark
  of an open scene; both marks and their line for 4 s after saving (`ISASceneMarks.justSaved`), as the sign that it was saved; all scenes while the
  list is open, or until the film is closed when "Show on the seek bar" was switched on there (`shownOnBar`). Never show them otherwise.
- **Keys** (`ISASceneAction`) are read before key bindings, like the zoom keys. A standard key steps aside when the user's own key bindings use
  it; a key chosen in Quick settings always wins. They are also key-binding commands (`#@iina scene-start` …). The Playback menu shows them as
  text, not as shortcuts: a menu shortcut would fire while a name is typed. `MainWindow.isaPanelHasTextFocus` covers the name field too.
- **The files**: one per video, `~/Library/Application Support/<bundle id>/favorite_scenes/<file name>-<size>.json` (`/` and `:` become `_`; names over
  180 bytes are cut and get a hash). Seconds are from the start of the video. ISA MontageX may read them:

  ```json
  {
    "file": { "duration": 2580.6, "lastPath": "/Users/…/Suits.S04E06.mkv", "name": "Suits.S04E06.mkv", "size": 1503238553 },
    "openStart": null,
    "scenes": [ { "createdAt": "2026-12-24T18:03:11Z", "end": 754.2, "id": "9B1C…", "start": 694.2, "title": "", "updatedAt": "2026-12-24T18:03:11Z" } ],
    "version": 1
  }
  ```

  `title` is empty until the user names the scene. `openStart` is a start without an end. A reader must ignore files that don't end in `.json`.
- **Never lose a scene**: identity is name + size, not the path. Until the size is known (a drive can answer 0 or nothing) marks wait in memory and
  nothing is written. Every change is written at once and atomically, off the main thread. A file that can't be read is moved aside
  (`….json.damaged-<date>`) and what is sound in it is kept; if it can't be moved, it is never written over. The same name with another size, or the same
  size with nearly the same length, is offered in the list, never taken silently. Two windows with the same video share one `ISASceneList`.
- **Another film**: `PlayerCore.fileStarted` and `stop()` close the list before the next film has a position, so a mark can't land on the wrong one.
- **The marks** (`ISASceneArt`, placed by `ISABarSlider.layoutScenes`): a head pointing at the exact time from *outside* the scene, a post into
  the track, a thin line above the track that joins the two. The user (23 Dec 2026): a mark stays smaller than the knob, so that it never dominates it. SVG drawn once per colour and size; no filters, the app's SVG reader has none. With more than four scenes
  each is only a line, and the one playing has marks. One design in the bar's own
  colours (dark post on the light panel, slate instead of white there) and one per theme: glowing blade, iron plate with an engraved
  arrow, lacquered plate with a lit arrow. Layers lie outside `art`, so they show with a theme too. Under the knob only the head is drawn; marks too close
  to each other lose a head. They are laid out again only when something changed, not with every step of the playhead.
  Look at a change without a build: `python3 isa-build/tools/scenemarks.py out.html`.
- **Theme key**: `ISAThemeKey.scene` is number 16, the last one the shader's arrays have room for.
- **Tests**: `isa-build/tools/scenestore` (the store alone, also on Linux); in the app `script-message isa-scenes …` (listed at
  `ISASceneMarks.handleMessage`), `isa-ui panel scenes`, `isa-ui tap scene`, `isa-ui rtap seek 0.5`.

## Character themes

Ghost Rider, Doom and Iron Man for the playback bar, and one look for every window, list and menu. In the main app since 22 Dec 2026 (Iron Man since 23 Dec).
Off by default; choose one in Quick settings, ISA Player > Character Theme (⌥⌘T for the next) or Settings > Character Themes.

**Everything about them is in its own skill, `.claude/skills/isa-player-themes/`**: research, design rounds and his feedback, the look, briefs,
how they are built into the app, tests and pitfalls. The design's source is `isa-lab/theme-studio/`. `ISAThemeShader.swift` and
`ISAThemeTables.swift` are generated from it; don't edit them by hand. `ISASkin.swift` also colours the app with no theme on.

## Isa, the AI assistant

Sparkle button on the bar → right-side panel (`ISAAssistantPanel.swift`) with a glowing orb, a compact
input bar (frame toggle, field, mic, send), chips while the chat is new, streamed Markdown answers ending
in "Sources ▸", "Search deeper" and the model name. Every opening of a file starts a fresh chat; old
chats are in History.
- **Providers** (`ISAAssistantProviders.swift`): Claude (Messages API, web search tool, pause_turn resume),
  OpenAI (Responses API, `web_search`, `store:false`), Gemini (`streamGenerateContent`, `google_search`;
  default model `gemini-3.8-flash`). Optional TMDB and Google Cloud Vision WEB_DETECTION. Quick answers
  by default (low effort, 2 searches); "Search deeper" = high effort, 6 searches. Keep search on
  (without it Gemini invented cast).
- **Keys only in the Keychain** (service `<bundle id>.assistant`), typed in the panel's settings. Never in
  defaults.
- **Context** (`ISAAssistantContext.swift`): file-name parse, dialogue from 2 min before to 10 s after
  (`ISASubtitleExtractor.m`, works with subtitles off; on network files it reads the newest 30 s first
  with 2.5 s limits, and subtracts the container's `start_time`), the exact frame from a second
  offscreen mpv (`ISAPreviewRenderer(exact: true)`, 1280 px, bars cropped, DV-correct). No text
  subtitles → `ISAAudioTranscript` transcribes the last 30 s. Dialogue questions send no web search and
  the prompt forbids lines from memory.
- **Exact frame lesson**: after an hr-seek libmpv signals several updates (old picture, then frames on
  the way); `render()` waits until updates stop for 120 ms. Prove with md5 of grabs, not reported time.
- **Agent tools** (`ISAAssistantTools.swift`): look_at_frame, get_dialogue, search_dialogue,
  get_playback_state, identify_people_in_frame, play_pause, seek, set_volume, set_speed, set_subtitles,
  set_audio_track, set_black_bars, set_fullscreen, go_to. Max 6 rounds. The chat never shows tool names
  or results (he rejected that): only a passing status, then Isa's short reply.
- **Follow-ups** keep the JPEG the question was sent with; only the newest picture goes back in the
  history; a question at the same moment (|Δt| < 0.75 s) grabs no new frame. Same-role turns are merged.
- **History** (`ISAAssistantHistory.swift`): one JSON per chat in `Application Support/<bundle id>/Isa
  History` (≤ 500 chats / 60 MB), searchable page inside the panel. A chat keeps its own `fileURL`.
- **Voice in** (`ISAAssistantVoice.swift`, `ISAAssistantSpeech.swift`): `ISAMicCapture` = AudioQueue input
  (AVAudioEngine input stopped when the film's output reconfigured: "_StartIO error 35"). On-device
  SpeechTranscriber; `ISAPauseDetector` sends after 2/3/5 s quiet (default 3) judged from the mic level,
  dating late words to the voice that produced them. Film ducked to 25 % while listening.
- **Voice out** (`ISAAssistantSpeaker`): sentence by sentence (first sentence alone: first sound
  0.4–0.7 s), Gemini TTS (default with a Gemini key), ElevenLabs, or the best Mac voice; film ducked to
  33 %; cloud error → Mac voice. `ISASpokenText` strips Markdown, links and citation marks.
- **Typing never reaches the player**: upstream copies key bindings onto menu items as plain-key
  equivalents, and AppKit offers keys to the menu before a text field. `MainWindow.isaPanelHasTextFocus`
  → keyDown returns early and performKeyEquivalent sends non-⌘ keys to the first responder.
- **Orb** (`ISAAssistantOrb.swift`): Metal shader (glass sphere, light ribbons, rim, halo), SDR only, runs
  on a display link only while visible (~0.5 ms GPU). Themes incl. "Match the scene" (`ISASceneColours`).
- Panel open → the control bar stays shown; closing the window closes the panel (upstream reuses the
  window and its bar for the next file).
- **Testing without real keys**: `python3 isa-build/tools/assistant_stub.py` (port 8765) and launch args
  `-isaAssistantBaseURL.<anthropic|openai|gemini|tmdb|vision> http://127.0.0.1:8765`
  (`isaAssistantTestKey bad` for the bad-key path; stub answers start "[Test server, not a real answer]"),
  `-isaAssistantHistoryDir <dir>` so test chats never reach his history. Tools: `agenttest.py`,
  `round5test.py`, `round6test.py`, `titletest.py`; hooks under `script-message isa-assistant …`
  (`open|ask|askframe|chip|dump|selftest|history…|header|click|wheel|scrollstate|mictest|voicefile|…`).
  Timings/debug (no keys or content): `/tmp/isa-assistant-timings.log`, `/tmp/isa-assistant-debug.log`,
  `/tmp/isa-voice.log`. Launch-argument values are strings: read ints with `integer(forKey:)`.

## Fill screen and zoom (`ISAFillScreen.swift`)

His words: "the idea is not to remove the black bars. The idea is expand the video and fill the
screen, whichever screen it is, monitor or laptop ... slowly zoom in from the center to the point
where it reaches the end of the screen on all sides." Black bar removal by cropping
(video-crop + panscan) was replaced because crops arrived late and zoomed twice; Fill screen never crops.
The detector (`ISABlackBarDetector`, background check 2 s after open, `blackbars-2.json` cache) only tells
Fill screen where the real picture is.
- It keeps the smallest bars of 9 sampled frames, so IMAX scenes are never cut. A full-frame card at the
  very start or end (YouTube "Subscribe" screens) is left out (`filmSamples`): up to a quarter of the
  samples, only in an unbroken run from the first or last one, and only if no frame in between has smaller
  bars. Found 24 Dec on the Kanureppala Kaalam 8K song: the sample at 90 % hit the end card, the answer
  was "no bars" and Fill screen barely zoomed. When answers change, raise the number in the cache's name.
- "Zoom does nothing" on one file: run `bbtest.sh <file>` first and compare with real frames.
- Never crops. Filled = mpv `video-zoom` = log2(k) and `video-pan-x/y` centring the real picture, where
  k = max(viewW/(picW·fit), viewH/(picH·fit)), fit = mpv's fit of the whole frame, pic = detected picture
  (bars left out; whole frame until detection finishes, then one more glide if it differs).
- The motion is the video layer's transform (screen refresh rate), from wherever the picture is,
  ~0.5 s sine ease, zoom even in log space. mpv changes only at rest, through the same-frame hand-over
  (ViewLayer.isaQueueHandover); a hand-over not drawn in 0.6 s is shown anyway (`isaForceHandover`).
- A press while moving reverses from the current position. View changes (full screen, window resize,
  other display, backing scale) recompute k at once. New file: normal, then filled again if on.
- Subtitles (blended into the frame) keep their normal size and place at any zoom (his ask, 14 Dec:
  they used to shrink). With mpv-subtitle-crop-fix.patch the subtitle canvas is the visible part of the
  frame, so libass already sizes them to what is on screen; the old sub-scale = user/k made them ~26 %
  too small. `isaPlaceSubtitles(drawn:shown:)` works out sub-scale and sub-pos for what mpv draws
  (`mpvGeometry`) and what the layer shows (`current`): factor = hB·s/hN (visible heights; s = layer
  scale), sub-scale = user/factor, and sub-pos puts the line where it sits normally (sub-margin-y is
  an int that libass scales with the font, so the margin is part of the sum). sub-pos is a float.
  `isaUserSubScale`/`userSubPos` hold the user's own values; their own changes while zoomed are kept as
  theirs (`isaSetUserSubtitle`) and our echoes don't show an OSD (`isaSubtitleEcho`).
- Moves with subtitles: each step sets the subtitles and the layer transform for the same picture.
  `ViewLayer.isaTryStep` sets them under `isaRenderLock` (held while mpv renders); the draw then sets
  `isaStepTransform` inside a no-animation CATransaction (an implicit animation made the transform trail
  the subtitles: 90 px jumps in laptop full screen). While moving, renders use
  BLOCK_FOR_TARGET_TIME=0 so the move keeps the screen's rate during playback (was ~12 fps).
- Variable zoom (14 Dec): `isaSetZoom(m)` 1…4× (`customZoom`; snaps to Fill screen near k, to normal
  at 1). Keys + / − (defaults `isaZoomInKey`=PLUS, `isaZoomOutKey`=-, "=" also zooms in; rebind in the
  Settings panel, Picture section; `ISAZoomKeys`), 2^(1/6) per press stopping at Fill on the way;
  mouse wheel / trackpad over the Fill screen button (`isaZoomScroll`); Zoom slider in the Settings
  panel (`ISAMenuPanel.Slider`). These follow the goal with an exponential approach (tau 0.085 s);
  B keeps the 0.5 s sine. The button shows "1.7×" for a custom zoom. OSD "Zoom: 170%".
- Files always open unzoomed (his ask, 14 Dec). The old "fill automatically" key
  isaAutoRemoveBlackBars (on for him) is ignored; the option now reads `isaFillScreenOnOpen` (off).
- Not saved for resume: video-zoom/pan, sub-margin-y, sub-scale, sub-pos (watch-later-options).
- Settings: "Fill screen" (B), zoom slider and zoom keys; "Fill screen automatically" (`isaFillScreenOnOpen`).
- Hand-overs: `isaQueueHandover` also lets drawing go (one lock), and `canDraw` refuses any draw that
  isn't the hand-over's while one waits; otherwise a draw in between showed mpv's new (normal) picture
  with no transform for ~4 frames at the start of zoom out in full screen.
- Off switch for the glide: `isaSmoothZoom` = NO. Debug log: launch with `-isaZoomLog /tmp/isaz.log`.
- **Tests**: `zsh isa-build/tools/zoomsuite.sh <file> fixed|window|full NO <presses> play <start>` (records
  the display per press: one move, no black frame, nothing left over; `zoommoves.py` lists moves – dark
  scenes changing at an edge can count as extra "moves", so check the zoom log: one move start and one
  hand-over per press). `isa-build/tools/subzoomrec.swift <window-id> <seconds> <dir>` (with
  `ISA_ZOOMREC_DISPLAY=1` for the display) prints the subtitle box per screen frame and the biggest
  change of width/bottom/left: width must stay within a few pt; in a letterboxed full screen the bottom
  glides by design. Measured 14 Dec on the laptop, the LG and windows with Hridayapoorvam, Doctor and the
  DV film: width ≤ 6 pt for one frame, 0 dropped frames with 4 B presses + 8 "+" + 8 "−".

## Ideas / open items

- HDR → SDR tone-mapping presets for the built-in display vs the monitor.
- Black bar detection for streams (from mpv's own frames instead of FFmpeg).
- Track upstream releases: rebase onto a new tag; new library versions go into `build-libs.sh` (and the
  Xcode project when a dylib's number changes).
- Whisper engines for Generate English Subtitles.
- 3–17 dropped frames *while entering full screen* on 4K DV (pre-existing; 0 in steady playback).
