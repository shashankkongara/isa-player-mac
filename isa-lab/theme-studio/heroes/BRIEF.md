# Brief for designers and the reviewer

Original hero themes for the playback bar of a personal macOS video player. Client's words: "very creative with a lot of options",
"state of the art". Binding rules he set on the earlier themes:

1. The control itself does it. Never an overlay pasted on a button, never the same effect recoloured.
2. No skulls, no faces, no copied pictures or logos. These four are ORIGINAL: no known character's costume, mask, emblem, prop, name or colours.
3. Effects stay on their control plus 8 to 12 u. Icons and labels are drawn on top in white and must be readable at every moment.
4. Calm at rest, heavy when used. A film is playing.
5. Every dial must visibly do something (`node shot.js dials <theme>`: anything WEAK needs fixing).
6. Same quality on a 44 u cell and a 48 u ring as on a wide plate.
7. Reduced motion shows a still. One quad per control, no textures, WebGL1; loops with constant bounds; cost matters (it goes to Metal later).

Files: `common.js` (helpers, uniforms), one shader per theme, `data.js` (effects, dials, colours, presets), `shot.js` (pictures; usage in its
first lines), `RESEARCH.md`. Look at pictures at 1× as well as 2×. Faults that look fake: uniform outlines, straight edges, even spacing, flat
colours, everything the same height, neon rims.
