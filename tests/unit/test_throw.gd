extends TestCase
## US-056 bottle throw: ThrowRules math (aim distance, clamp, range check, flight time, arc, NPC hit, seen rule), the tuning file,
## the throwable products and the input action.


func _t() -> ThrowTuning:
	return ThrowTuning.load_default()


func test_tuning_file_values() -> void:
	var t: ThrowTuning = _t()
	if not is_true(t != null, "data/throw_tuning.tres yüklenmeli"):
		return
	eq(t.min_range, 96.0, "min menzil")
	eq(t.max_range, 320.0, "max menzil")
	is_true(t.flight_min_sec >= 0.45 and t.flight_max_sec <= 0.6, "uçuş 0,45-0,6 sn")
	eq(t.noise_px, 220.0, "kırılma gürültüsü")
	eq(t.seen_suspicion, 40.0, "görülen atış şüphesi")
	eq(t.hit_radius, 20.0, "isabet yarıçapı")
	has(StoreToolsTuning.DISTRACTION_KINDS, t.noise_kind, "kırılma türü sahibin dikkat dağıtma türlerinden")


func test_aim_distance_cursor_and_hold() -> void:
	eq(ThrowRules.aim_distance(96.0, 320.0, 200.0, 0.0, 0.9, true), 200.0, "imleç uzaklığı")
	eq(ThrowRules.aim_distance(96.0, 320.0, 20.0, 0.0, 0.9, true), 96.0, "yakın imleç min'e")
	eq(ThrowRules.aim_distance(96.0, 320.0, 900.0, 0.0, 0.9, true), 320.0, "uzak imleç max'a")
	eq(ThrowRules.aim_distance(96.0, 320.0, 0.0, 0.0, 0.9, false), 96.0, "basılı tutma 0 sn = min")
	near(ThrowRules.aim_distance(96.0, 320.0, 0.0, 0.45, 0.9, false), 208.0, 0.01, "yarı süre = orta")
	eq(ThrowRules.aim_distance(96.0, 320.0, 0.0, 5.0, 0.9, false), 320.0, "uzun basılı = max")


func test_clamp_and_range_check() -> void:
	var o := Vector2(100, 100)
	near(ThrowRules.clamp_target(o, Vector2(600, 100), 96.0, 320.0), Vector2(420, 100), 0.01, "uzak hedef max'a kısılır")
	near(ThrowRules.clamp_target(o, Vector2(110, 100), 96.0, 320.0), Vector2(196, 100), 0.01, "yakın hedef min'e itilir")
	is_true(ThrowRules.within_range(o, Vector2(460, 100), 320.0, 48.0), "max + tolerans içinde kabul (S2)")
	is_false(ThrowRules.within_range(o, Vector2(470, 100), 320.0, 48.0), "tolerans dışı red")
	is_false(ThrowRules.within_range(Vector2.INF, Vector2(0, 0), 320.0, 48.0), "bilinmeyen konum red")


func test_flight_time() -> void:
	eq(ThrowRules.flight_sec(96.0, 96.0, 320.0, 0.45, 0.6), 0.45, "kısa atış")
	eq(ThrowRules.flight_sec(320.0, 96.0, 320.0, 0.45, 0.6), 0.6, "uzun atış")
	near(ThrowRules.flight_sec(208.0, 96.0, 320.0, 0.45, 0.6), 0.525, 0.001, "orta")
	eq(ThrowRules.flight_sec(20.0, 96.0, 320.0, 0.45, 0.6), 0.45, "duvar kesti: min süre")


func test_arc_shape() -> void:
	eq(ThrowRules.arc_height(0.0, 48.0), 0.0, "başta yer")
	eq(ThrowRules.arc_height(1.0, 48.0), 0.0, "sonda yer")
	eq(ThrowRules.arc_height(0.5, 48.0), 48.0, "ortada tepe")
	near(ThrowRules.arc_point(Vector2.ZERO, Vector2(200, 0), 0.5, 48.0), Vector2(100, -48), 0.01, "çizim noktası yukarıda")
	eq(ThrowRules.arc_peak(160.0, 320.0, 48.0), 24.0, "tepe mesafeyle ölçeklenir")


func test_npc_hit_nearest_within_radius() -> void:
	var spots: Array[Vector2] = [Vector2(0, 0), Vector2(50, 0), Vector2(15, 0)]
	eq(ThrowRules.hit_index(Vector2(12, 0), spots, 20.0), 2, "en yakın NPC")
	eq(ThrowRules.hit_index(Vector2(30, 30), spots, 20.0), -1, "20 px dışı isabet yok")
	eq(ThrowRules.hit_index(Vector2(70, 0), spots, 20.0), 1, "tam 20 px isabet")


func test_seen_rule() -> void:
	eq(ThrowRules.seen_suspicion(true, 40.0), 40.0, "görüldü: +40")
	eq(ThrowRules.seen_suspicion(false, 40.0), 0.0, "görülmeden at: 0")


func test_throwable_products_and_input() -> void:
	is_true(ShopProduct.of(&"cola").throwable, "kola fırlatılabilir")
	var bottle: ShopProduct = ShopProduct.of(ThrowableBottle.PRODUCT)
	if is_true(bottle != null, "boş şişe ürünü"):
		is_true(bottle.throwable, "boş şişe fırlatılabilir")
		eq(bottle.price, 0, "boş şişe ücretsiz")
		ne(tr(bottle.take_key), bottle.take_key, "al metni çevrilmiş")
	is_false(ShopProduct.of(&"water").throwable, "damacana fırlatılmaz")
	is_true(InputMap.has_action(PlayerThrow.THROW_ACTION), "throw eylemi")
	ne(tr("HINT_THROW"), "HINT_THROW", "ipucu metni")


# --- host flow in store_a (single process = host, fixed step) ---

const DT := 1.0 / 60.0
const COUNTER_FRONT := Vector2(528, 336)
const SEEN_LANDING := Vector2(400, 380)
## Behind the owner (ClerkSpot faces west) and a clear floor row toward the sales floor (store_a row 13).
const BEHIND_OWNER := Vector2(656, 432)
const UNSEEN_LANDING := Vector2(420, 432)


func _throw_of(p: Player) -> PlayerThrow:
	var t: PlayerThrow = p.get_node(^"Status/Throw") as PlayerThrow
	t.set_physics_process(false)
	return t


func test_host_throw_validates_and_seen_throw_costs_forty() -> void:
	var stage := NpcStage.new(self)
	await stage.enter()
	var o: StoreOwner = stage.owner()
	var p: Player = stage.player(2, COUNTER_FRONT)
	var thrower: PlayerThrow = _throw_of(p)
	stage.run(1.0)
	is_false(thrower.host_throw(2, SEEN_LANDING), "elde şişe yokken red")
	p.hand().host_give(&"cola")
	is_false(thrower.host_throw(3, SEEN_LANDING), "başka gönderen red (S2)")
	is_false(thrower.host_throw(2, COUNTER_FRONT + Vector2(600, 0)), "menzil dışı red")
	var before: float = o.suspicion().value_of(2)
	if not is_true(thrower.host_throw(2, SEEN_LANDING), "geçerli atış"):
		stage.leave()
		return
	is_false(p.hand().is_holding(), "şişe elden çıktı")
	eq(thrower.in_flight(), 1, "havada")
	near(o.suspicion().value_of(2) - before, 40.0, 0.5, "sahip atışı gördü: +40")
	stage.leave()


func test_unseen_throw_breaks_into_owner_listen_for_five_seconds() -> void:
	var stage := NpcStage.new(self)
	await stage.enter()
	var o: StoreOwner = stage.owner()
	var p: Player = stage.player(2, BEHIND_OWNER)
	var thrower: PlayerThrow = _throw_of(p)
	stage.run(1.0)
	p.hand().host_give(&"cola")
	var before: float = o.suspicion().value_of(2)
	var landed: Array = []
	thrower.landed.connect(func(peer: int, at: Vector2, _hit: Node) -> void: landed.append([peer, at]))
	if not is_true(thrower.host_throw(2, UNSEEN_LANDING), "geçerli atış"):
		stage.leave()
		return
	near(o.suspicion().value_of(2), before, 0.5, "görülmeden at: şüphe yok")
	var t: Array[float] = [0.0]
	var listen_at: Array[float] = [-1.0]
	var listen_end: Array[float] = [-1.0]
	var away: Array[float] = [0.0]
	var clerk: Vector2 = stage.marker(&"ClerkSpot")
	stage.run(12.0, func() -> void:
		t[0] += DT
		thrower.host_step(DT)
		var listening: bool = o.agenda().current_interrupt() == Agenda.Interrupt.LISTEN
		if listening and listen_at[0] < 0.0:
			listen_at[0] = t[0]
		if not listening and listen_at[0] >= 0.0 and listen_end[0] < 0.0:
			listen_end[0] = t[0]
		if o.global_position.distance_to(clerk) > 32.0:
			away[0] += DT)
	eq(landed.size(), 1, "bir kez kırıldı")
	is_true(listen_at[0] >= 0.45 and listen_at[0] <= 1.5, "kırılınca DİNLE (%.2f sn)" % listen_at[0])
	var busy: float = (listen_end[0] if listen_end[0] > 0.0 else t[0]) - listen_at[0]
	is_true(busy >= 5.0, "sahip ≥ 5 sn meşgul (%.2f sn)" % busy)
	print("US-056 ölçüm: DİNLE %.2f sn'de, DİNLE süresi %.2f sn, kasadan uzakta %.2f sn" % [listen_at[0], busy, away[0]])
	stage.leave()


func test_landing_on_npc_fills_its_suspicion() -> void:
	var stage := NpcStage.new(self)
	await stage.enter()
	var o: StoreOwner = stage.owner()
	var p: Player = stage.player(2, BEHIND_OWNER)
	var thrower: PlayerThrow = _throw_of(p)
	stage.run(1.0)
	p.hand().host_give(&"cola")
	var hits: Array = []
	var at_land: Array[float] = [0.0]
	thrower.landed.connect(func(_peer: int, _at: Vector2, hit: Node) -> void:
		hits.append(hit)
		at_land[0] = o.suspicion().value_of(2))
	is_true(thrower.host_throw(2, o.global_position + Vector2(-8, 4)), "sahibe atış")
	stage.run(1.0, func() -> void: thrower.host_step(DT))
	eq(hits, [o], "isabet sahipte")
	is_true(at_land[0] >= 99.0, "isabet: şüphe doldu (%.1f)" % at_land[0])
	stage.leave()


func test_bottle_markers_build_free_bottles() -> void:
	var stage := NpcStage.new(self)
	var level: Level = await stage.enter()
	var marker := Marker2D.new()
	marker.name = "Bottle1"
	marker.position = Vector2(400, 380)
	level.get_node(^"Markers").add_child(marker)
	level.remove_meta(ThrowableBottle.BUILT_META) if level.has_meta(ThrowableBottle.BUILT_META) else null
	eq(ThrowableBottle.populate(level), 1, "bir işaretçi")
	eq(ThrowableBottle.populate(level), 0, "ikinci çağrı yeni şişe kurmaz")
	await tree().process_frame
	var bottle: ThrowableBottle = level.props_root().get_node_or_null(^"Bottles/Bottle1") as ThrowableBottle
	if not is_true(bottle != null, "Bottles/Bottle1 kuruldu"):
		stage.leave()
		return
	var p: Player = stage.player(2, Vector2(400, 390))
	bottle.take_interactable().host_start(2, 1)
	stage.run(0.5)
	eq(p.hand().item, ThrowableBottle.PRODUCT, "boş şişe elde")
	is_true(bottle.taken and not bottle.visible and not bottle.take_interactable().enabled, "yerden kalktı")
	is_true(_throw_of(p).can_throw(), "fırlatılabilir")
	stage.leave()


func test_aim_hold_ramp_and_wall_clip() -> void:
	var stage := NpcStage.new(self)
	await stage.enter()
	var p: Player = stage.player(2, Vector2(200, 432))
	var thrower: PlayerThrow = _throw_of(p)
	p.hand().host_give(&"cola")
	for i: int in 27:  # 0.45 s held, look west, no cursor
		thrower.tick(DT, true, p.global_position, Vector2.LEFT, Vector2.INF)
	is_true(thrower.aiming, "nişan alıyor")
	# 208 px west of (200, 432) is past the west wall (x = 64): the arc ends in front of it.
	is_true(thrower.aim_clipped, "duvar yayı kesti")
	is_true(thrower.aim_target.x > 64.0 and thrower.aim_target.x < 80.0, "iniş duvarın önünde (%s)" % thrower.aim_target)
	thrower.tick(DT, true, p.global_position, Vector2.RIGHT, Vector2.INF)
	near(thrower.aim_target.distance_to(p.global_position), 96.0 + (320.0 - 96.0) * (28.0 * DT / 0.9), 1.0, "süreye göre menzil")
	p.hand().host_consume()
	thrower.tick(DT, true, p.global_position, Vector2.RIGHT, Vector2.INF)
	is_false(thrower.aiming, "el boşalınca nişan biter")
	stage.leave()


func test_thrown_bottle_visual_flies_and_breaks() -> void:
	var holder: Node2D = autofree(Node2D.new()) as Node2D
	tree().root.add_child(holder)
	ThrownBottle.reduced_motion = true
	var fx := ThrownBottle.new()
	fx.setup(Vector2(0, 0), Vector2(200, 0), 0.2, 24.0, &"cola")
	holder.add_child(fx)
	fx._process(0.1)
	near(fx.global_position, Vector2(100, 0), 0.5, "yolun ortasında")
	is_false(fx.is_broken(), "havada")
	fx._process(0.15)
	is_true(fx.is_broken(), "inişte kırıldı")
	var shards: CPUParticles2D = fx.get_node_or_null(^"Shards") as CPUParticles2D
	if is_true(shards != null, "cam kırığı parçacıkları"):
		eq(shards.amount, ThrownBottle.SHARDS_REDUCED, "hareket azaltmada az parçacık")
	ThrownBottle.reduced_motion = false
