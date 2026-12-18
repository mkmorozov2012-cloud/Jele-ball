class_name TreesNear
extends Node3D
## Full 3D trees (bark trunk + alpha leaf / needle cards) for the trees close to the camera.
## The impostors in Trees fade out inside RADIUS and these fade in, both with a dither.

const RADIUS := 190.0
const CELL := 64.0
const CAP := 4000
var xf: Array[Transform3D] = []
var variants := PackedInt32Array()
var _grid := {}
var _mms: Array[MultiMesh] = []
var _last := Vector3(1e9, 0, 0)
var _t := 0.0

func _ready() -> void:
	for i in xf.size():
		var o := xf[i].origin
		var k := Vector2i(floori(o.x / CELL), floori(o.z / CELL))
		if not _grid.has(k):
			_grid[k] = PackedInt32Array()
		_grid[k].append(i)
	var bark_f := _mat_bark("pine_bark")
	var bark_b := _mat_bark("bark_brown_02")
	var needles := _mat_leaf("fir_branch", true)
	var leaves := _mat_leaf("leaves", false)
	var meshes := [_fir(1, bark_f, needles), _fir(2, bark_f, needles), _broad(3, bark_b, leaves), _broad(4, bark_b, leaves)]
	for m in meshes:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = CAP
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.layers = 2
		add_child(mmi)
		_mms.append(mm)

func _process(dt: float) -> void:
	_t -= dt
	var cam := get_viewport().get_camera_3d()
	if not cam or _t > 0.0:
		return
	var c := cam.global_position
	if c.distance_to(_last) < 6.0:
		return
	_t = 0.25
	_last = c
	var counts := [0, 0, 0, 0]
	var r := int(ceil(RADIUS / CELL))
	var ck := Vector2i(floori(c.x / CELL), floori(c.z / CELL))
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var ids = _grid.get(ck + Vector2i(dx, dz))
			if ids == null:
				continue
			for i in ids:
				var o := xf[i].origin
				if Vector2(o.x - c.x, o.z - c.z).length_squared() > RADIUS * RADIUS:
					continue
				var v := variants[i]
				var m: int = (0 if v == 0 or v == 2 else 1) if v < 3 else (2 + (i & 1))
				if counts[m] < CAP:
					_mms[m].set_instance_transform(counts[m], xf[i])
					counts[m] += 1
	for m in 4:
		_mms[m].visible_instance_count = counts[m]

# ------------------------------------------------------------------ materials
const FADE := """
uniform float radius;
float dither(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
"""

func _mat_bark(tex: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = "shader_type spatial;\n" + FADE + """
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic;
varying float dist;
void vertex() { dist = length((MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD).xz); }
void fragment() {
	if (dither(FRAGCOORD.xy) > 1.0 - smoothstep(radius - 15.0, radius, dist)) discard;
	ALBEDO = texture(alb, UV).rgb * 0.9;
	NORMAL_MAP = texture(nrm, UV).rgb;
	ROUGHNESS = 0.95;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("alb", load("res://assets/tex/%s_diff.jpg" % tex))
	m.set_shader_parameter("nrm", load("res://assets/tex/%s_nor_gl.jpg" % tex))
	m.set_shader_parameter("radius", RADIUS)
	return m

func _mat_leaf(tex: String, conifer: bool) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode cull_disabled;\n" + FADE + """
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic;
uniform float conifer;
varying float dist;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	dist = length((o - CAMERA_POSITION_WORLD).xz);
	// wind sway grows with height
	float h = max(VERTEX.y, 0.0);
	float s = sin(TIME * 1.3 + o.x * 0.1 + o.z * 0.07) * 0.012 + sin(TIME * 4.1 + VERTEX.x * 2.0) * 0.004;
	VERTEX.xz += vec2(s, s * 0.6) * h * h * 0.3;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec4 c = texture(alb, UV);
	if (c.a < 0.5) discard;
	if (dither(FRAGCOORD.xy) > 1.0 - smoothstep(radius - 15.0, radius, dist)) discard;
	vec3 col = c.rgb * mix(0.75, 1.1, COLOR.r);
	// snow on the upper side of fir branches in the northern state
	float snow = conifer * smoothstep(1800.0, 2300.0, wpos.x) * smoothstep(0.1, 0.6, wnrm.y);
	// patchy: snow lies in clumps on the branches, green shows through
	float patch = smoothstep(0.35, 0.75, fract(sin(dot(floor(UV * vec2(10.0, 4.0)) + floor(wpos.xz), vec2(12.9898, 78.233))) * 43758.5453));
	snow *= mix(0.25, 0.9, patch);
	col = mix(col, vec3(0.92, 0.94, 0.98), snow);
	ALBEDO = col;
	ROUGHNESS = 0.8;
	SPECULAR = 0.35;
	BACKLIGHT = vec3(0.3, 0.38, 0.12) * (1.0 - snow);
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.5;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("alb", load("res://assets/trees/%s.png" % tex))
	m.set_shader_parameter("radius", RADIUS)
	m.set_shader_parameter("conifer", 1.0 if conifer else 0.0)
	return m

# ------------------------------------------------------------------ geometry
static func _trunk(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides: int, vscale: float) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.FORWARD if absf(ax.z) < 0.9 else Vector3.RIGHT).normalized()
	var w := ax.cross(u)
	var ln := a.distance_to(b)
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		var n0 := u * cos(a0) + w * sin(a0)
		var n1 := u * cos(a1) + w * sin(a1)
		var q := [[a + n0 * r0, n0, Vector2(float(s) / sides, 0)], [a + n1 * r0, n1, Vector2(float(s + 1) / sides, 0)],
			[b + n1 * r1, n1, Vector2(float(s + 1) / sides, ln / vscale)], [b + n0 * r1, n0, Vector2(float(s) / sides, ln / vscale)]]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(q[k][1])
			st.set_uv(q[k][2])
			st.add_vertex(q[k][0])

## A quad from `root` along `dir` (length l), `side` gives its width direction; the normal is the
## direction from the crown centre so the canopy is lit like one soft volume.
static func _card(st: SurfaceTool, root: Vector3, dir: Vector3, side: Vector3, l: float, w: float, nrm: Vector3, ao: float, uv_root_v: bool) -> void:
	var tip := root + dir * l
	var p := [root - side * w * 0.5, root + side * w * 0.5, tip + side * w * 0.5, tip - side * w * 0.5]
	# fir branch texture: stem along u at v=0.5; leaf cluster texture: stem at the bottom centre
	var uv := [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)] if uv_root_v else [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var aos := [ao, ao, minf(ao + 0.35, 1.0), minf(ao + 0.35, 1.0)]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(nrm)
		st.set_color(Color(aos[k], 0, 0))
		st.set_uv(uv[k])
		st.add_vertex(p[k])

func _fir(seed_: int, bark: Material, needles: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var H := rng.randf_range(14.0, 16.0)
	var R := rng.randf_range(3.2, 3.9)
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(st, Vector3(0, -0.3, 0), Vector3(0, H, 0), 0.32, 0.03, 8, 2.0)
	st.commit(mesh)
	mesh.surface_set_material(0, bark)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := 1.6
	while z < H - 0.4:
		var t := (z - 1.6) / (H - 1.6)
		var l := R * pow(1.0 - t, 0.95) + 0.35
		var nb := 7 if t < 0.7 else 5
		var off := rng.randf() * TAU
		for b in nb:
			var az := off + TAU * b / nb + rng.randf_range(-0.3, 0.3)
			var out := Vector3(cos(az), 0, sin(az))
			var droop := rng.randf_range(-0.45, -0.15) * (1.0 - t * 0.5)
			var dir := (out + Vector3(0, droop, 0)).normalized()
			var side := out.cross(Vector3.UP).normalized()
			var root := Vector3(0, z, 0) - out * 0.1
			var nrm := (out * 0.8 + Vector3(0, 0.6, 0)).normalized()
			var ao := lerpf(0.35, 0.8, t)
			for roll in [-0.6, 0.6]:
				var sd := side.rotated(dir, roll)
				_card(st, root, dir, sd, l, l * 0.5, nrm, ao, true)
		z += rng.randf_range(0.45, 0.65)
	# leader at the top
	for k in 3:
		var a := TAU * k / 3.0
		var sd := Vector3(cos(a), 0, sin(a))
		_card(st, Vector3(0, H - 1.6, 0), Vector3.UP, sd, 2.0, 1.0, Vector3.UP, 0.9, true)
	st.commit(mesh)
	mesh.surface_set_material(1, needles)
	return mesh

func _broad(seed_: int, bark: Material, leaves: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var crown := Vector3(0, rng.randf_range(6.8, 7.6), 0)
	var rad := Vector3(rng.randf_range(3.0, 3.6), rng.randf_range(3.0, 3.6), rng.randf_range(3.0, 3.6))
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fork := Vector3(0, 3.6, 0)
	_trunk(st, Vector3(0, -0.3, 0), fork, 0.34, 0.24, 9, 2.0)
	var limbs: Array[Vector3] = []
	for b in 6:
		var az := TAU * b / 6.0 + rng.randf_range(-0.3, 0.3)
		var e := crown + Vector3(cos(az) * rad.x * 0.75, rng.randf_range(-0.5, 1.8), sin(az) * rad.z * 0.75)
		_trunk(st, fork, e, 0.17, 0.05, 6, 2.0)
		limbs.append(e)
	_trunk(st, fork, crown + Vector3(0, rad.y * 0.7, 0), 0.2, 0.05, 6, 2.0)
	st.commit(mesh)
	mesh.surface_set_material(0, bark)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 150:
		# points in the crown ellipsoid, pushed towards its surface
		var d := Vector3(rng.randfn(), rng.randfn() * 0.8, rng.randfn()).normalized()
		var f := pow(rng.randf(), 0.35)
		var p := crown + Vector3(d.x * rad.x, d.y * rad.y, d.z * rad.z) * f
		var out := (p - crown).normalized()
		var dir := (out + Vector3(rng.randf_range(-0.5, 0.5), 0.35, rng.randf_range(-0.5, 0.5))).normalized()
		var side := dir.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()).normalized()
		var sz := rng.randf_range(1.6, 2.4)
		var ao := clampf(0.35 + 0.55 * f + 0.15 * out.y, 0.2, 1.0)
		_card(st, p - dir * sz * 0.35, dir, side, sz, sz, out, ao, false)
	st.commit(mesh)
	mesh.surface_set_material(1, leaves)
	return mesh
