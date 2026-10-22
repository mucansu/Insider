class_name IssueReport
extends RefCounted
## "Sorun bildir" package rules (IS-043, Ö3; test-3 protokolü §A/§H.4): file name, contents, zip writing and file helpers.
## Node-free; Game (S3 addendum `report_issue`) gathers the parts on the main thread (`make_job`) and runs `run_job` on a
## WorkerThreadPool task (PNG encoding + zip writing off the main thread, so F8 does not stall the game).
## Contents: log.txt (GameLog ring buffer), dump.json (Game.report_dump()), screenshot.png (if an image was given), system.json
## (`system_info`: OS, GPU, engine, build, protocol, role, ping + the caller's extras: settings, fog shader...); the "unclean"
## package adds previous/session.json (lock), previous/insiders.log (tail of the rotated log), previous/godot.log (newest older
## engine log).
## Name: `sorun-<YYYYMMDD-HHMMSS>_<build>_<role>[_is-<MMmSSs>].zip` — local date/time, build identity (Game.build_id()), role
## (host | c<slot> for a client in join-slot order | menu without a session), job clock once a job has run. Example:
## `sorun-20261022-153012_0.1.0+a1b2c3d_c1_is-03m12s.zip`. A taken name gets `-2`, `-3`...

const PREFIX := "sorun-"
const EXTENSION := ".zip"
const ROLE_HOST := "host"
const ROLE_MENU := "menu"
const ROLE_CLIENT_PREFIX := "c"
const JOB_PREFIX := "is-"
## Longest build / role part kept in the file name.
const MAX_PART_LENGTH := 40
const MAX_UNIQUE_TRIES := 99
const SOURCE_UNCLEAN := &"unclean"
const ENTRY_LOG := "log.txt"
const ENTRY_DUMP := "dump.json"
const ENTRY_PNG := "screenshot.png"
const ENTRY_SYSTEM := "system.json"
const ENTRY_PREV_LOCK := "previous/session.json"
const ENTRY_PREV_LOG := "previous/insiders.log"
const ENTRY_PREV_GODOT := "previous/godot.log"
const PREVIOUS_LOG_TAIL_BYTES := 524288
const GODOT_LOG_PREFIX := "godot"
const GODOT_LOG_SUFFIX := ".log"
const GODOT_LOG_CURRENT := "godot.log"
const HEIST_KEY := "heist"


## Everything a package needs, gathered on the main thread. `previous` = the unclean session's lock ({} = none; only used by the
## SOURCE_UNCLEAN package, with `log_file` = this build's log path and `log_dir` = the engine log directory).
static func make_job(source: StringName, dump: Dictionary, breadcrumbs: PackedStringArray, image: Image, extra: Dictionary,
		dir: String, fallback_dir: String, previous: Dictionary = {}, log_file: String = "", log_dir: String = "") -> Dictionary:
	var role: String = role_of(dump)
	var entries: Dictionary = {
		ENTRY_LOG: "\n".join(breadcrumbs) + "\n",
		ENTRY_DUMP: dump,
		ENTRY_SYSTEM: system_info(dump, source, role, extra),
	}
	if source == SOURCE_UNCLEAN and not previous.is_empty():
		var lock: Dictionary = previous.duplicate()
		lock.erase("path")
		entries[ENTRY_PREV_LOCK] = lock
		var log_path: String = str(previous.get("log", log_file))
		if not log_path.is_empty():
			var tail: PackedByteArray = tail_bytes(LogSink.backup_path(log_path, 1), PREVIOUS_LOG_TAIL_BYTES)
			if not tail.is_empty():
				entries[ENTRY_PREV_LOG] = tail
		var godot_log: String = newest_file(log_dir, GODOT_LOG_PREFIX, GODOT_LOG_SUFFIX, GODOT_LOG_CURRENT)
		if not godot_log.is_empty():
			entries[ENTRY_PREV_GODOT] = tail_bytes(godot_log, PREVIOUS_LOG_TAIL_BYTES)
	var file_name: String = zip_name(Time.get_datetime_dict_from_system(), str(dump.get("build", "")), role, job_seconds(dump))
	return {
		"source": str(source),
		"entries": entries,
		"image": image,
		"path": unique_path(dir, file_name),
		"fallback": unique_path(fallback_dir, file_name) if not fallback_dir.is_empty() else "",
	}


## Worker thread: encodes the parts (String -> UTF-8, Dictionary/Array -> JSON, Image -> PNG) and writes the zip, falling back to
## the job's "fallback" path. Sets "path" ("" = failed) and "error".
static func run_job(job: Dictionary) -> void:
	var files: Dictionary = {}
	var entries: Dictionary = job["entries"]
	for entry_name: Variant in entries:
		var value: Variant = entries[entry_name]
		match typeof(value):
			TYPE_PACKED_BYTE_ARRAY:
				files[entry_name] = value
			TYPE_STRING:
				files[entry_name] = (value as String).to_utf8_buffer()
			_:
				files[entry_name] = JSON.stringify(value, "  ", true).to_utf8_buffer()
	var image: Image = job.get("image") as Image
	if image != null and not image.is_empty():
		files[ENTRY_PNG] = image.save_png_to_buffer()
	var path: String = str(job["path"])
	var err: Error = write_zip(path, files)
	if err != OK and not str(job.get("fallback", "")).is_empty():
		path = str(job["fallback"])
		err = write_zip(path, files)
	job["path"] = path if err == OK else ""
	job["error"] = err


## host | c<slot> | menu from a dump (peer_id, is_host, players[peer].slot).
static func role_of(dump: Dictionary) -> String:
	var peer_id: int = int(dump.get("peer_id", 0))
	var players: Variant = dump.get("players", {})
	var me: Variant = (players as Dictionary).get(str(peer_id), {}) if typeof(players) == TYPE_DICTIONARY else {}
	var slot: int = int((me as Dictionary).get("slot", 0)) if typeof(me) == TYPE_DICTIONARY else 0
	return role_tag(peer_id != 0, bool(dump.get("is_host", false)), slot)


## Job clock for the file name: the heist section's elapsed time once a job has run; -1 otherwise.
static func job_seconds(dump: Dictionary) -> float:
	var heist: Variant = dump.get(HEIST_KEY)
	if typeof(heist) != TYPE_DICTIONARY:
		return -1.0
	var elapsed: float = float((heist as Dictionary).get("elapsed", 0.0))
	return elapsed if elapsed > 0.0 else -1.0


## system.json: machine and build facts + the caller's `extra` (key -> value, or Callable () -> value).
static func system_info(dump: Dictionary, source: StringName, role: String, extra: Dictionary) -> Dictionary:
	var size: Vector2i = DisplayServer.window_get_size()
	var info: Dictionary = {
		"source": str(source),
		"created": Time.get_datetime_string_from_system(false, true),
		"build": dump.get("build", ""),
		"protocol": dump.get("protocol", 0),
		"role": role,
		"peer_id": dump.get("peer_id", 0),
		"is_host": dump.get("is_host", false),
		"ping_ms": dump.get("ping_ms", {}),
		"os": OS.get_name(),
		"os_version": OS.get_version_alias(),
		"cpu": OS.get_processor_name(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"gpu_driver": Array(OS.get_video_adapter_driver_info()),
		"renderer": RenderingServer.get_current_rendering_method(),
		"engine": str(Engine.get_version_info().get("string", "")),
		"debug_build": OS.is_debug_build(),
		"display": DisplayServer.get_name(),
		"window": [size.x, size.y],
		"locale": TranslationServer.get_locale(),
		"uptime_s": snappedf(Time.get_ticks_msec() / 1000.0, 0.01),
	}
	for key: Variant in extra:
		var value: Variant = extra[key]
		info[str(key)] = (value as Callable).call() if typeof(value) == TYPE_CALLABLE else value
	return info


## `date` = Time.get_datetime_dict_from_system() shape; `job_s` < 0 = no job part.
static func zip_name(date: Dictionary, build: String, role: String, job_s: float) -> String:
	var stamp: String = "%04d%02d%02d-%02d%02d%02d" % [int(date.get("year", 0)), int(date.get("month", 0)), int(date.get("day", 0)),
		int(date.get("hour", 0)), int(date.get("minute", 0)), int(date.get("second", 0))]
	var parts: PackedStringArray = [PREFIX + stamp, _safe(build), _safe(role)]
	if job_s >= 0.0:
		parts.append(JOB_PREFIX + job_clock(job_s))
	return "_".join(parts) + EXTENSION


## 192.4 s -> "03m12s".
static func job_clock(seconds: float) -> String:
	var total: int = maxi(floori(seconds), 0)
	return "%02dm%02ds" % [floori(total / 60.0), total % 60]


## host | c<slot> (client, join slot from the host; slot 0 is the host's) | menu (no session).
static func role_tag(in_session: bool, is_host: bool, slot: int) -> String:
	if not in_session:
		return ROLE_MENU
	if is_host:
		return ROLE_HOST
	return ROLE_CLIENT_PREFIX + str(maxi(slot, 0))


## `dir/name`, or `dir/<base>-2.zip`... if taken.
static func unique_path(dir: String, file_name: String) -> String:
	var path: String = dir.path_join(file_name)
	var n: int = 2
	while FileAccess.file_exists(path) and n <= MAX_UNIQUE_TRIES:
		path = dir.path_join("%s-%d.%s" % [file_name.get_basename(), n, file_name.get_extension()])
		n += 1
	return path


## Writes `entries` (zip entry name -> PackedByteArray) to `path`. Returns OK or the first error.
static func write_zip(path: String, entries: Dictionary) -> Error:
	if entries.is_empty() or path.is_empty():
		return ERR_INVALID_PARAMETER
	var dir: String = path.get_base_dir()
	if not dir.is_empty() and not DirAccess.dir_exists_absolute(dir):
		var made: Error = DirAccess.make_dir_recursive_absolute(dir)
		if made != OK:
			return made
	var zip := ZIPPacker.new()
	var err: Error = zip.open(path)
	if err != OK:
		return err
	for entry_name: Variant in entries:
		var data: PackedByteArray = entries[entry_name]
		err = zip.start_file(str(entry_name))
		if err == OK:
			err = zip.write_file(data)
		zip.close_file()
		if err != OK:
			break
	zip.close()
	return err


## The last `max_bytes` of a file (whole file if smaller); empty if missing.
static func tail_bytes(path: String, max_bytes: int) -> PackedByteArray:
	if path.is_empty() or not FileAccess.file_exists(path):
		return PackedByteArray()
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedByteArray()
	var length: int = file.get_length()
	if length > max_bytes:
		file.seek(length - max_bytes)
	var data: PackedByteArray = file.get_buffer(mini(length, max_bytes))
	file.close()
	return data


## Newest file in `dir` whose name starts with `prefix` and ends with `suffix`, other than `exclude` (by modified time); "" if none.
static func newest_file(dir: String, prefix: String, suffix: String, exclude: String = "") -> String:
	var best: String = ""
	var best_time: int = -1
	if dir.is_empty() or not DirAccess.dir_exists_absolute(dir):
		return best
	for f: String in DirAccess.get_files_at(dir):
		if not f.begins_with(prefix) or not f.ends_with(suffix) or f == exclude:
			continue
		var path: String = dir.path_join(f)
		var t: int = FileAccess.get_modified_time(path)
		if t > best_time:
			best = path
			best_time = t
	return best


## Keeps only [0-9A-Za-z.+-] (file-name safe), bounded; "x" if nothing is left.
static func _safe(part: String) -> String:
	var out: String = ""
	for c: String in part:
		if (c >= "0" and c <= "9") or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or ".+-".contains(c):
			out += c
	out = out.left(MAX_PART_LENGTH)
	return out if not out.is_empty() else "x"
