class_name GameLog
extends RefCounted
## Structured log facade (IS-043, Ö2): one process-wide LogSink registered with `OS.add_logger`.
## - `install(file_path)` (main.gd at startup, idempotent): registers the sink; a non-empty path also writes the records to that
##   file (rotated, size-bounded; see LogSink). `uninstall()` (IssueReporter leaving the tree at exit) flushes and unregisters.
## - `d/i(cat, text)`: a record straight into the sink (no stdout; D only when `set_min_level(LogSink.Level.D)`).
##   `w/e(cat, text)`: `push_warning/push_error("[cat] text")`, so the engine adds the backtrace and stderr sees it; the sink files
##   it under `cat`. Without an installed sink d/i are no-ops (w/e still reach the engine log).
## - `breadcrumbs()`: the ring buffer (last LogSink.RING_SIZE records) for the "Sorun bildir" package.
## Node-free, no project dependency (core/).

static var _sink: LogSink = null
static var _hook: Logger = null


static func install(file_path: String = "") -> LogSink:
	if _sink == null:
		_sink = LogSink.new()
		_hook = _sink.make_hook()
		OS.add_logger(_hook)
	if not file_path.is_empty() and _sink.file_path() != file_path:
		_sink.open_file(file_path)
	return _sink


static func uninstall() -> void:
	if _sink == null:
		return
	_sink.close_file()
	OS.remove_logger(_hook)
	_hook = null
	_sink = null


static func sink() -> LogSink:
	return _sink


static func is_installed() -> bool:
	return _sink != null


static func set_min_level(level: int) -> void:
	if _sink != null:
		_sink.min_level = level


static func d(category: StringName, text: String) -> void:
	if _sink != null:
		_sink.add(LogSink.Level.D, str(category), text)


static func i(category: StringName, text: String) -> void:
	if _sink != null:
		_sink.add(LogSink.Level.I, str(category), text)


static func w(category: StringName, text: String) -> void:
	push_warning("[%s] %s" % [category, text])


static func e(category: StringName, text: String) -> void:
	push_error("[%s] %s" % [category, text])


static func breadcrumbs() -> PackedStringArray:
	return _sink.lines() if _sink != null else PackedStringArray()


static func flush() -> void:
	if _sink != null:
		_sink.flush()
