"""Verify the injected workload from run.tscn after pulling its MCAP recording."""
import argparse
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from trajectory import read_capture


def verify_full(rows):
    frames = segments = invalid = 0
    for row in rows:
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


def verify_compact(rows, size):
    frames = segments = invalid = 0
    paused_at = None
    paused_us = 0
    for row in rows:
        if row["event"] == "segment":
            segments += 1
        elif row["event"] == "pause" and row["reason"] == "headset":
            if row["held"]:
                paused_at = row["t_us"]
            else:
                assert paused_at is not None
                paused_us += row["t_us"] - paused_at
                paused_at = None
        elif row["event"] == "frame":
            assert row["encoding"] == "compact" and row["seq"] == frames and paused_at is None
            assert len(row["objects"]) == 1 and all(x is not None for x in row["objects"][0][1:])
            for side, (palm, index, thumb) in enumerate(row["hands"]):
                assert palm[0] & 4 and thumb[0] & 4
                assert abs(math.dist(thumb[1:], palm[1:]) - 0.005) < 0.002
                if index[0] & 4:
                    assert abs(math.dist(index[1:], palm[1:]) - 0.010) < 0.002
                else:
                    assert side == 0 and index[1:] == (None, None, None)
                    invalid += 1
            frames += 1
    assert row["event"] == "stop" and row["dropped"] == 0 and row["samples"] == frames
    seconds = (row["t_us"] - paused_us) / 1e6
    rate = frames / seconds
    assert abs(rate - 12) < 0.7 and invalid > 0 and segments == 2
    print(f"{frames} frames, {seconds:.2f} active s, {rate:.2f} Hz, {segments} segments, {invalid} missing index tips, "
          f"0 dropped, {size} bytes, P95 {row['sample_p95_us']} us, max {row['sample_max_us']} us")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("recording", type=Path)
    path = parser.parse_args().recording
    rows = read_capture(path)
    start = next(rows)
    assert start["event"] == "start"
    if start["mode"] == "compact":
        verify_compact(rows, path.stat().st_size)
    else:
        verify_full(rows)
