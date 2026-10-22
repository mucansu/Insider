class_name PuppetHoldPose
extends RefCounted
## Held / rescue pose (US-023a; GDD §14.1 puppet, oyun-hissi #3, KR-017): node-free, values only. While the owner holds the player
## the puppet hunches (squash), one hand is pulled toward the holder (the grabbed arm), the other flails up, and the body leans away
## from the holder with a struggle wiggle. On a PULL (rescue) the puppet staggers for STAGGER_SEC (<= 0.4 s): a decaying side wobble
## and a small hop. Also the countdown ring and "rescued" moment timing that PlayerHoldVisual draws. Reduced motion (GDD §14.1
## rule 5): wiggle, flail wobble, stagger, ring pulse, pop and rise off; the static pose (hunch, grabbed/raised hands, base lean)
## and the ring/text stay. Units: hands in puppet units (body transform), lean in rad, ring/text in px.

## Held: silhouette scale (hunched), base lean away from the holder (rad), struggle wiggle amplitude (rad) and rate (rad/s).
const HELD_SQUASH := 0.9
const HELD_LEAN := 0.12
const STRUGGLE_LEAN := 0.09
const STRUGGLE_RATE := 11.0
## Grabbed hand: reach toward the holder (units, x width), height and depth; flailing hand: side, height, wobble (units).
const GRAB_REACH := 13.0
const GRAB_Y := -13.0
const GRAB_DEPTH := 3.0
## (The flailing hand sits outside the head circle: hands are drawn before the head.)
const FLAIL_SIDE := 17.0
const FLAIL_Y := -25.0
const FLAIL_WOBBLE := 2.2
## A holder direction shorter than this counts as unknown (the facing is used).
const MIN_DIRECTION_SQ := 0.0001
## Below this |x| the holder is straight above/below: the free hand goes right.
const SIDE_EPSILON := 0.1

## Stagger after a rescue (s; AC2 <= 0.4 s), side wobble amplitude (rad) and count, hop as a share of PuppetTuning.jump_speed.
const STAGGER_SEC := 0.35
const STAGGER_LEAN := 0.3
const STAGGER_WOBBLES := 1.5
const STAGGER_HOP := 0.45

## Countdown ring pulse: scale bump right after each whole second ticks, over this share of the second.
const RING_PULSE := 0.18
const RING_PULSE_SPAN := 0.25
## "Rescued" moment: total time, fade at the end, pop time, rise (px).
const RESCUED_SEC := 1.2
const RESCUED_FADE := 0.4
const RESCUED_POP := 0.2
const RESCUED_RISE := 6.0


## Hand centres (units; body transform) while held, in PuppetBody.hands order [left, right]. `toward` = world direction to the holder
## (zero = unknown: the facing is used).
static func held_hands(face: Vector2, toward: Vector2, width: float, clock: float, reduced: bool) -> PackedVector2Array:
	var to: Vector2 = holder_dir(face, toward)
	var wob: float = 0.0 if reduced else sin(clock * STRUGGLE_RATE) * FLAIL_WOBBLE
	var grabbed := Vector2(to.x * GRAB_REACH * width, GRAB_Y + to.y * GRAB_DEPTH)
	var flail := Vector2(free_side(to) * FLAIL_SIDE * width + wob, FLAIL_Y - absf(wob) * 0.5)
	if grabbed.x <= flail.x:
		return PackedVector2Array([grabbed, flail])
	return PackedVector2Array([flail, grabbed])


## Body lean while held (rad, added to the spring lean): away from the holder + struggle wiggle (none under reduced motion).
static func held_lean(face: Vector2, toward: Vector2, clock: float, reduced: bool) -> float:
	var away: float = free_side(holder_dir(face, toward))
	var wiggle: float = 0.0 if reduced else sin(clock * STRUGGLE_RATE) * STRUGGLE_LEAN
	return away * HELD_LEAN + wiggle


## Stagger lean (rad) `age` s after the rescue; `side` +1 right / -1 left. 0 outside [0, STAGGER_SEC) and under reduced motion.
static func stagger_lean(age: float, side: float, reduced: bool) -> float:
	if reduced or not is_staggering(age):
		return 0.0
	var t: float = age / STAGGER_SEC
	return side * STAGGER_LEAN * sin(t * TAU * STAGGER_WOBBLES) * (1.0 - t)


static func is_staggering(age: float) -> bool:
	return age >= 0.0 and age < STAGGER_SEC


## Unit direction to the holder; the facing if unknown.
static func holder_dir(face: Vector2, toward: Vector2) -> Vector2:
	var to: Vector2 = toward if toward.length_squared() > MIN_DIRECTION_SQ else face
	return to.normalized() if to.length_squared() > MIN_DIRECTION_SQ else Vector2.DOWN


## Side away from the holder (+1 right, -1 left; right if the holder is straight above/below).
static func free_side(to: Vector2) -> float:
	return -signf(to.x) if absf(to.x) > SIDE_EPSILON else 1.0


# --- countdown ring and rescued moment (PlayerHoldVisual) ---

## Filled share of the ring (1 full .. 0 empty).
static func ring_fraction(left: float, window: float) -> float:
	if window <= 0.0:
		return 0.0
	return clampf(left / window, 0.0, 1.0)


## Number in the ring: whole seconds left rounded up (6..1, 0 at expiry).
static func ring_digit(left: float) -> int:
	return ceili(maxf(left, 0.0))


## Ring scale: a short bump right after each whole second ticks (1.0 under reduced motion or at 0).
static func ring_pulse(left: float, reduced: bool) -> float:
	if reduced or left <= 0.0:
		return 1.0
	var frac: float = left - floorf(left)
	if frac <= 0.0:
		return 1.0
	return 1.0 + RING_PULSE * clampf((frac - (1.0 - RING_PULSE_SPAN)) / RING_PULSE_SPAN, 0.0, 1.0)


static func is_rescued_visible(age: float) -> bool:
	return age >= 0.0 and age < RESCUED_SEC


## Text opacity of the "rescued" moment: 1, fading over the last RESCUED_FADE s.
static func rescued_alpha(age: float) -> float:
	if not is_rescued_visible(age):
		return 0.0
	return clampf((RESCUED_SEC - age) / RESCUED_FADE, 0.0, 1.0)


## Text pop scale (easeOutBack over RESCUED_POP; 1 under reduced motion).
static func rescued_scale(age: float, reduced: bool) -> float:
	if reduced:
		return 1.0
	return PuppetBody.ease_out_back(clampf(age / RESCUED_POP, 0.0, 1.0))


## Text rise (px, up; 0 under reduced motion).
static func rescued_rise(age: float, reduced: bool) -> float:
	if reduced or not is_rescued_visible(age):
		return 0.0
	return RESCUED_RISE * sin(clampf(age / RESCUED_SEC, 0.0, 1.0) * PI * 0.5)
