class_name LagRules
extends RefCounted
## Staleness allowance and catch dead reckoning (IS-057, KR-049; S2 latency tolerance, GDD §12). Node-free; plain values only.
## The host decides about a remote player from its newest synchronised position, which is `staleness` s old: the uplink one-way
## latency (RTT/2) plus the time since that snapshot arrived (0..1 sync interval, longer after a loss).
## - Detection (sight/suspicion): no extrapolation, only a per-player allowance in the player's favour:
##   `pay = clamp(max(pay_min, staleness + pay_margin), pay_min, pay_max)`. Above the cap the "weak connection" indicator takes over.
## - Catch/hold contact only: dead reckoning `net_position + velocity x min(age, lead_max)`; if the line from the net position to the
##   led position hits a wall, the decision falls back to the net position (`catch_position`).
## Numbers come from `data/lag_tuning.tres` (LagTuning); defaults here are neutral.


## Rule parameters (value object; LagTuning.rules_params()).
class Params:
	extends RefCounted
	## Lower bound of the allowance (s; the GDD §12 0.2 s).
	var pay_min: float = 0.0
	## Margin added to the measured staleness (s).
	var pay_margin: float = 0.0
	## Upper bound of the allowance (s).
	var pay_max: float = 0.0
	## Dead reckoning: at most this far ahead (s).
	var lead_max: float = 0.0


## Age of the host's newest position of a remote player (s): uplink one-way latency (RTT/2) + time since the snapshot arrived.
## Negative inputs count as 0 (unknown RTT = 0: the host's own player, offline).
static func staleness(rtt_ms: float, since_arrival: float) -> float:
	return maxf(rtt_ms, 0.0) * 0.0005 + maxf(since_arrival, 0.0)


## Detection allowance for that staleness (s).
static func pay(p: Params, stale: float) -> float:
	var floor_s: float = maxf(p.pay_min, 0.0)
	return clampf(maxf(floor_s, maxf(stale, 0.0) + p.pay_margin), floor_s, maxf(p.pay_max, floor_s))


## Whether the staleness needs more than the capped allowance (the connection is weak; diagnostics/indicator).
static func over_cap(p: Params, stale: float) -> bool:
	return maxf(stale, 0.0) + p.pay_margin > p.pay_max


## Dead-reckoning time actually applied (s): the age, at most `lead_max`.
static func lead_time(p: Params, age: float) -> float:
	return clampf(age, 0.0, maxf(p.lead_max, 0.0))


## Led position for a catch decision: `pos + velocity x lead_time(age)`.
static func lead_position(p: Params, pos: Vector2, velocity: Vector2, age: float) -> Vector2:
	if not velocity.is_finite():
		return pos
	return pos + velocity * lead_time(p, age)


## Catch decision position: the led position, or the net position if the way there is blocked by a wall.
static func catch_position(net_pos: Vector2, led: Vector2, blocked: bool) -> Vector2:
	return net_pos if blocked else led
