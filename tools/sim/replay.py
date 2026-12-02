"""Replay a trajectory's tracked input through the real PC Sim app."""

import argparse
import json
from pathlib import Path

from client import PLANS, TRIALS, Sim, SimError, block, plan


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("recording", type=Path, help="Full trajectory .mcap file or decoded .jsonl")
    scene = parser.add_mutually_exclusive_group()
    scene.add_argument("--entry", action="store_true", help="start at Intro")
    scene.add_argument("--plan", choices=PLANS, help="use a built-in session plan")
    scene.add_argument("--trial", choices=TRIALS, help="use a one-round plan")
    scene.add_argument("--plan-spec", type=Path, help="use a Sim JSON plan specification")
    parser.add_argument("--until-trial", action="store_true", help="wait for a running trial before feeding input")
    parser.add_argument("--rendered", action="store_true", help="show the game window")
    parser.add_argument("--trajectory", action="store_true", help="record the live replay on the test profile")
    parser.add_argument("--keep-profile", action="store_true", help="reuse and retain the specified test profile")
    parser.add_argument("--profile", default="test_trajectory_replay")
    parser.add_argument("--out", type=Path)
    parser.add_argument("--align", type=float, nargs=7, metavar=("X", "Y", "Z", "QX", "QY", "QZ", "QW"),
                        help="rigid transform from recorded world to sim world")
    args = parser.parse_args()
    if not args.profile.startswith("test"):
        parser.error("--profile must start with 'test'")
    if not args.recording.is_file():
        parser.error(f"missing trajectory {args.recording}")
    plan_spec = args.plan
    if args.trial:
        plan_spec = plan(block(args.trial))
    elif args.plan_spec:
        plan_spec = json.loads(args.plan_spec.read_text(encoding="utf-8"))
    sim = Sim(plan_spec, profile=args.profile, out=args.out, rendered=args.rendered, entry=args.entry,
              keep_profile=args.keep_profile, trajectory=args.trajectory)
    try:
        sim.start()
        if args.until_trial and not sim.run_until("trial_started", timeout=60):
            parser.error("the simulated app did not start a trial")
        report = sim.replay(args.recording, args.align)
        print(json.dumps({**report, "trace": str(sim.out / "trace.jsonl")}))
    except (ValueError, SimError) as exc:
        parser.error(str(exc))
    finally:
        sim.close(keep_profile=args.keep_profile or args.trajectory)


if __name__ == "__main__":
    main()
