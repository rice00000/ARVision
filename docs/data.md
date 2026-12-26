# Data for the research team

[Staff page](staff-page.md) → **Data**: choose a child or all, then what to download (a ZIP, with this page in it).

| Download | What is in it |
|---|---|
| **Results** | `rounds.csv` (one row per round, every game; start here), `sessions.csv` (one row per visit; `pet_arm`: on, off = no rewards, changed = staff switched it during the visit; `pet`: which one, empty = none chosen yet), `picks.csv` (every pick) |
| **Head and hands** | the same, and `movement.csv`: where the head, palms, index and thumb tips were during rounds |
| **Everything** | the same, and `raw/<save>/`: progress, logs and [recordings](trajectory.md) (MCAP, opens in Foxglove). Take this after every visit as the backup |

"Saved" on the page means every byte arrived. Removed saves are still included.

## Before a study

- **Name each save with the study code (P07), never the child's name.** The name is the `child` column in every export; `save` (s1, s2...) repeats across headsets.
- **Keep in the lab's own sheet, by study code, not in the app:** date of birth, sex, diagnosis, surgery date and age at surgery, each eye, lens or glasses, nystagmus, acuity and contrast sensitivity with test dates, study group (training or control).
- Set the headset to **play** (staff page → Setup → Developer). Leave rows with `mode` = dev out of the analysis.
- `time` and `day` use the headset's clock and time zone: set them right.
- Set the headset to stay awake ([how](staff-page.md#off-the-head)).

## rounds.csv

| Column | Meaning |
|---|---|
| `child`, `save`, `day`, `time`, `session` | who and when; day 1 = first day played |
| `version`, `device`, `mode` | build, headset, dev or play |
| `check_in` | 1 = no help, moves no level |
| `trial`, `skill`, `ladder`, `level`, `step`, `steps` | the game and how hard: level 0–1, step on its [ladder](adaptive-levels.md) |
| `round_id` | the same round in `movement.csv` |
| `outcome` | solved, wrong (ended on a wrong answer), timed_out, abandoned (skipped, stopped or restarted by staff), left (app closed or scene changed; the first answer is kept), playing (still going on when you downloaded) |
| `first_try` | solved with no wrong answer and no help of any kind; always 0 where `help_shown` is 1 |
| `first_answer_right`, `first_answer_seconds` | the first answer, before any feedback. In games with several things, the first thing |
| `seconds` | the whole round, pauses left out |
| `answers`, `wrong` | answers judged; accuracy = 1 − wrong / answers |
| `help_shown` | 1 = the step shows help from the start |
| `hints`, `asked_help`, `staff_hints` | highest help level, whether the child raised a hand when help was possible (in the dots: once the ball is taken; `help_asked` in the log has every time), hints staff gave |
| `view`, `size_scale` | the filter and the [vision profile](vision-profile.md)'s size |
| `eye_distance_m` | mean distance from the eyes to the middle of the task |
| `size_m`, `size_deg` | the thing (or dot) and its visual angle at that distance; empty in games with no size setting |
| `v_...` | the game's own settings: `v_coherence`, `v_things`, `v_clutter`, `v_seed`... as they were at the first answer (after a wrong throw the dots can go another way) |

## movement.csv

`seconds` since the round began (12 a second; every frame when Hand recording is Full), then `_x _y _z` of each point in metres, measured from the child's eyes when the seat was set: x right, y up, z behind. A new `segment` = the seat was set again. Empty = the hand was not seen.

## Reading it

- Difficulty adapts, so raw accuracy stays near the same level by design. Compare rounds at the **same step or setting**, or the step reached. With Size at ×1.25 or more, steps 3–4 of Similar Shadows and 4–5 of Clutter Search are the same (the shelf holds nothing bigger); at ×2, steps 3–4 of Steady Flow and 1–2 of Mixed Flow. `v_size` and `v_dot_radius` show it.
- A better game score can be practice with the game. Improvement in vision needs a control group and check-ins on new things. [Check-ins](check-ins.md) are parked now, so `check_in` is 1 only in session plans with probe blocks and Turn to fit's last question.
- `first_answer_seconds` includes the reach or throw and the guide's words. It is not a button-press reaction time. The dots also log the seconds of dots before the throw (`look_seconds`, raw log).
- `size_deg` is geometry, not a calibrated display measurement. Quest 3 has no eye tracking.
- Empty cell = not measured (older build or no answer), never 0.
