class_name SecuritySystem
extends Node2D
## Shop security (US-055; GDD §9.1 T2): cameras, fake cameras and the DVR of one level. Rules in `CameraRules` (core/).
## Marker contract (map agents): `Camera1..n` -> real camera, `CameraFake1..n` -> fake camera, `Dvr` -> DVR; a camera looks from its
## marker toward the map's `Register` marker (CameraRules.base_direction; straight down without one). A level with none of these
## markers gets nothing (store_a/store_b unchanged).
## Set-up (every peer, same paths; the HeistStart pattern): `install(level)` runs on `Game.level_loaded` and adds `Level/Security`
## with children named after their markers (`Camera1`, `CameraFake1`, `Dvr`). Host-authoritative state is replicated by
## MultiplayerSynchronizers (on change): here `off_left` (DVR wipe), on each camera its sweep clock, watched player and fill.
## Host flow: a camera's full meter -> `report_sighting` -> session event `camera_saw` {"peer", "camera"} (HUD "Kamera X'i gördü!",
## own screen "Kamera seni gördü!"), `camera_recognized(peer)` (Game: the job's camera recognitions, US-052 `recognized`), and every
## NPC offering `report_suspicion` (the shop owner) is told the spot (the civilian witness path: suspicion + last seen position).
## DVR wipe (`wipe`): real cameras off for CameraRules.DVR_OFF_S, `records_wiped(peer)` (Game clears this job's camera recognitions),
## session event `camera_wiped` {"peer"}. Cameras detect nothing while the job is in prep (the DVR is prep-locked like other props).
## US-059: `install` also installs the level's PoliceDispatch (`Level/Police`) when its police tuning is enabled; a sighting also tells
## NPCs offering `report_camera_alarm(peer)` (the clerk reaches for the silent alarm).
## Dump "security" (S6): {"off_left", "cameras": {name: {"fake", "watch", "fill", "seen"}}, "sightings", "wipes"}.

## Host only: a camera recognised the player (once per sighting).
signal camera_recognized(peer_id: int)
## Host only: the DVR recordings were wiped by `peer_id`.
signal records_wiped(peer_id: int)

const NODE_NAME := &"Security"
const CAMERA_PREFIX := &"Camera"
const FAKE_PREFIX := &"CameraFake"
const DVR_MARKER := &"Dvr"
const AIM_MARKER := &"Register"
const CAMERA_SCENE := "res://entities/security/security_camera.tscn"
const DVR_SCENE := "res://entities/security/dvr.tscn"
const EVENT_SAW := &"camera_saw"
const EVENT_WIPED := &"camera_wiped"
const DUMP_KEY := "security"
const SYNC_NAME := "SecuritySync"
const SYNC_INTERVAL := 0.1

## Seconds the real cameras stay off after a DVR wipe (replicated).
var off_left: float = 0.0
## Host: sightings and wipes so far (dump).
var sightings: int = 0
var wipes: int = 0


## Adds `Level/Security` from the level's markers (every peer); null if the level has no security markers or it already exists.
static func install(level: Node) -> SecuritySystem:
	if level == null or not level.has_method(&"marker_sequence") or level.has_node(NodePath(String(NODE_NAME))):
		return null
	PoliceDispatch.install(level)  # US-059: silent alarm / police car / patrol (only where the level's police tuning is enabled)
	var real: Array[Node2D] = _markers(level, CAMERA_PREFIX)
	var fakes: Array[Node2D] = _markers(level, FAKE_PREFIX)
	var dvr_marker: Node2D = level.call(&"marker", DVR_MARKER) as Node2D
	if real.is_empty() and fakes.is_empty() and dvr_marker == null:
		return null
	var system := SecuritySystem.new()
	system.name = NODE_NAME
	var aim_marker: Node2D = level.call(&"marker", AIM_MARKER) as Node2D
	var aim: Vector2 = aim_marker.global_position if aim_marker != null else Vector2.INF
	var cam_scene: PackedScene = load(CAMERA_SCENE) as PackedScene
	var all: Array[Node2D] = real.duplicate()
	all.append_array(fakes)
	for m: Node2D in all:
		var cam: SecurityCamera = cam_scene.instantiate() as SecurityCamera
		cam.name = m.name
		cam.fake = fakes.has(m)
		cam.position = m.global_position
		cam.base_dir = CameraRules.base_direction(m.global_position, aim)
		system.add_child(cam)
	if dvr_marker != null:
		var dvr: Node2D = (load(DVR_SCENE) as PackedScene).instantiate() as Node2D
		dvr.name = DVR_MARKER
		dvr.position = dvr_marker.global_position
		system.add_child(dvr)
	level.add_child(system)
	if system.is_inside_tree():
		system.global_position = Vector2.ZERO
	Game.register_dump_provider(DUMP_KEY, func() -> Dictionary: return SecuritySystem.dump_of(Game.current_level()))
	return system


## Level marker sequence `<prefix>1..n` (S4 Level API, duck typing: entities do not reference levels/).
static func _markers(level: Node, prefix: StringName) -> Array[Node2D]:
	var out: Array[Node2D] = []
	var found: Variant = level.call(&"marker_sequence", prefix)
	if found is Array:
		for m: Variant in found as Array:
			if m is Node2D:
				out.append(m as Node2D)
	return out


## Dump of a level's security (empty if none).
static func dump_of(level: Node) -> Dictionary:
	var system: SecuritySystem = level.get_node_or_null(NodePath(String(NODE_NAME))) as SecuritySystem if level != null else null
	return system.dump() if system != null else {}


func _ready() -> void:
	add_child(_make_sync())


func _physics_process(delta: float) -> void:
	if _is_host():
		off_left = CameraRules.off_step(off_left, delta)


## Whether the real cameras are switched off (DVR wipe; every peer).
func is_off() -> bool:
	return off_left > 0.0


## Cameras of this system.
func cameras() -> Array[SecurityCamera]:
	var out: Array[SecurityCamera] = []
	for child: Node in get_children():
		if child is SecurityCamera:
			out.append(child as SecurityCamera)
	return out


## Host: a camera saw an in-the-act player at `where`.
func report_sighting(camera: SecurityCamera, peer_id: int, where: Vector2) -> void:
	if not _is_host() or peer_id <= 0:
		return
	sightings += 1
	camera_recognized.emit(peer_id)
	Game.raise_session_event(EVENT_SAW, {"peer": peer_id, "camera": String(camera.name)})
	var level: Node = get_parent()
	var npcs: Node = level.call(&"npcs_root") as Node if level != null and level.has_method(&"npcs_root") else null
	if npcs == null:
		return
	for node: Node in npcs.find_children("*", "", true, false):
		if node.has_method(&"report_suspicion"):
			node.call(&"report_suspicion", peer_id, CameraRules.OWNER_REPORT_SUSPICION, where)
		if node.has_method(&"report_camera_alarm"):
			node.call(&"report_camera_alarm", peer_id)  # US-059: on a silent-alarm map the clerk reaches for the button


## Host: the DVR was used (recordings wiped; real cameras off).
func wipe(peer_id: int) -> void:
	if not _is_host():
		return
	wipes += 1
	off_left = CameraRules.DVR_OFF_S
	for cam: SecurityCamera in cameras():
		cam.host_reset()
	records_wiped.emit(peer_id)
	Game.raise_session_event(EVENT_WIPED, {"peer": peer_id, "seconds": int(CameraRules.DVR_OFF_S)})


func dump() -> Dictionary:
	var cams: Dictionary = {}
	for cam: SecurityCamera in cameras():
		cams[String(cam.name)] = cam.dump()
	return {"off_left": snappedf(off_left, 0.01), "cameras": cams, "sightings": sightings, "wipes": wipes}


func _is_host() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


func _make_sync() -> MultiplayerSynchronizer:
	var config := SceneReplicationConfig.new()
	var path := NodePath(".:off_left")
	config.add_property(path)
	config.property_set_spawn(path, false)
	config.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	var sync := MultiplayerSynchronizer.new()
	sync.name = SYNC_NAME
	sync.delta_interval = SYNC_INTERVAL
	sync.replication_config = config
	return sync
