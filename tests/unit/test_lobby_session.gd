extends TestCase
## US-031b (KR-048, Fable lobi-v0 AC2/AC3): in-session vision mode and the late-join rule.
## Vision: with a level loaded the host picks only while the job is neither in prep nor running; the pick waits for the next level load
## ("Again" / "Another shop"), where the session mode changes before the host loads, the fog is built in the new mode and the
## `vision_mode_changed` event is raised (once; no event when nothing changed). Late join: a peer admitted while an announced job runs
## raises `player_joined` {peer} (not in prep, not after automation's silent start). HUD: the vision notice on clients only, the join
## notice with the joiner's name (self variant for the joiner). Heist end: host-only "Vision: <mode>" button switching the next mode.
## Single-process host (store_a, --heist-prep) + UI fakes. Multi-process: tests/net/vision_again.json, late_join_prep.json,
## late_join_active.json.

const Fakes := preload("res://tests/unit/test_ui_fakes.gd")
const HUD_SCENE := preload("res://ui/hud.tscn")
const STORE := "res://levels/store_a.tscn"
const PLAYER := "res://entities/player/player.tscn"
const GHOST_PEER := 77

var _previous_scene: PackedScene = null
var _previous_prep: bool = false
var _was_mode: int = 0


static func free_udp_port() -> int:
	var udp := PacketPeerUDP.new()
	udp.bind(0, "127.0.0.1")
	var port: int = udp.get_local_port()
	udp.close()
	return port


func _start(mode: int) -> bool:
	_previous_scene = Game.player_scene
	_previous_prep = Args.heist_prep
	_was_mode = Game.vision_mode()
	Args.heist_prep = true
	Game.player_scene = load(PLAYER) as PackedScene
	if not eq(Net.host(free_udp_port()), OK):
		return false
	Game.set_vision_mode(mode)  # no level yet: applies at once (main menu path)
	Game.start_level(STORE)
	return is_true(Game.current_level() != null and Game.heist_in_prep(), "seviye hazırlıkta açıldı")


func _stop() -> void:
	Net.leave()
	await tree().process_frame
	await tree().process_frame
	Game.player_scene = _previous_scene
	Args.heist_prep = _previous_prep
	Game.set_vision_mode(_was_mode)


func _frames(n: int = 3) -> void:
	for i: int in n:
		await tree().physics_frame


func _events_of(kind: String) -> Array:
	var out: Array = []
	for e: Dictionary in Game.collect_dump()["events"] as Array:
		if str(e.get("kind", "")) == kind:
			out.append(e)
	return out


# --- AC1: vision mode at the load boundary (real Game, single host) ---

func test_vision_pick_rejected_in_prep_and_running() -> void:
	if not _start(VisionGrid.Mode.DIRECTIONAL):
		await _stop()
		return
	Game.set_vision_mode(VisionGrid.Mode.PERIPHERAL)
	eq(Game.next_vision_mode(), VisionGrid.Mode.DIRECTIONAL, "hazırlıkta seçim yok sayılır")
	is_true(Game.request_heist_start(), "iş başladı")
	Game.set_vision_mode(VisionGrid.Mode.PERIPHERAL)
	eq(Game.next_vision_mode(), VisionGrid.Mode.DIRECTIONAL, "iş sürerken seçim yok sayılır")
	eq(Game.vision_mode(), VisionGrid.Mode.DIRECTIONAL)
	await _frames(2)
	Game._heist_finish(HeistRules.OUTCOME_CAUGHT_ALL, Game._heist_views())
	var result: Dictionary = Game.heist_result()
	eq(result.get(Game.HEIST_RESULT_VISION), "directional", "sonuçta işin görüş kipi (test-3 A/B)")
	var history: Array = Game._heist_dump()["history"]
	eq((history.back() as Dictionary).get("vision_mode"), "directional", "iş geçmişi girdisinde vision_mode")
	await _stop()


## Denetci note 3: the pending mode is consumed only after a successful load; a failed load keeps it (host and clients agree).
func test_failed_load_keeps_pending_mode() -> void:
	if not _start(VisionGrid.Mode.DIRECTIONAL):
		await _stop()
		return
	allow_errors()
	Game._heist.finished = true
	Game.set_vision_mode(VisionGrid.Mode.PERIPHERAL)
	var path: String = "user://test_lobby_bad_level.tscn"
	var bare := Node2D.new()  # root not a Level: _load_level_local refuses it
	var packed := PackedScene.new()
	eq(packed.pack(bare), OK)
	eq(ResourceSaver.save(packed, path), OK)
	bare.free()
	Game._pending_level = path  # start_level accepts res:// levels only; go straight to the load boundary
	Game._try_start_pending_level()
	is_true(Game.current_level() == null, "yükleme başarısız")
	eq(Game.vision_mode(), VisionGrid.Mode.DIRECTIONAL, "kip değişmedi")
	eq(Game.next_vision_mode(), VisionGrid.Mode.PERIPHERAL, "seçim beklemede kaldı")
	eq(_events_of("vision_mode_changed").size(), 0, "olay yok")
	DirAccess.remove_absolute(path)
	await _stop()


func test_vision_pick_applies_on_again_with_event() -> void:
	if not _start(VisionGrid.Mode.DIRECTIONAL):
		await _stop()
		return
	await _frames(2)
	Game._heist.finished = true  # job over (heist end screen)
	Game.set_vision_mode(VisionGrid.Mode.PERIPHERAL)
	eq(Game.vision_mode(), VisionGrid.Mode.DIRECTIONAL, "bu seviyede kip değişmez")
	eq(Game.next_vision_mode(), VisionGrid.Mode.PERIPHERAL, "bir sonraki yükleme için saklandı")
	eq((Game.collect_dump()["vision"] as Dictionary)["next_mode"], "peripheral", "döküm next_mode")
	eq((Game.collect_dump()["vision"] as Dictionary)["mode"], "directional")
	Game.set_vision_mode(7)
	eq(Game.next_vision_mode(), VisionGrid.Mode.PERIPHERAL, "geçersiz değer etkisiz")
	eq(_events_of("vision_mode_changed").size(), 0, "yüklemeden önce olay yok")
	Game.request_restart()  # "Again": no remote peers -> loads at once
	await _frames(3)
	eq(Game.vision_mode(), VisionGrid.Mode.PERIPHERAL, "yükleme sınırında uygulandı")
	eq(Game.next_vision_mode(), VisionGrid.Mode.PERIPHERAL)
	var level: Level = Game.current_level() as Level
	var fog: FogLayer = level.fog_layer() if level != null else null
	if is_true(fog != null, "yeni seviyede sis"):
		eq(fog.mode(), VisionGrid.Mode.PERIPHERAL, "sis yeni kiple kuruldu")
		is_true(fog.observer() == Game.local_player(), "gözlemci yerel oyuncu")
	var changed: Array = _events_of("vision_mode_changed")
	eq(changed.size(), 1, "tek olay")
	if changed.size() == 1:
		eq(int(changed[0]["data"]["mode"]), VisionGrid.Mode.PERIPHERAL)
	var kinds: Array[String] = []
	for e: Dictionary in Game.collect_dump()["events"] as Array:
		kinds.append(str(e.get("kind", "")))
	is_true(kinds.rfind("vision_mode_changed") > kinds.rfind("level_started"), "olay yeni koşu işaretinden sonra: %s" % str(kinds))
	Game._heist.finished = true
	Game.request_restart()  # no pick: nothing changes, no event
	await _frames(2)
	eq(_events_of("vision_mode_changed").size(), 1, "seçim yoksa olay yok")
	Game._heist.finished = true
	Game.set_vision_mode(VisionGrid.Mode.PERIPHERAL)  # same mode: stored but no change
	Game.request_restart()
	await _frames(2)
	eq(_events_of("vision_mode_changed").size(), 1, "aynı kip: olay yok")
	await _stop()
	eq(Game.next_vision_mode(), Game.vision_mode(), "oturum bitince bekleyen seçim yok")


# --- AC2: late join notice (host side) ---

func test_join_notice_only_for_announced_running_job() -> void:
	if not _start(VisionGrid.Mode.DIRECTIONAL):
		await _stop()
		return
	Game._players[GHOST_PEER] = {"name": "Geç", "slot": 1}  # stands in for an admitted peer (the net scenarios use real ones)
	Game._heist_announce_join(GHOST_PEER)
	eq(_events_of("player_joined").size(), 0, "hazırlıkta katılan: bildirim yok")
	is_true(Game.request_heist_start(), "host BAŞLA")
	Game._heist_announce_join(GHOST_PEER)
	var joined: Array = _events_of("player_joined")
	eq(joined.size(), 1, "iş sürerken katılan: bildirim")
	if joined.size() == 1:
		eq(int(joined[0]["data"]["peer"]), GHOST_PEER)
	Game._heist_announce_join(12345)
	eq(_events_of("player_joined").size(), 1, "kadroda olmayan peer: bildirim yok")
	Game._heist_announced = false  # automation's silent start
	Game._heist_announce_join(GHOST_PEER)
	eq(_events_of("player_joined").size(), 1, "sessiz otomasyon başlangıcı: bildirim yok")
	Game._heist_announced = true
	Game._heist.finished = true
	Game._heist_announce_join(GHOST_PEER)
	eq(_events_of("player_joined").size(), 1, "iş bitti: bildirim yok")
	Game._players.erase(GHOST_PEER)
	await _stop()


# --- HUD notices (fakes) ---

func _hud(local_peer: int, hosting: bool) -> Array:
	var pair: Array = Fakes.make_pair(self, false, true, true)
	var net: Fakes.FakeNet = pair[0]
	var game: Fakes.FakeMapGame = pair[1] as Fakes.FakeMapGame
	net.my_peer_id = local_peer
	net.hosting = hosting
	game.roster = {1: {"name": "Ayşe", "slot": 0}, 5: {"name": "Can", "slot": 2}}
	var viewport: SubViewport = autofree(SubViewport.new()) as SubViewport
	viewport.size = Vector2i(1280, 720)
	tree().root.add_child(viewport)
	var hud: Hud = HUD_SCENE.instantiate() as Hud
	hud.net = net
	hud.game = game
	hud.menu_override = func(_error_key: StringName) -> void: pass
	viewport.add_child(hud)
	await tree().process_frame
	return [hud, game, net]


func _toast_texts(hud: Hud) -> Array[String]:
	var out: Array[String] = []
	for panel: Node in hud.get_node("%Toasts").get_children():
		out.append((panel.get_child(0) as Label).text)
	return out


func test_hud_vision_notice_on_clients_only() -> void:
	var host_parts: Array = await _hud(1, true)
	(host_parts[1] as Fakes.FakeMapGame).session_event.emit(&"vision_mode_changed", {"mode": 1})
	eq(_toast_texts(host_parts[0] as Hud), [] as Array[String], "host'a bildirim yok (değiştiren o)")
	var parts: Array = await _hud(5, false)
	(parts[1] as Fakes.FakeMapGame).session_event.emit(&"vision_mode_changed", {"mode": MainMenu.VISION_OMNI})
	var want: String = tr("EVENT_VISION_MODE_CHANGED").format({"mode": tr("MENU_VISION_OMNI")})
	eq(_toast_texts(parts[0] as Hud), [want] as Array[String], "istemcide kip adıyla bildirim")
	is_true(want.contains(tr("MENU_VISION_OMNI")) and not want.contains("{mode}"), want)
	(parts[1] as Fakes.FakeMapGame).session_event.emit(&"vision_mode_changed", {"mode": MainMenu.VISION_DIRECTIONAL})
	eq(_toast_texts(parts[0] as Hud).back(), tr("EVENT_VISION_MODE_CHANGED_DIRECTIONAL"), "Yönlü'ye geçişte bakış ipucu")


func test_hud_join_notice_names_joiner() -> void:
	var parts: Array = await _hud(1, true)
	(parts[1] as Fakes.FakeMapGame).session_event.emit(&"player_joined", {"peer": 5})
	eq(_toast_texts(parts[0] as Hud), [tr("EVENT_PLAYER_JOINED").format({"name": "Can"})] as Array[String], "ekipte ad ile")
	var own: Array = await _hud(5, false)
	(own[1] as Fakes.FakeMapGame).session_event.emit(&"player_joined", {"peer": 5})
	eq(_toast_texts(own[0] as Hud), [tr("EVENT_PLAYER_JOINED_SELF")] as Array[String], "katılan kendi metnini görür")


# --- heist end vision picker (fakes) ---

static func _result() -> Dictionary:
	return {"outcome": &"clean", "loot_total": 0, "payout_ratio": 1.0, "payout": 0, "duration_s": 30.0,
		"players": {"1": {"name": "Ayşe", "slot": 0, "escaped": true, "caught": false, "loot": 0}}, "notes": []}


func test_end_screen_vision_button_host_only_and_switches() -> void:
	var parts: Array = await _hud(1, true)
	var hud: Hud = parts[0]
	var game: Fakes.FakeMapGame = parts[1]
	game.vision = MainMenu.VISION_DIRECTIONAL
	game.defer_vision = true  # like Game with a level loaded: the pick waits for the next job
	game.heist_finished.emit(_result())
	await tree().process_frame
	var screen: HeistEnd = hud.get_node("%HeistEnd") as HeistEnd
	var button: Button = screen.get_node("%VisionButton") as Button
	is_true(button.is_visible_in_tree(), "host: görüş düğmesi")
	eq(button.text, tr("END_VISION") % tr("MENU_VISION_DIRECTIONAL"), "bekleyen yok: şimdiki kip")
	eq(button.tooltip_text, tr("END_VISION_HINT"))
	button.pressed.emit()
	eq(game.journal.entries.back(), ["set_vision_mode", MainMenu.VISION_OMNI], "diğer kipe geçer")
	eq(button.text, tr("END_VISION_PENDING") % tr("MENU_VISION_OMNI"), "bekleyen seçim metinde görünür (gamepad)")
	button.pressed.emit()
	eq(game.journal.entries.back(), ["set_vision_mode", MainMenu.VISION_DIRECTIONAL], "döner")
	eq(button.text, tr("END_VISION") % tr("MENU_VISION_DIRECTIONAL"), "şimdikine dönünce '(sonraki işte)' yok")
	eq(HeistEnd.vision_after(MainMenu.VISION_OMNI), MainMenu.VISION_DIRECTIONAL)
	eq(HeistEnd.vision_after(99), MainMenu.VISION_DIRECTIONAL, "bilinmeyen kip: ilkinden sonraki")
	var client: Array = await _hud(5, false)
	(client[1] as Fakes.FakeMapGame).heist_finished.emit(_result())
	await tree().process_frame
	var client_screen: HeistEnd = (client[0] as Hud).get_node("%HeistEnd") as HeistEnd
	is_false((client_screen.get_node("%VisionButton") as Button).visible, "istemcide görüş düğmesi yok")
	var before: int = (client[1] as Fakes.FakeMapGame).journal.entries.size()
	client_screen._on_vision_pressed()
	eq((client[1] as Fakes.FakeMapGame).journal.entries.size(), before, "istemci isteği yok sayılır")


func test_texts_present() -> void:
	for key: String in ["EVENT_PLAYER_JOINED", "EVENT_PLAYER_JOINED_SELF", "EVENT_VISION_MODE_CHANGED", "END_VISION",
			"END_VISION_HINT", "END_VISION_PENDING", Hud.VISION_DIRECTIONAL_KEY]:
		is_true(tr(key) != key, "%s metni" % key)
	eq(Hud.event_key(Game.VISION_EVENT_CHANGED), "EVENT_VISION_MODE_CHANGED")
	eq(Hud.event_key(Game.HEIST_EVENT_JOINED), "EVENT_PLAYER_JOINED")
	has(Hud.CLIENT_ONLY_EVENTS, Game.VISION_EVENT_CHANGED, "HUD sabiti Game ile aynı değer")
	eq(Game.PROTOCOL_VERSION, 11, "yeni olay türleri + oturum içi kip RPC'si: sürüm 11")
