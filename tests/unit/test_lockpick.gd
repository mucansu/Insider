extends TestCase
## US-060 (KR-050 hızlı dal): lock-pick mini game. Rules (LockpickRules / LockpickRun, node-free), tuning (data/lock_tuning.tres), the
## door's lock state + host validation (offline = host, single process), the prompt text and the gauge view. No network scenario here
## (hızlı kip): the report path is `Door.host_pick`, the same body the RPC calls.

const DOOR_SCENE := "res://entities/props/door.tscn"
const DOOR_POS := Vector2(368, 464)
const DT := 1.0 / 60.0


## Fake interaction actor (S7: group + interaction_position).
class FakeActor:
	extends Node2D

	func interaction_position() -> Vector2:
		return global_position



func _door(door_name: String, locked_run: bool) -> Door:
	LockpickRules.active = locked_run
	var door: Door = (load(DOOR_SCENE) as PackedScene).instantiate() as Door
	door.name = door_name
	door.position = DOOR_POS
	tree().root.add_child(door)
	autofree(door)
	LockpickRules.active = false
	return door


func _holder(door: Door) -> Interactable:
	var actor := FakeActor.new()
	actor.set_multiplayer_authority(1)
	actor.position = DOOR_POS + Vector2(0, 30)
	actor.add_to_group(Interactable.ACTOR_GROUP)
	tree().root.add_child(actor)
	autofree(actor)
	var item: Interactable = door.get_node("Interactable") as Interactable
	item.request_start(1)
	door.track_lock_holder()  # the physics step would notice the grab (starts the host's report clock)
	return item


# --- rules ---

func test_needle_is_a_triangle_wave() -> void:
	near(LockpickRules.needle_at(0.0), 0.0, 0.0001)
	near(LockpickRules.needle_at(0.25), 0.5, 0.0001)
	near(LockpickRules.needle_at(0.5), 1.0, 0.0001)
	near(LockpickRules.needle_at(0.75), 0.5, 0.0001)
	near(LockpickRules.needle_at(1.25), 0.5, 0.0001, "ikinci tur aynı")
	is_true(LockpickRules.in_zone(0.5, 0.55, 0.2), "bölge içi")
	is_false(LockpickRules.in_zone(0.3, 0.55, 0.2), "bölge dışı")
	near(LockpickRules.effective_speed(1.0, true, 0.6), 0.6, 0.0001, "azaltılmış hareket: iğne yavaş")
	near(LockpickRules.effective_speed(1.0, false, 0.6), 1.0, 0.0001)


func test_hit_seats_pin_and_miss_resets_with_lockout() -> void:
	var run := LockpickRun.new(3, 0.26, 0.9, 0.4, 7)
	# Move the needle into the sweet spot (phase from the centre: needle = 2 * phase on the first half cycle).
	run.phase = run.center * 0.5
	is_true(run.in_zone(), "iğne bölgede")
	eq(run.press(), LockpickRun.Event.HIT)
	eq(run.seated, 1)
	near(run.phase, 0.0, 0.0001, "yeni pimde iğne başa")
	# A miss: needle at the start, the spot is always >= CENTER_MIN - width/2 away.
	eq(run.press(), LockpickRun.Event.MISS)
	eq(run.seated, 1, "ıskalamada oturmuş pim kalır")
	eq(run.misses, 1)
	is_true(run.locked_out(), "0,4 sn bekleme")
	eq(run.press(), LockpickRun.Event.NONE, "beklemede basış yok")
	for i: int in 25:
		run.step(DT)
	is_false(run.locked_out(), "bekleme bitti (25/60 sn)")


func test_auto_player_opens_in_a_few_seconds_and_mashing_is_slower() -> void:
	var run := LockpickRun.new(3, 0.26, 0.9, 0.4, 11)
	var t: float = 0.0
	while not run.done() and t < 30.0:
		run.step(DT)
		t += DT
		if run.auto_wants_press(0.2, 0.3):
			run.press()
	is_true(run.done(), "3 pim oturdu")
	is_true(t < 10.0, "otomatik oyuncu 10 sn'den önce (%.1f)" % t)
	eq(run.misses, 0, "iyi oyuncu ıskalamaz")
	# A button masher (presses every 0.5 s whatever the needle does) is slower than a good player.
	var mash := LockpickRun.new(3, 0.26, 0.9, 0.4, 11)
	var t2: float = 0.0
	var acc: float = 0.0
	while not mash.done() and t2 < 60.0:
		mash.step(DT)
		t2 += DT
		acc += DT
		if acc >= 0.5:
			acc = 0.0
			mash.press()
	is_true(mash.misses > 0 and t2 > t, "rastgele basan yavaş açar (%.1f > %.1f sn, %d ıska)" % [t2, t, mash.misses])


func test_check_report_order_pacing_and_holder() -> void:
	var ok: LockpickRules.Result = LockpickRules.Result.OK
	eq(LockpickRules.check_report(0, 3, true, 1, 0.5, 0.08, true, true), ok)
	eq(LockpickRules.check_report(1, 3, false, 1, 0.5, 0.08, true, true), ok, "ıska: pin sayısı değişmez")
	eq(LockpickRules.check_report(0, 3, true, 2, 0.5, 0.08, true, true), LockpickRules.Result.BAD_ORDER, "pim atlanamaz")
	eq(LockpickRules.check_report(0, 3, true, 1, 0.01, 0.08, true, true), LockpickRules.Result.TOO_FAST, "RPC yağmuru reddedilir")
	eq(LockpickRules.check_report(0, 3, true, 1, 0.5, 0.08, false, true), LockpickRules.Result.NOT_HOLDER)
	eq(LockpickRules.check_report(0, 3, true, 1, 0.5, 0.08, true, false), LockpickRules.Result.NOT_LOCKED)
	eq(LockpickRules.check_report(3, 3, true, 4, 0.5, 0.08, true, true), LockpickRules.Result.BAD_ORDER, "fazla pim")


# --- tuning ---

func test_tuning_tiers_get_harder_and_back_door_is_tier_one() -> void:
	var tuning: LockTuning = LockTuning.load_default()
	eq(tuning.tier_of("BackDoor"), 1)
	eq(tuning.tier_of("FrontDoor"), 0, "listede olmayan kapı kilitsiz")
	near(tuning.auto_open_sec, 10.0, 0.001, "yavaş otomatik açılış 10 sn")
	is_true(tuning.width_for(1) > tuning.width_for(2) and tuning.width_for(2) > tuning.width_for(3), "kademe ilerledikçe bölge daralır")
	is_true(tuning.speed_for(1) < tuning.speed_for(2) and tuning.speed_for(2) < tuning.speed_for(3), "iğne hızlanır")
	eq(tuning.pins_for(1), 3)
	eq(tuning.pins_for(9), tuning.pins_for(3), "son kademe tekrarlanır")
	near(NoiseProfile.load_default().radius_for(NoiseProfile.KIND_LOCKPICK), 90.0, 0.001, "ıska gürültüsü ~90 px")


# --- door ---

func test_bot_and_unit_path_keeps_the_plain_instant_door() -> void:
	var door: Door = _door("BackDoor", false)
	is_false(door.locked, "etkin değilken kilitsiz (bot/senaryo yolu)")
	near((door.get_node("Interactable") as Interactable).hold_time, 0.0, 0.001, "eski anlık açılış")
	eq((door.get_node("Interactable") as Interactable).action_key, "INTERACT_DOOR_OPEN")


func test_locked_back_door_prompt_hold_and_mini_game_open() -> void:
	var door: Door = _door("BackDoor", true)
	var item: Interactable = door.get_node("Interactable") as Interactable
	is_true(door.locked, "arka kapı kilitli")
	eq(item.action_key, LockpickRules.PROMPT_KEY, "HUD ipucu kilit metni")
	near(item.hold_time, 10.0, 0.001, "mini oyunsuz yavaş açılış")
	is_true(door.get_node_or_null("LockGauge") != null, "gösterge görünümü var")
	_holder(door)
	eq(item.busy_by, 1)
	var t: float = Door.clock_sec() + 1.0  # report times on the host clock, spaced like a player would
	eq(door.host_pick(1, true, 1, t), LockpickRules.Result.OK)
	eq(door.pins, 1, "oturan pim sayısı")
	eq(door.host_pick(1, true, 3, t + 1.0), LockpickRules.Result.BAD_ORDER, "pim atlayan rapor reddedilir")
	eq(door.host_pick(1, true, 2, t + 0.01), LockpickRules.Result.TOO_FAST)
	eq(door.host_pick(2, true, 2, t + 1.0), LockpickRules.Result.NOT_HOLDER, "kilidi tutmayan raporlayamaz")
	eq(door.host_pick(1, false, 1, t + 1.0), LockpickRules.Result.OK, "ıska")
	eq(door.dump_state()["lock"]["misses"], 1)
	is_false(door.is_open, "henüz açık değil")
	eq(door.host_pick(1, true, 2, t + 2.0), LockpickRules.Result.OK)
	eq(door.host_pick(1, true, 3, t + 3.0), LockpickRules.Result.OK)
	is_true(door.is_open, "3 pim = kapı açıldı")
	is_false(door.locked, "kilit kalktı")
	eq(item.busy_by, 0)
	near(item.hold_time, 0.0, 0.001, "kilit açılınca düz kapı")
	eq(item.action_key, "INTERACT_DOOR_CLOSE")


func test_slow_hold_opens_without_the_mini_game_and_release_resets_pins() -> void:
	var door: Door = _door("BackDoor", true)
	var item: Interactable = _holder(door)
	eq(door.host_pick(1, true, 1, Door.clock_sec() + 1.0), LockpickRules.Result.OK)
	eq(door.pins, 1)
	item.host_cancel(1, 1)
	eq(door.pins, 0, "bırakınca pimler sıfırlanır")
	is_true(door.locked, "yarıda kalan kilit açılmaz")
	item = _holder(door)
	for i: int in roundi(10.0 / DT) + 2:
		item.step(DT)
	is_true(door.is_open, "hiçbir şeye basmadan 10 sn sonra açılır")
	is_false(door.locked)


func test_npc_passes_a_locked_door() -> void:
	var door: Door = _door("BackDoor", true)
	var item: Interactable = door.get_node("Interactable") as Interactable
	is_true(item.host_use_by_npc(DOOR_POS + Vector2(0, 20)), "sahip/komşu kilitli arka kapıyı açar (anahtarı var)")
	is_true(door.is_open)
	is_true(door.locked, "NPC kilidi kaldırmaz")


func test_unlisted_door_is_never_locked() -> void:
	var door: Door = _door("FrontDoor", true)
	is_false(door.locked)
	is_true(door.get_node_or_null("LockGauge") == null, "kilitsiz kapıda gösterge yok")


# --- UI / view ---

func test_prompt_text_names_both_keys() -> void:
	var previous: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")
	var text: String = TranslationServer.translate(LockpickRules.PROMPT_KEY)
	TranslationServer.set_locale(previous)
	ne(text, LockpickRules.PROMPT_KEY, "çeviri var")
	is_true(text.contains("[Q]"), "ipucu Q tuşunu söyler")
	is_true(text.to_lower().contains("basılı tut"), "ipucu basılı tutmayı söyler")


func test_gauge_is_hidden_until_someone_picks_and_draws() -> void:
	var door: Door = _door("BackDoor", true)
	var gauge: LockpickGauge = door.get_node("LockGauge") as LockpickGauge
	gauge.refresh(DT)
	is_false(gauge.visible, "kimse tutmuyorken görünmez")
	_holder(door)
	gauge.step(DT)
	gauge.refresh(DT)
	is_true(gauge.visible, "tutarken yerel oyuncunun üstünde görünür")
	is_true(gauge.has_run(), "yerel oyuncu için mini oyun koşusu")
	near(gauge.global_position.y, DOOR_POS.y + 30.0 + LockpickGauge.OFFSET.y, 0.01, "oyuncunun üstünde")
