# ISA Player – acceptance list

Every feature, how it is checked, and the last result. Run it before installing a change that touches
playback, the control bar, Fill screen, subtitles, Isa or the app's names. A row only counts with an
observed result (a property read, a screenshot, a recording or a suite's PASS line), never "should work".

Tools (all in `isa-build/tools/`, all drive a **test copy**, never the open player). The test copy is built
with `ISA_DERIVED=build-test.noindex zsh isa-build/build.sh` and gets its own bundle id
`com.isaplayer.app.test`: its own settings, caches, history and Keychain items. Every tool refuses to run a
copy with the real id, so tests can never change his preferences (on 14 Dec a settings test turned his
"Keep the whole picture" on, and B stopped filling the screen).

| Tool | Covers |
|---|---|
| `regress.py <out> <video>…` | opening, hwdec, audio/subtitle defaults, 15 s without drops, colours, seek, Space/arrows/volume/A/V/S, centre buttons, panels, speed, seek bar preview, B on/off with the crop on the picture, bars after seek, window title |
| `zoomsuite.sh <video> fixed\|window\|full YES\|NO <n> [play\|pause]` | Fill screen, recorded frame by frame from the display: black frames, jumps back, a second move, never a crop, no black left when filled |
| `perftest.sh <video> 40` | real full screen: dropped frames, decoder drops, shader errors |
| `subcheck.py <out> <japanese clip> <film with subs>` | Subtitlecat search (exact code only) and load all, on-device English subtitles, style preset, Clear Saved Subtitles (puts his files back), embedded subtitles with V |
| `subtest.sh`, `subflicker.py` | subtitles with bars removed, subtitle flicker |
| `titletest.py` | titles follow the file, one window per file |
| `round5test.py`, `round6test.py`, `agenttest.py`, `isa-assistant selftest` | Isa: chats, history, voice, tools, providers (stub servers) |
| `barperf.py [full] [s] [layout…]` | dropped frames with the playback bar up, and coming and going over subtitles, per layout |
| `themeperf.py <socket> [full] [s] [theme:layout…]` | dropped frames with the character themes firing effects |
| `brandscan.sh` | no upstream name in any text a user can read |
| `zoommoves.py <r.txt>` | separate moves of the picture edges in a zoomrec recording (a second zoom shows as a second move) |
| `unregister.sh <app>\|--all` | keeps build/test copies out of Finder's Open With; build.sh, uitest.sh --quit, perftest.sh and subtest.sh call it |

## Results

The table below is filled in by the latest full pass (date at the top of each section).

### 24 Dec 2026 – 8K at 60 a second plays without drops (test copy, then installed)

`isaTuneDecodeAhead`: 8 decoded frames kept ready, only for video larger than 4K. The LG was not connected.

| Check | Result | How |
|---|---|---|
| Two 8K AV1 60 fps songs, laptop full screen, 10 to 12 s each, one also with Fill screen on | pass, 0 drops in 3 runs | was about 16 a second; 3 drops while entering full screen |
| 4K AV1 60 fps (portrait), laptop full screen, 6 s | pass, 0 drops, decoding ahead off | opened after an 8K file |
| 8K, 4K60, 8K, 4K film one after the other | pass, on only for 8K | `vd-queue-enable` |
| Seeks in the 8K song, exact and to key frames | same time with and without | exact ones take up to 3.5 s either way: few key frames |
| `regress.py` on the 8K song and Melbourne Mates 4K | 39 passed, 3 failed | the title check twice (window on another Space); "seek and keep playing" waits 2 s for a 3 s exact seek, same without the change |
| LG full screen, ISA Mount films, Dolby Vision | not run | decoding ahead stays off for them |

### 24 Dec 2026 – Fill screen on videos that end with a full-frame card (test copy, then installed)

Only the black bar check changed (`filmSamples`); playback code is the same. The LG was not connected.

| Check | Result | How |
|---|---|---|
| Kanureppala Kaalam 8K AV1 60 fps (bars, "Subscribe" card at the end) | pass, picture 7680x3324+0+496; was "no bars" | `bbtest.sh`, old and new detector |
| Other videos on the laptop, old against new detector | same answer for all | `bbtest.sh` |
| Cards at the start and end, IMAX scenes in the middle, a long card, dark frames, few samples | pass, 8 of 8 | `filmSamples` called with made-up bars |
| B, 6 "+", 6 "-", wheel both ways on that song, window | pass, stops at Fill (1.30x) on the way | `isa-ui zoominfo` |
| B on that song, laptop full screen | pass, 2 of 2, no black left | `zoomsuite.sh full` |
| `regress.py` on that song and Melbourne Mates 4K | 39 passed, 3 failed | the title check twice (window on another Space, as on 22 Dec); drops on the 8K song, next row |
| 8K AV1 60 fps, laptop full screen | **fail**, fixed the same day (above): about 16 drops a second, zoomed or not | GPU 7 ms a frame, 0 decoder drops, the display measured at 80 to 88 Hz. With `video-sync=audio`: 8 and 9 drops in 7 s. The version before was not measured |
| LG full screen, ISA Mount films, Dolby Vision | not run | |

### 23 Dec 2026 – favorite scenes and Iron Man become part of the main app (test copy of the same source, then installed)

| Check | Result | How |
|---|---|---|
| 4K DV P5 and 4K HEVC from ISA Mount, window, default bar and Iron Man, plain and while marking | pass, 0 drops in 8 runs of 30 s | frame-drop-count |
| 4K at 60 a second, window: Iron Man in 2 layouts, Ghost Rider, default bar | pass, 0 drops once playing | 49 while the film opened; about 70 on 20 Dec |
| RajaSaab 4K DV, window: Iron Man in 4 layouts, Ghost Rider, Doom | pass, 0 drops once playing | drops in the first 4 s: 7 and 32, the installed app 24 and 32 |
| Star left and right click, `[` `]` `K`, Option keys, held key, changed and reset key, typing a name, Return, Esc | pass, 22/0 | |
| Settings > Character Themes with all four choices | pass | |
| Less motion | pass | the player's own switches; the Mac's Reduce Motion setting not tried |
| Show in Finder | shown only when the film has a scene file | not clicked |
| `regress.py` | 43 passed, 2 failed | B on a 16:9 film (known); 2 drops in 15 s of RajaSaab, then 0 in two more runs, as in the installed app |
| `scenestore`, `round6test.py`, `agenttest.py`, `brandscan.sh` | pass, 36/0, 19/0, 45/0, no new names | scenestore on the commit before the theme was added |
| 4K DV P5 from ISA Mount, full screen on the laptop and the LG, default bar and Iron Man, bar shown and while marking, 15 s each | pass, 0 drops in 8 runs | 0 to 11 while opening and entering full screen |
| 4K at 60 a second with Iron Man, full screen on the laptop and the LG, 15 s each | laptop 0 and 0, LG 1 and 0 | counted as a pass: 0 to 66 on record for this film on the LG before; 111 to 120 while opening, not compared with the version before |
| Marks and star in full screen, both displays | pass | screenshots; the end mark not caught in one |
| `titletest.py`, `subtest.sh`, `zoomsuite.sh` | pass, 0 failures, looked at, 4 of 4 | |
| `round5test.py` | not run | plays out loud |

### 23 Dec 2026 – favorite scenes (test copy, while it was in a separate Beta together with the Iron Man theme)

| Check | Result | How |
|---|---|---|
| `tools/scenestore` | pass, 36/0 | final version |
| Star, end before start, 0:00 and the very end, delete and undo, reopen | pass | `isa-scenes dump`, before the marks were made smaller |
| Hidden by default; both marks for 4 s; clean again; list and its switch | pass | dump and screenshots |
| Marks in 4 layouts and all looks | pass, 8 to 9 of 10 | independent review of screenshots; mark smaller than the knob |
| Scene file while the film's disk is ejected | pass | disk image: file unchanged, scenes back |
| Suits S04E06 on ISA Mount after a restart; S04E07 empty | pass | earlier version (3e5ef53) |
| Keys, held key, typing a name, changed key, same film?, moved copy, two windows, damaged file | pass | earlier version (3e5ef53); Return then Esc showed an old name, fixed, not retested; one damaged file was set aside only at the next opening, cause not found |
| Settings > Character Themes with 16 controls | pass | opened, all themes drawn |
| Sense and Sensibility 4K DV, window | pass, 0 drops in 4 runs of 30 s | main app 0 in 3 runs; earlier test versions 3 to 7 drops in 3 of 10 runs, with and without marking |
| `regress.py` on Suits and RajaSaab | 44 passed, 1 failed | B on a 16:9 film, known |
| `barperf.py`, `themeperf.py` on RajaSaab 4K DV, window | pass, 0 drops | before the marks were made smaller |
| `round6test.py`, `agenttest.py` | pass, 19/0 and 45/0 | stub servers |
| `subcheck.py` | 8 passed, 2 failed | the same two as on 22 Dec |
| `brandscan.sh` | pass | same 140 lines as the installed app |
| Full screen (laptop, LG), `titletest.py`, `round5test.py`, `zoomsuite.sh`, `subtest.sh` | not run | displays in use; see the merge |

### 22 Dec 2026 – app icons: 18 to choose from, customising, Dock animations (test copy)

| Check | Result | How |
|---|---|---|
| Each icon in the Dock and Finder; back after an update; the unchanged Gem leaves no custom icon | pass | screenshots, the `Icon\r` file; ~0.3 s per change |
| Settings page at 760, 1240 and 3000 px, no theme, Ghost Rider, Doom | pass | `ISASnaps` pictures looked at |
| 4K Dolby Vision and 4K60, window, animation always on, 40 s each; icon changed during a film; Ghost Rider on | pass, 0 drops once playing | frame-drop-count |
| Longest hold of the main thread | 35 to 55 ms, once per settled change | `isa-ui appiconreport`; was 2.3 s before `setIcon` moved to its own queue |
| regress.py | 21 passed, 2 failed, neither from this change | B on a 16:9 film (known); drops in the first 3 s of a 1080p clip in a window, the build before does the same (22 to 31, and 31 to 33 now) |
| titletest.py | titles right; "B via Open With, Isa open" fails with this clip | the build before fails it too, 2 of 2 |
| brandscan.sh | pass | no new names |
| Sense and Sensibility 4K DV P5 from ISA Mount, background window, animation always on, 40 s | pass, 0 dropped, 0 delayed | with other jobs running; longest Dock step 3.6 ms |
| 4K Dolby Vision, full screen on the LG and on the laptop; Sense and Sensibility from ISA Mount, full screen on the LG | pass, 0 drops | animation always on |
| Dock animation stops in full screen and goes on afterwards | pass | 0 Dock steps in full screen |
| Black bar zoom in full screen | pass, 3 of 3 | zoomsuite.sh |
| Real mouse clicks on the App Icon page | pass | a tile, two sliders, the background, two moves, Back to the original; each saved |
| BKD-322 4K60, full screen on the LG, while the Mac was busy with video encoding and app builds | not settled | animation on 17, 72, 343 drops; off 0 (quietest moment) and 66. Laptop, on: 3 |

The 4K60 runs followed the load of the Mac, not clearly the animation. The animation's timer still ticked in full screen then, without
drawing. After these runs it was changed to stop completely while a film is in full screen, so nothing of the icon runs there.
The user chose to skip a repeat of the 4K60 run on a quiet Mac.

With that change, in a window: 4K DV P5, 25 s, 0 drops, animation runs; with the unchanged Gem no timer runs. Going in and out of full
screen was not run again with it.

All of these runs used a test copy with freshly built engine libraries. The installed app keeps the libraries it had before, so the
drop counts were not measured on exactly the installed engine.

### 22 Dec 2026 – Iron Man theme, while it was in a separate Beta (test copy of the same source)

| Check | Result | How |
|---|---|---|
| Sense and Sensibility 4K DV P5 from ISA Mount, full screen on the LG (6016×3384), all four layouts | pass, 0 drops once playing | `themeperf.py`; theme 7 to 10 ms GPU |
| The same, full screen on the laptop, info, pill and capsules | pass, 0 drops | theme 5 to 5.5 ms GPU |
| 4K HEVC in a window, all four layouts, and switching themes | pass, 0 drops | theme 5 to 7.5 ms GPU |
| A click on the timeline there and back, full screen on the LG | pass: one glide each, no step the wrong way, no gap over 38 ms | `isa-ui themetrace` |
| Play and pause | the reactor powers up and down; gaps of 50 to 120 ms as the film stops, with Doom too | not from this theme, not looked into |
| Buttons, keys, seeking, tracks | 22 passed, 0 failed | `regress.py`, one 4K HEVC film without subtitles |
| Every effect at three moments, all layouts, six presets, every Settings page, window and side panel | looked at | `render.sh`, `ISA_SNAPS` |
| 4K at 60 a second with this theme | not run | |

### 22 Dec 2026 – the character themes become part of the main app (test copy of the same source, Ghost Rider on, then installed)

| Check | Result | How |
|---|---|---|
| titletest.py (two Suits episodes) | pass | 0 failures |
| agenttest.py, round6test.py | pass | 45/0, 19/0 |
| round5test.py | 25 passed, 2 failed, both pass or are explained on a second look | "Film turned down while Isa speaks" failed once, then passed 5 times in a row (cause of the one miss not found; that code is unchanged). The long dictation came through whole and was sent once; the recording made for this run is 33 s, not 41 |
| subcheck.py | 8 passed, 2 failed, both pass on their own | the preset it picks was already the saved one; Clear Saved Subtitles left 2 files while a job was running, 0 on its own (as on 20 Dec) |
| subtest.sh, Sense and Sensibility from ISA Mount, full screen on the LG | pass | screenshots looked at |
| zoomsuite.sh, letterbox clip, window | pass, 4 of 4 | one move each |
| zoomsuite.sh, letterbox clip, full screen on the LG | one smooth move each, picture fills the screen | it says "black rows 4" when filled: the window's title strip above the screen (64 px), checked in a screenshot |
| Sense and Sensibility 4K DV P5 from ISA Mount, full screen on the laptop, both themes, info and pill | pass, 0 drops once playing; clicks on the timeline make one glide, no pause over 45 ms | `themeperf.py`, `isa-ui themetrace`; theme 4 to 5 ms GPU |
| 4K Dolby Vision, full screen, Isa speaking, theme on | pass, 0 drops | round5test.py |

Not run: zoomsuite.sh on the laptop.

### 21 Dec 2026 – character themes, while they were in a separate Beta

`themeperf.py` steps are 5 to 7 s each: bar hidden, each theme with an effect every 0.7 s, then switching theme and layout.

| Check | Result | How |
|---|---|---|
| RajaSaab 4K DV, full screen on the laptop | pass, 0 drops | both themes, all four layouts |
| Sense and Sensibility 4K DV P5 from ISA Mount, full screen on the LG | pass, 0 drops | both themes, all four layouts |
| Locked Down 4K HDR10 from ISA Mount, full screen on the LG | pass, 0 drops | info and capsules |
| Hridayapoorvam 4K from ISA Mount, window on the LG | pass, 0 drops | info and capsules |
| BKD-322 4K60, window on the laptop | pass, 0 drops once playing | 99 while opening (known, see 20 Dec) |
| RajaSaab and Suits at the same time, two windows | pass, 0 drops in either | each measured in its own run |
| Opening RajaSaab | no clear difference | 0 to 3 drops with a theme, 0 to 7 without; straight into full screen 1 to 6 and 1 to 3 |
| GPU time of the theme | 2.7 to 7.3 ms a picture | `isa-ui themestats` |
| barperf.py on Suits, all layouts, theme on | pass, 0 drops | bar over subtitles too; 3 s steps |
| regress.py on Suits and RajaSaab, theme on | 44 passed, 1 failed | B on a film without bars, as before |
| All Settings pages, windows, side panels, Isa, messages | looked right in both themes | pictures from `ISA_SNAPS` |

After the sharper effects for large screens (same day, test copy, full screen on the LG at 6016x3384, 5 s steps):

| Check | Result | GPU time of the theme |
|---|---|---|
| RajaSaab 4K DV: gr info, dd info, dd pill, switching looks | pass, 0 drops | 8 to 11 ms |
| BKD-322 4K60: the same | pass, 0 drops once playing | 10 to 22 ms (pill the heaviest) |
| Sense and Sensibility 4K DV P5 from ISA Mount: info, capsules, panel, switching looks | pass, 0 drops | 7 to 9 ms |

After the fix for clicks on the timeline, drawing off the main thread and the quicker theme choice (same day, test copy):

| Check | Result | How |
|---|---|---|
| One click on the timeline, both themes | pass: one glide of 410 to 450 ms, 0 steps the wrong way | `isa-ui themetrace`, window on local films, full screen on the LG with Sense and Sensibility from ISA Mount. Before: up to 27 |
| Press far away, then drag back the other way | pass, no hop | `isa-ui press` / `release` |
| Main thread per picture | 0.1 to 0.25 ms, before 3.5 to 9 | the same trace |
| Option buttons (audio, subtitles, speed, quick settings, Isa), LG full screen | no pause over 45 ms except the first opening of Isa: 125 ms | window: about 60 ms, before about 240 |
| Switching themes with Quick settings open | no blank or half drawn picture | `flicker.swift`, flagged pictures looked at |
| Sense and Sensibility 4K DV P5 (ISA Mount), RajaSaab 4K DV, BKD-322 4K60, full screen on the LG | pass, 0 drops once playing | `themeperf.py`; theme 8 to 12 ms GPU, pill over 4K60 23 ms |
| Opening a film, old code against new, in turns | no difference | 0 and 0 on Suits (8 rounds), 4 to 6 on BKD-322 with both |
| regress.py on Suits | 21 passed, 2 failed | B on a film without bars, as before; the window title check found no window on screen, though the title was right when looked at by itself |

Not run after this change: full screen on the laptop, all four layouts on a film (info, pill and capsules were).

### 20 Dec 2026 – the new playback bar becomes the main app (test copy of the same source, then installed)

| Check | Result | How |
|---|---|---|
| RajaSaab 4K DV, real full screen on the laptop, 40 s | pass, 0 drops | frame-drop-count, hardware decoding |
| Sense and Sensibility 4K DV profile 5 from ISA Mount, full screen on the laptop, 24 s | pass, 0 drops | right colours in the screenshot |
| barperf.py, all four layouts | pass, 0 drops | in a window |
| regress.py on RajaSaab, Suits, BKD-322 | 61 passed, 3 failed | the same three as before: B on films without bars (2), BKD-322's first seconds |
| BKD-322 (4K60) opening | open, not new | main before the merge drops 68 to 74 frames in the first 2.5 s too |
| titletest.py (two Suits episodes) | pass | 0 failures; it needs two files with an episode number |
| agenttest.py, round6test.py | pass | 45/0, 19/0 |
| subcheck.py | 9 passed, 1 failed | Clear Saved Subtitles left one file: a job cancelled a moment before wrote it again. Cleared everything when run on its own |
| brandscan.sh | pass | same lines as the version installed before |

Not run again for this build: the LG (a film was playing there; the full screen move passed on it earlier the same day),
round5test.py, zoomsuite.sh, subtest.sh.

### 20 Dec 2026 – button look, panels, animations, full screen (test copy)

| Check | Result | How |
|---|---|---|
| Look of all buttons and of one button, buttons that are on, reset | pass | `isa-ui barpick` works the Settings controls; saved values read back; screenshots in all four layouts |
| Panels right above the seek bar, "Ends at" fades under them | pass | screenshots, info bar at 1440 wide |
| Names on hover off by default, switch works | pass | screenshots |
| Play / pause light, leaping dot for +15, -15 and the arrow keys | pass | window captures every 60 ms; 10 play/pause and 8 skips on 4K DV: 0 drops |
| Defaults are the user's settings | pass | screenshots with no saved style, compared with the user's picture |
| Full screen in and out, laptop | pass | fsrec.swift frame by frame: 4K DV 0 drops, 1080p 0 drops, paused, Fill screen; 4K60 loses 1 to 9 frames per switch |
| Full screen in and out, LG | pass, 0 drops | fsrec.swift: RajaSaab DV, plain and with Fill screen |
| barperf.py, RajaSaab 4K DV, all four layouts, in a window | pass, 0 drops | 4 s per step on the final build |
| regress.py on RajaSaab, Suits, BKD-322 | 61 passed, 3 failed | the same three as before |
| BKD-322 (4K60) drops about 70 frames in the first 2.5 s after opening, none later | open, not new | the build before this change: 71 to 75, this one: 70 to 73 |

Not checked: the info bar's new defaults over a whole film.

### 20 Dec 2026 – playback bar settings: drag order, colour wheel, behaviour (test copy)

| Check | Result | How |
|---|---|---|
| Button order, all four layouts | pass | `isa-ui bardrag` (mouse events sent through the window), saved order read back with `barstyle`; all nine hidden and brought back |
| Colour wheel | pass | `isa-ui barwheel`: main handle moves the second one by the rule, the second handle alone sets "I choose both" |
| Settings page at 760 and 1900 wide | pass (fixed) | screenshots; the page's width limit first squeezed the window, its priority is now under 500 |
| Layout pictures readable on the monitor | pass (fixed) | one row of four in a 720-point page was far too small at 3008 wide; now two per row, page up to 1200; screenshots at 3000, 1400 and 771 wide |
| Subtitles above the bar on/off, skip 60 s, film length, preview size | pass | sub-pos 76 / 100; screenshots |
| 4K Dolby Vision P5 (RajaSaab), all four layouts, in a window | pass, 0 drops | barperf.py 5 s per step |
| regress.py on RajaSaab, Suits, BKD-322 | 61 passed, 3 failed | the same three as before |

Not checked again: real full screen and the LG (the user was at the Mac); the bar's drawing code did not change.
Hide delay, kept mixes and the screen colour picker were not exercised by a test.

### 19 Dec 2026 – new playback bar, four layouts (test copy)

| Check | Result | How |
|---|---|---|
| Layouts match the approved pictures | pass | side by side at 1440×810; frames read from the app: info boxes all 176×50, 10 apart, play centred; panel buttons 96 wide, 14.5 apart; capsule segments 187.5 each |
| Small and large windows, long names | pass | 420, 560, 900 and 1440 wide: nothing overlaps or is cut |
| 4K Dolby Vision P5 (RajaSaab), all four layouts | pass, 0 drops | barperf.py 8 s per step with the moving light on, in a window and in real full screen on the laptop |
| 4K60 H.264 (BKD-322), pill and panel | pass, 0 drops | barperf.py in a window |
| Subtitles clear of the bar | pass | Suits S04E06: 40 pt (times the bar's scale) above the bar in each layout, back at position 100 when it hides |
| regress.py on RajaSaab, Suits, BKD-322 | 61 passed, 3 failed | the same three as before this change: nothing to fill on 16:9 films, BKD-322 dropped 11 frames just after opening (13 before) |
| titletest, brand check, round6, agenttest | pass | 0 failures; no upstream name in new text; 19/0; 45/0 |
| Real full screen on the LG (3008×1692 at 2x) | pass, 0 drops | barperf.py: RajaSaab DV P5 in all four layouts; Suits S04E04 with subtitles moving, panel and info |
| Subtitles on the LG | pass (fixed) | the line touched the labelled panel: the gap now grows with the bar and counts from the panel's top |

Not checked: ISA Mount films (Google Drive's download limit, downloadQuotaExceeded on every 4K film tried).
Known, not from the bar: in Suits-S04E06-head.mkv (a copy cut off after the start) an exact seek to 60 s can show an old, black or
broken picture; main b0c41c1d does it too. The complete clips (S04E04, MEYD-532) seek fine.

### 19 Dec 2026 – all libraries built from source (test copy; nothing installed)

Only the libraries changed, at the same versions, so this compares the old set with the new one.

| Check | Result | How |
|---|---|---|
| Fresh checkout → setup.sh → build.sh | pass | clean clone, about 4 minutes; a second clone reused the cache in 3 s with identical files; a recipe made to fail stops the setup |
| Same features | pass | codecs, filters, demuxers, protocols, hardware types, mpv options, properties and commands identical; same library dependencies |
| Same picture | pass, 0 differing samples | frames rendered with both sets: Dolby Vision P5 (RajaSaab, SDR and HDR output, hardware and software), 4K HEVC and H.264 with subtitles, AV1 hardware and software, a synthetic PQ clip, zscale, yadif_videotoolbox |
| Window playback, 2 runs of 15 s per set and file | pass | 0 drops after the start on RajaSaab DV P5, Suits, Garividi 4K HEVC |
| 4K 60 fps H.264 in a window (BKD-322) | same as before | mostly 0 drops a second; short bursts of up to about 20 a second with the old and the new set while other programs were busy |
| Real full screen, laptop and LG (3008×1692 at 2x), old and new set | pass | RajaSaab DV P5, Garividi 4K HEVC, BKD-322 4K60: 0 drops in 12 s on each screen with each set; 0–10 while entering full screen, about 40 for BKD-322 on the laptop with both sets |
| regress.py on RajaSaab, Suits, BKD-322 | 61 passed, 3 failed | Fill screen on 16:9 films in a 16:9 window has nothing to fill (fails the same with the old set); BKD-322 dropped 13 frames, see above |

Not checked yet, needed before installing a build with these libraries: a real HDR10 film and ISA Mount films (Google Drive's download limit blocked them), the rest of the list above.

### 14 Dec 2026 – subtitles at any zoom and variable zoom (test copy; installed the same day)

Files: Hridayapoorvam 4K HEVC, Doctor 4K HEVC, Sense and Sensibility 4K Dolby Vision P5 (all ISA Mount),
playing with English subtitles. `subzoomrec` = the subtitle line's box on every screen frame during B.

| Check | Result | How |
|---|---|---|
| Subtitles keep their size through Fill screen in and out | pass | width changes ≤ 6 pt (one frame), mostly 0–2 pt: laptop full screen, LG 6016×3384 full screen, 1280×720 and 1512×982 windows, all three films |
| Subtitles keep their place | pass | windows: bottom ±2 pt; full screen the line glides from the picture's bottom to the screen's bottom (by design), no jump |
| No dropped frames while zooming | pass | 4 B presses + 8 "+" + 8 "−" at 1×: 0 dropped in 13 of 14 runs; one cold-start run of the DV film on the laptop dropped 5 |
| One move per press | pass | zoomsuite.sh full: Hridayapoorvam 4 ok; DV film one zoom and one hand-over per press in the zoom log (its extra "moves" are dark scenes changing at the top edge) |
| Zoom keys, wheel, slider | pass | + / = / keypad +, −, rebinding to other keys, wheel lines, trackpad, slider 1–4 |
| Files open unzoomed | pass | old isaAutoRemoveBlackBars = 1 ignored |

### 14 Dec 2026 – full pass after the zoom fix (test copy, hardware decoding on)

Files: RajaSaab DV P5 cut, Hridayapoorvam 4K HEVC SDR (ISA Mount), Aaryan 4K HEVC (ISA Mount), Nayak 1080p
AVC Telugu/Hindi (ISA Mount), Suits S04E04/E06 cuts (English, embedded subs), BKD-322 and MEYD-532 4K H.264
(Japanese), synthetic letterbox (3840x1600 in 4K) and pillarbox (1440 in 1920x1080) films.

| Feature | Result | How checked |
|---|---|---|
| DV P5 colours | pass | mean RGB of the middle [60,68,66], no green/violet tint; regress.py |
| HDR / 4K HEVC / H.264 / 1080p AVC | pass | regress.py on 6 files, VideoToolbox on each |
| Dropped frames | pass | 0 drops in 15 s per file (regress), 0 in 40 s real full screen on DV and Aaryan (perftest) |
| Seek, Space, arrows, volume, speed | pass | regress.py property reads |
| ISA Mount streaming | pass | Hridayapoorvam, Aaryan, Nayak played and seeked from ~/ISA Mount |
| Resume position | pass | quit at 102 s, reopened at 102 s (watch later) |
| Next file / one window per file / titles | pass | titletest.py 0 failures; regress window title |
| Audio order English > Telugu > Hindi, subs off | pass | regress.py (Telugu chosen on Nayak, English on Suits, sid off) |
| A / S / V keys | pass (fixed) | A pressed quickly now walks every track (was flipping between 2) |
| Centre buttons, panels, seek bar preview | pass | regress.py hover + isa-preview dump colours, 4 panel screenshots |
| Control bar auto-hide; stays while Isa is open | pass | uistate: hidden after 6 s, shown with Isa open 8 s, hidden 6 s after closing |
| Embedded subtitles, subtitles with bars removed | pass | subcheck.py V; subtest.sh screenshot in full screen with crop |
| Subtitlecat search + load all | pass (fixed) | BKD-322: site now needs the upload name; app retries with the usual names, keeps exact code only |
| OpenSubtitles | pass | menu action lists 17 results for Suits S04E06 (screenshot) |
| On-device English subtitles from Japanese | pass | subcheck.py: English text from BKD-322 |
| Subtitle appearance preset, Clear Saved Subtitles | pass | subcheck.py |
| Isa (stub servers) | pass | round5 27/0, round6 19/0, agenttest 45/0 |
| Isa with real Gemini 3.8 Flash | pass | frame question 5.4 s, follow-up 2.3 s, dialogue 2.9 s, "go back 30 seconds" 182.6 → 152.6 s |
| Isa voice ducking | pass | film volume 50 → 16.5 while speaking, back to 50 after |
| Menus, Settings windows, About, welcome | pass | uitext: every menu, every Settings page, About, welcome window read as text |
| No upstream name visible | pass with the known exceptions | uitext: only About's licence text/contributors and the bundled OpenSubtitles plugin's own description |
| Fill screen: one smooth move per press, no black frame, nothing left after B again | pass | zoomsuite.sh on the letterbox and pillarbox films, Doctor, Hridayapoorvam, DV clip; full screen and window; key and button; playing and paused. Zoom log: one move per press everywhere |
| Fill screen covers exactly, centred, no crop | laptop full screen: letterbox film white bar 142 px vs 142.9 expected; 0 black rows; video-crop always empty |
| Fast presses reverse smoothly and land right | rapid.py-style: 2/3/2/5 presses 0.1–0.35 s apart end normal/filled/filled/normal, transform identity |
| One move per press, then still (no second zoom) | pass | zoomsuite.sh records 6 s per press; zoommoves.py finds every separate move; zoom log shows one zoom and one hand-over per press (Doctor, Hridayapoorvam, letterbox film; key and button; full screen, window, playing, paused) |
| Zoom stops exactly where the picture covers the screen | pass | letterbox film in full screen on the laptop: white bar 142 px measured, 142.9 px expected (cover scale 1.191) |
| Tests leave his preferences byte-identical | pass | his com.isaplayer.app.plist sha1 and history.plist identical before and after round6, regress and zoomsuite |
| Only one ISA Player in Open With | pass (fixed) | Open With for mkv/mp4 lists /Applications/ISA Player.app only; launching and quitting a test copy leaves 1 registration |
| Default app | pass | mkv, mp4, mov, avi, m4v, webm, ts open in /Applications/ISA Player.app |
| Log scan | pass | no unrecognized selector, nib or exception lines; only "Could not find image named 'forward'/'osc_float'" (upstream, harmless) |

Not checked: a 60 fps file (none on the Mac or ISA Mount found), the microphone permission prompt (needs a
person to answer it), Isa's spoken voice through Gemini TTS (the test call allowance ran out before it).
