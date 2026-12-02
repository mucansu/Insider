class_name PoliceTuning
extends Resource
## T2 threat set (US-059; GDD §9.1 T2 row, §6.2 "sessiz alarm sayacı T2'de başlar"): silent alarm button, police countdown, police car
## and the street patrol. Single source `data/police_tuning.tres`; per-map overridable through VenueTuning id `police` (IS-106). Off by
## default (`enabled` false): store_a/store_b keep the shout -> neighbours -> police-timer flow; a map turns it on with
## `tuning_overrides = {"police": {"enabled": true}}` (station_a). Rules are node-free in `PoliceRules` (core/police_rules.gd).

const PATH := "res://data/police_tuning.tres"

## Map flag: the clerk reaches for the silent alarm instead of shouting; police come by car; the patrol drives past.
@export var enabled: bool = false
## Seconds the clerk needs to reach and press the button under the counter (the third-hand window).
@export_range(0.0, 10.0, 0.1, "suffix:s") var reach_sec: float = 1.5
## Seconds the reach survives without seeing its target (sight-triggered reach only); longer -> the clerk gives up.
@export_range(0.0, 5.0, 0.1, "suffix:s") var reach_lost_sight_s: float = 0.5
## Seconds after a stopped reach before the clerk may try again.
@export_range(0.0, 30.0, 0.5, "suffix:s") var reach_retry_s: float = 3.0
## Police countdown after the silent alarm (s; HUD "Polis gelmesine").
@export_range(1.0, 600.0, 1.0, "suffix:s") var response_s: float = 60.0
## Responding car speed (px/s) and the patrol's cruising speed.
@export_range(10.0, 1000.0, 1.0, "suffix:px/s") var arrive_speed: float = 300.0
@export_range(10.0, 1000.0, 1.0, "suffix:px/s") var patrol_speed: float = 100.0
## First patrol pass after the job starts (s), then every [min, max] s (seeded).
@export_range(1.0, 1200.0, 1.0, "suffix:s") var first_patrol_s: float = 45.0
@export_range(1.0, 1200.0, 1.0, "suffix:s") var patrol_interval_min_s: float = 180.0
@export_range(1.0, 1200.0, 1.0, "suffix:s") var patrol_interval_max_s: float = 240.0
## Patrol view cone (from the car's heading): half angle (deg) and range (px); an in-the-act player in view for `patrol_notice_s` stops it.
@export_range(1.0, 180.0, 1.0) var patrol_half_angle_deg: float = 55.0
@export_range(32.0, 2048.0, 1.0, "suffix:px") var patrol_view_range: float = 360.0
@export_range(0.0, 5.0, 0.05, "suffix:s") var patrol_notice_s: float = 0.4
## Officers getting out of the responding car.
@export_range(0, 6) var officers: int = 2


static func load_default() -> PoliceTuning:
	return load(PATH) as PoliceTuning
