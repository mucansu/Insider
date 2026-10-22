extends TestCase
## HUD (US-003 AC2, AC3, AC5; IS-009): team cash, ping, player list, session event notices, reaction to the fake player's S7
## signals, the pause menu via the `pause` action (Esc/Start), leave and disconnect flow.

const Fakes := preload("res://tests/unit/test_ui_fakes.gd")
const HUD_SCENE := preload("res://ui/hud.tscn")

var net: Fakes.FakeNet
var game: Fakes.FakeGame
var journal: Fakes.CallLog
var viewport: SubViewport
var hud: Hud
var menu_requests: Array[StringName] = []
## The HUD's developer warnings (missing text key); no WARNING is printed to output.
var warnings: Array[String] = []


## `before_ready` is for preparing the fakes before the HUD is added to the scene.
func _open(before_ready: Callable = Callable()) -> void:
	var pair: Array = Fakes.make_pair(self)
	net = pair[0]
	game = pair[1]
	journal = pair[2]
	if before_ready.is_valid():
		before_ready.call()
	viewport = autofree(SubViewport.new()) as SubViewport
	viewport.size = Vector2i(1280, 720)
	tree().root.add_child(viewport)
	hud = HUD_SCENE.instantiate() as Hud
	hud.net = net
	hud.game = game
	hud.menu_override = func(error_key: StringName) -> void: menu_requests.append(error_key)
	hud.warning_override = func(missing_key: String) -> void: warnings.append(missing_key)
	viewport.add_child(hud)
	await tree().process_frame


func _node(unique_name: String) -> Node:
	return hud.get_node("%" + unique_name)


func _pause_button(unique_name: String) -> Button:
	return _node("PauseMenu").get_node("%" + unique_name) as Button


func _text(unique_name: String) -> String:
	return (_node(unique_name) as Label).text


func _player_rows() -> Array[String]:
	var out: Array[String] = []
	for row: Node in _node("PlayerList").get_children():
		out.append((row.get_child(1) as Label).text)
	return out


func _toast_texts() -> Array[String]:
	var out: Array[String] = []
	for panel: Node in _node("Toasts").get_children():
		out.append((panel.get_child(0) as Label).text)
	return out


# --- team cash ---

func test_cash_initial_and_on_signal() -> void:
	await _open(func() -> void: game.cash = 1250)
	var sep: String = tr("NUMBER_GROUP_SEPARATOR")
	eq(_text("CashValue"), tr("HUD_CASH_VALUE") % ("1" + sep + "250"))
	game.team_cash_changed.emit(150)
	eq(_text("CashValue"), tr("HUD_CASH_VALUE") % "150")
	game.team_cash_changed.emit(2400000)
	eq(_text("CashValue"), tr("HUD_CASH_VALUE") % ("2" + sep + "400" + sep + "000"))


func test_group_digits() -> void:
	eq(Hud.group_digits(0, "."), "0")
	eq(Hud.group_digits(999, "."), "999")
	eq(Hud.group_digits(1000, "."), "1.000")
	eq(Hud.group_digits(1234567, ","), "1,234,567")
	eq(Hud.group_digits(-1500, "."), "-1.500")


# --- ping ---

func test_ping_polled_every_second() -> void:
	await _open()
	var timer: Timer = _node("PingTimer") as Timer
	eq(timer.wait_time, Hud.PING_INTERVAL_SEC)
	is_false(timer.one_shot, "tekrarlı")
	is_false(timer.is_stopped(), "çalışıyor")
	is_true(timer.timeout.is_connected(hud.refresh_ping), "zamanlayıcı ping'i yeniler")
	var before: int = net.ping_calls
	net.ping_ms = 42
	timer.timeout.emit()
	eq(net.ping_calls, before + 1)
	eq(_text("PingLabel"), tr("HUD_PING_MS") % 42)
	eq((_node("PingLabel") as Label).theme_type_variation, &"MutedLabel")


func test_ping_states() -> void:
	await _open()
	var label: Label = _node("PingLabel") as Label
	net.ping_ms = Hud.PING_WARN_MS
	hud.refresh_ping()
	eq(label.theme_type_variation, &"AlertLabel", "yüksek gecikme uyarı renginde")
	net.ping_ms = -1
	hud.refresh_ping()
	eq(label.text, tr("HUD_PING_UNKNOWN"))
	eq(label.theme_type_variation, &"MutedLabel")
	net.hosting = true
	hud.refresh_ping()
	eq(label.text, tr("HUD_PING_HOST"))


# --- player list ---

func test_players_list_follows_signal() -> void:
	await _open()
	eq(_player_rows(), [] as Array[String])
	net.my_peer_id = 2
	# S3: players() carries a slot, not a colour; peer 7 is 3rd in order but in the 4th slot (the departed one's slot stayed empty).
	game.roster = {
		2: {"name": "Bo", "slot": 1},
		1: {"name": "Ayşe", "slot": 0},
		7: {"name": "", "slot": 3},
	}
	game.players_changed.emit()
	eq(_player_rows(), ["Ayşe", tr("HUD_PLAYER_YOU") % "Bo", tr("HUD_PLAYER_UNNAMED") % 7] as Array[String], "peer sırasıyla, yerel işaretli")
	var swatches: Array[Color] = []
	for row: Node in _node("PlayerList").get_children():
		swatches.append((row.get_child(0) as ColorRect).color)
	var colors: Array[Color] = ThemeTokens.PLAYER_COLORS
	eq(swatches, [colors[0], colors[1], colors[3]] as Array[Color], "renk slot'tan: PLAYER_COLORS[slot]")
	game.roster.erase(7)
	game.players_changed.emit()
	eq(_player_rows().size(), 2, "ayrılan oyuncu listeden düşer")


# --- session events ---

func test_session_event_shows_keyed_toast() -> void:
	await _open()
	game.session_event.emit(&"police_called", {})
	eq(_toast_texts(), [tr("EVENT_POLICE_CALLED")] as Array[String])
	eq(warnings, [] as Array[String], "anahtarı olan olay uyarı vermez")
	game.session_event.emit(&"alarm_tripped", {"amount": 5})
	eq(_toast_texts()[1], tr("EVENT_GENERIC"), "anahtarı olmayan olay genel metinle")
	is_false(_toast_texts()[1].to_lower().contains("alarm"), "ham olay adı oyuncuya görünmez")
	eq(warnings, ["EVENT_ALARM_TRIPPED"] as Array[String], "eksik anahtar geliştiriciye bildirilir")


func test_session_event_data_fills_placeholders() -> void:
	await _open()
	var t := Translation.new()
	t.locale = TranslationServer.get_locale()
	t.add_message(&"EVENT_TEST_LOOT", "{name}: {amount}")
	TranslationServer.add_translation(t)
	eq(hud.event_text(&"test_loot", {"name": "Bo", "amount": 150}), "Bo: 150")
	TranslationServer.remove_translation(t)


func test_player_events_show_named_text() -> void:
	# IS-080: US-008 player events (player_status.gd) do not fall to generic text, they carry the player's name.
	await _open()
	# IS-110: Ayla is a teammate (local peer is 1); the held text carries the window and the PULL key.
	game.roster = {1: {"name": "Ben", "slot": 2}, 2: {"name": "Ayla", "slot": 0}, 7: {"name": "", "slot": 1}}
	game.session_event.emit(&"player_held", {"peer": 2, "window": 3.0})
	eq(_toast_texts(), [tr("EVENT_PLAYER_HELD").format({"name": "Ayla", "seconds": 3,
		"key": UiInput.action_hint(&"interact")})] as Array[String])
	has(_toast_texts()[0], "Ayla")
	game.session_event.emit(&"player_caught", {"peer": 2, "by": &"owner"})
	game.session_event.emit(&"player_rescued", {"peer": 7, "by": 1})
	var unnamed: String = tr("HUD_PLAYER_UNNAMED") % 7
	# US-023a: the held notice goes as soon as that player's hold ends (caught here).
	eq(_toast_texts(), [tr("EVENT_PLAYER_CAUGHT").format({"name": "Ayla"}),
		tr("EVENT_PLAYER_RESCUED").format({"name": unnamed})] as Array[String])
	eq(warnings, [] as Array[String], "üç olayın da metni var")
	has(_toast_texts()[1], unnamed)
	for text: String in _toast_texts():
		is_false(text.contains("{"), "yer tutucu açıkta kalmaz: %s" % text)
		is_true(text != tr("EVENT_GENERIC"), "genel metne düşmez")


func test_unknown_peer_and_silent_events() -> void:
	await _open()
	eq(hud.event_text(&"player_caught", {"peer": 42}), tr("EVENT_PLAYER_CAUGHT").format(
		{"name": tr("HUD_PLAYER_UNNAMED") % 42}), "listede olmayan oyuncu: Oyuncu N")
	game.session_event.emit(&"alert_level", {"level": 2})
	eq(_toast_texts(), [] as Array[String], "alert_level uyarı merdiveninde; bildirim yok")
	eq(warnings, [] as Array[String])


func test_toasts_expire_and_are_capped() -> void:
	await _open()
	for i: int in Hud.MAX_TOASTS + 2:
		game.session_event.emit(&"police_called", {})
	eq(_node("Toasts").get_child_count(), Hud.MAX_TOASTS, "en fazla %d bildirim" % Hud.MAX_TOASTS)
	hud.advance(Hud.TOAST_SECONDS - Hud.TOAST_FADE_SECONDS / 2.0)
	var panel: Control = _node("Toasts").get_child(0) as Control
	near(panel.modulate.a, 0.5, 0.01, "son yarım saniyede solar")
	hud.advance(Hud.TOAST_FADE_SECONDS)
	eq(_node("Toasts").get_child_count(), 0, "süresi dolan kalkar")


# --- interaction (S7 signals, fake player) ---

func test_interaction_progress_from_local_player_signals() -> void:
	await _open()
	var player: Fakes.FakePlayer = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	var panel: Control = _node("Interaction") as Control
	var bar: ProgressBar = _node("InteractionBar") as ProgressBar
	game.local_player_changed.emit(player)
	is_false(panel.visible)
	player.interaction_started.emit("PAUSE_RESUME", 2.0)
	is_true(panel.visible, "istem görünür")
	eq(_text("InteractionLabel"), tr("PAUSE_RESUME"), "eylem anahtarı çevrilir")
	near(bar.value, 0.0, 0.001)
	hud.advance(1.0)
	near(bar.value, 0.5, 0.01)
	hud.advance(5.0)
	near(bar.value, 1.0, 0.001, "süre aşılsa da tam")
	player.interaction_finished.emit(true)
	is_true(panel.visible, "bitince kısa süre kalır")
	hud.advance(Hud.INTERACTION_LINGER_SEC + 0.05)
	is_false(panel.visible)


func test_interaction_cancel_and_instant() -> void:
	await _open()
	var player: Fakes.FakePlayer = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	game.local_player_changed.emit(player)
	player.interaction_started.emit("PAUSE_LEAVE", 3.0)
	hud.advance(1.0)
	player.interaction_finished.emit(false)
	eq(_text("InteractionLabel"), tr("HUD_INTERACT_CANCELLED"))
	near((_node("InteractionBar") as ProgressBar).value, 1.0 / 3.0, 0.01, "yarıda kalan ilerleme görünür kalır")
	hud.advance(Hud.INTERACTION_LINGER_SEC + 0.05)
	is_false((_node("Interaction") as Control).visible)
	player.interaction_started.emit("PAUSE_LEAVE", 0.0)
	near((_node("InteractionBar") as ProgressBar).value, 1.0, 0.001, "anlık etkileşim dolu çubuk")


func test_rebinding_local_player() -> void:
	var first: Fakes.FakePlayer = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	await _open(func() -> void: game.local = first)
	first.interaction_started.emit("PAUSE_RESUME", 1.0)
	is_true((_node("Interaction") as Control).visible, "açılışta yerel oyuncuya bağlanır")
	var second: Fakes.FakePlayer = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	game.local_player_changed.emit(second)
	is_false((_node("Interaction") as Control).visible, "oyuncu değişince istem sıfırlanır")
	first.interaction_started.emit("PAUSE_RESUME", 1.0)
	is_false((_node("Interaction") as Control).visible, "eski oyuncunun sinyali dinlenmez")
	is_false(first.interaction_started.is_connected(hud._on_interaction_started))
	second.interaction_started.emit("PAUSE_RESUME", 1.0)
	is_true((_node("Interaction") as Control).visible)
	game.local_player_changed.emit(null)
	is_false((_node("Interaction") as Control).visible)


# --- interaction prompt (S7 interaction_target_changed) ---

func test_prompt_follows_target_and_input_device() -> void:
	await _open()
	UiInput.using_gamepad = false
	var player: Fakes.FakePlayer = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	var prompt: Control = _node("Prompt") as Control
	game.local_player_changed.emit(player)
	is_false(prompt.visible, "hedef yokken istem yok")
	player.interaction_target_changed.emit("PAUSE_RESUME")
	is_true(prompt.visible)
	eq(_text("PromptLabel"), tr("HUD_PROMPT") % ["E", tr("PAUSE_RESUME")], "klavye: [E] eylem")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_Y
	pad.pressed = true
	viewport.push_input(pad)
	eq(_text("PromptLabel"), tr("HUD_PROMPT") % ["A", tr("PAUSE_RESUME")], "gamepad'e geçince [A]")
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	viewport.push_input(key)
	eq(_text("PromptLabel"), tr("HUD_PROMPT") % ["E", tr("PAUSE_RESUME")], "klavyeye dönünce [E]")
	player.interaction_target_changed.emit("")
	is_false(prompt.visible, "boş anahtar istemi gizler")
	UiInput.using_gamepad = false


func test_prompt_gives_way_to_progress() -> void:
	await _open()
	var player: Fakes.FakePlayer = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	var prompt: Control = _node("Prompt") as Control
	var progress: Control = _node("Interaction") as Control
	game.local_player_changed.emit(player)
	player.interaction_target_changed.emit("PAUSE_LEAVE")
	player.interaction_started.emit("PAUSE_LEAVE", 1.0)
	is_false(prompt.visible, "etkileşim sürerken istem yok")
	is_true(progress.visible)
	hud.advance(1.0)
	player.interaction_finished.emit(true)
	hud.advance(Hud.INTERACTION_LINGER_SEC + 0.05)
	is_false(progress.visible)
	is_true(prompt.visible, "hedef sürüyorsa istem geri gelir")
	player.interaction_target_changed.emit("")
	is_false(prompt.visible)


# --- IS-091: second prompt line (Q / intimidate) ---

func test_alt_prompt_row_follows_alt_target_and_device() -> void:
	await _open()
	UiInput.using_gamepad = false
	var player: Fakes.FakePlayer = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	var prompt: Control = _node("Prompt") as Control
	var main_row: Control = _node("PromptLabel") as Control
	var alt_row: Control = _node("PromptAltLabel") as Control
	game.local_player_changed.emit(player)
	player.interaction_alt_target_changed.emit("INTERACT_COUNTER_SEND")
	is_true(prompt.visible, "yalnız Q hedefi varken de istem görünür")
	is_false(main_row.visible, "E hedefi yokken E satırı gizli")
	is_true(alt_row.visible)
	eq(_text("PromptAltLabel"), tr("HUD_PROMPT") % ["Q", tr("INTERACT_COUNTER_SEND")], "klavye: [Q] eylem")
	player.interaction_target_changed.emit("PAUSE_RESUME")
	is_true(main_row.visible and alt_row.visible, "iki hedef: iki satır")
	is_true(main_row.get_index() < alt_row.get_index(), "E satırı üstte")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_Y
	pad.pressed = true
	viewport.push_input(pad)
	eq(_text("PromptAltLabel"), tr("HUD_PROMPT") % ["X", tr("INTERACT_COUNTER_SEND")], "gamepad: [X]")
	eq(_text("PromptLabel"), tr("HUD_PROMPT") % ["A", tr("PAUSE_RESUME")], "gamepad: [A]")
	player.interaction_alt_target_changed.emit("")
	is_false(alt_row.visible, "boş Q anahtarı satırı gizler")
	is_true(prompt.visible and main_row.visible, "E satırı kalır")
	player.interaction_target_changed.emit("")
	is_false(prompt.visible, "hiç hedef yokken istem gizli")
	UiInput.using_gamepad = false


func test_alt_action_progress_uses_same_bar() -> void:
	await _open()
	var player: Fakes.FakePlayer = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	var prompt: Control = _node("Prompt") as Control
	var progress: Control = _node("Interaction") as Control
	game.local_player_changed.emit(player)
	player.interaction_target_changed.emit("PAUSE_LEAVE")
	player.interaction_alt_target_changed.emit("INTERACT_PHONE_DROP")
	player.interaction_started.emit("INTERACT_PHONE_DROP", 2.0)
	is_false(prompt.visible, "Q eylemi sürerken istem yok")
	is_true(progress.visible)
	eq(_text("InteractionLabel"), tr("INTERACT_PHONE_DROP"))
	hud.advance(1.0)
	near((_node("InteractionBar") as ProgressBar).value, 0.5, 0.01, "Q basılı tutma ilerlemesi")
	player.interaction_finished.emit(true)
	hud.advance(Hud.INTERACTION_LINGER_SEC + 0.05)
	is_true(prompt.visible and (_node("PromptAltLabel") as Control).visible, "Q hedefi sürüyorsa satır geri gelir")


func test_alt_prompt_resets_on_player_change() -> void:
	await _open()
	var first: Fakes.FakePlayer = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	var second: Fakes.FakePlayer = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	game.local_player_changed.emit(first)
	first.interaction_alt_target_changed.emit("INTERACT_PHONE_DROP")
	game.local_player_changed.emit(second)
	is_false((_node("Prompt") as Control).visible, "oyuncu değişince Q satırı sıfırlanır")
	first.interaction_alt_target_changed.emit("INTERACT_PHONE_DROP")
	is_false((_node("Prompt") as Control).visible, "eski oyuncunun Q sinyali dinlenmez")


func test_player_without_prompt_signals_is_tolerated() -> void:
	await _open()
	var legacy: Node = autofree(Node.new()) as Node
	game.local_player_changed.emit(legacy)
	is_false((_node("Prompt") as Control).visible)
	is_false((_node("Interaction") as Control).visible)
	var first: Fakes.FakePlayer = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	game.local_player_changed.emit(first)
	first.interaction_target_changed.emit("PAUSE_LEAVE")
	game.local_player_changed.emit(legacy)
	is_false((_node("Prompt") as Control).visible, "oyuncu değişince istem sıfırlanır")
	first.interaction_target_changed.emit("PAUSE_LEAVE")
	is_false((_node("Prompt") as Control).visible, "eski oyuncunun hedef sinyali dinlenmez")


# --- AC3: pause menu ---

func test_pause_menu_blocks_gameplay_input() -> void:
	await _open()
	is_false(UiInput.is_gameplay_input_blocked())
	hud.toggle_pause()
	is_true(UiInput.is_gameplay_input_blocked(), "menü açıkken oyun girdisi engelli")
	hud.toggle_pause()
	is_false(UiInput.is_gameplay_input_blocked(), "kapanınca engel kalkar")
	hud.toggle_pause()
	viewport.remove_child(hud)
	is_false(UiInput.is_gameplay_input_blocked(), "HUD ağaçtan çıkınca (oturumdan ayrılış) engel kalmaz")
	hud.free()

func test_escape_and_start_toggle_pause_menu() -> void:
	await _open()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	viewport.push_input(esc)
	is_true(hud.is_pause_open(), "Esc açar")
	eq(str(viewport.gui_get_focus_owner().name), "ResumeButton", "odak Devam'da")
	var down := InputEventJoypadButton.new()
	down.button_index = JOY_BUTTON_DPAD_DOWN
	down.pressed = true
	viewport.push_input(down)
	eq(str(viewport.gui_get_focus_owner().name), "SettingsButton", "gamepad ile Ayarlar'a iner (US-025)")
	viewport.push_input(down)
	eq(str(viewport.gui_get_focus_owner().name), "ControlsButton", "gamepad ile Kontroller'e iner (US-031a)")
	viewport.push_input(down)
	eq(str(viewport.gui_get_focus_owner().name), "LeaveButton", "gamepad ile Ayrıl'a iner")
	viewport.push_input(esc)
	is_false(hud.is_pause_open(), "Esc kapatır")
	is_true(viewport.gui_get_focus_owner() == null, "kapanınca odak bırakılır")
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_B
	back.pressed = true
	viewport.push_input(back)
	is_false(hud.is_pause_open(), "gamepad B oyunda menü açmaz")
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	viewport.push_input(start)
	is_true(hud.is_pause_open(), "gamepad Start açar")
	viewport.push_input(back)
	is_false(hud.is_pause_open(), "gamepad B açık menüyü kapatır")
	viewport.push_input(start)
	is_true(hud.is_pause_open())
	_pause_button("ResumeButton").pressed.emit()
	is_false(hud.is_pause_open(), "Devam kapatır")
	eq(journal.entries, [], "duraklatma ağa bir şey göndermez")


func test_leave_calls_net_leave_and_opens_menu() -> void:
	await _open()
	hud.toggle_pause()
	_pause_button("LeaveButton").pressed.emit()
	eq(journal.names(), PackedStringArray(["leave"]))
	eq(menu_requests, [&""] as Array[StringName], "ana menüye hatasız döner")
	net.host_disconnected.emit()
	eq(menu_requests.size(), 1, "kendi ayrılışında kopma hatası gösterilmez")


func test_host_disconnected_returns_to_menu_with_error() -> void:
	await _open()
	net.host_disconnected.emit()
	eq(menu_requests, [&"MENU_ERROR_HOST_DISCONNECTED"] as Array[StringName])


func test_connection_failed_after_level_load_returns_to_menu() -> void:
	# The level loaded before the handshake finished (main menu gone), then the connection could not be made.
	await _open()
	net.connection_failed.emit()
	eq(menu_requests, [&"MENU_ERROR_CONNECTION_FAILED"] as Array[StringName])
	net.host_disconnected.emit()
	net.connection_failed.emit()
	eq(menu_requests.size(), 1, "menüye bir kez döner")
	eq(journal.entries, [], "ağa bir şey göndermez")


func test_connection_failed_after_own_leave_shows_no_error() -> void:
	await _open()
	hud.toggle_pause()
	_pause_button("LeaveButton").pressed.emit()
	net.connection_failed.emit()
	eq(menu_requests, [&""] as Array[StringName])


func test_hud_uses_active_tone_theme() -> void:
	await _open()
	eq((_node("Root") as Control).theme, ThemeTokens.theme())
	eq((hud as CanvasLayer).layer, 10)


# --- US-046 lite: held item line ---

func test_held_text_empty_and_product_names() -> void:
	await _open()
	eq(hud.held_text(&""), tr(&"HUD_HELD_NONE"), "boş eller")
	eq(hud.held_text(&"bread"), tr(&"HUD_HELD_ITEM") % tr(&"PRODUCT_NAME_BREAD"), "ekmek adı")
	eq(hud.held_text(&"water"), tr(&"HUD_HELD_ITEM") % tr(&"PRODUCT_NAME_WATER"), "damacana adı")


func test_held_line_follows_local_hand() -> void:
	await _open()
	var player := autofree(Node2D.new()) as Node2D
	var status := Node2D.new()
	status.name = "Status"
	player.add_child(status)
	var hand := PlayerHand.new()
	hand.name = "Hand"
	var drop := Interactable.new()
	drop.name = "Drop"
	hand.add_child(drop)
	status.add_child(hand)
	viewport.add_child(player)
	await tree().process_frame
	hud._bind_player(player)
	eq(hud._held_label.text, tr(&"HUD_HELD_NONE"), "başlangıçta boş")
	hand.item = &"cola"
	eq(hud._held_label.text, tr(&"HUD_HELD_ITEM") % tr(&"PRODUCT_NAME_COLA"), "kola alınca satır güncellenir")
	hud._bind_player(null)
	hand.item = &""
	eq(hud._held_label.text, tr(&"HUD_HELD_NONE"), "oyuncu gidince boş")
