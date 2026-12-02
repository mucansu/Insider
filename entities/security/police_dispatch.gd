class_name PoliceDispatch
extends Node2D
## T2 police (US-059; GDD §9.1 T2 row, §6.2): silent alarm countdown, the responding police car and the street patrol of one level.
## Rules in `PoliceRules` (core/), numbers in PoliceTuning (data/police_tuning.tres; VenueTuning id `police`). Only a level whose
## tuning turns `enabled` on gets one (station_a); store_a/store_b are unchanged.
## Set-up (every peer, same paths; SecuritySystem.install calls `install(level)` on `Game.level_loaded`): `Level/Police` with child
## `Car` (PoliceCar; host-authoritative pose/mode replicated by its own synchronizer). Host state below is read by StoreAlert (ladder).
## Route markers: `PoliceRoute1..n` (street; the patrol drives them all, run in/out beyond the ends), `PolicePark` (the responding car
## drives PoliceRoute1, PoliceRoute2, PolicePark). Without PoliceRoute markers the level's `StreetRoute*` stand in.
## Host flow:
## - `request(level, reason, peer)` / `call_police`: once per job - countdown `response_s` (Game.set_alert_timer: HUD "Polis
##   gelmesine"), session event `silent_alarm` {"seconds"}. The car leaves so that it parks when the countdown ends.
## - Arrival: car parked with the light bar on, `officers` police chasers get out (StoreAlert.spawn_police_at; same catch rules as the
##   neighbours), alert timer cleared, session event `police_on_scene` (HUD "Polis geldi — kaçın!"; every peer: blue/red ScreenFx flash).
##   The escape zone stays open: escaping wins, being caught is caught (the instant "police arrived" round-up is not used here).
## - Patrol: `first_patrol_s` after the job starts, then every [min, max] s (seeded by the level's agenda seed if any) the car drives the
##   street slowly with headlights (session event `patrol_passing`). An in-the-act player (PoliceRules.patrol_suspect) in its cone with a
##   clear line of sight for `patrol_notice_s` stops it: event `patrol_spotted` {"peer"}, the police are on the scene at once (the patrol
##   car pulls over to PolicePark and its officers get out).
## Nothing runs in prep or after the job ended. Dump "police" (S6): {"called", "reason", "countdown", "arrived", "patrols", "spotted",
## "officers", "car": {mode, lights, pos}}.

const NODE_NAME := &"Police"
const CAR_NAME := &"Car"
const CAR_SCENE := "res://entities/vehicles/police_car.tscn"
const ROUTE_PREFIX := &"PoliceRoute"
const FALLBACK_ROUTE_PREFIX := &"StreetRoute"
const PARK_MARKER := &"PolicePark"
const OFFICER_GOAL_MARKER := &"FrontDoor"
const ALERT_PATH := ^"NPCs/StoreAlert"
const DUMP_KEY := "police"
const EVENT_ALARM := &"silent_alarm"
const EVENT_ON_SCENE := &"police_on_scene"
const EVENT_PATROL := &"patrol_passing"
const EVENT_SPOTTED := &"patrol_spotted"
const FLASH_BLUE := Color(0.18, 0.4, 1.0, 0.30)
const FLASH_RED := Color(0.9, 0.15, 0.12, 0.26)
const FLASH_SEC := 0.35
const FLASH_GAP_SEC := 0.18
const SHAKE_PX := 4.0

var tuning: PoliceTuning = null
## Host state (dump; StoreAlert reads `is_called` / `has_arrived`).
var called: bool = false
var reason: StringName = &""
var countdown_left: float = -1.0
var arrived: bool = false
var patrols: int = 0
var spotted: int = 0
var officers_out: int = 0

var _car: PoliceCar = null
var _route: PackedVector2Array = []
var _arrive_path: PackedVector2Array = []
var _path: PackedVector2Array = []
var _dist: float = 0.0
var _patrol_left: float = -1.0
var _notice: Dictionary = {}
var _rng := RandomNumberGenerator.new()


## Adds `Level/Police` when the level's police tuning is enabled (every peer); null otherwise or if it already exists.
static func install(level: Node) -> PoliceDispatch:
	if level == null or not level.has_method(&"marker_sequence") or level.has_node(NodePath(String(NODE_NAME))):
		return null
	var t: PoliceTuning = VenueTuning.of(level, VenueTuning.POLICE) as PoliceTuning
	if t == null or not t.enabled:
		return null
	var dispatch := PoliceDispatch.new()
	dispatch.name = NODE_NAME
	dispatch.tuning = t
	dispatch.setup_routes(level)
	var car: PoliceCar = (load(CAR_SCENE) as PackedScene).instantiate() as PoliceCar
	car.name = CAR_NAME
	dispatch.add_child(car)
	level.add_child(dispatch)
	if dispatch.is_inside_tree():
		dispatch.global_position = Vector2.ZERO
	Game.register_dump_provider(DUMP_KEY, func() -> Dictionary: return PoliceDispatch.dump_of(Game.current_level()))
	return dispatch


## The level's dispatch (null if none).
static func of(level: Node) -> PoliceDispatch:
	return level.get_node_or_null(NodePath(String(NODE_NAME))) as PoliceDispatch if level != null else null


## Host: someone calls the police on `level` (the clerk's button, a neighbour inside ...). False if the level has no dispatch.
static func request(level: Node, why: StringName, peer_id: int = 0) -> bool:
	var d: PoliceDispatch = of(level)
	return d != null and d.call_police(why, peer_id)


static func dump_of(level: Node) -> Dictionary:
	var d: PoliceDispatch = of(level)
	return d.dump() if d != null else {}


## Route points from the level's markers (global).
func setup_routes(level: Node) -> void:
	_route = _marker_points(level, ROUTE_PREFIX)
	if _route.size() < 2:
		_route = _marker_points(level, FALLBACK_ROUTE_PREFIX)
	var park: Node2D = level.call(&"marker", PARK_MARKER) as Node2D
	_arrive_path = PackedVector2Array()
	for i: int in range(mini(2, _route.size())):
		_arrive_path.append(_route[i])
	if park != null:
		_arrive_path.append(park.global_position)
	_arrive_path = PoliceRules.run_in(_arrive_path)
	_route = PoliceRules.run_out(PoliceRules.run_in(_route))


func _ready() -> void:
	_car = get_node_or_null(NodePath(String(CAR_NAME))) as PoliceCar
	if tuning == null:
		tuning = VenueTuning.of(self, VenueTuning.POLICE) as PoliceTuning
	_rng.seed = hash(String(get_parent().name) if get_parent() != null else "police")
	_patrol_left = tuning.first_patrol_s if tuning != null else -1.0
	Game.session_event.connect(_on_session_event)


func _exit_tree() -> void:
	if Game.session_event.is_connected(_on_session_event):
		Game.session_event.disconnect(_on_session_event)


func _physics_process(delta: float) -> void:
	if not _is_host() or tuning == null or _car == null:
		return
	if not _job_running():
		return
	if called and not arrived and countdown_left >= 0.0:
		countdown_left = PoliceRules.countdown_step(countdown_left, delta)
		if _car.mode == PoliceRules.Mode.HIDDEN and countdown_left <= _arrive_time():
			_start_drive(PoliceRules.Mode.ARRIVE, _arrive_path)
		elif _car.mode == PoliceRules.Mode.PATROL:
			var short := PackedVector2Array([_car.global_position, _park_point()])  # the patrol on the street answers the call
			if countdown_left <= PoliceRules.path_length(short) / maxf(tuning.arrive_speed, 1.0):
				_start_drive(PoliceRules.Mode.ARRIVE, short)
	elif not called and _car.mode == PoliceRules.Mode.HIDDEN and _patrol_left >= 0.0:
		_patrol_left = PoliceRules.countdown_step(_patrol_left, delta)
		if _patrol_left <= 0.0:
			_start_patrol()
	_drive(delta)
	if _car.mode == PoliceRules.Mode.PATROL and not called:
		_patrol_watch(delta)


## Whether the police have been called this job (host).
func is_called() -> bool:
	return called


## Whether the police are on the scene (host).
func has_arrived() -> bool:
	return arrived


## Host: calls the police (once per job). True if this call started the countdown.
func call_police(why: StringName, _peer_id: int = 0) -> bool:
	if not _is_host() or called or tuning == null:
		return false
	called = true
	reason = why
	countdown_left = tuning.response_s
	Game.set_alert_timer(countdown_left)
	Game.raise_session_event(EVENT_ALARM, {"seconds": int(tuning.response_s), "by": String(why)})
	return true


func car() -> PoliceCar:
	return _car


func dump() -> Dictionary:
	return {"called": called, "reason": String(reason), "countdown": snappedf(countdown_left, 0.01), "arrived": arrived,
		"patrols": patrols, "spotted": spotted, "officers": officers_out, "patrol_left": snappedf(_patrol_left, 0.01),
		"car": _car.dump() if _car != null else {}}


# --- host internals ---

func _start_patrol() -> void:
	patrols += 1
	_notice.clear()
	_start_drive(PoliceRules.Mode.PATROL, _route)
	Game.raise_session_event(EVENT_PATROL, {})


func _start_drive(mode: int, path: PackedVector2Array) -> void:
	if path.size() < 2:
		return
	_path = path
	_dist = 0.0
	_car.set_mode(mode, mode == PoliceRules.Mode.ARRIVE)
	_car.host_place(PoliceRules.point_at(_path, 0.0), PoliceRules.heading_at(_path, 0.0))


func _drive(delta: float) -> void:
	var mode: int = _car.mode
	if mode != PoliceRules.Mode.PATROL and mode != PoliceRules.Mode.ARRIVE:
		return
	var speed: float = tuning.patrol_speed if mode == PoliceRules.Mode.PATROL else tuning.arrive_speed
	_dist += speed * maxf(delta, 0.0)
	_car.host_place(PoliceRules.point_at(_path, _dist), PoliceRules.heading_at(_path, _dist))
	if _dist < PoliceRules.path_length(_path):
		return
	if mode == PoliceRules.Mode.PATROL:
		_car.set_mode(PoliceRules.Mode.HIDDEN, false)
		_patrol_left = PoliceRules.next_patrol_s(_rng.randf(), tuning.patrol_interval_min_s, tuning.patrol_interval_max_s)
	else:
		_on_arrived()


func _on_arrived() -> void:
	arrived = true
	countdown_left = -1.0
	_car.set_mode(PoliceRules.Mode.PARKED, true)
	Game.set_alert_timer(-1.0)
	var alert: Node = get_parent().get_node_or_null(ALERT_PATH) if get_parent() != null else null
	var goal_marker: Node2D = get_parent().call(&"marker", OFFICER_GOAL_MARKER) as Node2D if get_parent() != null else null
	var goal: Vector2 = goal_marker.global_position if goal_marker != null else _car.global_position
	if alert != null and alert.has_method(&"spawn_police_at"):
		for spot: Vector2 in PoliceRules.officer_spots(_car.global_position, _car.heading(), tuning.officers):
			if alert.call(&"spawn_police_at", spot, goal) != null:
				officers_out += 1
	Game.raise_session_event(EVENT_ON_SCENE, {})


## Seconds the responding car needs from the end of the street to PolicePark.
func _arrive_time() -> float:
	return PoliceRules.path_length(_arrive_path) / maxf(tuning.arrive_speed, 1.0)


func _patrol_watch(delta: float) -> void:
	var at: Vector2 = _car.global_position
	var heading: Vector2 = _car.heading()
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var alert: int = Game.alert_level()
	var seen: Dictionary = {}
	for node: Node in get_tree().get_nodes_in_group(Interactable.ACTOR_GROUP):
		var target: Node2D = node as Node2D
		if target == null or (target.has_method(&"is_free") and not bool(target.call(&"is_free"))):
			continue
		var carrying: bool = target.has_method(&"is_carrying") and bool(target.call(&"is_carrying"))
		if not PoliceRules.patrol_suspect(carrying, alert):
			continue
		var pos: Vector2 = CivilianSenses.position_of(target)
		if not PoliceRules.in_patrol_view(at, heading, tuning.patrol_half_angle_deg, tuning.patrol_view_range, pos):
			continue
		if not SightLine.is_clear(space, at, pos):
			continue
		var peer_id: int = target.get_multiplayer_authority()
		seen[peer_id] = true
		_notice[peer_id] = float(_notice.get(peer_id, 0.0)) + delta
		if float(_notice[peer_id]) >= tuning.patrol_notice_s:
			_spotted_by_patrol(peer_id)
			return
	for key: Variant in _notice.keys():
		if not seen.has(key):
			_notice.erase(key)


func _spotted_by_patrol(peer_id: int) -> void:
	spotted += 1
	called = true
	reason = &"patrol"
	countdown_left = -1.0
	Game.raise_session_event(EVENT_SPOTTED, {"peer": peer_id})
	_start_drive(PoliceRules.Mode.ARRIVE, PackedVector2Array([_car.global_position, _park_point()]))


func _park_point() -> Vector2:
	return _arrive_path[_arrive_path.size() - 1] if not _arrive_path.is_empty() else _car.global_position


func _job_running() -> bool:
	return not Game.heist_in_prep() and Game.heist_result().is_empty()


func _is_host() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


# --- every peer ---

func _on_session_event(kind: StringName, _data: Dictionary) -> void:
	if kind == EVENT_ON_SCENE or kind == EVENT_SPOTTED:
		ScreenFx.flash(FLASH_BLUE, FLASH_SEC)
		ScreenFx.shake(SHAKE_PX, 0.2)
		get_tree().create_timer(FLASH_GAP_SEC).timeout.connect(func() -> void: ScreenFx.flash(FLASH_RED, FLASH_SEC))


static func _marker_points(level: Node, prefix: StringName) -> PackedVector2Array:
	var out := PackedVector2Array()
	var found: Variant = level.call(&"marker_sequence", prefix)
	if found is Array:
		for m: Variant in found as Array:
			if m is Node2D:
				out.append((m as Node2D).global_position)
	return out
