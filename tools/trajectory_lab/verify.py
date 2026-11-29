"""Verify the injected workload from run.tscn after pulling a device recording."""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from trajectory import read_capture


def verify(path):
    frames = segments = invalid = 0
    for row in read_capture(path):
        if row["event"] == "segment":
            segments += 1
        if row["event"] != "frame":
            continue
        assert row["seq"] == frames
        for side, joints in enumerate(row["hands"]):
            assert len(joints) == 26
            for index, joint in enumerate(joints):
                if joint[0] == 0:
                    assert side == 0 and index == 10
                    invalid += 1
                else:
                    assert joint[0] == 15 and all(math.isfinite(x) for x in joint[1:])
                    assert abs(math.dist(joint[1:4], joints[0][1:4]) - index * 0.001) < 1e-5
        assert len(row["objects"]) == 1
        ball = row["objects"][0][1:4]
        if frames and last_segment == segments:
            assert abs(math.dist(ball, previous_ball) - 0.001) < 1e-5
        previous_ball, last_segment = ball, segments
        frames += 1
    assert frames == 2160 and segments == 2 and invalid == 219, (frames, segments, invalid)
    assert row["event"] == "stop" and row["dropped"] == 0
    print(f"{frames} frames, {segments} segments, {invalid} missing index tips, P95 {row['sample_p95_us']} us")


if __name__ == "__main__":
    verify(Path(sys.argv[1]))
