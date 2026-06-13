class_name BrMapKit
extends MapBase
## Shared construction kit for battle-royale maps (spec 2026-06-13-battle-
## royale-mode-design.md §2). Adds BR-only authoring on top of MapBase:
## ground + lethal water boundary, loot-spawn points, navmesh baking, and the
## parameterized district builders both BR maps compose from.

const NAV_GROUP := "br_nav_source"

var map_size := 200.0           # playable square edge length
var drop_height := 150.0        # spawn-disc altitude (spec §3)
var loot_spawn_points: Array[Vector3] = []
var nav_region: NavigationRegion3D

## Flat base ground spanning the playable square. Verticality comes from
## district platforms/shelves, never trimesh terrain (web + server physics).
func build_ground(ground_mat: Material) -> void:
	solid_box(Vector3(map_size, 1.0, map_size), Vector3(0, -0.5, 0), ground_mat)

## Water beyond the playable edge. Walking off the map drops the player into
## water below ground level; kill_y makes it lethal (grace warning is BR-2).
func build_water_boundary() -> void:
	kill_y = -1.5
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(map_size * 2.5, map_size * 2.5)
	water.mesh = plane
	var m := mat(Color(0.04, 0.13, 0.2), 0.08, 0.0)
	m.emission_enabled = true
	m.emission = Color(0.02, 0.1, 0.16)
	m.emission_energy_multiplier = 0.6
	water.material_override = m
	add_child(water)
	water.position = Vector3(0, -2.0, 0)

func add_loot_spawn(pos: Vector3) -> void:
	loot_spawn_points.append(pos)

## Author a seeded cluster of loot spawns around a district center.
func loot_cluster(center: Vector3, count: int, radius: float,
		rng: RandomNumberGenerator) -> void:
	for i in count:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(radius * 0.15, radius)
		add_loot_spawn(center + Vector3(cos(ang) * r, 0.5, sin(ang) * r))

## Bake a navmesh from every static collider in the map. Call LAST in _ready
## so all geometry exists. Synchronous: maps build once at load.
func bake_navmesh() -> void:
	add_to_group(NAV_GROUP)
	nav_region = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = NAV_GROUP
	nm.geometry_collision_mask = 1
	nm.agent_radius = 0.5    # capsule is 0.42; rounded up to a cell multiple
	nm.agent_height = 2.0    # cell_height multiples avoid voxel-precision warnings
	nm.agent_max_climb = 0.5  # still clears the 0.45 stairway rises
	nm.agent_max_slope = 46.0
	nm.cell_size = 0.25   # match the NavigationServer map default exactly
	nm.cell_height = 0.25
	nav_region.navigation_mesh = nm
	add_child(nav_region)
	nav_region.bake_navigation_mesh(false)
