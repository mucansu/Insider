class_name Dvr
extends Node2D
## DVR recorder (US-055; set up by SecuritySystem at the `Dvr` marker on every peer). Child `Wipe` (Interactable, hold
## CameraRules.DVR_HOLD_S, not innocent: tampering for the civilian table) -> on the host `SecuritySystem.wipe(peer)`: real cameras off
## for CameraRules.DVR_OFF_S and this job's camera recognitions cleared. Offered only while the cameras are on (every peer derives
## `enabled` from the system's replicated `off_left`). Drawing reads state only: a dark box with a red "REC" dot while recording.

const BOX := Vector2(22.0, 14.0)
const BODY := Color("#2a2d33")
const EDGE := Color("#868a92")

@onready var _wipe: Interactable = $Wipe as Interactable


func _ready() -> void:
	z_index = 1
	_wipe.hold_time = CameraRules.DVR_HOLD_S
	_wipe.completed.connect(_on_wiped)


func _physics_process(_delta: float) -> void:
	var on: bool = not _is_off()
	if _wipe.enabled != on:
		_wipe.enabled = on
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(-BOX * 0.5, BOX)
	draw_rect(rect, BODY)
	draw_rect(rect, EDGE, false, 1.0)
	draw_rect(Rect2(rect.position + Vector2(3.0, BOX.y - 5.0), Vector2(BOX.x - 6.0, 2.0)), EDGE.darkened(0.3))
	if not _is_off():
		draw_circle(rect.position + Vector2(5.0, 4.0), 2.0, ThemeTokens.GAMEPLAY_ALERT)


func _is_off() -> bool:
	var system: SecuritySystem = get_parent() as SecuritySystem
	return system != null and system.is_off()


func _on_wiped(peer_id: int) -> void:
	var system: SecuritySystem = get_parent() as SecuritySystem
	if system != null:
		system.wipe(peer_id)
