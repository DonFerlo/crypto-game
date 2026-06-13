extends Node3D
## Objective line-of-sight audit (the user's #1 complaint: two players must NOT
## see each other across the map). Builds the map, then raycasts eye-to-eye (1.6m)
## between every spawn pair against world collision (layer 1). A clear ray longer
## than the fail-threshold = a cross-map sniping lane that shouldn't exist.
##   DUELVERSE_BR_MAP=atoll|archipelago  DUELVERSE_LOS_MAX=<m> \
##     $G --headless --path . res://tests/los_probe.tscn
## Default threshold: atoll 60m, archipelago 150m (BR keeps mid-range lanes).

const EYE := 1.6
const MAPS := {
	"atoll": "res://scripts/maps/br/tropic_atoll.gd",
	"archipelago": "res://scripts/maps/br/duelverse_archipelago.gd",
}


func _ready() -> void:
	var which := OS.get_environment("DUELVERSE_BR_MAP")
	if which not in MAPS:
		which = "atoll"
	var thresh := 150.0 if which == "archipelago" else 60.0
	if OS.get_environment("DUELVERSE_LOS_MAX") != "":
		thresh = float(OS.get_environment("DUELVERSE_LOS_MAX"))
	var map: BrMapKit = load(MAPS[which]).new()
	add_child(map)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var spawns: Array = []
	for t in map.spawn_points:
		spawns.append((t as Transform3D).origin + Vector3(0, EYE, 0))
	# Strengthen the audit beyond the handful of spawns: add rings of eye-height
	# sample points across the rotation band so we catch cross-map lanes from
	# wherever a player actually stands, not just spawn-to-spawn.
	var half: float = map.map_size * 0.5
	# Rings stay within playable ground (the outer edge sinks underwater past
	# ~0.8*half, where sample points would be non-positions on the sea slope).
	for ring_r: float in [half * 0.32, half * 0.55, half * 0.75]:
		for k in 16:
			var ang := TAU * k / 16.0
			var x: float = cos(ang) * ring_r
			var z: float = sin(ang) * ring_r
			spawns.append(Vector3(x, map.ground_y(x, z) + EYE, z))
	var pairs := 0
	var clear := 0
	var clear_long := 0
	var worst := 0.0
	for i in spawns.size():
		for j in range(i + 1, spawns.size()):
			pairs += 1
			var a: Vector3 = spawns[i]
			var b: Vector3 = spawns[j]
			var dist := a.distance_to(b)
			var q := PhysicsRayQueryParameters3D.create(a, b, 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				clear += 1
				if dist > thresh:
					clear_long += 1
					worst = maxf(worst, dist)
					print("[los] CLEAR LANE %.0fm between spawn %d and %d  a=%v b=%v"
						% [dist, i, j, a.round(), b.round()])
	print("[los] %d spawn pairs: %d clear, %d clear & long(>%.0fm). worst clear lane=%.0fm"
		% [pairs, clear, clear_long, thresh, worst])
	print("[los] %s" % ("PASS — no long cross-map sightlines" if clear_long == 0
		else "FAIL — %d cross-map sniping lanes" % clear_long))
	get_tree().quit()
