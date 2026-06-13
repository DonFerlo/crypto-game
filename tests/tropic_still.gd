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


func _process(delta: float) -> void:
	t += delta
	if t < 1.2:
		return
	var name := OS.get_environment("DV_NAME")
	if name == "":
		name = "still"
	var path := "/tmp/dv_tropic_%s.png" % name
	get_viewport().get_texture().get_image().save_png(path)
	print("[still] saved ", path)
	get_tree().quit()
