class_name CameraRules
extends RefCounted
## Security camera rules (US-055; GDD §9.1 T2 "kamera T2'de öğretilir", sahte kamera, DVR). Node-free: plain values only (KR-003).
## The camera node (entities/security/security_camera.gd) gathers the inputs on the host (cone, line of sight, the player's context)
## and applies the results; visuals only read the replicated state.
## - Sweep: the view swings between -SWEEP_HALF_DEG and +SWEEP_HALF_DEG around its base direction in SWEEP_PERIOD_S per round trip,
##   resting SWEEP_DWELL_S at each end (smooth ease between the ends). Derived from one clock value (`sweep_offset(t)`), so every
##   peer draws the same angle from the replicated clock.
## - Cone: CONE_HALF_DEG half angle, CONE_RANGE_PX reach (PerceptionRules.in_cone geometry); walls/closed doors are the node's raycast.
## - Crime: a player is "in the act" (`is_criminal`) when carrying a bag, inside the staff side or back room, holding a non-innocent
##   interaction (register/drawer/lock) or while the alert ladder is >= CRIME_ALERT_LEVEL. Anyone else is ignored (no fill at all).
## - Fill: an in-the-act player in the cone fills the camera's meter to 1 in SEE_FILL_S; without one it drains at DRAIN_PER_S. A full
##   meter is a sighting ("Kamera gördü"); the same camera does not report the same player again for RESEE_COOLDOWN_S.
## - DVR: holding the DVR for DVR_HOLD_S wipes the recordings: every real camera is off for DVR_OFF_S (no cone, no LED, no detection)
##   and the job's camera recognitions are cleared.

const SWEEP_HALF_DEG := 50.0
const SWEEP_PERIOD_S := 5.0
const SWEEP_DWELL_S := 0.8
const CONE_HALF_DEG := 30.0
const CONE_RANGE_PX := 260.0
const SEE_FILL_S := 0.8
const DRAIN_PER_S := 1.5
const RESEE_COOLDOWN_S := 8.0
const CRIME_ALERT_LEVEL := 2
const DVR_HOLD_S := 4.0
const DVR_OFF_S := 25.0
## Suspicion handed to the shop owner when a camera sees someone (the witness "tell" path, US-016: same size as a civilian's tell).
const OWNER_REPORT_SUSPICION := 60.0
## LED blink period (s; on for the first half). Under reduced motion the LED stays lit.
const LED_BLINK_S := 1.0


## Sweep offset (radians) at clock `t`: +half -> rest -> ease to -half -> rest -> ease to +half. `period` is the full round trip.
static func sweep_offset(t: float, half_deg: float = SWEEP_HALF_DEG, period: float = SWEEP_PERIOD_S,
		dwell: float = SWEEP_DWELL_S) -> float:
	var half: float = deg_to_rad(half_deg)
	if period <= 0.0:
		return 0.0
	var rest: float = clampf(dwell, 0.0, period * 0.5)
	var travel: float = maxf(period * 0.5 - rest, 0.0)
	var phase: float = fposmod(t, period)
	var leg: float = period * 0.5
	var from: float = half
	var to: float = -half
	if phase >= leg:
		phase -= leg
		from = -half
		to = half
	if phase < rest or travel <= 0.0:
		return from
	var k: float = clampf((phase - rest) / travel, 0.0, 1.0)
	return lerpf(from, to, smoothstep(0.0, 1.0, k))


## View direction at clock `t` for a camera whose base direction is `base` (unit vector).
static func facing_at(base: Vector2, t: float) -> Vector2:
	if base.is_zero_approx():
		return Vector2.ZERO
	return base.normalized().rotated(sweep_offset(t))


## Base direction from the camera's spot toward `aim` (the map's Register); `fallback` if there is no aim or it is on the spot.
static func base_direction(at: Vector2, aim: Vector2, fallback: Vector2 = Vector2.DOWN) -> Vector2:
	if not aim.is_finite() or at.distance_to(aim) < 1.0:
		return fallback.normalized()
	return (aim - at).normalized()


## Whether `target` is inside the cone (no line of sight here).
static func in_view(at: Vector2, facing: Vector2, target: Vector2) -> bool:
	return PerceptionRules.in_cone(at, facing, CONE_HALF_DEG, CONE_RANGE_PX, target)


## Whether a player is "in the act" for a camera (see the header).
static func is_criminal(carrying_bag: bool, zone: CivilianRules.Zone, interaction: CivilianRules.Interaction,
		alert_level: int) -> bool:
	if carrying_bag or alert_level >= CRIME_ALERT_LEVEL:
		return true
	if zone == CivilianRules.Zone.STAFF or zone == CivilianRules.Zone.BACKROOM:
		return true
	return interaction != CivilianRules.Interaction.NONE


## One fill step: up toward 1 in SEE_FILL_S while `seeing` (an in-the-act player in view), drains otherwise. Clamped to [0, 1].
static func fill_step(fill: float, seeing: bool, delta: float) -> float:
	var d: float = maxf(delta, 0.0)
	if seeing:
		return minf(fill + d / SEE_FILL_S, 1.0)
	return maxf(fill - d * DRAIN_PER_S, 0.0)


## Whether the meter is full (a sighting).
static func is_full(fill: float) -> bool:
	return fill >= 1.0 - PerceptionRules.EPSILON


## Remaining DVR off time after `delta`.
static func off_step(off_left: float, delta: float) -> float:
	return maxf(off_left - maxf(delta, 0.0), 0.0)


## LED lit at clock `t`: never for a fake or a switched-off camera; steady under reduced motion; blinks otherwise.
static func led_lit(fake: bool, off: bool, t: float, reduced_motion: bool) -> bool:
	if fake or off:
		return false
	if reduced_motion:
		return true
	return fposmod(t, LED_BLINK_S) < LED_BLINK_S * 0.5
