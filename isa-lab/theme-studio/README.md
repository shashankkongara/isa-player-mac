# Character theme studio

The web design that Ghost Rider and Doom were made in, and the scripts that carry it into the app. The full story
(research, design rules, review rounds, app integration) is in `.claude/skills/isa-player-themes/SKILL.md`.

| Folder | What |
|---|---|
| `src/` | The design: `fs.glsl` (the picture), `la.js` (effects, dials, presets, colours), `lb.js` (input, saving), `lc.js` (time, presses, particles), `ld.js` (drawn layer, editor), `body.html`, `style.css`, `head.html`, `canvas.json` |
| `tools/` | Build the page, take pictures, measure the dials |
| `port/` | `tomsl.py` and `tables.py` write `ISAThemeShader.swift` and `ISAThemeTables.swift`; `render.sh` draws the app's own theme code without a window |
| `out/` | Everything generated (not in git) |

```
python3 tools/build.py                          # out/h.html: open it in any browser. out/Main.dc.html: the design canvas page
python3 tools/testpage.py                       # then, one chosen moment:
tools/shot.sh play "gr|press|play|0.35" 2 760   # out/shots/play.png
tools/thumbs.sh                                 # optional: pictures in the effect picker
tools/sweep.sh                                  # long: which dials change nothing
python3 port/tomsl.py && python3 port/tables.py # design -> app
W=1100 H=200 port/render.sh bar out/bar.png 2 gr:info:play:0.35 dd:capsules:isa:0.4
```

Needs a Mac with Google Chrome (pictures) and Xcode (`render.sh`). Nothing to install.

## heroes/: four original hero themes (design stage, not in the app)

Titanwright, Silkstrider, Riot & Ruin and Nightbell: own names, shapes and colours, not any known character. Open `heroes/index.html` in a
browser. One shader per theme (`titan.js`, `silk.js`, `riot.js`, `bell.js`), shared helpers in `common.js`, effects and dials in `data.js`,
the page in `studio.js`. `BRIEF.md` has the rules, `RESEARCH.md` the findings with their sources. Pictures and the dial test: `shot.js`
(needs Node and Playwright). Each control is one small quad, so the shaders can move to Metal control by control.
