extends RefCounted
## Writes complete MCAP message batches as chunks on a worker. Open, push and close on the owner thread.

const Schema := preload("res://modules/trajectory/mcap_schema.gd")
const MAGIC_HEX := "894d434150300d0a"
const QUEUE_BYTES := 4 * 1024 * 1024
const EVENT_CHANNEL := 1
const FULL_CHANNEL := 2
const COMPACT_CHANNEL := 3
const EVENT_SCHEMA := '{"type":"object","properties":{"event":{"type":"string"},"t_us":{"type":"integer","minimum":0},"round_id":{"type":"string"}},"required":["event","t_us"]}'
const RECORD_HEADER := 9
const MESSAGE_FIELDS := 22
const MESSAGE_LOG_TIME := RECORD_HEADER + 6
const CHUNK_HEADER := 40

var _file: FileAccess
var _thread: Thread
var _mutex := Mutex.new()
var _ready := Semaphore.new()
var _pending: Array[PackedByteArray] = []
var _queued_bytes := 0
var _closing := false
var _error := OK
var _schemas := PackedByteArray()
var _channels := PackedByteArray()
var _chunk_indexes := PackedByteArray()


static func append_message(out: PackedByteArray, channel: int, sequence: int, stamp_ns: int, payload: PackedByteArray) -> void:
	var offset := out.size()
	out.resize(offset + RECORD_HEADER + MESSAGE_FIELDS)
	out[offset] = 0x05
	out.encode_u64(offset + 1, MESSAGE_FIELDS + payload.size())
	out.encode_u16(offset + RECORD_HEADER, channel)
	out.encode_u32(offset + RECORD_HEADER + 2, sequence)
	out.encode_u64(offset + MESSAGE_LOG_TIME, stamp_ns)
	out.encode_u64(offset + MESSAGE_LOG_TIME + 8, stamp_ns)
	out.append_array(payload)


func open(path: String) -> Error:
	_error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if _error != OK:
		return _error
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		_error = FileAccess.get_open_error()
		return _error
	if not _write_header():
		_file = null
		_error = ERR_FILE_CANT_WRITE
		return _error
	_file.flush()
	_closing = false
	_ready = Semaphore.new()
	var worker := Thread.new()
	_error = worker.start(_write)
	if _error == OK:
		_thread = worker
	else:
		_file = null
	return _error


## Return false when the queue cannot accept the block immediately.
func push(bytes: PackedByteArray) -> bool:
	if not _mutex.try_lock():
		return false
	var accepted := _error == OK and _queued_bytes + bytes.size() <= QUEUE_BYTES
	var wake := accepted and _pending.is_empty()
	if accepted:
		_pending.append(bytes)
		_queued_bytes += bytes.size()
	_mutex.unlock()
	if wake:
		_ready.post()
	return accepted


func error() -> Error:
	_mutex.lock()
	var result := _error
	_mutex.unlock()
	return result


func close(tail := PackedByteArray()) -> void:
	if _thread == null:
		return
	_mutex.lock()
	if _error == OK and not tail.is_empty():
		_pending.append(tail)
	_closing = true
	_mutex.unlock()
	_ready.post()
	_thread.wait_to_finish()
	_thread = null
	_file = null


func _write() -> void:
	while true:
		_ready.wait()
		_mutex.lock()
		var blocks := _pending
		var closing := _closing
		_pending = []
		_queued_bytes = 0
		_mutex.unlock()
		for block: PackedByteArray in blocks:
			if not _write_chunk(block):
				_set_error(ERR_FILE_CANT_WRITE)
				return
			_file.flush()
			var result := _file.get_error()
			if result != OK:
				_set_error(result)
				return
		if closing:
			if not _write_footer():
				_set_error(ERR_FILE_CANT_WRITE)
				return
			_file.flush()
			if _file.get_error() != OK:
				_set_error(_file.get_error())
			return


func _write_header() -> bool:
	_chunk_indexes = PackedByteArray()
	var descriptor := Schema.DESCRIPTOR_HEX.hex_decode()
	_schemas = _schema(EVENT_CHANNEL, "arvision.Event", "jsonschema", EVENT_SCHEMA.to_utf8_buffer())
	_schemas.append_array(_schema(FULL_CHANNEL, "arvision.FullFrame", "protobuf", descriptor))
	_schemas.append_array(_schema(COMPACT_CHANNEL, "arvision.CompactFrame", "protobuf", descriptor))
	_channels = _channel(EVENT_CHANNEL, "/arvision/events", "json")
	_channels.append_array(_channel(FULL_CHANNEL, "/arvision/full", "protobuf"))
	_channels.append_array(_channel(COMPACT_CHANNEL, "/arvision/compact", "protobuf"))
	var header := _record(0x01, _text_field("") + _text_field("ARVision"))
	return _file.store_buffer(MAGIC_HEX.hex_decode() + header + _schemas + _channels)


func _write_chunk(block: PackedByteArray) -> bool:
	var at := 0
	var begin := block.decode_u64(MESSAGE_LOG_TIME)
	var end := begin
	while at < block.size():
		var stamp := block.decode_u64(at + MESSAGE_LOG_TIME)
		begin = mini(begin, stamp)
		end = maxi(end, stamp)
		at += RECORD_HEADER + block.decode_u64(at + 1)
	var start := _file.get_position()
	var zipped := block.compress(FileAccess.COMPRESSION_ZSTD)
	var compressed := not zipped.is_empty() and zipped.size() + 4 < block.size()
	var records := zipped if compressed else block
	var compression := "zstd" if compressed else ""
	var stored_size := records.size()
	var size := RECORD_HEADER + CHUNK_HEADER + compression.length() + stored_size
	var ok := (_file.store_8(0x06) and _file.store_64(size - RECORD_HEADER)
		and _file.store_64(begin) and _file.store_64(end) and _file.store_64(block.size())
		and _file.store_32(0) and _file.store_buffer(_text_field(compression))
		and _file.store_64(stored_size) and _file.store_buffer(records))
	if ok:
		var index := PackedByteArray()
		index.resize(44)
		index.encode_u64(0, begin)
		index.encode_u64(8, end)
		index.encode_u64(16, start)
		index.encode_u64(24, size)
		# Empty message-index map and zero total message-index length.
		index.append_array(_text_field(compression))
		var sizes := index.size()
		index.resize(sizes + 16)
		index.encode_u64(sizes, stored_size)
		index.encode_u64(sizes + 8, block.size())
		_chunk_indexes.append_array(_record(0x08, index))
	return ok


func _write_footer() -> bool:
	if not _file.store_buffer(_record(0x0f, PackedByteArray([0, 0, 0, 0]))):
		return false
	var summary := _file.get_position()
	var channels_at := summary + _schemas.size()
	var indexes_at := channels_at + _channels.size()
	var offsets_at := indexes_at + _chunk_indexes.size()
	var offsets := _summary_offset(0x03, summary, _schemas.size()) + _summary_offset(0x04, channels_at, _channels.size())
	if not _chunk_indexes.is_empty():
		offsets.append_array(_summary_offset(0x08, indexes_at, _chunk_indexes.size()))
	var footer := PackedByteArray()
	footer.resize(20)
	footer.encode_u64(0, summary)
	footer.encode_u64(8, offsets_at)
	return (_file.store_buffer(_schemas) and _file.store_buffer(_channels) and _file.store_buffer(_chunk_indexes)
		and _file.store_buffer(offsets) and _file.store_buffer(_record(0x02, footer))
		and _file.store_buffer(MAGIC_HEX.hex_decode()))


static func _summary_offset(group: int, start: int, size: int) -> PackedByteArray:
	var fields := PackedByteArray()
	fields.resize(17)
	fields[0] = group
	fields.encode_u64(1, start)
	fields.encode_u64(9, size)
	return _record(0x0e, fields)


static func _schema(id: int, name: String, encoding: String, bytes: PackedByteArray) -> PackedByteArray:
	var fields := PackedByteArray([0, 0])
	fields.encode_u16(0, id)
	return _record(0x03, fields + _text_field(name) + _text_field(encoding) + _sized_bytes(bytes))


static func _channel(id: int, topic: String, encoding: String) -> PackedByteArray:
	var fields := PackedByteArray([0, 0, 0, 0])
	fields.encode_u16(0, id)
	fields.encode_u16(2, id)
	return _record(0x04, fields + _text_field(topic) + _text_field(encoding) + PackedByteArray([0, 0, 0, 0]))


static func _text_field(value: String) -> PackedByteArray:
	return _sized_bytes(value.to_utf8_buffer())


static func _sized_bytes(bytes: PackedByteArray) -> PackedByteArray:
	var size := PackedByteArray([0, 0, 0, 0])
	size.encode_u32(0, bytes.size())
	return size + bytes


static func _record(opcode: int, fields: PackedByteArray) -> PackedByteArray:
	var header := PackedByteArray()
	header.resize(RECORD_HEADER)
	header[0] = opcode
	header.encode_u64(1, fields.size())
	return header + fields


func _set_error(result: Error) -> void:
	_mutex.lock()
	_error = result
	_pending.clear()
	_queued_bytes = 0
	_mutex.unlock()
