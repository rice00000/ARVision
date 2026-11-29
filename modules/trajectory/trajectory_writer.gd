extends RefCounted
## Writes complete record blocks in order on a worker. Open, push and close on the owner thread.

const MAGIC := "ARVTRJ01"
const QUEUE_BYTES := 4 * 1024 * 1024

var _file: FileAccess
var _thread: Thread
var _mutex := Mutex.new()
var _ready := Semaphore.new()
var _pending: Array[PackedByteArray] = []
var _queued_bytes := 0
var _closing := false
var _error := OK


func open(path: String) -> Error:
	_error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if _error != OK:
		return _error
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		_error = FileAccess.get_open_error()
		return _error
	if not _file.store_buffer(MAGIC.to_ascii_buffer()):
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
			if not _file.store_32(block.size()) or not _file.store_buffer(block):
				_set_error(ERR_FILE_CANT_WRITE)
				return
			_file.flush()
			var result := _file.get_error()
			if result != OK:
				_set_error(result)
				return
		if closing:
			return


func _set_error(result: Error) -> void:
	_mutex.lock()
	_error = result
	_pending.clear()
	_queued_bytes = 0
	_mutex.unlock()
