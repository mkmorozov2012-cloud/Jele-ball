class_name Props
## Procedural meshes for street and beach dressing: palm, beach umbrella, sun lounger.

static func _leaf_mat(tex: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(tex)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.75
	m.backlight_enabled = true
	m.backlight = Color(0.35, 0.4, 0.15)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

static func palm(seed_: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var H := rng.randf_range(8.0, 11.0)
	var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * rng.randf_range(0.6, 1.8)
	var segs := 10
	var prev_c := Vector3.ZERO
	for s in segs:
		var t0 := float(s) / segs
		var t1 := float(s + 1) / segs
		var c0 := Vector3(0, t0 * H, 0) + lean * t0 * t0
		var c1 := Vector3(0, t1 * H, 0) + lean * t1 * t1
		var r0 := lerpf(0.3, 0.18, t0)
		var r1 := lerpf(0.3, 0.18, t1)
		for k in 8:
			var a0 := TAU * k / 8.0
			var a1 := TAU * (k + 1) / 8.0
			var n0 := Vector3(cos(a0), 0, sin(a0))
			var n1 := Vector3(cos(a1), 0, sin(a1))
			var q := [[c0 + n0 * r0, n0, Vector2(k / 8.0, t0 * H / 2.0)], [c0 + n1 * r0, n1, Vector2((k + 1) / 8.0, t0 * H / 2.0)],
				[c1 + n1 * r1, n1, Vector2((k + 1) / 8.0, t1 * H / 2.0)], [c1 + n0 * r1, n0, Vector2(k / 8.0, t1 * H / 2.0)]]
			for i in [0, 2, 1, 0, 3, 2]:
				st.set_normal(q[i][1])
				st.set_uv(q[i][2])
				st.add_vertex(q[i][0])
		prev_c = c1
	st.commit(mesh)
	var bark := StandardMaterial3D.new()
	bark.albedo_texture = load("res://assets/tex/palm_tree_bark_diff.jpg")
	bark.roughness = 0.95
	bark.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, bark)
	# crown: fronds that rise and then droop, folded into a shallow V
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := prev_c
	var nf := 13
	for f in nf:
		var az := TAU * f / nf + rng.randf_range(-0.2, 0.2)
		var out := Vector3(cos(az), 0, sin(az))
		var side := out.cross(Vector3.UP).normalized()
		var L := rng.randf_range(4.0, 5.2)
		var rise := rng.randf_range(0.4, 0.9)
		var w := 1.3
		var pts: Array[Vector3] = []
		var n := 5
		for i in n + 1:
			var t := float(i) / n
			pts.append(top + out * (t * L) + Vector3(0, rise * L * t - 0.9 * L * t * t, 0))
		for i in n:
			var t0 := float(i) / n
			var t1 := float(i + 1) / n
			var a := pts[i]
			var b := pts[i + 1]
			var nrm := (out * 0.3 + Vector3.UP).normalized()
			var fold := Vector3(0, w * 0.18, 0)
			var row := func(p: Vector3, t: float) -> Array:
				return [[p - side * w * 0.5 + fold, Vector2(t, 0)], [p, Vector2(t, 0.5)], [p + side * w * 0.5 + fold, Vector2(t, 1)]]
			var r0: Array = row.call(a, t0)
			var r1: Array = row.call(b, t1)
			for tri in [[r0[0], r1[0], r0[1]], [r0[1], r1[0], r1[1]], [r0[1], r1[1], r0[2]], [r0[2], r1[1], r1[2]]]:
				for v in tri:
					st.set_normal(nrm)
					st.set_uv(v[1])
					st.add_vertex(v[0])
	st.commit(mesh)
	mesh.surface_set_material(1, _leaf_mat("res://assets/trees/palm_frond.png"))
	return mesh

## Pole + cone canopy; canopy colour comes from the MultiMesh instance colour.
static func umbrella() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var pole := CylinderMesh.new()
	pole.top_radius = 0.025
	pole.bottom_radius = 0.025
	pole.height = 2.4
	pole.radial_segments = 6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(pole, 0, Transform3D(Basis(), Vector3(0, 1.2, 0)))
	st.commit(mesh)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.85, 0.85, 0.82)
	pm.metallic = 0.6
	pm.roughness = 0.4
	mesh.surface_set_material(0, pm)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.03
	cone.bottom_radius = 1.5
	cone.height = 0.45
	cone.radial_segments = 16
	cone.cap_bottom = false
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(cone, 0, Transform3D(Basis(), Vector3(0, 2.3, 0)))
	st.commit(mesh)
	var cm := StandardMaterial3D.new()
	cm.vertex_color_use_as_albedo = true
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.roughness = 0.8
	cm.backlight_enabled = true
	cm.backlight = Color(0.4, 0.4, 0.4)
	mesh.surface_set_material(1, cm)
	return mesh

static func lounger() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seat := BoxMesh.new()
	seat.size = Vector3(0.65, 0.08, 1.3)
	st.append_from(seat, 0, Transform3D(Basis(), Vector3(0, 0.35, 0.25)))
	var back := BoxMesh.new()
	back.size = Vector3(0.65, 0.08, 0.75)
	st.append_from(back, 0, Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0, 0.55, -0.65)))
	for x in [-0.28, 0.28]:
		for z in [-0.5, 0.8]:
			var leg := BoxMesh.new()
			leg.size = Vector3(0.05, 0.35, 0.05)
			st.append_from(leg, 0, Transform3D(Basis(), Vector3(x, 0.17, z)))
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.92, 0.9, 0.86)
	m.roughness = 0.6
	mesh.surface_set_material(0, m)
	return mesh

## Fill a MultiMeshInstance3D with `mesh` at the given transforms (optional colours).
static func scatter(parent: Node3D, mesh: Mesh, xf: Array[Transform3D], cols: Array[Color] = [], range_end := 900.0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		if mm.use_colors:
			mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.visibility_range_end = range_end
	parent.add_child(mmi)
	return mmi

static func _mat(col: Color, metal := 0.0, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	return m

static func _boxes(parts: Array, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		var b := BoxMesh.new()
		b.size = p[0]
		st.append_from(b, 0, Transform3D(p[2] if p.size() > 2 else Basis(), p[1]))
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh

## Park bench facing +z: wooden slats on two iron frames.
static func bench() -> ArrayMesh:
	var mesh := _boxes([[Vector3(1.8, 0.05, 0.14), Vector3(0, 0.45, 0.15)], [Vector3(1.8, 0.05, 0.14), Vector3(0, 0.45, 0.0)], [Vector3(1.8, 0.05, 0.14), Vector3(0, 0.45, -0.15)],
		[Vector3(1.8, 0.12, 0.04), Vector3(0, 0.7, -0.25), Basis(Vector3.RIGHT, -0.25)], [Vector3(1.8, 0.12, 0.04), Vector3(0, 0.86, -0.29), Basis(Vector3.RIGHT, -0.25)]], _mat(Color(0.45, 0.3, 0.18), 0.0, 0.8))
	var frame := _boxes([[Vector3(0.06, 0.45, 0.5), Vector3(-0.8, 0.22, 0)], [Vector3(0.06, 0.45, 0.5), Vector3(0.8, 0.22, 0)], [Vector3(0.06, 0.5, 0.05), Vector3(-0.8, 0.7, -0.26)], [Vector3(0.06, 0.5, 0.05), Vector3(0.8, 0.7, -0.26)]], _mat(Color(0.12, 0.13, 0.13), 0.8, 0.4))
	var st := SurfaceTool.new()
	st.create_from(frame, 0)
	st.commit(mesh)
	mesh.surface_set_material(1, frame.surface_get_material(0))
	return mesh

static func bin() -> ArrayMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.28
	c.bottom_radius = 0.24
	c.height = 0.95
	c.radial_segments = 12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(c, 0, Transform3D(Basis(), Vector3(0, 0.48, 0)))
	var mesh := st.commit()
	mesh.surface_set_material(0, _mat(Color(0.1, 0.22, 0.14), 0.6, 0.5))
	return mesh

static func hydrant() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := CylinderMesh.new()
	body.top_radius = 0.13
	body.bottom_radius = 0.15
	body.height = 0.6
	body.radial_segments = 10
	st.append_from(body, 0, Transform3D(Basis(), Vector3(0, 0.3, 0)))
	var cap := SphereMesh.new()
	cap.radius = 0.14
	cap.height = 0.2
	cap.radial_segments = 10
	cap.rings = 4
	st.append_from(cap, 0, Transform3D(Basis(), Vector3(0, 0.62, 0)))
	var nz := CylinderMesh.new()
	nz.top_radius = 0.06
	nz.bottom_radius = 0.06
	nz.height = 0.42
	nz.radial_segments = 8
	st.append_from(nz, 0, Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(0, 0.42, 0)))
	var mesh := st.commit()
	mesh.surface_set_material(0, _mat(Color(0.7, 0.08, 0.05), 0.2, 0.45))
	return mesh

## Bus shelter facing +z: posts, roof, glass back panel, bench, lit advert panel on one end.
static func shelter() -> ArrayMesh:
	var mesh := _boxes([[Vector3(0.08, 2.5, 0.08), Vector3(-1.9, 1.25, -0.6)], [Vector3(0.08, 2.5, 0.08), Vector3(1.9, 1.25, -0.6)], [Vector3(0.08, 2.5, 0.08), Vector3(-1.9, 1.25, 0.6)], [Vector3(0.08, 2.5, 0.08), Vector3(1.9, 1.25, 0.6)],
		[Vector3(4.1, 0.12, 1.6), Vector3(0, 2.55, 0)], [Vector3(3.6, 0.06, 0.4), Vector3(0, 0.48, -0.35)]], _mat(Color(0.2, 0.22, 0.24), 0.8, 0.35))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.6, 0.7, 0.75, 0.25)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic = 0.3
	var g := _boxes([[Vector3(3.8, 2.2, 0.03), Vector3(0, 1.3, -0.62)]], glass)
	var ad := StandardMaterial3D.new()
	ad.albedo_color = Color(0.9, 0.9, 0.95)
	ad.emission_enabled = true
	ad.emission = Color(0.85, 0.9, 1.0)
	ad.emission_energy_multiplier = 1.6
	var a := _boxes([[Vector3(0.12, 1.7, 1.2), Vector3(1.95, 1.2, 0)]], ad)
	for extra in [g, a]:
		var st := SurfaceTool.new()
		st.create_from(extra, 0)
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, extra.surface_get_material(0))
	return mesh

## Lumpy boulder: a sphere pushed in and out by noise, triplanar rock texture.
static func rock(seed_: int) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 1.4
	sm.radial_segments = 14
	sm.rings = 8
	var arr := sm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = 0.9
	for i in v.size():
		var p := v[i]
		var k := 1.0 + n.get_noise_3dv(p * 1.3) * 0.35
		p *= k
		p.y = maxf(p.y, -0.25)   # flat-ish bottom sunk into the ground
		v[i] = p
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	st.generate_normals()
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/tex/rock_face_03_diff.jpg")
	m.normal_enabled = true
	m.normal_texture = load("res://assets/tex/rock_face_03_nor_gl.jpg")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.35, 0.35, 0.35)
	m.albedo_color = Color(0.8, 0.78, 0.74)
	m.roughness = 0.9
	mesh.surface_set_material(0, m)
	return mesh

## Round shrub of leaf-cluster cards with normals pointing out from its centre.
static func bush(seed_: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Vector3(0, 0.8, 0)
	for k in 26:
		var d := Vector3(rng.randfn(), absf(rng.randfn()) * 0.8, rng.randfn()).normalized()
		var p := c + Vector3(d.x * 1.1, d.y * 0.8, d.z * 1.1) * pow(rng.randf(), 0.4)
		var out := (p - c + Vector3(0, 0.3, 0)).normalized()
		var dir := (out + Vector3(rng.randf_range(-0.5, 0.5), 0.5, rng.randf_range(-0.5, 0.5))).normalized()
		var side := dir.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()).normalized()
		var sz := rng.randf_range(0.9, 1.4)
		var root := p - dir * sz * 0.4
		var tip := root + dir * sz
		var q := [root - side * sz * 0.5, root + side * sz * 0.5, tip + side * sz * 0.5, tip - side * sz * 0.5]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(out)
			st.set_uv(uv[i])
			st.add_vertex(q[i])
	var mesh := st.commit()
	var m := _leaf_mat("res://assets/trees/leaves.png")
	m.albedo_color = Color(0.85, 0.95, 0.75)
	mesh.surface_set_material(0, m)
	return mesh

## Like scatter(), but split into square tiles so far tiles are culled by visibility range.
static func scatter_tiled(parent: Node3D, mesh: Mesh, xf: Array[Transform3D], tile: float, range_end: float) -> void:
	var groups := {}
	for t in xf:
		var key := Vector2i(floori(t.origin.x / tile), floori(t.origin.z / tile))
		if not groups.has(key):
			groups[key] = [] as Array[Transform3D]
		groups[key].append(t)
	for key in groups:
		var mmi := scatter(parent, mesh, groups[key], [], range_end)
		mmi.visibility_range_end_margin = range_end * 0.15
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
