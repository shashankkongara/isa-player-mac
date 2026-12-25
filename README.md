<p align="center">
  <img src="docs/images/icon.svg" width="160" alt="ISA Player icon">
</p>

<h1 align="center">ISA Player</h1>

<p align="center">
  A personal macOS video player for big 4K movies: Dolby Vision, HDR, smooth 60 fps,<br>
  one-key Fill screen (the picture zooms to cover the screen, black bars and all), quick track switching and in-player subtitle search.
</p>

<p align="center">
  Engine: <a href="https://github.com/mpv-player/mpv">mpv</a> (master) + <a href="https://code.videolan.org/videolan/libplacebo">libplacebo</a> 7.387 + FFmpeg 9 · Apple Silicon
</p>

---

## Contents

1. [What it does](#what-it-does)
2. [How the player is built](#how-the-player-is-built)
3. [The life of a frame](#the-life-of-a-frame)
4. [Dolby Vision](#dolby-vision)
5. [Fill screen](#fill-screen)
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
| **Fill screen** | Press **B**, click the Fill screen button, or **Video → Fill Screen**. The picture grows from the centre until it covers whichever screen (or window) it is on, laptop or monitor, and stops exactly there. |
| **Playback bar, four layouts** | Info bar (default), slim pill, labelled panel or grouped capsules. Each layout keeps its own colour, theme, strength, glow, sizes and choice and order of buttons: Settings → Playback Bar, with a live picture of every change. Drag the buttons into any order, pick any colour on a colour wheel (the second colour follows by a rule you choose), keep your own mixes, style the buttons (background and its strength, outline, icon and text colours, font, thickness, sizes) all together or one by one, and set how the bar behaves (hide delay, skip length, time shown, preview size, subtitles above the bar, names when pointing at a button). Buttons that are on light up in the bar's colour, play and pause send a wave of light through the button, and a skip makes the seek bar's dot leap that way. Audio, subtitles, speed and quick settings open dark panels; right-click the bar for the quick settings. Subtitles move above the bar while it shows. |
| **Favorite scenes** | Mark the scenes you love while you watch: click the star where one starts and again where it ends, or press `[` and `]`, or `K` for the last 60 seconds. With the mouse, right-click the seek bar at the spot. A small mark shows where the scene starts, a second one where it ends; a moment after saving the seek bar is clean again. The marks take the bar's colour, and each character theme has its own. All scenes show on the seek bar while the list is open, or for the rest of the film if you switch that on there. The list (`⌥K`, or a right click on the star) plays, renames, adjusts and deletes them, with undo. They are kept on the Mac, never on the drive the film is on, in one small file per video (Show in Finder in the list) that survives moving the film. Every key can be changed in Quick settings. |
| **Character themes** | Ghost Rider (fire and chains), Doom (green sorcery and iron) or Iron Man (red and gold armour, arc light) for all four playback bar layouts, with 12 to 14 button effects each, timeline and volume effects, and dials for each control: Settings → Character Themes. Switch themes from the bar's quick settings (or right-click the bar), the menu ISA Player → Character Theme, or with ⌥⌘T. Settings, side panels, lists, menus and the other windows take on the same look. Reduce motion keeps it calm. |
| **App icon** | Settings → App Icon: nine Gems (the first one is the app's own icon) and nine Eclipses. A click changes the icon in the Dock and Finder. **Make it your own** below them changes the chosen one: colour, background, glow, light, size and tilt, and six animations for the Dock (breathing glow, circling light, shine, sparkles, colour cycle, sway). Each icon keeps its own changes, and one button brings the original back. Animations run while ISA Player is open. |
| **Smooth full screen** | The window glides to full screen and back as one finished picture while the film keeps playing, and the button turns from Full screen into Exit on the way. |
| **Centre buttons** | Three large see-through round buttons in the middle of the picture (back 15 s, play / pause, forward 15 s) that fade in and out with the control bar. Off by default; turn them on per layout in Settings → Playback Bar. Settings panel → Centre buttons: skip length (5, 10, 15, 30 or 60 s, also used by the bar), size (small, medium, large) and background darkness (0 % = icons only). |
| **Seek bar previews** | Hover the seek bar to see a large picture of that moment (Dolby Vision and HDR look right). A click glides the knob to the spot; clicking a previewed spot lands on exactly that frame. |
| **Smooth zoom** | Fill screen zooms in and out in half a second at the screen's own refresh rate, with no flicker or black frame, even while a 24 fps film plays. A press while it moves turns it around. **+** / **−**, the mouse wheel over the Fill screen button or the Zoom slider in Settings zoom anywhere from 1× to 4×, and subtitles keep their size. |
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

<img src="docs/images/player-window.svg" alt="Player window before and after Fill screen">

---

## How the player is built

ISA Player is a Swift/AppKit app that drives **libmpv**, mpv's embeddable
engine. libmpv uses **FFmpeg** to read and decode files and **libplacebo** to turn decoded frames into
the final picture on the GPU. ISA Player builds its own libmpv and libplacebo, and every library under
them, from source (see [Building](#building)). No prebuilt library is downloaded.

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

<sub>Highlighted boxes are what ISA Player changed or added compared to the player code it started from.</sub>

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
    D --> H["Subtitles blended into the frame<br/>(libass, kept on screen when filled)"]
    H --> F["Scale to window<br/>+ video-zoom / pan (Fill screen)"]
    F --> G["Tone map / gamut map<br/>to this display (EDR or SDR)"]
    G --> I["CAOpenGLLayer<br/>on screen"]
```

- **Decoding stays on the GPU.** Frames come out of VideoToolbox as GPU textures and are never copied
  back to the CPU, which is why 4K HEVC at 60 fps costs so little.
- **Every ISA Player feature works inside this pipeline**, after decoding. Zooming and subtitle
  sizing are mpv render settings, so none of them turns hardware decoding off. (The upstream Crop
  menu inserts an FFmpeg video filter instead, which needs hardware decoding off.)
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
    subgraph OLD["ISA Player v1"]
        A1["DV profile 5 frame"] --> B1["libmpv 0.41<br/>render API = old 'gpu' renderer"] --> C1["RPU ignored<br/>violet picture"]
    end
    subgraph NEW["ISA Player now"]
        A2["DV profile 5 frame"] --> B2["libmpv (mpv master)<br/>render API = 'gpu-next'"] --> P2["libplacebo applies RPU<br/>per frame"] --> C2["Correct colours"]
    end
    style C1 fill:#5a1f5a,color:#fff
    style C2 fill:#1f5a3a,color:#fff
```

### What changed

- The prebuilt libmpv (mpv 0.41) that v1 used only offers the old `gpu` renderer through the API
  that embedding apps use. That renderer has no Dolby Vision reshaping.
- Recent mpv lets embedding apps use **gpu-next**, the libplacebo renderer that applies Dolby Vision
  reshaping. ISA Player builds libmpv from mpv master (commit in
  [`isa-build/MPV_COMMIT`](isa-build/MPV_COMMIT)) plus libplacebo 7.387, so it uses gpu-next
  automatically.
- FFmpeg 9.0.1 and the other libraries are built from source first
  ([`isa-build/build-libs.sh`](isa-build/build-libs.sh)), and libmpv and libplacebo are built on top of
  them ([`isa-build/build-engine.sh`](isa-build/build-engine.sh)), so all the versions always match.

Hardware decoding stays on: VideoToolbox decodes the frame, and libplacebo does the reshaping on the GPU.

---

## Fill screen

Press **B** and the picture grows smoothly from the centre until it covers the whole screen it is on
(laptop, monitor, or the window), and stops exactly there: on one side it just touches the edge, on
the other a little goes past. Press B again and it shrinks back the same way.

Nothing is cut off the file. Many films carry black bars inside the picture (a 2.39:1 film stored in a
16:9 frame); the zoom simply pushes them off the screen. To fill with the real picture rather than the
bars, ISA Player measures where the picture is.

### Finding the picture

<img src="docs/images/detector.svg" alt="How the detector reads a frame">

`ISABlackBarDetector` opens the file with FFmpeg on a background thread, decodes **9 frames** spread
across 10%–90% of the movie, and scans each frame's brightness (luma) inward from all four edges; the
picture is the largest area seen across them, so real picture is never pushed off (a full-frame title or
"Subscribe" card at the very start or end doesn't count). The check runs **in
the background 2 s after a file opens** (low priority, two decoding threads, 0 dropped frames measured
on 4K Dolby Vision) and the answer is kept on disk (`~/Library/Caches/com.isaplayer.app/blackbars-2.json`).
Pressed before it is known, B fills with the whole frame at once and, when the answer arrives, glides
once more to the right size.

### How it moves

```mermaid
flowchart TD
    K["Press B · click button · Video menu"] --> G["Target = the picture just covering the view<br/>zoom k = max(viewW / picW, viewH / picH) of the fitted size<br/>centred on the picture"]
    G --> L["The video layer's transform moves the picture<br/>every screen refresh, ~0.5 s, eased"]
    L --> R["At rest: mpv video-zoom / video-pan take over<br/>on the same drawn frame as the transform resets"]
```

- **Any screen.** The target is worked out from the view it is on now; going full screen, resizing the
  window or moving to another display recomputes it at once.
- **It follows the playlist.** Once on, the next files fill too, each at its own size.
- **Subtitles stay as they are.** At any zoom, and all through the move, subtitles keep the size and
  place they have normally.
- **Zoom as much as you like.** **+** and **−** zoom in and out (change the keys in Settings →
  Picture), scroll the mouse wheel or trackpad over the Fill screen button, or drag the Zoom slider in
  Settings. Up to 4×, always centred; it stops at Fill screen on the way.
- **Files open as they are.** Nothing zooms on its own when a file opens; *Fill Screen Automatically*
  (Settings panel) is off unless you turn it on.
- **Never saved by "resume".** Zoom, pan and the subtitle correction are excluded from mpv's
  watch-later state, so a resumed file never opens oddly zoomed.

---

## Smooth 4K and 60 fps playback

| Measured on an M5 Pro, full screen on a 6K display | Dropped frames entering full screen | Dropped frames during playback |
|---|---|---|
| 4K 60 fps HEVC 10-bit, 80 Mbps | 0 | 0 |
| 4K 24 fps Dolby Vision profile 5 movie | 0 | 0 |
| 8K 60 fps AV1, on the laptop's own screen | 3 | 0 |

```mermaid
flowchart LR
    F["File opens"] --> R{"Frame rate"}
    R -- "> 40 fps<br/>(50 / 60)" --> DR["video-sync = display-resample<br/>frames locked to display refresh"]
    R -- "≤ 40 fps<br/>(24 / 25 / 30)" --> AU["video-sync = audio<br/>frames follow the audio clock"]
```

- **Decoding ahead above 4K** (`isaTuneDecodeAhead` in `MPVController.swift`). An 8K frame takes the hardware
  decoder nearly as long as it is shown at 60 fps, so 8 decoded frames are kept ready. Off up to 4K.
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
- **Fix for choppy full-screen animation.**
- **Hardware decoding everywhere.** Nothing in ISA Player inserts a CPU video filter.

---

## Subtitles

<img src="docs/images/subtitles.svg" alt="Subtitle size comparison">

| Setting | Original default | ISA Player |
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

### Subtitles on films with built-in bars, and when zoomed

Many web releases (Hridayapoorvam, The Raja Saab) are 16:9 files with the black bars built into the
picture. mpv positioned blended subtitles against the whole source frame, so they could land in a bar
that isn't on screen. [`isa-build/mpv-subtitle-crop-fix.patch`](isa-build/mpv-subtitle-crop-fix.patch)
makes mpv lay subtitles out inside the visible picture instead. With Fill screen or any zoom, ISA Player
sets the subtitle size and position for each step of the zoom, so they keep the size and place they have
normally all the way through. When the zoom changes while paused, the current frame is re-drawn (a
zero-length exact seek) so the subtitle moves at once.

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
  patterns in `ISAPlayer/ISASubtitleCat.swift` need an update.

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

Every layout of the playback bar has an Audio and a Subtitles button.

- **Audio button**: pop-up list of every audio track (language, codec, channels). Click one to switch.
- **Subtitle button**: embedded subtitle tracks, matching external `.srt`/`.ass` files next to the
  movie, and **Search Subtitles Online…** at the bottom.
- **A** goes to the next audio track and wraps around – it never turns audio off.
- **V** (or **S**) goes to the next subtitle track, then off, then the first again. It turns subtitles
  back on if they were hidden and shows the new line at once, even while paused. **Ctrl+V** hides or
  shows subtitles.

Drag the buttons into any order, or to Hidden, in Settings → Playback Bar.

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
| **[** / **]** | Start / end a favorite scene (or click the star) |
| **K** | Mark the last 60 seconds as a scene |
| ⌥[ / ⌥] | Previous / next scene |
| ⌥K | List of scenes |
| Z / X | Subtitle delay −/+ 0.5 s |

---

## Where the code lives

```
isa-player-mac
├── ISAPlayer/                              App source (Swift/AppKit)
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
│   ├── ISAControlBar.swift            ★ Connects the playback bar to the player, panels' contents
│   ├── ISABarDesign.swift             ★ The four layouts and their saved look
│   ├── ISABarFace.swift               ★ Draws a layout (also the pictures in Settings)
│   ├── ISABarParts.swift              ★ Icons, buttons, surfaces, name tags
│   ├── ISABarSlider.swift             ★ Animated seek and volume bars
│   ├── ISABarInfo.swift               ★ Title, season line and 4K / Dolby Vision / 5.1 badges
│   ├── SettingsPageBar.swift          ★ Settings → Playback Bar
│   ├── SettingsBarButtons.swift       ★ Its drag-and-drop button trays
│   ├── SettingsBarColor.swift         ★ Its colour wheel
│   ├── ISATheme*.swift                ★ Character themes: saved looks, effects, drawing, their Settings page
│   ├── ISASkin.swift                  ★ One look for controls, lists and menus in every window
│   ├── ISASnaps.swift                 ★ Test tool: pictures of every page and window without opening one
│   ├── ISAMenuPanel.swift             ★ Dark panels for audio, subtitles, speed, settings
│   ├── ISAPreviews.swift              ★ Seek bar preview scheduling and disk cache
│   ├── ISAPreviewRenderer.swift       ★ Second small mpv engine that renders preview pictures
│   ├── ISATrackDefaults.swift         ★ Subtitles off, English → Telugu → Hindi audio
│   ├── ISASceneStore.swift            ★ Favorite scenes: the files, one per video
│   ├── ISAFavoriteScenes.swift        ★ Favorite scenes: marking, keys, menu
│   ├── ISASceneArt.swift              ★ Favorite scenes: the start and end marks, one design per theme
│   ├── ISAStreamBoost.swift           ★ Bigger buffer and read-ahead for network drives
│   ├── ISAPlayer.icon/                     ★ App icon (Icon Composer layers)
│   ├── AppIcons/                           ★ The 18 icons of Settings → App Icon, made by isa-lab/app-icons/make.py
│   ├── ISAAppIcon.swift                    ★ Draws and sets the chosen icon (page: SettingsPageIcon.swift)
│   ├── ISAIconArt.swift                    ★ The user's own colours, light and moves for an icon
│   ├── ISAIconMotion.swift                 ★ Animates the icon in the Dock
│   └── config/default-input.conf ★ A / V / S / B shortcuts
├── deps/include/mpv/                  ★ libmpv headers from mpv master
├── deps/lib/                          Libraries (not in git; created by isa-build/setup.sh)
├── isa-build/
│   ├── setup.sh                       ★ One-time setup: runs the next three, or reuses a finished set
│   ├── build-libs.sh                  ★ Builds FFmpeg, libass, dav1d … from source (28 projects)
│   ├── build-engine.sh                ★ Builds libmpv + libplacebo on top, fills deps/lib
│   ├── download-extras.sh             ★ yt-dlp and the bundled plugins
│   ├── common.sh                      ★ Shared by the build scripts: tools, downloads, compiler flags
│   ├── build.sh                       ★ Builds (and optionally installs) the app
│   ├── MPV_COMMIT                     ★ mpv commit the engine is built from
│   ├── ffmpeg-metal-source.patch      ★ Builds without Xcode's separate Metal compiler
│   ├── libplacebo-rect-texture-fix.patch
│   ├── mpv-subtitle-crop-fix.patch    ★ Subtitles laid out in the visible picture
│   ├── mpv-subtitle-upload-fix.patch  ★ No subtitle flicker when the line changes
│   └── tools/                         ★ perftest.sh, subtest.sh, bbtest.sh, ipc.py, pause_on_sub.py, winid.swift,
│                                        stylecap.py, keytest.py, dragrec.py + winrec.swift (window recording),
│                                        uitest.sh, streamtest.py, zoomprobe.py, zoomtrace.py, zoomrec.swift, subzoomrec.swift,
│                                        subflicker.py (subtitle flicker check)
├── isa-lab/bakeoff/                   ★ Speech engine comparison (WhisperKit vs Apple) used to pick Apple
├── isa-lab/theme-studio/              ★ Where the character themes are designed, and the scripts that carry them into the app
├── .claude/skills/isa-player/         ★ Detailed internals guide for Claude sessions
├── .claude/skills/isa-player-themes/  ★ How the character themes were researched, designed and built in; enough to start again
└── docs/images/                       README drawings
```

★ = added or changed by ISA Player.

---

## Building

Requirements: Apple Silicon Mac, a recent Xcode (built and tested with Xcode 27.3) and `python3`. No
Homebrew. The first setup takes about 4 minutes on an M5 Pro.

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
    S["setup.sh"] --> K{"This version<br/>in ~/Library/Caches?"}
    K -- "yes" --> L["Copy the 44 libraries"]
    K -- "no" --> D["build-libs.sh<br/>FFmpeg, libass, dav1d …<br/>from source (~3 min)"]
    D --> E["build-engine.sh<br/>libplacebo + libmpv<br/>from source (~1 min)"]
    L --> P["download-extras.sh<br/>yt-dlp, plugins"]
    E --> P
    P --> B["build.sh<br/>xcodebuild → ISA Player.app"]
```

- The repository holds only source and text; no compiled files. Every library is built from a fixed
  release of its source code, checked against a checksum, so nothing changes when a server does.
- Build output goes to `build.noindex/`; the `.noindex` name keeps Spotlight from listing the build
  copy next to the installed app. `--install` doesn't quit an open ISA Player; the new version starts
  the next time it's opened.
- The app is ad-hoc signed for your own Mac and builds for arm64 only.
- ISA Player uses its own bundle id (`com.isaplayer.app`) and settings. It has no auto-updater: new
  versions come from building this repo.

---

## Testing tools

```bash
zsh isa-build/tools/perftest.sh /path/to/movie.mkv 30
```

Reports dropped frames on entering full screen and during 30 s of playback, plus decoder drops,
hardware decoding status and shader compile errors.

```bash
python3 isa-build/tools/ipc.py '["get_property","video-zoom"]' '["get_property","frame-drop-count"]'
```

Works with any ISA Player started with `--mpv-input-ipc-server=/tmp/isa.sock`.

```bash
zsh isa-build/tools/zoomsuite.sh /path/to/movie.mkv full NO 4 play 700
```

Opens a test copy full screen (it takes the screen over), presses B four times while playing and
records the display: one smooth move per press, no black frame, nothing left over.

```bash
zsh isa-build/tools/uitest.sh /path/to/movie.mkv
```

Starts a test copy muted in the background, next to any open ISA Player, so the control bar can be
driven without the mouse (`python3 isa-build/tools/ipc.py /tmp/isat.sock '["script-message","isa-ui","hover","0.4"]'`).
`streamtest.py` measures stalls and seek times on network files; `zoomprobe.py` checks every frame of
the zoom as drawn, `zoomrec.swift` as it reaches the screen.
`subzoomrec.swift` records the subtitle line's box on every screen frame during a zoom, to check
subtitles keep their size.

The test tools only ever close that test copy, never the ISA Player you're watching in.

---

## Credits and license

It builds on [mpv](https://mpv.io), [libplacebo](https://code.videolan.org/videolan/libplacebo),
[FFmpeg](https://ffmpeg.org) and [libass](https://github.com/libass/libass). The built-in assistant, Isa,
can look up titles, plots and cast with [TMDB](https://www.themoviedb.org): this product uses the TMDB
API but is not endorsed or certified by TMDB.

Origin and licence: ISA Player's code started from [IINA](https://github.com/iina/iina) 1.5.1
(© Collider LI and contributors) and, like it, is distributed under the GNU General Public License v3
([LICENSE](LICENSE)).
