class_name PoliceRules
extends RefCounted
## T2 threat set rules (US-059; GDD §9.1 T2: "Çalışan ? -> ! -> düğmeye uzanır 1,5 sn (sindirme keser) -> sessiz alarm: polis"; §6.2
## T2 mapping 1 suspicion · 2 clerk panic (reaches, never shouts) · 3 silent alarm (countdown) · 5 police). Node-free (KR-003): the
## owner brain, the police dispatch and the car apply these; tuning in data/police_tuning.tres (PoliceTuning).
## - Reach (`Reach`): a detection on a silent-alarm map starts a reach instead of a shout. It presses after `reach_sec`; a shove stops
##   it (`stop`), and a sight-triggered reach also stops once the target has been out of sight for more than `lost_sight_s`. A stopped
##   reach may start again after `retry_s`; once pressed it never starts again (the police are called once per job).
## - Patrol: an in-the-act player (`patrol_suspect`: carrying a bag, or the alert ladder >= PATROL_ALERT_LEVEL - the camera rule
##   without the indoor rows) inside the car's cone (`in_patrol_view`) with a clear line of sight for `patrol_notice_s` stops the car
##   and calls the police at once.
## - Route: a polyline of level markers; `point_at` / `heading_at` walk it by distance, `run_in` / `run_out` extend its ends beyond the
##   map edge so the car drives in from / out to the end of the street.
## - Light bar: red/blue alternating every LIGHT_PERIOD_S; reduced motion -> steady (-1).

enum Mode { HIDDEN, PATROL, ARRIVE, PARKED }
enum ReachResult { NONE, PRESSED, STOPPED }

const MODE_NAMES: Array[StringName] = [&"hidden", &"patrol", &"arrive", &"parked"]
const PATROL_ALERT_LEVEL := 2
## How far beyond the first/last route point the car appears/disappears (px).
const EDGE_RUN_PX := 120.0
## Officers stand this far beside the parked car (px), spread along it.
const OFFICER_SIDE_PX := 34.0
const OFFICER_SPREAD_PX := 26.0
const LIGHT_PERIOD_S := 0.25


## The clerk's reach for the silent alarm button (one per owner; host).
class Reach:
	extends RefCounted
	var reach_sec: float = 1.5
	var lost_sight_s: float = 0.5
	var retry_s: float = 3.0
	## Target peer (0 = none: discovery / camera without a seen player).
	var peer: int = 0
	## Started by the clerk's own sight (sight loss stops it); camera/discovery reaches only stop on a shove.
	var by_sight: bool = false
	## Pressed this job (never again).
	var pressed: bool = false
	## Stops so far (dump).
	var stops: int = 0
	var _t: float = -1.0
	var _unseen: float = 0.0
	var _cool: float = 0.0

	func _init(reach_s: float = 1.5, lost_s: float = 0.5, retry_wait_s: float = 3.0) -> void:
		reach_sec = maxf(reach_s, 0.0)
		lost_sight_s = maxf(lost_s, 0.0)
		retry_s = maxf(retry_wait_s, 0.0)

	func active() -> bool:
		return _t >= 0.0

	func can_start() -> bool:
		return not pressed and not active() and _cool <= 0.0

	## Starts a reach at `target` (true if started).
	func start(target: int, sight: bool) -> bool:
		if not can_start():
			return false
		peer = target
		by_sight = sight and target != 0
		_t = 0.0
		_unseen = 0.0
		return true

	## 0..1 while reaching (0 if idle).
	func progress() -> float:
		if not active():
			return 0.0
		return 1.0 if reach_sec <= 0.0 else clampf(_t / reach_sec, 0.0, 1.0)

	## One step; `seen` = the clerk sees `peer` now. ReachResult.
	func step(delta: float, seen: bool) -> int:
		var d: float = maxf(delta, 0.0)
		_cool = maxf(_cool - d, 0.0)
		if not active():
			return ReachResult.NONE
		_t += d
		if by_sight:
			_unseen = 0.0 if seen else _unseen + d
			if _unseen > lost_sight_s:
				_end_stopped()
				return ReachResult.STOPPED
		if _t >= reach_sec:
			_t = -1.0
			pressed = true
			return ReachResult.PRESSED
		return ReachResult.NONE

	## A shove (or anything else) stops the reach; true if one was running.
	func stop() -> bool:
		if not active():
			return false
		_end_stopped()
		return true

	func cooldown_left() -> float:
		return _cool

	func _end_stopped() -> void:
		_t = -1.0
		_unseen = 0.0
		_cool = retry_s
		stops += 1


## Whether the patrol treats a player as in the act.
static func patrol_suspect(carrying_bag: bool, alert_level: int) -> bool:
	return carrying_bag or alert_level >= PATROL_ALERT_LEVEL


## Whether `target` is inside the patrol car's cone (no line of sight here).
static func in_patrol_view(at: Vector2, heading: Vector2, half_angle_deg: float, view_range: float, target: Vector2) -> bool:
	return PerceptionRules.in_cone(at, heading, half_angle_deg, view_range, target)


## Countdown after `delta` (< 0 = no countdown, stays; never below 0).
static func countdown_step(left: float, delta: float) -> float:
	if left < 0.0:
		return left
	return maxf(left - maxf(delta, 0.0), 0.0)


## Seconds to the next patrol pass for a roll in [0, 1).
static func next_patrol_s(roll: float, min_s: float, max_s: float) -> float:
	var lo: float = minf(min_s, max_s)
	var hi: float = maxf(min_s, max_s)
	return lerpf(lo, hi, clampf(roll, 0.0, 1.0))


static func path_length(points: PackedVector2Array) -> float:
	var total: float = 0.0
	for i: int in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total


## Point at distance `dist` along the polyline (clamped to its ends).
static func point_at(points: PackedVector2Array, dist: float) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	var left: float = maxf(dist, 0.0)
	for i: int in range(1, points.size()):
		var seg: float = points[i - 1].distance_to(points[i])
		if left <= seg and seg > 0.0:
			return points[i - 1].lerp(points[i], left / seg)
		left -= seg
	return points[points.size() - 1]


## Unit heading at distance `dist` (the segment being driven; RIGHT for a degenerate path).
static func heading_at(points: PackedVector2Array, dist: float) -> Vector2:
	var left: float = maxf(dist, 0.0)
	var last: Vector2 = Vector2.RIGHT
	for i: int in range(1, points.size()):
		var step: Vector2 = points[i] - points[i - 1]
		var seg: float = step.length()
		if seg <= 0.0:
			continue
		last = step / seg
		if left <= seg:
			return last
		left -= seg
	return last


## The polyline with its first point pushed EDGE_RUN_PX back (the car drives in from beyond the street's end).
static func run_in(points: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = points.duplicate()
	if out.size() >= 2:
		out.insert(0, out[0] + (out[0] - out[1]).normalized() * EDGE_RUN_PX)
	return out


## The polyline with its last point pushed EDGE_RUN_PX on (the car drives out beyond the street's end).
static func run_out(points: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = points.duplicate()
	var n: int = out.size()
	if n >= 2:
		out.append(out[n - 1] + (out[n - 1] - out[n - 2]).normalized() * EDGE_RUN_PX)
	return out


## Light bar phase at time `t`: 0 red, 1 blue; -1 steady (reduced motion).
static func light_phase(t: float, reduced_motion: bool) -> int:
	if reduced_motion:
		return -1
	return posmod(int(floorf(maxf(t, 0.0) / LIGHT_PERIOD_S)), 2)


## Where `count` officers get out beside a car at `at` facing `heading` (driver side first, spread along the car).
static func officer_spots(at: Vector2, heading: Vector2, count: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var h: Vector2 = heading.normalized() if not heading.is_zero_approx() else Vector2.RIGHT
	var side: Vector2 = h.orthogonal()
	for i: int in range(maxi(count, 0)):
		var sign_side: float = 1.0 if i % 2 == 0 else -1.0
		var along: float = (floorf(i / 2.0) - 0.5) * OFFICER_SPREAD_PX
		out.append(at + side * OFFICER_SIDE_PX * sign_side + h * along)
	return out
