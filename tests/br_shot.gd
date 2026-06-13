extends Node3D
## BR map visual review: camera shot per district + wide aerial, with
## draw-call stats. Run WINDOWED: $G --path . res://tests/br_shot.tscn
## DUELVERSE_BR=full reviews Duelverse Island instead of Neon Basin.

var basin_shots := [
	["aerial",   Vector3(0, 140, 130),  Vector3(0, 0, 0)],
	["neon_core", Vector3(28, 14, 34),  Vector3(0, 4, 0)],
	["foundry",  Vector3(-36, 10, -30), Vector3(-60, 2, -55)],
	["overlook", Vector3(28, 22, -38),  Vector3(55, 12, -60)],
	["solar",    Vector3(-24, 9, 86),   Vector3(0, 1, 60)],
	["boundary", Vector3(0, 6, 96),     Vector3(0, 0, 130)],
]
var island_shots := [
	["isle_aerial",  Vector3(0, 260, 250),   Vector3(0, 0, 0)],
	["isle_core",    Vector3(40, 18, 45),    Vector3(0, 5, 0)],
	["isle_ridge",   Vector3(-20, 26, -95),  Vector3(-55, 12, -130)],
	["isle_docks",   Vector3(95, 22, -85),   Vector3(130, 10, -120)],
	["isle_foundry", Vector3(-95, 12, 5),    Vector3(-130, 2, -20)],
	["isle_solar",   Vector3(75, 12, 60),    Vector3(110, 1, 90)],
	["isle_fissure", Vector3(20, 24, 140),   Vector3(-30, 2, 140)],
]
var shots: Array = []
var step := -1
var wait := 3.0
var cam: Camera3D

func _ready() -> void:
	var full := OS.get_environment("DUELVERSE_BR") == "full"
	shots = island_shots if full else basin_shots
	add_child(DuelverseIsland.new() if full else NeonBasin.new())
	cam = Camera3D.new()
	cam.fov = 70.0
	add_child(cam)
	cam.current = true

func _process(delta: float) -> void:
	wait -= delta
	if wait > 0.0:
		return
	if step >= 0:
		var path := "/tmp/dv_br_%s.png" % shots[step][0]
		get_viewport().get_texture().get_image().save_png(path)
		var calls := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("[br-shot] %s  draw_calls=%d  primitives=%d" % [path, calls, prims])
	step += 1
	if step >= shots.size():
		get_tree().quit()
		return
	cam.position = shots[step][1]
	cam.basis = Basis.looking_at((shots[step][2] as Vector3) - (shots[step][1] as Vector3))
	wait = 1.5
