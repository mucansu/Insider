extends TestCase
## US-031a (lobby v0 = prep polish, KR-048): AC1 the prep line "at the van n/m" (escape zone members / session players, local count,
## no RPC), the host's start line "everyone here? n/m · [E] START" / "[E] START" and the one-time "crew complete" toast; AC2 the pause
## menu's Controls sub-panel (6 rows, keyboard | gamepad from the input map, gamepad/Esc navigation); AC3 texts in both languages.
## Layout: test_ui_layout.gd test_pause_controls_fits. Multi-process: tests/net/heist_prep_van_count.json (dump heist.prep_at_van).

const Fakes := preload("res://tests/unit/test_ui_fakes.gd")
const HUD_SCENE := preload("res://ui/hud.tscn")
const DT := 1.0 / 60.0
const NEW_KEYS: Array[String] = ["HUD_PREP_VAN_COUNT", "HUD_PREP_START_ASK", "HUD_PREP_START_READY", "HUD_PREP_CREW_READY",
	"PAUSE_CONTROLS", "CONTROLS_KEYBOARD", "CONTROLS_GAMEPAD", "CONTROLS_MOVE", "CONTROLS_LOOK", "CONTROLS_SNEAK",
	"CONTROLS_SPRINT", "CONTROLS_INTERACT", "CONTROLS_SECONDARY", "CONTROLS_MOUSE", "CONTROLS_PAD_LSTICK", "CONTROLS_PAD_RSTICK",
	"CONTROLS_BACK"]

var net: Fakes.FakeNet
var game: Fakes.FakeGame
var viewport: SubViewport
var hud: Hud


func _open(host: bool, crew: int) -> void:
	var pair: Array = Fakes.make_pair(self)
	net = pair[0]
	game = pair[1]
	net.hosting = host
	var roster: Dictionary = {}
	for i: int in crew:
		roster[i + 1] = {"name": "p%d" % i, "slot": i}
	game.roster = roster
	game.prep_s = 2.0
	viewport = autofree(SubViewport.new()) as SubViewport
	viewport.size = Vector2i(1280, 720)
	tree().root.add_child(viewport)
	hud = HUD_SCENE.instantiate() as Hud
	hud.net = net
	hud.game = game
	hud.menu_override = func(_key: StringName) -> void: pass
	hud.warning_override = func(_missing_key: String) -> void: pass
	viewport.add_child(hud)
	await tree().process_frame


func _toasts() -> Array[String]:
	var out: Array[String] = []
	for panel: Node in hud.get_node("%Toasts").get_children():
		if not panel.is_queued_for_deletion():
			out.append((panel.get_child(0) as Label).text)
	return out


func _at_van(n: int) -> void:
	game.escape = {"in_zone": n, "free": game.roster.size()}
	hud.advance(DT)


# --- AC1: n/m ---

func test_all_here_rule() -> void:
	is_false(Hud.crew_all_here(Vector2i(0, 0)), "boş oturum tamam değil")
	is_false(Hud.crew_all_here(Vector2i(1, 2)))
	is_true(Hud.crew_all_here(Vector2i(2, 2)))
	is_true(Hud.crew_all_here(Vector2i(1, 1)), "tek kişi minibüste: 1/1")


func test_count_is_local_and_clamped() -> void:
	await _open(false, 3)
	_at_van(0)
	eq(hud.prep_crew_count(), Vector2i(0, 3))
	_at_van(2)
	eq(hud.prep_crew_count(), Vector2i(2, 3), "kaçış bölgesi üyeliği / oturumdakiler")
	_at_van(5)
	eq(hud.prep_crew_count(), Vector2i(3, 3), "n en çok m (bir kare fark)")
	is_true(hud.prep_label().text.begins_with(tr(&"HUD_PREP_VAN_COUNT").get_slice("%", 0)), "satır 'Minibüste' ile başlar")
	is_true(hud.prep_label().text.contains("3/3"), hud.prep_label().text)
	eq(net.journal.entries, [], "sayım ağa bir şey göndermez")
	eq(game.journal.entries, [], "Game'de durum değiştiren çağrı yok")


func test_client_line_follows_van() -> void:
	await _open(false, 3)
	_at_van(0)
	eq(hud.prep_label().text, tr(&"HUD_PREP_VAN_COUNT") % [0, 3, tr(&"HUD_PREP_CLIENT")])
	_at_van(1)
	eq(hud.prep_label().text, tr(&"HUD_PREP_VAN_COUNT") % [1, 3, tr(&"HUD_PREP_AT_ESCAPE")])
	_at_van(3)
	eq(hud.prep_label().text, tr(&"HUD_PREP_VAN_COUNT") % [3, 3, tr(&"HUD_PREP_AT_ESCAPE")])
	is_false(_toasts().has(tr(&"HUD_PREP_CREW_READY")), "istemciye 'Ekip tamam' yok")
	game.prep_s = -1.0
	hud.advance(DT)
	is_false(hud.prep_label().is_visible_in_tree(), "iş başlayınca satır gider")


func test_host_start_line_and_one_time_toast() -> void:
	await _open(true, 3)
	var player: Node = autofree(Fakes.FakePlayer.new()) as Node
	game.local_player_changed.emit(player)
	player.emit_signal(&"interaction_target_changed", Hud.START_ACTION_KEY)
	var hint: String = UiInput.action_hint(&"interact")
	_at_van(2)
	eq(hud.prep_label().text, tr(&"HUD_PREP_START_ASK") % [2, 3, hint], "eksik: 'Herkes burada mı? 2/3 · [E] BAŞLA'")
	is_false(_toasts().has(tr(&"HUD_PREP_CREW_READY")))
	_at_van(3)
	eq(hud.prep_label().text, tr(&"HUD_PREP_START_READY") % hint, "tamam: '[E] BAŞLA'")
	eq(_toasts().count(tr(&"HUD_PREP_CREW_READY")), 1, "'Ekip tamam' bir kez")
	_at_van(2)
	_at_van(3)
	eq(_toasts().count(tr(&"HUD_PREP_CREW_READY")), 1, "çıkıp girince tekrar yok (seviye başına tek)")
	player.emit_signal(&"interaction_target_changed", "")
	hud.advance(DT)
	eq(hud.prep_label().text, tr(&"HUD_PREP_VAN_COUNT") % [3, 3, tr(&"HUD_PREP_HOST") % hint], "Başla menzili dışında çağrı + sayı")


func test_solo_host_gets_no_crew_toast() -> void:
	await _open(true, 1)
	_at_van(1)
	is_false(_toasts().has(tr(&"HUD_PREP_CREW_READY")), "tek kişilik oturumda 'Ekip tamam' yok")


func test_start_still_pressable_when_incomplete() -> void:
	# Pressing START is the host's call (UX-7): the HUD only changes words; the E prompt row stays "[E] Start".
	await _open(true, 3)
	var player: Node = autofree(Fakes.FakePlayer.new()) as Node
	game.local_player_changed.emit(player)
	player.emit_signal(&"interaction_target_changed", Hud.START_ACTION_KEY)
	_at_van(1)
	var prompt: Label = hud.get_node("%PromptLabel") as Label
	is_true(prompt.is_visible_in_tree(), "E istemi eksikken de görünür")
	eq(prompt.text, tr(&"HUD_PROMPT") % [UiInput.action_hint(&"interact"), tr(&"INTERACT_HEIST_START")])


# --- Fable condition: no escape count row in prep (the prep line carries n/m) ---

func test_escape_count_rule_skips_prep() -> void:
	is_false(EscapePanel.lines(0, -1.0, 2, 3, -1.0, -1.0, true)["count"], "hazırlıkta sayım satırı yok")
	is_true(EscapePanel.lines(0, -1.0, 2, 3, -1.0, -1.0, false)["count"], "iş sürerken var")
	is_true(EscapePanel.lines(3, 10.0, 2, 3, -1.0, -1.0, true)["police"], "diğer satırlar hazırlıktan etkilenmez")


func test_escape_count_hidden_in_prep_on_every_peer() -> void:
	for host: bool in [true, false]:
		await _open(host, 3)
		game.cover = 1
		var panel: EscapePanel = hud.get_node("%EscapePanel") as EscapePanel
		var count: Label = panel.get_node("%Count") as Label
		_at_van(2)
		is_false(count.visible, "hazırlıkta HUD_ESCAPE_COUNT yok (host=%s)" % host)
		is_true(hud.prep_label().text.contains("2/3"), "n/m hazırlık satırında")
		var cover_shown: bool = false
		for child: Node in panel.find_children("*", "Label", true, false):
			var label: Label = child as Label
			if label.visible and label.text == tr(&"HUD_COVER_INTACT"):
				cover_shown = true
		is_true(cover_shown, "örtü satırı hazırlıkta kalır (KR-046)")
		game.prep_s = -1.0
		_at_van(2)
		is_true(count.visible, "iş başlayınca sayım geri gelir")
		eq(count.text, tr(&"HUD_ESCAPE_COUNT") % [2, 3])


# --- AC2: Controls sub-panel ---

func _pause() -> PauseMenu:
	return hud.get_node("%PauseMenu") as PauseMenu


func test_controls_rows_from_input_map() -> void:
	await _open(false, 1)
	var panel: ControlsPanel = _pause().get_node("%Controls") as ControlsPanel
	var rows: Array[PackedStringArray] = panel.rows_text()
	eq(rows.size(), 6, "6 satır")
	for row: PackedStringArray in rows:
		for cell: String in row:
			is_false(cell.is_empty(), "boş hücre yok: %s" % [row])
	eq(rows[0][0], tr(&"CONTROLS_MOVE"))
	eq(rows[0][1], "W/A/S/D", "hareket tuşları input map'ten")
	eq(rows[0][2], tr(&"CONTROLS_PAD_LSTICK"))
	eq(rows[1][1], tr(&"CONTROLS_MOUSE"), "bakış: klavye tuşu yok -> fare")
	eq(rows[1][2], tr(&"CONTROLS_PAD_RSTICK"))
	eq(rows[2][2], "LT", "sızma tetik")
	eq(rows[3][2], "RT", "koş tetik")
	eq(rows[4][1], UiInput.action_hint(&"interact"), "etkileşim tuşu istemle aynı")
	eq(rows[4][2], "A")
	eq(rows[5][2], "X", "ikincil eylem (Q)")
	eq(ControlsPanel.keyboard_text([&"interact"]), OS.get_keycode_string(KEY_E))
	eq(ControlsPanel.keyboard_text([&"no_such_action"], "CONTROLS_MOUSE"), tr(&"CONTROLS_MOUSE"), "yedek metin")


func test_controls_open_back_and_gamepad() -> void:
	await _open(false, 1)
	var pause: PauseMenu = _pause()
	hud.toggle_pause()
	var controls_button: Button = pause.get_node("%ControlsButton") as Button
	var panel: ControlsPanel = pause.get_node("%Controls") as ControlsPanel
	is_false(panel.visible, "başta kapalı")
	controls_button.pressed.emit()
	is_true(pause.is_controls_open() and panel.is_visible_in_tree(), "Kontroller açılır")
	is_false((pause.get_node("Center") as Control).visible, "kart gizlenir (taşma yok)")
	eq(viewport.gui_get_focus_owner(), panel.focus_control(), "odak Geri'de")
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_B
	back.pressed = true
	viewport.push_input(back)
	is_true(hud.is_pause_open(), "B menüyü kapatmaz, karta döner")
	is_false(pause.is_controls_open())
	eq(viewport.gui_get_focus_owner(), controls_button, "odak Kontroller düğmesine döner")
	var accept := InputEventJoypadButton.new()
	accept.button_index = JOY_BUTTON_A
	accept.pressed = true
	viewport.push_input(accept)
	var release := accept.duplicate() as InputEventJoypadButton
	release.pressed = false
	viewport.push_input(release)
	is_true(pause.is_controls_open(), "gamepad A ile açılır")
	(panel.get_node("%BackButton") as Button).pressed.emit()
	is_false(pause.is_controls_open(), "Geri düğmesi")
	controls_button.pressed.emit()
	hud.toggle_pause()
	is_false(hud.is_pause_open())
	hud.toggle_pause()
	is_false(pause.is_controls_open(), "yeniden açılınca kart görünür")
	is_true((pause.get_node("Center") as Control).visible)


# --- AC3: texts ---

func test_texts_exist_in_both_languages() -> void:
	var previous: String = TranslationServer.get_locale()
	for locale: String in ["tr", "en"]:
		TranslationServer.set_locale(locale)
		for key: String in NEW_KEYS:
			is_true(tr(key) != key and not tr(key).is_empty(), "%s/%s metni var" % [locale, key])
		for key: String in ["HUD_PREP_START_ASK", "HUD_PREP_START_READY"]:
			is_true(tr(key).contains(tr(&"HUD_START_MARKER")), "%s/%s BAŞLA'yı anar" % [locale, key])
	TranslationServer.set_locale(previous)
