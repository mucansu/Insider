class_name LagTuning
extends Resource
## Staleness allowance and catch dead reckoning (IS-057, KR-049; mimari.md S2, S10 tuning-file pattern). Single source is
## `data/lag_tuning.tres`; defaults here are neutral. Rules are node-free in `LagRules` (core/lag_rules.gd); readers: Suspicion
## (minimum allowance), CivilianSenses (per-player allowance, catch position).

const PATH := "res://data/lag_tuning.tres"

## Detection allowance in the player's favour: `clamp(max(pay_min, staleness + pay_margin), pay_min, pay_max)` (s).
@export_range(0.0, 1.0, 0.01, "suffix:s") var pay_min_sec: float = 0.0
@export_range(0.0, 1.0, 0.01, "suffix:s") var pay_margin_sec: float = 0.0
@export_range(0.0, 1.0, 0.01, "suffix:s") var pay_max_sec: float = 0.0
## Catch/hold contact: dead reckoning along the newest velocity, at most this far ahead (s).
@export_range(0.0, 1.0, 0.01, "suffix:s") var lead_max_sec: float = 0.0


static func load_default() -> LagTuning:
	return load(PATH) as LagTuning


## Rule parameters (LagRules.Params).
func rules_params() -> LagRules.Params:
	var p := LagRules.Params.new()
	p.pay_min = pay_min_sec
	p.pay_margin = pay_margin_sec
	p.pay_max = pay_max_sec
	p.lead_max = lead_max_sec
	return p
