extends Node3D
## Headless Mini Royale sim: 8 bots fight to one winner at 4x time scale.
## Asserts a single winner inside the zone timetable + margin, and prints the
## slowest physics frame as the perf canary.
## Run: $G --headless --path . res://tests/br_sim_test.tscn

const REAL_TIME_CAP := 180.0  # wall seconds before declaring a hang

var mm: BrMatchManager
var done := false
var winner: DuelPlayer = null
var match_seconds := 0.0
var slowest_frame_ms := 0.0
var _last_tick_us := 0

func _ready() -> void:
	Engine.time_scale = 4.0
	mm = BrMatchManager.new()
	mm.headless_bots_only = true
	mm.variant = "full" if OS.get_environment("DUELVERSE_BR") == "full" else "mini"
	GameState.br_variant = mm.variant
	add_child(mm)
	mm.match_over.connect(func(w: DuelPlayer) -> void:
		winner = w
		done = true)
	_last_tick_us = Time.get_ticks_usec()
	var cap_timer := Timer.new()
	cap_timer.wait_time = REAL_TIME_CAP * Engine.time_scale  # timer scales too
	cap_timer.one_shot = true
	add_child(cap_timer)
	cap_timer.timeout.connect(func() -> void: _finish(false))
	cap_timer.start()

func _physics_process(delta: float) -> void:
	if done:
		_finish(true)
		return
	match_seconds += delta
	var now := Time.get_ticks_usec()
	slowest_frame_ms = maxf(slowest_frame_ms, (now - _last_tick_us) / 1000.0)
	_last_tick_us = now
	if int(match_seconds) % 20 == 0 and Engine.get_physics_frames() % 120 == 0:
		print("[br-sim] t=%.0fs alive=%d zone_phase=%d r=%.0f"
			% [match_seconds, mm.alive_count, mm.zone.phase, mm.zone.radius])

func _finish(ok: bool) -> void:
	if is_queued_for_deletion():
		return
	set_physics_process(false)
	Engine.time_scale = 1.0
	var fails := 0
	if not ok or not done:
		print("[br-sim] timed out without a winner (alive=%d)" % mm.alive_count)
		fails += 1
	else:
		var alive := 0
		for f in mm.fighters:
			if f.alive:
				alive += 1
		print("[br-sim] winner=%s kills=%d  match=%.0fs  slowest_frame=%.1fms"
			% [winner.display_name if winner else "none",
			int(mm.kills.get(winner, 0)) if winner else 0,
			match_seconds, slowest_frame_ms])
		if alive != 1 or winner == null:
			print("[br-sim] expected exactly 1 alive winner, got %d" % alive)
			fails += 1
		var table_total := 0.0
		for ph: Array in mm.config.zone_table:
			table_total += float(ph[0]) + float(ph[1])
		if match_seconds > table_total + 60.0:
			print("[br-sim] match exceeded timetable (%.0fs) + margin" % table_total)
			fails += 1
		if mm.placements.size() != mm.fighters.size():
			print("[br-sim] placements incomplete: %d/%d"
				% [mm.placements.size(), mm.fighters.size()])
			fails += 1
	print("[br-sim] %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	get_tree().quit(0 if fails == 0 else 1)
