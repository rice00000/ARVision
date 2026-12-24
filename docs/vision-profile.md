# Vision profile

Each child's save holds how the game should look and feel for them (`core/vision.gd`, autoload `Vision`, key `vision` in `save.json`). Staff edit it on the [staff page](staff-page.md) (More → How it looks); every change shows at once, is saved, and is logged.

| Setting | Effect | Range |
|---|---|---|
| Filter | The child's passthrough view: contrast, brightness, colour (saturation), dim, spotlight. Start from a filter (also black and white, edges) and adjust; a hand edit is titled "Custom". | as `View` |
| Start from | Applies a profile preset from `content/vision/` (filter and the three scales). | Normal, Low acuity, Light sensitive, Focus |
| Size | Times every axis tagged `scaled_by = &"size"`: find (up to 0.14 m), tidy (up to 0.075 m, so the biggest thing still fits its cubby) and the moving dots. | ×0.75–2 |
| Help wait | Times the wait for help: ×0.5 = twice as soon. Help that shows from the start, or only on request, stays so. | ×0.5–2 |
| Time | Times `time_limit`. | ×1–3 |
| Reset to normal | Everything back to neutral. | |

**Rules.**
- A block with its own `Block.view` (filter A/B in session plans) shows that view; the child's filter applies everywhere else (world, intro, blocks without a view). The page says when a block's view is in charge.
- Probes use the child's profile too, so pre and post match for that child. Each `block` log line carries the whole profile with its `revision`; two probes with different revisions ran under different profiles.
- Changes are `vision_changed` events with `before` and `after`. Difficulty is separate ([ladders](adaptive-levels.md)).
- A new child starts neutral.

**Add a preset:** a `VisionPreset` `.tres` in `content/vision/`, listed in `Facilitator.vision_presets` in `main.tscn`.

**Grow another axis with size:** set `scaled_by = &"size"` on the `TrialAxis`, and `scaled_max` where the layout stops fitting.

**Not yet:** desk, bookshelf, sandwich and butterflies have no size axis, so Size does not change them. Filter values are Meta's passthrough units and need checking with the headset worn.

Tests: `tests/vision_test.gd`.
