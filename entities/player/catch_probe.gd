class_name CatchProbe
extends RefCounted
## Catch decision measurement (IS-057 AC3; KR-049 player criterion; dump `player_states.<peer>.catch`). Node-free.
## - Host (the remote copy the NPC decided about): `decision` = led spot, net position, age, lead, applied allowance, speed.
## - Local copy (automation only): a short trail of its own global positions; when the host's hold/catch reaches it, `seen` = where it
##   was one downlink latency (ping / 2) earlier, i.e. at the host's decision moment as the client saw itself. The net scenario
##   compares the host's `spot` with the client's `seen` (<= 1 tile at 150 and 300 ms).

## Trail kept (s); well past a 300 ms RTT plus a frame.
const TRAIL_SEC := 1.0

## Host side: last hold/catch decision against this player (empty if none).
var decision: Dictionary = {}
## Local side: own position at the decision moment (empty until held/caught).
var seen: Dictionary = {}

var _times: PackedFloat64Array = PackedFloat64Array()
var _points: PackedVector2Array = PackedVector2Array()


## Local: appends a trail point (time ascending, s) and drops points older than TRAIL_SEC.
func record(t: float, pos: Vector2) -> void:
	_times.append(t)
	_points.append(pos)
	var cut: int = 0
	while cut < _times.size() - 1 and _times[cut] < t - TRAIL_SEC:
		cut += 1
	if cut > 0:
		_times = _times.slice(cut)
		_points = _points.slice(cut)


## Trail position at time `t` (linear between points; clamped to the ends); INF if the trail is empty.
func position_at(t: float) -> Vector2:
	if _times.is_empty():
		return Vector2.INF
	if t <= _times[0]:
		return _points[0]
	for i: int in range(1, _times.size()):
		if t <= _times[i]:
			var span: float = _times[i] - _times[i - 1]
			var w: float = (t - _times[i - 1]) / span if span > 0.0 else 1.0
			return _points[i - 1].lerp(_points[i], w)
	return _points[_points.size() - 1]


## Local: the hold/catch reached this copy at `now`; the first one is kept (`ping_ms` < 0 = unknown -> 0).
func note_stop(now: float, ping_ms: int) -> void:
	if not seen.is_empty():
		return
	var back: float = maxf(float(ping_ms), 0.0) * 0.0005
	var at: Vector2 = position_at(now - back)
	if not at.is_finite():
		return
	seen = {"seen": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)], "ping_ms": ping_ms}


## Host: decision record (positions global); the first one is kept (the local `seen` is the first stop too).
func note_decision(spot: Vector2, net_pos: Vector2, age: float, lead: float, lag_s: float, velocity: Vector2) -> void:
	if not decision.is_empty():
		return
	decision = {
		"spot": [snappedf(spot.x, 0.1), snappedf(spot.y, 0.1)],
		"net": [snappedf(net_pos.x, 0.1), snappedf(net_pos.y, 0.1)],
		"age_ms": roundi(age * 1000.0),
		"lead_ms": roundi(lead * 1000.0),
		"lag_s": snappedf(lag_s, 0.01),
		"speed": roundi(velocity.length()),
	}


## Dump view: host decision and/or local `seen` (empty if neither).
func state() -> Dictionary:
	var out: Dictionary = decision.duplicate()
	out.merge(seen)
	return out
