# Play Ball

`trials/ball/`, task `content/tasks/play_ball.tres`. A ball comes to the child. They catch it and throw it at seven flat stones. Made so that the team can watch children do the most ordinary thing with a ball, and change the ball while they watch.

## Why this ball play

What a seated child who gained sight late can do on the first try, and knows from home:

| Play in India | Known | Needs | Choice |
|---|---|---|---|
| **Roll a ball to and fro** | everywhere, from the youngest age | one hand on the ball; it moves slowly, on one plane, along the table | **level 1** |
| **Bounce and catch** | everywhere | where it will come down | **level 2** |
| **Throw and catch** (catch-catch, part of cricket) | everywhere | depth and timing in the air | **level 3** |
| **Lagori** (pithu, satoliya, seven stones) | played across the country under many names | one throw at a pile of stones | **the target**, without the running |
| Cricket with a bat | the best known game | a bat, a swing timed to a small fast ball, standing | left out |
| Football, kho-kho, dodgeball | well known | legs, running, a team | left out: the child sits |
| Marbles (kanche) | well known | a fine flick at a very small thing | left out: too small to see and to track |

- **Blind cricket** is why the ball rattles. Its ball has bearings inside, is bowled underarm along the ground and is heard before it is seen. A child who went to a blind school may have played it. Staff can switch the sound off to ask what sight alone does.
- **Size, speed and height decide whether a child catches a ball.** The studies on ball colour disagree and mostly find little, apart from contrast with what is behind it. So the steps change size, side and speed, one at a time. Colour and pattern change by themselves and are logged.
- We found no survey of how many children play each game, and no published study of children treated by Project Prakash catching a ball. The table is our judgement: ask the local team.

Sources: [blind cricket](https://en.wikipedia.org/wiki/Blind_cricket) and [in India](https://www.thebetterindia.com/93705/cricket-for-the-blind-india-visually-impaired-empowerment/), [lagori](https://en.wikipedia.org/wiki/Lagori), [ball size and catching (Isaacs 1980)](https://pubmed.ncbi.nlm.nih.gov/7443379/), [(Payne 1982)](https://doi.org/10.2466/pms.1982.54.3c.1183), [ball and background colour (Belka 1985)](https://journals.sagepub.com/doi/10.2466/pms.1985.61.3.1011).

## How it plays

- **The child starts.** The first ball lies in front of them. A hand on it takes it, with no pinch. A push away from the body throws it.
- **Then a ball comes** from beside the stones. It hops twice in place, so the child hears and sees where it is, and sets off. A hand on the ball, or in its way, catches it. Two hands work too.
- **Throw it at the stones.** Two fall at each hit, the last three together, and ring Sa, Re, Ga, Ma, Pa, Dha, Ni. Then they stand up again. A throw within about 20° hits. A wide one hits nothing and costs nothing.
- **A missed ball comes again** the same way. After three misses it rolls up and stays, so every child gets to throw. That round counts as not solved.
- **Help** is a ring where the ball will arrive. It is there from the start on the first step.
- **Three levels, eight balls each:** Rolling Ball, Bouncing Ball, Flying Ball. Each has its own [ladder](adaptive-levels.md): a 24 cm ball to the middle in 3 seconds, up to a tennis ball to either side in 1.2.

A ball that runs into a hand lying still is caught, but moves the child no step.

## Changing the ball

**Now → Ball** on the [staff page](staff-page.md), while the child plays:

| | Choices |
|---|---|
| **Size** | 5, 7 (tennis), 10, 13, 16, 20, 24 (football) or 30 cm, or follows the step |
| **Colour** | yellow, white, orange, red, pink, green, blue, purple, or changes each round |
| **Pattern** | plain, striped, or changes each round |
| **Speed** | 4, 3, 2.2, 1.6 or 1.2 seconds to reach the child, or follows the step |
| **Sound** | rattles or silent |

A change starts with the next round and lasts until staff change it back or another child plays. While staff set size or speed, the child's step waits. The same lists are in the form of [Research mode](staff-page.md#research-mode), where they hold for the group being sent.

Every colour stands out from the navy runner, but not equally: white 16 to 1, yellow 12, orange 7, green 7, pink 6, blue 4.4, red 4, purple 3.6 (luminance contrast worked out from the colour values, not measured in the headset). A difference between colours can be a difference in contrast. For the easiest ball to see, choose white or yellow. Stripes are cream on most colours, blue on yellow and teal on white.

More colours: `PlayBall.COLOURS` and `BallSettings.FIELDS`, in the same order. `tests/ball_test.gd` compares them.

## What is recorded

`balls.csv` in every download has [one row per ball](data.md#ballscsv): what it was like, whether and with which hand it was caught, how early or late, how near the nearest hand came to a missed one, and how the child threw it. Head and hands are in the [recordings](trajectory.md), with the ball (`play_ball`) and the stones (`stone_tower`).

## Checked so far

- Simulated children of three sizes catch and throw a 30 cm ball and a 5 cm ball, every way it comes (`tests/sim/test_ball.py`). They are not a model of vision.
- `tools/ball_shots.tscn` takes a picture of each moment.

**Not yet checked on a headset:** how a catch without a pinch feels, throws at the edge of the cameras' view, whether 1.2 seconds is too fast, whether the ball seems to come at the face. The Hindi lines are drafts until a native speaker has heard them. The sounds are synthesised.
