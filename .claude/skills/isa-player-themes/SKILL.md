---
name: isa-player-themes
description: Design, change, extend or rebuild ISA Player's character themes (Ghost Rider and Doom) from research and design through to the running app. Use when the user mentions the Ghost Rider or Doom theme, character themes, hellfire, chains, runes, green smoke, button or timeline effects, Settings > Character Themes, the theme studio, effects looking soft or slow on the 4K monitor, making a new character theme, or the themed Settings, menus and panels. Repo github.com/shashankkongara/isa-player-mac, folders isa-lab/theme-studio (the design) and ISAPlayer/ISATheme*.swift, ISASkin.swift (the app).
---

# ISA Player character themes

Two themes for the playback bar, **Ghost Rider** and **Doom**, in all four bar layouts, with a page in Settings to
customise them, and one look for every window, list and menu. This skill is enough to continue, or start again, without
any memory of how they were made. For the player itself (engine, build, rules) read the `isa-player` skill too.

**Where it stands (21 Dec 2026):** in the separate app "ISA Player Beta" only. GitHub branch `claude/project-thread-trtq2s`
(on the Mac: `beta/character-themes`). **Not in `main`.** It goes there only when Shashank says so.

## Read next

| For | File |
|---|---|
| What was researched, every round, his feedback in his words, what fixed it | [references/design-history.md](references/design-history.md) |
| How the two characters look and move, all effects, dials, how each thing is drawn | [references/design-language.md](references/design-language.md) |
| Ready briefs for a designer and a strict reviewer, and the scoring | [references/briefs.md](references/briefs.md) |
| How it is joined to the app, the skin, performance, tests, pitfalls | [references/app-integration.md](references/app-integration.md) |
| The design's source files and commands | `isa-lab/theme-studio/README.md` |

## The chain, from idea to app

```
research → brief → web design (isa-lab/theme-studio/src) ⇄ reviewer, until every item is 8/10
  → he approves → tomsl.py + tables.py → ISAThemeShader.swift + ISAThemeTables.swift (generated)
  → ISAThemeEngine (time, presses) + ISAThemeCanvas (drawn layer) + ISAThemeView (Metal)
  → ISABarFace feeds it → Beta app → tests on real films → he approves → main
```

The web design comes first because a change there shows in seconds. The app's shader and tables are **made from it**: never
edit `ISAThemeShader.swift` or `ISAThemeTables.swift` by hand. The engine, the canvas and the Settings page are written by
hand in Swift after `lc.js` and `ld.js`: a change to those in the web version must be made in Swift too.

## Rules he set (each one came from a rejection)

1. **The control itself burns.** Never fire pasted on top of a button, never the same thing in orange and in green. The
   character is in the material, the light and the motion.
2. **No skull, no faces, no copied film pictures or logos.**
3. **Nothing over the film or a label.** Effects stay on their own control plus 8 to 12 units; icons and text are drawn above them.
   Never blur the live film.
4. **Calm at rest, heavy when used.** A film is playing. Slow fire, slow smoke, nothing frantic.
5. **Doom isn't green fire.** No flames in Doom at all: engraved light, iron, runes, dark smoke with green inside.
6. **Every dial must visibly do something.** Measure lowest against highest; hide what shows no difference.
7. **Every button can be customised, in every layout**, at the same quality on a 42 pt cell as on a wide plate.
8. **He sees only finished work.** A designer makes it, a separate reviewer scores it, and every item needs 8/10 first.
9. **No dropped film frames**, in 4K HDR and Dolby Vision, on the laptop and the LG. Sharp at the LG's full resolution.
10. Reduced motion means a still picture of the lit state, not a frozen flame.
11. Experiments go in the Beta app, never the main one.

## Do this

### Change an effect
1. Edit `src/fs.glsl` (surface, fire, smoke), `src/ld.js` (chains, lightning, sigils) or `src/lc.js` (particles, timing).
2. `python3 tools/build.py && python3 tools/testpage.py`, then `tools/shot.sh` at 0.1, 0.4 and 0.8 s, on a plate
   (`lay=info`, control `isa`), a cell (`lay=pill`, `subs`), a ring (`back`) and the play disc. Look at them at 1× as well as enlarged.
3. `python3 port/tomsl.py`. If the drawn layer or particles changed, make the same change in `ISAThemeCanvas.swift` / `ISAThemeEngine.swift`.
4. `port/render.sh bar` with the same moment; compare it with the web picture.
5. Build the test copy, look at it in a real window, then measure (below).

### Add an effect
Add it to `FX` in `la.js` with a new `id`, name, sentence, times, the shared dials it uses and its own dials; draw it (step 1 above);
`python3 port/tables.py`; add its start-up particles in `ISAThemeEngine.begin` and its drawn part in `ISAThemeCanvas`. Then
`tools/sweep.sh`, and put what `tools/autohide.py` prints in `AUTO` in `ld.js` so useless dials disappear. `tools/thumbs.sh`.

### Add a third character
1. Research it, then write the material, light, motion and rest state **before** drawing (`design-language.md` shows the form).
   Ask what makes it *not* a recolour of these two.
2. Design it in the studio with the briefs in `briefs.md`. Two agents only if he asks for it or agrees; otherwise do both roles
   yourself, one after the other, and score honestly from fresh pictures.
3. Web: a new key beside `gr`/`dd` in every table of `la.js`, its preset and swatches. The shader has one switch, `gm` (`G` = Ghost
   Rider, else Doom): make it a number with three values.
4. App: a case in `ISACharacter` (name, about, tables), `ISAThemePalette.theme`, the `fire` tests in the engine and canvas, `uniforms()`
   and its twin struct in `tomsl.py`, label colours in `ISABarFace.layoutTheme`/`heatLabels`, colours in `ISASkin`.
   `grep -n '\.gr\b\|fire\b\|\bG\b' ISAPlayer/ISATheme*.swift ISAPlayer/ISASkin.swift` finds the places.

### Start again from nothing
Follow the chain above with `briefs.md`. The order that worked: the resting material first, then one press on one button until it is
right, then the play button and the timeline, then more effects, then dials, then all layouts, then the app.

## Check before showing him

- [ ] Pictures from the **final** build, not from before the last change, at rest, hover and three moments of a press
- [ ] Both themes, all four layouts, on the plate, cell, ring and disc
- [ ] No effect crosses a neighbour, the timeline, the film or a label
- [ ] Every dial shown makes an obvious difference
- [ ] `tomsl.py` and `tables.py` run again leave `git status` clean
- [ ] Real films, full screen and window, laptop and LG, `themeperf.py`: 0 dropped frames once playing
- [ ] A click, a drag there and back, and every option button with `themetrace`: no step the wrong way, no pause over 45 ms
- [ ] Reduced motion, a theme change while windows are open, theme off
- [ ] Beta built from the commit, main app untouched, film types still open in ISA Player
- [ ] This skill, the README and ACCEPTANCE.md say what is true now

## Not done

- Before a merge into `main`: `round5test.py`, `round6test.py`, `agenttest.py`, `subcheck.py`, `zoomsuite.sh`, `subtest.sh` and `titletest.py`
  haven't been run on this branch. After the merge, remove every trace of the Beta.
- `regress.py` fails one check (B on a film without black bars) with and without themes.
