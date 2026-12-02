class_name ThrowRules
extends RefCounted
## Bottle throw rules (US-056; node-free, primitives only, §6 core). Readers: PlayerThrow (aim, host validation, landing, NPC hit),
## ThrowAimVisual and ThrownBottle (arc). Numbers come from ThrowTuning (data/throw_tuning.tres).

const EPSILON := 0.001


## Landing distance (px) in [min_r, max_r]: the cursor distance with a mouse (`from_cursor`), otherwise the hold time ramp
## (0 s -> min_r, `ramp_sec` -> max_r).
static func aim_distance(min_r: float, max_r: float, cursor_dist: float, hold_sec: float, ramp_sec: float,
		from_cursor: bool) -> float:
	if from_cursor:
		return clampf(cursor_dist, min_r, max_r)
	var k: float = clampf(hold_sec / ramp_sec, 0.0, 1.0) if ramp_sec > EPSILON else 1.0
	return lerpf(min_r, max_r, k)


## Point `dist` px from `origin` toward `toward` (direction; zero -> down).
static func landing(origin: Vector2, toward: Vector2, dist: float) -> Vector2:
	var dir: Vector2 = toward.normalized() if toward.length() > EPSILON else Vector2.DOWN
	return origin + dir * dist


## `target` with its distance from `origin` clamped to [min_r, max_r] (direction kept; same point -> down).
static func clamp_target(origin: Vector2, target: Vector2, min_r: float, max_r: float) -> Vector2:
	var offset: Vector2 = target - origin
	return landing(origin, offset, clampf(offset.length(), min_r, max_r))


## Host check (S2): the requested target is within `max_r + tolerance` of the host-known thrower position.
static func within_range(origin: Vector2, target: Vector2, max_r: float, tolerance: float) -> bool:
	return origin.is_finite() and target.is_finite() and origin.distance_to(target) <= max_r + tolerance + EPSILON


## Flight time (s) for a throw of `dist` px: `min_sec` at min_r, `max_sec` at max_r, linear between (clamped).
static func flight_sec(dist: float, min_r: float, max_r: float, min_sec: float, max_sec: float) -> float:
	var k: float = clampf((dist - min_r) / (max_r - min_r), 0.0, 1.0) if max_r - min_r > EPSILON else 1.0
	return lerpf(min_sec, max_sec, k)


## Height (px) at flight fraction `t` (0..1) of an arc with `peak` px at the middle (parabola, 0 at both ends).
static func arc_height(t: float, peak: float) -> float:
	var c: float = clampf(t, 0.0, 1.0)
	return 4.0 * peak * c * (1.0 - c)


## Arc peak (px) of a throw of `dist` px: `peak_at_max` scaled by dist / max_r.
static func arc_peak(dist: float, max_r: float, peak_at_max: float) -> float:
	return peak_at_max * clampf(dist / max_r, 0.0, 1.0) if max_r > EPSILON else 0.0


## Drawn point at flight fraction `t`: ground point on from->to minus the height on screen (top-down: up = -y).
static func arc_point(from: Vector2, to: Vector2, t: float, peak: float) -> Vector2:
	return from.lerp(to, clampf(t, 0.0, 1.0)) - Vector2(0.0, arc_height(t, peak))


## Index of the nearest position within `radius` of `at` (-1 = no hit).
static func hit_index(at: Vector2, positions: Array[Vector2], radius: float) -> int:
	var best: int = -1
	var best_d: float = radius + EPSILON
	for i: int in positions.size():
		var d: float = at.distance_to(positions[i])
		if d <= best_d:
			best = i
			best_d = d
	return best


## Suspicion an NPC adds to the thrower: `amount` if it saw the thrower at the throw, else 0 ("görülmeden at").
static func seen_suspicion(seen: bool, amount: float) -> float:
	return maxf(amount, 0.0) if seen else 0.0
