extends TestCase
## US-004 AC4: SnapshotBuffer - the remote copy is interpolated ~100 ms behind, by sender clock; jitter is absorbed, old packets
## dropped, waits when the buffer runs out (no extrapolation).

const DELAY := 0.1
## Fixed snapshot spacing for the interpolation-math tests (test data, not the send rate; that comes from `_send_interval()`).
const SEND_INTERVAL := 0.05
const SPEED := 140.0
const TUNING := "res://data/player_tuning.tres"


## Real send interval: single source PlayerTuning.sync_rate_hz (US-015).
func _send_interval() -> float:
	return (load(TUNING) as PlayerTuning).sync_interval()


func test_interpolates_between_snapshots() -> void:
	var buffer := SnapshotBuffer.new(DELAY)
	# Sender clock from 0, local clock from 10: clock offset 10 s (network latency 0).
	for i: int in 3:
		buffer.push(i * SEND_INTERVAL, 10.0 + i * SEND_INTERVAL, Vector2(7.0 * i, 0), Vector2.RIGHT, PlayerMotion.Mode.WALK)
	near(buffer.clock_offset(), 10.0, 0.0001)
	var frame: SnapshotBuffer.Frame = buffer.sample(10.175)  # sender time 0.075
	near(frame.position, Vector2(10.5, 0), 0.0001, "0,05 ile 0,10 arası ortada")
	near(frame.velocity, Vector2(SPEED, 0), 0.001, "hız iki görüntü arası")
	eq(frame.facing, Vector2.RIGHT)


func test_facing_slerps_and_mode_comes_from_earlier_snapshot() -> void:
	var buffer := SnapshotBuffer.new(DELAY)
	buffer.push(0.0, 0.0, Vector2.ZERO, Vector2.RIGHT, PlayerMotion.Mode.WALK)
	buffer.push(0.05, 0.05, Vector2.ZERO, Vector2.DOWN, PlayerMotion.Mode.SNEAK)
	var frame: SnapshotBuffer.Frame = buffer.sample(0.125)
	near(frame.facing, Vector2(1, 1).normalized(), 0.001, "yön ara değerlenir")
	eq(frame.mode, PlayerMotion.Mode.WALK, "kip önceki görüntüden")
	frame = buffer.sample(0.2)
	eq(frame.mode, PlayerMotion.Mode.SNEAK)


func test_holds_before_first_and_after_last_without_extrapolation() -> void:
	var buffer := SnapshotBuffer.new(DELAY)
	is_true(buffer.sample(1.0) == null, "boş tampon: null (konuma dokunulmaz)")
	buffer.push(5.0, 5.0, Vector2(10, 10), Vector2.UP, PlayerMotion.Mode.WALK)
	var first: SnapshotBuffer.Frame = buffer.sample(5.0)
	near(first.position, Vector2(10, 10), 0.0001, "ilk görüntüde beklenir")
	eq(first.velocity, Vector2.ZERO)
	eq(buffer.underrun_count(), 0, "tampon dolarken bekleme tükenme sayılmaz")
	buffer.push(5.05, 5.05, Vector2(17, 10), Vector2.UP, PlayerMotion.Mode.WALK)
	var late: SnapshotBuffer.Frame = buffer.sample(6.0)
	near(late.position, Vector2(17, 10), 0.0001, "son görüntüden öteye tahmin yok")
	eq(late.velocity, Vector2.ZERO)
	eq(buffer.underrun_count(), 1)


func test_stale_and_reordered_snapshots_are_dropped() -> void:
	var buffer := SnapshotBuffer.new(DELAY)
	is_true(buffer.push(0.10, 0.10, Vector2(14, 0), Vector2.RIGHT, 0))
	is_false(buffer.push(0.05, 0.11, Vector2(7, 0), Vector2.RIGHT, 0), "geç gelen eski görüntü")
	is_false(buffer.push(0.10, 0.12, Vector2(99, 0), Vector2.RIGHT, 0), "aynı an")
	eq(buffer.size(), 1)


func test_non_finite_snapshots_are_dropped() -> void:
	var buffer := SnapshotBuffer.new(DELAY)
	is_true(buffer.push(1.0, 11.0, Vector2(10, 0), Vector2.RIGHT, 0))
	var bad: Array = [
		[NAN, 11.05, Vector2(17, 0), Vector2.RIGHT, "gönderen anı NaN"],
		[INF, 11.05, Vector2(17, 0), Vector2.RIGHT, "gönderen anı +INF"],
		[-INF, 11.05, Vector2(17, 0), Vector2.RIGHT, "gönderen anı -INF"],
		[1.05, NAN, Vector2(17, 0), Vector2.RIGHT, "yerel an NaN"],
		[1.05, 11.05, Vector2(NAN, 0), Vector2.RIGHT, "konum NaN"],
		[1.05, 11.05, Vector2(0, INF), Vector2.RIGHT, "konum INF"],
		[1.05, 11.05, Vector2(17, 0), Vector2(NAN, NAN), "yön NaN"],
	]
	for row: Array in bad:
		is_false(buffer.push(float(row[0]), float(row[1]), row[2] as Vector2, row[3] as Vector2, 0), str(row[4]))
	eq(buffer.size(), 1, "bozuk paketler tampona girmez")
	near(buffer.clock_offset(), 10.0, 0.0001, "saat farkı bozulmaz")
	# An INF sender time does not make later valid packets count as "old"; the draw stays finite.
	is_true(buffer.push(1.05, 11.05, Vector2(17, 0), Vector2.RIGHT, 0), "ardından gelen geçerli paket kabul")
	var frame: SnapshotBuffer.Frame = buffer.sample(11.125)
	is_true(frame.position.is_finite() and frame.velocity.is_finite() and frame.facing.is_finite())
	near(frame.position, Vector2(13.5, 0), 0.0001)


func test_clock_offset_resets_on_large_jump() -> void:
	var buffer := SnapshotBuffer.new(DELAY)
	buffer.push(0.0, 10.0, Vector2.ZERO, Vector2.DOWN, 0)
	buffer.push(0.05, 10.06, Vector2.ZERO, Vector2.DOWN, 0)
	near(buffer.clock_offset(), 10.0, 0.001, "küçük fark yumuşatılır")
	buffer.push(0.10, 12.0, Vector2.ZERO, Vector2.DOWN, 0)
	near(buffer.clock_offset(), 11.9, 0.0001, "0,5 sn üstü sıçramada yeniden kurulur")


## Send at the tuning rate (30 Hz), arrivals at 75 ms +-30 ms jitter (GDD §12 hard network, one way), 60 Hz draw: the draw advances
## smoothly and one-directionally, speed near the truth, delay ~ mean network delay + buffer, no starvation after warm-up.
func test_jitter_is_absorbed() -> void:
	var buffer := SnapshotBuffer.new(DELAY)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4004
	var interval: float = _send_interval()
	var arrivals: Array = []  # [local arrival, sender time]
	for i: int in ceili(6.0 / interval):
		var sent: float = i * interval
		arrivals.append([100.0 + sent + 0.075 + rng.randf_range(-0.03, 0.03), sent])
	arrivals.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var next: int = 0
	var previous: Vector2 = Vector2.INF
	var worst_step: float = 0.0
	var backwards: int = 0
	var lags: Array[float] = []
	var underruns_after_warmup: int = -1
	var frame_dt: float = 1.0 / 60.0
	var local: float = 100.0
	while local < 100.0 + 5.5:
		while next < arrivals.size() and float(arrivals[next][0]) <= local:
			var sent: float = arrivals[next][1]
			buffer.push(sent, arrivals[next][0], Vector2(SPEED * sent, 0), Vector2.RIGHT, 0)
			next += 1
		var frame: SnapshotBuffer.Frame = buffer.sample(local)
		if frame == null:
			local += frame_dt
			continue
		if local > 101.0:
			if underruns_after_warmup < 0:
				underruns_after_warmup = buffer.underrun_count()
			var step: float = frame.position.x - previous.x
			if step < -0.0001:
				backwards += 1
			worst_step = maxf(worst_step, absf(step - SPEED * frame_dt))
			lags.append((local - 100.0) - frame.position.x / SPEED)
		previous = frame.position
		local += frame_dt
	eq(backwards, 0, "çizim geri gitmez")
	is_true(worst_step < SPEED * frame_dt * 0.25, "kare başı adım sabite yakın (en kötü sapma %.3f px)" % worst_step)
	var mean_lag: float = 0.0
	for lag: float in lags:
		mean_lag += lag / lags.size()
	near(mean_lag, 0.075 + DELAY, 0.02, "gecikme ≈ ortalama ağ + tampon")
	eq(buffer.underrun_count() - underruns_after_warmup, 0, "±30 ms titreşimde tampon tükenmez")


# --- US-015: send rate vs a fixed 100 ms buffer ---

## Sender at `interval`, sprint 220 px/s, one-way 75 ms + uniform +-`jitter` (order kept, like latency_proxy), every `drop_every`-th
## packet lost (isolated single losses), 60 Hz draw for 8 s. Returns underruns after a 1 s warm-up and the buffer's diagnostics.
func _simulate(interval: float, jitter: float, drop_every: int, rng_seed: int) -> Dictionary:
	var buffer := SnapshotBuffer.new(DELAY)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var arrivals: Array = []
	var last_arrival: float = 0.0
	for i: int in ceili(8.0 / interval):
		var sent: float = i * interval
		var at: float = maxf(last_arrival, 100.0 + sent + 0.075 + rng.randf_range(-jitter, jitter))
		last_arrival = at
		if drop_every > 0 and i % drop_every == drop_every - 1:
			continue
		arrivals.append([at, sent])
	var next: int = 0
	var local: float = 100.0
	var warm: int = -1
	while local < 108.0:
		while next < arrivals.size() and float(arrivals[next][0]) <= local:
			var sent: float = arrivals[next][1]
			buffer.push(sent, arrivals[next][0], Vector2(220.0 * sent, 0), Vector2.RIGHT, 0)
			next += 1
		buffer.sample(local)
		if warm < 0 and local > 101.0:
			warm = buffer.underrun_count()
		local += 1.0 / 60.0
	return {"underruns": buffer.underrun_count() - warm, "rate": buffer.receive_rate(), "gap": buffer.max_gap()}


func test_tuning_rate_survives_single_losses_with_jitter() -> void:
	# ag-kodu tur 2 mechanism: after one lost packet the next snapshot is 2 intervals later; at 30 Hz (67 ms) +-20 ms jitter stays inside
	# the 100 ms buffer, at 20 Hz (100 ms) any late jitter runs it dry - the 20 Hz hard-network jumps.
	var interval: float = _send_interval()
	var fast: Dictionary = _simulate(interval, 0.02, 10, 1501)
	eq(fast["underruns"], 0, "30 Hz: tek kayıp + ±20 ms titreşimde tampon tükenmez")
	near(fast["gap"], 2.0 * interval, 0.0001, "en uzun boşluk = tek kayıp (2 aralık)")
	near(fast["rate"], 0.9 / interval, 0.5, "alınan hız ≈ %90 x gönderim")
	var slow: Dictionary = _simulate(0.05, 0.02, 10, 1501)
	is_true(int(slow["underruns"]) > 0, "20 Hz: aynı ağda tampon tükenir (%d kare)" % int(slow["underruns"]))


func test_receive_rate_and_gap_diagnostics() -> void:
	var buffer := SnapshotBuffer.new(DELAY)
	eq(buffer.receive_rate(), 0.0, "görüntü yok")
	buffer.push(0.0, 5.0, Vector2.ZERO, Vector2.DOWN, 0)
	eq(buffer.receive_rate(), 0.0, "tek görüntüde hız yok")
	var interval: float = _send_interval()
	for i: int in range(1, 31):
		if i == 10:
			continue  # one lost
		buffer.push(i * interval, 5.0 + i * interval, Vector2.ZERO, Vector2.DOWN, 0)
		buffer.sample(5.0 + i * interval)  # drawing trims old frames; the counters must survive it
	is_false(buffer.push(0.5 * interval, 6.0, Vector2.ZERO, Vector2.DOWN, 0), "eski görüntü sayılmaz")
	near(buffer.receive_rate(), 29.0 / (30.0 * interval), 0.0001, "29 görüntü / 30 aralık")
	near(buffer.max_gap(), 2.0 * interval, 0.0001)
	buffer.clear()
	eq(buffer.receive_rate(), 0.0)
	eq(buffer.max_gap(), 0.0)
