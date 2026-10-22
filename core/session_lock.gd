class_name SessionLock
extends RefCounted
## "Did not close cleanly" flag (IS-043, Ö3). Each running game process keeps `<dir>/session-<pid>.lock` = JSON
## {"pid", "build", "started_at" (unix s), "beat" (unix s), "log" (log file path)}; it rewrites "beat" every HEARTBEAT_SEC and
## deletes the file on a clean exit. At startup a lock of another process whose beat is older than STALE_SEC belongs to a session
## that died without cleaning up (crash, killed process) -> flag. A fresh lock may be a second window running on the same machine
## (Godot cannot tell whether a non-child pid is alive), so it is only flagged if its beat has not moved STALE_SEC later
## (`recheck`). Automation runs keep no lock (caller decides). Node-free; the caller passes the directory and the clock.

const PREFIX := "session-"
const SUFFIX := ".lock"
const HEARTBEAT_SEC := 5.0
## A lock whose beat is older than this is stale (3 missed beats).
const STALE_SEC := 15.0


static func file_name(pid: int) -> String:
	return "%s%d%s" % [PREFIX, pid, SUFFIX]


static func path_for(dir: String, pid: int) -> String:
	return dir.path_join(file_name(pid))


## Writes (or refreshes) this process's lock: `info` + "pid" + "beat" = `now`. Returns false if the file cannot be written.
static func write(dir: String, pid: int, info: Dictionary, now: float) -> bool:
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var data: Dictionary = info.duplicate()
	data["pid"] = pid
	data["beat"] = now
	if not data.has("started_at"):
		data["started_at"] = now
	var file: FileAccess = FileAccess.open(path_for(dir, pid), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	return true


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()  # instance parse: a torn file (crash during the write) is not an engine error
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return json.data if typeof(json.data) == TYPE_DICTIONARY else {}


static func remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## Other processes' locks in `dir`, split by age: {"stale": [lock + "path"], "fresh": [lock + "path"]}. A lock that cannot be
## parsed counts as stale (a crash during the write). The own pid's lock is skipped.
static func scan(dir: String, own_pid: int, now: float, stale_sec: float = STALE_SEC) -> Dictionary:
	var stale: Array[Dictionary] = []
	var fresh: Array[Dictionary] = []
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			if not (f.begins_with(PREFIX) and f.ends_with(SUFFIX)) or f == file_name(own_pid):
				continue
			var path: String = dir.path_join(f)
			var lock: Dictionary = read(path)
			lock["path"] = path
			if is_stale(lock, now, stale_sec):
				stale.append(lock)
			else:
				fresh.append(lock)
	return {"stale": stale, "fresh": fresh}


static func is_stale(lock: Dictionary, now: float, stale_sec: float = STALE_SEC) -> bool:
	var beat: Variant = lock.get("beat")
	if typeof(beat) != TYPE_FLOAT and typeof(beat) != TYPE_INT:
		return true
	return now - float(beat) > stale_sec


## Re-reads the fresh locks seen earlier: one whose beat did not move (or whose file is still there with the same beat) is now
## stale; a removed file (that process exited cleanly) or a moved beat (alive) is dropped. Returns the stale ones.
static func recheck(fresh: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for old: Dictionary in fresh:
		var path: String = str(old.get("path", ""))
		if path.is_empty() or not FileAccess.file_exists(path):
			continue
		var now_lock: Dictionary = read(path)
		if now_lock.get("beat") == old.get("beat"):
			now_lock["path"] = path
			out.append(now_lock)
	return out


## The most recently started of `locks` ({} if none).
static func latest(locks: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = {}
	for lock: Dictionary in locks:
		if best.is_empty() or float(lock.get("started_at", 0.0)) > float(best.get("started_at", 0.0)):
			best = lock
	return best
