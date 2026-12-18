class_name Terrain
extends Node3D
## The whole map: three 4x4 km states side by side along x, joined by a highway on z = 0.
##   west  [-6000,-2000]  "Тихая долина"   hills, forest, small town, prison, airfield
##   middle [-2000, 2000] "Солнечный берег" metropolis, beach and sea to the south (+z), airport
##   east  [ 2000, 6000]  "Северный край"   snowy mountains to the north, ski town, lake, airfield
## Height comes from height(x, z); flat zones (towns, airports, highway) are forced to y = 0.

const X0 := -6400.0
const X1 := 6400.0
const Z0 := -2400.0
const Z1 := 2400.0
const CHUNK := 400.0
const STEP := 8.0
const WATER_Y := -0.6
const STATES := ["Тихая долина", "Солнечный берег", "Северный край"]

## Flat rectangles: [cx, cz, half_x, half_z]. Towns, airfields, lake shore, landmarks.
var flats: Array = []
## Town grids for the road shader: [cx, cz, half].
var towns: Array = []
## Runways: [cx, cz, half_len, half_w] (along x).
var runways: Array = []
## Plain roads: [x0, z0, x1, z1].
var roads: Array = []

func add_road(x0: float, z0: float, x1: float, z1: float) -> void:
	roads.append([x0, z0, x1, z1])
	flats.append([(x0 + x1) / 2, (z0 + z1) / 2, (x1 - x0) / 2 + 4.0, (z1 - z0) / 2 + 4.0])

func add_runway(cx: float, cz: float, hl: float, hw: float) -> void:
	runways.append([cx, cz, hl, hw])
	flats.append([cx, cz, hl + 40.0, hw + 40.0])
var lake := Vector3(3300, 0, 950)  # x, _, z ; radius 320

var _hill := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var tree_xf: Array[Transform3D] = []
var tree_var := PackedInt32Array()
## Baked height (r) and grass density (g) on the STEP grid, used by the grass shader.
const HW := int((X1 - X0) / STEP) + 1
const HH := int((Z1 - Z0) / STEP) + 1
var hmap := Image.create_empty(HW, HH, false, Image.FORMAT_RGBF)
var hmap_tex: ImageTexture
var _last_flat := 0.0

func _init() -> void:
	_hill.seed = 11
	_hill.frequency = 0.0012
	_hill.fractal_octaves = 4
	_ridge.seed = 23
	_ridge.frequency = 0.0007
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 5
	_detail.seed = 5
	_detail.frequency = 0.01

static func state_index(x: float) -> int:
	return 0 if x < -2000.0 else (2 if x > 2000.0 else 1)

func _flat_mask(x: float, z: float) -> float:
	var m := 1.0 - smoothstep(14.0, 90.0, absf(z))       # highway corridor
	for f in flats:
		var dx: float = absf(x - f[0]) - f[2]
		var dz: float = absf(z - f[1]) - f[3]
		var d := maxf(dx, dz)
		m = maxf(m, 1.0 - smoothstep(0.0, 160.0, d))
	return m

func height(x: float, z: float) -> float:
	var wA := 1.0 - smoothstep(-2300.0, -1700.0, x)
	var wB := smoothstep(1700.0, 2300.0, x)
	var hills := (_hill.get_noise_2d(x, z) * 0.5 + 0.5) * 55.0 + _detail.get_noise_2d(x, z) * 2.0
	var north := smoothstep(-200.0, -1400.0, z)
	var mount := (_ridge.get_noise_2d(x, z) * 0.5 + 0.5) * (80.0 + 520.0 * north) + hills * 0.5
	# map-edge walls of hills so the world does not end in a cliff
	var edge := smoothstep(1900.0, 2350.0, absf(z)) * (1.0 if z < 0.0 or state_index(x) != 1 else 0.0)
	edge = maxf(edge, smoothstep(5900.0, 6350.0, absf(x)))
	var h := wA * hills + wB * mount + edge * (120.0 + hills * 2.0)
	_last_flat = _flat_mask(x, z)
	h = maxf(h, 0.0) * (1.0 - _last_flat)
	# lake bowl
	var ld := Vector2(x - lake.x, z - lake.z).length()
	if ld < 420.0:
		h = lerpf(-6.0, h, smoothstep(250.0, 420.0, ld))
	# sea south of the metropolis: sand slopes into the water
	var wS := 1.0 - wA - wB
	if wS > 0.0 and z > 1100.0:
		var sea := -clampf((z - 1180.0) * 0.06, -0.3, 14.0)
		h = lerpf(h, sea, wS * smoothstep(1100.0, 1180.0, z))
	return h

func build(mat_holder: Node) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/world/terrain.gdshader")
	var t := func(n: String) -> Texture2D: return load("res://assets/tex/%s.jpg" % n)
	mat.set_shader_parameter("asphalt_albedo", t.call("asphalt"))
	mat.set_shader_parameter("asphalt_normal", t.call("asphalt_05_nor_gl"))
	mat.set_shader_parameter("asphalt_orm", t.call("asphalt_05_arm"))
	mat.set_shader_parameter("grass_albedo", t.call("leafy_grass_diff"))
	mat.set_shader_parameter("grass_normal", t.call("leafy_grass_nor_gl"))
	mat.set_shader_parameter("forest_albedo", t.call("forest_ground_04_diff"))
	mat.set_shader_parameter("snow_albedo", t.call("snow_02_diff"))
	mat.set_shader_parameter("snow_normal", t.call("snow_02_nor_gl"))
	mat.set_shader_parameter("rock_albedo", t.call("rock_face_03_diff"))
	mat.set_shader_parameter("rock_normal", t.call("rock_face_03_nor_gl"))
	mat.set_shader_parameter("sand_albedo", t.call("coast_sand_01_diff"))
	mat.set_shader_parameter("sand_normal", t.call("coast_sand_01_nor_gl"))
	var tw := PackedVector3Array()
	for tn in towns:
		tw.append(Vector3(tn[0], tn[1], tn[2]))
	while tw.size() < 4:
		tw.append(Vector3(1e6, 1e6, 0))
	mat.set_shader_parameter("towns", tw)
	var rw := PackedVector4Array()
	for r in runways:
		rw.append(Vector4(r[0], r[1], r[2], r[3]))
	while rw.size() < 4:
		rw.append(Vector4(1e6, 1e6, 0, 0))
	mat.set_shader_parameter("runways", rw)
	var rd := PackedVector4Array()
	for r in roads:
		rd.append(Vector4(r[0], r[1], r[2], r[3]))
	while rd.size() < 8:
		rd.append(Vector4(1e6, 1e6, 1e6, 1e6))
	mat.set_shader_parameter("roads", rd)
	var nx := int((X1 - X0) / CHUNK)
	var nz := int((Z1 - Z0) / CHUNK)
	for i in nx:
		for j in nz:
			_chunk(X0 + i * CHUNK, Z0 + j * CHUNK, mat)
	hmap_tex = ImageTexture.create_from_image(hmap)
	_water()
	_scatter_trees()

func _chunk(cx0: float, cz0: float, mat: Material) -> void:
	var n := int(CHUNK / STEP) + 1
	var hs := PackedFloat32Array()
	hs.resize((n + 2) * (n + 2))
	for j in n + 2:
		for i in n + 2:
			var hx := cx0 + (i - 1) * STEP
			var hz := cz0 + (j - 1) * STEP
			var hv := height(hx, hz)
			hs[j * (n + 2) + i] = hv
			var gi := int((hx - X0) / STEP)
			var gj := int((hz - Z0) / STEP)
			if gi >= 0 and gj >= 0 and gi < HW and gj < HH:
				# no grass on flat zones, the beach, the snowy east or under water
				var g := (1.0 - smoothstep(0.02, 0.3, _last_flat)) * (1.0 - smoothstep(1700.0, 2100.0, hx))
				if state_index(hx) == 1 and hz > 1040.0:
					g = 0.0
				if hv < 0.2:
					g = 0.0
				hmap.set_pixel(gi, gj, Color(hv, g, _last_flat))
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var col := PackedFloat32Array()
	col.resize(n * n)
	verts.resize(n * n)
	norms.resize(n * n)
	var lo := 1e9
	var hi := -1e9
	for j in n:
		for i in n:
			var k := (j + 1) * (n + 2) + (i + 1)
			var h := hs[k]
			verts[j * n + i] = Vector3(cx0 + i * STEP, h, cz0 + j * STEP)
			norms[j * n + i] = Vector3(hs[k - 1] - hs[k + 1], 2.0 * STEP, hs[k - (n + 2)] - hs[k + (n + 2)]).normalized()
			col[j * n + i] = h
			lo = minf(lo, h)
			hi = maxf(hi, h)
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if hi - lo > 8.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# collision: heightmap centred on the chunk, one sample per STEP
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	var data := PackedFloat32Array()
	data.resize(n * n)
	for j in n:
		for i in n:
			data[j * n + i] = hs[(j + 1) * (n + 2) + (i + 1)]
	shape.map_data = data
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(STEP, 1, STEP)
	body.position = Vector3(cx0 + CHUNK / 2, 0, cz0 + CHUNK / 2)
	body.add_child(cs)
	add_child(body)

func _water() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D nmap : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
global uniform float night;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz;
	vec3 n1 = texture(nmap, p / 37.0 + TIME * vec2(0.012, 0.008)).rgb;
	vec3 n2 = texture(nmap, p / 13.0 - TIME * vec2(0.01, -0.017)).rgb;
	vec3 n3 = texture(nmap, p / 240.0 + TIME * vec2(0.003, 0.004)).rgb; // long swell
	NORMAL_MAP = normalize(n1 + n2 + n3 * 1.5 - 1.25);
	NORMAL_MAP_DEPTH = 0.7;
	// water thickness from the scene depth behind this pixel
	float zs = texture(depth, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zs, 1.0);
	float scene_d = -vp.z / vp.w;
	float thick = max(scene_d + VERTEX.z, 0.0);
	vec2 off = (NORMAL_MAP.xy - 0.5) * 0.04 * clamp(thick * 0.3, 0.0, 1.0);
	vec3 refr = textureLod(screen, SCREEN_UV + off, 0.0).rgb;
	float tr = exp(-thick * 0.35);
	vec3 deep = mix(vec3(0.01, 0.06, 0.1), vec3(0.003, 0.008, 0.015), night);
	vec3 shallow = mix(vec3(0.06, 0.36, 0.38), vec3(0.01, 0.03, 0.04), night);
	vec3 body = mix(deep, shallow, exp(-thick * 0.12));
	// foam on the shoreline, broken up by the wave pattern
	float fn = texture(nmap, p / 6.0 + TIME * vec2(0.03, 0.02)).r;
	float foam = (1.0 - smoothstep(0.0, 0.45, thick)) * smoothstep(0.45, 0.75, fn + (1.0 - smoothstep(0.0, 0.15, thick)) * 0.4);
	float fres = 0.02 + 0.98 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	ALBEDO = mix(body * (1.0 - tr), vec3(0.9), foam);
	EMISSION = refr * tr * (1.0 - fres) * (1.0 - foam);
	ROUGHNESS = mix(0.03, 0.8, foam);
	METALLIC = 0.0;
	SPECULAR = mix(0.6, 0.2, foam);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("nmap", load("res://assets/tex/waternormals.jpg"))
	var pm := PlaneMesh.new()
	pm.size = Vector2(X1 - X0 + 8000, Z1 - Z0 + 8000)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = m
	mi.position = Vector3(0, WATER_Y, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Forest in the west, firs below the snow line in the east; nothing on roads, towns or water.
func _scatter_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var tries := 600000
	for i in tries:
		var x := rng.randf_range(X0 + 50, X1 - 50)
		var z := rng.randf_range(Z0 + 50, Z1 - 50)
		var s := state_index(x)
		if s == 1:
			continue
		if _flat_mask(x, z) > 0.05:
			continue
		var h := height(x, z)
		if h < 0.5 or (s == 2 and h > 260.0):
			continue
		# clumpy forest: skip thin areas
		if _detail.get_noise_2d(x * 0.3, z * 0.3) < 0.0:
			continue
		var sc := rng.randf_range(0.8, 1.3)
		var v := (rng.randi() % 3) if s == 2 or rng.randf() < 0.55 else 3
		tree_xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), Vector3(x, h - 0.2, z)))
		tree_var.append(v)
	Trees.build(self, tree_xf, tree_var, 800.0, true)
	_scatter_small(rng)

## Bushes on meadows and forest edges, boulders everywhere natural (many more on steep and high ground).
## Bilinear height / flat mask from the baked map (much cheaper than height()).
func baked(x: float, z: float) -> Color:
	var fx := clampf((x - X0) / STEP, 0.0, HW - 1.001)
	var fz := clampf((z - Z0) / STEP, 0.0, HH - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	return hmap.get_pixel(i, j).lerp(hmap.get_pixel(i + 1, j), tx).lerp(hmap.get_pixel(i, j + 1).lerp(hmap.get_pixel(i + 1, j + 1), tx), tz)

func _scatter_small(rng: RandomNumberGenerator) -> void:
	var bushes: Array = [[], [], []]
	var rocks: Array = [[], [], []]
	for i in 900000:
		var x := rng.randf_range(X0 + 50, X1 - 50)
		var z := rng.randf_range(Z0 + 50, Z1 - 50)
		var bk := baked(x, z)
		if bk.b > 0.1:
			continue
		var h := bk.r
		if h < 0.6:
			continue
		var s := state_index(x)
		var slope := absf(baked(x + 4.0, z).r - h) + absf(baked(x, z + 4.0).r - h)
		var r := rng.randf()
		if r < 0.012 + slope * 0.01 + (0.02 if s == 2 and h > 150.0 else 0.0):
			var sc := rng.randf_range(0.4, 2.6) * (1.6 if s == 2 else 1.0)
			var b := Basis(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU)
			b = b.scaled(Vector3(sc, sc * rng.randf_range(0.6, 1.0), sc))
			rocks[rng.randi() % 3].append(Transform3D(b, Vector3(x, h - 0.15 * sc, z)))
		elif s != 2:
			if r < 0.12 and (s != 1 or z < 1000.0) and _detail.get_noise_2d(x * 0.3, z * 0.3) > -0.25:
				var sc := rng.randf_range(0.6, 1.5)
				bushes[rng.randi() % 3].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), Vector3(x, h - 0.1, z)))
	for v in 3:
		var a: Array[Transform3D] = []
		a.assign(rocks[v])
		Props.scatter_tiled(self, Props.rock(v + 7), a, 400.0, 900.0)
		var b: Array[Transform3D] = []
		b.assign(bushes[v])
		Props.scatter_tiled(self, Props.bush(v + 11), b, 400.0, 450.0)
	print("scatter: rocks ", rocks[0].size() * 3, " bushes ", bushes[0].size() * 3)
