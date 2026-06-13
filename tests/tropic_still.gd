extends Node3D
## Single-frame still of one camera on a tropical map, to verify materials in 3D
## without the multi-step windowed-focus freeze. Renders once, ~1.2s in, quits.
##   DUELVERSE_BR_MAP=atoll DV_CAM="38,2,52|26,1.5,46" \
##     $G --path . res://tests/tropic_still.tscn   (pos|target, default = a hut)

const MAPS := {
	"atoll": "res://scripts/maps/br/tropic_atoll.gd",
	"archipelago": "res://scripts/maps/br/duelverse_archipelago.gd",
}

var cam: Camera3D
var t := 0.0


func _ready() -> void:
	var which := OS.get_environment("DUELVERSE_BR_MAP")
	add_child(load(MAPS.get(which, MAPS["atoll"])).new())
	cam = Camera3D.new()
	cam.fov = 68.0
	add_child(cam)
	cam.current = true
	var spec := OS.get_environment("DV_CAM")
	var pos := Vector3(40, 2.0, 52)
	var tgt := Vector3(26, 1.5, 46)
	if spec.find("|") != -1:
		var parts := spec.split("|")
		pos = _v(parts[0])
		tgt = _v(parts[1])
	cam.position = pos
	cam.basis = Basis.looking_at(tgt - pos)


func _v(s: String) -> Vector3:
	var a := s.split(",")
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


var _frames := 0
var _accum := 0.0


func _process(delta: float) -> void:
	t += delta
	if t < 0.8:
		return
	# After settling, average frame time over 90 frames at this fixed camera so
	# perf is deterministic (unlike the free-roam probe). Reports draw calls + fps.
	_frames += 1
	_accum += delta
	if _frames < 90:
		return
	var name := OS.get_environment("DV_NAME")
	if name == "":
		name = "still"
	get_viewport().get_texture().get_image().save_png("/tmp/dv_tropic_%s.png" % name)
	var calls := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	print("[still] %s  draw_calls=%d  avg_fps=%.1f" % [name, calls, _frames / _accum])
	get_tree().quit()
