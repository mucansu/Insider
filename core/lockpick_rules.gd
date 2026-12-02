class_name LockpickRules
extends RefCounted
## Lock-pick rules (US-060; GDD §7 tools, §2 principle 5 noise is currency; mimari.md S2): node-free helpers around the mini game
## (`LockpickRun`) and the host's report check. Numbers live in `data/lock_tuning.tres` (`LockTuning`).
## Authority (S2): the client plays the timing and reports each pin attempt (`ok`, pins seated after it) to the host; the host only
## checks that the reporter is the lock holder, the report order (pins go up by one), and the pacing (`min_report_gap_sec`). The door
## opens through the normal interaction completion on the host.

## Text key of the locked door's prompt (E line; the hint also names the pin key, S9).
const PROMPT_KEY := "INTERACT_DOOR_PICK"

## Whether the lock state and the mini game are enabled in this process: set by main.gd for a normal (human) run; off in unit tests and in
## bot/automation processes (net scenarios keep the instant back door, KR-050 "mevcut senaryoları bozma"). The host's value decides which
## doors start locked; clients take the state from the host's replicated `locked`.
static var active: bool = false

## Host report check result.
enum Result { OK, NOT_HOLDER, NOT_LOCKED, BAD_ORDER, TOO_FAST }


## Needle position (0..1) of a back-and-forth sweep: `phase` counts full cycles (0 -> 1 -> 0).
static func needle_at(phase: float) -> float:
	var f: float = phase - floorf(phase)
	return f * 2.0 if f < 0.5 else (1.0 - f) * 2.0


## Whether `pos` is inside the sweet spot (centre `center`, total width `width`).
static func in_zone(pos: float, center: float, width: float) -> bool:
	return absf(pos - center) <= width * 0.5


## Speed with the reduced-motion setting applied.
static func effective_speed(base: float, reduced_motion: bool, scale: float) -> float:
	return base * scale if reduced_motion else base


## Host: checks one pin report. `pins_now` = pins the host has seated; `claimed` = pins seated after the reported attempt; `ok` = the
## attempt was a hit; `since_last` = host time since the previous report (or since the lock was grabbed); `holder_ok` = the reporter holds
## the lock; `locked` = the door is locked and closed.
static func check_report(pins_now: int, pin_count: int, ok: bool, claimed: int, since_last: float, min_gap: float,
		holder_ok: bool, locked: bool) -> Result:
	if not holder_ok:
		return Result.NOT_HOLDER
	if not locked:
		return Result.NOT_LOCKED
	var expected: int = pins_now + 1 if ok else pins_now
	if claimed != expected or expected > pin_count:
		return Result.BAD_ORDER
	if since_last < min_gap:
		return Result.TOO_FAST
	return Result.OK
