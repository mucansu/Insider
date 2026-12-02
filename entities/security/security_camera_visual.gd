class_name SecurityCameraVisual
extends Node2D
## Security camera drawing (US-055; KR-003: reads the parent SecurityCamera's state only). Cone = the IS-096 family (fill only, a
## faint edge): calm ThemeTokens.ACCENT while sweeping, GAMEPLAY_ALERT while it is filling on / watching a player; clipped by walls
## (a local line-of-sight ray per cone segment, drawing only). Body: small housing with a lens toward the view; a red LED that
## blinks (steady under GameSettings.reduced_motion; never on a fake or a switched-off camera). A small meter above the camera
## while it fills. A switched-off camera (DVR wipe) draws no cone and a dim body.

const SEGMENTS := 14
const CALM_ALPHA := 0.13
const WATCH_ALPHA := 0.30
const EDGE_ALPHA := 0.35
const BODY_SIZE := Vector2(14.0, 10.0)
const LENS_LEN := 8.0
const LED_RADIUS := 2.5
const METER_SIZE := Vector2(22.0, 4.0)
const METER_OFFSET := Vector2(0.0, -16.0)
const HOUSING := Color("#2a2d33")
const HOUSING_EDGE := Color("#868a92")

var _points := PackedVector2Array()


func _ready() -> void:
	z_index = 2


func _physics_process(_delta: float) -> void:
	_points = _cone_points()
	queue_redraw()


func _draw() -> void:
	var cam: SecurityCamera = get_parent() as SecurityCamera
	if cam == null:
		return
	var off: bool = cam.is_off()
	var watching: bool = cam.watch_peer != 0
	var tone: Color = ThemeTokens.GAMEPLAY_ALERT if watching else ThemeTokens.ACCENT
	if not off and _points.size() >= 3:
		draw_colored_polygon(_points, Color(tone, WATCH_ALPHA if watching else CALM_ALPHA))
		var edge: PackedVector2Array = _points.duplicate()
		edge.append(_points[0])
		draw_polyline(edge, Color(tone, EDGE_ALPHA if watching else EDGE_ALPHA * 0.5), 1.0)
	var face: Vector2 = cam.facing()
	var housing: Color = HOUSING.darkened(0.4) if off else HOUSING
	draw_line(Vector2.ZERO, face * LENS_LEN, HOUSING_EDGE.darkened(0.5) if off else HOUSING_EDGE, 3.0)
	draw_set_transform(Vector2.ZERO, face.angle(), Vector2.ONE)
	draw_rect(Rect2(-BODY_SIZE * 0.5, BODY_SIZE), housing)
	draw_rect(Rect2(-BODY_SIZE * 0.5, BODY_SIZE), HOUSING_EDGE.darkened(0.5) if off else HOUSING_EDGE, false, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if CameraRules.led_lit(cam.fake, off, cam.view_t(), GameSettings.reduced_motion()):
		draw_circle(Vector2.ZERO, LED_RADIUS, ThemeTokens.GAMEPLAY_ALERT)
	if not off and cam.fill > 0.0:
		var bar := Rect2(METER_OFFSET - METER_SIZE * 0.5, METER_SIZE)
		draw_rect(bar, Color(ThemeTokens.BG, 0.8))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(cam.fill, 0.0, 1.0), bar.size.y)), ThemeTokens.GAMEPLAY_ALERT)


## Cone outline (local): the camera, then each segment's reach clipped at the first sight blocker.
func _cone_points() -> PackedVector2Array:
	var out := PackedVector2Array()
	var cam: SecurityCamera = get_parent() as SecurityCamera
	if cam == null or not is_inside_tree():
		return out
	var face: Vector2 = cam.facing()
	if face.is_zero_approx():
		return out
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var origin: Vector2 = global_position
	var half: float = deg_to_rad(CameraRules.CONE_HALF_DEG)
	out.append(Vector2.ZERO)
	for i: int in SEGMENTS + 1:
		var dir: Vector2 = face.rotated(-half + 2.0 * half * i / SEGMENTS)
		var end: Vector2 = origin + dir * CameraRules.CONE_RANGE_PX
		var hit: Dictionary = SightLine.first_blocker(space, origin, end)
		if not hit.is_empty():
			end = hit["position"] as Vector2
		out.append(to_local(end))
	return out
