class_name LogWorker
extends RefCounted

## One low-priority thread for the slow work on logs: packing them and forgetting old ones. It is
## not on the engine's WorkerThreadPool, whose few low-priority threads (one, on six cores) also
## make the worlds and load resources: a big log packing there held a new world back for a minute.

static var _thread: Thread
static var _mutex := Mutex.new()
static var _jobs: Array[Array] = []  # [key, Callable], in the order asked for
static var _keys := {}  # key -> true, while its job is waiting or being done
static var _running := false  # true while the thread will still take another job


## Does `job` in the background, unless one of the same key is still to be finished.
static func add(key: String, job: Callable) -> void:
	_mutex.lock()
	if not _keys.has(key):
		_keys[key] = true
		_jobs.append([key, job])
		if not _running:
			if _thread != null:
				_thread.wait_to_finish()  # it has run out of work and is ending
			_running = true
			_thread = Thread.new()
			_thread.start(_work, Thread.PRIORITY_LOW)
	_mutex.unlock()


## Waits until every job is done. A thread must be waited for before the game ends.
static func wait() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null


static func _work() -> void:
	while true:
		_mutex.lock()
		if _jobs.is_empty():
			_running = false
			_mutex.unlock()
			return
		var next: Array = _jobs.pop_front()
		_mutex.unlock()
		(next[1] as Callable).call()
		_mutex.lock()
		_keys.erase(next[0])
		_mutex.unlock()
