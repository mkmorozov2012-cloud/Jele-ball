class_name Grass
extends MultiMeshInstance3D
## Dense 3D grass around the camera. A fixed grid of blade clumps follows the camera in whole grid steps;
## the shader puts each clump on the baked terrain height, jitters it by a world-space hash, drops it where
## the density map says no grass, and fades it out towards RADIUS.

const RADIUS := 62.0
const SPACING := 0.4
var terrain: Terrain

func _ready() -> void:
	var n := int(RADIUS * 2.0 / SPACING)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _clump()
	mm.instance_count = n * n
	var k := 0
	for j in n:
		for i in n:
			mm.set_instance_transform(k, Transform3D(Basis(), Vector3((i - n / 2) * SPACING, 0, (j - n / 2) * SPACING)))
			k += 1
	mm.custom_aabb = AABB(Vector3(-RADIUS, -100, -RADIUS), Vector3(RADIUS * 2, 1200, RADIUS * 2))
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = 2
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/world/grass.gdshader")
	mat.set_shader_parameter("hmap", terrain.hmap_tex)
	mat.set_shader_parameter("origin", Vector2(Terrain.X0, Terrain.Z0))
	mat.set_shader_parameter("size", Vector2(Terrain.HW, Terrain.HH))
	mat.set_shader_parameter("step", Terrain.STEP)
	mat.set_shader_parameter("radius", RADIUS)
	mat.set_shader_parameter("spacing", SPACING)
	mat.set_shader_parameter("grass_albedo", load("res://assets/tex/leafy_grass_diff.jpg"))
	material_override = mat

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var c := cam.global_position
		global_position = Vector3(snappedf(c.x, SPACING), 0, snappedf(c.z, SPACING))
		visible = c.y - terrain.height(c.x, c.z) < 120.0

## Twelve thin tapered, slightly bent blades; UV.y = 0 at the tip, 1 at the root.
static func _clump() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for b in 12:
		var ang := rng.randf() * TAU
		var off := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
		var h := rng.randf_range(0.22, 0.55)
		var w := rng.randf_range(0.014, 0.026)
		var side := Vector3(cos(ang), 0, sin(ang))
		var lean := Vector3(-sin(ang), 0, cos(ang)) * rng.randf_range(0.1, 0.3)
		var segs := 3
		var pts: Array[Vector3] = []
		for s in segs + 1:
			var t := float(s) / segs
			pts.append(off + Vector3(0, t * h, 0) + lean * t * t * h)
		for s in segs:
			var t0 := float(s) / segs
			var t1 := float(s + 1) / segs
			var w0 := w * (1.0 - t0)
			var w1 := w * (1.0 - t1)
			var a := pts[s] - side * w0
			var bb := pts[s] + side * w0
			var c := pts[s + 1] - side * w1
			var d := pts[s + 1] + side * w1
			var nrm := side.cross(pts[s + 1] - pts[s]).normalized()
			for v in [[a, t0], [bb, t0], [c, t1], [bb, t0], [d, t1], [c, t1]]:
				st.set_normal(nrm)
				st.set_uv(Vector2(0.5, 1.0 - v[1]))
				st.add_vertex(v[0])
	return st.commit()
