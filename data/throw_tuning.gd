class_name ThrowTuning
extends Resource
## Bottle throw tuning (US-056, KR-050 hızlı dal; GDD §6 ses/dikkat dağıtma; mimari.md S10 tuning-file pattern). Single source is
## `data/throw_tuning.tres`; defaults here are neutral. Rules are node-free in `ThrowRules` (core/throw_rules.gd); readers: PlayerThrow
## (aim, host validation, landing), ThrowAimVisual (arc), ThrownBottle (flight).

const PATH := "res://data/throw_tuning.tres"

@export_group("Nişan")
## Landing distance from the thrower (px): the cursor distance (mouse) or the hold time (stick/keyboard) picks a point in [min, max].
@export_range(0.0, 1024.0, 1.0, "suffix:px") var min_range: float = 0.0
@export_range(0.0, 1024.0, 1.0, "suffix:px") var max_range: float = 0.0
## Without a cursor: holding this long reaches `max_range` (s).
@export_range(0.0, 5.0, 0.05, "suffix:s") var hold_ramp_sec: float = 0.0
## S2 tolerance: the host accepts a target this far beyond `max_range` from its latest known position (then clamps) (px).
@export_range(0.0, 256.0, 1.0, "suffix:px") var range_tolerance: float = 0.0

@export_group("Uçuş")
## Flight time at `min_range` and `max_range` (s; linear between).
@export_range(0.0, 3.0, 0.01, "suffix:s") var flight_min_sec: float = 0.0
@export_range(0.0, 3.0, 0.01, "suffix:s") var flight_max_sec: float = 0.0
## Visual arc peak at `max_range` (px; scales with the distance; visual only).
@export_range(0.0, 256.0, 1.0, "suffix:px") var arc_peak_px: float = 0.0

@export_group("Kırılma")
## Noise of the break (px) and its kind (S8; a distraction kind the owner LISTENs to: StoreToolsTuning.DISTRACTION_KINDS).
@export_range(0.0, 2048.0, 1.0, "suffix:px") var noise_px: float = 0.0
@export var noise_kind: StringName = &""
## An NPC that sees the thrower at the throw adds this much suspicion to the thrower ("görülmeden at").
@export_range(0.0, 100.0, 1.0) var seen_suspicion: float = 0.0
## A landing this close to an NPC hits it (px): that NPC's suspicion of the thrower goes up by `hit_suspicion` (no stun, KR-006).
@export_range(0.0, 128.0, 1.0, "suffix:px") var hit_radius: float = 0.0
@export_range(0.0, 200.0, 1.0) var hit_suspicion: float = 0.0


static func load_default() -> ThrowTuning:
	return load(PATH) as ThrowTuning
