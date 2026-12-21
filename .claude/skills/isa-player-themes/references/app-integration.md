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

**Settings** are in the app's own preferences: `isaTheme` (`gr`, `dd`, `none`), `isaTheme.gr`, `isaTheme.dd`, `isaTheme.saved`, `isaTheme.reduceMotion`, as JSON
with the web studio's names, so an export from either works in the other. Values are checked against each dial's range when read.
Changes post `isaThemeChanged`.

## Drawing without costing the film

- The film is never read, copied, blurred or covered. The theme is a see-through layer the size of the bar; its shader returns colour and cover.
  `tomsl.py` turns the web version, which mixed with the film, into that.
- 60 pictures a second while something happens, 30 at rest, none when nothing moves or the bar is hidden.
- Three shared-memory pages for the drawn layer, so none is written while it is being shown.
- **Sharp on the LG** (6016×3384): above 2.1 pixels per unit it takes two passes. `themeSoft` draws smoke and glow at 1.5 px per unit;
  `themeOver` scales that up under the drawn layer; `themeArea` redraws only `engine.sharpAreas()` (controls, flames, timeline) at full
  resolution. Drawing everything at full resolution dropped no film frames, but the effects fell from 60 to about 45 to 55 a second (pill 30 to 50).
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
zsh isa-build/build.sh --beta [--install]                 # ISA Player Beta, about a minute, own settings, never touches ISA Player
ISA_DERIVED=build-test.noindex zsh isa-build/build.sh     # test copy (com.isaplayer.app.test)
```

**Test with the test copy**: the Beta's build copy shares its settings with the Beta he uses. Never quit his player or his Beta; ask before
taking over a screen, and check what is on it first.

| Check | How |
|---|---|
| Bar, without a window | `isa-lab/theme-studio/port/render.sh bar …` (also prints GPU time; `W=3008 H=460` is the LG) |
| Settings page, controls | `render.sh page …`, `render.sh controls …` |
| Every page, list and window | `ISA_SNAPS=<folder> ISA_SNAPS_THEMES=gr,dd [ISA_SNAPS_ONLY=theme,side,panel,player,style,about…] "<app>/Contents/MacOS/<name>"`, 15 s a theme. Metal effects don't show there |
| Drive a running copy | `script-message isa-ui theme gr\|dd\|none`, `themefx <control>`, `themepress <title>`, `themestats <file>`, `window <page> …`, `menu …` |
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

The Mac can't push. Commit on the Mac, make a patch, and have it pushed from a cloud session to the branch above. Text only: no pictures in the repo
(`src/thumbs.js` and `out/` are ignored for that reason).
