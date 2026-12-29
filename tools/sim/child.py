"""A simulated child playing whole sessions: an Actor's seated body answering with a Policy.

The policy is a test driver, not a model of vision (see policy.py). A round can
also follow a script of steps, for exact scenarios:

    right, wrong, touch    answer (touch: reach for the named toy instead of pointing; tidy: one put)
    right:left             answer with the left hand
    early, drop            throw on pickup, or move the ball up out of play (motion)
    right, wrong, wide     Play Ball: catch the ball and throw it at the stones, let it go by, or throw it past them
    help                   press B / Y
    wait:<seconds>         do nothing for a while
    freeze                 never answer: the round runs out of time
"""

import json
import math
import re

from actor import Actor
from body import PROFILES, ConstraintError, add, degrees_between, distance, dot, length, mul, sub, unit
from policy import FLOWS, Perception, Policy

READY = ("waiting", "armed")  # the motion game's ball can be taken, or is in a hand

FIND_LINE = re.compile(r"^Find the (.+)!$")
ODD_LINE = re.compile(r"^Find the (.+) with a different colour!$")
POINT_LINE = re.compile(r"^Point at the (.+) and pinch your fingers\.$")
SCAN = [0, -35, 35, -60, 60]


def perceptions():
    data = json.loads(PROFILES.read_text(encoding="utf-8"))
    return {p["name"]: Perception(**p) for p in data["perceptions"]}


class Child:
    def __init__(self, sim, body="medium", perception="typical", seed=1, actor=None):
        self.sim = sim
        self.actor = actor if actor is not None else Actor(sim, body)
        self.policy = Policy(perceptions()[perception], seed)
        self.hears = "Voice" in sim.observe()["modules"]  # unplugged, the guide is silent
        self.played = []  # (trial, round, steps taken)

    # -- sessions ---------------------------------------------------------------

    def play(self, scripts=None, timeout=900):
        """Plays every round until the session finishes. `scripts` maps a trial id, or
        (trial id, round index within the session), to a script; the rest use the policy."""
        scripts = scripts or {}
        count = 0
        while True:
            event = self.sim.run_until("trial_started", "session_finished", timeout=timeout)
            assert event, "the session stalled"
            if event["event"] == "session_finished":
                return
            script = scripts.get((event["trial"], count), scripts.get(event["trial"]))
            self.play_round(event, script)
            count += 1

    def play_round(self, started, script=None):
        steps = None if script is None else list(script)
        kind = started["trial"]
        taken = []
        if kind.startswith("motion"):
            self.turn_to_the_ball()
        self.actor.wait(self.actor.body.profile.reaction)
        can_time_out = self.sim.observe()["session"]["trial"]["time_limit"] > 0
        if steps is None and self.policy.freezes(can_time_out):
            steps = ["freeze"]
        while self.result(started) is None:
            if kind in ("desk", "sandwich") and self.sim.observe()["stimuli"]["layout"]["celebrating"]:
                self.actor.wait(0.25)
                continue
            step = steps.pop(0) if steps else None
            if steps is not None and step is None:
                break  # script done; the round goes on without the child
            step = step or self.decide(kind, started, taken)
            taken.append(step)
            self.act(kind, started, step)
            if len(taken) > 30:
                step = "freeze"
                self.act(kind, started, step)
        self.played.append((kind, started["condition"]["round"], taken))
        return self.result(started)

    def result(self, started):
        """The event that ended the round that began with `started`, or None while it runs."""
        for event in self.sim.events(since=started["seq"]):
            if event["event"] == "trial_ended" or (event["event"] == "reported" and event["what"] == "round_abandoned"):
                return event
            if event["event"] in ("trial_started", "session_finished"):
                return event
        return None

    # -- choosing -------------------------------------------------------------------

    def decide(self, kind, started, taken):
        tries = sum(1 for step in taken if step.startswith("wrong"))
        if taken and taken[-1].startswith("wrong") and self.policy.wants_help(tries):
            return "help"
        if kind.startswith("motion") and self.policy.chance(self.policy.perception.fumble):
            return "drop"
        observation = self.actor.observe()
        return "right" if self.policy.chance(self.odds(kind, started, observation)) else "wrong"

    def odds(self, kind, started, observation):
        trial = observation["session"]["trial"]
        eye = observation["head"]["position"]
        view = observation["view"]
        if kind in ("tidy", "desk", "bookshelf"):
            layout = observation["stimuli"]["layout"]
            thing = self.next_thing(layout)
            free = len(self.free_cells(layout))
            return self.policy.tidy_odds(eye, thing, free, layout, trial["hint"])
        if kind in ("sandwich", "stir"):
            return self.policy.perception.accuracy
        if kind == "find":
            target, others = self.toys(started, observation)
            if target is None:
                return 1.0 / (len(others) or 1)  # never heard which: a guess
            values = trial["condition"]["values"]
            gap = values["colour_gap"] if values["same_shape"] > 0.5 else None
            return self.policy.find_odds(eye, target, others, view, trial["hint"], target["glow"],
                                         values["same_colour"] > 0.5, observation["work_surface"]["position"], gap)
        if kind.startswith("motion"):
            cloud = observation["stimuli"]["cloud"]
            values = trial["condition"]["values"]
            return self.policy.motion_odds(cloud["signal_count"] / cloud["dot_count"], values["plane"], cloud["competing"])
        if kind in ("butterfly", "ball"):
            return self.policy.perception.accuracy
        if kind == "butterfly_swarm":
            return self.policy.motion_odds(started["condition"]["values"]["coherence"], "lateral", False)
        named = self.real_object(started, observation)
        return self.policy.real_odds(eye, named) if named else 0.0

    # -- acting ---------------------------------------------------------------------------

    def act(self, kind, started, step):
        name, _, arg = step.partition(":")
        if name == "help":
            self.actor.help()
        elif name == "wait":
            self.actor.wait(float(arg))
            return
        elif name == "freeze":
            while self.result(started) is None:
                self.actor.wait(1.0)
            return
        elif kind == "find":
            self.find(started, name, arg or "right")
        elif kind in ("tidy", "desk", "bookshelf"):
            self.tidy(name, arg)
        elif kind == "sandwich":
            self.sandwich(name, arg)
        elif kind == "stir":
            self.stir(name, arg)
        elif kind.startswith("motion"):
            self.motion(started, name, arg or ("right" if started["condition"]["round"] % 2 == 0 else "left"))
        elif kind == "ball":
            self.play_ball(started, name, arg)
        elif kind == "butterfly":
            self.butterfly(started, name, arg or "right")
        elif kind == "butterfly_swarm":
            self.butterfly_swarm(started, name, arg or "right")
        else:
            self.point_real(started, name, arg or "right")
        if self.result(started) is None:
            self.actor.wait(0.6 + self.policy.perception.search)  # looks again before the next go

    def find(self, started, name, side):
        observation = self.actor.observe()
        target, others = self.toys(started, observation)
        if target is None:  # did not hear which toy: any one
            target = self.policy.rng.choice(others)
            others = [toy for toy in others if toy is not target]
        toy = target if name in ("right", "touch") else self.policy.confuse(target, others)
        self.actor.wait(self.policy.perception.search * (len(others) + 1))
        point = tuple(toy["centre"])
        ray_on = observation["session"]["block"].get("ray", True)
        if not ray_on:
            side = "left" if self.actor.body.local(point)[0] < 0 else "right"
        try:
            self.actor.body.check_reach(side, point, comfortable=ray_on)
            reachable = True
        except ConstraintError:
            reachable = False
        if name == "touch" or not ray_on or (reachable and self.policy.chance(self.policy.perception.touch)):
            try:
                self.actor.touch(side, point, toy["radius"], others=[tuple(t["centre"]) for t in [target, *others] if t is not toy])
                return
            except ConstraintError:
                if name == "touch" or not ray_on:
                    raise  # a scripted or ray-off touch must happen; a chosen one falls back to pointing
        self.actor.face(point)
        self.actor.point(side, point, look=False, aim=self.policy.aim_offset(observation["head"]["position"], point),
                         expect=toy["id"])

    def tidy(self, name, side):
        """One put: the thing on a fingertip, else the next one, to its own sticker (right) or another."""
        layout = self.actor.observe()["stimuli"]["layout"]
        thing = self.next_thing(layout)
        cells = self.free_cells(layout)
        cell = next(c for c in cells if c["key"] == thing["key"])
        others = [c for c in cells if c is not cell]
        if name == "wrong" and others:
            cell = self.policy.rng.choice(others)
        self.actor.wait(self.policy.perception.search * len(cells))
        if thing["carried"]:
            self.actor.put(thing["carried"], tuple(cell["position"]), layout["release_delay"])
            return
        if not side:
            src, dst = tuple(thing["centre"]), tuple(cell["position"])
            side = min(("left", "right"), key=lambda s: max(
                distance(self.actor.body.shoulder(s), src), distance(self.actor.body.shoulder(s), dst)))
        self.actor.carry(side, tuple(thing["centre"]), thing["size"] * 0.7, tuple(cell["position"]), layout["release_delay"])

    @staticmethod
    def next_thing(layout):
        """The thing on a fingertip, else the first still on the bench."""
        things = [t for t in layout["things"] if not t["placed"]]
        return next((t for t in things if t["carried"]), things[0])

    @staticmethod
    def free_cells(layout):
        return [c for c in layout["cells"] if c["key"] and not c["filled"]]

    def sandwich(self, name, side=None):
        layout = self.actor.observe()["stimuli"]["layout"]
        expected = layout["recipe"][layout["placed"]]
        options = [thing for thing in layout["things"] if not thing["placed"]]
        others = [thing for thing in options if thing["key"] != expected]
        if name == "wrong" and others:
            thing = self.policy.rng.choice(others)
        else:
            thing = next(thing for thing in options if thing["key"] == expected)
        self.actor.carry(side or "left", tuple(thing["centre"]), thing["thickness"] * 0.5,
                         tuple(layout["plate"]), layout["release_delay"])

    def stir(self, name, side=None):
        """Turn the carousel until the chosen toy is within reach at the front."""
        layout = self.actor.observe()["stimuli"]["layout"]
        choices = [t["key"] for t in layout["things"] if (t["key"] == layout["asked"]) == (name != "wrong")]
        chosen = self.policy.rng.choice(choices)
        for _ in range(len(layout["things"]) + 1):
            if layout["turning"]:
                self.actor.wait(0.7)
                layout = self.actor.observe()["stimuli"]["layout"]
            toy = next(t for t in layout["things"] if t["key"] == chosen)
            if toy["front"]:
                point = tuple(toy["clear"])
                near = "left" if self.actor.body.local(point)[0] < 0 else "right"
                self.actor.pinch(side or near, point)
                return
            self.actor.sweep(side or "right", self.actor.body.direction((1, 0, 0)), length=0.20)
            layout = self.actor.observe()["stimuli"]["layout"]
        raise AssertionError(f"{chosen} never came to the front: {layout}")

    def toys(self, started, observation):
        """The named toy (None if the child did not hear or see which) and the others."""
        toys = observation["stimuli"]["targets"]
        heard = "odd" if self.heard(started, ODD_LINE) else self.heard(started, FIND_LINE)
        hinted = observation["session"]["trial"]["hint"] > 0 and observation["stimuli"]["named"]
        named = heard or hinted  # the guide said it, or the help shows it
        target = next((toy for toy in toys if named and toy["id"].endswith("_" + named)), None)
        return target, [toy for toy in toys if toy is not target]

    def motion(self, started, name, side):
        """Rests a hand on the ball, watches the dots and throws it their way."""
        while (ball := self.ball(*READY))["teaching"]:
            self.throw(side, ball["heading"])  # the lesson: any way does while the ball is alone
        self.actor.face(tuple(self.actor.observe()["stimuli"]["cloud"]["position"]))
        heading = ball["heading"]
        if name == "wrong":
            heading = self.policy.wrong_heading(heading, self.actor.observe()["stimuli"]["cloud"]["competing"],
                                                started["condition"]["values"]["direction"] == 5)
        self.throw(side, heading, quick=name == "early", drop=name == "drop", started=started)
        if self.result(started) is None:
            self.ball(*READY)  # a wrong throw shows the way first; then the dots are drawn again

    def turn_to_the_ball(self):
        """Without a seat the ball comes where the child was looking: the chair turns to have it in front."""
        home = tuple(self.actor.observe()["stimuli"]["layout"]["home"])
        aside = self.actor.body.head_angles(unit(sub(home, self.actor.body.origin)))[0]
        if abs(aside) > 10:
            self.actor.swivel(-aside)

    def throw(self, side, heading, quick=False, drop=False, started=None):
        ball = self.ball(*READY)
        if ball["state"] == "waiting":
            self.actor.hold(side, tuple(ball["ball"]))
        ball = self.ball("armed")
        if drop:
            self.actor.throw(ball["hand"], (0, 0.17, 0))
            return
        if not quick:
            self.actor.wait(1.0)  # the simulated child's viewing time, independent of pickup
            if started is not None and self.result(started) is not None:
                return
        self.let_fly(heading, "armed")

    def let_fly(self, heading, *states):
        """Takes the ball past the edge of its place (ThrowBall.SPACE) with the hand that has it: a hand that
        already rested where the ball came takes it by itself."""
        ball = self.ball(*states)
        frame = self.actor.observe()["stimuli"]["cloud"]
        way = self.world(frame, FLOWS[heading])
        hand, travel = ball["hand"], tuple(ball["palm_delta"])
        try:
            self.actor.throw(hand, sub(mul(way, 0.16), travel))
        except ConstraintError as error:
            if error.code != "torso" or heading != "toward":
                raise
            # A near-side pickup can leave too little room to pull straight back.
            # Draw toward the same shoulder, still closer to "toward" than to either side.
            diagonal = self.world(frame, (-2 if hand == "left" else 2, 0, 3))
            self.actor.throw(hand, sub(mul(diagonal, 0.16), travel))

    def ball(self, *states):
        """Waits until the motion game's ball is in one of `states`, and returns what is known of it."""
        for _ in range(600):
            layout = self.actor.observe()["stimuli"]["layout"]
            if layout["state"] in states:
                return layout
            self.actor.wait(0.05)
        raise AssertionError(f"the ball never came to be {states}: {layout}")

    def play_ball(self, started, name, side=None):
        """Play Ball, one ball: takes the one lying there or catches the one that comes, and throws it.
        `wrong` lets a coming ball go by, `wide` throws past the stones."""
        court = self.court(started, "TAKE", "CATCH", "THROW")
        if court is None:
            return
        self.actor.face(tuple(court["stones"]))
        if court["phase"] == "CATCH" and name == "wrong":
            self.actor.rest("left")
            self.actor.rest("right")
            self.court(started, "WATCH", "TAKE")
            return
        if court["phase"] != "THROW":
            coming = court["phase"] == "CATCH"
            while not coming and court["state"] != "RESTING":  # a ball given to the child rolls up first
                self.actor.wait(0.05)
                court = self.actor.observe()["stimuli"]["layout"]
            at, ahead, radius = tuple(court["to"] if coming else court["ball"]), tuple(court["ahead"]), court["radius"]
            side = side or ("left" if self.actor.body.local(at)[0] < 0 else "right")
            # On its near side and a little over it, never into the table.
            hand = add(sub(at, mul(ahead, radius * 0.75)), (0.0, max(radius * 0.6, 0.055 - radius), 0.0))
            self.actor.move_hand(side, hand, at=add(hand, ahead))
            court = self.court(started, "THROW", "WATCH")
            if court is None or court["phase"] == "WATCH":
                return
        side = side or ("left" if court["held"] == "left" else "right")
        self.actor.wait(0.5)
        court = self.actor.observe()["stimuli"]["layout"]
        way = sub(tuple(court["stones"]), tuple(court["ball"]))
        way = unit((way[0], 0.0, way[2]))
        if name == "wide":
            way = unit(add(way, mul(self.actor.body.direction((1, 0, 0)), 1.2)))
        self.actor.throw(side, mul(tuple(court["ahead"]), -0.06), seconds=0.3)  # draws it in, then pushes it away
        self.actor.throw(side, add(mul(way, 0.15), (0.0, 0.04, 0.0)), seconds=0.22)
        self.actor.wait(0.2)
        self.actor.rest(side)

    def court(self, started, *phases):
        """Waits until Play Ball is in one of `phases`; None once the round is over."""
        for _ in range(400):
            if self.result(started) is not None:
                return None
            layout = self.actor.observe()["stimuli"]["layout"]
            if layout["phase"] in phases:
                return layout
            self.actor.wait(0.05)
        raise AssertionError(f"Play Ball never came to {phases}: {layout}")

    @staticmethod
    def world(frame, local):
        return unit(add(add(mul(frame["x"], local[0]), mul(frame["y"], local[1])), mul(frame["z"], local[2])))

    def point_real(self, started, name, side):
        observation = self.actor.observe()
        named = self.real_object(started, observation)
        if named is None:
            named = self.search(started)
            if named is None:
                return
            observation = self.actor.observe()
        hand = self.actor.body.ready(side)
        apart = lambda o: degrees_between(sub(tuple(o["centre"]), hand), sub(tuple(named["centre"]), hand))
        # A wrong pick is another object well off the named one's line: from the hand, something behind
        # or in front of it lies on the same ray, and the trial would count it as right.
        others = [o for o in self.seen(observation) if o["label"] != named["label"] and apart(o) > 20.0]
        point = tuple(named["centre"])
        if name == "wrong" and others:
            point = tuple(self.policy.rng.choice(others)["centre"])
        elif name == "wrong":  # nothing else in view: point well to the side of it
            point = add(point, mul(self.actor.body.direction((1, 0, 0)), distance(hand, point) * math.tan(math.radians(25))))
        self.actor.face(point)
        self.actor.point(side, point, look=False, aim=self.policy.aim_offset(observation["head"]["position"], point))

    def real_object(self, started, observation):
        label = self.heard(started, POINT_LINE)
        return next((o for o in observation["real_objects"] if o["label"] == label), None) if label else None

    def search(self, started):
        """Looks around until the guide names something."""
        body = self.actor.body
        for yaw in SCAN:
            ahead = add(body.neck, body.direction((math.sin(math.radians(yaw)), -0.3, -math.cos(math.radians(yaw)))))
            self.actor.face(ahead)
            self.actor.wait(1.0)  # the detector looks twice a second
            if self.result(started) is not None:
                return
            named = self.real_object(started, self.actor.observe())
            if named:
                return named
        return None

    def seen(self, observation):
        """Real objects the eyes have a clear line to and the head can turn to."""
        eye = tuple(observation["head"]["position"])
        found = []
        for obj in observation["real_objects"]:
            try:
                self.actor.body.check_head(eye, unit(sub(tuple(obj["centre"]), eye)))
            except ConstraintError:
                continue
            if obj["clear"] and distance(eye, obj["centre"]) < 4.0:
                found.append(obj)
        return found

    def _acquire_net(self, observation, side):
        net = next((t for t in observation["stimuli"]["targets"] if t["id"] == "net"), None)
        if net is None:
            return False
        grip = tuple(net["position"])
        if hasattr(self.actor, "take_net"):
            self.actor.take_net(side, grip)
        else:
            self.actor.touch(side, grip, net["radius"])
        return self.actor.observe()["stimuli"]["layout"]["net_held"]

    def butterfly(self, started, name, side):
        observation = self.actor.observe()
        layout = observation["stimuli"]["layout"]
        if not layout["net_held"]:
            self._acquire_net(observation, side)
            return
        flying = layout["flying"]
        if not flying:
            return
        eye = tuple(observation["head"]["position"])
        fwd = self.actor.body.forward
        fwd_xz = (fwd[0], 0.0, fwd[2])

        def front_angle(pos):
            rel = sub(pos, eye)
            return degrees_between((rel[0], 0.0, rel[2]), fwd_xz)

        # Wait until a butterfly enters the comfortable front arc (~28 deg) before swinging.
        pos = hdg = None
        for _ in range(60):
            if self.result(started) is not None:
                return
            layout = self.actor.observe()["stimuli"]["layout"]
            flying = layout["flying"]
            if not flying:
                return
            best = min(flying, key=lambda b: front_angle(add(tuple(b["position"]), mul(tuple(b["heading"]), 0.35))))
            cand_pos, cand_hdg = tuple(best["position"]), tuple(best["heading"])
            if front_angle(cand_pos) <= 28.0:
                pos, hdg = cand_pos, cand_hdg
                break
            self.actor.face(add(eye, mul(fwd, 0.72)))
            self.actor.wait(0.35)
        if pos is None:
            return
        speed = length(hdg)
        fly_dir = unit(hdg) if speed > 1e-4 else self.actor.body.direction((1, 0, 0))
        intercept = add(pos, mul(fly_dir, speed * 0.38))
        swing_dir = mul(fly_dir, -1.0 if name != "wrong" else 1.0)
        start_hoop = sub(intercept, mul(swing_dir, 0.20))
        end_hoop = add(intercept, mul(swing_dir, 0.20))
        self.actor.swing_net(side, start_hoop, end_hoop, layout["hoop_reach"], seconds=0.38, stop_on=["trial_ended"])

    def butterfly_swarm(self, started, name, side):
        observation = self.actor.observe()
        layout = observation["stimuli"]["layout"]
        if not layout["net_held"]:
            self._acquire_net(observation, side)
            return
        flow = started["condition"]["values"]["flow"]
        meet_dir = self.actor.body.direction((1.0, 0.0, 0.0) if flow == "anticlockwise" else (-1.0, 0.0, 0.0))
        if name == "wrong":
            meet_dir = mul(meet_dir, -1.0)
        eye = tuple(observation["head"]["position"])
        centre = add(eye, add(mul(self.actor.body.forward, 0.72), (0.0, -0.20, 0.0)))
        start_hoop = sub(centre, mul(meet_dir, 0.26))
        end_hoop = add(centre, mul(meet_dir, 0.26))
        self.actor.swing_net(side, start_hoop, end_hoop, layout["hoop_reach"], seconds=0.40, stop_on=["trial_ended"])
        if self.result(started) is None:
            self.actor.wait(0.45)

    def heard(self, started, pattern):
        """What the guide named this round, if the child could hear it (Voice plugged in)."""
        if not self.hears:
            return None
        for event in self.sim.events("said", since=started["seq"] - 2):
            match = pattern.match(event["text"])
            if match:
                return match.group(1)
        return None
