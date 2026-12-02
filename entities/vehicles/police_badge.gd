class_name PoliceBadge
extends Node2D
## Police officer marker (US-059): drawn over a chaser spawned from the police car (Chaser.police). Visual only: a navy cap with a
## peak and a small blinking blue/red shoulder light (steady under reduced motion; PoliceRules.light_phase). Does not touch NpcVisual.

const NODE_NAME := &"PoliceBadge"
const CAP_OFFSET := Vector2(0, -2)
const CAP_RADIUS := 8.0
const PEAK_SIZE := Vector2(12, 4)
const LIGHT_OFFSET := Vector2(10, -12)
const LIGHT_RADIUS := 3.5
const CAP_COLOR := Color("#1d2a44")
const PEAK_COLOR := Color("#0b0f18")
const STAR_COLOR := Color("#e9dd4f")

var _clock: float = 0.0


static func attach(host: Node2D) -> PoliceBadge:
	var existing: Node = host.get_node_or_null(NodePath(String(NODE_NAME)))
	if existing != null:
		return existing as PoliceBadge
	var badge := PoliceBadge.new()
	badge.name = NODE_NAME
	badge.z_index = 1
	host.add_child(badge)
	return badge


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func _draw() -> void:
	draw_circle(CAP_OFFSET, CAP_RADIUS, CAP_COLOR)
	draw_rect(Rect2(CAP_OFFSET + Vector2(-PEAK_SIZE.x * 0.5, CAP_RADIUS - 3.0), PEAK_SIZE), PEAK_COLOR)
	draw_circle(CAP_OFFSET + Vector2(0, -2), 2.0, STAR_COLOR)
	var phase: int = PoliceRules.light_phase(_clock, GameSettings.reduced_motion())
	var tint: Color = PoliceCar.BAR_RED if phase == 0 else PoliceCar.BAR_BLUE
	if phase < 0:
		tint = Color(PoliceCar.BAR_BLUE, PoliceCar.STEADY_ALPHA)
	draw_circle(LIGHT_OFFSET, LIGHT_RADIUS, tint)
