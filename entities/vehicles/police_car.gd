class_name PoliceCar
extends Node2D
## Police car (US-059; GDD §9.1 T2 "devriye arabası", "ilk polis"). A child `Car` of the level's PoliceDispatch (same path on every peer).
## The dispatch (host) drives it along the street route (`host_place`); the host-authoritative pose and state are replicated by a
## MultiplayerSynchronizer (on change, 15 Hz): `net_position`, `net_heading`, `mode` (PoliceRules.Mode) and `lights` (light bar on).
## A client follows the pose with smoothing (snaps past SNAP_PX). Hidden while the mode is HIDDEN.
## Drawing (`_draw`, car frame: nose toward +X): body, windows, light bar (red/blue alternating while `lights`, PoliceRules.light_phase;
## reduced motion -> both halves steady and dim), headlight beams. Two PointLight2D headlights and one bar light glow at night
## (the bar light swaps colour with the phase). Visual only: no collision (the car never blocks players or NPCs).

const SYNC_NAME := "CarSync"
const SYNC_INTERVAL := 0.0667
const SMOOTHING := 10.0
const SNAP_PX := 160.0
const BODY_SIZE := Vector2(66, 30)
const CABIN_SIZE := Vector2(30, 24)
const BAR_SIZE := Vector2(8, 22)
const HEADLIGHT_REACH := 120.0
const HEADLIGHT_HALF_WIDTH := 34.0
## Police livery (no matching theme token: car-only colours, kept here like the camera housing colours).
const BODY_COLOR := Color("#1d2a44")
const DOOR_COLOR := Color("#d9dde4")
const GLASS_COLOR := Color("#5b6b80")
const EDGE_COLOR := Color("#0b0f18")
const BAR_RED := Color("#e0322a")
const BAR_BLUE := Color("#2f6bff")
const BAR_OFF := Color("#3a3f4a")
const BEAM_COLOR := Color(1.0, 0.95, 0.75, 0.16)
const HEADLAMP_COLOR := Color("#fff4c8")
const STEADY_ALPHA := 0.45
const LIGHT_RADIUS_PX := 150.0
const BAR_LIGHT_RADIUS_PX := 260.0
const HEADLIGHT_ENERGY := 0.9
const BAR_ENERGY := 1.4

## Replicated state (host writes through `host_place` / `set_mode`).
var net_position: Vector2 = Vector2.ZERO
var net_heading: Vector2 = Vector2.RIGHT
var mode: int = PoliceRules.Mode.HIDDEN
var lights: bool = false

var _heading: Vector2 = Vector2.RIGHT
var _clock: float = 0.0
var _bar_light: PointLight2D = null
var _head_lights: Array[PointLight2D] = []

static var _glow: GradientTexture2D = null


func _ready() -> void:
	add_child(_make_sync())
	for side: float in [-1.0, 1.0]:
		var l: PointLight2D = _make_light(HEADLAMP_COLOR, LIGHT_RADIUS_PX, HEADLIGHT_ENERGY)
		l.position = Vector2(BODY_SIZE.x * 0.5 + 40.0, side * 9.0)
		add_child(l)
		_head_lights.append(l)
	_bar_light = _make_light(BAR_RED, BAR_LIGHT_RADIUS_PX, BAR_ENERGY)
	add_child(_bar_light)
	_apply_pose()


func _process(delta: float) -> void:
	_clock += delta
	if not _is_host():
		if position.distance_to(net_position) > SNAP_PX:
			position = net_position
		else:
			position = position.lerp(net_position, 1.0 - exp(-SMOOTHING * delta))
		if not net_heading.is_zero_approx():
			_heading = _heading.slerp(net_heading.normalized(), 1.0 - exp(-SMOOTHING * delta)).normalized()
	_apply_pose()
	queue_redraw()


## Host: pose of the car (global position, heading).
func host_place(at: Vector2, heading: Vector2) -> void:
	global_position = at
	net_position = position
	if not heading.is_zero_approx():
		_heading = heading.normalized()
		net_heading = _heading


## Host: mode and light bar.
func set_mode(next_mode: int, bar_on: bool) -> void:
	if mode != next_mode:
		mode = next_mode
	if lights != bar_on:
		lights = bar_on


func heading() -> Vector2:
	return _heading


func dump() -> Dictionary:
	return {"mode": PoliceRules.MODE_NAMES[clampi(mode, 0, PoliceRules.MODE_NAMES.size() - 1)], "lights": lights,
		"pos": [snappedf(global_position.x, 1.0), snappedf(global_position.y, 1.0)]}


func _apply_pose() -> void:
	visible = mode != PoliceRules.Mode.HIDDEN
	rotation = _heading.angle()
	var phase: int = PoliceRules.light_phase(_clock, GameSettings.reduced_motion())
	if _bar_light != null:
		_bar_light.visible = visible and lights
		_bar_light.color = BAR_RED if phase == 0 else BAR_BLUE
		_bar_light.energy = BAR_ENERGY * (STEADY_ALPHA if phase < 0 else 1.0)
	for l: PointLight2D in _head_lights:
		l.visible = visible


func _draw() -> void:
	if mode == PoliceRules.Mode.HIDDEN:
		return
	var half: Vector2 = BODY_SIZE * 0.5
	# Headlight beams (ahead of the nose).
	var nose: float = half.x
	draw_colored_polygon(PackedVector2Array([Vector2(nose, -8), Vector2(nose + HEADLIGHT_REACH, -HEADLIGHT_HALF_WIDTH),
		Vector2(nose + HEADLIGHT_REACH, HEADLIGHT_HALF_WIDTH), Vector2(nose, 8)]), BEAM_COLOR)
	# Body + white doors + glass.
	draw_rect(Rect2(-half, BODY_SIZE), BODY_COLOR)
	draw_rect(Rect2(Vector2(-10, -half.y), Vector2(24, BODY_SIZE.y)), DOOR_COLOR)
	draw_rect(Rect2(-CABIN_SIZE * 0.5 + Vector2(2, 0), CABIN_SIZE), GLASS_COLOR)
	draw_rect(Rect2(-half, BODY_SIZE), EDGE_COLOR, false, 2.0)
	# Headlamps and tail lamps.
	for side: float in [-1.0, 1.0]:
		draw_rect(Rect2(Vector2(nose - 4, side * 10.0 - 3.0), Vector2(4, 6)), HEADLAMP_COLOR)
		draw_rect(Rect2(Vector2(-half.x, side * 10.0 - 3.0), Vector2(3, 6)), BAR_RED.darkened(0.3))
	# Light bar on the roof: two halves.
	var bar := Rect2(-BAR_SIZE * 0.5, BAR_SIZE)
	var phase: int = PoliceRules.light_phase(_clock, GameSettings.reduced_motion())
	var red: Color = BAR_OFF
	var blue: Color = BAR_OFF
	if lights:
		if phase < 0:
			red = Color(BAR_RED, STEADY_ALPHA)
			blue = Color(BAR_BLUE, STEADY_ALPHA)
		else:
			red = BAR_RED if phase == 0 else BAR_RED.darkened(0.6)
			blue = BAR_BLUE if phase == 1 else BAR_BLUE.darkened(0.6)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x, bar.size.y * 0.5)), red)
	draw_rect(Rect2(bar.position + Vector2(0, bar.size.y * 0.5), Vector2(bar.size.x, bar.size.y * 0.5)), blue)
	draw_rect(bar, EDGE_COLOR, false, 1.0)


static func glow_texture() -> GradientTexture2D:
	if _glow == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128
	return _glow


static func _make_light(color: Color, radius: float, energy: float) -> PointLight2D:
	var l := PointLight2D.new()
	l.texture = glow_texture()
	l.texture_scale = radius / 64.0
	l.color = color
	l.energy = energy
	l.visible = false
	return l


func _is_host() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


func _make_sync() -> MultiplayerSynchronizer:
	var config := SceneReplicationConfig.new()
	for prop: String in [".:net_position", ".:net_heading", ".:mode", ".:lights"]:
		var path := NodePath(prop)
		config.add_property(path)
		config.property_set_spawn(path, false)
		config.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	var sync := MultiplayerSynchronizer.new()
	sync.name = SYNC_NAME
	sync.delta_interval = SYNC_INTERVAL
	sync.replication_config = config
	return sync
