# How the design came about

20 to 21 Dec 2026. The web design was approved after 17 reviewed rounds, then built into the app.

## Research

**The characters.** Searches: "Ghost Rider hellfire VFX breakdown flames embers ash look" and "Doctor Doom green magic energy VFX look
runes sorcery effects breakdown". Little was useful: mostly social posts, no real breakdowns. What was kept:

- Ghost Rider: leather that looks charred and bubbling, like tar; orange fire with dark smoke; chain; motorbike (tyres, brake
  rotor, exhaust, forged wheel). His own list: fire, embers, ash, chains, the bike. No skull.
- Doom: green sorcery, forged Latverian iron, rivets, runes on the armour. He pointed to the *Avengers: Doomsday* trailers, where
  Doom throws green energy and smoke from his hands: thick, curling, **dark** smoke with green light inside.

**How real things look.** This helped far more. Searches: "procedural fire shader blackbody temperature ramp domain warp fbm realistic
flame tongues" and "flame puffing frequency pool fire diameter f = 1.5/sqrt(D) flicker". Kept:

- Flame comes from noise bent by other noise (domain warping), rising, with separate tongues.
- Colour follows temperature. Red saturates first, then green, then blue, so hot is yellow-white and cooling goes back through orange
  to dull red. Never paint "orange".
- Flicker rate falls with size, about 1.5/√(diameter in metres) per second. Fire drawn too fast looks small and fake.
- Light adds, smoke covers. Embers have drag, cool as they age and lift with the heat.
- Steel takes temper colours before it glows: straw, bronze, purple, blue, then dull red.
- Paper and leather burn as a ragged glowing front with char behind it.

**The bar.** The four layouts were read from `ISABarDesign.swift` and `ISABarFace.swift`, so the web copy has the real sizes, buttons and order.

**His reference.** For round 12 he supplied a studio he had made with ChatGPT: "not asking you to exactly copy that", take the intention and
do better. Its faults, in his words: with duration, strength and rotor speed "it doesn't actually reflect"; its play button smoke section was confusing.

If you research again: go for physical references and shader technique first, character pages second.

## Before the reviewed rounds: three rejections

| Shown | What he said | What it taught |
|---|---|---|
| Six looks | "very basic", colour coded it to orange and green and then put a fire; flame on every button; too fast; no imagination | A recolour with a fire overlay is not a theme |
| Real flame shader above the buttons | It looks like photoshopped fire on top; the button should feel actually on fire | The surface has to burn; flame is a result |
| Doom's face rising on play | "too distracting", obstructing the screen; both poor in UI design and graphics | Character lives in the controls, not in a picture |

He then asked for a designer and a separate strict reviewer, and to see work only when it was good.

## The rounds

Scores are the reviewer's (overall). Rule: everything 8 or more, or rejected.

| Round | Result | Main faults → fixes |
|---|---|---|
| 1 | GR 5, DD 4 | Flame a rectangle with a bright base line → tallest at the press, tapering, no base line, glowing cracks in the face. Hard seam in the round sweep → feather it 20 to 30°. Doom was green fire → runes, seams, under-light, rivets. Skip trail a "sausage" → links light one by one. Rotor a glowing donut → heat spreads from the friction ring, temper tint, glowing holes, sparks |
| 2 | GR 7, DD 5.5 | Doom's flame crown removed for good. Rune rows read as a second line of tiny text → cut into the frame, hidden at rest. Flame had a dark gap to the plate → roots start inside the cracks |
| 3 | GR 8, DD 7 | Green tint over Doom's face and neon outline → light comes **out of cuts**; face stays dark iron. Rail an LED line → deep channel, travelling packet |
| 4 | GR approved, DD 7.5 | Lit channel looked like a focus ring → two bright heads race round in 0.35 s, cool unevenly behind, flare where they meet |
| 5 | Both approved | He: "very good", going in a good direction, wants more options |
| 6 | Rejected (3 to 7) | He had asked for a burning timeline, a different action per button, smoke at rest. Bar fire was separate stickers; idle effects invisible; half the actions filler |
| 7 | Close | One continuous fire rooted in the links; smoke as dark volumes; **fewer, stronger** actions. All effects moved below the label layer |
| 8 to 11 | Approved | Tyre-skid: no straight edge anywhere. Smoke engulf made a real moment. Progress is never hidden by smoke. Hand blast: turbulent, no straight rays, aimed at free space |
| 12 | Rejected | The full studio: 4 layouts, 26 button effects, dials, presets. Effects spilled onto neighbours; flat clip-art chains; weak on small cells |
| 13 | Rejected | Containment fixed. Sparks and Reach dials showed nothing; timeline effects all looked alike while dragging |
| 14, 15 | Close | Dials measured by a tool. Heat shockwave became a refraction of the control's own surface. Hand blast kept inside its own plate |
| 16 | Close | Only Glow dials failed |
| 17 | Approved | Stricter Glow test and a look by eye; 14 more hidden |

Then he said: "Good, lets take this", and asked for it in a Beta of the app, with the Settings page, lists and every option in the same look.

## In the app

- The bar, the Settings page, then the skin for every window, list, menu and message. "Anything which is option other than what
  sits in play bar", too.
- On his 4K monitor he found the graphics soft. The effects were drawn at a lower resolution to save time; they are now drawn at the
  screen's full resolution, with only smoke and glow lower (see `app-integration.md`).
- Then: clicks on the timeline flicked back and forth, small stutters when clicking options, and too long a way to change the theme. One run
  per click, drawing off the main thread, and the theme choice in Quick settings, the menu and large cards on the page
  (see `app-integration.md`).

## What cost the most time

- Judging from enlarged crops. Several "good" effects vanished, or read as a focus ring, at 1×.
- Pictures taken before the last change. Always shoot the final build.
- Too many effects at once. Quality came back when half were cut.
- Trusting "the dial works" from the code. Only comparing the two pictures showed the truth.
- Browser tabs left running the page made his Chrome unresponsive. Use headless Chrome.
