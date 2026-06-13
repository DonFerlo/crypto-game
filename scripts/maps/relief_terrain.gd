class_name ReliefTerrain
extends StaticBody3D
## Heightfield ground with real relief: one FastNoiseLite field drives both
## the visual mesh and a HeightMapShape3D collider, so what you see is what
## you collide with — without trimesh physics (web + server safe, and the
## navmesh baker parses the heightmap collider directly).
##
## Usage (in a MapBase subclass _ready, instead of build_ground):
##   var t := ReliefTerrain.new()
##   t.size = 200.0
##   t.amplitude = 7.0
##   t.noise_seed = 0xBA51
##   t.add_pad(Vector2(0, 0), 26.0, 0.0)        # flat city pad at center
##   t.material = pbr_mat("rock035", 0.12)
##   add_child(t)
##
## Determinism: layout must match on every client and the server, so heights
## are quantized to 1cm. Author pads for every district/building footprint —
## structures sit on flats, terrain provides the approaches and ridgelines.
##
## Walkability: max slope ~= atan(amplitude * 2PI * frequency * size / 4).
## Defaults give ~25 degrees, under the navmesh agent_max_slope of 46 and
## comfortable to sprint over. Raise amplitude only with matching pads/ramps.

var size := 200.0          ## square edge length
var cell := 2.0            ## meters between height samples
var amplitude := 7.0       ## peak-to-valley half-range in meters
var frequency := 0.012     ## noise frequency; lower = broader hills
var noise_seed := 1337
var material: Material
## Flat pads: {pos: Vector2, radius: float, height: float}. Terrain blends to
## pad height inside radius, eases back to noise over radius * 0.6 beyond.
var _pads: Array[Dictionary] = []

func add_pad(pos: Vector2, radius: float, height := 0.0) -> void:
	_pads.append({"pos": pos, "radius": radius, "height": height})

## Terrain height at any world XZ — use it to seat props/loot on the ground.
func height_at(x: float, z: float) -> float:
	return _height(x, z)

var _noise: FastNoiseLite

func _height(x: float, z: float) -> float:
	if not _noise:
		_noise = FastNoiseLite.new()
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		_noise.fractal_octaves = 3
		_noise.frequency = frequency
		_noise.seed = noise_seed
	var h := _noise.get_noise_2d(x, z) * amplitude
	# Edges sink toward the water line so the island reads as an island
	var edge := maxf(absf(x), absf(z)) / (size * 0.5)
	if edge > 0.82:
		h -= (edge - 0.82) / 0.18 * (amplitude + 2.0)
	for pad: Dictionary in _pads:
		var d := Vector2(x, z).distance_to(pad.pos)
		var r: float = pad.radius
		if d < r:
			h = pad.height
		elif d < r * 1.6:
			h = lerpf(pad.height, h, smoothstep(r, r * 1.6, d))
	return snappedf(h, 0.01)  # quantized: identical on every peer

func _ready() -> void:
	collision_layer = 1
	var n := int(size / cell) + 1
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for zi in n:
		for xi in n:
			heights[zi * n + xi] = _height(
				-size * 0.5 + xi * cell, -size * 0.5 + zi * cell)
	# Collision: HeightMapShape3D samples are 1 apart on XZ; scale to cell size
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	var col := CollisionShape3D.new()
	col.shape = shape
	col.scale = Vector3(cell, 1.0, cell)
	add_child(col)
	# Visual: same heights as a smooth-shaded grid mesh (triplanar material,
	# so no UV authoring needed)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for zi in n - 1:
		for xi in n - 1:
			var p00 := _vert(heights, n, xi, zi)
			var p10 := _vert(heights, n, xi + 1, zi)
			var p01 := _vert(heights, n, xi, zi + 1)
			var p11 := _vert(heights, n, xi + 1, zi + 1)
			for p in [p00, p11, p01, p00, p10, p11]:
				st.add_vertex(p)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if material:
		mi.material_override = material
	add_child(mi)

func _vert(heights: PackedFloat32Array, n: int, xi: int, zi: int) -> Vector3:
	return Vector3(-size * 0.5 + xi * cell, heights[zi * n + xi],
		-size * 0.5 + zi * cell)
