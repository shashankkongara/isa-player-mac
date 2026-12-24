# How the themes are built into the app

## Files

| File in `ISAPlayer/` | What | By hand? |
|---|---|---|
| `ISAThemeModel.swift` | Characters, controls (`ISAThemeKey`), options and dials, colours, saving, saved looks, export and import | yes |
| `ISAThemeEngine.swift` | What each control is doing; particles; the timeline's light; the numbers for the shader (`uniforms`); `sharpAreas()` | yes, after `lb.js`, `lc.js` |
| `ISAThemeCanvas.swift` | The drawn layer with Core Graphics, into memory the GPU reads directly | yes, after `ld.js` |
| `ISAThemeView.swift` | Metal view under the bar's labels; display link; pictures for Settings | yes |
| `ISAThemeShader.swift` | The shader as text, compiled at run time (no Metal toolchain is installed) | **generated** by `port/tomsl.py` |
| `ISAThemeTables.swift` | Effects, dials, presets, colours, hidden dials | **generated** by `port/tables.py` |
| `ISAThemeStudio.swift`, `SettingsPageTheme.swift` | Settings > Character Themes | yes |
| `ISABarPicture.swift` | A working copy of the bar for Settings pages | yes |
| `ISASkin.swift` | One look for windows, controls, lists and menus | yes |
| `ISASnaps.swift` | Pictures of every page and window without opening one | yes |

New Swift files must be added to `ISAPlayer.xcodeproj` (Ruby gem `xcodeproj`, with `LANG=en_US.UTF-8`).

## The bar

`ISABarFace` owns everything visible; the theme only draws under it.

- `updateTheme()` adds or removes an `ISAThemeView` above the bar's shade. With a theme on, the bar's own panels go to opacity 0 and the timeline and
  volume slider stop drawing themselves (`drawnByTheme`). Without one, nothing of it exists and the bar is as before.
- `layoutTheme()` gives the engine each control's place in design units, y downwards, its kind (0 plate, 1 ring, 2 disc, 3 cell, 4 timeline,
  5 volume) and the containers. `per` is the points per unit for each layout.
- `feedTheme()` runs before each picture: position, dragging, volume, hover, pressed, on.
- `themePressed` starts an effect at the mouse-down point; `themeActed` starts it for keys and menus, and not twice for one click.
- `heatLabels()` runs after each picture: icons and names warm up and move with the press.
- The engine tells a jump from normal playing by the size of the step, so only jumps get the travelling light.
- **One click, one run.** `beginDrag` starts the run at the mouse-down, from where the knob is now; `endDrag` after a plain click lets it go on; the
  film landing on a key frame a little off (`jumped`) only moves the end of the run. Each step covers its share of the way that is *left*, so the
  knob never moves away from the target, also when the pointer turns round. Before this, one click started up to three runs, one of them from the
  wrong side, and the knob flicked back and forth.

**Choosing a theme**: the first section of Quick settings (bar button, or right click on the bar), the menu ISA Player > Character Theme (⌥⌘T goes to
the next one), or the three cards on top of Settings > Character Themes (`ISAStudioThemeCard`, still pictures from `ISAThemeThumbs.bar`).

**Settings** are in the app's own preferences: `isaTheme` (`gr`, `dd`, `none`), `isaTheme.gr`, `isaTheme.dd`, `isaTheme.saved`, `isaTheme.reduceMotion`, as JSON
with the web studio's names, so an export from either works in the other. Values are checked against each dial's range when read.
Changes post `isaThemeChanged`.

## Iron Man (`im`)

- **A shader of its own**, `ISAThemeShader.iron`, made by `tomsl.py` from `src/im.glsl` with the helpers it shares with `fs.glsl`. Same inputs (`ThemeU`),
  another meaning for `o1` to `o6`, `bF` (the label's box) and a few fields: `ISAThemeEngine.armour` fills them, the comment on top of `im.glsl` lists them.
  Ghost Rider's and Doom's program doesn't change with it. `ISAThemeView.build(.im)` compiles it when the theme is first used (0.3 s, off the main thread).
- The lacquer mirrors a dim room instead of the film, which is never read; shimmer that bent the film is left out.
- **The reactor** follows `engine.playing`. A click tells `turns()` first, so it powers up or down at once and not only when mpv answers.
- `ISAThemePlace.label` is the box of icon and name (`ISABarButton.contentFrame`): light behind it is held back, and `Themed.shade` darkens round the text.
- Pale lacquers (`ISAThemeOptions.pale`) get dark labels on plates and cells. Presets carry colours too (`Preset.colours`: `cc`, `lac`, `trim`).
- Micro-missiles are particles (`.missile`, `.flare`); the shader lights the lacquer under the same paths, so change both together.
- `ISASkin`: the lacquer tints pages and cards, the trim the lines, the arc light what is chosen.

## Drawing without costing the film

- The film is never read, copied, blurred or covered. The theme is a see-through layer the size of the bar; its shader returns colour and cover.
  `tomsl.py` turns the web version, which mixed with the film, into that.
- 60 pictures a second while something happens, 30 at rest, none when nothing moves or the bar is hidden.
- Three shared-memory pages for the drawn layer, so none is written while it is being shown.
- **Sharp on the LG** (6016×3384): above 2.1 pixels per unit it takes two passes. `themeSoft` draws smoke and glow at 1.5 px per unit;
  `themeOver` scales that up under the drawn layer; `themeArea` redraws only `engine.sharpAreas()` (controls, flames, timeline) at full
  resolution. Drawing everything at full resolution dropped no film frames, but the effects fell from 60 to about 45 to 55 a second (pill 30 to 50).
- **Nothing heavy on the main thread.** The main thread only moves the engine on and takes a copy (`ISAThemeEngine(copy:)`, 0.2 ms); drawing the
  layer, waiting for the drawable and the Metal work run on the serial queue `drawing` in `ISAThemeView`, at most two pictures at a time. So
  `ISAThemeCanvas.draw` may only read the engine it is given; everything that changes with time belongs in the engine (`step`, `drift`).
- Never ask mpv something from the main thread while it is seeking: it answers only after the jump, and the window stands still for 50 to 90 ms.
  `PlaybackInfo.isaSeek` holds the target meanwhile.
- Outlines keep a two pixel edge at any size (`ka` in the generated shader).

Measured on 21 Dec, M5 Pro: 0 dropped frames once playing, for 4K Dolby Vision (profile 5 from ISA Mount too) and 4K60; theme 7 to 11 ms of
GPU time per picture on the LG, 10 to 22 ms over 4K60 with the pill the heaviest. Table in `isa-build/ACCEPTANCE.md`.

## Web to Metal

`tomsl.py` renames types, replaces GLSL's `mod`, `atan`, `pow` and `smoothstep` with versions that behave the same (Metal's differ for negative or
reversed input), puts Doom's greens through the colour matrix, swaps the film mixing for cover, widens outlines, and packs the inputs into
`ThemeU`. It finds places by exact text: if you change one of those lines in `fs.glsl`, it stops with an error or misses the change, so compare
the pictures afterwards. **`ThemeU` and `ISAThemeEngine.uniforms()` must list the same values in the same order.** A new input goes into both, and into
`renderGL` in `ld.js`.

`tables.py` runs `la.js` in macOS's own JavaScript and writes Swift, so no number is typed twice.

## The skin (`ISASkin.swift`)

Colours come from the theme, or from the bar's colour with no theme. Standard controls keep their class; their *cell* is changed when they come on
screen (`isaDress`), so no page had to be rewritten.

- macOS 27 paints buttons, segments, sliders and switches through layers and hosted SwiftUI views, so a cell's `draw` is never called. A dressed
  control answers NO to `wantsUpdateLayer`, its hosted view is hidden, and a slider gets an `ISACellPaint` on top.
- Tick boxes and radio buttons have an image without a name: read `_buttonType`.
- A slider in an `NSGridView` needs a width constraint, or it collapses.
- Windows closed during a theme change are repainted when they come back (`ISASkin.paint` remembers the look per window). Views that keep
  colours in layers adopt `ISASkinned`.
- Menus and pop-ups are `ISAMenuList`. The menu bar's own menus stay the system's.

## Build and test

```
ISA_DERIVED=build-test.noindex zsh isa-build/build.sh     # test copy (com.isaplayer.app.test), about a minute, own settings
zsh isa-build/build.sh --install                          # ISA Player itself, after the tests; an open one keeps running
```

**Test with the test copy**: the main build copy shares his settings. Never quit his player; ask before
taking over a screen, and check what is on it first.

| Check | How |
|---|---|
| Bar, without a window | `isa-lab/theme-studio/port/render.sh bar …` (also prints GPU time; `W=3008 H=460` is the LG) |
| Settings page, controls | `render.sh page …`, `render.sh controls …` |
| Every page, list and window | `ISA_SNAPS=<folder> ISA_SNAPS_THEMES=gr,dd [ISA_SNAPS_ONLY=theme,side,panel,player,style,about…] "<app>/Contents/MacOS/<name>"`, 15 s a theme. Metal effects don't show there |
| Drive a running copy | `script-message isa-ui theme gr\|dd\|none`, `themefx <control>`, `themepress <title>`, `themestats <file>`, `window <page> …`, `menu …` |
| Smooth clicks | `isa-ui themetrace <file> <seconds>` (per picture: time, gap in ms, knob 0…1, position, main thread ms, surfaces made, count) while `isa-ui tap <control>`, `tap seek <0…1>` or `press`/`release` click for real. No step away from the target, no gap over 45 ms |
| Flicker | `isa-build/tools/flicker.swift <window number> <seconds> …`: parts of a window that change for 1 to 4 pictures and go back. Look at its pictures: an effect that starts and ends is not a flicker |
| Dropped frames | `isa-build/tools/themeperf.py <socket> [full] [seconds] [theme:layout…]` |
| Bar and keys still work | `barperf.py`, `regress.py` |

Pitfalls:

- `-someKey YES` on the command line makes macOS open a file called "YES": an error message, and the app is stuck behind it. Use `defaults write com.isaplayer.app.test …`.
- After a command line start the first `open -a … <file>` is ignored. Open it twice.
- `open -g` keeps the focus, but the window still lands in front of others on that screen.
- Opening a film can drop a few frames with or without a theme. Count from when it plays.
- The offscreen picture at exactly 2 pixels per unit can show a green tint in Ghost Rider's flames. It isn't there on the real screen.
- If `render.sh` stops with "cannot find type", `ISASkin` or the page needs a new stand-in in that renderer's `main.swift`.

## Handing over

The Mac can't push. Commit on the Mac, make a patch, and have it pushed from a cloud session. Text only: no pictures in the repo
(`src/thumbs.js` and `out/` are ignored for that reason).
