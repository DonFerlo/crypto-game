extends MapBase
## Living reference for the cities-and-relief guide: a small city district on
## a flat pad carved into rolling heightfield terrain, with crags on the
## ridgeline and palms at the shore. Doubles as the visual test for
## ReliefTerrain. Run windowed via res://tests/relief_shot.tscn.

func _ready() -> void:
	_environment()
	# --- Relief: one noise field, pads carved flat where the city goes ------
	var t := ReliefTerrain.new()
	t.size = 140.0
	t.amplitude = 7.0
	t.noise_seed = 4242
	t.material = pbr_mat("rock035", 0.12, Color(0.78, 0.82, 0.7))
	t.add_pad(Vector2(0, 0), 24.0, 0.5)        # downtown pad
	t.add_pad(Vector2(-38, 24), 10.0, 3.2)     # hillside outpost pad
	add_child(t)
	# Water line below the sunken edges
	kill_y = -12.0
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	water.mesh = plane
	water.material_override = mat(Color(0.04, 0.13, 0.2), 0.08)
	add_child(water)
	water.position.y = -6.0
	# --- City: blocks follow the district grammar on the flat pad -----------
	var street := pbr_mat("asphalt010", 0.3, Color(0.55, 0.58, 0.62))
	var facade := pbr_mat("concrete034", 0.35, Color(0.5, 0.52, 0.58))
	var steel := pbr_mat("metalplates006", 0.4, Color(0.5, 0.52, 0.6), 0.8, 0.5)
	deco_box(Vector3(46, 0.08, 46), Vector3(0, 0.52, 0), street)
	for b in [[Vector3(-12, 0.5, -10), 9.0, 14.0, Color(0.9, 0.3, 0.7)],
			[Vector3(10, 0.5, -13), 7.0, 18.0, Color(0.2, 0.9, 1.0)],
			[Vector3(13, 0.5, 9), 8.0, 11.0, Color(0.6, 0.3, 1.0)]]:
		var pos := b[0] as Vector3
		var w := b[1] as float
		var h := b[2] as float
		# Building anatomy: shell + parapet + lit-window faces + ground trim
		solid_box(Vector3(w, h, w), pos + Vector3(0, h * 0.5, 0), facade)
		deco_box(Vector3(w + 0.3, 0.5, w + 0.3), pos + Vector3(0, h + 0.25, 0), steel)
		deco_box(Vector3(w + 0.1, 1.2, w + 0.1), pos + Vector3(0, 0.6, 0), steel)
		for side in 4:
			var yaw := side * PI / 2
			var win := deco_box(Vector3(w - 1.2, h - 2.4, 0.1),
				pos + Vector3(0, h * 0.55, -w * 0.5 - 0.06).rotated(Vector3.UP, yaw),
				window_mat(b[3], Vector2(6, int(h / 1.6)), 0.4, pos.x + side), yaw)
			win.rotation.y = yaw
	neon_sign("RELIEF", Vector3(0, 12.0, -16.5), Color(0.2, 0.9, 1.0), 320)
	# Hillside outpost on the second pad, reached over open terrain
	panel_wall(Vector3(6, 3, 0.5), Vector3(-38, 3.2 + 1.5, 21), facade, steel)
	crate_prop(Vector3(-36, 3.2, 24), 1.4, 0.5)
	antenna_prop(Vector3(-40.5, 3.2, 25.5), 6.0)
	# --- Organic dressing seated with height_at ------------------------------
	var crag_rock := pbr_mat("rock035", 0.18, Color(0.4, 0.42, 0.4), 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 8:
		var ang := TAU * i / 8.0 + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(52.0, 64.0)
		var p := Vector3(cos(ang) * r, 0, sin(ang) * r)
		p.y = t.height_at(p.x, p.z) - 0.4
		glb_prop("crag_a" if i % 2 == 0 else "crag_b", p,
			rng.randf_range(6.0, 14.0), rng.randf() * TAU, crag_rock)
	for i in 4:
		var ang := TAU * i / 4.0 + 0.5
		var p := Vector3(cos(ang) * 45.0, 0, sin(ang) * 45.0)
		p.y = t.height_at(p.x, p.z) - 0.1
		glb_prop("palm", p, rng.randf_range(0.9, 1.15), rng.randf() * TAU)
	add_spawn(Vector3(0, 1.2, 18), Vector3.ZERO)
	waypoints = [Vector3(0, 1, 0), Vector3(-38, 3.6, 24)]

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.18, 0.3, 0.55)
	sm.sky_horizon_color = Color(0.7, 0.72, 0.85)
	sm.ground_bottom_color = Color(0.2, 0.25, 0.4)
	sm.ground_horizon_color = Color(0.7, 0.72, 0.85)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.6
	setup_environment(env, Color(1.0, 0.95, 0.85), 1.4, Vector3(-0.6, -0.7, -0.4))
