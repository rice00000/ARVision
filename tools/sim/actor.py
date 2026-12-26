"""Hands and heads acting on the engine through the child's real input path.

Actor is the seated child: every action is checked against its Body first and
refused with ConstraintError before anything is sent.
"""

import math

from body import Body, ConstraintError, add, distance, load, mul, require, sub, unit

TIP_REACH = 0.05  # rig/pointer.gd: the fingertip is this far ahead of the hand's aim point
RAISE = (0.14, 0.4)  # rig/pointer.gd: raise_height (+ a margin) and raise_seconds
CREEP_SPEED = 0.15  # m/s, under rig/pointer.gd's sweep_speed: a hand moved this slowly never sweeps
# Where a child moves the hand (body frame, from the ready pose) when the ray lands on the wrong thing.
REAIM = [(0, 0.08, 0), (0, 0.16, 0), (-0.08, 0.1, 0), (0.08, 0.1, 0), (0, 0.16, 0.08)]


def rotated(vector, turn):
    """`vector` turned `turn` radians to the left (about +Y, seen from above)."""
    x, y, z = vector
    return (x * math.cos(turn) + z * math.sin(turn), y, -x * math.sin(turn) + z * math.cos(turn))


class Actor:
    def __init__(self, sim, body="medium"):
        bodies, limits, _ = load()
        self.sim = sim
        self.body = Body(bodies[body], limits, sim.observe()["rig"])
        # Sitting down: eyes upright and level, hands resting. Setup, not a movement.
        b = self.body
        sim.head(position=b.neck, at=add(b.neck, b.forward))
        for side in ("left", "right"):
            sim.hand(side, b.rest(side), at=add(b.rest(side), b.direction((0, -0.3, -1))))
        self.observe()

    def observe(self):
        observation = self.sim.observe()
        self.body.check_posture(observation)
        return observation

    def wait(self, seconds):
        self.sim.wait(seconds)

    # -- head ---------------------------------------------------------------

    def look_at(self, point):
        head = self.observe()["head"]
        eye = tuple(head["position"])
        forward = unit(sub(point, eye))
        self.body.check_head(eye, forward)
        self.sim.head(at=point, seconds=self.body.head_seconds(head["forward"], forward))

    def lean(self, offset, at):
        """Moves the eyes `offset` (body frame, metres) from sitting upright, looking at `at`."""
        head = self.observe()["head"]
        eye = add(self.body.neck, sub(self.body.world(offset), self.body.origin))
        forward = unit(sub(at, eye))
        self.body.check_head(eye, forward)
        self.sim.head(position=eye, at=at, seconds=max(distance(head["position"], eye) / 0.3, 0.1))

    def swivel(self, degrees, seconds=1.5):
        """Turns the chair `degrees` to the left about the seat: eyes and hands go round with the
        body (in steps, so a hand never jumps), and the body's frame turns too. A seated child can
        face anywhere this way; the head limits stay relative to the body."""
        steps = max(int(abs(degrees) / 15), 1)
        for _ in range(steps):
            turn = math.radians(degrees / steps)
            observation = self.observe()
            for side in ("left", "right"):
                hand = observation["hands"][side]
                end = self.around(hand["position"], turn)
                self.sim.hand(side, end, at=add(end, rotated(hand["forward"], turn)), seconds=0.0)
            head = observation["head"]
            eye = self.around(head["position"], turn)
            self.sim.head(position=eye, at=add(eye, rotated(head["forward"], turn)), seconds=seconds / steps)
            b = self.body
            self.body = Body(b.profile, b.limits, {"position": b.origin, "x": rotated(b.axes[0], turn),
                                                    "y": b.axes[1], "z": rotated(b.axes[2], turn)})
        self.observe()

    def around(self, point, turn):
        """`point` turned `turn` radians to the left about the seat's vertical axis."""
        return add(self.body.origin, rotated(sub(tuple(point), self.body.origin), turn))

    # -- hands --------------------------------------------------------------

    def move_hand(self, side, end, at, seconds=None):
        """Moves a hand along a straight path the body allows, at a speed it can manage."""
        hand = self.observe()["hands"][side]
        require(hand["tracked"], "untracked", hand=side)
        start = tuple(hand["position"])
        points = self.body.path(side, start, end)
        seconds = self.body.hand_seconds(start, end, seconds)
        probe = self.sim.probe(points, self.body.limits.hand_radius)
        require(probe["clear"], "path_blocked", hand=side, blocker=probe.get("blocker"), at=probe.get("at"))
        self.sim.hand(side, end, at=at, seconds=seconds)

    def point(self, side, point, look=True, aim=None, expect=None):
        """Turns to `point`, raises the hand and pulls the trigger with the ray on `aim` (default: the
        point). With `expect` (a Target id) the child watches the ray first and, if it lands on
        something else, holds the hand higher or to the side until it lands on `expect`."""
        if look:
            self.face(point)
        self.body.check_view(self.observe()["head"], point)
        ready = self.body.ready(side)
        self.move_hand(side, ready, at=aim or point)
        for offset in REAIM:
            if expect is None or self.observe()["hands"][side]["aimed"] == expect:
                break
            spot = add(ready, sub(self.body.world(offset), self.body.origin))
            try:
                self.move_hand(side, spot, at=point)
            except ConstraintError:
                continue  # not a place this hand can go
        self.sim.click(side, "trigger_click")

    def face(self, point):
        """Turns the head towards `point` as far as it goes."""
        head = self.observe()["head"]
        eye = tuple(head["position"])
        yaw, pitch = self.body.head_angles(unit(sub(point, eye)))
        p = self.body.profile
        yaw, pitch = (math.radians(max(-p.max_yaw, min(p.max_yaw, yaw))),
                      math.radians(max(-p.max_pitch_down, min(p.max_pitch_up, pitch))))
        forward = self.body.direction((math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)))
        self.sim.head(at=add(eye, forward), seconds=self.body.head_seconds(head["forward"], forward))

    def touch(self, side, point, radius, look=True, others=()):
        """Reaches until the fingertip is inside something of `radius` at `point`, then pulls back.
        Where one of `others` (centres of things as big) is in the way, it comes down from above."""
        ready = self.body.ready(side)
        along = unit(sub(point, ready))
        if any(self.brushes(ready, point, other, radius) for other in others):
            ready = add(point, (0.0, radius + 0.1, 0.0))
            along = (0.0, -1.0, 0.0)
        hand = sub(point, mul(along, TIP_REACH + radius * 0.6))
        self.body.path(side, ready, hand)
        if look:
            self.face(point)
        self.body.check_view(self.observe()["head"], point)
        self.move_hand(side, ready, at=point)
        self.move_hand(side, hand, at=point)
        self.wait(0.15)
        self.move_hand(side, ready, at=point)

    @staticmethod
    def brushes(start, end, thing, radius):
        """A fingertip going straight from `start` to `end` comes within 2 cm of `thing`."""
        way = sub(end, start)
        length = distance(start, end)
        t = sum(a * b for a, b in zip(sub(thing, start), way)) / length ** 2
        near = add(start, mul(way, max(0.0, min(1.0, t))))
        return distance(near, thing) < radius * math.sqrt(3) + 0.02 + 0.02   # a box's corner, the fingertip, room

    def pinch(self, side, point):
        """Reaches to `point`, pinches there, and pulls back."""
        ready = self.body.ready(side)
        along = unit(sub(point, ready))
        hand = sub(point, mul(along, TIP_REACH))
        self.body.path(side, ready, hand)
        self.face(point)
        self.body.check_view(self.observe()["head"], point)
        self.move_hand(side, ready, at=point)
        self.move_hand(side, hand, at=add(point, along))
        self.sim.click(side, "trigger_click")
        self.move_hand(side, ready, at=point)

    def carry(self, side, point, radius, to, release_delay):
        """Tidy up: comes down onto the thing at `point` from above (passing over the others), so it
        pinches it, takes it to `to` (where it stands in its cubby), then lets go."""
        above = add(point, (0.0, radius + 0.06, 0.0))
        self.face(point)
        self.body.check_view(self.observe()["head"], point)
        self.move_hand(side, self.lifted(side), at=point)
        self.move_hand(side, add(above, (0.0, TIP_REACH, 0.0)), at=point)
        self.move_hand(side, add(point, (0.0, TIP_REACH, 0.0)), at=add(point, (0.0, -1.0, 0.0)))
        self.sim.button(side, "trigger_click", True)
        self.put(side, to, release_delay)

    def put(self, side, to, release_delay):
        """Brings the pinched thing to `to`, releases, then lifts the hand clear."""
        lifted = self.lifted(side)
        self.face(to)
        self.body.check_view(self.observe()["head"], to)
        along = unit(sub(to, lifted))
        self.move_hand(side, sub(to, mul(along, TIP_REACH)), at=add(to, along))
        self.sim.button(side, "trigger_click", False)
        self.wait(release_delay + 0.2)
        self.move_hand(side, lifted, at=to)

    def lifted(self, side):
        """The ready pose raised clear of things on a bench as high as a tall table."""
        return add(self.body.ready(side), (0.0, 0.12, 0.0))

    def sweep(self, side, direction, length=0.25, seconds=0.35):
        """Sweeps the hand `length` metres along `direction` (world) in `seconds`, then holds
        still. The hand first creeps to the start (slower than a sweep)."""
        ready = self.body.ready(side)
        start = sub(ready, mul(direction, length / 2))
        end = add(ready, mul(direction, length / 2))
        self.body.path(side, start, end)  # all of it before the sweep begins
        self.body.hand_seconds(start, end, seconds)
        aim = self.body.direction((0, -0.3, -1))
        self.creep(side, start, at=add(start, aim))
        self.move_hand(side, end, at=add(end, aim), seconds=seconds)
        self.wait(0.2)

    def hold(self, side, point):
        """Rests a hand on something at `point`."""
        near = sub(point, mul(self.body.forward, 0.04))
        self.move_hand(side, near, at=add(near, self.body.direction((0, -0.3, -1))))

    def throw(self, side, way, seconds=0.25):
        """Moves the hand by `way` (metres, world), with whatever it holds."""
        end = add(tuple(self.observe()["hands"][side]["position"]), way)
        self.move_hand(side, end, at=add(end, self.body.direction((0, -0.3, -1))), seconds=seconds)
        self.wait(0.05)

    def creep(self, side, end, at):
        """Moves a hand slower than a sweep (CREEP_SPEED), then rests it a moment."""
        hand = self.observe()["hands"][side]
        self.move_hand(side, end, at=at, seconds=max(distance(tuple(hand["position"]), end) / CREEP_SPEED, 0.05))
        self.wait(0.2)

    def help(self, side="right"):
        """Raises the hand above the eyes, holds it there and brings it back down."""
        hand = self.observe()["hands"][side]
        down, ahead = tuple(hand["position"]), add(tuple(hand["position"]), tuple(hand["forward"]))
        x = self.body.profile.shoulder_half_width * (-1 if side == "left" else 1)
        up = self.body.world((x, self.body.profile.eye_height + RAISE[0], -0.25))
        self.move_hand(side, up, at=add(up, self.body.direction((0, 1, -1))))
        self.wait(RAISE[1] + 0.1)
        self.move_hand(side, down, at=ahead)

    def rest(self, side):
        rest = self.body.rest(side)
        self.move_hand(side, rest, at=add(rest, self.body.direction((0, -0.3, -1))))

    def lose_tracking(self, side):
        self.sim.track(side, False)

    def regain_tracking(self, side):
        self.sim.track(side, True)
