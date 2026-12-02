class_name SecurityCamera
extends Node2D
## Wall camera (US-055; rules CameraRules, set up by SecuritySystem from `Camera<n>` / `CameraFake<n>` markers on every peer).
## Host: advances the sweep clock (held while it fills on a player it has not reported yet) and, for a real camera that is on and outside the job's prep, looks for an in-the-act player in the
## cone with a clear line of sight (SightLine: walls and closed doors block, glass/counter pass); fills the meter and on a full meter
## reports the sighting to the system (once per player per CameraRules.RESEE_COOLDOWN_S). A fake camera only sweeps.
## Replicated (MultiplayerSynchronizer, on change): `sweep_t` (clients extrapolate between updates), `watch_peer` (player being
## filled on, 0 = none) and `fill` (0..1). Drawing is SecurityCameraVisual (child `Visual`), reading only this state.

const SYNC_NAME := "CameraSync"
const SYNC_INTERVAL := 0.1

## Fake camera: sweeps, LED never lit, detects nothing.
@export var fake: bool = false
## Base view direction (unit; the sweep swings around it).
@export var base_dir: Vector2 = Vector2.DOWN

## Host sweep clock (s; replicated).
var sweep_t: float = 0.0:
	set(value):
		sweep_t = value
		_since_sync = 0.0
## Player being filled on (0 = none; replicated).
var watch_peer: int = 0
## Meter 0..1 (replicated).
var fill: float = 0.0

var _since_sync: float = 0.0
## Host: peer -> cooldown left (s) before this camera may report them again.
var _cooldown: Dictionary = {}
## Host: sightings by this camera (dump).
var _seen: int = 0
## Host: the level's zone rects (CivilianSenses.zone_rects), built on first use.
var _zones: Dictionary = {}
var _zones_built: bool = false


func _ready() -> void:
	add_child(_make_sync())


func _physics_process(delta: float) -> void:
	if not _is_host():
		if watch_peer == 0 or fake:
			_since_sync += delta
		return
	for key: Variant in _cooldown.keys():
		_cooldown[key] = float(_cooldown[key]) - delta
		if float(_cooldown[key]) <= 0.0:
			_cooldown.erase(key)
	if fake:
		sweep_t += delta
		return
	if is_off() or Game.heist_in_prep():
		host_reset()
		sweep_t += delta
		return
	var target: Node2D = _criminal_in_view()
	var peer_id: int = target.get_multiplayer_authority() if target != null else 0
	if peer_id != watch_peer:
		watch_peer = peer_id
	# The camera holds still on a player it has not reported yet (the meter fills while they stay in view); otherwise it sweeps.
	if peer_id == 0 or _cooldown.has(peer_id):
		sweep_t += delta
	fill = CameraRules.fill_step(fill, peer_id != 0, delta)
	if peer_id != 0 and CameraRules.is_full(fill) and not _cooldown.has(peer_id):
		_cooldown[peer_id] = CameraRules.RESEE_COOLDOWN_S
		_seen += 1
		var system: SecuritySystem = _system()
		if system != null:
			system.report_sighting(self, peer_id, CivilianSenses.position_of(target))


## Sweep clock as drawn on this peer (host: its own; client: the last update plus time since).
func view_t() -> float:
	return sweep_t if _is_host() else sweep_t + _since_sync


## Current view direction (every peer).
func facing() -> Vector2:
	return CameraRules.facing_at(base_dir, view_t())


## Whether this camera is switched off by a DVR wipe (fakes are never "off": they never were on).
func is_off() -> bool:
	var system: SecuritySystem = _system()
	return not fake and system != null and system.is_off()


## Host: meter and watched player cleared (DVR wipe, prep).
func host_reset() -> void:
	if watch_peer != 0:
		watch_peer = 0
	if fill != 0.0:
		fill = 0.0


func dump() -> Dictionary:
	return {"fake": fake, "watch": watch_peer, "fill": snappedf(fill, 0.01), "seen": _seen,
		"facing_deg": snappedf(rad_to_deg(facing().angle()), 0.1)}


## Host: the nearest free in-the-act player inside the cone with a clear line of sight; null if none.
func _criminal_in_view() -> Node2D:
	var at: Vector2 = global_position
	var face: Vector2 = facing()
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if not _zones_built:
		_zones_built = true
		_zones = CivilianSenses.zone_rects(get_parent().get_parent())
	var zones: Dictionary = _zones
	var best: Node2D = null
	var best_d: float = INF
	for node: Node in get_tree().get_nodes_in_group(Interactable.ACTOR_GROUP):
		var target: Node2D = node as Node2D
		if target == null or (target.has_method(&"is_free") and not bool(target.call(&"is_free"))):
			continue
		var pos: Vector2 = CivilianSenses.position_of(target)
		if not CameraRules.in_view(at, face, pos):
			continue
		if not _in_the_act(target, pos, zones):
			continue
		if not SightLine.is_clear(space, at, pos):
			continue
		var d: float = at.distance_to(pos)
		if d < best_d:
			best_d = d
			best = target
	return best


static func _in_the_act(target: Node2D, pos: Vector2, zones: Dictionary) -> bool:
	var carrying: bool = target.has_method(&"is_carrying") and bool(target.call(&"is_carrying"))
	return CameraRules.is_criminal(carrying, CivilianRules.zone_at(pos, zones),
		_interaction_of(target), Game.alert_level())


## The kind of interaction the player is holding (CivilianSenses.interaction_of without a senses node).
static func _interaction_of(target: Node2D) -> CivilianRules.Interaction:
	var item: Interactable = Interactable.held_by(target.get_tree(), target.get_multiplayer_authority())
	if item == null or item.innocent:
		return CivilianRules.Interaction.NONE
	var def: Variant = item.get_parent().get(&"def") if item.get_parent() != null else null
	if def is PropDef and (def as PropDef).cash_value > 0:
		return CivilianRules.Interaction.CASH
	return CivilianRules.Interaction.TAMPER if item.hold_time > 0.0 else CivilianRules.Interaction.NONE


func _system() -> SecuritySystem:
	return get_parent() as SecuritySystem


func _is_host() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


func _make_sync() -> MultiplayerSynchronizer:
	var config := SceneReplicationConfig.new()
	for prop: String in [".:sweep_t", ".:watch_peer", ".:fill"]:
		var path := NodePath(prop)
		config.add_property(path)
		config.property_set_spawn(path, false)
		config.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	var sync := MultiplayerSynchronizer.new()
	sync.name = SYNC_NAME
	sync.delta_interval = SYNC_INTERVAL
	sync.replication_config = config
	return sync
