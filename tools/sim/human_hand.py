"""Synthetic 26-joint OpenXR hand actor driven through Sim.xr_frames() at 60 Hz.

Implements the same high-level interface as Actor (so Child plays through it
directly), while exercising TrackedHand (fingertip, pinch midpoint, palm, and
has_joints) using calibrated open/pinch skeletons from hand_template.json.
"""

from dataclasses import dataclass, replace
import json
import math
from pathlib import Path
import random

from body import Body, ConstraintError, add, degrees_between, distance, dot, length, load, mul, require, sub, unit

TEMPLATE_PATH = Path(__file__).with_name("hand_template.json")
DT = 1.0 / 60.0
FLAGS_TRACKED = 15   # orientation+position valid+tracked
FLAGS_INFERRED = 5   # OpenXR-conforming inferred joint: valid retained, tracked cleared
PALM_JOINT = 0
THUMB_TIP = 5
INDEX_TIP = 10
PINCH_CLOSE_EDGE = 0.85
PINCH_OPEN_EDGE = 0.65
REAIM = ((0, 0.08, 0), (0, 0.16, 0), (-0.08, 0.1, 0), (0.08, 0.1, 0), (0, 0.16, 0.08))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def lerp3(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def qnorm(q):
    n = math.sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3])
    return (q[0] / n, q[1] / n, q[2] / n, q[3] / n) if n > 1e-9 else (0.0, 0.0, 0.0, 1.0)


def qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    )


def qrot(q, v):
    qx, qy, qz, qw = q
    vx, vy, vz = v
    tx = 2.0 * (qy * vz - qz * vy)
    ty = 2.0 * (qz * vx - qx * vz)
    tz = 2.0 * (qx * vy - qy * vx)
    return (
        vx + qw * tx + (qy * tz - qz * ty),
        vy + qw * ty + (qz * tx - qx * tz),
        vz + qw * tz + (qx * ty - qy * tx),
    )


def qaxis_angle(axis, radians):
    ax, ay, az = unit(axis)
    half = radians * 0.5
    s = math.sin(half)
    return (ax * s, ay * s, az * s, math.cos(half))


def qslerp(a, b, t):
    d = a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
    if d < 0.0:
        b = (-b[0], -b[1], -b[2], -b[3])
        d = -d
    if d > 0.9995:
        return qnorm(tuple(a[i] + (b[i] - a[i]) * t for i in range(4)))
    theta = math.acos(max(-1.0, min(1.0, d)))
    s = math.sin(theta)
    w0 = math.sin((1.0 - t) * theta) / s
    w1 = math.sin(t * theta) / s
    return qnorm(tuple(w0 * a[i] + w1 * b[i] for i in range(4)))


def basis_to_quat(x, y, z):
    m00, m01, m02 = x[0], y[0], z[0]
    m10, m11, m12 = x[1], y[1], z[1]
    m20, m21, m22 = x[2], y[2], z[2]
    tr = m00 + m11 + m22
    if tr > 0.0:
        s = math.sqrt(tr + 1.0) * 2.0
        return qnorm(((m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s, 0.25 * s))
    if m00 > m11 and m00 > m22:
        s = math.sqrt(1.0 + m00 - m11 - m22) * 2.0
        return qnorm((0.25 * s, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s))
    if m11 > m22:
        s = math.sqrt(1.0 + m11 - m00 - m22) * 2.0
        return qnorm(((m01 + m10) / s, 0.25 * s, (m12 + m21) / s, (m02 - m20) / s))
    s = math.sqrt(1.0 + m22 - m00 - m11) * 2.0
    return qnorm(((m02 + m20) / s, (m12 + m21) / s, 0.25 * s, (m10 - m01) / s))


def look_quat(forward, up=(0.0, 1.0, 0.0)):
    f = unit(forward)
    if abs(dot(f, up)) > 0.99:
        up = (1.0, 0.0, 0.0) if abs(f[0]) < 0.9 else (0.0, 0.0, 1.0)
    z = mul(f, -1.0)
    x = unit(cross(up, z))
    y = cross(z, x)
    return basis_to_quat(x, y, z)


def palm_quat(fingers_dir, palm_out):
    """OpenXR palm frame: +Y along fingers, +Z out of palm face, +X = Y x Z."""
    y = unit(fingers_dir)
    if abs(dot(y, unit(palm_out))) > 0.98:
        palm_out = (0.0, -1.0, 0.0) if abs(y[1]) < 0.9 else (0.0, 0.0, 1.0)
    x = unit(cross(y, palm_out))
    z = cross(x, y)
    return basis_to_quat(x, y, z)


def min_jerk(u):
    u = max(0.0, min(1.0, u))
    return u * u * u * (10.0 - 15.0 * u + 6.0 * u * u)


def rotated(vector, turn):
    x, y, z = vector
    return (x * math.cos(turn) + z * math.sin(turn), y, -x * math.sin(turn) + z * math.cos(turn))


@dataclass(frozen=True)
class FaultConfig:
    """Explicit, opt-in hand-tracking noise and fault injection parameters."""
    tremor_pos: float = 0.0          # m steady-state OU position tremor
    tremor_deg: float = 0.0          # deg steady-state OU orientation tremor
    pinch_drift_deg: float = 0.0     # deg transient aim drift on pinch edge
    pinch_close_s: float = 0.08      # seconds to close thumb & index
    pinch_open_s: float = 0.08       # seconds to open thumb & index
    carry_pinch_blip_s: float = 0.0  # if > 0, inject one brief trigger dropout mid-carry (< RELEASE_DELAY)
    inferred_joints: bool = False    # use OpenXR inferred flags (VALID=5, TRACKED cleared)


class HandTemplate:
    """Open and pinched 26-joint OpenXR poses in palm-local space."""

    def __init__(self, path=TEMPLATE_PATH):
        self.data = json.loads(Path(path).read_text(encoding="utf-8"))

    def scale(self, body_name):
        return float(self.data["hand_scales"].get(body_name, 0.91))

    def aim_offset(self, side, scale):
        return tuple(v * scale for v in self.data["aim_offset"][side])

    def local_pose(self, side, pinch=0.0, scale=1.0):
        open_j = self.data[side]["open"]
        if pinch <= 0.0:
            return [(tuple(a[k] * scale for k in range(3)), tuple(a[3:7])) for a in open_j]
        w = min(1.0, pinch)
        pinch_j = self.data[side]["pinch"]
        return [
            (tuple((a[k] + (b[k] - a[k]) * w) * scale for k in range(3)), qslerp(a[3:7], b[3:7], w))
            for a, b in zip(open_j, pinch_j)
        ]

    def local_pinch_mid(self, side, pinch=1.0, scale=1.0):
        joints = self.local_pose(side, pinch=pinch, scale=scale)
        return lerp3(joints[THUMB_TIP][0], joints[INDEX_TIP][0], 0.5)

    def local_index_tip(self, side, pinch=0.0, scale=1.0):
        return self.local_pose(side, pinch=pinch, scale=scale)[INDEX_TIP][0]


@dataclass
class HandState:
    palm_pos: tuple
    palm_rot: tuple
    aim_dir: tuple
    pinch: float = 0.0
    trigger_pressed: bool = False
    aim_tracked: bool = True
    joints_tracked: bool = True
    ou_pos: tuple = (0.0, 0.0, 0.0)
    ou_rot: tuple = (0.0, 0.0, 0.0)
    drift_ang: tuple = (0.0, 0.0)
    drift_decay: float = 0.0


@dataclass
class ActorSnapshot:
    head_pos: tuple
    head_fwd: tuple
    left: HandState
    right: HandState
    pinch_blips: int


class JointActor:
    """Seated child driving the engine through 60 Hz 26-joint skeletons and Body limits."""

    def __init__(self, sim, body="medium", faults=None, seed=1, template=None):
        bodies, limits, _ = load()
        self.sim = sim
        self.body_name = body
        self.body = Body(bodies[body], limits, sim.observe()["rig"])
        self.faults = faults or FaultConfig()
        self.template = template or HandTemplate()
        self.hand_scale = self.template.scale(body)
        self.rng = random.Random(seed)
        self.frames_applied = 0
        self.pinch_blips = 0
        self._state = ActorSnapshot(
            head_pos=self.body.neck,
            head_fwd=self.body.forward,
            left=self._initial_hand("left"),
            right=self._initial_hand("right"),
            pinch_blips=0,
        )
        self._commit_batch(self._make_batch(1))

    def _initial_hand(self, side):
        rest = self.body.rest(side)
        rot = self._palm_rot_for(side, rest)
        return HandState(palm_pos=rest, palm_rot=rot, aim_dir=self.body.direction((0.0, -0.3, -1.0)))

    def _hand(self, snap, side):
        return snap.left if side == "left" else snap.right

    def _clone(self, snap):
        return ActorSnapshot(
            head_pos=snap.head_pos, head_fwd=snap.head_fwd,
            left=replace(snap.left), right=replace(snap.right),
            pinch_blips=snap.pinch_blips,
        )

    # -- pose & contact solving -----------------------------------------------

    def _palm_rot_for(self, side, palm_pos, fingers_hint=None, palm_normal=None):
        shoulder = self.body.shoulder(side)
        along = sub(palm_pos, shoulder)
        fingers = fingers_hint if fingers_hint is not None and length(fingers_hint) > 1e-4 else (
            along if length(along) > 1e-4 else self.body.forward
        )
        if palm_normal is None:
            palm_normal = self.body.direction((0.2 if side == "left" else -0.2, -0.92, -0.25))
        return palm_quat(fingers, palm_normal)

    def solve_palm_for_contact(self, side, point, local_offset, normals=None, offsets=((0.0, 0.0, 0.0),)):
        """Solve a legal palm pose so `palm_pos + qrot(rot, local_offset)` lands on `point + offset`."""
        inward = 0.15 if side == "left" else -0.15
        candidates = normals or (
            self.body.direction((inward, -0.92, -0.20)),
            self.body.direction((0.0, -1.0, 0.0)),
            self.body.direction((inward, -0.78, -0.55)),
            self.body.direction((inward, -0.45, -0.88)),
        )
        last_err = None
        for delta in offsets:
            target = add(point, delta)
            for norm in candidates:
                fingers = sub(target, self.body.shoulder(side))
                rot = self._palm_rot_for(side, target, fingers_hint=fingers, palm_normal=norm)
                palm_pos = sub(target, qrot(rot, local_offset))
                rot = self._palm_rot_for(side, palm_pos, fingers_hint=sub(target, palm_pos), palm_normal=norm)
                palm_pos = sub(target, qrot(rot, local_offset))
                try:
                    self.body.check_hand(side, palm_pos)
                    return palm_pos, rot
                except ConstraintError as exc:
                    last_err = exc
        raise last_err

    def lifted(self, side):
        return add(self.body.ready(side), (0.0, 0.12, 0.0))

    # -- frame synthesis & exact-commit batch execution -----------------------

    def _step_ou(self, st):
        if self.faults.tremor_pos > 0.0 or self.faults.tremor_deg > 0.0:
            alpha = math.exp(-DT / 0.14)
            step = math.sqrt(max(0.0, 1.0 - alpha * alpha))
            sp = self.faults.tremor_pos * step
            sr = math.radians(self.faults.tremor_deg) * step
            st.ou_pos = tuple(alpha * st.ou_pos[i] + self.rng.gauss(0.0, sp) for i in range(3))
            st.ou_rot = tuple(alpha * st.ou_rot[i] + self.rng.gauss(0.0, sr) for i in range(3))
        if st.drift_decay > 0.0:
            st.drift_decay = max(0.0, st.drift_decay - DT / 0.10)

    def _frame_from(self, snap, buttons=None):
        head_q = look_quat(snap.head_fwd, (0.0, 1.0, 0.0))
        aim_pair = []
        hands_pair = []
        flags = FLAGS_INFERRED if self.faults.inferred_joints else FLAGS_TRACKED

        for side in ("left", "right"):
            st = self._hand(snap, side)
            self._step_ou(st)
            palm_p = add(st.palm_pos, st.ou_pos)
            jitter_q = qmul(qaxis_angle((1, 0, 0), st.ou_rot[0]),
                            qmul(qaxis_angle((0, 1, 0), st.ou_rot[1]), qaxis_angle((0, 0, 1), st.ou_rot[2])))
            palm_q = qnorm(qmul(st.palm_rot, jitter_q))

            if st.aim_tracked:
                aim_origin = add(palm_p, qrot(palm_q, self.template.aim_offset(side, self.hand_scale)))
                aim_q_base = look_quat(st.aim_dir, (0.0, 1.0, 0.0))
                yaw_err = st.ou_rot[1] + st.drift_ang[0] * st.drift_decay
                pitch_err = st.ou_rot[0] + st.drift_ang[1] * st.drift_decay
                aim_q = qnorm(qmul(aim_q_base, qmul(qaxis_angle((0, 1, 0), yaw_err), qaxis_angle((1, 0, 0), pitch_err))))
                aim_pair.append([aim_origin[0], aim_origin[1], aim_origin[2], aim_q[0], aim_q[1], aim_q[2], aim_q[3]])
            else:
                aim_pair.append(None)

            if st.joints_tracked:
                local_joints = self.template.local_pose(side, pinch=st.pinch, scale=self.hand_scale)
                world_joints = []
                for lp, lq in local_joints:
                    wp = add(palm_p, qrot(palm_q, lp))
                    wq = qnorm(qmul(palm_q, lq))
                    world_joints.append([flags, wp[0], wp[1], wp[2], wq[0], wq[1], wq[2], wq[3]])
                hands_pair.append(world_joints)
            else:
                hands_pair.append([])

        frame = {
            "head": [snap.head_pos[0], snap.head_pos[1], snap.head_pos[2], head_q[0], head_q[1], head_q[2], head_q[3]],
            "aim": aim_pair,
            "hands": hands_pair,
        }
        if buttons:
            frame["buttons"] = buttons
        return frame

    def _make_batch(self, count):
        snap = self._clone(self._state)
        batch = []
        for _ in range(count):
            snap = self._clone(snap)
            frame = self._frame_from(snap)
            batch.append((snap, frame))
        return batch

    def _commit_batch(self, batch, stop_on=None):
        """Send frames to Godot and commit ONLY the state of the last frame Godot actually ran."""
        if not batch:
            return {"frames": 0, "matched": None}
        res = self.sim.xr_frames([frame for _, frame in batch], stop_on=stop_on)
        applied = res["frames"]
        if applied > 0:
            self._state = batch[applied - 1][0]
            self.frames_applied += applied
            self.pinch_blips = self._state.pinch_blips
        return res

    # -- Actor-compatible public API ------------------------------------------

    def observe(self):
        observation = self.sim.observe()
        rig = observation["rig"]
        require(distance(rig["position"], self.body.origin) < 1e-3, "body_moved",
                start=self.body.origin, now=rig["position"])
        head = observation["head"]
        self.body.check_head(tuple(head["position"]), tuple(head["forward"]))
        return observation

    def wait(self, seconds, stop_on=None):
        return self._commit_batch(self._make_batch(max(1, round(seconds / DT))), stop_on=stop_on)

    def _clamped_head_dir(self, point):
        yaw, pitch = self.body.head_angles(unit(sub(point, self._state.head_pos)))
        p = self.body.profile
        yaw = math.radians(max(-p.max_yaw, min(p.max_yaw, yaw)))
        pitch = math.radians(max(-p.max_pitch_down, min(p.max_pitch_up, pitch)))
        return self.body.direction((math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)))

    def look_at(self, point):
        eye = self._state.head_pos
        forward = unit(sub(point, eye))
        self.body.check_head(eye, forward)
        self._turn_head(forward)

    def face(self, point):
        self._turn_head(self._clamped_head_dir(point))

    def _turn_head(self, end_fwd, seconds=None):
        start_fwd = self._state.head_fwd
        if degrees_between(start_fwd, end_fwd) < 0.5:
            return
        dur = seconds if seconds is not None else self.body.head_seconds(start_fwd, end_fwd)
        n = max(2, round(dur / DT))
        snap = self._clone(self._state)
        batch = []
        for i in range(1, n + 1):
            snap = self._clone(snap)
            snap.head_fwd = unit(lerp3(start_fwd, end_fwd, min_jerk(i / n)))
            batch.append((snap, self._frame_from(snap)))
        self._commit_batch(batch)

    def lean(self, offset, at):
        eye = add(self.body.neck, sub(self.body.world(offset), self.body.origin))
        forward = unit(sub(at, eye))
        self.body.check_head(eye, forward)
        start_eye, start_fwd = self._state.head_pos, self._state.head_fwd
        n = max(2, round(max(distance(start_eye, eye) / 0.3, 0.1) / DT))
        snap = self._clone(self._state)
        batch = []
        for i in range(1, n + 1):
            s = min_jerk(i / n)
            snap = self._clone(snap)
            snap.head_pos = lerp3(start_eye, eye, s)
            snap.head_fwd = unit(lerp3(start_fwd, forward, s))
            batch.append((snap, self._frame_from(snap)))
        self._commit_batch(batch)

    def swivel(self, degrees, seconds=1.5):
        n = max(2, round(seconds / DT))
        turn_step = math.radians(degrees / n)
        snap = self._clone(self._state)
        batch = []
        for _ in range(n):
            snap = self._clone(snap)
            snap.head_pos = add(self.body.origin, rotated(sub(snap.head_pos, self.body.origin), turn_step))
            snap.head_fwd = rotated(snap.head_fwd, turn_step)
            for side in ("left", "right"):
                st = self._hand(snap, side)
                st.palm_pos = add(self.body.origin, rotated(sub(st.palm_pos, self.body.origin), turn_step))
                st.aim_dir = rotated(st.aim_dir, turn_step)
                st.palm_rot = qnorm(qmul(qaxis_angle((0, 1, 0), turn_step), st.palm_rot))
            batch.append((snap, self._frame_from(snap)))
        self._commit_batch(batch)
        b = self.body
        full_turn = math.radians(degrees)
        self.body = Body(b.profile, b.limits, {"position": b.origin, "x": rotated(b.axes[0], full_turn),
                                                "y": b.axes[1], "z": rotated(b.axes[2], full_turn)})

    def move_hand(self, side, end_palm, end_rot=None, at=None, seconds=None, arc_lift=0.0,
                  probe=True, carrying=False, stop_on=None):
        """Smooth minimum-jerk palm movement verified against Body limits and real room colliders."""
        st0 = self._hand(self._state, side)
        require(st0.aim_tracked or st0.joints_tracked, "untracked", hand=side)
        start_palm, start_rot, start_aim = st0.palm_pos, st0.palm_rot, st0.aim_dir
        self.body.check_hand(side, end_palm)
        if end_rot is None:
            end_rot = self._palm_rot_for(side, end_palm)
        dist = distance(start_palm, end_palm)
        if seconds is None:
            dur = max(1.875 * dist / (self.body.profile.hand_speed * 0.7), 0.12)
        else:
            self.body.hand_seconds(start_palm, end_palm, seconds)
            dur = max(seconds, 0.05)
        n = max(2, round(dur / DT))

        def build_points(lift):
            pts = []
            for i in range(1, n + 1):
                s = min_jerk(i / n)
                p = add(lerp3(start_palm, end_palm, s), (0.0, lift * math.sin(math.pi * s), 0.0))
                self.body.check_hand(side, p)
                pts.append(p)
            return pts

        pts = build_points(arc_lift)
        if probe:
            step = max(1, len(pts) // max(2, int(dist / 0.03)))
            check_pts = [start_palm] + pts[::step] + [pts[-1]]
            res = self.sim.probe(check_pts, self.body.limits.hand_radius)
            if not res["clear"] and arc_lift < 0.08:
                try:
                    pts = build_points(0.08)
                    check_pts = [start_palm] + pts[::step] + [pts[-1]]
                    res = self.sim.probe(check_pts, self.body.limits.hand_radius)
                except ConstraintError:
                    pass
            require(res["clear"], "path_blocked", hand=side, blocker=res.get("blocker"), at=res.get("at"))

        blip_frames = round(self.faults.carry_pinch_blip_s / DT)
        blip_start = n // 2 if (carrying and st0.trigger_pressed and blip_frames > 0 and n > blip_frames + 4) else -1
        blip_end = blip_start + blip_frames if blip_start >= 0 else -1

        snap = self._clone(self._state)
        batch = []
        for idx, p in enumerate(pts):
            s = min_jerk((idx + 1) / n)
            snap = self._clone(snap)
            st = self._hand(snap, side)
            st.palm_pos = p
            st.palm_rot = qslerp(start_rot, end_rot, s)
            if at is not None:
                aim_origin = add(p, qrot(st.palm_rot, self.template.aim_offset(side, self.hand_scale)))
                to_target = sub(at, aim_origin)
                target_aim = unit(to_target) if length(to_target) > 1e-4 else start_aim
                st.aim_dir = unit(lerp3(start_aim, target_aim, s))
            else:
                st.aim_dir = unit(qrot(st.palm_rot, (0.0, 1.0, 0.0)))
            buttons = []
            if idx == blip_start:
                st.trigger_pressed = False
                st.pinch = PINCH_OPEN_EDGE - 0.1
                buttons.append([side, "trigger_click", False])
                snap.pinch_blips += 1
            elif idx == blip_end:
                st.trigger_pressed = True
                st.pinch = 1.0
                buttons.append([side, "trigger_click", True])
            batch.append((snap, self._frame_from(snap, buttons=buttons)))
        return self._commit_batch(batch, stop_on=stop_on)

    def set_pinch(self, side, pressed, hold_after=0.0):
        """Animate fingers into/out of pinch, firing trigger_click at the threshold edge."""
        st0 = self._hand(self._state, side)
        dur = self.faults.pinch_close_s if pressed else self.faults.pinch_open_s
        n = max(2, round(dur / DT))
        start_p = st0.pinch
        end_p = 1.0 if pressed else 0.0
        fired = (st0.trigger_pressed == pressed)
        snap = self._clone(self._state)
        batch = []
        for i in range(1, n + 1):
            snap = self._clone(snap)
            st = self._hand(snap, side)
            st.pinch = start_p + (end_p - start_p) * min_jerk(i / n)
            buttons = []
            if not fired and ((pressed and st.pinch >= PINCH_CLOSE_EDGE) or (not pressed and st.pinch <= PINCH_OPEN_EDGE)):
                st.trigger_pressed = pressed
                if self.faults.pinch_drift_deg > 0.0:
                    sd = math.radians(self.faults.pinch_drift_deg)
                    st.drift_ang = (self.rng.gauss(0.0, sd), self.rng.gauss(0.0, sd * 0.7))
                    st.drift_decay = 1.0
                buttons.append([side, "trigger_click", pressed])
                fired = True
            batch.append((snap, self._frame_from(snap, buttons=buttons)))
        for _ in range(round(hold_after / DT)):
            snap = self._clone(snap)
            batch.append((snap, self._frame_from(snap)))
        self._commit_batch(batch)

    def point(self, side, point, look=True, aim=None, expect=None):
        if look:
            self.face(point)
        self.body.check_view(self.observe()["head"], point)
        ready = self.body.ready(side)
        self.move_hand(side, ready, at=aim or point, arc_lift=0.02)
        if expect is not None:
            for offset in REAIM:
                if self.observe()["hands"][side]["aimed"] == expect:
                    break
                spot = add(ready, sub(self.body.world(offset), self.body.origin))
                try:
                    self.move_hand(side, spot, at=point, arc_lift=0.01)
                except ConstraintError:
                    continue
        self.set_pinch(side, True, hold_after=0.06)
        self.set_pinch(side, False, hold_after=0.04)

    def touch(self, side, point, radius, look=True):
        if look:
            self.face(point)
        self.body.check_view(self.observe()["head"], point)
        tip_local = self.template.local_index_tip(side, pinch=0.0, scale=self.hand_scale)
        palm_pos, palm_rot = self.solve_palm_for_contact(side, point, tip_local)
        above = add(palm_pos, (0.0, max(0.05, radius + 0.03), 0.0))
        self.move_hand(side, self.body.ready(side), at=point)
        self.move_hand(side, above, end_rot=palm_rot, at=point, arc_lift=0.03)
        self.move_hand(side, palm_pos, end_rot=palm_rot, at=point)
        self.wait(0.08)
        self.move_hand(side, self.body.ready(side), at=point, arc_lift=0.03)

    def carry(self, side, point, radius, to, release_delay):
        self.face(point)
        self.body.check_view(self.observe()["head"], point)
        # Solve pickup at PINCH_CLOSE_EDGE (where trigger_click asserts) with fallback offsets inside pickup box.
        pinch_local = self.template.local_pinch_mid(side, pinch=PINCH_CLOSE_EDGE, scale=self.hand_scale)
        fwd = self.body.forward
        offsets = ((0.0, 0.0, 0.0), mul(fwd, 0.015), mul(fwd, 0.025), (0.0, 0.015, 0.0))
        pick_palm, pick_rot = self.solve_palm_for_contact(side, point, pinch_local, offsets=offsets)
        above = add(pick_palm, (0.0, max(0.06, radius + 0.04), 0.0))
        self.move_hand(side, self.lifted(side), at=point, arc_lift=0.02)
        self.move_hand(side, above, end_rot=pick_rot, at=point, arc_lift=0.03)
        self.move_hand(side, pick_palm, end_rot=pick_rot, at=point)
        self.set_pinch(side, True, hold_after=0.05)
        self.move_hand(side, add(pick_palm, (0.0, 0.06, 0.0)), end_rot=pick_rot, at=to, carrying=True)
        self.put(side, to, release_delay)

    def put(self, side, to, release_delay):
        self.face(to)
        self.body.check_view(self.observe()["head"], to)
        # Solve drop at PINCH_OPEN_EDGE so the object releases directly on `to` when trigger_click opens.
        pinch_local = self.template.local_pinch_mid(side, pinch=PINCH_OPEN_EDGE, scale=self.hand_scale)
        drop_palm, drop_rot = self.solve_palm_for_contact(side, to, pinch_local)
        self.move_hand(side, drop_palm, end_rot=drop_rot, at=to, arc_lift=0.04, carrying=True)
        self.set_pinch(side, False, hold_after=release_delay + 0.12)
        self.move_hand(side, self.lifted(side), at=to, arc_lift=0.02)

    def sweep(self, side, direction, length=0.25, seconds=0.35, stop_on=None):
        direction = unit(direction)
        ready = self.body.ready(side)
        start = sub(ready, mul(direction, length * 0.5))
        end = add(ready, mul(direction, length * 0.5))
        self.body.path(side, start, end)
        self.body.hand_seconds(start, end, seconds)
        palm_norm = self.body.direction((0.25 if side == "left" else -0.25, -0.75, -0.55))
        start_rot = self._palm_rot_for(side, start, palm_normal=palm_norm)
        end_rot = self._palm_rot_for(side, end, palm_normal=palm_norm)
        # Minimum-jerk peak speed is 1.875 * dist / T; keep peak <= 0.14 m/s < Pointer.sweep_speed (0.20).
        creep_d = distance(self._hand(self._state, side).palm_pos, start)
        creep_s = max(1.875 * creep_d / 0.14, 0.25)
        self.move_hand(side, start, end_rot=start_rot, seconds=creep_s)
        self.wait(0.22)
        res = self.move_hand(side, end, end_rot=end_rot, seconds=seconds, stop_on=stop_on)
        if not res.get("matched"):
            self.wait(0.50, stop_on=stop_on)

    def hold(self, side, point):
        self.face(point)
        pinch_local = self.template.local_pinch_mid(side, pinch=0.0, scale=self.hand_scale)
        palm, rot = self.solve_palm_for_contact(side, point, pinch_local)
        self.move_hand(side, palm, end_rot=rot, at=point)

    def throw(self, side, way, seconds=0.25):
        hand = self._hand(self._state, side)
        self.move_hand(side, add(hand.palm_pos, way), end_rot=hand.palm_rot, seconds=seconds)
        self.wait(0.05)

    def help(self, side="right"):
        down = self._hand(self._state, side).palm_pos
        x = self.body.profile.shoulder_half_width * (-1 if side == "left" else 1)
        up = self.body.world((x, self.body.profile.eye_height + 0.14, -0.26))
        rot_up = self._palm_rot_for(side, up, fingers_hint=self.body.direction((0.0, 0.9, -0.35)),
                                    palm_normal=self.body.direction((0.0, -0.3, -0.95)))
        self.move_hand(side, up, end_rot=rot_up)
        self.wait(0.55)
        self.move_hand(side, down)

    def rest(self, side):
        self.move_hand(side, self.body.rest(side))

    def lose_tracking(self, side, aim=True, joints=True):
        snap = self._clone(self._state)
        st = self._hand(snap, side)
        if aim:
            st.aim_tracked = False
        if joints:
            st.joints_tracked = False
        self._commit_batch([(snap, self._frame_from(snap))])

    def regain_tracking(self, side):
        snap = self._clone(self._state)
        st = self._hand(snap, side)
        st.aim_tracked = True
        st.joints_tracked = True
        self._commit_batch([(snap, self._frame_from(snap))])

    # -- butterfly net support ------------------------------------------------

    def take_net(self, side, grip_pos):
        """Reach to the net handle on the table, pinch to hold it, and lift to ready pose."""
        self.face(grip_pos)
        pinch_local = self.template.local_pinch_mid(side, pinch=PINCH_CLOSE_EDGE, scale=self.hand_scale)
        palm_pos, palm_rot = self.solve_palm_for_contact(side, grip_pos, pinch_local)
        above = add(palm_pos, (0.0, 0.08, 0.0))
        self.move_hand(side, above, end_rot=palm_rot, at=grip_pos, arc_lift=0.03)
        self.move_hand(side, palm_pos, end_rot=palm_rot, at=grip_pos)
        self.set_pinch(side, True, hold_after=0.05)
        self.set_pinch(side, False, hold_after=0.03)
        self.move_hand(side, self.body.ready(side), at=add(self._state.head_pos, mul(self.body.forward, 0.72)),
                       arc_lift=0.04)

    def swing_net(self, side, start_hoop, end_hoop, hoop_reach, seconds=0.38, stop_on=None):
        """Creep net to `start_hoop`, then swing smoothly to `end_hoop` obeying Body arm limits."""
        eye = self._state.head_pos
        shoulder = self.body.shoulder(side)
        anchor = lerp3(eye, shoulder, 0.5)
        pinch_local = self.template.local_pinch_mid(side, pinch=0.0, scale=self.hand_scale)
        palm_norm = self.body.direction((0.25 if side == "left" else -0.25, -0.75, -0.55))

        def hoop_to_palm(hoop):
            out = unit(sub(hoop, anchor))
            grip = sub(hoop, mul(out, hoop_reach))
            return self.solve_palm_for_contact(side, grip, pinch_local, normals=(palm_norm,))

        start_palm, start_rot = hoop_to_palm(start_hoop)
        end_palm, end_rot = hoop_to_palm(end_hoop)
        self.face(lerp3(start_hoop, end_hoop, 0.5))
        creep_d = distance(self._hand(self._state, side).palm_pos, start_palm)
        res = self.move_hand(side, start_palm, end_rot=start_rot, at=start_hoop,
                             seconds=max(1.875 * creep_d / 0.16, 0.25), probe=False, stop_on=stop_on)
        if res.get("matched"):
            return True
        self.wait(0.12, stop_on=stop_on)

        # Swing along the arc so the hoop moves continuously through the target line.
        n = max(4, round(seconds / DT))
        snap = self._clone(self._state)
        batch = []
        for i in range(1, n + 1):
            s = min_jerk(i / n)
            hoop = lerp3(start_hoop, end_hoop, s)
            out = unit(sub(hoop, anchor))
            grip = sub(hoop, mul(out, hoop_reach))
            rot = qslerp(start_rot, end_rot, s)
            palm_p = sub(grip, qrot(rot, pinch_local))
            self.body.check_hand(side, palm_p)
            snap = self._clone(snap)
            st = self._hand(snap, side)
            st.palm_pos = palm_p
            st.palm_rot = rot
            st.aim_dir = out
            batch.append((snap, self._frame_from(snap)))
        res = self._commit_batch(batch, stop_on=stop_on)
        return bool(res.get("matched"))
