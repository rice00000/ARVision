extends RefCounted
## A recording (MCAP, written by trajectory.gd) as rows of a table: where the head and hands were during rounds, in
## metres. The rest of a recording (objects, rotations, button edges) stays in the file: tools/trajectory.py.

const Writer := preload("res://modules/trajectory/trajectory_writer.gd")
const POINTS: Array[String] = ["head", "left_palm", "left_index", "left_thumb", "right_palm", "right_index", "right_thumb"]
## Where the six hand points are among Full's 52 joints (palm, index tip, thumb tip; left then right).
const JOINTS: Array[int] = [0, 10, 5, 26, 36, 31]
const POSITION_VALID := 4
const CHUNK := 0x06
const MESSAGE := 0x05

var _lines := PackedStringArray()
var _before := ""   # the columns that say who
var _round := ""
var _trial := ""
var _segment := 0
var _paused := false
var _taught := false   # the teaching hand plays
var _held_at := 0      # since when the round's clock stands still, for either; 0 = it runs
var _began := 0


static func header() -> String:
	var columns: Array[String] = ["child", "save", "round_id", "trial", "segment", "seconds"]
	for point in POINTS:
		for axis: String in ["x", "y", "z"]:
			columns.append("%s_%s" % [point, axis])
	return ",".join(columns)


## The rows of the recording at [param path], each starting with [param who]. One that broke off gives what is whole.
func read(path: String, who: String) -> PackedStringArray:
	_before = who
	var file := FileAccess.open(path, FileAccess.READ)
	file.seek(Writer.MAGIC_HEX.length() / 2)
	while file.get_position() + Writer.RECORD_HEADER <= file.get_length():
		var kind := file.get_8()
		var size := file.get_64()
		if size > file.get_length() - file.get_position():
			break
		if kind == CHUNK:
			_read_chunk(file.get_buffer(size))
		else:
			file.seek(file.get_position() + size)
	return _lines


## A chunk: times (16), size (8), checksum (4), compression (text), records (sized).
func _read_chunk(chunk: PackedByteArray) -> void:
	var name := chunk.decode_u32(28)
	var records := chunk.slice(32 + name + 8)
	if name > 0:
		records = records.decompress(chunk.decode_u64(16), FileAccess.COMPRESSION_ZSTD)
	var at := 0
	while at < records.size():
		var size := records.decode_u64(at + 1)
		if records[at] == MESSAGE:
			var body := at + Writer.RECORD_HEADER + Writer.MESSAGE_FIELDS
			var end := at + Writer.RECORD_HEADER + size
			var channel := records.decode_u16(at + Writer.RECORD_HEADER)
			if channel == Writer.EVENT_CHANNEL:
				_read_event(JSON.parse_string(records.slice(body, end).get_string_from_utf8()),
					records.decode_u64(at + Writer.MESSAGE_LOG_TIME))
			elif _round and not _held_at:   # paused, it may be another child putting the headset on
				_read_frame(records, body, end, records.decode_u64(at + Writer.MESSAGE_LOG_TIME), channel == Writer.FULL_CHANNEL)
		at += Writer.RECORD_HEADER + size


func _read_event(event: Dictionary, time_ns: int) -> void:
	match event.event:
		"start", "pause":
			_paused = event.paused
			_hold(time_ns)
		"tutorial":
			_taught = event.on
			_hold(time_ns)
		"segment":
			_segment = event.segment
		"round_start":
			_round = event.round_id
			_trial = event.condition.trial if event.has("condition") else event.trial
			_began = time_ns - roundi(event.get("elapsed", 0.0) * 1e9)   # recording can start in the middle of a round
		"round_end":
			_round = ""
			_taught = false
			_hold(time_ns)


## The seconds count as [method Trial.seconds] does.
func _hold(time_ns: int) -> void:
	if _paused or _taught:
		if not _held_at:
			_held_at = time_ns
	elif _held_at:
		_began += time_ns - _held_at
		_held_at = 0


func _read_frame(bytes: PackedByteArray, at: int, end: int, time_ns: int, full: bool) -> void:
	var cells := PackedStringArray([_before, _round, _trial, str(_segment), String.num((time_ns - _began) / 1e9, 3)])
	var flags := 0   # where the flags start
	var hands := 0
	while at < end:
		var field := bytes[at] >> 3
		var packed := (bytes[at] & 7) == 2
		at += 1
		var size := 0
		var shift := 0
		while bytes[at] >= 128:
			size |= (bytes[at] & 127) << shift
			shift += 7
			at += 1
		size |= bytes[at] << shift
		at += 1
		if not packed:   # a button's bits, not a length
			continue
		if field == 1:
			if full:
				for axis in 3:
					cells.append(String.num(bytes.decode_float(at + axis * 4), 3))
			else:
				_append_millimetres(cells, bytes, at, size, -1)
		elif field == (6 if full else 2):
			flags = at
		elif field == (7 if full else 3):
			hands = at
			if not full:
				_append_millimetres(cells, bytes, at, size, flags)
		at += size
	if full:
		for joint in JOINTS:
			for axis in 3:
				cells.append(String.num(bytes.decode_float(hands + joint * 28 + axis * 4), 3)
					if bytes[flags + joint] & POSITION_VALID else "")
	_lines.append(",".join(cells))


## Zigzag varints in millimetres. A point whose flag ([param flags] is where they start, -1 for the head) says it was
## not seen stays empty.
func _append_millimetres(cells: PackedStringArray, bytes: PackedByteArray, at: int, size: int, flags: int) -> void:
	var end := at + size
	var index := 0
	while at < end:
		var value := 0
		var shift := 0
		while bytes[at] >= 128:
			value |= (bytes[at] & 127) << shift
			shift += 7
			at += 1
		value |= bytes[at] << shift
		at += 1
		var seen := flags < 0 or bytes[flags + index / 3] & POSITION_VALID
		cells.append(String.num(((value >> 1) ^ -(value & 1)) / 1000.0, 3) if seen else "")
		index += 1
