# ISA Player – acceptance list

Every feature, how it is checked, and the last result. Run it before installing a change that touches
playback, the control bar, black bars, subtitles, Isa or the app's names. A row only counts with an
observed result (a property read, a screenshot, a recording or a suite's PASS line), never "should work".

Tools (all in `isa-build/tools/`, all drive a **test copy**, never the open player). The test copy is built
with `ISA_DERIVED=build-test.noindex zsh isa-build/build.sh` and gets its own bundle id
`com.isaplayer.app.test`: its own settings, caches, history and Keychain items. Every tool refuses to run a
copy with the real id, so tests can never change his preferences (on 14 Dec a settings test turned his
"Keep the whole picture" on, and B stopped filling the screen).

| Tool | Covers |
|---|---|
| `regress.py <out> <video>…` | opening, hwdec, audio/subtitle defaults, 15 s without drops, colours, seek, Space/arrows/volume/A/V/S, centre buttons, panels, speed, seek bar preview, B on/off with the crop on the picture, bars after seek, window title |
| `zoomsuite.sh <video> fixed\|window\|full YES\|NO <n> [play\|pause]` | the black bar zoom, recorded frame by frame from the display: black frames, jumps back, crop really on the picture, no leftover zoom |
| `perftest.sh <video> 40` | real full screen: dropped frames, decoder drops, shader errors |
| `subcheck.py <out> <japanese clip> <film with subs>` | Subtitlecat search (exact code only) and load all, on-device English subtitles, style preset, Clear Saved Subtitles (puts his files back), embedded subtitles with V |
| `barsedge.py <letterboxed> <no bars, with subs> <pillarboxed>` | B in the first second, full screen in and out, no-bars film, subtitles with B on, pillarbox, next file with auto-remove |
| `subtest.sh`, `subflicker.py` | subtitles with bars removed, subtitle flicker |
| `titletest.py` | titles follow the file, one window per file |
| `round5test.py`, `round6test.py`, `agenttest.py`, `isa-assistant selftest` | Isa: chats, history, voice, tools, providers (stub servers) |
| `brandscan.sh` | no upstream name in any text a user can read |
| `zoommoves.py <r.txt>` | separate moves of the picture edges in a zoomrec recording (a second zoom shows as a second move) |
| `unregister.sh <app>\|--all` | keeps build/test copies out of Finder's Open With; build.sh, uitest.sh --quit, perftest.sh and subtest.sh call it |

## Results

The table below is filled in by the latest full pass (date at the top of each section).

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
| Black bars zoom (window, fixed, real full screen, playing, paused, Keep whole on/off) | pass | zoomsuite.sh: 60+ presses, every one crop on the picture, zoom 0, 0 black frames, 0 jumps back |
| Black bars edge cases | pass | barsedge.py 8/8 (first second, full screen in/out, no bars, with subs, pillarbox, next file) |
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
| B fills the screen in real full screen with his settings (Keep whole picture off) | pass | zoomsuite.sh full NO on Hridayapoorvam (16 presses) and the letterbox film (16): after B 0 black rows top and bottom, ~30 moving frames per zoom, 0 black frames; B again brings the bars back |
| Fill screen covers exactly, centred, no crop | laptop full screen: letterbox film white bar 142 px vs 142.9 expected; 0 black rows; video-crop always empty |
| Fast presses reverse smoothly and land right | rapid.py-style: 2/3/2/5 presses 0.1–0.35 s apart end normal/filled/filled/normal, transform identity |
| One move per press, then still (no second zoom) | pass | zoomsuite.sh records 6 s per press; zoommoves.py finds every separate move; zoom log shows one zoom and one hand-over per press (Doctor, Hridayapoorvam, letterbox film; key and button; full screen, window, playing, paused) |
| Zoom stops exactly where the picture covers the screen | pass | letterbox film in full screen on the laptop: white bar 142 px measured, 142.9 px expected (cover scale 1.191) |
| Tests leave his preferences byte-identical | pass | his com.isaplayer.app.plist sha1 and history.plist identical before and after round6, regress, barsedge and zoomsuite |
| Only one ISA Player in Open With | pass (fixed) | Open With for mkv/mp4 lists /Applications/ISA Player.app only; launching and quitting a test copy leaves 1 registration |
| Default app | pass | mkv, mp4, mov, avi, m4v, webm, ts open in /Applications/ISA Player.app |
| Log scan | pass | no unrecognized selector, nib or exception lines; only "Could not find image named 'forward'/'osc_float'" (upstream, harmless) |

Not checked: a 60 fps file (none on the Mac or ISA Mount found), the microphone permission prompt (needs a
person to answer it), Isa's spoken voice through Gemini TTS (the test call allowance ran out before it).
