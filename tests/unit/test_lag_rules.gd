extends TestCase
## IS-057 (KR-049): staleness allowance and catch dead reckoning. AC1: `pay = clamp(max(0.2, staleness + 0.05), 0.2, 0.35)` per
## player (0 / 100 / 300 / 500 ms -> 0.2 / 0.2 / 0.35 / 0.35), numbers from data/lag_tuning.tres. AC2: dead reckoning only in the
## catch/hold contact decision (`net_position + velocity x age`, at most 0.2 s ahead, net position if a wall is in the way); detection
## (perception/suspicion) uses the net position and only the allowance. Also: SnapshotBuffer arrival age / newest velocity, the
## `player_caught.lag_s` payload and the catch measurement probe (net scenario tests/net/catch_lag.json).

const DT := 1.0 / 60.0


func _p() -> LagRules.Params:
	return LagTuning.load_default().rules_params()


func test_tuning_is_single_source() -> void:
	var t: LagTuning = LagTuning.load_default()
	if not is_true(t != null, "data/lag_tuning.tres yüklenir"):
		return
	near(t.pay_min_sec, 0.2, 0.0001, "taban 0,2 sn (GDD §12)")
	near(t.pay_margin_sec, 0.05, 0.0001, "bayatlık + 0,05")
	near(t.pay_max_sec, 0.35, 0.0001, "tavan 0,35")
	near(t.lead_max_sec, 0.2, 0.0001, "ölü hesap en çok 0,2 sn ileri")
	is_false("grace_sec" in PerceptionTuning.new(), "eski sabit pay algı ayarında yok (tek kaynak)")
	is_false("lead_cap_sec" in CivilianTuning.new(), "eski ON-03 tavanı sivil ayarında yok (tek kaynak)")


## AC1: allowance formula and cap.
func test_pay_formula_and_cap() -> void:
	var p: LagRules.Params = _p()
	for case: Array in [[0.0, 0.2], [0.1, 0.2], [0.15, 0.2], [0.2, 0.25], [0.3, 0.35], [0.5, 0.35]]:
		near(LagRules.pay(p, float(case[0])), float(case[1]), 0.0001, "bayatlık %d ms -> pay %.2f" % [roundi(case[0] * 1000.0),
			case[1]])
	near(LagRules.pay(p, -1.0), 0.2, 0.0001, "negatif bayatlık = 0")
	is_false(LagRules.over_cap(p, 0.3), "300 ms tam tavanda")
	is_true(LagRules.over_cap(p, 0.31), "tavan üstü: 'bağlantı zayıf' göstergesinin işi")


## Staleness = RTT/2 + time since the newest snapshot arrived.
func test_staleness() -> void:
	near(LagRules.staleness(0.0, 0.0), 0.0, 0.0001, "host'un kendi oyuncusu")
	near(LagRules.staleness(150.0, 0.02), 0.095, 0.0001, "150 ms RTT + 20 ms bekleme")
	near(LagRules.staleness(300.0, 0.0), 0.15, 0.0001)
	near(LagRules.staleness(-1.0, -0.5), 0.0, 0.0001, "bilinmeyen RTT / negatif = 0")
	# Fable bekçisi: 150 ms RTT'de pay tabanda kalır (30 Hz'de bir ya da iki aralık bekleme dahil) - arkadaş grubunda denge değişmez.
	var p: LagRules.Params = _p()
	for wait: float in [0.0, 1.0 / 30.0, 2.0 / 30.0]:
		near(LagRules.pay(p, LagRules.staleness(150.0, wait)), 0.2, 0.0001, "150 ms + %.0f ms bekleme: 0,2" % (wait * 1000.0))


## AC2: dead reckoning at most 0.2 s ahead; wall fallback to the net position.
func test_lead_position_capped_and_wall_fallback() -> void:
	var p: LagRules.Params = _p()
	var v := Vector2(220, 0)
	eq(LagRules.lead_position(p, Vector2.ZERO, v, 0.0), Vector2.ZERO, "yaş 0: ileri alma yok")
	near(LagRules.lead_position(p, Vector2.ZERO, v, 0.1), Vector2(22, 0), 0.001, "100 ms: 22 px")
	near(LagRules.lead_position(p, Vector2.ZERO, v, 0.5), Vector2(44, 0), 0.001, "tavan 0,2 sn")
	eq(LagRules.lead_position(p, Vector2(5, 5), Vector2.ZERO, 0.2), Vector2(5, 5), "duran oyuncu")
	eq(LagRules.lead_position(p, Vector2(5, 5), Vector2(NAN, 0), 0.2), Vector2(5, 5), "bozuk hız: ileri alma yok")
	near(LagRules.lead_time(p, 0.35), 0.2, 0.0001)
	eq(LagRules.catch_position(Vector2(1, 1), Vector2(9, 9), false), Vector2(9, 9), "yol açık: ileri konum")
	eq(LagRules.catch_position(Vector2(1, 1), Vector2(9, 9), true), Vector2(1, 1), "duvar: net konuma düş")


## AC2 on the host: the owner's senses lead a moving stale player in the open, fall back at a wall, cap at 0.2 s.
func test_senses_catch_spot_leads_and_falls_back_at_wall() -> void:
	var stage := NpcStage.new(self)
	await stage.enter()
	stage.run(DT)
	var senses: CivilianSenses = stage.owner().senses()
	var open: Player = stage.player(2, Vector2(200, 400))
	var walled: Player = stage.player(3, Vector2(80, 140))
	open.velocity = Vector2(140, 0)
	walled.velocity = Vector2(0, -220)  # toward the north wall (row 3, y 96-128)
	stage.run(DT)
	senses.rtt_override_ms = 300
	near(senses.position_age(open), 0.15, 0.001, "veri yok: yaş = RTT/2")
	near(senses.catch_spot(open), Vector2(221, 400), 0.01, "açıkta 0,15 sn ileri (21 px)")
	eq(senses.catch_spot(walled), Vector2(80, 140), "ileri konum duvarın içinde: net konum")
	senses.rtt_override_ms = 800
	near(senses.catch_spot(open), Vector2(228, 400), 0.01, "yaş 0,4 sn: en çok 0,2 sn ileri")
	senses.rtt_override_ms = 0
	eq(senses.catch_spot(open), Vector2(200, 400), "RTT 0: ileri alma yok")
	stage.leave()


## Detection has no dead reckoning: perception observes the net position; the allowance is per player.
func test_detection_uses_net_position_and_per_player_pay() -> void:
	var stage := NpcStage.new(self)
	await stage.enter()
	var o: StoreOwner = stage.owner()
	var p: Player = stage.player(2, Vector2(560, 400))
	p.velocity = Vector2(-140, 0)
	o.senses().rtt_override_ms = 700
	stage.run(DT * 3)
	is_true(o.suspicion().grace_query.is_valid(), "sahibin şüphesi oyuncu başı payı okur")
	near(o.senses().lag_pay(2), 0.35, 0.0001, "700 ms RTT (bayatlık 0,35): tavan 0,35")
	near(o.senses().lag_pay(99), 0.2, 0.0001, "bilinmeyen oyuncu: taban")
	var obs: Dictionary = o.suspicion().last_observations()
	if is_true(obs.has(2), "sahip oyuncuyu gözlüyor"):
		eq((obs[2] as Perception.Observation).position, p.interaction_position(), "tespit net konumla (ölü hesap yok)")
	o.senses().rtt_override_ms = 0
	near(o.senses().lag_pay(2), 0.2, 0.0001, "RTT 0: taban 0,2")
	stage.leave()


## Per-player slack in the meter: a 0.3 s look leaves no trace with a 0.35 s allowance, fills past a 0.2 s one.
func test_meter_grace_override() -> void:
	var params := SuspicionMeter.Params.new()
	params.grace = 0.2
	params.thresholds = PackedFloat32Array([30.0, 60.0, 100.0])
	var low := SuspicionMeter.new()
	var high := SuspicionMeter.new()
	for i: int in 18:  # 0.3 s
		low.step(params, 100.0, DT)
		high.step(params, 100.0, DT, 0.35)
	near(low.value, 10.0, 0.01, "0,2 sn payla 0,1 sn dolum")
	eq(high.value, 0.0, "0,35 sn payla iz yok")


func test_snapshot_buffer_arrival_age_and_velocity() -> void:
	var b := SnapshotBuffer.new(0.1)
	eq(b.since_arrival(5.0), 0.0, "veri yok: 0")
	eq(b.latest_velocity(), Vector2.ZERO)
	b.push(1.0, 10.0, Vector2(0, 0), Vector2.DOWN, 0)
	eq(b.latest_velocity(), Vector2.ZERO, "tek anlık görüntü: hız yok")
	b.push(1.0 + 1.0 / 30.0, 10.04, Vector2(7, 0), Vector2.DOWN, 0)
	near(b.latest_velocity(), Vector2(210, 0), 0.01, "son iki görüntü (gönderen saati)")
	near(b.since_arrival(10.06), 0.02, 0.0001, "son varıştan beri")
	is_false(b.push(1.0, 10.08, Vector2(99, 0), Vector2.DOWN, 0), "bayat paket düşer")
	near(b.since_arrival(10.06), 0.02, 0.0001, "bayat paket varış saatini değiştirmez")
	b.clear()
	is_false(b.has_data())


## Denetçi nit: the newest velocity is capped at the top run speed (PlayerTuning.sprint_speed; a jittered packet pair cannot inflate the
## dead reckoning). The Player wires the cap from its tuning.
func test_snapshot_velocity_capped_at_run_speed() -> void:
	var tuning: PlayerTuning = load("res://data/player_tuning.tres") as PlayerTuning
	var b := SnapshotBuffer.new(0.1)
	b.max_speed = tuning.sprint_speed
	b.push(1.0, 10.0, Vector2.ZERO, Vector2.DOWN, 0)
	b.push(1.001, 10.03, Vector2(10, 0), Vector2.DOWN, 0)  # 10 px in 1 ms = 10000 px/s
	near(b.latest_velocity(), Vector2(tuning.sprint_speed, 0), 0.01, "tavan = koşu hızı")
	b.push(1.035, 10.06, Vector2(14, 0), Vector2.DOWN, 0)
	near(b.latest_velocity().x, 4.0 / 0.034, 0.01, "tavan altı hız değişmez")
	var player: Player = (load("res://entities/player/player.tscn") as PackedScene).instantiate() as Player
	player.name = "1"
	tree().root.add_child(player)
	autofree(player)
	var buffer: SnapshotBuffer = player.get(&"_buffer") as SnapshotBuffer
	if is_true(buffer != null, "uzak kopya tamponu"):
		eq(buffer.max_speed, tuning.sprint_speed, "oyuncu tavanı ayarından bağlar")


## `player_caught.lag_s` (2 decimals); absent without an allowance (test hooks).
func test_caught_payload_carries_lag() -> void:
	eq(PlayerStatus.caught_data(3, &"chaser", 0.2345), {"peer": 3, "by": &"chaser", "lag_s": 0.23})
	eq(PlayerStatus.caught_data(3, &"owner", -1.0), {"peer": 3, "by": &"owner"})


## A hold's allowance carries over to the window-expiry catch; a catch's own allowance replaces it.
func test_status_keeps_hold_allowance() -> void:
	var player: Player = (load("res://entities/player/player.tscn") as PackedScene).instantiate() as Player
	player.name = "1"
	tree().root.add_child(player)
	autofree(player)
	is_true(player.host_hold(6.0, 0.27))
	near(player.get_node("Status").call(&"lag_s"), 0.27, 0.0001, "tutma kararı payı")
	is_true(player.host_catch(&"owner"))
	near(player.get_node("Status").call(&"lag_s"), 0.27, 0.0001, "pencere dolunca tutmanın payı")


func test_catch_probe_trail_and_seen() -> void:
	var probe := CatchProbe.new()
	eq(probe.position_at(1.0), Vector2.INF, "iz yok")
	for i: int in 120:
		probe.record(i / 60.0, Vector2(i * 2.0, 0))  # 120 px/s
	near(probe.position_at(1.5), Vector2(180, 0), 0.01, "ara değer")
	is_true(probe.position_at(0.0).x >= 116.0, "iz 1 sn ile sınırlı (en eski nokta ~1 sn önce)")
	probe.note_stop(119 / 60.0, 300)
	near(Vector2(probe.seen["seen"][0], probe.seen["seen"][1]), Vector2(220, 0), 0.11, "ping/2 = 150 ms önceki konum")
	probe.note_stop(119 / 60.0, 0)
	near(float(probe.seen["seen"][0]), 220.0, 0.11, "ilk durma tutulur")
	probe.note_decision(Vector2(10, 20), Vector2(5, 20), 0.123, 0.123, 0.2, Vector2(40, 0))
	eq(probe.state()["age_ms"], 123)
	eq(probe.state()["speed"], 40)
	is_true(probe.state().has("seen"), "döküm görünümü ikisini birleştirir")
