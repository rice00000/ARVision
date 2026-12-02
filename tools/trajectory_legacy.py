"""Legacy ARVTRJ01 decoding for one-way migration."""

import json
import struct
import sys

MAGIC = b"ARVTRJ01"
MAX_BLOCK_BYTES = 4 * 1024 * 1024
BLOCK_HEADER = struct.Struct("<I")
RECORD_HEADER = struct.Struct("<BI")
FRAME_HEADER = struct.Struct("<QI21f2B")
JOINT = struct.Struct("<B7f")
OBJECT_COUNT = struct.Struct("<H")
OBJECT = struct.Struct("<I7f")
COMPACT_FRAME_HEADER = struct.Struct("<QI3h")
COMPACT_JOINT = struct.Struct("<B3h")
COMPACT_OBJECT = struct.Struct("<I3h")
JOINTS_PER_HAND = 26
JOINT_BYTES = 2 * JOINTS_PER_HAND * JOINT.size
COMPACT_JOINTS_PER_HAND = 3


def decode_frame(payload):
    object_count_offset = FRAME_HEADER.size + JOINT_BYTES
    object_offset = object_count_offset + OBJECT_COUNT.size
    if len(payload) < object_offset:
        raise ValueError("short frame")
    object_count, = OBJECT_COUNT.unpack_from(payload, object_count_offset)
    if len(payload) != object_offset + object_count * OBJECT.size:
        raise ValueError("frame size disagrees with its object count")
    header = FRAME_HEADER.unpack_from(payload)
    joints = list(JOINT.iter_unpack(payload[FRAME_HEADER.size:object_count_offset]))
    return {
        "event": "frame",
        "t_us": header[0],
        "seq": header[1],
        "head": header[2:9],
        "aim": (header[9:16], header[16:23]),
        "input": header[23:25],
        "hands": (joints[:JOINTS_PER_HAND], joints[JOINTS_PER_HAND:]),
        "objects": list(OBJECT.iter_unpack(payload[object_offset:])),
    }


def _metres(coordinates):
    return tuple(None if value == -32768 else value / 1000 for value in coordinates)


def decode_compact_frame(payload):
    hand_size = COMPACT_JOINTS_PER_HAND
    count_offset = COMPACT_FRAME_HEADER.size + 2 * hand_size * COMPACT_JOINT.size
    object_offset = count_offset + OBJECT_COUNT.size
    if len(payload) < object_offset:
        raise ValueError("short compact frame")
    object_count, = OBJECT_COUNT.unpack_from(payload, count_offset)
    if len(payload) != object_offset + object_count * COMPACT_OBJECT.size:
        raise ValueError("compact frame size disagrees with its object count")
    t_us, seq, *head = COMPACT_FRAME_HEADER.unpack_from(payload)
    joints = [(flags, *_metres(position))
              for flags, *position in COMPACT_JOINT.iter_unpack(payload[COMPACT_FRAME_HEADER.size:count_offset])]
    return {
        "event": "frame",
        "encoding": "compact",
        "t_us": t_us,
        "seq": seq,
        "head": _metres(head),
        "hands": (joints[:hand_size], joints[hand_size:]),
        "objects": [(object_id, *_metres(position))
                    for object_id, *position in COMPACT_OBJECT.iter_unpack(payload[object_offset:])],
    }


def decode_block(data):
    block = memoryview(data)
    cursor = 0
    while cursor < len(block):
        if len(block) - cursor < RECORD_HEADER.size:
            raise ValueError("short record header")
        kind, size = RECORD_HEADER.unpack_from(block, cursor)
        cursor += RECORD_HEADER.size
        end = cursor + size
        if end > len(block):
            raise ValueError("record extends beyond its block")
        payload = block[cursor:end]
        cursor = end
        if kind == 2:
            yield decode_frame(payload)
        elif kind == 3:
            yield decode_compact_frame(payload)
        elif kind == 1:
            event = json.loads(payload.tobytes().decode("utf-8"))
            if (not isinstance(event, dict) or not isinstance(event.get("event"), str)
                    or type(event.get("t_us")) is not int or event["t_us"] < 0):
                raise ValueError("event lacks a name or timestamp")
            yield event
        else:
            raise ValueError(f"unknown record kind {kind}")


def records(file, on_truncated):
    """Read ordered records, recovering the complete blocks before a short tail."""
    if file.read(len(MAGIC)) != MAGIC:
        raise ValueError("unsupported trajectory header (expected ARVTRJ01)")
    while True:
        offset = file.tell()
        prefix = file.read(BLOCK_HEADER.size)
        if not prefix:
            return
        if len(prefix) != BLOCK_HEADER.size:
            on_truncated(offset)
            return
        size, = BLOCK_HEADER.unpack(prefix)
        if not 0 < size <= MAX_BLOCK_BYTES:
            raise ValueError(f"invalid block size {size} at byte {offset}")
        block = file.read(size)
        if len(block) != size:
            on_truncated(offset)
            return
        try:
            yield from decode_block(block)
        except ValueError as exc:
            raise ValueError(f"block at byte {offset}: {exc}") from exc


def read_capture(path, on_truncated=None):
    def warn(offset):
        print(f"Incomplete final block at byte {offset} of {path}. Recovered complete blocks.", file=sys.stderr)

    with path.open("rb") as file:
        yield from records(file, on_truncated or warn)
