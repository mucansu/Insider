class_name PlayerTuning
extends Resource
## Player movement and network tuning (US-004; S10 tuning-file pattern). Single source of values is `data/player_tuning.tres`
## (walk 140, sneak 70, sprint 220 px/s ...); defaults here are neutral, the player scene binds that file. Computation is in
## PlayerMotion (node-free), interpolation in SnapshotBuffer.

## Full speed of the movement modes (px/s; US-004 AC2).
@export_range(0.0, 1000.0, 1.0, "suffix:px/s") var walk_speed: float = 0.0
@export_range(0.0, 1000.0, 1.0, "suffix:px/s") var sneak_speed: float = 0.0
@export_range(0.0, 1000.0, 1.0, "suffix:px/s") var sprint_speed: float = 0.0
## Acceleration toward the target speed while input is held (px/s^2).
@export_range(0.0, 10000.0, 1.0, "suffix:px/s²") var acceleration: float = 0.0
## Braking when input is released or switching to a slower target (px/s^2).
@export_range(0.0, 10000.0, 1.0, "suffix:px/s²") var deceleration: float = 0.0
## How far behind remote copies are drawn (s; GDD §12 "100 ms interpolation buffer", S2). Stays 0.1 at 30 Hz (US-015: a larger buffer
## would grow staleness, IS-057); the faster send rate is what makes it survive a lost packet plus jitter.
@export_range(0.0, 1.0, 0.005, "suffix:s") var interpolation_delay: float = 0.0
## Send rate of the player movement stream (Hz; US-015, S2). Single source: the player applies `replication_interval()` to its
## MultiplayerSynchronizer in `_ready` (the scene holds no interval), tests and the dump (`player_states.*.sync_hz`, measured
## `recv_hz`) read it from here. NPC poses stay at their own 15 Hz (S11). Basis: ag-kodu.md tur 2 + US-015 measurement
## (tests/net/sync_hard.json, hard network, 10 runs each: buffer underruns 4-17 frames every run at 20 Hz, 0 in 9/10 runs at 30 Hz).
@export_range(0.0, 120.0, 1.0, "suffix:Hz") var sync_rate_hz: float = 0.0
## Zoom of the local player's camera.
@export_range(0.25, 4.0, 0.05) var camera_zoom: float = 1.0

## MultiplayerSynchronizer sends on a process frame once `now >= last send + interval` and restarts from that frame (the remainder is
## not carried). With the bare nominal 1/30 s on a ~60 fps frame clock the two-frame sum straddles the interval, so sends slip to the
## 3rd frame at random (measured in store_walk: ~21 Hz instead of 30). The engine interval is the nominal minus this slack (a quarter of
## a 60 Hz frame): every 2nd frame at 60 fps, every 4th at 120, every 5th at 144 (29 Hz).
const FRAME_SLACK_SEC := 1.0 / 240.0


## Nominal send interval (s) = 1 / `sync_rate_hz`; 0 if the rate is unset.
func sync_interval() -> float:
	return 1.0 / sync_rate_hz if sync_rate_hz > 0.0 else 0.0


## Value for `MultiplayerSynchronizer.replication_interval` (s): nominal minus `FRAME_SLACK_SEC` (at most halved). 0 if the rate is unset
## (0 would mean "every frame" to the synchronizer, so the player refuses it).
func replication_interval() -> float:
	var nominal: float = sync_interval()
	return maxf(nominal - FRAME_SLACK_SEC, nominal * 0.5) if nominal > 0.0 else 0.0
