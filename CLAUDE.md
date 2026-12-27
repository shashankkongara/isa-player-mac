# ISA Player – notes for working on this repo

Personal macOS video player (Swift/AppKit) with a custom libmpv (mpv master) and
libplacebo 7.387. **Read `.claude/skills/isa-player/SKILL.md` before changing anything** – it
explains how the player works internally and every lesson learned.
For the Ghost Rider, Doom and Iron Man themes also read `.claude/skills/isa-player-themes/SKILL.md`.

## Git and GitHub (important)

- The repo is `github.com/shashankkongara/isa-player-mac`. Once he has tried the change and
  said it works, commit and push from the **cloud
  session's clone**: Claude's GitHub access lives there. Cloud sessions cannot use the Mac's own
  git logins, so `git push` from the Mac fails ("could not read Username").
- Keep the repo **text only**. No dylibs, no PNG/JPEG screenshots (use SVG). Compiled files can't be
  moved from the Mac to the cloud clone, so a repo that needs them can't be pushed.
- To bring work to the Mac: push here, then on the Mac `git fetch origin` and fast-forward
  (`git merge --ff-only origin/main`). Mac working copy: `~/Documents/Projects/isa-player-mac`.

## Build (macOS only – needs Xcode; cannot build on Linux)

- First time in a checkout: `zsh isa-build/setup.sh` (all libraries + engine from source, ~4 min,
  cached in `~/Library/Caches/com.isaplayer.build/`).
- Build: `zsh isa-build/build.sh` (log in `build.log`) → `build.noindex/Build/Products/Release/`
  (`.noindex` keeps it out of Spotlight). `--install` copies to /Applications without quitting an open
  ISA Player (new version starts next launch). Test with the build copy, never quit the user's player.
- A test copy that leaves `build.noindex` alone: `ISA_DERIVED=build-test.noindex zsh isa-build/build.sh`
  builds `com.isaplayer.app.test` with its own settings (`perftest.sh`, `subtest.sh` and `uitest.sh`
  honour `ISA_DERIVED` too). Experimental features go in a separate Beta app first (see the skill's Rules).
- New source files must be added to `ISAPlayer.xcodeproj` (the `xcodeproj` Ruby gem works; run it with
  `LANG=en_US.UTF-8`).

## Testing

- `zsh isa-build/tools/perftest.sh <file> [seconds]` – dropped frames, hwdec, shader errors.
- `zsh isa-build/tools/zoomsuite.sh <file> full NO 4 play <start>` – Fill screen moves, recorded from the display.
- `isa-build/tools/subzoomrec.swift` – subtitle size and place on every screen frame during a zoom.
- `zsh isa-build/tools/bbtest.sh <file>` – black bar detector result.
- Subtitle flicker: `uitest.sh <file>`, then `script-message isa-ui subprobe <out.bin>` / `off`, then
  `python3 isa-build/tools/subflicker.py <out.bin>` (details in the skill, "The flicker bug").
- `python3 isa-build/tools/ipc.py '["get_property","frame-drop-count"]'` against an app started
  with `--mpv-input-ipc-server=/tmp/isa.sock`.
- Run `isa-build/ACCEPTANCE.md` before every install. Don't ship a playback change without playing a real
  4K HDR / Dolby Vision file (0 dropped frames), in full screen on the laptop and the LG monitor.
