extends Node3D
## Visual review for the tropical BR maps: a wide aerial + a sweep of POIs, with
## draw-call stats. Run WINDOWED:
##   DUELVERSE_BR_MAP=atoll       $G --path . res://tests/tropic_shot.tscn
##   DUELVERSE_BR_MAP=archipelago $G --path . res://tests/tropic_shot.tscn

const MAPS := {
	"atoll": "res://scripts/maps/br/tropic_atoll.gd",
	"archipelago": "res://scripts/maps/br/duelverse_archipelago.gd",
}

var atoll_shots := [
	["aerial", Vector3(0, 150, 140), Vector3(0, 0, 0)],
	# Eye-level sightline checks from a wedge spawn (deg30, ~(40,69)). If you can
	# see the far side, cover failed. los_cross runs through the central massif;
	# los_ridge toward the adjacent wedge (through the deg60 ridge).
	["los_cross", Vector3(32, 1.8, 55), Vector3(-32, 1.7, -55)],
	["los_ridge", Vector3(32, 1.8, 55), Vector3(64, 1.7, 8)],
	["los_wedge", Vector3(32, 1.8, 55), Vector3(10, 3.0, 18)],
	["temple_hill", Vector3(34, 14, 34), Vector3(0, 9, 0)],
	["village", Vector3(74, 9, 14), Vector3(56, 3, 0)],
	["tower", Vector3(-74, 7, 4), Vector3(-56, 5, 0)],
	["hut_in", Vector3(30, 2.0, 50), Vector3(26, 1.5, 46)],
]
var isle_shots := [
	["aerial", Vector3(0, 300, 280), Vector3(0, 0, 0)],
	["grove", Vector3(40, 18, 46), Vector3(0, 5, 0)],
	["peak_nw", Vector3(-70, 40, -80), Vector3(-120, 20, -120)],
	["volcano_ne", Vector3(80, 40, -80), Vector3(125, 20, -120)],
	["town_w", Vector3(-95, 16, 10), Vector3(-130, 3, -10)],
	["solar_e", Vector3(80, 16, 50), Vector3(120, 2, 85)],
	["harbor_sw", Vector3(-80, 20, 90), Vector3(-110, 3, 125)],
	["canyon_se", Vector3(80, 18, 95), Vector3(115, 2, 120)],
]

var shots: Array = []
var map_id := "atoll"
var step := -1
var wait := 3.0
var cam: Camera3D


func _ready() -> void:
	var env_map := OS.get_environment("DUELVERSE_BR_MAP")
	if env_map in MAPS:
		map_id = env_map
	shots = isle_shots if map_id == "archipelago" else atoll_shots
	add_child(load(MAPS[map_id]).new())
	cam = Camera3D.new()
	cam.fov = 70.0
	add_child(cam)
	cam.current = true


func _process(delta: float) -> void:
	wait -= delta
	if wait > 0.0:
		return
	if step >= 0:
		var path := "/tmp/dv_tropic_%s_%s.png" % [map_id, shots[step][0]]
		get_viewport().get_texture().get_image().save_png(path)
		var calls := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("[tropic-shot] %s  draw_calls=%d  primitives=%d" % [path, calls, prims])
	step += 1
	if step >= shots.size():
		get_tree().quit()
		return
	cam.position = shots[step][1]
	cam.basis = Basis.looking_at((shots[step][2] as Vector3) - (shots[step][1] as Vector3))
	wait = 2.0
