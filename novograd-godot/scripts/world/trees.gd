class_name Trees
## Crossed-quad tree impostors from the forest atlas (variants 0-2 firs, 3 broadleaf), as MultiMeshes.
## With tile > 0 the trees are split into square tiles that fade out with distance.

static var _mat: ShaderMaterial
static var _mesh: Mesh

static func _setup() -> void:
	if _mat:
		return
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform float near_radius = 0.0;
varying float variant;
varying float dist;
float dither(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
void vertex() {
	variant = INSTANCE_CUSTOM.r;
	NORMAL = vec3(0.0, 1.0, 0.0);
	dist = length((MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD).xz);
}
void fragment() {
	vec4 c = texture(atlas, vec2((UV.x + variant) * 0.25, UV.y));
	if (c.a < 0.45) discard;
	// close up the full 3D trees (TreesNear) take over
	if (dither(FRAGCOORD.xy) <= 1.0 - smoothstep(near_radius - 15.0, near_radius, dist)) discard;
	ALBEDO = c.rgb * 1.1;
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.35, 0.4, 0.2);
}
"""
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("atlas", load("res://assets/trees/forest.png"))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ax in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
		var a: Vector3 = -ax * 0.5
		var b: Vector3 = ax * 0.5
		for v in [[a, Vector2(0, 1)], [b + Vector3.UP, Vector2(1, 0)], [b, Vector2(1, 1)], [a, Vector2(0, 1)], [a + Vector3.UP, Vector2(0, 0)], [b + Vector3.UP, Vector2(1, 0)]]:
			st.set_uv(v[1])
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	_mesh = st.commit()

static var _mat_far: ShaderMaterial

static func build(parent: Node3D, xf: Array[Transform3D], variants: PackedInt32Array, tile := 0.0, near := false) -> void:
	_setup()
	var mat := _mat
	if near:
		if not _mat_far:
			_mat_far = _mat.duplicate()
			_mat_far.set_shader_parameter("near_radius", TreesNear.RADIUS)
		mat = _mat_far
		var tn := TreesNear.new()
		tn.xf = xf
		tn.variants = variants
		parent.add_child(tn)
	var groups := {}
	for i in xf.size():
		var key := Vector2i(floori(xf[i].origin.x / tile), floori(xf[i].origin.z / tile)) if tile > 0.0 else Vector2i.ZERO
		if not groups.has(key):
			groups[key] = []
		groups[key].append(i)
	for key in groups:
		var ids: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _mesh
		mm.instance_count = ids.size()
		for k in ids.size():
			var i: int = ids[k]
			var v := variants[i]
			var size := Vector3(6.8, 13.6, 6.8) if v == 3 else Vector3(9.5, 18.9, 9.5)
			mm.set_instance_transform(k, Transform3D(xf[i].basis.scaled(size * 0.8), xf[i].origin))
			mm.set_instance_custom_data(k, Color(v, 0, 0, 0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		if tile > 0.0:
			mmi.visibility_range_end = 1800.0
			mmi.visibility_range_end_margin = 200.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		parent.add_child(mmi)
