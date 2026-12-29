# Data for the research team

[Staff page](staff-page.md) → **Data**: choose a child or all, then what to download (a ZIP, with this page in it).

| Download | What is in it |
|---|---|
| **Results** | `rounds.csv` (one row per round, every game; start here), `sessions.csv` (one row per visit), `picks.csv` (every pick) |
| **Head and hands** | the same, and `movement.csv`: where the head, palms, index and thumb tips were during rounds |
| **Everything** | the same, and `raw/<save>/`: progress, logs and [recordings](trajectory.md) (MCAP, opens in Foxglove). Take this after every visit as the backup |

"Saved" on the page means every byte arrived. Removed saves are still included.

Ordinary play records behaviour automatically, including games the child chooses. Turning **Hand recording** off leaves the round, choice and event logs on. It stops continuous MCAP recordings. All three downloads include `sandwich_views.csv` wherever sandwich observations are available, and `balls.csv` wherever a child played ball. Use **Everything** for the original events, including game selection and unscored actions.

## Research mode

Each [staff-led experiment](staff-page.md#research-mode) belongs to the selected save. One child can have many experiments. Ordinary play stays in the top-level tables. Open the ZIP's **research/** folder for the separate tables.

- **sessions.csv** has one row per experiment. Use `run` to distinguish experiments on the same day. `status` is `active`, `completed` (staff ended it), `restarted` (staff started over), or `interrupted` (no recorded end). A completed experiment can include an early stop.
- **rounds.csv** and **picks.csv** include `run`, `status` and `group`. Each dispatched group starts its own sequence of rounds. Use the actual `step` on each round. Research day 1 is the first research day for this save.
- **balls.csv** also has `run`, `status` and `group`.
- **movement.csv** in the head and hands download includes `run`. Match samples to rounds by `run` and `round_id`.
- **Everything** includes the original events and recordings under `raw/<save>/research/<run>/`. The events include assignments, manual changes, pauses and stops.

In the raw logs, `instruction_repeated` records a repeated practice instruction with `round_id`, elapsed `seconds` and `source` (`idle` or `staff`). It leaves the attempt count, hint level and first-try status unchanged.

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
| `outcome` | solved, wrong (ended on a wrong answer), timed_out, skipped (staff), stopped (the ✕ or staff ended the game), restarted (staff moved the child to another step), left (app closed or scene changed; the first answer is kept), playing (still going on when you downloaded) |
| `first_try` | solved with no wrong answer and no help of any kind; always 0 where `help_shown` is 1 |
| `first_answer_right`, `first_answer_seconds` | the first answer, before any feedback. In games with several things, the first thing |
| `first_answer_help` | help level when it was given; 0 = none yet |
| `first_answer_choices` | how many answers there were to choose from, so chance = 1 / this; empty where it is not a choice among a few (butterflies, Turn to fit) |
| `seconds` | the whole round, pauses left out |
| `answers`, `wrong` | answers judged; accuracy = 1 − wrong / answers. Do not compare it between games: chance differs |
| `fumbles` | times the hands did not do it, so there was no answer: let go outside every place, hand lost from sight, ball let go too early. Fewer = better at using the hands, not at seeing |
| `help_shown` | 1 = the step shows help from the start |
| `hints`, `asked_help`, `staff_hints` | highest help level, whether the child raised a hand when help was possible (in the dots: once the ball is taken; `help_asked` in the log has every time), hints staff gave |
| `pet_on` | 1 = the pet and its presents were on in this round |
| `view`, `size_scale` | the filter and the [vision profile](vision-profile.md)'s size |
| `eye_distance_m` | mean distance from the eyes to the middle of the task |
| `size_m`, `size_deg` | the thing (or dot) and its visual angle at that distance; empty in games with no size setting |
| `v_...` | the game's own settings: `v_coherence`, `v_things`, `v_clutter`, `v_seed`... as they were at the first answer (after a wrong throw the dots can go another way). In the dots `v_coherence_shown` is the share really going together at that throw (1 = help was on), `v_look_seconds` how long the child watched, `v_throw_degrees` how far off the throw was |

## sessions.csv

One row per visit, also when the app stays open from one to the next. `minutes`: to the goodbye, headset off left out. `pet_arm`: on, off = no rewards, changed = staff switched it during the visit (`pet_on` in `rounds.csv` has each round). `pet`: which one, empty = none chosen yet. `presents`: given in this visit.

## picks.csv

One row per thing chosen: `try` counts them in the round (`round_id`), `choices` = how many were left to choose from, `help` = the help level then. In the matching games the last thing has 1 choice: leave it out of accuracy.

For sandwiches, `layer` counts the starting toast as 1, so the first filling is 2. `layer_try` starts at 1 on each layer. `layer_first_attempt` identifies its first answer and `layer_errors` counts mistakes on that layer through this answer. Use `correct` and `help` on that same row. Missing evidence in earlier builds leaves cells blank.

## sandwich_views.csv

Use `save` and `round_id` to link observations to rounds. In `research/sandwich_views.csv` also use `run` and `group`. Match `answer` to `try` in the corresponding picks file. Each row includes local `time`, `unix_seconds` and active round `seconds`. A stopped round can have observations without an answer.

- `sample_mode` is `layered`, `whole` or `multi_angle`. `observation_mode` is `fixed`, `preset` or `free`. These also appear as `v_sample_mode` and `v_observation_mode` in rounds. Check `v_sample_demo`, `v_sample_offsets_mm`, `v_sample_preset_deg` and `v_sample_turns` (child turns only) when comparing groups.
- `event` marks the initial pose (`start`), a turn request (`turn`), an intermediate change (`head` or `rotation`), the end of a turn (`settled`), the end of the introductory tilt (`tilted`) or a scored release (`answer`). `source` identifies the most recent stand motion (`none`, `demo`, `preset`, `child`). `goal_deg` is the requested turn. `yaw_deg` and `pitch_deg` are actual stand angles in degrees, with yaw zero at the starting orientation.
- `x_m,y_m,z_m` give head position in metres relative to the stationary sample centre. Positive axes point right, up and out from the front toward the child. `qx,qy,qz,qw` give head orientation in the same frame. The frame stays still as the sample rotates. Head orientation alone does not establish gaze.
- Intermediate events occur at least 0.18 seconds apart when the head shifts by 2.5 cm, its forward direction changes by 6° or sample yaw changes by 8° since the last record. Start, motion boundaries and answers are recorded separately. These observations remain available with MCAP off. For continuous motion use [Hand recording](trajectory.md).

## balls.csv

One row per ball in [Play Ball](play-ball.md). `round_id` links it to its round, `ball` counts the balls in that round. A ball still on its way when the round was stopped is not in it.

| Column | Meaning |
|---|---|
| `kind` | `delivery` = it came to be caught; `warm_up` = the first one, lying in front of the child; `gift` = rolled up after three misses. Use `delivery` for catching |
| `attempt` | which delivery of the round, 1 to 3. The same path each time |
| `way` | roll, bounce or air |
| `size_m`, `colour`, `pattern`, `rattle` | the ball. `rattle` 0 = silent |
| `set_by_staff` | what staff had fixed for ordinary play (`size seconds colour`...); empty = the game chose. Leave size and speed rows out when you compare steps |
| `flight_seconds`, `distance_m` | from where it sets off to where it should be met |
| `from_x_m`, `to_x_m`, `to_height_m` | where it starts and arrives, from the middle of the runner (right is positive), and the height of its centre over the table |
| `ring` | 1 = the ring showed where it would arrive |
| `caught`, `hands` | caught or not, and left, right or both. For a miss, the hand that came nearest |
| `late_seconds` | when a hand met it, or was nearest, against when it should have been met. Below 0 = early |
| `gap_m` | nearest a hand came to a missed ball's surface. Empty = no hand was seen |
| `hand_travel_m` | how far that hand was from where it was when the ball first hopped. **Under 0.04 the ball ran into a resting hand:** not a catch the child made |
| `head_off_deg` | mean angle between where the face pointed and the ball as it came. Not gaze |
| `throw_...` | the throw of that ball: hand, seconds held, speed, how far the hand pushed, degrees off the stones (right is positive) and allowed, distance, hit, stones left. Empty = not thrown |

In `rounds.csv`, `v_caught_on` is the delivery that was caught, 0 = none.

## movement.csv

`seconds` since the round began, on the same clock as `first_answer_seconds`: pauses and the teaching hand are left out (12 a second; every frame when Hand recording is Full), then `_x _y _z` of each point in metres, measured from the child's eyes when the seat was set: x right, y up, z behind. A new `segment` = the seat was set again. Empty = the hand was not seen.

## Reading it

- Difficulty adapts, so raw accuracy stays near the same level by design. Compare rounds at the **same step or setting**, or the step reached. With Size at ×1.25 or more, steps 3–4 of Similar Shadows and 4–5 of Clutter Search are the same (the shelf holds nothing bigger); at ×2, steps 3–4 of Steady Flow and 1–2 of Mixed Flow. `v_size` and `v_dot_radius` show it.
- A better game score can be practice with the game. Improvement in vision needs a control group and check-ins on new things. [Check-ins](check-ins.md) are parked now, so `check_in` is 1 only in session plans with probe blocks and Turn to fit's last question.
- A game the child has never played starts half as far up as they got on the others of its kind ([adaptive levels](adaptive-levels.md)), so the first steps of two games go together by design.
- `first_answer_seconds` includes the reach or throw and the guide's words. It is not a button-press reaction time.
- `size_deg` is geometry, not a calibrated display measurement. Quest 3 has no eye tracking.
- Empty cell = not measured (older build or no answer), never 0.
