class_name LockpickRun
extends RefCounted
## One lock-pick attempt (US-060): the pin-by-pin mini game state, node-free (KR-003). The needle sweeps the dial back and forth; pressing
## the second action (Q / X) while it is inside the sweet spot seats the pin (next pin, new spot); a press outside resets the pin (needle
## to the start, new spot) and starts a short lockout. All pins seated = `done`. Timing is decided on the client (S2: the host only checks
## order and pacing of the reports, `LockpickRules.check_report`). Randomness is injected (a seed) so tests are deterministic.

enum Event { NONE, HIT, MISS }

## The sweet-spot centre stays in this band of the dial (fraction) so it is never at the very start (a spot under the needle at the
## reset would be free) nor on the edge.
const CENTER_MIN := 0.35
const CENTER_MAX_MARGIN := 0.02

var pins: int = 3
var width: float = 0.25
var speed: float = 1.0
var lockout_sec: float = 0.4

## Seated pins (0..pins), the sweet-spot centre of the current pin, needle phase (cycles; 0 = dial start), lockout left (s).
var seated: int = 0
var center: float = 0.5
var phase: float = 0.0
var lockout_left: float = 0.0
var hits: int = 0
var misses: int = 0
## Time since the last pin event (the bot's reaction pause).
var idle: float = 0.0

var _rng := RandomNumberGenerator.new()


func _init(pin_count: int = 3, sweet_width: float = 0.25, needle_speed: float = 1.0, miss_lockout: float = 0.4,
		seed_value: int = 1) -> void:
	pins = maxi(pin_count, 1)
	width = clampf(sweet_width, 0.04, 0.9)
	speed = maxf(needle_speed, 0.01)
	lockout_sec = maxf(miss_lockout, 0.0)
	_rng.seed = seed_value
	_new_spot()


## All pins seated.
func done() -> bool:
	return seated >= pins


## Needle position on the dial, 0..1 (triangle wave of the phase).
func needle() -> float:
	return LockpickRules.needle_at(phase)


func locked_out() -> bool:
	return lockout_left > 0.0


## Needle currently inside the sweet spot.
func in_zone() -> bool:
	return LockpickRules.in_zone(needle(), center, width)


## One time step: the lockout runs down, otherwise the needle moves.
func step(delta: float) -> void:
	if done():
		return
	idle += delta
	if lockout_left > 0.0:
		lockout_left = maxf(lockout_left - delta, 0.0)
		return
	phase += speed * delta


## The press (second action). Returns HIT (pin seated), MISS (reset + lockout) or NONE (during the lockout / when done).
func press() -> Event:
	if done() or locked_out():
		return Event.NONE
	idle = 0.0
	if in_zone():
		seated += 1
		hits += 1
		phase = 0.0
		_new_spot()
		return Event.HIT
	misses += 1
	phase = 0.0
	lockout_left = lockout_sec
	_new_spot()
	return Event.MISS


## Auto player (bot-driven process): true when it would press now - the needle is within `aim_fraction` x width of the spot centre and the
## reaction pause `reaction_sec` since the last event has passed.
func auto_wants_press(aim_fraction: float, reaction_sec: float) -> bool:
	if done() or locked_out() or idle < reaction_sec:
		return false
	return absf(needle() - center) <= width * aim_fraction


func _new_spot() -> void:
	var hi: float = maxf(1.0 - width * 0.5 - CENTER_MAX_MARGIN, CENTER_MIN)
	center = _rng.randf_range(CENTER_MIN, hi)
