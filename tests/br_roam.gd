extends Node3D
## Manual playtest: skydive into a BR map and free-roam. No bots, no zone.
## Run WINDOWED: $G --path . res://tests/br_roam.tscn   (Esc releases mouse)
##   default          -> Tropic Atoll (mini tropical island)
##   DUELVERSE_BR_MAP=archipelago -> Duelverse Archipelago (full tropical)
##   DUELVERSE_BR_MAP=neon        -> Neon Basin   (old neon mini)
##   DUELVERSE_BR_MAP=neon DUELVERSE_BR=full -> Duelverse Island (old neon full)

var fps_accum := 0.0
var fps_frames := 0
var _autoquit := 0.0
var _elapsed := 0.0
var _settled_time := 0.0
var _settled_frames := 0

func _ready() -> void:
	var full := OS.get_environment("DUELVERSE_BR") == "full"
	var which := OS.get_environment("DUELVERSE_BR_MAP")
	var map: BrMapKit
	if which == "neon":
		map = DuelverseIsland.new() if full else NeonBasin.new()
	elif which == "archipelago":
		map = DuelverseArchipelago.new()
	else:
		map = TropicAtoll.new()
	add_child(map)
	var p := DuelPlayer.new()
	p.arena = map
	p.fall_damage_enabled = true
	add_child(p)
	# DUELVERSE_NOCHAR skips the (heavy) character model so a perf probe measures
	# the MAP cost alone, isolated from the 45k-vert mascot glb.
	if OS.get_environment("DUELVERSE_NOCHAR") == "":
		p.set_character_model(CharacterFactory.selected())
	p.start_drop(Vector3(0, map.drop_height, 0))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# DUELVERSE_AUTOQUIT=<s>: perf probe — run for <s> seconds then report the avg
	# fps measured after the drop settles (>5s in), and quit. For automated checks.
	var aq := OS.get_environment("DUELVERSE_AUTOQUIT")
	if aq != "":
		_autoquit = float(aq)

func _process(delta: float) -> void:
	fps_accum += delta
	fps_frames += 1
	if fps_accum >= 5.0:
		print("[br-roam] avg fps over 5s: %.1f" % (fps_frames / fps_accum))
		fps_accum = 0.0
		fps_frames = 0
	if _autoquit > 0.0:
		_elapsed += delta
		if _elapsed > 5.0:  # ignore the drop; measure settled ground fps
			_settled_time += delta
			_settled_frames += 1
		if _elapsed >= _autoquit:
			var avg := (_settled_frames / _settled_time) if _settled_time > 0.0 else 0.0
			print("[br-roam] PERF settled avg fps: %.1f" % avg)
			get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
