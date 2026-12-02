class_name LockTuning
extends Resource
## Lock-pick mini game tuning (US-060, KR-050 hızlı dal; GDD §7 "T1 maymuncuk T1 kilidi 6 sn'de açar", §2 ilke 5; mimari.md S10 tuning-file
## pattern). Single source is `data/lock_tuning.tres`; defaults here are neutral. Rules are node-free in `LockpickRules` / `LockpickRun`
## (core/); readers: Door (host validation, lock state), LockpickGauge (the world-space gauge).
## Which doors are locked and at which tier is data too (`door_tiers`: Props node name -> tier, e.g. BackDoor 1); levels carry no lock data.

const PATH := "res://data/lock_tuning.tres"

@export_group("Kilit")
## Props node name -> lock tier (>= 1). A door not listed is never locked.
@export var door_tiers: Dictionary = {}
## Slow fallback: holding E without playing the mini game opens the lock after this long (s), so nobody gets stuck.
@export_range(0.0, 60.0, 0.5, "suffix:s") var auto_open_sec: float = 0.0

@export_group("Kademeler")
## Per tier (index 0 = tier 1; the last entry repeats for higher tiers): pins to seat, sweet-spot width (fraction of the dial, 0..1),
## needle speed (full back-and-forth cycles per second).
@export var pins_by_tier: PackedInt32Array = PackedInt32Array()
@export var width_by_tier: PackedFloat32Array = PackedFloat32Array()
@export var speed_by_tier: PackedFloat32Array = PackedFloat32Array()

@export_group("Iskalama")
## Wait after a missed press (s) before the pin can be tried again.
@export_range(0.0, 3.0, 0.05, "suffix:s") var miss_lockout_sec: float = 0.0
## Noise of a missed press (px). NoiseProfile.KIND_LOCKPICK's radius (`lockpick_radius`) is the source of truth; this is the fallback.
@export_range(0.0, 512.0, 1.0, "suffix:px") var miss_noise_px: float = 0.0

@export_group("Sunucu doğrulama")
## Host: reports closer together than this are refused (the client cannot skip the game with a burst of RPCs) (s).
@export_range(0.0, 2.0, 0.01, "suffix:s") var min_report_gap_sec: float = 0.0

@export_group("Erişilebilirlik / bot")
## Needle speed multiplier under reduced motion.
@export_range(0.1, 1.0, 0.05) var reduced_motion_speed_scale: float = 1.0
## Auto player (bot-driven process): presses once the needle is this close to the sweet-spot centre, as a fraction of the width (0.5 = edge).
@export_range(0.0, 0.5, 0.01) var bot_aim_fraction: float = 0.0
## Auto player: pause after each pin event before it may press again (s; reaction time).
@export_range(0.0, 2.0, 0.05, "suffix:s") var bot_reaction_sec: float = 0.0

static var _default: LockTuning = null


## `data/lock_tuning.tres` (loaded once per process).
static func load_default() -> LockTuning:
	if _default == null:
		_default = load(PATH) as LockTuning
		if _default == null:
			push_error("LockTuning: %s yüklenemedi" % PATH)
			_default = LockTuning.new()
	return _default


## Lock tier of a Props node name; 0 = not locked.
func tier_of(door_name: String) -> int:
	for key: Variant in door_tiers:
		if String(key) == door_name:
			return maxi(int(door_tiers[key]), 0)
	return 0


func pins_for(tier: int) -> int:
	return maxi(_int_at(pins_by_tier, tier, 3), 1)


func width_for(tier: int) -> float:
	return clampf(_float_at(width_by_tier, tier, 0.25), 0.04, 0.9)


func speed_for(tier: int) -> float:
	return maxf(_float_at(speed_by_tier, tier, 1.0), 0.05)


static func _int_at(values: PackedInt32Array, tier: int, fallback: int) -> int:
	if values.is_empty():
		return fallback
	return values[clampi(tier - 1, 0, values.size() - 1)]


static func _float_at(values: PackedFloat32Array, tier: int, fallback: float) -> float:
	if values.is_empty():
		return fallback
	return values[clampi(tier - 1, 0, values.size() - 1)]
