# The look: what each theme is made of

Lengths are design units (`u`): 1 u is 1 pt at the info bar's normal size.

## Ghost Rider

| | |
|---|---|
| Material | Blackened biker leather over steel: grain, a pressed welt inside the edge, a hot seam along the lower lip |
| Light | Only its own heat. Hot end yellow-white, then orange, then dull red. Labels `#EFE7DE`, warmed by the heat under them |
| Rest | A low burn of 6 to 8 u along the played chain, hottest at the wheel; faint haze, an ember every second or two, a thin grey wisp |
| Hover | Cracks warm up under the pointer. No flame |
| Press (Ignite) | Catches in about 0.2 s where you press. A char front spreads, its cracks glow, flame roots in them, tallest there, tapering before the corners. Cools slowly |
| Play | A drilled brake rotor: spins, the friction ring heats outward with temper tint, holes glow, sparks fly off |
| Skip | Steel ring; temper colours sweep in the skip direction, sparks leave at a tangent |
| Timeline | A steel chain, red-hot behind a forged wheel. Links catch one after another. What isn't played stays cold |

## Doom

| | |
|---|---|
| Material | Forged dark iron, bevels, rivets, a channel engraved inside the border |
| Light | Green **from inside the cuts**, a faint sheen on the iron's texture, rivets that catch it. Labels `#E1E8E4` |
| Rest | Low, slow dark smoke with thin green filaments, hugging the bar. Quieter than Ghost Rider on purpose |
| Hover | The channel lights a little near the pointer |
| Press (Channel surge) | Two bright heads race round the channel from the press, meet after 0.35 s, rivets flare, runes pulse once; it cools unevenly |
| Play | A seal: runes light in order round it, light in the gap |
| Skip | An engraved dial, runes lighting in the skip direction |
| Timeline | An iron rail with a deep channel; a packet of light travels to where you land. The knob is an iron stud with a green core and runes |

Never in Doom: flame shapes, a neon outline, a green tint over the whole face, runes that look like text.

## Effects

Shapes: **plate** (wide button), **cell** (flush in a pill, panel or capsule), **ring** (round icon), **disc** (play).

- **Ghost Rider, 14 for buttons:** Ignite, Ember burst, Tyre-skid, Chain lash, Ash crumble, Hellfire ring, Exhaust backfire, Heat shockwave,
  Flame wipe, Molten drip, Spark grinder, Cinder spiral, Penance glow, Chain wrap.
- **Doom, 12:** Channel surge, Rune seal, Hand blast, Smoke engulf, Eldritch lightning, Sigil orbit, Forge strike, Hex shield, Arcane chains,
  Spectral wisps, Energy vortex, Glyph inscription.
- **Timeline:** Link ignition, Flame wake, Spark spray, Heat shockwave / Channel surge, Sigil landing, Lightning run, Smoke burst.
- **Volume:** Heat fill, Spark trail, Flame lick / Energy fill, Rune ticks, Smoke trail.

One sentence on each, and every dial with its range, is in `FX` in `src/la.js`, and the same in `ISAThemeTables.swift`. `SIG` holds each control's
default; neighbours always differ.

**Dials.** Shared: duration, delay, echoes and gap, motion curve, strength, reach, glow, sparks, smoke, mirror, own colour, level at rest.
Play adds rotor spin and heat (or rune glow). Each effect has up to three of its own. Theme-wide: flame height or plume, flicker, wind,
turbulence, embers or motes, smoke. Six presets and six colours per theme, plus any colour.

## How it is drawn

One picture per frame, in layers from back to front:

1. **Shader** (`fs.glsl`): containers, plates, rings, disc, rail, all heat and light, flame, smoke. Each control is a rounded box or
   circle described by distance functions (`sdRR`), so one effect fits every shape.
2. **Drawn layer** (`ld.js`, `ISAThemeCanvas.swift`): what needs sharp shapes: sparks, embers, chain links, lightning, sigils, runes.
3. **Icons and text**, always on top, drawn by the bar itself.

Techniques worth reusing:

| For | Do |
|---|---|
| Fire colour | Emission per channel = heat raised to a power, then `1 - exp(-s·E)` (`bbP`). Own colours work by changing the powers, so they still go white-hot |
| Flame | `fuelRect`/`fuelCirc` say how much fuel each edge point has; warped `fbm` noise is cut against it. The height depends on fuel |
| Cracks | Voronoi cell borders (`vor`), glowing by the distance behind the char front |
| Arc without a seam | `arcCov`: an arc growing both ways from a point, ends feathered about 25° |
| Smoke | Low-frequency noise as *cover* (darkens), thin filaments as *light*. Clamp it to 20% over the rail so progress stays readable |
| Heat haze | Move the point where the control's own surface is sampled. Draw no rings |
| Temper steel | Bands by distance from the hot point: straw, bronze, purple, blue; only the core glows |
| Containment | `cm`: a mask from the control's distance, 8 u on cells and rings, 12 u on plates, never above the timeline |
| Natural variation | A hash per link or segment for its cooling rate. Random numbers only when a particle is born, never per frame (it flickers) |
| Curves | Ignite 150 to 250 ms, decay 1 to 3 s |
| Doom in other colours | A 3×3 colour matrix (`GM`) on all greens |

Faults that look fake at once: straight edges, even-width bands, a bright line along the bottom of a flame, hard ends, uniform outlines,
evenly spaced sparks, flat-coloured shapes, everything the same height.

## The dial test

`tools/sweep.sh` draws each effect with a dial at its lowest and highest, at five moments, with the same random numbers, and compares:

- `df`, the mean difference, must be 1.5 or more, **and**
- the changed area grows 1.6×, or (Sparks) twice the sparks, or `df` is 3 or more (Glow: 5 or more).

Then look at the pairs. A dial that fails is hidden for that shape: `H` everywhere, `P` plates only, `R` not on rings, `D` not on the disc
(`AUTO` in `ld.js`, `hidden`/`platesOnly`/`notOnRings`/`notOnPlay` in the tables). The Settings page asks `ISATheme.dials(…)`.

## Iron Man

An engineered suit of armour. Warm metal against cold light is the signature; no helmet, face, logo, fire, runes or smoke.

- **Plates:** dark candy-red lacquer over metal in a gold bezel, a centre plate that carries the label and bands above and below cut into segments, over a
  dark cavity. Everything is a height field in the shader: effects move plates and light, the look follows from shading.
- **Rest:** almost no light. Seams breathe, now and then a glint. Containers are gunmetal so the red stays the focus.
- **Play:** an arc reactor with ten copper coils; it powers up on play and down to a low hum on pause.
- **Timeline:** an armoured rail with a charged conduit and a repulsor (or small reactor) as knob.
- **Effects:** ids 50 to 63 on buttons (51 and 58 were cut), 70 to 72 timeline, 80 to 82 volume. Default press: the plates part, light floods out, they lock.
- **What seven review rounds taught:** light squeezed into a thin seam reads as a line, so let an effect use the whole face and hold it back softly behind the
  label; judge over the whole press at 1x; an effect that stays under 8/10 after two honest tries is cut.
