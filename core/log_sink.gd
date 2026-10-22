class_name LogSink
extends RefCounted
## Structured log sink (IS-043, operasyon-guvenilirlik.md Ö2). Its engine hook (`make_hook()`, an inner Logger subclass; core/ stays
## RefCounted) is registered with `OS.add_logger` by GameLog.install(); it receives every engine message (print -> `log_message`,
## push_error/push_warning/engine and script errors -> `log_error`) and keeps them as
## one-line records `t=+12.345 lvl=W cat=net msg="..."` (levels D/I/W/E, category = `[cat]` tag of the message, else the first
## word before ':' ("main: ..." -> main), else print/engine/script/shader).
## - Ring buffer: the last RING_SIZE records in memory (the "Sorun bildir" package carries them).
## - File (optional, `open_file`): appended; at open and whenever it passes `max_file_bytes` the file is rotated
##   (insiders.log -> insiders.1.log -> insiders.2.log, BACKUPS kept), so the size is bounded. W/E records are flushed at once,
##   the rest by `flush()` (GameLog/IssueReporter call it every few seconds).
## - Same record (level + category + text) again within REPEAT_WINDOW_MS is not written; the count is written as one
##   "repeated" record before the next written one (mimari.md §6: no repeating network log).
## - A script backtrace is appended under the record when the engine provides one (`script_backtraces`; in a release build only
##   for push_error/push_warning and only with `debug/settings/gdscript/always_track_call_stacks`, see the report of IS-043).
## Both callbacks may come from any thread at once: everything is under one Mutex; re-entry on the same thread (an error raised
## while writing) is dropped. Never print/push_* in here (infinite recursion).

enum Level { D, I, W, E }

const LEVEL_TAGS: Array[String] = ["D", "I", "W", "E"]
const RING_SIZE := 200
const MAX_FILE_BYTES := 1048576
const BACKUPS := 2
const REPEAT_WINDOW_MS := 1000
## Longest message text kept per record (a runaway dump must not flood the ring or the file).
const MAX_MESSAGE_LENGTH := 2000
## Longest category: a longer leading word is not taken as a category.
const MAX_CATEGORY_LENGTH := 16
## Indent of backtrace lines under a record.
const BACKTRACE_INDENT := 4
const CAT_PRINT := "print"
const CAT_ENGINE := "engine"
const CAT_SCRIPT := "script"
const CAT_SHADER := "shader"
const CAT_LOG := "log"
## Engine functions whose file/line point into the engine, not the caller (the backtrace has the caller).
const PUSH_FUNCTIONS: Array[String] = ["push_error", "push_warning"]

## Records below this level are dropped (D is off unless set).
var min_level: int = Level.I
## Size at which the file is rotated (tests lower it).
var max_file_bytes: int = MAX_FILE_BYTES

var _mutex := Mutex.new()
var _busy: bool = false
var _ring: PackedStringArray = []
var _start_ms: int = Time.get_ticks_msec()
var _file: FileAccess = null
var _file_path: String = ""
var _file_bytes: int = 0
var _last_key: String = ""
var _last_ms: int = -REPEAT_WINDOW_MS
var _repeats: int = 0
var _last_line_level: int = Level.I


## Opens `path` for appending (rotating an existing file first when `rotate` is true). Returns false if it cannot be opened
## (records still go to the ring).
func open_file(path: String, rotate: bool = true) -> bool:
	_mutex.lock()
	_busy = true
	_close_locked()
	var dir: String = path.get_base_dir()
	if not dir.is_empty() and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	if rotate:
		rotate_files(path, BACKUPS)
	var ok: bool = _open_locked(path)
	_busy = false
	_mutex.unlock()
	return ok


func close_file() -> void:
	_mutex.lock()
	_busy = true
	_close_locked()
	_busy = false
	_mutex.unlock()


func file_path() -> String:
	return _file_path


func flush() -> void:
	_mutex.lock()
	if _file != null:
		_file.flush()
	_mutex.unlock()


## Ring buffer copy, oldest first (each entry one record, backtrace lines included).
func lines() -> PackedStringArray:
	_mutex.lock()
	var out: PackedStringArray = _ring.duplicate()
	_mutex.unlock()
	return out


## Structured entry point (GameLog.d/i): adds a record without going through the engine.
func add(level: int, category: String, message: String) -> void:
	_record(level, category, message, "")


## A Logger forwarding the engine's messages here (register it with OS.add_logger; the hook holds the sink, not the reverse).
func make_hook() -> Logger:
	var hook := EngineHook.new()
	hook.sink = self
	return hook


func log_message(message: String, error: bool) -> void:
	var text: String = message.strip_edges(false, true)
	if text.is_empty():
		return
	_record(Level.E if error else Level.I, CAT_PRINT, text, "")


func log_error(function: String, file: String, line: int, code: String, rationale: String, error_type: int,
		script_backtraces: Array[ScriptBacktrace]) -> void:
	var text: String = code
	if text.is_empty():
		text = rationale
	elif not rationale.is_empty():
		text = "%s (%s)" % [rationale, code]
	if not PUSH_FUNCTIONS.has(function) and not function.is_empty():
		text += " at=%s (%s:%d)" % [function, file, line]
	var trace: String = ""
	for bt: ScriptBacktrace in script_backtraces:
		if bt != null and not bt.is_empty():
			trace += bt.format(BACKTRACE_INDENT, BACKTRACE_INDENT)
	var level: int = Level.W if error_type == Logger.ERROR_TYPE_WARNING else Level.E
	_record(level, category_of(text, error_type), strip_tag(text), trace.strip_edges(false, true))


func _record(level: int, category: String, message: String, trace: String) -> void:
	if level < min_level:
		return
	_mutex.lock()
	if _busy:
		_mutex.unlock()
		return
	_busy = true
	var now: int = Time.get_ticks_msec()
	var cat: String = category if not category.is_empty() else CAT_ENGINE
	var text: String = message.left(MAX_MESSAGE_LENGTH)
	var key: String = "%d|%s|%s" % [level, cat, text]
	if key == _last_key and now - _last_ms < REPEAT_WINDOW_MS:
		_repeats += 1
	else:
		_emit_repeats_locked(now)
		_last_key = key
		_last_ms = now
		_last_line_level = level
		var entry: String = format_line((now - _start_ms) / 1000.0, level, cat, text)
		if not trace.is_empty():
			entry += "\n" + trace
		_push_locked(entry, level >= Level.W)
	_busy = false
	_mutex.unlock()


func _emit_repeats_locked(now: int) -> void:
	if _repeats <= 0:
		return
	var entry: String = format_line((now - _start_ms) / 1000.0, _last_line_level, CAT_LOG,
			"previous record repeated %d more times" % _repeats)
	_repeats = 0
	_push_locked(entry, false)


func _push_locked(entry: String, flush_now: bool) -> void:
	_ring.append(entry)
	if _ring.size() > RING_SIZE:
		_ring = _ring.slice(_ring.size() - RING_SIZE)
	if _file == null:
		return
	var bytes: PackedByteArray = (entry + "\n").to_utf8_buffer()
	if _file_bytes + bytes.size() > max_file_bytes and _file_bytes > 0:
		var path: String = _file_path
		_close_locked()
		rotate_files(path, BACKUPS)
		if not _open_locked(path):
			return
	_file.store_buffer(bytes)
	_file_bytes += bytes.size()
	if flush_now:
		_file.flush()


func _open_locked(path: String) -> bool:
	var mode: FileAccess.ModeFlags = FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE
	_file = FileAccess.open(path, mode)
	if _file == null:
		_file_path = ""
		_file_bytes = 0
		return false
	_file.seek_end()
	_file_path = path
	_file_bytes = _file.get_position()
	return true


func _close_locked() -> void:
	if _file != null:
		_file.flush()
		_file.close()
	_file = null
	_file_bytes = 0


## One record: `t=+12.345 lvl=W cat=net msg="text"` (quotes, backslashes and line breaks in the text escaped).
static func format_line(t_sec: float, level: int, category: String, message: String) -> String:
	var msg: String = message.replace("\\", "\\\\").replace("\"", "\\\"").replace("\r", "").replace("\n", "\\n")
	return "t=+%.3f lvl=%s cat=%s msg=\"%s\"" % [t_sec, LEVEL_TAGS[clampi(level, 0, LEVEL_TAGS.size() - 1)], category, msg]


## Category of an error text: a leading `[cat]` tag, else the leading word before ':' / '.' ("Game.x: ..." -> game), else by
## type (script/shader/engine).
static func category_of(text: String, error_type: int = Logger.ERROR_TYPE_ERROR) -> String:
	var tag_end: int = _tag_end(text)
	if tag_end > 0:
		return text.substr(1, tag_end - 1).to_lower()
	var end: int = 0
	while end < text.length() and end <= MAX_CATEGORY_LENGTH and _is_word(text[end]):
		end += 1
	if end > 0 and end <= MAX_CATEGORY_LENGTH and end < text.length() and (text[end] == ":" or text[end] == "."):
		return text.substr(0, end).to_lower()
	match error_type:
		Logger.ERROR_TYPE_SCRIPT:
			return CAT_SCRIPT
		Logger.ERROR_TYPE_SHADER:
			return CAT_SHADER
	return CAT_ENGINE


## Shifts `path` -> `path`.1 -> ... -> `path`.`backups` (base name: insiders.log -> insiders.1.log); the oldest is dropped.
## A file that cannot be renamed (open in another process on Windows) is left as is (records are then appended).
static func rotate_files(path: String, backups: int) -> void:
	if not FileAccess.file_exists(path) or backups < 1:
		return
	var oldest: String = backup_path(path, backups)
	if FileAccess.file_exists(oldest):
		DirAccess.remove_absolute(oldest)
	for i: int in range(backups - 1, 0, -1):
		var from: String = backup_path(path, i)
		if FileAccess.file_exists(from):
			DirAccess.rename_absolute(from, backup_path(path, i + 1))
	DirAccess.rename_absolute(path, backup_path(path, 1))


## `dir/name.ext` -> `dir/name.<index>.ext`.
static func backup_path(path: String, index: int) -> String:
	var ext: String = path.get_extension()
	var base: String = path.get_basename()
	return "%s.%d.%s" % [base, index, ext] if not ext.is_empty() else "%s.%d" % [base, index]


## Text without a leading `[cat] ` tag (GameLog.w/e); other texts unchanged.
static func strip_tag(text: String) -> String:
	var tag_end: int = _tag_end(text)
	return text.substr(tag_end + 1).strip_edges(true, false) if tag_end > 0 else text


## Index of the `]` closing a leading `[word]` tag; -1 if none.
static func _tag_end(text: String) -> int:
	if not text.begins_with("["):
		return -1
	var close: int = text.find("]")
	if close > 1 and close <= MAX_CATEGORY_LENGTH + 1 and _is_word(text.substr(1, close - 1)):
		return close
	return -1


static func _is_word(s: String) -> bool:
	for c: String in s:
		if not ((c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "_"):
			return false
	return not s.is_empty()


## The engine-facing part: OS.add_logger needs a Logger; it only forwards to the sink.
class EngineHook extends Logger:
	var sink: LogSink = null

	func _log_message(message: String, error: bool) -> void:
		if sink != null:
			sink.log_message(message, error)

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if sink != null:
			sink.log_error(function, file, line, code, rationale, error_type, script_backtraces)
