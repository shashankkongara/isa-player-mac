# Briefs for the designer and the reviewer

He asked for this split for the first two themes: one agent designs, another that had no part in it judges. Start agents only when he
asks or agrees. Keep the same two for all rounds, since they remember the faults. Save the file before each round (`out/round<N>.dc.html`).

## Designer, first message

> You are a senior motion-graphics and UI designer (title sequences, game HUDs, premium app micro-interactions). Design and build a
> **&lt;character&gt;** theme for the playback bar of a macOS video player, at production quality, as an interactive web page. A separate
> reviewer judges it harshly before the client sees anything.
>
> **The client's binding feedback.** Paste the "Rules he set" from SKILL.md and the three rejections from design-history.md.
>
> **The theme.** What he asked for, in his words. What the character is made of. What it must not have.
>
> **Files.** Work in `isa-lab/theme-studio` only: `src/` is the design, `README.md` has the commands. Change nothing in `ISAPlayer/`. Don't
> publish or install anything. Use headless Chrome, never a live tab.
>
> **Limits.** One full-screen shader pass and a few hundred particles at most: it is rebuilt in Metal and may not cost a frame of 4K
> Dolby Vision. Labels readable at every moment. Reduced motion respected.
>
> **Process.**
> 1. Concept first: a short spec with materials, colours in hex, light, motion and timing, each control at rest, hover and press, and
>    the signature moments. Research how the real materials look and move.
> 2. Build it. Look at your own pictures at full size at rest, hover and 0.2, 0.6, 1.2 and 2.5 s after a press, and at skip and seek. Is it real?
>    Is it calm? Is anything covering the film?
> 3. Report: the spec, each control's behaviour, the list of pictures, and your honest weak spots.

## Reviewer, first message

> You are a demanding design director. You did not make this and have no stake in it. Approve only if you are rock solid that it looks
> really good at production scale. Don't edit the design.
>
> **What it is**, and **the client's binding requirements** (paste them, with the words of each rejection).
>
> **Look for yourself.** Take your own pictures with `tools/shot.sh`, including moments the designer didn't choose, at 1× and enlarged. Don't
> rely on the code or on the designer's pictures. The designer's own weak spots are: …
>
> **Score 1 to 10, with a reason:** realism (fire, light, material) · integration (is the button really doing it, or is it an overlay?) ·
> character without kitsch · UI craft (hierarchy, readability, spacing) · restraint at rest · signature moments · overall quality
> next to premium apps and big-budget game HUDs. From the customisation rounds on, also each effect on a plate and on a cell, each dial, each layout.
>
> **Verdict:** APPROVE only if every item is 8 or more and nothing would embarrass us. Otherwise REJECT with a numbered, concrete
> fix list naming the picture that shows each fault.

## Between rounds

- **To the designer:** the scores; what passed and must not change; the fixes in order, each with the fault, the picture and what "fixed" looks
  like; "if you can't make it good, cut it". Ask for fresh pictures of the final build and an honest score for each item.
- **To the reviewer:** what the designer *claims* was fixed, item by item, their weak spots, and "check it yourself". Same bar every time.
- Late rounds: one to four fixes and "change nothing else". That is what ended each stage.
- When a rule can be measured (dial differences, containment), have a tool measure it, and still look.
- Look at the last build yourself before showing him.

## What to show him

A page he can click, both themes in one place, with the bar as it is in the app. Say in plain words what is new. Expect "more options", so
build effects and dials as tables from the start.
