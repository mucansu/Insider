class_name NightRain
extends CanvasLayer
## US-057: light rain for the night mode: thin slanted streaks over the screen + sparse ground ripples (screen space, drawn
## by hand: no particles, no textures). reduced_motion = off; low graphics = fewer drops. Not affected by the night tone.

const STREAKS := 110
const STREAKS_LOW := 40
const RIPPLES := 7
const RIPPLES_LOW := 2
const SLANT := Vector2(0.28, 1.0)
const COLOR := Color(0.72, 0.82, 1.0, 0.30)
const RIPPLE_COLOR := Color(0.75, 0.85, 1.0)
const RIPPLE_SEC := 0.7

var low_gfx: bool = false
var _canvas: Node2D
var _drops: Array = []
var _ripples: Array = []


class Canvas:
	extends Node2D
	var owner_rain: NightRain

	func _draw() -> void:
		owner_rain._paint(self)


func _ready() -> void:
	layer = 3
	name = "NightRain"
	if GameSettings.reduced_motion():
		set_process(false)
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var n: int = STREAKS_LOW if low_gfx else STREAKS
	for i: int in n:
		_drops.append({"p": Vector2(randf() * vp.x, randf() * vp.y), "v": 700.0 + randf() * 500.0, "l": 14.0 + randf() * 14.0})
	for i: int in (RIPPLES_LOW if low_gfx else RIPPLES):
		_ripples.append({"p": Vector2(randf() * vp.x, vp.y * (0.2 + randf() * 0.75)), "a": randf() * RIPPLE_SEC})
	var c: Canvas = Canvas.new()
	c.owner_rain = self
	_canvas = c
	add_child(c)


func _process(delta: float) -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var dir: Vector2 = SLANT.normalized()
	for d: Dictionary in _drops:
		var p: Vector2 = (d["p"] as Vector2) + dir * float(d["v"]) * delta
		if p.y > vp.y + 30.0 or p.x > vp.x + 30.0:
			p = Vector2(randf() * (vp.x + 200.0) - 200.0, -30.0)
		d["p"] = p
	for r: Dictionary in _ripples:
		r["a"] = float(r["a"]) + delta
		if float(r["a"]) > RIPPLE_SEC:
			r["a"] = 0.0
			r["p"] = Vector2(randf() * vp.x, vp.y * (0.2 + randf() * 0.75))
	_canvas.queue_redraw()


func _paint(c: Node2D) -> void:
	var dir: Vector2 = SLANT.normalized()
	for d: Dictionary in _drops:
		var p: Vector2 = d["p"]
		c.draw_line(p, p - dir * float(d["l"]), COLOR, 1.0)
	for r: Dictionary in _ripples:
		var k: float = float(r["a"]) / RIPPLE_SEC
		var col: Color = RIPPLE_COLOR
		col.a = 0.35 * (1.0 - k)
		var rad: float = 3.0 + 10.0 * k
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in 13:
			var a: float = TAU * float(i) / 12.0
			pts.append((r["p"] as Vector2) + Vector2(cos(a) * rad, sin(a) * rad * 0.4))
		c.draw_polyline(pts, col, 1.0)
