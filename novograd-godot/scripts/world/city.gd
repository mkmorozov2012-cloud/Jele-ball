class_name City
extends Node3D
## Procedural city: a 22x22 grid of blocks (90 m apart, 16 m roads, ~2 km across) with raised sidewalks,
## districts, buildings with window facades, street lights and kerbside parking spots.

const BLOCK := 90.0
const ROAD := 16.0
const GRID := 22
const HALF := BLOCK * GRID / 2.0
const CURB := 0.15
const SIDEWALK := 4.0
const RING := 1250.0  # ring highway around the city
const SPECIAL := {"10,11": "plaza", "6,6": "park", "15,15": "park", "11,3": "park", "4,12": "park", "17,7": "park",
	"8,18": "park", "19,13": "park", "2,4": "park", "9,15": "parking", "14,7": "parking", "5,9": "parking", "16,17": "parking"}
const CLUBS := ["ПУЛЬС", "НЕОН", "ОРБИТА", "ПОЛНОЧЬ", "ВОЛНА", "КОБАЛЬТ", "ЭХО", "МАГНИТ", "ФОКУС", "РИТМ", "ЗЕНИТ", "ЛУНА"]
const NEON := [Color(1.0, 0.15, 0.6), Color(0.1, 0.8, 1.0), Color(0.7, 0.25, 1.0), Color(1.0, 0.45, 0.1), Color(0.2, 1.0, 0.45)]
const DISTRICT_NAMES := {"downtown": "Деловой центр", "residential": "Старый город", "rich": "Серебряные холмы",
	"industrial": "Промзона", "park": "Парк", "parking": "Парковка", "plaza": "Площадь", "nightlife": "Неоновый квартал", "suburbs": "Пригород", "outskirts": "Окраина"}

var rng := RandomNumberGenerator.new()
var mats := {}
var car_spots: Array = []        # [Vector3, heading]
var blocks: Array = []           # {x0,x1,z0,z1,kind}
var _light_xf: Array[Transform3D] = []
var _tree_xf: Array[Transform3D] = []
var lamp_points: Array[Vector3] = [] # lamp heads, for night lights

static func line_at(i: int) -> float:
	return -HALF + i * BLOCK

static func district_of(bx: int, bz: int) -> String:
	var key := "%d,%d" % [bx, bz]
	if SPECIAL.has(key):
		return SPECIAL[key]
	var c := (GRID - 1) / 2.0
	var d: float = max(abs(bx - c), abs(bz - c))
	if d <= 2.5:
		return "downtown"
	if bx >= 14 and bx <= 16 and bz >= 9 and bz <= 12:
		return "nightlife"
	if bz <= 6 and bx >= 14:
		return "rich"
	if bz >= 15 and bx <= 6:
		return "industrial"
	if d >= 7.5:
		return "suburbs"
	return "residential"

func district_at(p: Vector3) -> String:
	if abs(p.x) > HALF + 8 or abs(p.z) > HALF + 8:
		return DISTRICT_NAMES.outskirts
	var bx := clampi(int(floor((p.x + HALF) / BLOCK)), 0, GRID - 1)
	var bz := clampi(int(floor((p.z + HALF) / BLOCK)), 0, GRID - 1)
	return DISTRICT_NAMES[district_of(bx, bz)]

# ---------------------------------------------------------------------------------------------
func build() -> void:
	rng.seed = 77
	_materials()
	_ground()
	for bx in GRID:
		for bz in GRID:
			_block(bx, bz)
	_street_lights()
	_trees()

func _tex(n: String) -> Texture2D:
	var p := "res://assets/tex/%s.jpg" % n
	return load(p) if ResourceLoader.exists(p) else null

func _pbr(n: String, metres: float, tint := Color.WHITE) -> BaseMaterial3D:
	var m := ORMMaterial3D.new()
	m.albedo_texture = _tex(n + "_diff")
	m.albedo_color = tint
	var nor := _tex(n + "_nor_gl")
	if nor:
		m.normal_enabled = true
		m.normal_texture = nor
	var orm := _tex(n + "_arm")
	if orm:
		m.orm_texture = orm
	else:
		m.roughness = 0.9
	m.uv1_scale = Vector3(1.0 / metres, 1.0 / metres, 1.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _facade(n: String, cell: Vector2, win: Vector2, glass: Color, tint := Color.WHITE, metres := 3.0, shop := 0.0, sill := 0.9) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/world/facade.gdshader")
	m.set_shader_parameter("wall_albedo", _tex(n + "_diff"))
	m.set_shader_parameter("wall_normal", _tex(n + "_nor_gl"))
	m.set_shader_parameter("wall_orm", _tex(n + "_arm"))
	m.set_shader_parameter("wall_tint", tint)
	m.set_shader_parameter("tex_metres", metres)
	m.set_shader_parameter("cell", cell)
	m.set_shader_parameter("window", win)
	m.set_shader_parameter("glass_tint", glass)
	m.set_shader_parameter("ground_floor", shop)
	m.set_shader_parameter("sill", sill)
	return m

func _materials() -> void:
	mats.sidewalk = _pbr("concrete_pavement", 3.0, Color(0.92, 0.9, 0.86))
	mats.plaza = _pbr("concrete_pavement", 3.0, Color(1.0, 0.97, 0.92))
	mats.curb = _pbr("concrete_floor_02", 2.0)
	mats.roof = _pbr("concrete_floor_02", 4.0, Color(0.6, 0.6, 0.6))
	mats.lawn = _pbr("leafy_grass", 3.0, Color(0.72, 0.92, 0.6))
	mats.tiles = _pbr("clay_roof_tiles_02", 3.0)
	mats.slate = _pbr("grey_roof_tiles_02", 3.0)
	mats.lot = _pbr("asphalt_05", 4.0)
	mats.lot.albedo_texture = _tex("asphalt")
	mats.trim = _pbr("concrete_floor_02", 2.0, Color(0.85, 0.84, 0.8))
	# facades: glass curtain wall, offices, brick, stucco, villas, warehouses
	mats.glass = _facade("concrete_tile_facade", Vector2(1.8, 3.6), Vector2(1.72, 3.3), Color(0.12, 0.2, 0.26), Color(0.7, 0.72, 0.75), 3.0, 0.0, 0.15)
	mats.glass2 = _facade("concrete_tile_facade", Vector2(1.5, 3.5), Vector2(1.42, 3.2), Color(0.16, 0.17, 0.16), Color(0.55, 0.55, 0.55), 3.0, 0.0, 0.15)
	mats.office = _facade("concrete_tile_facade", Vector2(3.0, 3.6), Vector2(2.3, 2.1), Color(0.1, 0.13, 0.16), Color.WHITE, 3.0, 4.5)
	mats.brick = _facade("brick_wall_001", Vector2(3.2, 3.2), Vector2(1.3, 1.8), Color(0.08, 0.09, 0.1), Color.WHITE, 2.5, 3.8)
	mats.stucco = _facade("white_stucco", Vector2(3.4, 3.2), Vector2(1.5, 1.8), Color(0.08, 0.1, 0.12), Color(0.95, 0.9, 0.82), 3.0, 3.8)
	mats.beige = _facade("beige_wall_001", Vector2(3.2, 3.2), Vector2(1.4, 1.8), Color(0.08, 0.09, 0.1), Color.WHITE, 3.0, 3.8)
	mats.villa = _facade("white_stucco", Vector2(4.5, 3.3), Vector2(2.6, 2.2), Color(0.1, 0.13, 0.16), Color.WHITE, 3.0, 0.0, 0.5)
	mats.house_s = _facade("white_stucco", Vector2(3.6, 3.0), Vector2(1.3, 1.5), Color(0.08, 0.1, 0.12), Color(0.95, 0.88, 0.78), 3.0, 0.0, 0.9)
	mats.house_b = _facade("brick_wall_001", Vector2(3.6, 3.0), Vector2(1.3, 1.5), Color(0.08, 0.09, 0.1), Color.WHITE, 2.5, 0.0, 0.9)
	mats.metal = _facade("box_profile_metal_sheet", Vector2(9.0, 6.0), Vector2(4.0, 1.0), Color(0.15, 0.17, 0.18), Color(0.85, 0.88, 0.9), 3.0, 0.0, 4.2)

func _ground() -> void:
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://scripts/world/ground.gdshader")
	gm.set_shader_parameter("asphalt_albedo", _tex("asphalt"))
	gm.set_shader_parameter("asphalt_normal", _tex("asphalt_05_nor_gl"))
	gm.set_shader_parameter("asphalt_orm", _tex("asphalt_05_arm"))
	gm.set_shader_parameter("grass_albedo", _tex("leafy_grass_diff"))
	gm.set_shader_parameter("grass_normal", _tex("leafy_grass_nor_gl"))
	var pm := PlaneMesh.new()
	gm.set_shader_parameter("half_city", HALF)
	gm.set_shader_parameter("ring", RING)
	pm.size = Vector2(8000, 8000)
	pm.subdivide_width = 160
	pm.subdivide_depth = 160
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = gm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	add_child(body)

func _box_col(body: StaticBody3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	cs.shape = b
	cs.position = Vector3((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	body.add_child(cs)

func _building(B: MeshBuilder, body: StaticBody3D, x0: float, x1: float, z0: float, z1: float, h: float, mat: String, cornice := true, roof := "") -> void:
	_maxh = maxf(_maxh, h)
	var col := Color(rng.randf(), rng.randf_range(0.12, 0.35), rng.randf())
	B.walls(mat, x0, x1, CURB, CURB + h, z0, z1, col)
	if roof != "":
		_gable(B, roof, mat, x0, x1, z0, z1, CURB + h, minf(x1 - x0, z1 - z0) * 0.32, col)
		_box_col(body, x0, x1, 0, CURB + h, z0, z1)
		return
	B.top("roof", x0, x1, CURB + h, z0, z1)
	if cornice:
		B.box("trim", x0 - 0.25, x1 + 0.25, CURB + h - 0.25, CURB + h + 0.55, z0 - 0.25, z1 + 0.25)
	# rooftop clutter
	if x1 - x0 > 8 and z1 - z0 > 8:
		for k in rng.randi_range(1, 3):
			var ax := rng.randf_range(x0 + 1.5, x1 - 3.0)
			var az := rng.randf_range(z0 + 1.5, z1 - 3.0)
			B.box("trim", ax, ax + 1.4, CURB + h, CURB + h + 1.0, az, az + 1.0)
	_box_col(body, x0, x1, 0, CURB + h, z0, z1)

var _maxh := 0.0
# Gable roof with the ridge along the longer side, 0.5 m eaves; the gable ends use the wall material.
func _gable(B: MeshBuilder, k: String, wall: String, x0: float, x1: float, z0: float, z1: float, y: float, rh: float, col: Color) -> void:
	if z1 - z0 > x1 - x0: # ridge along z: build in swapped axes
		var sw := func(v: Vector3) -> Vector3: return Vector3(v.z, v.y, v.x)
		_gable_q(B, k, wall, z0, z1, x0, x1, y, rh, col, sw)
	else:
		_gable_q(B, k, wall, x0, x1, z0, z1, y, rh, col, func(v: Vector3) -> Vector3: return v)

func _gable_q(B: MeshBuilder, k: String, wall: String, x0: float, x1: float, z0: float, z1: float, y: float, rh: float, col: Color, f: Callable) -> void:
	var zc := (z0 + z1) / 2
	var hd := zc - z0
	var o := 0.5
	var sl := Vector2(hd + o, rh * (hd + o) / hd).length()
	var ye := y - rh * o / hd
	var swapped: bool = f.call(Vector3(1, 0, 0)).z == 1.0
	var n0: Vector3 = f.call(Vector3(0, hd, -rh).normalized())
	var n1: Vector3 = f.call(Vector3(0, hd, rh).normalized())
	var A := func(v: Vector3) -> Vector3: return f.call(v)
	# swapping axes mirrors the winding, so swap the corner order too
	if not swapped:
		B.quad(k, A.call(Vector3(x1 + o, ye, z0 - o)), A.call(Vector3(x0 - o, ye, z0 - o)), A.call(Vector3(x0 - o, y + rh, zc)), A.call(Vector3(x1 + o, y + rh, zc)), n0, Vector2(0, 0), Vector2(x1 - x0 + 2 * o, 0), Vector2(x1 - x0 + 2 * o, sl), Vector2(0, sl))
		B.quad(k, A.call(Vector3(x0 - o, ye, z1 + o)), A.call(Vector3(x1 + o, ye, z1 + o)), A.call(Vector3(x1 + o, y + rh, zc)), A.call(Vector3(x0 - o, y + rh, zc)), n1, Vector2(0, 0), Vector2(x1 - x0 + 2 * o, 0), Vector2(x1 - x0 + 2 * o, sl), Vector2(0, sl))
		B.quad(wall, Vector3(x0, y, z0), Vector3(x0, y, z1), Vector3(x0, y + rh, zc), Vector3(x0, y + rh, zc), Vector3.LEFT, Vector2(z0, y), Vector2(z1, y), Vector2(zc, y + rh), Vector2(zc, y + rh), col)
		B.quad(wall, Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x1, y + rh, zc), Vector3(x1, y + rh, zc), Vector3.RIGHT, Vector2(z1, y), Vector2(z0, y), Vector2(zc, y + rh), Vector2(zc, y + rh), col)
	else:
		B.quad(k, A.call(Vector3(x0 - o, ye, z0 - o)), A.call(Vector3(x1 + o, ye, z0 - o)), A.call(Vector3(x1 + o, y + rh, zc)), A.call(Vector3(x0 - o, y + rh, zc)), n0, Vector2(0, 0), Vector2(x1 - x0 + 2 * o, 0), Vector2(x1 - x0 + 2 * o, sl), Vector2(0, sl))
		B.quad(k, A.call(Vector3(x1 + o, ye, z1 + o)), A.call(Vector3(x0 - o, ye, z1 + o)), A.call(Vector3(x0 - o, y + rh, zc)), A.call(Vector3(x1 + o, y + rh, zc)), n1, Vector2(0, 0), Vector2(x1 - x0 + 2 * o, 0), Vector2(x1 - x0 + 2 * o, sl), Vector2(0, sl))
		B.quad(wall, A.call(Vector3(x0, y, z1)), A.call(Vector3(x0, y, z0)), A.call(Vector3(x0, y + rh, zc)), A.call(Vector3(x0, y + rh, zc)), A.call(Vector3.LEFT), Vector2(z1, y), Vector2(z0, y), Vector2(zc, y + rh), Vector2(zc, y + rh), col)
		B.quad(wall, A.call(Vector3(x1, y, z0)), A.call(Vector3(x1, y, z1)), A.call(Vector3(x1, y + rh, zc)), A.call(Vector3(x1, y + rh, zc)), A.call(Vector3.RIGHT), Vector2(z0, y), Vector2(z1, y), Vector2(zc, y + rh), Vector2(zc, y + rh), col)

func _block(bx: int, bz: int) -> void:
	_maxh = 0.0
	var body := StaticBody3D.new()
	add_child(body)
	var x0 := line_at(bx) + ROAD / 2
	var x1 := line_at(bx + 1) - ROAD / 2
	var z0 := line_at(bz) + ROAD / 2
	var z1 := line_at(bz + 1) - ROAD / 2
	var kind := district_of(bx, bz)
	blocks.append({"x0": x0, "x1": x1, "z0": z0, "z1": z1, "kind": kind})
	var B := MeshBuilder.new()
	# raised sidewalk slab with kerb
	B.top("sidewalk", x0, x1, CURB, z0, z1)
	B.walls("curb", x0, x1, 0, CURB, z0, z1)
	_box_col(body, x0, x1, -0.2, CURB, z0, z1)
	var ix0 := x0 + SIDEWALK
	var ix1 := x1 - SIDEWALK
	var iz0 := z0 + SIDEWALK
	var iz1 := z1 - SIDEWALK
	match kind:
		"downtown":
			B.top("plaza", ix0, ix1, CURB + 0.004, iz0, iz1)
			var centre: float = (2.5 - max(abs(bx - 10.5), abs(bz - 10.5))) * 0.6
			var subs := [[ix0, ix1, iz0, iz1]]
			if rng.randf() < 0.65:
				var mx := (ix0 + ix1) / 2
				var mz := (iz0 + iz1) / 2
				subs = [[ix0, mx - 2, iz0, mz - 2], [mx + 2, ix1, iz0, mz - 2], [ix0, mx - 2, mz + 2, iz1], [mx + 2, ix1, mz + 2, iz1]]
			for s in subs:
				var w: float = s[1] - s[0]
				var d: float = s[3] - s[2]
				var sw := w * rng.randf_range(0.78, 0.95)
				var sd := d * rng.randf_range(0.78, 0.95)
				var cx: float = (s[0] + s[1]) / 2
				var cz: float = (s[2] + s[3]) / 2
				var h := rng.randf_range(30, 75) + centre * rng.randf_range(30, 110) + (30.0 if subs.size() == 1 else 0.0)
				var mat: String = ["glass", "glass2", "office"][rng.randi() % 3]
				if h > 70 and rng.randf() < 0.6: # podium + tower
					var ph := rng.randf_range(9, 16)
					_building(B, body, s[0], s[1], s[2], s[3], ph, "office")
					_building(B, body, cx - sw * 0.35, cx + sw * 0.35, cz - sd * 0.35, cz + sd * 0.35, h, mat, false)
				else:
					_building(B, body, cx - sw / 2, cx + sw / 2, cz - sd / 2, cz + sd / 2, h, mat, mat == "office")
		"residential":
			var dep := 13.0
			for side in 4:
				var h := rng.randf_range(12, 26)
				var mat: String = ["brick", "stucco", "beige"][rng.randi() % 3]
				match side:
					0: _building(B, body, ix0, ix1, iz0, iz0 + dep, h, mat)
					1: _building(B, body, ix0, ix1, iz1 - dep, iz1, h, mat)
					2: _building(B, body, ix0, ix0 + dep, iz0 + dep + 0.5, iz1 - dep - 0.5, h * 0.9, mat)
					3: _building(B, body, ix1 - dep, ix1, iz0 + dep + 0.5, iz1 - dep - 0.5, h * 0.9, mat)
			B.top("lawn", ix0 + dep + 0.5, ix1 - dep - 0.5, CURB + 0.004, iz0 + dep + 0.5, iz1 - dep - 0.5)
		"rich":
			B.top("lawn", ix0, ix1, CURB + 0.004, iz0, iz1)
			for k in 4:
				var qx := ix0 + (k % 2) * (ix1 - ix0) / 2
				var qz := iz0 + (k / 2) * (iz1 - iz0) / 2
				var w := rng.randf_range(14, 20)
				var d := rng.randf_range(11, 16)
				var cx := qx + (ix1 - ix0) / 4
				var cz := qz + (iz1 - iz0) / 4
				_building(B, body, cx - w / 2, cx + w / 2, cz - d / 2, cz + d / 2, rng.randf_range(6.5, 10), "villa", false, "slate" if k % 2 else "tiles")
				_tree_xf.append(_tree_at(cx + w / 2 + 4, cz))
				_tree_xf.append(_tree_at(cx - w / 2 - 4, cz + 3))
		"industrial":
			B.top("lot", ix0, ix1, CURB + 0.004, iz0, iz1)
			_building(B, body, ix0 + 2, ix1 - 2, iz0 + 2, iz0 + 30, rng.randf_range(8, 13), "metal", false)
			_building(B, body, ix0 + 2, ix0 + 30, iz1 - 26, iz1 - 2, rng.randf_range(7, 11), "metal", false)
		"park":
			B.top("lawn", ix0 - 3, ix1 + 3, CURB + 0.004, iz0 - 3, iz1 + 3)
			for i in 40:
				_tree_xf.append(_tree_at(rng.randf_range(ix0, ix1), rng.randf_range(iz0, iz1)))
		"parking":
			B.top("lot", ix0 - 2, ix1 + 2, CURB + 0.004, iz0 - 2, iz1 + 2)
			for i in 6:
				car_spots.append([Vector3(rng.randf_range(ix0 + 4, ix1 - 4), CURB, rng.randf_range(iz0 + 4, iz1 - 4)), rng.randf() * TAU])
		"plaza":
			B.top("plaza", ix0, ix1, CURB + 0.004, iz0, iz1)
			for i in 12:
				_tree_xf.append(_tree_at(ix0 + 6 + (i % 4) * (ix1 - ix0 - 12) / 3.0, iz0 + 6 + (i / 4) * (iz1 - iz0 - 12) / 2.0))
		"suburbs":
			# two rows of small houses with gardens
			B.top("lawn", ix0, ix1, CURB + 0.004, iz0, iz1)
			for k in 6:
				var cw := (ix1 - ix0) / 3.0
				var cx := ix0 + cw * (k % 3 + 0.5)
				var cz := iz0 + 12.0 if k < 3 else iz1 - 12.0
				var w := rng.randf_range(10, 15)
				var d := rng.randf_range(8, 11)
				var mat: String = ["villa", "house_s", "house_b"][rng.randi() % 3]
				_building(B, body, cx - w / 2, cx + w / 2, cz - d / 2, cz + d / 2, rng.randf_range(5.5, 7.0), mat, false, "tiles" if rng.randf() < 0.6 else "slate")
				if rng.randf() < 0.7:
					_tree_xf.append(_tree_at(cx + rng.randf_range(-cw / 2 + 3, cw / 2 - 3), (iz0 + iz1) / 2 + rng.randf_range(-6, 6)))
		"nightlife":
			# perimeter of dark, low buildings; the street-facing ground floors are clubs with neon signs
			var dep := 14.0
			for side in 4:
				var h := rng.randf_range(9, 18)
				var mat: String = ["brick", "glass2", "metal"][rng.randi() % 3]
				match side:
					0: _building(B, body, ix0, ix1, iz0, iz0 + dep, h, mat)
					1: _building(B, body, ix0, ix1, iz1 - dep, iz1, h, mat)
					2: _building(B, body, ix0, ix0 + dep, iz0 + dep + 0.5, iz1 - dep - 0.5, h, mat)
					3: _building(B, body, ix1 - dep, ix1, iz0 + dep + 0.5, iz1 - dep - 0.5, h, mat)
			B.top("lot", ix0 + dep + 0.5, ix1 - dep - 0.5, CURB + 0.004, iz0 + dep + 0.5, iz1 - dep - 0.5)
			_club(Vector3((ix0 + ix1) / 2, 0, iz0), PI)
			_club(Vector3((ix0 + ix1) / 2, 0, iz1), 0.0)
	var grp := Node3D.new()
	add_child(grp)
	B.commit(grp, mats)
	# only skyline-sized blocks stay visible far away
	for mi in grp.get_children():
		mi.visibility_range_end = 650.0 + _maxh * 18.0
		mi.visibility_range_end_margin = 60.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	# street lights along the kerbs; kerbside parking on the outer lane (right-hand traffic)
	for t in [0.22, 0.72]:
		_light(x0 + 0.6, z0 + (z1 - z0) * t, -PI / 2)
		_light(x1 - 0.6, z0 + (z1 - z0) * (1 - t), PI / 2)
		_light(x0 + (x1 - x0) * (1 - t), z0 + 0.6, PI)
		_light(x0 + (x1 - x0) * t, z1 - 0.6, 0)
	if rng.randf() < 0.5:
		car_spots.append([Vector3(x0 - 2.3, 0, (z0 + z1) / 2 + rng.randf_range(-20, 20)), PI])
	if rng.randf() < 0.5:
		car_spots.append([Vector3(x1 + 2.3, 0, (z0 + z1) / 2 + rng.randf_range(-20, 20)), 0.0])

# Club front: neon name sign, neon strip, dark entrance and a coloured light (exterior only).
var _club_i := 0
func _club(at: Vector3, rot: float) -> void:
	var col: Color = NEON[_club_i % NEON.size()]
	var root := Node3D.new()
	root.position = at
	root.rotation.y = rot   # rot 0: facade faces +z
	add_child(root)
	var sign := Label3D.new()
	sign.text = CLUBS[_club_i % CLUBS.size()]
	_club_i += 1
	sign.font_size = 160
	sign.pixel_size = 0.012
	sign.outline_size = 24
	sign.modulate = Color(1.0, 1.0, 1.0) + col * 2.0
	sign.outline_modulate = col * 3.0
	sign.shaded = false
	sign.double_sided = false
	sign.position = Vector3(0, CURB + 5.2, 0.25)
	sign.visibility_range_end = 500.0
	root.add_child(sign)
	var neon := StandardMaterial3D.new()
	neon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	neon.albedo_color = col * 4.0
	for y in [CURB + 3.6, CURB + 7.0]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(22, 0.12, 0.12)
		bar.mesh = bm
		bar.material_override = neon
		bar.position = Vector3(0, y, 0.12)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.visibility_range_end = 500.0
		root.add_child(bar)
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(3.0, 3.0, 0.1)
	door.mesh = dm
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.02, 0.02, 0.025)
	dmat.roughness = 0.2
	dmat.metallic = 0.5
	door.material_override = dmat
	door.position = Vector3(0, CURB + 1.5, 0.05)
	root.add_child(door)
	var lt := OmniLight3D.new()
	lt.light_color = col
	lt.light_energy = 3.0
	lt.omni_range = 14.0
	lt.position = Vector3(0, CURB + 4.0, 2.5)
	lt.distance_fade_enabled = true
	lt.distance_fade_begin = 200.0
	lt.distance_fade_length = 50.0
	root.add_child(lt)

func _tree_at(x: float, z: float) -> Transform3D:
	var s := rng.randf_range(0.8, 1.25)
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, CURB, z))

# Street light: pole on the kerb, arm towards the road (rot: direction of the arm, 0 = +z).
func _light(x: float, z: float, rot: float) -> void:
	_light_xf.append(Transform3D(Basis(Vector3.UP, rot), Vector3(x, CURB, z)))
	lamp_points.append(Vector3(x + sin(rot) * 2.1, CURB + 7.2, z + cos(rot) * 2.1))

func _street_lights() -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.08
	pole.bottom_radius = 0.13
	pole.height = 7.5
	pole.radial_segments = 8
	var arm := BoxMesh.new()
	arm.size = Vector3(0.1, 0.1, 2.3)
	var head := BoxMesh.new()
	head.size = Vector3(0.45, 0.14, 0.8)
	var st := SurfaceTool.new()
	st.append_from(pole, 0, Transform3D(Basis(), Vector3(0, 3.75, 0)))
	st.append_from(arm, 0, Transform3D(Basis(), Vector3(0, 7.4, 1.1)))
	var mesh := st.commit()
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.23, 0.25, 0.27)
	metal.metallic = 0.7
	metal.roughness = 0.45
	mesh.surface_set_material(0, metal)
	var lens := StandardMaterial3D.new()
	lens.albedo_color = Color(0.9, 0.9, 0.85)
	lens.emission_enabled = true
	lens.emission = Color(1.0, 0.85, 0.6)
	lens.emission_energy_multiplier = 0.0
	mats.lamp_lens = lens
	head.material = lens
	for m in [[mesh, Vector3.ZERO], [head, Vector3(0, 7.3, 2.1)]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m[0]
		mm.instance_count = _light_xf.size()
		for i in _light_xf.size():
			mm.set_instance_transform(i, _light_xf[i].translated_local(m[1]))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		add_child(mmi)

# Trees: crossed-quad impostors from the forest atlas (4 variants side by side).
func _trees() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
varying float variant;
void vertex() { variant = INSTANCE_CUSTOM.r; NORMAL = vec3(0.0, 1.0, 0.0); }
void fragment() {
	vec4 c = texture(atlas, vec2((UV.x + variant) * 0.25, UV.y));
	if (c.a < 0.45) discard;
	ALBEDO = c.rgb * 1.1;
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.35, 0.4, 0.2);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("atlas", load("res://assets/trees/forest.png"))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ax in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
		var a: Vector3 = -ax * 0.5
		var b: Vector3 = ax * 0.5
		for v in [[a, Vector2(0, 1)], [b + Vector3.UP, Vector2(1, 0)], [b, Vector2(1, 1)], [a, Vector2(0, 1)], [a + Vector3.UP, Vector2(0, 0)], [b + Vector3.UP, Vector2(1, 0)]]:
			st.set_uv(v[1])
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	var mesh := st.commit()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = _tree_xf.size()
	for i in _tree_xf.size():
		var v := 3 if rng.randf() < 0.6 else rng.randi() % 3 # mostly broadleaf in town
		var size := Vector3(6.8, 13.6, 6.8) if v == 3 else Vector3(9.5, 18.9, 9.5)
		var t := _tree_xf[i]
		mm.set_instance_transform(i, Transform3D(t.basis.scaled(size * 0.8), t.origin))
		mm.set_instance_custom_data(i, Color(v, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = m
	add_child(mmi)
