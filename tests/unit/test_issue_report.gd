extends TestCase
## IS-043: structured log (LogSink/GameLog), "Sorun bildir" package (IssueReport + Game.report_issue + IssueReporter), session
## lock (SessionLock + Game) and their UI (pause menu first row, main menu unclean line).

const Fakes := preload("res://tests/unit/test_ui_fakes.gd")
const TMP := "user://test_is043"
const SETTLE_FRAMES := 3
const WAIT_FRAMES := 240


func _dir(sub: String) -> String:
	var d: String = ProjectSettings.globalize_path(TMP).path_join(sub)
	_wipe(d)
	DirAccess.make_dir_recursive_absolute(d)
	return d


static func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d: String in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(d))
	DirAccess.remove_absolute(dir)


static func _zip_entries(path: String) -> Dictionary:
	var out: Dictionary = {}
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return out
	for f: String in zip.get_files():
		out[f] = zip.read_file(f)
	zip.close()
	return out


func _settle(frames: int = SETTLE_FRAMES) -> void:
	for i: int in frames:
		await tree().process_frame


# --- LogSink / GameLog (AC4) ---

func test_sink_keeps_warning_error_print_with_level_and_category() -> void:
	allow_errors()
	var path: String = _dir("sink").path_join("insiders.log")
	var sink := LogSink.new()
	is_true(sink.open_file(path), "dosya açılır")
	var hook: Logger = sink.make_hook()
	OS.add_logger(hook)
	push_warning("[net] peer 2 left")
	push_error("main: level missing")
	print("plain line")
	OS.remove_logger(hook)
	sink.close_file()
	var ring: String = "\n".join(sink.lines())
	has(ring, "lvl=W cat=net msg=\"peer 2 left\"", "uyarı: seviye + etiket kategorisi, etiket metinden düşer")
	has(ring, "lvl=E cat=main msg=\"main: level missing\"", "hata: baştaki sözcük kategori")
	has(ring, "lvl=I cat=print msg=\"plain line\"", "print satırı")
	has(ring, "GDScript backtrace", "iz varsa kaydın altına yazılır (debug/editör)")
	var text: String = FileAccess.get_file_as_string(path)
	has(text, "cat=net msg=\"peer 2 left\"", "dosyada da var")
	has(text, "cat=main msg=\"main: level missing\"")


func test_sink_ring_is_bounded_and_repeats_collapse() -> void:
	var sink := LogSink.new()
	for i: int in LogSink.RING_SIZE + 25:
		sink.add(LogSink.Level.I, "ai", "tick %d" % i)
	eq(sink.lines().size(), LogSink.RING_SIZE, "halka tampon sınırlı")
	has(sink.lines()[LogSink.RING_SIZE - 1], "tick %d" % (LogSink.RING_SIZE + 24), "en yenisi sonda")
	var rep := LogSink.new()
	for i: int in 5:
		rep.add(LogSink.Level.W, "net", "ping spike")
	rep.add(LogSink.Level.I, "net", "other")
	var lines: PackedStringArray = rep.lines()
	eq(lines.size(), 3, "aynı kayıt 1 sn içinde tekrar yazılmaz: %s" % [lines])
	has(lines[1], "repeated 4 more times")
	rep.add(LogSink.Level.D, "net", "debug off")
	eq(rep.lines().size(), 3, "D seviyesi varsayılan kapalı")


func test_sink_file_rotates_at_size_limit() -> void:
	var dir: String = _dir("rotate")
	var path: String = dir.path_join("insiders.log")
	var sink := LogSink.new()
	sink.max_file_bytes = 400
	sink.open_file(path)
	for i: int in 60:
		sink.add(LogSink.Level.I, "session", "line %03d %s" % [i, "x".repeat(20)])
	sink.close_file()
	is_true(FileAccess.file_exists(LogSink.backup_path(path, 1)), "insiders.1.log oluştu")
	is_true(FileAccess.file_exists(LogSink.backup_path(path, 2)), "insiders.2.log oluştu")
	is_false(FileAccess.file_exists(LogSink.backup_path(path, 3)), "en fazla BACKUPS yedek")
	var size: int = FileAccess.open(path, FileAccess.READ).get_length()
	is_true(size <= 400, "dosya sınırın altında: %d" % size)
	has(FileAccess.get_file_as_string(path), "line 059", "son satır güncel dosyada")
	# A new session rotates the previous file away.
	var again := LogSink.new()
	again.open_file(path)
	again.close_file()
	is_false(FileAccess.get_file_as_string(path).contains("line 059"), "açılışta önceki oturum .1'e döner")
	has(FileAccess.get_file_as_string(LogSink.backup_path(path, 1)), "line 059")


func test_format_and_category_rules() -> void:
	eq(LogSink.format_line(12.3456, LogSink.Level.W, "net", "a \"b\"\nc"), "t=+12.346 lvl=W cat=net msg=\"a \\\"b\\\"\\nc\"")
	eq(LogSink.category_of("[save] x"), "save")
	eq(LogSink.category_of("Game.register_dump_provider: x"), "game")
	eq(LogSink.category_of("plain text without tag"), LogSink.CAT_ENGINE)
	eq(LogSink.category_of("Invalid access", Logger.ERROR_TYPE_SCRIPT), LogSink.CAT_SCRIPT)
	eq(LogSink.strip_tag("[net] x"), "x")
	eq(LogSink.strip_tag("main: x"), "main: x")
	eq(LogSink.backup_path("C:/a/insiders.log", 2), "C:/a/insiders.2.log")


func test_game_log_facade() -> void:
	var installed_before: bool = GameLog.is_installed()
	var path: String = _dir("facade").path_join("insiders.log")
	GameLog.install(path)
	GameLog.i(&"session", "hello")
	GameLog.d(&"session", "hidden")
	GameLog.flush()
	var crumbs: String = "\n".join(GameLog.breadcrumbs())
	has(crumbs, "lvl=I cat=session msg=\"hello\"")
	is_false(crumbs.contains("hidden"), "D kapalı")
	has(FileAccess.get_file_as_string(path), "msg=\"hello\"")
	if not installed_before:
		GameLog.uninstall()
		is_false(GameLog.is_installed())
		eq(GameLog.breadcrumbs().size(), 0)


# --- IssueReport (package rules) ---

func test_zip_name_role_and_job_clock() -> void:
	var date: Dictionary = {"year": 2026, "month": 10, "day": 2, "hour": 9, "minute": 5, "second": 7}
	eq(IssueReport.zip_name(date, "0.1.0+a1b2c3d", "c1", 192.4), "sorun-20261002-090507_0.1.0+a1b2c3d_c1_is-03m12s.zip")
	eq(IssueReport.zip_name(date, "0.1.0+dev", "menu", -1.0), "sorun-20261002-090507_0.1.0+dev_menu.zip")
	eq(IssueReport.zip_name(date, "a/b\\c:d", "host", -1.0), "sorun-20261002-090507_abcd_host.zip", "dosya adı güvenli")
	eq(IssueReport.role_tag(false, false, 0), "menu")
	eq(IssueReport.role_tag(true, true, 0), "host")
	eq(IssueReport.role_tag(true, false, 2), "c2")
	eq(IssueReport.role_of({"peer_id": 5, "is_host": false, "players": {"5": {"name": "x", "slot": 1}}}), "c1")
	eq(IssueReport.job_seconds({"heist": {"elapsed": 0.0}}), -1.0, "iş başlamadıysa saat yok")
	eq(IssueReport.job_seconds({"heist": {"elapsed": 61.0}}), 61.0)
	var dir: String = _dir("unique")
	var first: String = IssueReport.unique_path(dir, "sorun-x.zip")
	FileAccess.open(first, FileAccess.WRITE).close()
	eq(IssueReport.unique_path(dir, "sorun-x.zip").get_file(), "sorun-x-2.zip", "aynı ad -2 alır")


func test_job_writes_all_parts() -> void:
	var dir: String = _dir("job")
	var image := Image.create(8, 6, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.2, 0.4, 0.6))
	var dump: Dictionary = {"peer_id": 1, "is_host": true, "build": "0.1.0+test", "protocol": 11, "players": {},
		"events": [{"kind": "level_started"}], "heist": {"elapsed": 30.0, "history": [{"run": 1}]}}
	var job: Dictionary = IssueReport.make_job(&"key", dump, PackedStringArray(["t=+1.000 lvl=I cat=net msg=\"x\""]), image,
		{"fog_shader": func() -> String: return "lite", "settings": {"access/font_scale": 1.25}}, dir, "")
	IssueReport.run_job(job)
	var path: String = str(job["path"])
	is_true(path.get_file().begins_with("sorun-") and path.get_file().contains("_host_is-00m30s"), path)
	var entries: Dictionary = _zip_entries(path)
	for name: String in [IssueReport.ENTRY_LOG, IssueReport.ENTRY_DUMP, IssueReport.ENTRY_SYSTEM, IssueReport.ENTRY_PNG]:
		is_true(entries.has(name), "zip'te %s var: %s" % [name, entries.keys()])
	has((entries[IssueReport.ENTRY_LOG] as PackedByteArray).get_string_from_utf8(), "cat=net")
	var dumped: Dictionary = JSON.parse_string((entries[IssueReport.ENTRY_DUMP] as PackedByteArray).get_string_from_utf8())
	eq((dumped["heist"] as Dictionary)["history"], [{"run": 1.0}], "döküm heist.history taşır")
	var system: Dictionary = JSON.parse_string((entries[IssueReport.ENTRY_SYSTEM] as PackedByteArray).get_string_from_utf8())
	for key: String in ["os", "gpu", "build", "protocol", "fog_shader", "settings", "engine", "role"]:
		is_true(system.has(key), "system.json %s" % key)
	eq(system["fog_shader"], "lite")
	eq(system["protocol"], 11.0)
	var png := Image.new()
	eq(png.load_png_from_buffer(entries[IssueReport.ENTRY_PNG]), OK, "PNG okunur")
	eq(png.get_size(), Vector2i(8, 6))


func test_job_without_image_and_fallback() -> void:
	allow_errors()
	var dir: String = _dir("fallback")
	var job: Dictionary = IssueReport.make_job(&"key", {"build": "b"}, PackedStringArray(), null, {}, "Z:/no/such/drive/x",
		dir)
	IssueReport.run_job(job)
	eq(str(job["path"]).get_base_dir(), dir, "yazılamayan dizinde yedek dizin")
	is_false(_zip_entries(str(job["path"])).has(IssueReport.ENTRY_PNG), "görüntü yoksa PNG yok (headless)")


func test_unclean_job_carries_previous_logs() -> void:
	var dir: String = _dir("unclean")
	var log_file: String = dir.path_join("insiders.log")
	var previous := FileAccess.open(LogSink.backup_path(log_file, 1), FileAccess.WRITE)
	previous.store_string("t=+9.000 lvl=E cat=script msg=\"boom\"\n")
	previous.close()
	var godot_old := FileAccess.open(dir.path_join("godot2026-10-22T10.00.00.log"), FileAccess.WRITE)
	godot_old.store_string("CrashHandlerException\n")
	godot_old.close()
	var lock: Dictionary = {"pid": 4242.0, "build": "0.1.0+old", "started_at": 1.0, "beat": 2.0, "log": log_file, "path": "x"}
	var job: Dictionary = IssueReport.make_job(IssueReport.SOURCE_UNCLEAN, {}, PackedStringArray(), null, {}, dir, "", lock,
		log_file, dir)
	IssueReport.run_job(job)
	var entries: Dictionary = _zip_entries(str(job["path"]))
	has((entries[IssueReport.ENTRY_PREV_LOG] as PackedByteArray).get_string_from_utf8(), "boom")
	has((entries[IssueReport.ENTRY_PREV_GODOT] as PackedByteArray).get_string_from_utf8(), "CrashHandlerException")
	var saved: Dictionary = JSON.parse_string((entries[IssueReport.ENTRY_PREV_LOCK] as PackedByteArray).get_string_from_utf8())
	eq(saved["build"], "0.1.0+old")
	is_false(saved.has("path"))


# --- SessionLock (AC3) ---

func test_session_lock_stale_fresh_and_recheck() -> void:
	var dir: String = _dir("locks")
	is_true(SessionLock.write(dir, 100, {"build": "b1", "started_at": 10.0}, 20.0))
	SessionLock.write(dir, 200, {"build": "b2"}, 95.0)
	SessionLock.write(dir, 300, {"build": "own"}, 99.0)
	var bad := FileAccess.open(dir.path_join(SessionLock.file_name(400)), FileAccess.WRITE)
	bad.store_string("{broken")
	bad.close()
	var found: Dictionary = SessionLock.scan(dir, 300, 100.0)
	var stale: Array[Dictionary] = found["stale"]
	var fresh: Array[Dictionary] = found["fresh"]
	eq(stale.size(), 2, "eski nabız + bozuk dosya bayat")
	eq(fresh.size(), 1, "taze kilit (ikinci pencere olabilir)")
	eq(fresh[0]["build"], "b2")
	eq(SessionLock.latest(stale).get("build"), "b1")
	# The fresh one's owner keeps beating -> not flagged; a lock that stopped beating -> flagged.
	var alive: Array[Dictionary] = SessionLock.recheck(fresh)
	eq(alive.size(), 1, "nabız değişmediyse bayat sayılır")
	SessionLock.write(dir, 200, {"build": "b2"}, 120.0)
	eq(SessionLock.recheck(fresh).size(), 0, "nabız ilerlediyse yaşıyor")
	SessionLock.remove(SessionLock.path_for(dir, 200))
	eq(SessionLock.recheck(fresh).size(), 0, "dosya silindiyse temiz çıktı")


func test_game_lock_flags_unclean_and_clears_on_stop() -> void:
	var dir: String = _dir("game_lock")
	SessionLock.write(dir, 99999, {"build": "0.1.0+crash", "started_at": 1.0, "log": "user://logs/insiders.log"}, 1.0)
	var old_dir: String = Game.report_lock_dir
	Game.report_lock_dir = dir
	var changes: Array[int] = [0]
	var on_change := func() -> void: changes[0] += 1
	Game.unclean_exit_changed.connect(on_change)
	Game.start_session_lock()
	eq(Game.unclean_exit().get("build"), "0.1.0+crash", "bayat kilit = temiz kapanmadı")
	eq(changes[0], 1)
	is_false(FileAccess.file_exists(SessionLock.path_for(dir, 99999)), "bayat kilit silinir (bir kez bildirilir)")
	is_true(FileAccess.file_exists(SessionLock.path_for(dir, OS.get_process_id())), "kendi kilidi yazıldı")
	Game.stop_session_lock()
	is_false(FileAccess.file_exists(SessionLock.path_for(dir, OS.get_process_id())), "temiz kapanışta kilit silinir")
	Game.clear_unclean_exit()
	eq(Game.unclean_exit(), {})
	eq(changes[0], 2)
	# A clean previous exit leaves no lock -> no flag.
	Game.start_session_lock()
	eq(Game.unclean_exit(), {}, "temiz kapanıştan sonra bayrak yok")
	eq(changes[0], 2)
	Game.stop_session_lock()
	Game.unclean_exit_changed.disconnect(on_change)
	Game.report_lock_dir = old_dir


# --- Game.report_issue + IssueReporter (AC1) ---

func test_report_dump_is_a_checkpoint() -> void:
	var dump: Dictionary = Game.report_dump()
	is_true(dump.has("heist"), "sağlayıcı kayıtlı değilken de iş bölümü")
	is_true((dump["heist"] as Dictionary).has("history"), "heist.history")
	is_true(dump.has("events") and dump.has("build") and dump.has("protocol"))
	eq(dump["log_reason"], "report")


func test_game_report_issue_threaded_and_signal() -> void:
	var dir: String = _dir("game_report")
	var old_dir: String = Game.report_dir
	Game.report_dir = dir
	var got: Array[String] = []
	var on_reported := func(p: String) -> void: got.append(p)
	Game.issue_reported.connect(on_reported)
	is_true(Game.report_issue(&"key", null, {"settings": {"k": 1}}), "başlar")
	is_true(Game.is_reporting())
	is_false(Game.report_issue(&"key"), "biri yazılırken ikincisi alınmaz")
	for i: int in WAIT_FRAMES:
		if not got.is_empty():
			break
		await tree().process_frame
	eq(got.size(), 1, "issue_reported geldi")
	if got.size() == 1:
		is_true(got[0].get_file().begins_with("sorun-") and got[0].get_file().contains("_menu"), got[0])
		var entries: Dictionary = _zip_entries(got[0])
		is_true(entries.has(IssueReport.ENTRY_DUMP) and entries.has(IssueReport.ENTRY_SYSTEM) and entries.has(IssueReport.ENTRY_LOG))
	is_false(Game.is_reporting())
	Game.issue_reported.disconnect(on_reported)
	Game.report_dir = old_dir


func test_reporter_f8_saves_without_pausing_or_stealing_focus() -> void:
	var dir: String = _dir("reporter")
	var old_dir: String = Game.report_dir
	Game.report_dir = dir
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	autofree(vp)
	tree().root.add_child(vp)
	var button := Button.new()
	vp.add_child(button)
	button.grab_focus()
	var reporter := IssueReporter.new()
	reporter.capture_enabled = false
	reporter.system_extra = {"fog_shader": func() -> String: return "full"}
	vp.add_child(reporter)
	await _settle()
	eq(IssueReporter.active(), reporter)
	var got: Array[String] = []
	var on_reported := func(p: String) -> void: got.append(p)
	Game.issue_reported.connect(on_reported)
	var press := InputEventAction.new()
	press.action = IssueReporter.ACTION
	press.pressed = true
	vp.push_input(press)
	for i: int in WAIT_FRAMES:
		if not got.is_empty():
			break
		await tree().process_frame
	eq(got.size(), 1, "F8 paket üretti")
	is_false(tree().paused, "oyun durmaz")
	eq(vp.gui_get_focus_owner(), button, "odak çalınmaz")
	if got.size() == 1:
		eq(reporter.notice_text(), tr(&"HUD_REPORT_SAVED") % got[0].get_file(), "kısa satır dosya adını verir")
		var system: Dictionary = JSON.parse_string((_zip_entries(got[0])[IssueReport.ENTRY_SYSTEM] as PackedByteArray)
			.get_string_from_utf8())
		eq(system["fog_shader"], "full")
		is_true(system.has("settings"), "ayarlar")
		eq(system["source"], "key")
	reporter.advance(IssueReporter.NOTICE_SEC + 0.1)
	eq(reporter.notice_text(), "", "2 sn sonra kaybolur")
	Game.issue_reported.disconnect(on_reported)
	Game.report_dir = old_dir


func test_reporter_uses_held_frame_and_failure_notice() -> void:
	var pair: Array = Fakes.make_pair(self)
	var game: Fakes.FakeGame = pair[1]
	var reporter := IssueReporter.new()
	reporter.game = game
	reporter.capture_enabled = false
	autofree(reporter)
	tree().root.add_child(reporter)
	await _settle()
	is_false(reporter.has_held_frame())
	reporter.hold_frame()
	is_false(reporter.has_held_frame(), "headless: tutulacak kare yok")
	reporter.report(IssueReporter.SOURCE_PAUSE)
	eq(game.journal.entries.back(), ["report_issue", IssueReporter.SOURCE_PAUSE, false, true], "Game'e kaynak + ayarlarla gider")
	game.issue_reported.emit("")
	eq(reporter.notice_text(), tr(&"HUD_REPORT_FAILED"), "başarısızlık da kısa satır")


# --- UI (AC2, AC3) ---

func test_pause_menu_first_row_is_report() -> void:
	var pair: Array = Fakes.make_pair(self)
	var hud: Hud = (load("res://ui/hud.tscn") as PackedScene).instantiate() as Hud
	hud.net = pair[0]
	hud.game = pair[1]
	hud.menu_override = func(_key: StringName) -> void: pass
	hud.warning_override = func(_k: String) -> void: pass
	var fake := FakeReporter.new()
	hud.reporter = fake
	autofree(hud)
	tree().root.add_child(hud)
	await _settle()
	var pause: PauseMenu = hud.get_node("%PauseMenu") as PauseMenu
	var box: Node = pause.get_node("Center/Card/Box")
	var first: Button = null
	for child: Node in box.get_children():
		if child is Button:
			first = child as Button
			break
	is_true(first != null and first.name == "ReportButton", "ilk düğme Sorun bildir")
	eq(first.text, "PAUSE_REPORT")
	hud.toggle_pause()
	eq(fake.calls, ["hold_frame"], "kare menü açılmadan tutulur")
	is_true((pause.get_node("%ResumeButton") as Control).has_focus(), "açılışta odak yine Devam'da")
	first.pressed.emit()
	eq(fake.calls, ["hold_frame", "report:pause"], "düğme raporu başlatır")
	is_true(pause.is_open(), "menü açık kalır")
	hud.toggle_pause()
	eq(fake.calls.back(), "release_frame", "kapanınca kare bırakılır")


func test_main_menu_unclean_line() -> void:
	var pair: Array = Fakes.make_pair(self)
	var game: Fakes.FakeGame = pair[1]
	var menu: MainMenu = (load("res://ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	menu.net = pair[0]
	menu.game = game
	autofree(menu)
	tree().root.add_child(menu)
	await _settle()
	eq(menu.unclean_line(), "", "temiz kapanışta satır yok")
	game.unclean = {"pid": 1.0, "build": "0.1.0+x"}
	game.unclean_exit_changed.emit()
	eq(menu.unclean_line(), tr(&"MENU_UNCLEAN_EXIT"), "temiz kapanmadı satırı")
	var pack: Button = menu.get_node("%PackLogButton") as Button
	is_true(pack.is_visible_in_tree(), "Logu paketle görünür")
	pack.pressed.emit()
	eq(game.journal.entries.back(), ["report_issue", &"unclean", false, false], "paket Game'e 'unclean' kaynağıyla")
	is_true(pack.disabled, "yazılırken tekrar basılmaz")
	game.unclean = {}
	game.issue_reported.emit("C:/x/sorun-1_menu.zip")
	game.unclean_exit_changed.emit()
	eq(menu.unclean_line(), tr(&"HUD_REPORT_SAVED") % "sorun-1_menu.zip", "satır dosya adını söyler")
	is_false(pack.visible, "paketlendikten sonra düğme gizli")


## Fable: the exe directory is not writable -> the zip falls back to user://reports and the notice says so with the full path, 4 s.
func test_fallback_report_says_elsewhere() -> void:
	allow_errors()  # the unwritable directory raises an engine error
	var fallback: String = _dir("fallback_notice")
	var old_dir: String = Game.report_dir
	var old_fallback: String = Game.report_fallback_dir
	Game.report_dir = "Z:/no/such/drive/exe_dir"
	Game.report_fallback_dir = fallback
	var reporter := IssueReporter.new()
	reporter.capture_enabled = false
	autofree(reporter)
	tree().root.add_child(reporter)
	await _settle()
	var path: String = Game.report_issue_now(&"key")
	eq(path.get_base_dir(), fallback, "yedek dizine yazıldı")
	is_true(Game.is_fallback_report(path), "yedek olduğu bilinir")
	is_false(Game.is_fallback_report(_dir("other").path_join("x.zip")))
	eq(reporter.notice_text(), tr(&"HUD_REPORT_SAVED_ELSEWHERE") % ProjectSettings.globalize_path(path), "tam yol söylenir")
	reporter.advance(IssueReporter.NOTICE_SEC + 0.5)
	is_true(not reporter.notice_text().is_empty(), "2 sn'den uzun kalır")
	reporter.advance(IssueReporter.NOTICE_ELSEWHERE_SEC - IssueReporter.NOTICE_SEC)
	eq(reporter.notice_text(), "", "4 sn sonra kaybolur")
	Game.report_dir = old_dir
	Game.report_fallback_dir = old_fallback


## Fable pool d: the unclean line hides while an error takes the header's place and comes back once the error is gone.
func test_unclean_line_returns_after_error() -> void:
	var pair: Array = Fakes.make_pair(self)
	var net: Fakes.FakeNet = pair[0]
	var game: Fakes.FakeGame = pair[1]
	game.unclean = {"pid": 1.0, "build": "0.1.0+x"}
	var menu: MainMenu = (load("res://ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	menu.net = net
	menu.game = game
	autofree(menu)
	tree().root.add_child(menu)
	await _settle()
	var row: Control = menu.get_node("%UncleanRow") as Control
	is_true(row.is_visible_in_tree(), "açılışta satır görünür")
	(menu.get_node("%NameEdit") as LineEdit).text = "Mustafa"
	net.host_result = ERR_CANT_CREATE
	(menu.get_node("%HostButton") as Button).pressed.emit()
	await _settle()
	is_true((menu.get_node("%ErrorPanel") as Control).visible, "hata görünür")
	is_false(row.is_visible_in_tree(), "hata başlığın yerindeyken satır gizli")
	net.host_result = OK
	(menu.get_node("%HostButton") as Button).pressed.emit()
	await _settle()
	(menu.get_node("%CancelButton") as Button).pressed.emit()
	await _settle()
	is_false((menu.get_node("%ErrorPanel") as Control).visible, "hata kapandı")
	is_true(row.is_visible_in_tree(), "hata kapanınca satır geri gelir")
	is_true((menu.get_node("%PackLogButton") as Control).is_visible_in_tree(), "Logu paketle de geri gelir")


class FakeReporter extends RefCounted:
	var calls: Array = []

	func hold_frame() -> void:
		calls.append("hold_frame")

	func release_frame() -> void:
		calls.append("release_frame")

	func report(source: StringName) -> void:
		calls.append("report:%s" % source)

