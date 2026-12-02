extends TestCase
## US-059: T2 silent alarm / police car / patrol - PoliceRules (reach, patrol, route, light bar) + the map flag + PoliceDispatch on station_a.

const RR := PoliceRules.ReachResult
const M := PoliceRules.Mode


## Reach: presses after reach_sec while the target stays in sight; never starts again once pressed.
func test_reach_presses_after_window() -> void:
	var r := PoliceRules.Reach.new(1.5, 0.5, 3.0)
	is_true(r.start(7, true), "uzanma başlar")
	is_false(r.start(7, true), "uzanırken ikinci başlangıç yok")
	eq(r.step(1.0, true), RR.NONE, "1 sn: daha basmadı")
	near(r.progress(), 1.0 / 1.5, 0.001, "dolma halkası")
	eq(r.step(0.6, true), RR.PRESSED, "1,6 sn: bastı")
	is_true(r.pressed, "basıldı")
	is_false(r.active(), "uzanma bitti")
	is_false(r.start(7, true), "basıldıktan sonra yeniden uzanmaz")


## Sight: a sight-triggered reach stops after lost_sight_s out of sight; a camera reach (no sight) does not; retry after the cooldown.
func test_reach_stops_on_lost_sight_and_retries() -> void:
	var r := PoliceRules.Reach.new(1.5, 0.5, 3.0)
	r.start(3, true)
	eq(r.step(0.3, false), RR.NONE, "0,3 sn görmedi: sürer")
	eq(r.step(0.3, false), RR.STOPPED, "0,6 sn görmedi: vazgeçti")
	eq(r.stops, 1, "durdurma sayıldı")
	is_false(r.start(3, true), "bekleme süresinde yeniden uzanmaz")
	r.step(3.0, false)
	is_true(r.start(3, true), "bekleme bitince yeniden uzanır")
	var cam := PoliceRules.Reach.new(1.5, 0.5, 3.0)
	cam.start(3, false)
	eq(cam.step(1.0, false), RR.NONE, "kamera kaynaklı uzanma görüşle bozulmaz")
	eq(cam.step(0.6, false), RR.PRESSED, "kamera kaynaklı uzanma basar")


## Shove: stop() ends the reach (third hand); nothing to stop when idle.
func test_reach_shove_stops() -> void:
	var r := PoliceRules.Reach.new(1.5, 0.5, 3.0)
	is_false(r.stop(), "boşta durdurulacak şey yok")
	r.start(0, false)
	r.step(1.4, false)
	is_true(r.stop(), "itme düğmeye basmayı keser")
	is_false(r.pressed, "basılmadı")
	eq(r.step(0.5, false), RR.NONE, "durduktan sonra basmaz")


## Patrol: bag carrier or alert >= 2 is in the act; cone geometry from the car's heading.
func test_patrol_suspect_and_view() -> void:
	is_false(PoliceRules.patrol_suspect(false, 0), "suçsuz oyuncuya tepki yok")
	is_false(PoliceRules.patrol_suspect(false, 1), "uyarı 1 suçsuz")
	is_true(PoliceRules.patrol_suspect(true, 0), "çanta taşıyan")
	is_true(PoliceRules.patrol_suspect(false, 2), "uyarı >= 2")
	is_true(PoliceRules.in_patrol_view(Vector2.ZERO, Vector2.RIGHT, 55.0, 360.0, Vector2(300, 50)), "önünde, menzilde")
	is_false(PoliceRules.in_patrol_view(Vector2.ZERO, Vector2.RIGHT, 55.0, 360.0, Vector2(-100, 0)), "arkasında")
	is_false(PoliceRules.in_patrol_view(Vector2.ZERO, Vector2.RIGHT, 55.0, 360.0, Vector2(400, 0)), "menzil dışı")


## Route helpers: length, point/heading by distance, run in/out beyond the ends.
func test_route_helpers() -> void:
	var path := PackedVector2Array([Vector2(0, 0), Vector2(0, 100), Vector2(200, 100)])
	near(PoliceRules.path_length(path), 300.0, 0.001, "uzunluk")
	near(PoliceRules.point_at(path, 50.0).y, 50.0, 0.001, "ilk parça")
	near(PoliceRules.point_at(path, 200.0).x, 100.0, 0.001, "ikinci parça")
	eq(PoliceRules.point_at(path, 999.0), Vector2(200, 100), "sonda kalır")
	near(PoliceRules.heading_at(path, 10.0).y, 1.0, 0.001, "aşağı gider")
	near(PoliceRules.heading_at(path, 150.0).x, 1.0, 0.001, "sağa döner")
	var run: PackedVector2Array = PoliceRules.run_out(PoliceRules.run_in(path))
	eq(run.size(), 5, "iki uç uzadı")
	near(run[0].y, -PoliceRules.EDGE_RUN_PX, 0.001, "sokağın ucundan girer")
	near(run[4].x, 200.0 + PoliceRules.EDGE_RUN_PX, 0.001, "sokağın ucundan çıkar")


## Light bar alternates red/blue (steady under reduced motion); countdown, patrol interval and officer spots.
func test_lights_countdown_schedule_officers() -> void:
	eq(PoliceRules.light_phase(0.0, false), 0, "kırmızı")
	eq(PoliceRules.light_phase(PoliceRules.LIGHT_PERIOD_S * 1.5, false), 1, "mavi")
	eq(PoliceRules.light_phase(3.3, true), -1, "azaltılmış hareket: sabit")
	near(PoliceRules.countdown_step(10.0, 3.0), 7.0, 0.001, "sayaç iner")
	near(PoliceRules.countdown_step(1.0, 3.0), 0.0, 0.001, "0'ın altına inmez")
	near(PoliceRules.countdown_step(-1.0, 3.0), -1.0, 0.001, "sayaç yoksa kalır")
	near(PoliceRules.next_patrol_s(0.5, 180.0, 240.0), 210.0, 0.001, "3-4 dk arası")
	var spots: Array[Vector2] = PoliceRules.officer_spots(Vector2(100, 100), Vector2.RIGHT, 2)
	eq(spots.size(), 2, "2 polis iner")
	is_true(spots[0].distance_to(spots[1]) > 40.0, "arabanın iki yanından")


## Map flag: station_a turns the police on (valid override), store_a/store_b stay off (shout flow unchanged).
func test_map_flag() -> void:
	is_false(PoliceTuning.load_default().enabled, "varsayılan kapalı")
	var station: Level = autofree((load("res://levels/station_a.tscn") as PackedScene).instantiate()) as Level
	eq(VenueTuning.errors(station.tuning_overrides).size(), 0, "station_a ezmeleri geçerli")
	is_true((VenueTuning.of(station, VenueTuning.POLICE) as PoliceTuning).enabled, "station_a'da açık")
	for path: String in ["res://levels/store_a.tscn", "res://levels/store_b.tscn"]:
		var store: Level = autofree((load(path) as PackedScene).instantiate()) as Level
		is_false((VenueTuning.of(store, VenueTuning.POLICE) as PoliceTuning).enabled, "%s kapalı" % path)
		eq(PoliceDispatch.install(store), null, "%s: polis kurulmaz" % path)


## Dispatch on station_a: car + routes from the markers; one call starts the countdown; the car leaves in time and parks; arrival
## clears the HUD timer.
func test_dispatch_call_and_arrival() -> void:
	var station: Level = autofree((load("res://levels/station_a.tscn") as PackedScene).instantiate()) as Level
	tree().root.add_child(station)
	var d: PoliceDispatch = PoliceDispatch.install(station)
	if not is_true(d != null, "station_a'da polis kurulur"):
		station.get_parent().remove_child(station)
		return
	is_true(station.has_node("Police/Car"), "araba")
	eq(PoliceDispatch.install(station), null, "ikinci kurulum yok")
	d.tuning.officers = 0  # no chaser spawns in the unit test
	is_true(d.call_police(&"button"), "polis çağrıldı")
	is_false(d.call_police(&"button"), "iş başına bir kez")
	near(d.countdown_left, d.tuning.response_s, 0.001, "sayaç başladı")
	near(Game.alert_timer_left(), d.tuning.response_s, 0.001, "HUD sayacı")
	eq(d.car().mode, M.HIDDEN, "araba henüz yolda değil")
	for i: int in 70:
		d._physics_process(1.0)
	is_true(d.has_arrived(), "polis geldi")
	eq(d.car().mode, M.PARKED, "araba park etti")
	is_true(d.car().lights, "tepe lambası yanıyor")
	near(d.car().global_position.distance_to(station.marker(&"PolicePark").global_position), 0.0, 1.0, "PolicePark'ta")
	near(Game.alert_timer_left(), -1.0, 0.001, "sayaç kalktı")
	is_true(PoliceDispatch.dump_of(station).get("arrived", false), "döküm")
	station.get_parent().remove_child(station)


## Patrol: drives the street; an innocent player is ignored, a bag carrier in its cone stops it -> police on the scene at once.
func test_patrol_spots_bag_carrier() -> void:
	var station: Level = autofree((load("res://levels/station_a.tscn") as PackedScene).instantiate()) as Level
	tree().root.add_child(station)
	var d: PoliceDispatch = PoliceDispatch.install(station)
	if not is_true(d != null, "station_a'da polis kurulur"):
		station.get_parent().remove_child(station)
		return
	d.tuning.officers = 0
	d._start_patrol()
	eq(d.car().mode, M.PATROL, "devriye yolda")
	is_false(d.car().lights, "devriyede tepe lambası kapalı")
	for i: int in 30:
		d._physics_process(0.1)  # 300 px down the west street
	var suspect: Node2D = autofree((load("res://tests/fixtures/police_suspect.gd") as GDScript).new()) as Node2D
	suspect.set(&"carrying", false)
	station.add_child(suspect)
	suspect.global_position = d.car().global_position + Vector2(0, 160)
	for i: int in 10:
		d._physics_process(0.1)
	is_false(d.is_called(), "suçsuz oyuncuya tepki yok")
	suspect.global_position = d.car().global_position + Vector2(0, 160)
	suspect.set(&"carrying", true)
	for i: int in 10:
		d._physics_process(0.1)
	is_true(d.is_called(), "çantalıyı gördü: polis çağrıldı")
	eq(d.spotted, 1, "bir kez gördü")
	eq(d.car().mode, M.ARRIVE, "araba park yerine sürüyor")
	is_true(d.car().lights, "tepe lambası yandı")
	for i: int in 80:
		d._physics_process(0.1)
	is_true(d.has_arrived(), "polis sahada")
	station.remove_child(suspect)
	station.get_parent().remove_child(station)
