class_name PlayerThrow
extends Node
## Bottle throw (US-056, KR-050 hızlı dal; S2, S5, S8; GDD §6 ses/dikkat dağıtma). `Status/Throw` under the player: the Status subtree is
## host-authoritative (authority 1), so the host->all flight RPC is `authority`; the client's request is `any_peer` + sender check.
## Local copy (Player calls `tick` each physics step with PlayerInput's `throw` held state): while a throwable product is in the hand
## (PlayerHand.is_throwable: cola, the free empty bottle) and `throw` is held, aims: direction = cursor (mouse) or the look direction
## (stick / keyboard; non-directional mode: movement), distance = cursor distance or hold time (ThrowRules.aim_distance; 96-320 px);
## the arc ends at a wall (ray on WORLD). Release -> request to the host.
## Host (`host_throw`): sender = this player, player free, throwable in hand, target within max range + S2 tolerance of the host-known
## position; clamps and re-clips the target, takes the product out of the hand silently (PlayerHand.host_consume), adds
## `seen_suspicion` to the thrower in every NPC whose perception saw them at the throw ("görülmeden at"), sends the flight to every peer
## (ThrownBottle visual), and on landing (flight time 0.45-0.6 s) spreads the break noise (NoiseBus, `noise_px` of `noise_kind`, the
## thrower as source: the owner LISTENs / "again?") and adds `hit_suspicion` in an NPC hit within `hit_radius` (no stun, KR-006).
## Dump (`--dump`): "throw" = stats() of this process (requests, accepted, rejected by reason, landed, seen, hits).

## On every peer: a bottle was thrown (flight starts).
signal thrown(peer_id: int, from: Vector2, to: Vector2, seconds: float)
## Host only: the bottle landed and broke.
signal landed(peer_id: int, at: Vector2, hit_npc: Node)

const THROW_ACTION := &"throw"
const DUMP_KEY := "throw"
## Landing stops this far in front of a wall (px).
const WALL_BACKOFF := 6.0
const PERCEPTION_NODE := ^"Perception"
const SUSPICION_NODE := ^"Suspicion"

## Process-wide counters (dump).
static var _stats: Dictionary = {"requests": 0, "accepted": 0, "rejected": {}, "landed": 0, "seen": 0, "hits": 0}

var tuning: ThrowTuning = null
## Local copy: aiming now, the aimed landing point (world), its start and whether a wall cut the arc.
var aiming: bool = false
var aim_target: Vector2 = Vector2.INF
var aim_clipped: bool = false
var aim_from: Vector2 = Vector2.ZERO

var _hold: float = 0.0
## Host: bottles in flight [seconds left, thrower peer, landing point].
var _pending: Array = []


func _ready() -> void:
	if tuning == null:
		tuning = ThrowTuning.load_default()
	if not Args.dump_path.is_empty():
		Game.register_dump_provider(DUMP_KEY, stats)
	ThrowableBottle.populate(Game.current_level())


static func stats() -> Dictionary:
	return _stats.duplicate(true)


## Whether the hand holds a throwable product now (every peer; replicated hand).
func can_throw() -> bool:
	var hand: PlayerHand = _hand()
	return hand != null and hand.is_throwable()


## Local copy, each physics step: `held` = throw input held (and the player is free, not interacting); `origin` = player position;
## `look` = look direction; `cursor` = cursor world point (INF without a mouse).
func tick(delta: float, held: bool, origin: Vector2, look: Vector2, cursor: Vector2) -> void:
	if not can_throw():
		aiming = false
		_hold = 0.0
		return
	if held:
		aiming = true
		_hold += delta
		_aim(origin, look, cursor)
		return
	if aiming:
		aiming = false
		_hold = 0.0
		if aim_target.is_finite():
			request(aim_target)


## Local copy: asks the host to throw at `target` (the host validates).
func request(target: Vector2) -> void:
	if _is_host():
		host_throw(_my_peer(), target)
	elif multiplayer.has_multiplayer_peer():
		_rpc_request.rpc_id(1, target)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request(target: Vector2) -> void:
	host_throw(multiplayer.get_remote_sender_id(), target)


## Host only: validates and starts the throw (RPC body; tests use it). False if rejected.
func host_throw(sender: int, target: Vector2) -> bool:
	if not _is_host():
		return false
	_stats["requests"] = int(_stats["requests"]) + 1
	var player: Node2D = _player()
	var reason: String = ""
	var origin: Vector2 = Vector2.INF
	if player == null or sender != player.get_multiplayer_authority():
		reason = "sender"
	elif player.has_method(&"is_free") and not bool(player.call(&"is_free")):
		reason = "not_free"
	elif not can_throw():
		reason = "no_item"
	else:
		origin = _known_position(player)
		if not ThrowRules.within_range(origin, target, tuning.max_range, tuning.range_tolerance):
			reason = "range"
	if not reason.is_empty():
		var rejected: Dictionary = _stats["rejected"]
		rejected[reason] = int(rejected.get(reason, 0)) + 1
		return false
	var to: Vector2 = clip_to_wall(origin, ThrowRules.clamp_target(origin, target, tuning.min_range, tuning.max_range))
	var product: StringName = _hand().host_consume()
	_stats["accepted"] = int(_stats["accepted"]) + 1
	var peer: int = player.get_multiplayer_authority()
	for npc: Node in _npcs():
		var perception: Perception = npc.get_node_or_null(PERCEPTION_NODE) as Perception
		var seen: bool = perception != null and perception.was_seen(peer)
		var add: float = ThrowRules.seen_suspicion(seen, tuning.seen_suspicion)
		if add > 0.0:
			(npc.get_node(SUSPICION_NODE) as Suspicion).apply_delta(peer, add)
			_stats["seen"] = int(_stats["seen"]) + 1
	var dist: float = origin.distance_to(to)
	var seconds: float = ThrowRules.flight_sec(dist, tuning.min_range, tuning.max_range, tuning.flight_min_sec,
		tuning.flight_max_sec)
	_show_flight(origin, to, seconds, product)
	if not multiplayer.get_peers().is_empty():
		_rpc_flight.rpc(origin, to, seconds, product)
	_pending.append([seconds, peer, to])
	return true


func _physics_process(delta: float) -> void:
	if not _pending.is_empty():
		host_step(delta)


## Host: advances the bottles in flight; lands the ones that arrived (tests call it by hand).
func host_step(delta: float) -> void:
	var still: Array = []
	for flight: Array in _pending:
		var left: float = float(flight[0]) - delta
		if left <= 0.0:
			_host_land(int(flight[1]), flight[2] as Vector2)
		else:
			still.append([left, flight[1], flight[2]])
	_pending = still


## Host: bottles still in the air.
func in_flight() -> int:
	return _pending.size()


@rpc("authority", "call_remote", "reliable")
func _rpc_flight(from: Vector2, to: Vector2, seconds: float, product: StringName) -> void:
	_show_flight(from, to, seconds, product)


## Host: the bottle reached `at`: break noise (the thrower is the source) + NPC hit.
func _host_land(peer: int, at: Vector2) -> void:
	_stats["landed"] = int(_stats["landed"]) + 1
	var hit: Node = null
	var npcs: Array[Node] = _npcs()
	var spots: Array[Vector2] = []
	for npc: Node in npcs:
		spots.append((npc as Node2D).global_position if npc is Node2D else Vector2.INF)
	var index: int = ThrowRules.hit_index(at, spots, tuning.hit_radius)
	if index >= 0:
		hit = npcs[index]
		(hit.get_node(SUSPICION_NODE) as Suspicion).apply_delta(peer, tuning.hit_suspicion)
		_stats["hits"] = int(_stats["hits"]) + 1
	NoiseBus.emit_noise(at, tuning.noise_px, tuning.noise_kind, peer)
	landed.emit(peer, at, hit)


## Landing point on from->to, cut `WALL_BACKOFF` px before the first wall (WORLD layer); `to` if clear.
func clip_to_wall(from: Vector2, to: Vector2) -> Vector2:
	var player: Node2D = _player()
	if player == null or not player.is_inside_tree() or from.distance_to(to) < 1.0:
		return to
	var query := PhysicsRayQueryParameters2D.create(from, to, PhysicsLayers.WORLD)
	var hit: Dictionary = player.get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return to
	var at: Vector2 = hit["position"]
	return at - (to - from).normalized() * WALL_BACKOFF


func _aim(origin: Vector2, look: Vector2, cursor: Vector2) -> void:
	var from_cursor: bool = cursor.is_finite()
	var toward: Vector2 = cursor - origin if from_cursor else look
	var dist: float = ThrowRules.aim_distance(tuning.min_range, tuning.max_range,
		origin.distance_to(cursor) if from_cursor else 0.0, _hold, tuning.hold_ramp_sec, from_cursor)
	var wanted: Vector2 = ThrowRules.landing(origin, toward, dist)
	aim_from = origin
	aim_target = clip_to_wall(origin, wanted)
	aim_clipped = aim_target.distance_to(wanted) > 0.5


## Every peer: the flight visual on the level.
func _show_flight(from: Vector2, to: Vector2, seconds: float, product: StringName) -> void:
	var player: Node2D = _player()
	thrown.emit(player.get_multiplayer_authority() if player != null else 0, from, to, seconds)
	var level: Node = Game.current_level()
	if level == null or not level.is_inside_tree():
		return
	var fx := ThrownBottle.new()
	fx.setup(from, to, seconds, ThrowRules.arc_peak(from.distance_to(to), tuning.max_range, tuning.arc_peak_px), product)
	level.add_child(fx)


## NPC bodies (host): parents of the noise listeners (Hearing) that carry a Suspicion.
func _npcs() -> Array[Node]:
	var out: Array[Node] = []
	if not is_inside_tree():
		return out
	for node: Node in get_tree().get_nodes_in_group(PhysicsLayers.NOISE_LISTENER_GROUP):
		var npc: Node = node.get_parent()
		if npc != null and npc.get_node_or_null(SUSPICION_NODE) is Suspicion and not out.has(npc):
			out.append(npc)
	return out


func _known_position(player: Node2D) -> Vector2:
	if player.has_method(&"interaction_position"):
		var at: Variant = player.call(&"interaction_position")
		if at is Vector2:
			return at
	return player.global_position


func _hand() -> PlayerHand:
	var status: Node = get_parent()
	return status.get_node_or_null(^"Hand") as PlayerHand if status != null else null


func _player() -> Node2D:
	var status: Node = get_parent()
	return status.get_parent() as Node2D if status != null else null


func _my_peer() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1


static func _is_host() -> bool:
	return Net.is_host() or Net.local_peer_id() == 0
