# Tidy up

`trials/tidy/`, the alchemy table's game. Things fell off the shelf; each cubby shows what belongs there on a printed sticker. Put everything back. It replaced "find the toy I name" in the adventure; `trials/find` stays for session plans.

The former Outline Match card now opens [Ready to Study](study-desk.md). **Bookshelf Match** uses the same five objects with clear 3D glass shapes inside the cubbies. [Make a Sandwich](sandwich.md) practices copying a stack from a 3D sample.

- **Play:** reach and pinch a thing, carry it into its cubby, then release. It keeps its contact point and turns with the hand. Right: it drops onto the board where it was let go (no pull to the middle), in front of its sticker; wrong: it goes back with shape/size/colour feedback. Release elsewhere, tracking loss or pause returns it unscored. Brief pinch dropouts (0.12 s) are ignored. All things back ends the round.
- **Stickers** (axes `match`, `outline`): slate-gray silhouettes and outlines on matte paper, shadows of one shape in sizes a quarter apart, or one shape in colours. `things` (1-6); `alike` puts look-alikes among a few shapes, six bring both pairs.
- **Wood grain** by Rob Tuytel, [Poly Haven Plywood](https://polyhaven.com/a/plywood) (CC0).
- **Odd Color L1–L2:** pinch the different-coloured block among three. A blank cubby gets an outline after the right choice. `log2_colour_gap` sets how far apart the hues are (-1: opposite). Picks and placement are logged separately.
- **Odd Color Adaptive:** one pinch per round, on an endless ladder of narrowing hue gaps. Play until **Menu → End practice**.
- **Clutter** (axis `clutter`): that many junk bits (sticks, coins, scraps; fit no sticker, cannot be picked) lie among the things, which are scattered at random instead of in a neat row. A pinch on junk is no answer; the guide says so and `v_junk_pinched` counts it. Trains picking a thing out of a messy scene.
- **Placement:** the 3 × 2 shelf faces the work surface and uses its near edge, with a seated reach limit. A virtual bench works without a table. Stickers are upright on each cubby's back wall, just above the board. A thing counts as in when its middle is inside the cubby (or 1.5 cm short of its mouth).
- **Help:** 1 the thing hops and its sticker wiggles; 2 its cubby shines and the guide says so. It follows the thing in the hand, and goes once that is home: the next is the child's own to find. On the first steps of a [ladder](adaptive-levels.md) both show from the start.
- **Measured:** each put is a pick (`target` = sticker, `picked` = thing) and a `put` line in the log; `first_try` = all back with no wrong put and no help.
- **Hands:** actual fingertip and pinch joints; no virtual hand models; pointing beams appear only for UI. In passthrough the headset's own hand mesh, posed by the joints, clears whatever virtual thing is behind the hand (`rig/hand_reveal.gdshader`), so the real hand stays in front of the shelf; things in front of it still cover it. Menus are drawn over everything (no depth test); a second reveal pass after them clears them where the hand is.
- **Not yet:** checked on a headset (hand reveal, pinch tolerance, reach).
