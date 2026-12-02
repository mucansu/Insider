class_name NightAmbience
extends Node2D
## US-057: night mode. Added by `Level._ready` when the map has a `Night` marker (marker contract: no marker = nothing changes).
## CanvasModulate (deep blue-navy tone) + light pools: `Lamp1..n` cold white wide (~260 px, Lamp1 flickers slightly),
## `Glow1..n` warm/neon small (~140 px), a faint warm spill outside each `WindowLook` and a small personal light on the local
## player. No shadows (GL Compatibility, cheap). HUD/UI are CanvasLayers and unaffected. Rain: `NightRain` (reduced motion = off).
## Colours are local night constants (not tone-dependent; GAMEPLAY_* style).

const NIGHT_TONE := Color(0.50, 0.56, 0.86)
const LAMP_COLOR := Color(0.80, 0.88, 1.0)
const GLOW_COLOR := Color(1.0, 0.76, 0.32)
const WINDOW_COLOR := Color(1.0, 0.82, 0.5)
const PLAYER_COLOR := Color(0.95, 0.92, 0.85)
const LAMP_RADIUS := 320.0
const GLOW_RADIUS := 180.0
const WINDOW_RADIUS := 90.0
const PLAYER_RADIUS := 160.0
const TEX_SIZE := 256
const LAMP_ENERGY := 1.2
const GLOW_ENERGY := 1.15
const WINDOW_ENERGY := 0.5
const PLAYER_ENERGY := 0.55
## Additive haze drawn on top of every pool: lights multiply the (dark noir) floor colours, so without it a pool barely reads.
const HAZE_ALPHA := 0.12
const PLAYER_LIGHT := &"NightPlayerLight"

static var _tex: GradientTexture2D = null

var _modulate: CanvasModulate
var _flicker: PointLight2D = null
var _flicker_base: float = 1.0
var _t: float = 0.0
var _scan: float = 0.0
var _lights: Array[PointLight2D] = []


## Shared radial falloff texture (white centre -> transparent edge).
static func glow_texture() -> GradientTexture2D:
	if _tex == null:
		var g: Gradient = Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		_tex = GradientTexture2D.new()
		_tex.gradient = g
		_tex.fill = GradientTexture2D.FILL_RADIAL
		_tex.fill_from = Vector2(0.5, 0.5)
		_tex.fill_to = Vector2(1.0, 0.5)
		_tex.width = TEX_SIZE
		_tex.height = TEX_SIZE
	return _tex


static func make_light(color: Color, radius: float, energy: float) -> PointLight2D:
	var l: PointLight2D = PointLight2D.new()
	l.texture = glow_texture()
	l.texture_scale = radius * 2.0 / float(TEX_SIZE)
	l.color = color
	l.energy = energy
	l.shadow_enabled = false
	return l


## Additive glow sprite (same falloff): makes the pool visible on dark ground.
static func make_haze(color: Color, radius: float, alpha: float = HAZE_ALPHA) -> Sprite2D:
	var s: Sprite2D = Sprite2D.new()
	s.texture = glow_texture()
	s.scale = Vector2.ONE * (radius * 2.0 / float(TEX_SIZE))
	var m: CanvasItemMaterial = CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	s.material = m
	s.modulate = Color(color.r, color.g, color.b, alpha)
	return s


## Low graphics (`--low-gfx`): every other lamp and the window spill are dropped, less rain.
static func low_gfx() -> bool:
	var loop: SceneTree = Engine.get_main_loop() as SceneTree
	if loop == null:
		return false
	var args: Node = loop.root.get_node_or_null("Args")
	return args != null and bool(args.get("low_gfx"))


func setup(level: Node) -> void:
	name = "NightAmbience"
	_modulate = CanvasModulate.new()
	_modulate.name = "NightTone"
	_modulate.color = NIGHT_TONE
	add_child(_modulate)
	var low: bool = low_gfx()
	var lamps: Array = _markers(level, "Lamp")
	for i: int in lamps.size():
		if low and i % 2 == 1:
			continue
		var l: PointLight2D = _add_light(lamps[i], LAMP_COLOR, LAMP_RADIUS, LAMP_ENERGY)
		if _flicker == null:
			_flicker = l
			_flicker_base = l.energy
	for m: Node2D in _markers(level, "Glow"):
		_add_light(m, GLOW_COLOR, GLOW_RADIUS, GLOW_ENERGY)
	if not low:
		for m: Node2D in _markers(level, "WindowLook"):
			var l: PointLight2D = _add_light(m, WINDOW_COLOR, WINDOW_RADIUS, WINDOW_ENERGY)
			l.position += Vector2(0, 28)  # spill outwards (window looks sit on the pavement outside the glass)
	var rain: NightRain = NightRain.new()
	rain.low_gfx = low
	add_child(rain)


func _markers(level: Node, prefix: String) -> Array:
	var out: Array = []
	if level.has_method(&"marker_sequence"):
		out = level.call(&"marker_sequence", StringName(prefix))
	return out


func _add_light(at: Node2D, color: Color, radius: float, energy: float) -> PointLight2D:
	var l: PointLight2D = make_light(color, radius, energy)
	l.name = "Light_" + String(at.name)
	l.position = to_local(at.global_position)
	add_child(l)
	_lights.append(l)
	var haze: Sprite2D = make_haze(color, radius)
	haze.name = "Haze_" + String(at.name)
	haze.position = l.position
	add_child(haze)
	return l


func _process(delta: float) -> void:
	_t += delta
	if _flicker != null:
		var n: float = sin(_t * 23.0) * 0.5 + sin(_t * 7.3 + 1.7) * 0.5
		_flicker.energy = _flicker_base * (1.0 - 0.10 * absf(n) - (0.25 if fmod(_t, 6.0) < 0.12 else 0.0))
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.4
		_attach_player_light()


## Small personal light on the local player (reads the puppet in the dark). Duck typed: Game.local_player().
func _attach_player_light() -> void:
	var game: Node = get_node_or_null("/root/Game")
	if game == null or not game.has_method(&"local_player"):
		return
	var p: Node = game.call(&"local_player")
	if p == null or not is_instance_valid(p) or p.get_node_or_null(NodePath(PLAYER_LIGHT)) != null:
		return
	var l: PointLight2D = make_light(PLAYER_COLOR, PLAYER_RADIUS, PLAYER_ENERGY)
	l.name = PLAYER_LIGHT
	p.add_child(l)
