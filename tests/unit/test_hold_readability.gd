extends TestCase
## US-023a held / rescue readability (GB-07, GB-12; GDD §9.3 PULL, §14.1): held pose and rescue stagger maths (PuppetHoldPose,
## PuppetRig), the world countdown ring + "rescued" moment on the real player scene (PlayerHoldVisual; from the replicated hold
## state only), reduced motion = static equivalents, and the HUD side (TeamMarkers): off-screen held teammate's arrow with seconds
## left, "[E] ÇEK" chip above the held teammate while the local E prompt is the PULL. Texts via tr() keys.

const SCENE := "res://entities/player/player.tscn"
const TUNING := "res://data/puppet_tuning.tres"
const Fakes := preload("res://tests/unit/test_ui_fakes.gd")
const HUD_SCENE := preload("res://ui/hud.tscn")
const DT := 1.0 / 60.0
const SCREEN := Vector2i(1280, 720)

var net: Fakes.FakeNet
var game: Fakes.FakeVisionGame
var hud: Hud
var local: Fakes.FakePlayer


## An NPC that holds a player: publishes `net_hold_peer` like StoreOwner; its visual child sits in the vision NPC group.
class FakeHolder extends Node2D:
	var net_hold_peer: int = 0

	func _init() -> void:
		var visual := Node2D.new()
		visual.add_to_group(VisionRules.NPC_VISUAL_GROUP)
		add_child(visual)


func _rig() -> PuppetRig:
	var rig := PuppetRig.new(load(TUNING) as PuppetTuning, 3)
	rig.update(DT, Vector2.ZERO, Vector2.ZERO, Vector2.DOWN, PuppetRig.Gait.WALK, false)
	return rig


func _idle(rig: PuppetRig, seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		rig.update(DT, rig.target_position, Vector2.ZERO, Vector2.DOWN, PuppetRig.Gait.WALK, false)


func _spawn(authority: int, at: Vector2) -> Player:
	var player: Player = (load(SCENE) as PackedScene).instantiate() as Player
	player.name = str(authority)
	player.set_multiplayer_authority(authority, true)
	player.position = at
	tree().root.add_child(player)
	autofree(player)
	return player


func _hold_visual(player: Player) -> PlayerHoldVisual:
	return (player.get_node("Visual") as PlayerVisual).hold_visual()


func _frames(count: int) -> void:
	for i: int in count:
		await tree().process_frame


# --- pose maths (AC1, AC2, AC4) ---

func test_held_hands_grab_toward_holder_and_flail_up() -> void:
	var hands: PackedVector2Array = PuppetHoldPose.held_hands(Vector2.DOWN, Vector2.RIGHT, 1.0, 0.0, false)
	eq(hands.size(), 2)
	is_true(hands[0].x < hands[1].x, "sıra [sol, sağ]")
	near(hands[1].x, PuppetHoldPose.GRAB_REACH, 0.01, "sağdaki tutucuya uzanan el tutulan kol")
	is_true(hands[0].y < PuppetBody.HAND_Y - 8.0, "serbest el yukarıda çırpınır: %s" % hands[0])
	var left: PackedVector2Array = PuppetHoldPose.held_hands(Vector2.DOWN, Vector2.LEFT, 1.0, 0.0, false)
	near(left[0].x, -PuppetHoldPose.GRAB_REACH, 0.01, "soldaki tutucu: sol el uzanır")
	var unknown: PackedVector2Array = PuppetHoldPose.held_hands(Vector2.RIGHT, Vector2.ZERO, 1.0, 0.0, false)
	near(unknown[1].x, PuppetHoldPose.GRAB_REACH, 0.01, "yön bilinmiyorsa bakış yönü")


func test_struggle_moves_but_reduced_motion_is_static() -> void:
	var a: PackedVector2Array = PuppetHoldPose.held_hands(Vector2.DOWN, Vector2.RIGHT, 1.0, 0.1, false)
	var b: PackedVector2Array = PuppetHoldPose.held_hands(Vector2.DOWN, Vector2.RIGHT, 1.0, 0.25, false)
	is_true(a[0].distance_to(b[0]) > 0.5, "çırpınma: serbest el oynar")
	var ra: PackedVector2Array = PuppetHoldPose.held_hands(Vector2.DOWN, Vector2.RIGHT, 1.0, 0.1, true)
	var rb: PackedVector2Array = PuppetHoldPose.held_hands(Vector2.DOWN, Vector2.RIGHT, 1.0, 0.25, true)
	eq(ra, rb, "hareket azaltmada el pozu sabit")
	var lean_a: float = PuppetHoldPose.held_lean(Vector2.DOWN, Vector2.RIGHT, 0.1, true)
	var lean_b: float = PuppetHoldPose.held_lean(Vector2.DOWN, Vector2.RIGHT, 0.25, true)
	eq(lean_a, lean_b, "hareket azaltmada eğilme sabit")
	near(lean_a, -PuppetHoldPose.HELD_LEAN, 1e-6, "tutucudan uzağa (sola) eğilir")
	near(PuppetHoldPose.held_lean(Vector2.DOWN, Vector2.LEFT, 0.0, false), PuppetHoldPose.HELD_LEAN, 1e-6, "sola tutucu: sağa")


func test_stagger_is_short_and_decays() -> void:
	is_true(PuppetHoldPose.STAGGER_SEC <= 0.4, "sendeleme ≤ 0,4 sn (AC2)")
	var peak: float = 0.0
	var t: float = 0.0
	while t < PuppetHoldPose.STAGGER_SEC:
		peak = maxf(peak, absf(PuppetHoldPose.stagger_lean(t, 1.0, false)))
		t += 0.01
	is_true(peak > 0.1, "görünür sendeleme: %f" % peak)
	eq(PuppetHoldPose.stagger_lean(PuppetHoldPose.STAGGER_SEC, 1.0, false), 0.0, "süre sonunda biter")
	eq(PuppetHoldPose.stagger_lean(-1.0, 1.0, false), 0.0, "başlamamışsa yok")
	eq(PuppetHoldPose.stagger_lean(0.1, 1.0, true), 0.0, "hareket azaltmada sendeleme yok")


func test_ring_and_rescued_timing() -> void:
	near(PuppetHoldPose.ring_fraction(6.0, 6.0), 1.0, 1e-6)
	near(PuppetHoldPose.ring_fraction(1.5, 6.0), 0.25, 1e-6)
	eq(PuppetHoldPose.ring_fraction(1.0, 0.0), 0.0, "pencere bilinmiyorsa boş")
	eq(PuppetHoldPose.ring_digit(6.0), 6)
	eq(PuppetHoldPose.ring_digit(5.01), 6, "yukarı yuvarlar (6…1)")
	eq(PuppetHoldPose.ring_digit(0.0), 0, "süre dolunca 0")
	is_true(PuppetHoldPose.ring_pulse(4.99, false) > 1.1, "saniye dönünce nabız")
	near(PuppetHoldPose.ring_pulse(4.5, false), 1.0, 1e-6, "saniye ortasında nabız yok")
	eq(PuppetHoldPose.ring_pulse(4.99, true), 1.0, "hareket azaltmada nabız yok")
	eq(PuppetHoldPose.rescued_alpha(0.1), 1.0)
	is_true(PuppetHoldPose.rescued_alpha(PuppetHoldPose.RESCUED_SEC - 0.1) < 0.5, "sonda solar")
	eq(PuppetHoldPose.rescued_alpha(PuppetHoldPose.RESCUED_SEC), 0.0)
	near(PuppetHoldPose.rescued_scale(0.0, false), 0.0, 1e-6, "sıçrayarak açılır")
	eq(PuppetHoldPose.rescued_scale(0.0, true), 1.0, "hareket azaltmada sıçrama yok")
	eq(PuppetHoldPose.rescued_rise(0.5, true), 0.0, "hareket azaltmada yükselmez")
	is_true(PuppetHoldPose.rescued_rise(0.5, false) > 0.0)


func test_rig_held_pose_and_stagger() -> void:
	var rig: PuppetRig = _rig()
	_idle(rig, 1.0)
	var free_squash: float = rig.squash_y()
	rig.set_held(true, Vector2.RIGHT)
	is_true(rig.held)
	eq(rig.hand_offsets(), PuppetHoldPose.held_hands(rig.face_direction(), Vector2.RIGHT, rig.width, rig.clock, false),
		"tutulunca eller tutulma pozunda")
	_idle(rig, 1.0)
	is_true(rig.squash_y() < free_squash - 0.04, "kambur (sıkışmış) gövde: %f < %f" % [rig.squash_y(), free_squash])
	near(rig.body_transform(false).get_rotation(), rig.lean.x + rig.pose_lean(), 1e-4, "eğilme gövde dönüşümünde")
	rig.set_held(false)
	rig.stagger()
	is_true(rig.is_staggering())
	is_true(rig.hop > 0.0 or rig.hop_velocity > 0.0, "kurtulunca küçük sıçrama")
	near(rig.stagger_side, -1.0, 1e-6, "tutucudan uzağa sendeler")
	_idle(rig, PuppetHoldPose.STAGGER_SEC + 0.05)
	is_false(rig.is_staggering(), "≤ 0,4 sn'de biter")
	eq(rig.pose_lean(), 0.0)


func test_rig_reduced_motion_stagger_is_static() -> void:
	var rig: PuppetRig = _rig()
	rig.reduced_motion = true
	rig.set_held(true, Vector2.RIGHT)
	_idle(rig, 0.5)
	var lean_a: float = rig.pose_lean()
	_idle(rig, 0.13)
	eq(rig.pose_lean(), lean_a, "tutulma pozu sabit (çırpınma yok)")
	rig.set_held(false)
	rig.stagger()
	eq(rig.hop_velocity, 0.0, "sıçrama yok")
	_idle(rig, 0.1)
	eq(rig.pose_lean(), 0.0, "sendeleme eğilmesi yok")


# --- world ring and rescued moment on the real player scene (AC1, AC2, AC4) ---

func test_ring_counts_down_from_replicated_state() -> void:
	var player: Player = _spawn(1, Vector2(100, 100))
	var holder := FakeHolder.new()
	holder.position = Vector2(140, 100)
	tree().root.add_child(holder)
	autofree(holder)
	await _frames(2)
	var hold: PlayerHoldVisual = _hold_visual(player)
	if not is_true(hold != null, "PlayerVisual tutulma katmanını kurar"):
		return
	is_false(hold.is_showing_ring(), "serbestken halka yok")
	eq(hold.ring_digit(), -1)
	is_true(player.host_hold(6.0), "çevrimdışı host tutar")
	holder.net_hold_peer = 1
	await _frames(2)
	is_true(hold.is_showing_ring(), "tutulunca halka")
	eq(hold.ring_digit(), 6, "6'dan sayar")
	near(hold.ring_fraction(), 1.0, 0.05)
	var puppet: Puppet = (player.get_node("Visual") as PlayerVisual).puppet()
	is_true(puppet.is_held_pose(), "kukla tutulma pozunda")
	near(hold.holder_direction(), Vector2.RIGHT, 0.001, "tutucu yönü replike net_hold_peer'dan")
	near(puppet.rig().held_toward, Vector2.RIGHT, 0.001, "kukla tutucuya döner")
	# Fixed anchor above the name label (GDD §14.1 rule 2), >= 22 px on screen.
	var label: Label = player.get_node("Visual/NameLabel") as Label
	is_true(hold.ring_center().y + PlayerHoldVisual.RING_RADIUS < label.position.y, "halka ad etiketinin üstünde")
	is_true(PlayerHoldVisual.RING_RADIUS * 2.0 * player.tuning.camera_zoom >= 22.0, "halka ≥ 22 px")
	var anchor: Vector2 = hold.ring_center()
	near(TeamMarkers.RESCUE_ANCHOR.y, anchor.y, 0.01, "ÇEK çipi halkayla aynı yükseklikte (ui kopyası)")
	near(TeamMarkers.RESCUE_ANCHOR.x, anchor.x + PlayerHoldVisual.RING_RADIUS + PlayerHoldVisual.RING_BACK + 6.0, 0.01,
		"çip halkanın sağında")
	for i: int in 70:
		await tree().physics_frame
	await _frames(1)
	is_true(hold.ring_digit() <= 5, "geri sayar: %d" % hold.ring_digit())
	is_true(hold.ring_fraction() < 0.9)
	eq(hold.ring_center(), anchor, "halka animasyondan bağımsız")


func test_rescue_shows_moment_and_stagger_but_catch_does_not() -> void:
	var player: Player = _spawn(1, Vector2.ZERO)
	await _frames(2)
	var hold: PlayerHoldVisual = _hold_visual(player)
	var puppet: Puppet = (player.get_node("Visual") as PlayerVisual).puppet()
	player.host_hold(6.0)
	await _frames(2)
	is_true(player.host_release(), "ÇEK sonucu serbest")
	await _frames(1)
	is_false(hold.is_showing_ring(), "kurtulunca halka kalkar")
	is_true(hold.is_showing_rescued(), "Kurtarıldı anı")
	eq(hold.rescues, 1)
	is_true(puppet.is_staggering(), "sendeleme başlar")
	is_false(puppet.is_held_pose())
	ne(tr(PlayerHoldVisual.RESCUED_KEY), String(PlayerHoldVisual.RESCUED_KEY), "metin tr() anahtarından")
	await tree().create_timer(PuppetHoldPose.RESCUED_SEC + 0.15).timeout
	is_false(hold.is_showing_rescued(), "an kısa sürer")
	is_false(puppet.is_staggering())
	player.host_hold(3.0)
	await _frames(2)
	player.host_catch(&"owner")
	await _frames(2)
	is_false(hold.is_showing_ring())
	is_false(hold.is_showing_rescued(), "yakalanmada kurtarılma anı yok")
	eq(hold.rescues, 1)


func test_reduced_motion_keeps_static_ring_and_text() -> void:
	Puppet.set_reduced_motion(true)
	var player: Player = _spawn(1, Vector2.ZERO)
	await _frames(2)
	var hold: PlayerHoldVisual = _hold_visual(player)
	var puppet: Puppet = (player.get_node("Visual") as PlayerVisual).puppet()
	player.host_hold(6.0)
	await _frames(3)
	is_true(hold.is_showing_ring(), "halka statik olarak kalır")
	is_true(puppet.is_held_pose(), "statik tutulma pozu")
	player.host_release()
	await _frames(2)
	is_true(hold.is_showing_rescued(), "metin kalır")
	eq(puppet.rig().hop_velocity, 0.0, "sıçrama yok")
	near(puppet.rig().pose_lean(), 0.0, 1e-6, "sendeleme eğilmesi yok")
	Puppet.set_reduced_motion(false)
	await _frames(2)


# --- HUD side: edge arrow + seconds, "[E] ÇEK" chip (AC2, AC3) ---

func _open_hud(positions: Dictionary) -> void:
	var pair: Array = Fakes.make_pair(self, true)
	net = pair[0]
	game = pair[1] as Fakes.FakeVisionGame
	net.my_peer_id = 1
	game.roster = {1: {"name": "Ada", "slot": 0}, 2: {"name": "Bo", "slot": 1}, 3: {"name": "Cem", "slot": 2}}
	game.positions = positions
	var viewport: SubViewport = autofree(SubViewport.new()) as SubViewport
	viewport.size = SCREEN
	tree().root.add_child(viewport)
	hud = HUD_SCENE.instantiate() as Hud
	hud.net = net
	hud.game = game
	hud.menu_override = func(_k: StringName) -> void: pass
	hud.warning_override = func(_k: String) -> void: pass
	viewport.add_child(hud)
	local = autofree(Fakes.FakePlayer.new()) as Fakes.FakePlayer
	game.local_player_changed.emit(local)
	await tree().process_frame
	_markers().world_to_screen = func(p: Vector2) -> Vector2: return p


func _markers() -> TeamMarkers:
	return hud.get_node("%TeamMarkers") as TeamMarkers


func _of(peer: int, kind: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in _markers().markers():
		if int(m["peer"]) == peer and m["kind"] == kind:
			out.append(m)
	return out


func test_offscreen_held_teammate_arrow_carries_seconds() -> void:
	await _open_hud({1: Vector2(640, 360), 2: Vector2(700, 360), 3: Vector2(2000, 360)})
	var layer: TeamMarkers = _markers()
	is_true(layer.team_status == hud.team_status, "HUD ekip durumunu işaret katmanına verir")
	layer.refresh()
	var arrow: Array[Dictionary] = _of(3, &"arrow")
	if eq(arrow.size(), 1):
		is_false(bool(arrow[0]["held"]), "serbest arkadaşın okunda sayaç yok")
	game.session_event.emit(&"player_held", {"peer": 3, "window": 6.0})
	layer.refresh()
	arrow = _of(3, &"arrow")
	if eq(arrow.size(), 1, "tutulan ekran dışı arkadaşa ok"):
		is_true(bool(arrow[0]["held"]))
		eq(arrow[0]["seconds"], 6, "kalan saniye")
		near(float(arrow[0]["progress"]), 1.0, 1e-6)
	hud.team_status.advance(2.5)
	layer.refresh()
	eq(_of(3, &"arrow")[0]["seconds"], 4)
	near(float(_of(3, &"arrow")[0]["progress"]), 3.5 / 6.0, 1e-4, "halka payı")
	is_true(TeamMarkers.HELD_DISC_RADIUS * 2.0 >= 22.0, "sayaç diski ≥ 22 px")
	eq(_of(2, &"rescue").size(), 0, "istem yokken ÇEK çipi yok")
	game.session_event.emit(&"player_rescued", {"peer": 3, "by": 1})
	layer.refresh()
	is_false(bool(_of(3, &"arrow")[0]["held"]), "kurtulunca sayaç kalkar")
	await tree().process_frame  # draws without error


func test_rescue_chip_above_held_teammate_in_range() -> void:
	await _open_hud({1: Vector2(640, 360), 2: Vector2(668, 360), 3: Vector2(600, 500)})
	var layer: TeamMarkers = _markers()
	game.session_event.emit(&"player_held", {"peer": 2, "window": 6.0})
	game.session_event.emit(&"player_held", {"peer": 3, "window": 6.0})
	local.interaction_target_changed.emit(Hud.RESCUE_ACTION_KEY)
	is_true(layer.rescue_prompt, "E istemi ÇEK iken")
	layer.refresh()
	var chip: Array[Dictionary] = _of(2, &"rescue")
	if eq(chip.size(), 1, "en yakın tutulan arkadaşın üstünde ÇEK çipi"):
		eq(chip[0]["pos"], Vector2(668, 360) + TeamMarkers.RESCUE_ANCHOR, "dünya bağlantısı, halkanın yanı")
		var text: String = str(chip[0]["text"])
		is_true(text.contains(tr("HUD_RESCUE_PROMPT")), "metin tr() anahtarından: %s" % text)
		is_true(text.contains(UiInput.action_hint(&"interact")), "tuş adı (E) istem düzeniyle: %s" % text)
		eq(text, TeamMarkers.rescue_text())
	eq(_of(3, &"rescue").size(), 0, "tek çip (en yakın)")
	await tree().process_frame  # draws without error
	local.interaction_target_changed.emit("")
	is_false(layer.rescue_prompt)
	layer.refresh()
	eq(_of(2, &"rescue").size(), 0, "menzil dışında çip kalkar")
	local.interaction_target_changed.emit("INTERACT_REGISTER")
	layer.refresh()
	eq(_of(2, &"rescue").size(), 0, "başka hedefte çip yok")


func test_rescue_key_mirrors_player_status() -> void:
	eq(Hud.RESCUE_ACTION_KEY, PlayerStatus.RESCUE_KEY, "HUD kopyası PlayerStatus.RESCUE_KEY ile aynı")
	ne(tr("HUD_RESCUE_PROMPT"), "HUD_RESCUE_PROMPT")


func test_team_status_progress() -> void:
	var status := TeamStatus.new()
	eq(status.progress(2), -1.0, "tutulmamış")
	status.apply_status(2, TeamStatus.STATUS_HELD, -1.0)
	eq(status.progress(2), -1.0, "pencere bilinmiyor")
	status.apply_event(&"player_held", {"peer": 2, "window": 4.0})
	near(status.progress(2), 1.0, 1e-6, "olay pencereyi doldurur")
	status.advance(1.0)
	near(status.progress(2), 0.75, 1e-6)
	status.apply_event(&"player_caught", {"peer": 2, "by": &"owner"})
	eq(status.progress(2), -1.0)


# --- held / rescued notices (US-023a Fable condition) ---

func _toast_texts() -> PackedStringArray:
	var out: PackedStringArray = []
	for panel: Node in hud.get_node("%Toasts").get_children():
		if panel.is_queued_for_deletion():
			continue
		out.append((panel.get_child(0) as Label).text)
	return out


func test_held_notice_ends_with_the_hold() -> void:
	await _open_hud({1: Vector2(640, 360), 2: Vector2(668, 360), 3: Vector2(600, 500)})
	eq(Hud.toast_seconds(&"player_held", {"peer": 2, "window": 6.0}), 6.0, "tutuldu bildirimi en çok pencere kadar")
	eq(Hud.toast_seconds(&"player_held", {"peer": 2, "window": 3.0}), 3.0, "ikinci tutma 3 sn")
	is_true(Hud.toast_seconds(&"player_rescued", {"peer": 2, "by": 1}) <= 2.0, "kurtarıldı bildirimi ≤ 2 sn")
	game.session_event.emit(&"player_held", {"peer": 2, "window": 6.0})
	is_true(hud.has_held_toast(2))
	eq(_toast_texts().size(), 1)
	game.session_event.emit(&"player_rescued", {"peer": 2, "by": 1})
	is_false(hud.has_held_toast(2), "kurtarılınca tutuldu bildirimi anında kalkar")
	var texts: PackedStringArray = _toast_texts()
	if eq(texts.size(), 1, "yalnız kurtarıldı bildirimi"):
		eq(texts[0], hud.event_text(&"player_rescued", {"peer": 2, "by": 1}))
	hud.advance(Hud.RESCUED_TOAST_SECONDS + 0.05)
	eq(_toast_texts().size(), 0, "kurtarıldı bildirimi 2 sn'de gider")
	game.session_event.emit(&"player_held", {"peer": 3, "window": 3.0})
	game.session_event.emit(&"player_caught", {"peer": 3, "by": &"owner"})
	is_false(hud.has_held_toast(3), "yakalanınca da kalkar")
	is_false(_toast_texts().has(hud.event_text(&"player_held", {"peer": 3, "window": 3.0})))
	game.session_event.emit(&"player_held", {"peer": 2, "window": 3.0})
	hud.advance(3.05)
	is_false(hud.has_held_toast(2), "en çok pencere kadar kalır")
	game.session_event.emit(&"player_held", {"peer": 1, "window": 6.0})
	is_true(hud.has_held_toast(1), "kendi tutulma bildirimi")
	local.status_changed.emit(TeamStatus.STATUS_FREE)
	is_false(hud.has_held_toast(1), "yerel durum olaydan önce gelse de kalkar")
