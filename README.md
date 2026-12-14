<p align="center">
  <img src="docs/images/icon.svg" width="160" alt="ISA Player icon">
</p>

<h1 align="center">ISA Player</h1>

<p align="center">
  A personal macOS video player for big 4K movies: Dolby Vision, HDR, smooth 60 fps,<br>
  one-key black bar removal, quick track switching and in-player subtitle search.
</p>

<p align="center">
  Based on <a href="https://github.com/iina/iina">IINA</a> 1.5.1 · engine: <a href="https://github.com/mpv-player/mpv">mpv</a> (master) + <a href="https://code.videolan.org/videolan/libplacebo">libplacebo</a> 7.387 + FFmpeg 9 · Apple Silicon
</p>

---

## Contents

1. [What it does](#what-it-does)
2. [How the player is built](#how-the-player-is-built)
3. [The life of a frame](#the-life-of-a-frame)
4. [Dolby Vision](#dolby-vision)
5. [Black bar removal](#black-bar-removal)
6. [Smooth 4K and 60 fps playback](#smooth-4k-and-60-fps-playback)
7. [Subtitles](#subtitles)
8. [Online subtitle search](#online-subtitle-search)
9. [English subtitles for any video](#english-subtitles-for-any-video)
10. [Subtitle style](#subtitle-style)
11. [Audio and subtitle track switching](#audio-and-subtitle-track-switching)
12. [Keyboard shortcuts](#keyboard-shortcuts)
13. [Where the code lives](#where-the-code-lives)
14. [Building](#building)
15. [Testing tools](#testing-tools)
16. [Credits and license](#credits-and-license)

---

## What it does

| Feature | How you use it |
|---|---|
| **Dolby Vision** (including profile 5 web releases), HDR10, HLG | Just open the file. Correct colours, hardware decoded. |
| **Smooth 4K / 60 fps** | 0 dropped frames measured on 4K60 HEVC 10-bit and 4K24 Dolby Vision, including entering full screen. |
| **Remove black bars** | Press **B**, click the black-bars button, or **Video → Remove Black Bars**. Fills whichever screen the window is on. |
| **Modern control bar** | One bar across the bottom of the picture that scales with the window: seek bar, play, skip back / forward (15 s, adjustable), volume, title, audio, subtitles, black bars, speed, settings, full screen. Audio, subtitles, speed and settings open dark panels in the same style. |
| **Centre buttons** | Three large see-through round buttons in the middle of the picture (back 15 s, play / pause, forward 15 s) that fade in and out with the control bar. Settings panel → Centre buttons: show / hide, skip length (5, 10, 15 or 30 s, also used by the bar), size (small, medium, large) and background darkness (0 % = icons only). |
| **Seek bar previews** | Hover the seek bar to see a large picture of that moment (Dolby Vision and HDR look right). A click glides the knob to the spot; clicking a previewed spot lands on exactly that frame. |
| **Smooth black bar zoom** | Removing or restoring black bars zooms smoothly at the screen's own refresh rate, with no flicker or black frame, even while a 24 fps film plays. |
| **Audio and subtitle defaults** | Subtitles start off (V turns them on). Audio picks English, then Telugu, then Hindi, else the file's default. |
| **Fast streaming from network drives** | Files on ISA Mount or another network drive get a 2 GB read-ahead buffer, parallel fetching after a jump, and no stutter right after seeking. |
| **Quick audio / subtitle switching** | Control-bar buttons with pop-up track lists. **A** = next audio track (never off), **V** / **S** = next subtitle track, then off. |
| **Online subtitles** | Subtitle button → **Search Subtitles Online…** (or ⌘D). Pick from the list; it downloads and plays. |
| **Subtitlecat** | Subtitle button → **Get English Subtitles from Subtitlecat**. Finds the video's code in the file name (`bkd-322-4k.mp4` → BKD-322) and loads the English file; **Load All** adds every match as its own track. |
| **Generate English subtitles** | Subtitles → **Generate English Subtitles → Apple (fast)**: Japanese speech is transcribed and translated on this Mac for the whole video, with a progress pill at the top. Cached, so seeking is instant. |
| **Subtitle style** | Subtitle button → **Subtitle Style…**: streaming-app presets, fonts, size, outline, shadow, background box. Changes show on the video and are saved for every video. |
| **Clear saved subtitles** | Subtitles menu or the captions icon in the menu bar → **Clear Saved Subtitles**. |
| **Readable subtitles** | Cinema-style text that keeps the same proportion on a laptop or a 6K monitor. |
| **Isa, the built-in assistant** | The sparkle button on the control bar opens a chat beside the picture: ask about the film, the frame on screen or what was just said, by typing or by voice, and ask it to pause, seek, switch subtitles and so on. Uses your own Anthropic, OpenAI or Google Gemini key (kept in the macOS Keychain). Every video starts a fresh chat; past chats are in History. |
| **One window, the right title** | A file opened from Finder plays in the window you already have, and every title (window, control bar, Isa) is the file now playing. |

<img src="docs/images/player-window.svg" alt="Player window before and after removing black bars">

---

## How the player is built

ISA Player is a Swift/AppKit app (IINA 1.5.1 underneath) that drives **libmpv**, mpv's embeddable
engine. libmpv uses **FFmpeg** to read and decode files and **libplacebo** to turn decoded frames into
the final picture on the GPU. ISA Player builds its own libmpv and libplacebo (see
[Building](#building)); everything else comes from IINA's prebuilt library set.

```mermaid
flowchart TB
    subgraph APP["ISA Player.app"]
        UI["Window, control bar, menus<br/>MainWindowController · MenuController"]
        PC["PlayerCore<br/>one per window: state, tracks, files"]
        ISA["ISA Player additions<br/>ISABlackBars.swift · ISABlackBarDetector.m"]
        SUBS["Online subtitles<br/>OpenSubClient · SubChooseViewController"]
        VL["ViewLayer (CAOpenGLLayer)<br/>asks mpv to draw every display refresh"]
    end

    subgraph MPV["libmpv (custom)"]
        CORE["Player core<br/>timing, A/V sync, options"]
        RENDER["Render API<br/>renderer = gpu-next"]
    end

    subgraph LIBS["Libraries"]
        FF["FFmpeg 9<br/>demux MKV/MP4, read Dolby Vision RPU"]
        VT["VideoToolbox<br/>Apple hardware HEVC/AV1 decode"]
        PL["libplacebo 7.387 (patched)<br/>DV reshaping, tone mapping, scaling"]
        ASS["libass<br/>subtitle rendering"]
    end

    UI --> PC
    ISA --> PC
    SUBS --> PC
    PC -- "commands and properties" --> CORE
    VL -- "mpv_render_context_render()" --> RENDER
    CORE --> FF
    FF --> VT
    RENDER --> PL
    CORE --> ASS
    PL -- "OpenGL" --> VL

    classDef isa fill:#123a52,stroke:#41e0ff,color:#fff;
    class ISA,RENDER,PL isa;
```

<sub>Highlighted boxes are what ISA Player changed or added compared to IINA.</sub>

---

## The life of a frame

What happens between a 24 GB MKV on disk and the pixels on your screen:

```mermaid
flowchart LR
    A["MKV file<br/>(local or network drive)"] --> B["FFmpeg demuxer<br/>splits video / audio / subtitles"]
    B --> C["VideoToolbox<br/>hardware HEVC decode<br/>→ 10-bit P010 GPU surface"]
    B --> M["Dolby Vision RPU<br/>(per-frame metadata)"]
    C --> D
    M --> D["libplacebo: Dolby Vision<br/>reshaping (IPTPQc2 → BT.2020 PQ)"]
    D --> E["video-crop<br/>(black bar removal)"]
    E --> H["Subtitles blended into the frame<br/>(libass, placed in the visible picture)"]
    H --> F["Scale to window<br/>+ panscan zoom"]
    F --> G["Tone map / gamut map<br/>to this display (EDR or SDR)"]
    G --> I["CAOpenGLLayer<br/>on screen"]
```

- **Decoding stays on the GPU.** Frames come out of VideoToolbox as GPU textures and are never copied
  back to the CPU, which is why 4K HEVC at 60 fps costs so little.
- **Every ISA Player feature works inside this pipeline**, after decoding. Cropping, zooming and
  subtitle sizing are mpv render settings, so none of them turns hardware decoding off. (IINA's own
  Crop menu inserts an FFmpeg video filter instead, which needs hardware decoding off.)
- **GPU cost**, measured at 4K60 full screen on a 6K display: about 7 ms per frame, against a budget
  of 16.7 ms.

---

## Dolby Vision

### Why Dolby Vision files looked violet

Most streaming Dolby Vision releases are **profile 5**. Their picture is not stored in normal HDR
colours but in a Dolby-specific colour space (IPTPQc2). Every frame carries metadata (an *RPU*)
telling the player how to convert it back. A player that ignores the RPU shows the raw signal, which
looks purple and green.

```mermaid
flowchart LR
    subgraph OLD["IINA 1.5.1 / ISA Player v1"]
        A1["DV profile 5 frame"] --> B1["libmpv 0.41<br/>render API = old 'gpu' renderer"] --> C1["RPU ignored<br/>violet picture"]
    end
    subgraph NEW["ISA Player now"]
        A2["DV profile 5 frame"] --> B2["libmpv (mpv master)<br/>render API = 'gpu-next'"] --> P2["libplacebo applies RPU<br/>per frame"] --> C2["Correct colours"]
    end
    style C1 fill:#5a1f5a,color:#fff
    style C2 fill:#1f5a3a,color:#fff
```

### What changed

- The libmpv bundled with IINA 1.5.1 (mpv 0.41) only offers the old `gpu` renderer through the API
  that embedding apps use. That renderer has no Dolby Vision reshaping.
- Recent mpv lets embedding apps use **gpu-next**, the libplacebo renderer that applies Dolby Vision
  reshaping. ISA Player builds libmpv from mpv master (commit in
  [`isa-build/MPV_COMMIT`](isa-build/MPV_COMMIT)) plus libplacebo 7.387, so it uses gpu-next
  automatically.
- The two libraries are built against IINA's prebuilt FFmpeg 9.0.1. mpv refuses to start if the
  FFmpeg version it was built against is newer than the one it loads, so the build pins header
  versions to match ([`isa-build/build-engine.sh`](isa-build/build-engine.sh)).

Hardware decoding stays on: VideoToolbox decodes the frame, and libplacebo does the reshaping on the GPU.

---

## Black bar removal

There are two different kinds of black bars, and ISA Player removes both:

1. **Bars inside the file.** A 2.39:1 "scope" movie is usually stored in a 16:9 frame. Those bars are
   real black pixels, so the player has to **detect and crop** them.
2. **Bars from the screen shape.** Even after cropping, a 2.39:1 picture on a 16:10 MacBook or a 16:9
   monitor leaves bars. Filling the screen means **zooming** until the picture covers it, which trims
   a little off the left and right.

<img src="docs/images/crop-and-fill.svg" alt="Crop then fill">

### Detecting the bars

<img src="docs/images/detector.svg" alt="How the detector reads a frame">

`ISABlackBarDetector` opens the file with FFmpeg on a background thread, decodes **9 frames** spread
across 10%–90% of the movie, and scans each frame's brightness (luma) inward from all four edges. The
result is the picture rectangle. Decoding 4K HEVC frames in software takes 2–7 s (longer for a file
streamed from ISA Mount), so the check runs **in the background 2 s after a file opens**, on a
low-priority queue with two decoding threads (0 dropped frames measured on 4K Dolby Vision while it
runs), and the answer is kept on disk (`~/Library/Caches/com.isaplayer.app/blackbars.json`, keyed by
path, size and date). Pressing B then starts the zoom at once: 7–38 ms from the key to the first
change of the picture, down from 2.1 s. Pressed within the first seconds, B finishes the check at full
speed first.

### Applying it

```mermaid
flowchart TD
    K["Press B · click button · Video menu"] --> T{"Removal on?"}
    T -- "yes → turn off" --> OFF["video-crop cleared<br/>panscan = 0"]
    T -- "no → turn on" --> N{"Local file?"}
    N -- "stream" --> FILL["Skip detection<br/>just fill the screen"]
    N -- "yes" --> C{"Detected before?"}
    C -- "found in the background<br/>or on disk" --> APPLY
    C -- "no (opened seconds ago)" --> DET["ISABlackBarDetector<br/>9 frames, full speed"] --> APPLY
    APPLY["video-crop = W x H + X + Y"] --> Z{"Keep Whole Picture?"}
    Z -- "no (default)" --> P1["panscan = 1<br/>fill the screen"]
    Z -- "yes" --> P0["panscan = 0<br/>no zoom, nothing cut off"]
```

- **It adapts to any screen.** `panscan` is relative to the current window, so mpv recomputes the
  zoom when you go full screen or move the window between your laptop and a monitor.
- **It follows the playlist.** Once on, it stays on for the next files. Each file gets its own
  detection, and a crop is never carried over from the previous file.
- **Options** (Video menu): *Keep Whole Picture* crops the baked-in bars without zooming. *Remove
  Black Bars Automatically* turns it on for every file. Both are off by default.
- **Never saved by "resume".** Crop and zoom are excluded from mpv's watch-later state, so a resumed
  file never opens oddly zoomed.

---

## Smooth 4K and 60 fps playback

| Measured on an M5 Pro, full screen on a 6K display | Dropped frames entering full screen | Dropped frames during playback |
|---|---|---|
| 4K 60 fps HEVC 10-bit, 80 Mbps | 0 | 0 |
| 4K 24 fps Dolby Vision profile 5 movie | 0 | 0 |

```mermaid
flowchart LR
    F["File opens"] --> R{"Frame rate"}
    R -- "> 40 fps<br/>(50 / 60)" --> DR["video-sync = display-resample<br/>frames locked to display refresh"]
    R -- "≤ 40 fps<br/>(24 / 25 / 30)" --> AU["video-sync = audio<br/>frames follow the audio clock"]
```

- **Frame timing chosen per file** (`isaTuneVideoSync` in `ISABlackBars.swift`). At 60 fps, locking
  frames to the display refresh removes the periodic dropped frame you get when a display runs at
  *almost* 60 Hz. For film rates, timing frames to the audio measured smoother, especially during the
  full-screen animation.
- **Patched libplacebo for macOS textures.** VideoToolbox frames are OpenGL *rectangle* textures.
  libplacebo's scalers called `textureSize()` on them, which GLSL doesn't allow, so the high-quality
  chroma upscaler failed to compile and quietly fell back. Fixed in
  [`isa-build/libplacebo-rect-texture-fix.patch`](isa-build/libplacebo-rect-texture-fix.patch).
- **Shader cache on disk.** Compiled GPU shaders and colour-management lookups are kept in
  `~/Library/Caches/com.isaplayer.app/`, so the first frames and the first full screen don't stutter
  while shaders compile.
- **Upstream fix for choppy full-screen animation** (IINA #6634), added on top of 1.5.1.
- **Hardware decoding everywhere.** Nothing in ISA Player inserts a CPU video filter.

---

## Subtitles

<img src="docs/images/subtitles.svg" alt="Subtitle size comparison">

| Setting | IINA default | ISA Player |
|---|---|---|
| Font | system default | Helvetica Neue |
| Size | 55 | **36**, about 5% of window height |
| Outline | 3 | 1.6 |
| Shadow | 0 | 0.6 |
| Bottom margin | 22 | 30 |
| Scale with window | yes | yes |
| Drawn | on top of the video | **blended into the video frame** (`blend-subtitles=yes`) |
| Position | in the black bar | **bottom of the visible picture**, like VLC |

mpv measures subtitle size against a 720-pixel-tall reference and scales it with the window
(`sub-scale-by-window`). Size 36 therefore means about 5% of the window height, whether that's a
MacBook window or a 6K monitor in full screen. Size and font can still be changed in
**Settings → Subtitles**.

### Why subtitles are blended into the picture

The gpu-next renderer's separate subtitle-overlay path in libmpv is brand new (mpv master,
November 2026). In ISA Player it showed subtitles late, not at all, or with letters from two lines
mixed together. Blending subtitles into the video frame, the way VLC and most players do, makes them
part of the frame, so they can never be out of step with it.

### Subtitles with black bars removed

```mermaid
flowchart LR
    subgraph BEFORE["Before the fix"]
        A1["16:9 file with built-in bars<br/>subtitle at the frame bottom<br/>(inside the bar)"] --> B1["B: video-crop cuts the bars"] --> C1["subtitle placed in the<br/>cut-away area → invisible"]
    end
    subgraph AFTER["After the fix"]
        A2["same file"] --> B2["B: video-crop cuts the bars"] --> C2["subtitle placed at the bottom<br/>of the visible picture"]
    end
    style C1 fill:#5a1f5a,color:#fff
    style C2 fill:#1f5a3a,color:#fff
```

Many web releases (Hridayapoorvam, The Raja Saab, Son of Sardaar 2) are 16:9 files with the black bars
built into the picture; others (Dhurandhar) are stored without bars. mpv positioned blended subtitles
against the whole source frame, so on files with built-in bars the subtitle landed in the bar that
black bar removal crops away. [`isa-build/mpv-subtitle-crop-fix.patch`](isa-build/mpv-subtitle-crop-fix.patch)
makes mpv lay subtitles out inside the visible picture instead. When bars are removed while paused,
ISA Player re-draws the current frame (a zero-length exact seek) so the subtitle moves at once.

**No flicker when the line changes.** mpv's new renderer uploaded the subtitle picture to the graphics
card in a way that, on macOS, only becomes visible one frame late. So for one frame at every line change
the new line was drawn with the old line's letters (a quick smear), on every video.
[`isa-build/mpv-subtitle-upload-fix.patch`](isa-build/mpv-subtitle-upload-fix.patch) uploads the
subtitle picture directly, once per subtitle change, and shares it between video frames. ISA Player
also turns on mpv's `sub-fix-timing`, which closes the one-frame holes many subtitle files leave
between two lines. Measured on a 1080p TV episode: 47 bad frames in 170 seconds before, 0 after; the
same on 4K 60 and Dolby Vision clips, with 0 dropped frames. Changing the subtitle style, also while
paused, now redraws every step cleanly.

---

## Online subtitle search

```mermaid
sequenceDiagram
    actor You
    participant P as ISA Player
    participant O as OpenSubtitles.com
    You->>P: Subtitle button → Search Subtitles Online…
    P->>P: Hash the file (first and last 64 KB + size)<br/>and clean up the file name
    P->>O: Search: hash + name + your languages
    O-->>P: Matching subtitles (exact hash matches first)
    P->>You: List shown inside the player
    You->>P: Pick one → Download
    P->>O: Download link (uses your daily quota)
    O-->>P: .srt file
    P->>P: Save to a temp folder and load it (sub-add)
    P-->>You: Plays with the new subtitles
```

- The search language defaults to **English**. Change it in Settings → Subtitles; several languages
  can be set, separated by commas.
- Signing in to an OpenSubtitles account (Settings → Subtitles) raises the daily download limit.
- **Save Downloaded Subtitle** in the Subtitles menu lets you keep a downloaded file permanently.

---

## English subtitles for any video

### Subtitlecat

```mermaid
flowchart LR
    F["bkd-322-4k.mp4"] --> Q["code from the file name:<br/>BKD-322"]
    Q --> S["subtitlecat.com search<br/>(fuzzy: also BKD-194, BKD-117…)"]
    S --> M["keep only BKD-322<br/>(BKD-322un, BKD-322-C… are the same video)"]
    M --> E["result page → English .srt"]
    E --> L["saved to the cache, added as<br/>'English (Subtitlecat)' and selected"]
```

- One match loads at once; several open a small sheet: pick one, or **Load All** to add every
  match as its own track and switch between them with **V**.
- If a result has no English file, its original (e.g. Chinese) file is translated to English on
  this Mac with Apple Translation.
- The site has no API, so ISA Player reads its pages. If subtitlecat.com is redesigned, the
  patterns in `iina/ISASubtitleCat.swift` need an update.

### Generate English subtitles (Apple, on device)

Subtitles → **Generate English Subtitles → Apple (fast)** (macOS 26.4+). ISA Player reads the audio
track with FFmpeg, feeds it to Apple's `SpeechTranscriber` (Japanese) and translates each sentence
with Apple Translation. It works through the whole video in the background – a 5-minute clip took
about 16 s – while a pill at the top shows progress; lines appear as they are ready. The finished
track is cached per video, so reopening or seeking is instant. "Start Automatically for Japanese
Audio" in the same menu does this whenever such a file opens.

### Where subtitles are kept

Generated and Subtitlecat subtitles live in `~/Library/Caches/com.isaplayer.app/` (`auto-subtitles/`,
`subtitlecat/`) – never next to your videos. **Clear Saved Subtitles** (Subtitles menu, or the
captions icon in the menu bar) deletes them all; they can be generated or downloaded again.

---

## Subtitle style

Subtitle button → **Subtitle Style…** opens a floating panel beside the video:

- **Presets** modelled on Netflix, Prime Video, Apple TV+, YouTube and Disney+, plus Classic yellow
  and Large & easy to read. (The services' own fonts aren't on a Mac, so the closest installed ones
  are used.)
- **Font** list with popular subtitle fonts first, each shown in its own face, then every font.
- **Size, outline, shadow, opacity, position** sliders that snap to points, a text colour picker,
  bold, and a background box with its own colour and opacity.
- Every change is written to ISA Player's subtitle settings at once, so it is saved for every video.

While playing, changes show on the next frame. While paused, each slider point redraws the current
frame, and the subtitle blinks once per point – the engine's own redraw of a paused subtitle is
unreliable (see the skill's notes), so this is the clean option for now.

---

## Audio and subtitle track switching

The control bar defaults to **Audio · Subtitles · Black Bars · Playlist · Quick Settings**.

- **Audio button**: pop-up list of every audio track (language, codec, channels). Click one to switch.
- **Subtitle button**: embedded subtitle tracks, matching external `.srt`/`.ass` files next to the
  movie, and **Search Subtitles Online…** at the bottom.
- **A** goes to the next audio track and wraps around – it never turns audio off.
- **V** (or **S**) goes to the next subtitle track, then off, then the first again. It turns subtitles
  back on if they were hidden and shows the new line at once, even while paused. **Ctrl+V** hides or
  shows subtitles.

You can rearrange the buttons in Settings → UI (control bar toolbar).

---

## Keyboard shortcuts

| Key | Action |
|---|---|
| **B** | Remove / restore black bars |
| **A** | Next audio track (never off) |
| **V** / **S** | Next subtitle track, then off |
| Ctrl+V | Hide / show subtitles |
| ⌘D | Search subtitles online |
| Space | Play / pause |
| ← / → | Seek 5 s |
| ↑ / ↓ | Volume |
| F or Enter | Full screen |
| Z / X | Subtitle delay −/+ 0.5 s |

---

## Where the code lives

```
isa-player-mac
├── iina/                              App source (Swift/AppKit, from IINA)
│   ├── ISABlackBarDetector.h/.m       ★ Black bar detection with FFmpeg (luma scan of 9 frames)
│   ├── ISABlackBars.swift             ★ Bar removal, control-bar buttons, Video menu items,
│   │                                    audio track menu, per-file frame timing
│   ├── PlayerCore.swift               Per-window player; calls isaBlackBarsFileLoaded()
│   ├── MPVController.swift            libmpv setup (★ watch-later exclusions, shader cache)
│   ├── MainWindowController.swift     Window and control bar (★ new buttons wired here)
│   ├── Preference.swift               Defaults (★ subtitle style, control bar layout)
│   ├── OpenSubClient.swift, OpenSubSubtitle.swift   OpenSubtitles REST client
│   ├── ISASubtitleCat.swift           ★ Subtitlecat search, Load All, translation fallback
│   ├── ISAAutoSubtitles.swift         ★ Generate English subtitles: job, progress pill, cache, menus
│   ├── ISAAutoSubtitleEngine.swift    ★ Apple SpeechTranscriber + Translation engine
│   ├── ISAAudioExtractor.h/.m         ★ Audio track → 16 kHz mono for speech recognition (FFmpeg)
│   ├── ISASubtitleStyle.swift         ★ Subtitle Style panel and presets
│   ├── ISASubtitleCache.swift         ★ Clear Saved Subtitles, menu bar icon
│   ├── ISAControlBar.swift            ★ The control bar, animated seek bar, panels' contents
│   ├── ISAMenuPanel.swift             ★ Dark panels for audio, subtitles, speed, settings
│   ├── ISAPreviews.swift              ★ Seek bar preview scheduling and disk cache
│   ├── ISAPreviewRenderer.swift       ★ Second small mpv engine that renders preview pictures
│   ├── ISATrackDefaults.swift         ★ Subtitles off, English → Telugu → Hindi audio
│   ├── ISAStreamBoost.swift           ★ Bigger buffer and read-ahead for network drives
│   ├── iina.icon/                     ★ App icon (Icon Composer layers)
│   └── config/iina-default-input.conf ★ A / V / S / B shortcuts
├── deps/include/mpv/                  ★ libmpv headers from mpv master
├── deps/lib/                          Libraries (not in git; created by isa-build/setup.sh)
├── isa-build/
│   ├── setup.sh                       ★ One-time setup: IINA libraries + engine
│   ├── build-engine.sh                ★ Builds libmpv + libplacebo from source
│   ├── build.sh                       ★ Builds (and optionally installs) the app
│   ├── iina-dylibs.sha256             ★ Fingerprints of the tested IINA library set
│   ├── MPV_COMMIT                     ★ mpv commit the engine is built from
│   ├── libplacebo-rect-texture-fix.patch
│   ├── mpv-subtitle-crop-fix.patch    ★ Subtitles stay visible when the video is cropped
│   ├── mpv-subtitle-upload-fix.patch  ★ No subtitle flicker when the line changes
│   └── tools/                         ★ perftest.sh, subtest.sh, bbtest.sh, ipc.py, pause_on_sub.py, winid.swift,
│                                        stylecap.py, keytest.py, dragrec.py + winrec.swift (window recording),
│                                        uitest.sh, streamtest.py, zoomprobe.py, zoomtrace.py, zoomrec.swift,
│                                        subflicker.py (subtitle flicker check)
├── isa-lab/bakeoff/                   ★ Speech engine comparison (WhisperKit vs Apple) used to pick Apple
├── .claude/skills/isa-player/         ★ Detailed internals guide for Claude sessions
└── docs/images/                       README drawings
```

★ = added or changed by ISA Player.

---

## Building

Requirements: Apple Silicon Mac and a recent Xcode (built and tested with Xcode 27.2).

```bash
git clone https://github.com/shashankkongara/isa-player-mac.git
```

```bash
cd isa-player-mac
```

```bash
zsh isa-build/setup.sh
```

```bash
zsh isa-build/build.sh --install
```

Make ISA Player the default app for every video type it plays (MKV, MP4, MOV, AVI, WMV, WebM,
TS/M2TS, FLV, VOB, RMVB … 37 types; audio files keep their app). `--check` lists the current defaults.

```bash
swift isa-build/tools/setdefault.swift
```

```mermaid
flowchart LR
    S["setup.sh"] --> D["IINA's download script<br/>FFmpeg, libass … (42 dylibs)<br/>+ yt-dlp, plugins"]
    D --> V{"Matches<br/>iina-dylibs.sha256?"}
    V -- "no" --> X["Stop and explain"]
    V -- "yes" --> K{"Engine cached?"}
    K -- "yes" --> L["Copy from<br/>~/Library/Caches"]
    K -- "no" --> E["build-engine.sh<br/>libplacebo + libmpv<br/>from source (~5 min)"]
    L --> B
    E --> B["build.sh<br/>xcodebuild → ISA Player.app"]
```

- The repository holds only source and text; no compiled files. `setup.sh` downloads IINA's prebuilt
  libraries, verifies them, and builds the engine from source with pinned, checksummed sources.
- Build output goes to `build.noindex/`; the `.noindex` name keeps Spotlight from listing the build
  copy next to the installed app. `--install` doesn't quit an open ISA Player; the new version starts
  the next time it's opened.
- The app is ad-hoc signed for your own Mac and builds for arm64 only.
- ISA Player uses its own bundle id (`com.isaplayer.app`) and settings, so it installs alongside IINA
  without touching it. IINA's auto-updater is disabled.

---

## Testing tools

```bash
zsh isa-build/tools/perftest.sh /path/to/movie.mkv 30
```

Reports dropped frames on entering full screen and during 30 s of playback, plus decoder drops,
hardware decoding status and shader compile errors.

```bash
python3 isa-build/tools/ipc.py '["get_property","video-crop"]' '["get_property","frame-drop-count"]'
```

Works with any ISA Player started with `--mpv-input-ipc-server=/tmp/isa.sock`.

```bash
zsh isa-build/tools/subtest.sh /path/to/movie.mkv 1800 /tmp/movie 3840x1598+0+280
```

Opens a separate copy of the built app full screen, applies the crop and zoom that pressing B applies,
pauses on the next subtitle line and captures the window (paused and playing) for checking.
```bash
zsh isa-build/tools/uitest.sh /path/to/movie.mkv
```

Starts the built copy muted in the background, next to any open ISA Player, so the control bar can be
driven without the mouse (`python3 isa-build/tools/ipc.py /tmp/isat.sock '["script-message","isa-ui","hover","0.4"]'`).
`streamtest.py` measures stalls and seek times on network files; `zoomprobe.py` checks every frame of
the black bar zoom as drawn, `zoomrec.swift` as it reaches the screen.

The test tools only ever close that test copy, never the ISA Player you're watching in.

---

## Credits and license

ISA Player is a modified version of [IINA](https://github.com/iina/iina) by Collider LI and the IINA
contributors, and is distributed under the same license, the **GNU General Public License v3**
([LICENSE](LICENSE)). It builds on [mpv](https://mpv.io), [libplacebo](https://code.videolan.org/videolan/libplacebo),
[FFmpeg](https://ffmpeg.org) and [libass](https://github.com/libass/libass). The built-in assistant, Isa,
can look up titles, plots and cast with [TMDB](https://www.themoviedb.org): this product uses the TMDB
API but is not endorsed or certified by TMDB. The git history keeps
IINA's full history, with ISA Player's changes on top.
