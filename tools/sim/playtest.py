"""Multi-game playtest runner using Child + 26-joint JointActor and MCAP auditing.

Reuses Child and Policy directly (zero duplicated game rules), drives the live
app through 60 Hz OpenXR 26-joint skeletons, validates research logs and MCAP
captures, and optionally exports the latest capture for trajectory_viewer.html.

Examples:
    python tools/sim/playtest.py
    python tools/sim/playtest.py --bodies small,medium,large --rounds 2 --update-viewer
    python tools/sim/playtest.py --games tidy,desk,sandwich --pinch-blip 0.06 --compact-mcap
"""

import argparse
import json
from pathlib import Path
import shutil
import sys
import time

SIM_DIR = Path(__file__).resolve().parent
TOOLS_DIR = SIM_DIR.parent
sys.path.insert(0, str(SIM_DIR))
sys.path.insert(0, str(TOOLS_DIR))

from body import add, load, mul  # noqa: E402
from child import Child  # noqa: E402
from client import ROOT, Sim, block, plan  # noqa: E402
from human_hand import FaultConfig, HandTemplate, INDEX_TIP, JointActor, PALM_JOINT, THUMB_TIP  # noqa: E402
import research_log  # noqa: E402
import trajectory  # noqa: E402

ALL_GAMES = (
    "find", "find_reach", "point_real", "tidy", "desk", "bookshelf", "sandwich",
    "motion", "motion_competing", "butterfly", "butterfly_swarm",
)
KEY_JOINTS = (PALM_JOINT, THUMB_TIP, INDEX_TIP)
FULL_VALID_MASK = 5  # POSITION_VALID | ORIENTATION_VALID (TrackedHand._valid)
COMPACT_VALID_MASK = 4  # POSITION_VALID


def make_plan(games, rounds):
    blocks = []
    for game in games:
        if game == "find":
            blocks.append(block("find", rounds=rounds, difficulty=0.4, ray=True, pause_between=0.6))
        elif game == "find_reach":
            blocks.append(block("find", rounds=rounds, difficulty=0.35, ray=False, pause_between=0.6))
        elif game == "point_real":
            blocks.append(block("point_real", rounds=rounds, difficulty=0.3, ray=True, pause_between=0.6))
        elif game == "tidy":
            blocks.append(block("tidy", rounds=rounds, difficulty=0.3, ray=False, pause_between=0.6))
        elif game == "desk":
            blocks.append(block("desk", rounds=rounds, difficulty=0.4, ray=False, pause_between=0.6))
        elif game == "bookshelf":
            blocks.append(block("bookshelf", rounds=rounds, difficulty=0.4, ray=False, pause_between=0.6))
        elif game == "sandwich":
            blocks.append(block("sandwich", rounds=rounds, difficulty=0.5, ray=False, pause_between=0.6))
        elif game == "motion":
            blocks.append(block("motion", rounds=rounds, difficulty=0.3, ray=False, pause_between=0.6))
        elif game == "motion_competing":
            blocks.append(block("motion_competing", rounds=rounds, difficulty=0.25, ray=False, pause_between=0.6))
        elif game == "butterfly":
            blocks.append(block("butterfly", rounds=rounds, difficulty=0.2, ray=False,
                                pins={"butterflies": 3.0}, pause_between=0.8))
        elif game == "butterfly_swarm":
            blocks.append(block("butterfly_swarm", rounds=rounds, difficulty=0.2, ray=False, pause_between=0.6))
        else:
            raise ValueError(f"unknown game preset: {game}")
    return plan(*blocks)


def audit_mcap(path):
    """Single-pass MCAP audit checking stop event, sequence integrity, and true both-hand key-joint coverage."""
    truncated = []
    mode = None
    frames = 0
    both_valid = 0
    missing_seq = 0
    last_seq = None
    has_stop = False
    markers = 0
    for row in trajectory.read_capture(path, truncated.append):
        ev = row["event"]
        if ev == "start":
            mode = row.get("mode")
        elif ev == "stop":
            has_stop = True
        elif ev == "marker":
            markers += 1
        elif ev == "frame":
            frames += 1
            if last_seq is not None:
                missing_seq += max(0, row["seq"] - last_seq - 1)
            last_seq = row["seq"]
            if row.get("encoding") == "compact":
                ok = all(len(hand) == 3 and all((j[0] & COMPACT_VALID_MASK) == COMPACT_VALID_MASK for j in hand)
                         for hand in row["hands"])
            else:
                ok = all(len(hand) == 26 and all((hand[k][0] & FULL_VALID_MASK) == FULL_VALID_MASK for k in KEY_JOINTS)
                         for hand in row["hands"])
            if ok:
                both_valid += 1
    issues = []
    if not has_stop:
        issues.append("missing stop event")
    if frames == 0:
        issues.append("zero frames")
    if missing_seq > 0:
        issues.append(f"{missing_seq} missing frame sequences")
    if truncated:
        issues.append(f"truncated at byte {truncated[0]}")
    return {
        "file": path.name, "mode": mode, "bytes": path.stat().st_size, "frames": frames,
        "both_hands_valid_ratio": round(both_valid / max(frames, 1), 3),
        "markers": markers, "issues": issues,
    }


def run_one(games, body, perception, faults, rounds, seed, full_mcap, out_dir, rendered=False):
    tag = f"{body}_{perception}_s{seed}"
    run_dir = out_dir / tag
    run_dir.mkdir(parents=True, exist_ok=True)
    profile = f"test_playtest_{tag}"[:48]
    bodies, _, _ = load()
    spec = make_plan(games, rounds)
    block_labels = list(games)
    template = HandTemplate()

    t0 = time.monotonic()
    round_reports = []
    sim = Sim(spec, profile=profile, eye=bodies[body].eye_height,
              rendered=rendered, out=run_dir / "sim", trajectory=full_mcap)
    profile_dir = None
    log_path = None
    try:
        sim.start()
        actor = JointActor(sim, body=body, faults=faults, seed=seed, template=template)
        child = Child(sim, body=body, perception=perception, seed=seed + 1000, actor=actor)
        last_block = -1
        while True:
            event = sim.run_until("trial_started", "session_finished", timeout=180.0)
            if event is None:
                raise RuntimeError("session stalled waiting for trial_started/session_finished")
            if event["event"] == "session_finished":
                break
            block_idx = sim.observe()["session"]["block_index"]
            if block_idx != last_block:
                # Reorient head naturally ahead when transitioning to a new game block.
                actor.face(add(actor.body.neck, mul(actor.body.forward, 1.0)))
                last_block = block_idx
            ended = child.play_round(event)
            data = ended.get("data", {}) if ended else {}
            round_reports.append({
                "preset": block_labels[block_idx] if 0 <= block_idx < len(block_labels) else event["trial"],
                "trial": event["trial"],
                "round": event["condition"]["round"],
                "success": bool(ended and ended["event"] == "trial_ended" and ended.get("success", False)),
                "first_try": bool(data.get("first_try", False)),
                "tries": int(data.get("tries", 0)),
                "hint": int(data.get("hint", 0)),
                "seconds": round(float(data.get("seconds", 0.0)), 2),
            })
        log_path = Path(sim.observe()["log_path"])
        profile_dir = sim.profile_dir
        frames_applied = actor.frames_applied
        pinch_blips = actor.pinch_blips
    finally:
        # Close engine first so final trajectory_stop and session_end flush to disk before auditing.
        sim.close(keep_profile=True)

    log_problems = []
    if log_path is None or not log_path.is_file():
        log_problems.append("missing research log")
    else:
        log_problems = research_log.problems(research_log.read(log_path))

    mcap_dir = run_dir / "mcap"
    mcap_dir.mkdir(parents=True, exist_ok=True)
    mcap_copies = []
    mcap_audits = []
    if profile_dir and (profile_dir / "trajectory").is_dir():
        for src in sorted((profile_dir / "trajectory").glob("*.mcap")):
            dst = mcap_dir / src.name
            shutil.copy2(src, dst)
            mcap_copies.append(dst)
            mcap_audits.append(audit_mcap(dst))
    if profile_dir and profile_dir.name.startswith("test"):
        shutil.rmtree(profile_dir, ignore_errors=True)

    mcap_issues = [f"{m['file']}: {', '.join(m['issues'])}" for m in mcap_audits if m["issues"]]
    expected_mcaps = 1 if full_mcap else len(round_reports)
    if len(mcap_audits) < expected_mcaps:
        mcap_issues.append(f"expected >= {expected_mcaps} MCAP files, found {len(mcap_audits)}")

    return {
        "tag": tag, "body": body, "perception": perception, "seed": seed,
        "mode": "full" if full_mcap else "compact",
        "wall_seconds": round(time.monotonic() - t0, 1),
        "frames_applied": frames_applied, "pinch_blips": pinch_blips,
        "rounds": round_reports, "log_problems": log_problems,
        "mcaps": mcap_audits, "mcap_issues": mcap_issues,
        "mcap_paths": [str(p) for p in mcap_copies],
    }


def write_report(runs, out_path):
    lines = ["# ARVision 26-Joint Playtest Report", ""]
    for run in runs:
        rounds = run["rounds"]
        ok = sum(1 for r in rounds if r["success"])
        first = sum(1 for r in rounds if r["first_try"])
        lines.append(
            f"## `{run['tag']}` ({run['mode']} MCAP, {run['wall_seconds']}s, "
            f"{run['frames_applied']} frames, blips={run['pinch_blips']})"
        )
        lines.append(
            f"- Rounds: **{ok}/{len(rounds)}** OK, **{first}/{len(rounds)}** first-try | "
            f"Log issues: **{len(run['log_problems'])}** | MCAP issues: **{len(run['mcap_issues'])}**"
        )
        lines.append("")
        lines.append("| Preset | Round | OK | 1st | Tries | Hint | Sec |")
        lines.append("|---|---:|:---:|:---:|---:|---:|---:|")
        for r in rounds:
            lines.append(
                f"| {r['preset']} | {r['round']} | {'Y' if r['success'] else 'N'} | "
                f"{'Y' if r['first_try'] else 'N'} | {r['tries']} | {r['hint']} | {r['seconds']:.1f} |"
            )
        if run["log_problems"]:
            lines.append("\nLog problems: " + "; ".join(run["log_problems"]))
        if run["mcap_issues"]:
            lines.append("\nMCAP problems: " + "; ".join(run["mcap_issues"]))
        for m in run["mcaps"][:6]:
            lines.append(
                f"- MCAP `{m['file']}` ({m['mode']}): {m['frames']} frames, {m['bytes'] / 1024:.1f} KB, "
                f"both-hands key-joints valid {m['both_hands_valid_ratio'] * 100:.1f}%, markers={m['markers']}"
            )
        lines.append("")
    out_path.write_text("\n".join(lines), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--games", default=",".join(ALL_GAMES))
    parser.add_argument("--bodies", default="medium", help="comma-separated body profiles (small,medium,large)")
    parser.add_argument("--perception", default="typical", choices=("strong", "typical", "weak"))
    parser.add_argument("--rounds", type=int, default=2)
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--tremor", type=float, default=0.0015, help="OU hand position tremor in metres (default 0.0015)")
    parser.add_argument("--pinch-drift", type=float, default=1.2, help="pinch-edge aim drift in degrees (default 1.2)")
    parser.add_argument("--pinch-blip", type=float, default=0.0, help="brief mid-carry pinch dropout seconds (e.g. 0.06)")
    parser.add_argument("--inferred-joints", action="store_true", help="mark joints OpenXR-inferred (VALID without TRACKED)")
    parser.add_argument("--compact-mcap", action="store_true", help="record Compact 12 Hz per-round MCAPs")
    parser.add_argument("--rendered", action="store_true")
    parser.add_argument("--update-viewer", action="store_true", help="write latest MCAP to build/trajectory/latest.js")
    parser.add_argument("--out", type=Path, default=ROOT / "build" / "playtest" / "latest")
    args = parser.parse_args()

    games = [g.strip() for g in args.games.split(",") if g.strip()]
    bodies = [b.strip() for b in args.bodies.split(",") if b.strip()]
    faults = FaultConfig(
        tremor_pos=args.tremor, tremor_deg=args.tremor * 400.0,
        pinch_drift_deg=args.pinch_drift, carry_pinch_blip_s=args.pinch_blip,
        inferred_joints=args.inferred_joints,
    )
    args.out.mkdir(parents=True, exist_ok=True)
    runs = []
    all_mcaps = []
    for body in bodies:
        run = run_one(
            games=games, body=body, perception=args.perception, faults=faults,
            rounds=args.rounds, seed=args.seed, full_mcap=not args.compact_mcap,
            out_dir=args.out, rendered=args.rendered,
        )
        runs.append(run)
        all_mcaps.extend(Path(p) for p in run["mcap_paths"])
        ok = sum(1 for r in run["rounds"] if r["success"])
        print(f"[{run['tag']}] {ok}/{len(run['rounds'])} OK in {run['wall_seconds']}s | "
              f"frames={run['frames_applied']} mcaps={len(run['mcaps'])} "
              f"log_err={len(run['log_problems'])} mcap_err={len(run['mcap_issues'])}", flush=True)

    (args.out / "report.json").write_text(json.dumps(runs, indent=2), encoding="utf-8")
    md_path = args.out / "report.md"
    write_report(runs, md_path)
    print(f"Report written to {md_path}")
    if args.update_viewer and all_mcaps:
        print(f"Updated trajectory viewer payload: {trajectory.write_latest_js(all_mcaps)}")
    failed = any(
        not r["success"] for run in runs for r in run["rounds"]
    ) or any(run["log_problems"] or run["mcap_issues"] for run in runs)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
