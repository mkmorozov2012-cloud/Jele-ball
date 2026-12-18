class_name City
extends Node3D
## Procedural town on a grid of blocks (90 m apart, 16 m roads) with raised sidewalks, districts,
## buildings with window facades, street lights and kerbside parking spots.
## style: "metro" (22x22 coastal metropolis), "town" (small quiet town), "ski" (snowy resort village).

const BLOCK := 90.0
const ROAD := 16.0
const CURB := 0.15
const SIDEWALK := 4.0
const RING := 1250.0  # ring highway around the city
const SPECIAL := {"10,11": "bank", "6,6": "park", "15,15": "park", "11,3": "park", "4,12": "park", "17,7": "park",
	"8,18": "park", "19,13": "park", "2,4": "park", "9,15": "parking", "14,7": "parking", "5,9": "parking", "16,17": "parking"}
const CLUBS := ["ПУЛЬС", "НЕОН", "ОРБИТА", "ПОЛНОЧЬ", "ВОЛНА", "КОБАЛЬТ", "ЭХО", "МАГНИТ", "ФОКУС", "РИТМ", "ЗЕНИТ", "ЛУНА"]
const NEON := [Color(1.0, 0.15, 0.6), Color(0.1, 0.8, 1.0), Color(0.7, 0.25, 1.0), Color(1.0, 0.45, 0.1), Color(0.2, 1.0, 0.45)]
const DISTRICT_NAMES := {"downtown": "Деловой центр", "residential": "Старый город", "rich": "Серебряные холмы",
	"industrial": "Промзона", "park": "Парк", "parking": "Парковка", "plaza": "Площадь", "nightlife": "Неоновый квартал", "bank": "Банковская площадь", "suburbs": "Пригород", "outskirts": "Окраина"}

var rng := RandomNumberGenerator.new()
var mats := {}
var car_spots: Array = []        # [Vector3, heading]
var blocks: Array = []           # {x0,x1,z0,z1,kind}
var _light_xf: Array[Transform3D] = []
var _tree_xf: Array[Transform3D] = []
## Street furniture transforms by prop name (benches, bins, hydrants, bus shelters).
var _furn := {"bench": [], "bin": [], "hydrant": [], "shelter": []}
var lamp_points: Array[Vector3] = [] # lamp heads, for night lights
var club_points: Array = []          # [door position, name]
var bank_door := Vector3.ZERO

var origin := Vector3.ZERO
var grid := 22
var style := "metro"
var half := BLOCK * 11.0

func _init(o := Vector3.ZERO, g := 22, st := "metro") -> void:
	origin = o
	grid = g
	style = st
	half = BLOCK * g / 2.0

func line_x(i: int) -> float:
	return origin.x - half + i * BLOCK

func line_z(i: int) -> float:
	return origin.z - half + i * BLOCK

func district_of(bx: int, bz: int) -> String:
	var key := "%d,%d" % [bx, bz]
	var c := (grid - 1) / 2.0
	var d: float = max(abs(bx - c), abs(bz - c))
	if style == "town":
		if key == "2,5" or key == "5,1":
			return "park"
		if d <= 0.5:
			return "residential"
		if bz >= 6 and bx <= 1:
			return "industrial"
		return "suburbs"
	if style == "ski":
		return {"2,2": "nightlife", "3,2": "residential", "2,3": "plaza"}.get(key, "suburbs")
	if SPECIAL.has(key):
		return SPECIAL[key]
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

## Index into blocks of the block under p, -1 outside the town.
func block_at(p: Vector3) -> int:
	var l := p - origin
	if abs(l.x) > half or abs(l.z) > half:
		return -1
	var bx := clampi(int(floor((l.x + half) / BLOCK)), 0, grid - 1)
	var bz := clampi(int(floor((l.z + half) / BLOCK)), 0, grid - 1)
	return bx * grid + bz

func district_at(p: Vector3) -> String:
	var l := p - origin
	if abs(l.x) > half + 8 or abs(l.z) > half + 8:
		return ""
	var bx := clampi(int(floor((l.x + half) / BLOCK)), 0, grid - 1)
	var bz := clampi(int(floor((l.z + half) / BLOCK)), 0, grid - 1)
	return DISTRICT_NAMES[district_of(bx, bz)]

# ---------------------------------------------------------------------------------------------
func build() -> void:
	rng.seed = 77 + grid
	_materials()
	for bx in grid:
		for bz in grid:
			_block(bx, bz)
	_street_lights()
	_trees()
	_furniture()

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

func _hwall(n: String, metres: float, paint: float, gain := 1.0, swap := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/world/house_wall.gdshader")
	m.set_shader_parameter("alb", _tex(n + "_diff"))
	m.set_shader_parameter("nor", _tex(n + "_nor_gl"))
	m.set_shader_parameter("orm", _tex(n + "_arm"))
	m.set_shader_parameter("metres", metres)
	m.set_shader_parameter("paint", paint)
	m.set_shader_parameter("gain", gain)
	m.set_shader_parameter("swap", swap)
	return m

func _materials() -> void:
	# detailed houses (House)
	mats.hw_siding = _hwall("white_planks_clean", 2.0, 1.0, 1.25, true)
	mats.hw_plaster = _hwall("white_plaster_02", 2.5, 1.0, 2.0)
	mats.hw_brick = _hwall("red_brick_03", 2.0, 0.0)
	mats.hw_blue = _hwall("blue_painted_planks", 2.0, 0.0)
	var hg := ShaderMaterial.new()
	hg.shader = preload("res://scripts/world/house_glass.gdshader")
	mats.hglass = hg
	mats.frame = _pbr("concrete_floor_02", 1.0, Color(0.96, 0.96, 0.94))
	mats.frame.roughness = 0.5
	mats.found = _pbr("concrete_floor_02", 1.5, Color(0.55, 0.53, 0.5))
	mats.slate2 = _pbr("roof_slates_02", 2.5)
	var ht := StandardMaterial3D.new()
	ht.albedo_color = Color(0.9, 0.9, 0.87)
	ht.roughness = 0.6
	mats.htrim = ht
	var hl := ShaderMaterial.new()
	hl.shader = preload("res://scripts/world/house_lamp.gdshader")
	mats.hlamp = hl
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.5, 0.52, 0.53)
	hm.metallic = 0.7
	hm.roughness = 0.4
	mats.hmetal = hm
	mats.hw_metal = _hwall("box_profile_metal_sheet", 1.5, 1.0, 2.6)
	mats.hw_metal.set_shader_parameter("desat", 1.0)
	mats.hw_metal.set_shader_parameter("streak_col", Color(0.35, 0.17, 0.07))
	mats.hw_metal.set_shader_parameter("streak_amt", 0.4)
	mats.roller = _hwall("box_profile_metal_sheet", 0.6, 1.0, 2.4, true)
	mats.roller.set_shader_parameter("desat", 1.0)
	mats.hroof = _hwall("box_profile_metal_sheet", 1.5, 0.0, 1.9)
	mats.hroof.set_shader_parameter("desat", 1.0)
	mats.hroof.set_shader_parameter("streak_col", Color(0.3, 0.16, 0.08))
	mats.hroof.set_shader_parameter("streak_amt", 0.4)
	mats.container = _hwall("box_profile_metal_sheet", 0.8, 1.0, 2.4)
	mats.container.set_shader_parameter("desat", 1.0)
	mats.container.set_shader_parameter("streak_col", Color(0.35, 0.17, 0.07))
	mats.container.set_shader_parameter("streak_amt", 0.45)
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://scripts/world/fence.gdshader")
	mats.fence = fm
	for k in ["shutter", "hdoor"]:
		var vm := StandardMaterial3D.new()
		vm.vertex_color_use_as_albedo = true
		vm.roughness = 0.45
		mats[k] = vm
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
	mats.hvac = _pbr("box_profile_metal_sheet", 1.5, Color(0.6, 0.62, 0.64))
	mats.tank = _pbr("concrete_floor_02", 2.0, Color(0.45, 0.38, 0.3))
	mats.door = _pbr("box_profile_metal_sheet", 1.0, Color(0.28, 0.16, 0.09))
	mats.garage = _pbr("box_profile_metal_sheet", 0.6, Color(0.9, 0.9, 0.88))
	mats.hedge = _pbr("leafy_grass", 1.2, Color(0.35, 0.55, 0.25))
	mats.house_b_trim = _pbr("brick_wall_001", 1.5)
	var pool := StandardMaterial3D.new()
	pool.albedo_color = Color(0.05, 0.45, 0.6)
	pool.roughness = 0.02
	pool.metallic = 0.1
	pool.emission_enabled = true
	pool.emission = Color(0.02, 0.25, 0.35)
	pool.emission_energy_multiplier = 0.6
	mats.pool = pool
	var aw := StandardMaterial3D.new()
	aw.vertex_color_use_as_albedo = true
	aw.roughness = 0.85
	mats.awning = aw
	var rl := StandardMaterial3D.new()
	rl.albedo_color = Color(0.3, 0.0, 0.0)
	rl.emission_enabled = true
	rl.emission = Color(1.0, 0.05, 0.02)
	rl.emission_energy_multiplier = 6.0
	mats.redlight = rl
	# facades: glass curtain wall, offices, brick, stucco, villas, warehouses
	mats.glass = _facade("concrete_tile_facade", Vector2(1.8, 3.6), Vector2(1.72, 3.3), Color(0.12, 0.2, 0.26), Color(0.7, 0.72, 0.75), 3.0, 0.0, 0.15)
	mats.glass2 = _facade("concrete_tile_facade", Vector2(1.5, 3.5), Vector2(1.42, 3.2), Color(0.16, 0.17, 0.16), Color(0.55, 0.55, 0.55), 3.0, 0.0, 0.15)
	mats.office = _facade("concrete_tile_facade", Vector2(3.0, 3.6), Vector2(2.3, 2.1), Color(0.1, 0.13, 0.16), Color.WHITE, 3.0, 4.5)
	for k in ["glass", "glass2", "office"]:
		mats[k].set_shader_parameter("daylit", 0.45)
	mats.brick = _facade("brick_wall_001", Vector2(3.2, 3.2), Vector2(1.3, 1.8), Color(0.08, 0.09, 0.1), Color.WHITE, 2.5, 3.8)
	mats.stucco = _facade("white_stucco", Vector2(3.4, 3.2), Vector2(1.5, 1.8), Color(0.08, 0.1, 0.12), Color(0.95, 0.9, 0.82), 3.0, 3.8)
	mats.beige = _facade("beige_wall_001", Vector2(3.2, 3.2), Vector2(1.4, 1.8), Color(0.08, 0.09, 0.1), Color.WHITE, 3.0, 3.8)
	mats.villa = _facade("white_stucco", Vector2(4.5, 3.3), Vector2(2.6, 2.2), Color(0.1, 0.13, 0.16), Color.WHITE, 3.0, 0.0, 0.5)
	mats.house_s = _facade("white_stucco", Vector2(3.6, 3.0), Vector2(1.3, 1.5), Color(0.08, 0.1, 0.12), Color(0.95, 0.88, 0.78), 3.0, 0.0, 0.9)
	mats.house_b = _facade("brick_wall_001", Vector2(3.6, 3.0), Vector2(1.3, 1.5), Color(0.08, 0.09, 0.1), Color.WHITE, 2.5, 0.0, 0.9)
	mats.metal = _facade("box_profile_metal_sheet", Vector2(9.0, 6.0), Vector2(4.0, 1.0), Color(0.15, 0.17, 0.18), Color(0.85, 0.88, 0.9), 3.0, 0.0, 4.2)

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
	_box_col(body, x0, x1, 0, CURB + h, z0, z1)
	if roof != "":
		B.walls(mat, x0, x1, CURB, CURB + h, z0, z1, col)
		_gable(B, roof, mat, x0, x1, z0, z1, CURB + h, minf(x1 - x0, z1 - z0) * 0.32, col)
		return
	var w := x1 - x0
	var d := z1 - z0
	var masonry := mat in ["brick", "stucco", "beige", "office"]
	var ox0 := x0
	var ox1 := x1
	var oz0 := z0
	var oz1 := z1
	var base_top := CURB + h
	# tall towers step back once (sometimes twice) near the top
	var y := CURB
	var tiers := 0
	if h > 55 and w > 16 and d > 16 and rng.randf() < 0.75:
		tiers = 2 if h > 110 and rng.randf() < 0.5 else 1
	for t in tiers + 1:
		var top := CURB + h if t == tiers else CURB + h * (rng.randf_range(0.55, 0.72) if t == 0 else rng.randf_range(0.82, 0.9))
		if t > 0:
			var ins := minf(x1 - x0, z1 - z0) * rng.randf_range(0.1, 0.17)
			x0 += ins
			x1 -= ins
			z0 += ins
			z1 -= ins
		B.walls(mat, x0, x1, y, top, z0, z1, col)
		B.top("roof", x0, x1, top, z0, z1)
		_ring(B, "trim", x0, x1, z0, z1, top - 0.1, top + 1.1, 0.3, 0.0)   # parapet
		if cornice or t < tiers:
			_ring(B, "trim", x0, x1, z0, z1, top - 0.6, top - 0.1, 0.5, 0.35) # projecting cornice
		if t == 0:
			base_top = top
		y = top
	var roof_y := CURB + h
	var rx0 := x0
	var rx1 := x1
	var rz0 := z0
	var rz1 := z1
	x0 = ox0
	x1 = ox1
	z0 = oz0
	z1 = oz1
	if masonry:
		# ground-floor ledge, corner pilasters, floor bands every few storeys
		_ring(B, "trim", x0, x1, z0, z1, CURB + 3.6, CURB + 3.9, 0.3, 0.25)
		for c in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]:
			B.box("trim", c.x - 0.35, c.x + 0.35, CURB, base_top, c.y - 0.35, c.y + 0.35)
		var band := 3.2 * rng.randi_range(2, 4)
		var by := CURB + 3.9 + band
		while by < base_top - 2.0:
			_ring(B, "trim", x0, x1, z0, z1, by, by + 0.18, 0.12, 0.12)
			by += band
		# shop awnings along the street sides
		if mat != "office":
			var acol: Color = AWNINGS[rng.randi() % AWNINGS.size()]
			for side in 4:
				var ln := w if side < 2 else d
				var u := 1.5
				while u < ln - 4.0:
					var aw := rng.randf_range(3.0, 5.0)
					if rng.randf() < 0.6:
						match side:
							0: B.box("awning", x0 + u, x0 + u + aw, CURB + 3.0, CURB + 3.12, z0 - 1.5, z0, acol)
							1: B.box("awning", x0 + u, x0 + u + aw, CURB + 3.0, CURB + 3.12, z1, z1 + 1.5, acol)
							2: B.box("awning", x0 - 1.5, x0, CURB + 3.0, CURB + 3.12, z0 + u, z0 + u + aw, acol)
							3: B.box("awning", x1, x1 + 1.5, CURB + 3.0, CURB + 3.12, z0 + u, z0 + u + aw, acol)
					u += aw + rng.randf_range(0.8, 2.5)
	# rooftop (of the top tier): lift machine room, AC units, water tank, antenna with an aviation light
	x0 = rx0
	x1 = rx1
	z0 = rz0
	z1 = rz1
	w = x1 - x0
	d = z1 - z0
	if w > 8 and d > 8:
		var mx := rng.randf_range(x0 + 1.5, x1 - 5.5)
		var mz := rng.randf_range(z0 + 1.5, z1 - 5.5)
		B.box("trim", mx, mx + 4.0, roof_y, roof_y + 3.2, mz, mz + 4.0)
		for k in rng.randi_range(2, 7):
			var ax := rng.randf_range(x0 + 1.0, x1 - 2.4)
			var az := rng.randf_range(z0 + 1.0, z1 - 2.0)
			B.box("hvac", ax, ax + 1.4, roof_y, roof_y + 1.0, az, az + 1.0)
		if mat in ["brick", "stucco", "beige"] and rng.randf() < 0.5:
			var tx := rng.randf_range(x0 + 2.0, x1 - 4.0)
			var tz := rng.randf_range(z0 + 2.0, z1 - 4.0)
			for lx in [tx, tx + 2.0]:
				for lz in [tz, tz + 2.0]:
					B.box("hvac", lx - 0.08, lx + 0.08, roof_y, roof_y + 2.5, lz - 0.08, lz + 0.08)
			B.box("tank", tx - 0.3, tx + 2.3, roof_y + 2.5, roof_y + 5.0, tz - 0.3, tz + 2.3)
		if h > 80:
			var cx := (x0 + x1) / 2
			var cz := (z0 + z1) / 2
			var mh := rng.randf_range(8, 20)
			B.box("hvac", cx - 0.2, cx + 0.2, roof_y, roof_y + mh, cz - 0.2, cz + 0.2)
			B.box("redlight", cx - 0.35, cx + 0.35, roof_y + mh, roof_y + mh + 0.5, cz - 0.35, cz + 0.35)
			for c in [Vector2(x0 + 0.5, z0 + 0.5), Vector2(x1 - 0.5, z1 - 0.5)]:
				B.box("redlight", c.x - 0.25, c.x + 0.25, roof_y + 1.1, roof_y + 1.5, c.y - 0.25, c.y + 0.25)

const CONTAINERS := [Color(0.7, 0.18, 0.12), Color(0.15, 0.3, 0.55), Color(0.2, 0.45, 0.3), Color(0.8, 0.55, 0.15), Color(0.6, 0.6, 0.6), Color(0.45, 0.25, 0.4)]

## Industrial yard: chain-link fence with a gate, stacked shipping containers, pallets.
func _yard(B: MeshBuilder, body: StaticBody3D, x0: float, x1: float, z0: float, z1: float) -> void:
	var y := CURB
	# fence on the two street sides (x1 and z1), gate gap in the middle of x1 side
	var gz := (z0 + z1) / 2
	for seg in [[Vector3(x1, y, z0), Vector3(x1, y, gz - 3.5)], [Vector3(x1, y, gz + 3.5), Vector3(x1, y, z1)], [Vector3(x0, y, z1), Vector3(x1, y, z1)]]:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var dir := (b - a).normalized()
		var n := dir.cross(Vector3.UP)
		var ln := a.distance_to(b)
		House.q(B, "fence", a, b, b + Vector3.UP * 2.2, a + Vector3.UP * 2.2, n, Vector2(0, 0), Vector2(ln, 0), Vector2(ln, 2.2), Vector2(0, 2.2))
		var k := 0.0
		while k <= ln + 0.01:
			var p := a + dir * k
			B.box("hmetal", p.x - 0.04, p.x + 0.04, y, y + 2.35, p.z - 0.04, p.z + 0.04)
			k += 3.0
		B.box("hmetal", minf(a.x, b.x) - 0.03, maxf(a.x, b.x) + 0.03, y + 2.2, y + 2.26, minf(a.z, b.z) - 0.03, maxf(a.z, b.z) + 0.03)
	# containers: 12.2 x 2.44 x 2.6, some stacked
	var cz := z0 + 2.0
	while cz + 2.5 < z1 - 2.0:
		if rng.randf() < 0.75:
			var cx := x0 + rng.randf_range(0.5, 2.5)
			var stack := 1 + int(rng.randf() < 0.4)
			for s in stack:
				var col: Color = CONTAINERS[rng.randi() % CONTAINERS.size()]
				var sx := rng.randf_range(-0.4, 0.4)
				B.box("container", cx + sx, cx + sx + 12.2, y + s * 2.6, y + (s + 1) * 2.6, cz, cz + 2.44, col)
				# door bars on the end
				for bz in [cz + 0.5, cz + 0.9, cz + 1.55, cz + 1.95]:
					B.box("hmetal", cx + sx + 12.2, cx + sx + 12.24, y + s * 2.6 + 0.1, y + (s + 1) * 2.6 - 0.1, bz - 0.025, bz + 0.025)
			_box_col(body, cx - 0.4, cx + 12.6, 0, y + stack * 2.6, cz, cz + 2.44)
		cz += 3.2
	# pallets
	for i in 6:
		var px := rng.randf_range(x0 + 15, x1 - 3)
		var pz := rng.randf_range(z0 + 2, z1 - 3)
		for l in rng.randi_range(1, 4):
			B.box("tank", px, px + 1.2, y + l * 0.15 - 0.15, y + l * 0.15 - 0.02, pz, pz + 0.8)

var _hstyle := {}

## Detailed House (see house.gd) with a collision box.
func _house(B: MeshBuilder, body: StaticBody3D, x0: float, x1: float, z0: float, z1: float, front_z: float, rich: bool) -> void:
	var st := House.random_style(rng, style)
	if rich:
		st.storeys = 2
		st.ww = rng.randf_range(1.6, 2.2)
		st.wh = 1.7
	if rich and rng.randf() < 0.6:
		st.wing = true
	for c in House.build(B, x0, x1, z0, z1, front_z, st, rng):
		_box_col(body, c[0], c[1], 0, c[4], c[2], c[3])
	_hstyle = st

## One straight piece of front boundary between x = a..b inside the strip z0..z1.
func _boundary(B: MeshBuilder, kind: int, a: float, b: float, z0: float, z1: float) -> void:
	var y := CURB
	var zc := (z0 + z1) / 2
	match kind:
		0:
			B.box("hedge", a, b, y, y + 1.1, z0, z1)
		1:
			# picket fence: posts, two rails, pointed pickets
			var x := a
			while x <= b + 0.01:
				B.box("htrim", x - 0.05, x + 0.05, y, y + 1.15, zc - 0.05, zc + 0.05)
				x += 2.0
			B.box("htrim", a, b, y + 0.25, y + 0.33, zc + 0.02, zc + 0.06)
			B.box("htrim", a, b, y + 0.75, y + 0.83, zc + 0.02, zc + 0.06)
			x = a + 0.08
			while x < b - 0.04:
				B.box("htrim", x - 0.04, x + 0.04, y + 0.05, y + 0.95, zc + 0.06, zc + 0.08)
				House.q(B, "htrim", Vector3(x - 0.04, y + 0.95, zc + 0.08), Vector3(x + 0.04, y + 0.95, zc + 0.08), Vector3(x, y + 1.05, zc + 0.08), Vector3(x, y + 1.05, zc + 0.08), Vector3.BACK,
					Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1), Vector2(0.5, 1))
				x += 0.16
		_:
			# low brick wall with pillars and stone coping
			B.box("house_b_trim", a, b, y, y + 0.75, zc - 0.15, zc + 0.15)
			B.box("found", a - 0.03, b + 0.03, y + 0.75, y + 0.82, zc - 0.19, zc + 0.19)
			var x := a
			while x <= b + 0.01:
				B.box("house_b_trim", x - 0.23, x + 0.23, y, y + 1.05, zc - 0.23, zc + 0.23)
				B.box("found", x - 0.28, x + 0.28, y + 1.05, y + 1.13, zc - 0.28, zc + 0.28)
				x += 3.0

## Garage + driveway, front path, hedge with a gap, chimney, mailbox, optional back-yard pool.
## f = -1: the house faces -z (street at z = street_z), f = +1: faces +z.
func _house_extras(B: MeshBuilder, body: StaticBody3D, cx: float, cz: float, w: float, d: float, h: float, f: float, street_z: float, plot_w: float, pool: bool) -> void:
	var front := cz + f * d / 2
	var y := CURB
	var z_out := func(a: float, b: float) -> Array: return [minf(front + f * a, front + f * b), maxf(front + f * a, front + f * b)]
	# front path to the sidewalk
	var path_z := [minf(front, street_z), maxf(front, street_z)]
	B.top("plaza", cx - 0.7, cx + 0.7, y + 0.01, minf(cz, street_z), maxf(cz, street_z))
	# garage on the side with a driveway
	var gs := 1.0 if rng.randf() < 0.5 else -1.0
	var gx0 := cx + w / 2 if gs > 0 else cx - w / 2 - 4.6
	var gx1 := gx0 + 4.6
	var has_garage := absf((gx0 + gx1) / 2 - cx) + 2.3 < plot_w / 2 - 0.3
	if has_garage:
		var gz: Array = [minf(front, front - f * 6.5), maxf(front, front - f * 6.5)]
		B.walls(_hstyle.get("wall", "trim"), gx0, gx1, y, y + 3.0, gz[0], gz[1], _hstyle.get("paint", Color.WHITE))
		B.top("roof", gx0 - 0.2, gx1 + 0.2, y + 3.25, gz[0] - 0.2, gz[1] + 0.2)
		B.walls("htrim", gx0 - 0.2, gx1 + 0.2, y + 3.0, y + 3.25, gz[0] - 0.2, gz[1] + 0.2)
		var gd: Array = z_out.call(-0.02, 0.05)
		# sectional door in a recessed frame, with a lamp above
		var gz_f: float = front + f * 0.02
		House.q(B, "roller", Vector3(gx0 + 0.45, y, gz_f), Vector3(gx1 - 0.45, y, gz_f), Vector3(gx1 - 0.45, y + 2.4, gz_f), Vector3(gx0 + 0.45, y + 2.4, gz_f), Vector3(0, 0, f),
			Vector2(gx0, 0), Vector2(gx1, 0), Vector2(gx1, 2.4), Vector2(gx0, 2.4), Color(0.92, 0.92, 0.9))
		B.box("htrim", gx0 + 0.3, gx0 + 0.45, y, y + 2.55, gd[0] - 0.03, gd[1] + 0.03)
		B.box("htrim", gx1 - 0.45, gx1 - 0.3, y, y + 2.55, gd[0] - 0.03, gd[1] + 0.03)
		B.box("htrim", gx0 + 0.3, gx1 - 0.3, y + 2.4, y + 2.55, gd[0] - 0.03, gd[1] + 0.03)
		B.box("hlamp", (gx0 + gx1) / 2 - 0.1, (gx0 + gx1) / 2 + 0.1, y + 2.7, y + 2.95, gd[0] - 0.1, gd[1] + 0.1)
		B.top("lot", gx0 + 0.3, gx1 - 0.3, y + 0.008, path_z[0], path_z[1])
		_box_col(body, gx0, gx1, 0, y + 3.0, gz[0], gz[1])
	# street-side boundary: hedge, white picket fence or low brick wall, gaps for the path and the driveway
	var hz: Array = [minf(street_z - f * 0.3, street_z - f * 1.0), maxf(street_z - f * 0.3, street_z - f * 1.0)]
	var hx0 := cx - plot_w / 2 + 0.6
	var hx1 := cx + plot_w / 2 - 0.6
	var kind := rng.randi() % 3
	for seg in [[hx0, cx - 1.2], [cx + 1.2, hx1]]:
		var a: float = seg[0]
		var b: float = seg[1]
		if has_garage and gx1 > a and gx0 < b:
			if gx0 - a > 1.0:
				_boundary(B, kind, a, gx0, hz[0], hz[1])
			if b - gx1 > 1.0:
				_boundary(B, kind, gx1, b, hz[0], hz[1])
		elif b - a > 1.0:
			_boundary(B, kind, a, b, hz[0], hz[1])
	# mailbox by the path
	B.box("trim", cx + 1.0, cx + 1.08, y, y + 1.0, hz[0], hz[0] + 0.08)
	B.box("door", cx + 0.85, cx + 1.25, y + 1.0, y + 1.3, hz[0] - 0.1, hz[0] + 0.25)
	# back-yard pool with a stone edge
	if pool:
		var bz := cz - f * (d / 2 + 6.0)
		B.box("trim", cx - 4.3, cx + 4.3, y, y + 0.25, bz - 2.3, bz + 2.3)
		B.top("pool", cx - 4.0, cx + 4.0, y + 0.26, bz - 2.0, bz + 2.0)

const AWNINGS := [Color(0.6, 0.08, 0.06), Color(0.08, 0.25, 0.15), Color(0.1, 0.15, 0.4), Color(0.75, 0.55, 0.15), Color(0.2, 0.2, 0.22), Color(0.85, 0.85, 0.8)]

## A rectangular ring of boxes around (x0..x1, z0..z1): thickness th inwards-from-edge, sticking out by `out`.
func _ring(B: MeshBuilder, k: String, x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, th: float, out: float) -> void:
	x0 -= out
	x1 += out
	z0 -= out
	z1 += out
	B.box(k, x0, x1, y0, y1, z0, z0 + th)
	B.box(k, x0, x1, y0, y1, z1 - th, z1)
	B.box(k, x0, x0 + th, y0, y1, z0 + th, z1 - th)
	B.box(k, x1 - th, x1, y0, y1, z0 + th, z1 - th)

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
	var x0 := line_x(bx) + ROAD / 2
	var x1 := line_x(bx + 1) - ROAD / 2
	var z0 := line_z(bz) + ROAD / 2
	var z1 := line_z(bz + 1) - ROAD / 2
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
			var centre: float = (2.5 - max(abs(bx - (grid - 1) / 2.0), abs(bz - (grid - 1) / 2.0))) * 0.6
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
				var vh := rng.randf_range(6.5, 10)
				_house(B, body, cx - w / 2, cx + w / 2, cz - d / 2, cz + d / 2, iz0 if k < 2 else iz1, true)
				_house_extras(B, body, cx, cz, w, d, vh, -1.0 if k < 2 else 1.0, iz0 if k < 2 else iz1, (ix1 - ix0) / 2.0, rng.randf() < 0.7)
				_tree_xf.append(_tree_at(cx + w / 2 + 4, cz))
				_tree_xf.append(_tree_at(cx - w / 2 - 4, cz + 3))
		"industrial":
			B.top("lot", ix0, ix1, CURB + 0.004, iz0, iz1)
			var h1 := rng.randf_range(8, 13)
			House.warehouse(B, ix0 + 2, ix1 - 2, iz0 + 2, iz0 + 30, h1, iz1, rng)
			_box_col(body, ix0 + 2, ix1 - 2, 0, CURB + h1, iz0 + 2, iz0 + 30)
			var h2 := rng.randf_range(7, 11)
			House.warehouse(B, ix0 + 2, ix0 + 30, iz1 - 26, iz1 - 2, h2, iz0, rng)
			_box_col(body, ix0 + 2, ix0 + 30, 0, CURB + h2, iz1 - 26, iz1 - 2)
			_yard(B, body, ix0 + 34, ix1 - 1, iz0 + 38, iz1 - 1)
		"park":
			B.top("lawn", ix0 - 3, ix1 + 3, CURB + 0.004, iz0 - 3, iz1 + 3)
			for i in 40:
				_tree_xf.append(_tree_at(rng.randf_range(ix0, ix1), rng.randf_range(iz0, iz1)))
		"parking":
			B.top("lot", ix0 - 2, ix1 + 2, CURB + 0.004, iz0 - 2, iz1 + 2)
			for i in 6:
				car_spots.append([Vector3(rng.randf_range(ix0 + 4, ix1 - 4), CURB, rng.randf_range(iz0 + 4, iz1 - 4)), rng.randf() * TAU])
		"bank":
			# stone hall with a portico on the south side
			B.top("plaza", ix0, ix1, CURB + 0.004, iz0, iz1)
			_building(B, body, ix0 + 10, ix1 - 10, iz0 + 8, iz1 - 14, 18.0, "beige", true)
			for k in 8:
				var cx := ix0 + 13 + k * (ix1 - ix0 - 26) / 7.0
				B.box("trim", cx - 0.6, cx + 0.6, CURB, CURB + 16.0, iz1 - 13.0, iz1 - 11.8)
			B.box("trim", ix0 + 10, ix1 - 10, CURB + 16.0, CURB + 18.6, iz1 - 14.0, iz1 - 11.0)
			bank_door = Vector3((ix0 + ix1) / 2, CURB, iz1 - 8.0)
			Landmarks.neon_sign(self, "НОВОГРАДСКИЙ БАНК", Vector3((ix0 + ix1) / 2, CURB + 17.3, iz1 - 10.9), 0.0, Color(1.0, 0.85, 0.5) * 0.3, 0.02)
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
				var w := rng.randf_range(9, 12)
				var d := rng.randf_range(8, 11)
				var hh := 7.0
				_house(B, body, cx - w / 2, cx + w / 2, cz - d / 2, cz + d / 2, iz0 if k < 3 else iz1, false)
				_house_extras(B, body, cx, cz, w, d, hh, -1.0 if k < 3 else 1.0, iz0 if k < 3 else iz1, cw, rng.randf() < 0.25)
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
	# low blocks fade out first, skyline blocks stay visible far away
	for mi in grp.get_children():
		mi.visibility_range_end = 2000.0 + _maxh * 25.0
		mi.visibility_range_end_margin = 60.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	# street lights along the kerbs; kerbside parking on the outer lane (right-hand traffic)
	for t in [0.22, 0.72]:
		_light(x0 + 0.6, z0 + (z1 - z0) * t, -PI / 2)
		_light(x1 - 0.6, z0 + (z1 - z0) * (1 - t), PI / 2)
		_light(x0 + (x1 - x0) * (1 - t), z0 + 0.6, PI)
		_light(x0 + (x1 - x0) * t, z1 - 0.6, 0)
	_furnish(x0, x1, z0, z1, kind)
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
	club_points.append([root.transform * Vector3(0, CURB, 2.5), sign.text])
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

## Sidewalk dressing for one block: per side, a few benches and bins against the buildings,
## hydrants near the corners, street trees on the kerb in busy districts, sometimes a bus shelter.
func _furnish(x0: float, x1: float, z0: float, z1: float, kind: String) -> void:
	if kind in ["park", "parking"]:
		return
	var busy := kind in ["downtown", "nightlife", "plaza", "residential", "rich", "bank"]
	for side in 4:
		# side frame: origin at the kerb corner, `along` runs along the kerb, `inn` points into the block
		var a: Vector3
		var along: Vector3
		var inn: Vector3
		var ln: float
		match side:
			0:
				a = Vector3(x0, CURB, z0); along = Vector3.RIGHT; inn = Vector3.BACK; ln = x1 - x0
			1:
				a = Vector3(x1, CURB, z1); along = Vector3.LEFT; inn = Vector3.FORWARD; ln = x1 - x0
			2:
				a = Vector3(x0, CURB, z1); along = Vector3.FORWARD; inn = Vector3.RIGHT; ln = z1 - z0
			_:
				a = Vector3(x1, CURB, z0); along = Vector3.BACK; inn = Vector3.LEFT; ln = z1 - z0
		var face := Basis(Vector3.UP, atan2(-inn.x, -inn.z))   # +z of the prop faces the road
		_furn.hydrant.append(Transform3D(face, a + along * 5.0 + inn * 0.7))
		var u := 9.0
		while u < ln - 9.0:
			var r := rng.randf()
			var p := a + along * u
			if busy and r < 0.3:
				_tree_xf.append(_tree_at(p.x + inn.x * 1.1, p.z + inn.z * 1.1))
			elif r < 0.45:
				_furn.bench.append(Transform3D(face, p + inn * 3.3))
			elif r < 0.6:
				_furn.bin.append(Transform3D(face, p + inn * 1.0))
			u += rng.randf_range(6.0, 11.0)
		if style == "metro" and rng.randf() < 0.25:
			_furn.shelter.append(Transform3D(face, a + along * (ln * 0.5) + inn * 2.6))

func _furniture() -> void:
	var meshes := {"bench": Props.bench(), "bin": Props.bin(), "hydrant": Props.hydrant(), "shelter": Props.shelter()}
	for k in _furn:
		if _furn[k].is_empty():
			continue
		var arr: Array[Transform3D] = []
		arr.assign(_furn[k])
		Props.scatter(self, meshes[k], arr, [], 300.0 if k != "shelter" else 500.0)

func _trees() -> void:
	var v := PackedInt32Array()
	for i in _tree_xf.size():
		v.append(3 if rng.randf() < (0.1 if style == "ski" else (0.92 if style == "metro" else 0.6)) else rng.randi() % 3) # mostly broadleaf in town
	Trees.build(self, _tree_xf, v, 0.0, true)
