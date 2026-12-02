extends TestCase
## US-055: security camera rules (CameraRules) + the Tracker's camera recognitions + the marker set-up on the test arena.

const Z := CivilianRules.Zone
const I := CivilianRules.Interaction


## Sweep: rests at +half, eases to -half, rests, eases back; period-periodic.
func test_sweep_ends_dwell_and_period() -> void:
	var half: float = deg_to_rad(CameraRules.SWEEP_HALF_DEG)
	near(CameraRules.sweep_offset(0.0), half, 0.0001, "başta +uç")
	near(CameraRules.sweep_offset(CameraRules.SWEEP_DWELL_S * 0.9), half, 0.0001, "uçta bekler")
	near(CameraRules.sweep_offset(CameraRules.SWEEP_PERIOD_S * 0.25 + CameraRules.SWEEP_DWELL_S * 0.5), 0.0, 0.0001, "yolun ortası 0")
	near(CameraRules.sweep_offset(CameraRules.SWEEP_PERIOD_S * 0.5 + 0.1), -half, 0.0001, "yarım turda -uç")
	near(CameraRules.sweep_offset(1.3), CameraRules.sweep_offset(1.3 + CameraRules.SWEEP_PERIOD_S), 0.0001, "periyodik")
	for i: int in 50:
		is_true(absf(CameraRules.sweep_offset(i * 0.1)) <= half + 0.0001, "±50° dışına çıkmaz")


## Facing rotates the base; base direction aims at the register (fallback down).
func test_facing_and_base_direction() -> void:
	var base: Vector2 = CameraRules.base_direction(Vector2(0, 0), Vector2(100, 0))
	near(base.x, 1.0, 0.0001, "kasaya doğru")
	var down: Vector2 = CameraRules.base_direction(Vector2(5, 5), Vector2.INF)
	near(down.y, 1.0, 0.0001, "kasa yoksa aşağı")
	var f: Vector2 = CameraRules.facing_at(base, 0.0)
	near(rad_to_deg(f.angle()), CameraRules.SWEEP_HALF_DEG, 0.01, "t=0 bakış = taban + 50°")


## Cone: 60° wide, 260 px.
func test_cone() -> void:
	var at := Vector2.ZERO
	is_true(CameraRules.in_view(at, Vector2.RIGHT, Vector2(200, 0)), "menzilde, eksende")
	is_false(CameraRules.in_view(at, Vector2.RIGHT, Vector2(270, 0)), "menzil dışı")
	is_true(CameraRules.in_view(at, Vector2.RIGHT, Vector2(100, 100).normalized().rotated(deg_to_rad(-16)) * 100), "29° içeride")
	is_false(CameraRules.in_view(at, Vector2.RIGHT, Vector2(100, 100)), "45° dışarıda")


## Crime: bag, staff/backroom, non-innocent interaction or alert >= 2; a customer-like player is not.
func test_is_criminal() -> void:
	is_false(CameraRules.is_criminal(false, Z.CUSTOMER, I.NONE, 0), "müşteri gibi dolaşan suçsuz")
	is_false(CameraRules.is_criminal(false, Z.OUTSIDE, I.NONE, 1), "uyarı 1 suçsuz")
	is_true(CameraRules.is_criminal(true, Z.CUSTOMER, I.NONE, 0), "çanta")
	is_true(CameraRules.is_criminal(false, Z.STAFF, I.NONE, 0), "personel alanı")
	is_true(CameraRules.is_criminal(false, Z.BACKROOM, I.NONE, 0), "arka oda")
	is_true(CameraRules.is_criminal(false, Z.CUSTOMER, I.CASH, 0), "kasa etkileşimi")
	is_true(CameraRules.is_criminal(false, Z.CUSTOMER, I.TAMPER, 0), "kilit/çekmece")
	is_true(CameraRules.is_criminal(false, Z.CUSTOMER, I.NONE, 2), "uyarı >= 2")


## Fill: full after 0.8 s of seeing, drains otherwise; DVR off counts down; LED rules.
func test_fill_off_and_led() -> void:
	var fill: float = 0.0
	for _i: int in 47:
		fill = CameraRules.fill_step(fill, true, 1.0 / 60.0)
	is_false(CameraRules.is_full(fill), "0,78 sn'de dolmadı")
	for _i: int in 2:
		fill = CameraRules.fill_step(fill, true, 1.0 / 60.0)
	is_true(CameraRules.is_full(fill), "0,8 sn'de doldu")
	eq(CameraRules.fill_step(0.1, false, 1.0), 0.0, "görmeyince boşalır")
	near(CameraRules.off_step(CameraRules.DVR_OFF_S, 5.0), 20.0, 0.0001, "DVR 25 sn sayar")
	eq(CameraRules.off_step(1.0, 5.0), 0.0, "sıfırın altına inmez")
	is_false(CameraRules.led_lit(true, false, 0.1, false), "sahte kamerada LED yok")
	is_false(CameraRules.led_lit(false, true, 0.1, false), "kapalıyken LED yok")
	is_true(CameraRules.led_lit(false, false, 0.1, false), "gerçek kamera yanar")
	is_false(CameraRules.led_lit(false, false, 0.6, false), "yanıp söner")
	is_true(CameraRules.led_lit(false, false, 0.6, true), "hareket azaltmada sabit")


## Tracker: a camera recognition counts once in `recognized`; a DVR wipe removes it.
func test_tracker_camera_recognition_and_wipe() -> void:
	var t := HeistRules.Tracker.new()
	is_true(t.note_camera_recognized(2), "ilk tanınma")
	is_false(t.note_camera_recognized(2), "aynı oyuncu ikinci kez sayılmaz")
	is_false(t.note_camera_recognized(0), "geçersiz peer")
	has(t.camera_recognized, 2, "kayıtta")
	t.wipe_camera_records()
	is_true(t.camera_recognized.is_empty(), "DVR kaydı siler")


## Set-up: the test arena's markers give one real camera, one fake and a DVR; store_a gets nothing.
func test_install_from_markers() -> void:
	var arena: Level = autofree((load("res://levels/test_arena.tscn") as PackedScene).instantiate()) as Level
	tree().root.add_child(arena)
	var system: SecuritySystem = SecuritySystem.install(arena)
	if not is_true(system != null, "test_arena'da güvenlik kurulur"):
		return
	is_true(arena.has_node("Security/Camera1"), "Camera1")
	is_true(arena.has_node("Security/CameraFake1"), "CameraFake1")
	is_true(arena.has_node("Security/Dvr/Wipe"), "DVR etkileşimi")
	var fake: SecurityCamera = arena.get_node("Security/CameraFake1") as SecurityCamera
	is_true(fake.fake, "sahte işaretli")
	is_false((arena.get_node("Security/Camera1") as SecurityCamera).fake, "gerçek kamera")
	var reg: Vector2 = arena.marker(&"Register").global_position
	var cam: SecurityCamera = arena.get_node("Security/Camera1") as SecurityCamera
	near(cam.base_dir.angle(), (reg - cam.global_position).angle(), 0.001, "kasaya bakar")
	eq(SecuritySystem.install(arena), null, "ikinci kurulum yok")
	is_true(SecuritySystem.dump_of(arena).has("cameras"), "döküm bölümü")
	var store: Level = autofree((load("res://levels/store_a.tscn") as PackedScene).instantiate()) as Level
	eq(SecuritySystem.install(store), null, "store_a'da işaretçi yok -> hiçbir şey")
	arena.get_parent().remove_child(arena)
