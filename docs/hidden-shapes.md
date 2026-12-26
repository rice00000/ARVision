# Hidden Shapes

`trials/stir/`. See-through shapes of one colour lie across each other. A card shows one of them alone. The child finds it in the heap and pinches it.

**Why:** people who have just gained sight see the bits that crossing shapes make, not the shapes. Moving things is what joins the bits up ([Ostrovsky et al. 2009](https://doi.org/10.1111/j.1467-9280.2009.02471.x), Project Prakash).

- **Wave:** one whole shape sways, a different one each time.
- **Steps:** 2 → 5 shapes, and the sway shrinks from 3.5 cm to 4 mm, until the child must see the shape almost still.
- **Shown:** up to step 3, in the first round without help, a pale hand waves twice and one shape goes with it (`v_taught`; these are not in `waves`).
- **Card:** a pinch on it is no answer; the guide says to look below.
- **Help:** it waits while the child moves each shape once. The asked shape sways by itself, then also turns gold.
- **Wrong pick:** the whole of what was picked shows in grey.
- **Log:** `waves` is how many waves the round took (0 = found while still), `picks` the shapes pinched, `shapes` what was there.

Pictures: `tools/stir_shots.tscn`. Tests: `tests/stir_test.gd`, `tests/sim/test_stir.py` (every body reaches the whole heap).
