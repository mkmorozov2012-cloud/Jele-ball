class_name Landmarks
extends Node3D
## One-off places in the three states: beach hotels and casino, airports, prison, ski lodge with lift,
## fishing pier. Flat ground and roads for them are registered on the terrain before it is built.

var city: City          # metro: materials and the building helper
var terrain: Terrain
var B := MeshBuilder.new()
var body := StaticBody3D.new()
## Hangar spots for aircraft: [Vector3, heading]
var plane_spots: Array = []
var lift_bottom := Vector3.ZERO
var lift_top := Vector3.ZERO

## Called before terrain.build(): flat zones and roads.
func plan(t: Terrain) -> void:
	terrain = t
	# coast: beachfront and airport north of the city
	t.flats.append([0.0, 1050.0, 1000.0, 50.0])
	t.add_runway(0, -1140, 900, 25)
	t.flats.append([0.0, -1045.0, 320.0, 45.0])
	# valley: prison north of the town, airfield south
	t.flats.append([-4000.0, -1200.0, 170.0, 120.0])
	t.add_road(-4008, -1080, -3992, -368)
	t.add_runway(-4000, 1000, 600, 20)
	t.add_road(-4008, 368, -3992, 975)
	# north: ski lodge on the mountain foot, lake road, airfield
	t.flats.append([4000.0, -620.0, 90.0, 60.0])
	t.add_road(3992, -560, 4008, -278)
	t.add_road(3992, 278, 4008, 568)
	t.add_road(3300, 552, 4008, 568)
	t.add_runway(4600, 1450, 550, 20)
	t.add_road(4172, 278, 4188, 1425)

func build(c: City) -> void:
	city = c
	add_child(body)
	_beachfront()
	_airport(Vector3(0, 0, -1045), 300.0, "АЭРОПОРТ НОВОГРАД")
	_airport(Vector3(-4000, 0, 1060), 120.0, "АЭРОДРОМ ДОЛИНА")
	_airport(Vector3(4600, 0, 1510), 120.0, "АЭРОДРОМ СЕВЕР")
	_prison(Vector3(-4000, 0, -1200))
	_ski(Vector3(4000, 0, -620))
	_pier(Vector3(3300, 0, 566))
	var grp := Node3D.new()
	add_child(grp)
	B.commit(grp, city.mats)

static func neon_sign(parent: Node3D, text: String, pos: Vector3, rot: float, col: Color, px := 0.012) -> Label3D:
	var s := Label3D.new()
	s.text = text
	s.font_size = 160
	s.pixel_size = px
	s.outline_size = 24
	s.modulate = Color(1, 1, 1) + col * 2.0
	s.outline_modulate = col * 3.0
	s.shaded = false
	s.double_sided = false
	s.position = pos
	s.rotation.y = rot
	s.visibility_range_end = 1500.0
	parent.add_child(s)
	return s

func _glow(at: Vector3, col: Color, energy := 3.0, rng_ := 20.0) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_
	l.position = at
	l.distance_fade_enabled = true
	l.distance_fade_begin = 250.0
	l.distance_fade_length = 50.0
	add_child(l)

func _beachfront() -> void:
	var names := ["ОТЕЛЬ ПРИБОЙ", "ГРАНД ЛАЗУРЬ", "ОТЕЛЬ МАЯК", "ПАЛЬМИРА", "ОТЕЛЬ БРИЗ", "КОРАЛЛ", "ОТЕЛЬ ГОРИЗОНТ", "АКВАМАРИН"]
	var i := 0
	for x in range(-920, 940, 230):
		if absf(x) < 120:
			continue
		var h := 40.0 + (i * 37 % 60)
		city._building(B, body, x - 40, x + 40, 1008, 1040, h, ["glass", "glass2", "stucco"][i % 3], true)
		neon_sign(self, names[i % names.size()], Vector3(x, City.CURB + h - 4.0, 1040.3), 0.0, City.NEON[(i + 1) % City.NEON.size()], 0.02)
		i += 1
	# casino: wide low hall with a tower and a huge sign, gold lights
	city._building(B, body, -90, 90, 1004, 1050, 22, "glass2", true)
	city._building(B, body, -30, 30, 1004, 1030, 95, "glass", false)
	neon_sign(self, "КАЗИНО «ЗОЛОТАЯ ВОЛНА»", Vector3(0, City.CURB + 16, 1050.4), 0.0, Color(1.0, 0.7, 0.1), 0.03)
	for x in [-60, 0, 60]:
		_glow(Vector3(x, 6, 1056), Color(1.0, 0.75, 0.3), 4.0, 22.0)
	# promenade between the hotels and the sand
	B.top("plaza", -1000, 1000, 0.05, 1040, 1085)

func _airport(at: Vector3, half: float, name: String) -> void:
	# terminal on the west of the apron, a hangar on the east
	var tx := at.x - half * 0.6
	city._building(B, body, tx - half * 0.3, tx + half * 0.3, at.z - 20, at.z + 20, 14, "glass", true)
	neon_sign(self, name, Vector3(tx, City.CURB + 16, at.z + 20.3), 0.0, Color(0.3, 0.7, 1.0), 0.02)
	var hx := at.x + half * 0.6
	B.walls("metal", hx - 30, hx + 30, 0, 14, at.z + 5, at.z + 40, Color(0.2, 0.2, 0.3))
	B.top("roof", hx - 30, hx + 30, 14, at.z + 5, at.z + 40)
	city._box_col(body, hx - 30, hx + 30, 0, 14, at.z + 30, at.z + 40)
	plane_spots.append([Vector3(at.x, 0, at.z - 60 if at.z < 0 else at.z - 40), PI / 2])

func _prison(at: Vector3) -> void:
	var w := 150.0
	var d := 100.0
	var wall := 7.0
	# outer wall with a gate gap on the south side, four guard towers, two cell blocks, yard
	for seg in [[-w, -w + 1.2, -d, d], [w - 1.2, w, -d, d], [-w, w, -d, -d + 1.2], [-w, -12, d - 1.2, d], [12, w, d - 1.2, d]]:
		var x0: float = at.x + seg[0]
		var x1: float = at.x + seg[1]
		var z0: float = at.z + seg[2]
		var z1: float = at.z + seg[3]
		B.box("trim", x0, x1, 0, wall, z0, z1)
		city._box_col(body, x0, x1, 0, wall, z0, z1)
	for c: Vector2 in [Vector2(-w, -d), Vector2(w, -d), Vector2(-w, d), Vector2(w, d)]:
		var cx := at.x + c.x
		var cz := at.z + c.y
		city._building(B, body, cx - 3, cx + 3, cz - 3, cz + 3, 13, "office", true)
		_glow(Vector3(cx, 14, cz), Color(1, 0.95, 0.85), 5.0, 40.0)
	city._building(B, body, at.x - 110, at.x - 20, at.z - 80, at.z - 50, 12, "house_b", true)
	city._building(B, body, at.x + 20, at.x + 110, at.z - 80, at.z - 50, 12, "house_b", true)
	city._building(B, body, at.x - 40, at.x + 40, at.z - 30, at.z - 5, 9, "office", true)
	B.top("lot", at.x - 100, at.x + 100, 0.03, at.z + 10, at.z + 80)
	neon_sign(self, "ИСПРАВИТЕЛЬНАЯ КОЛОНИЯ «ТИХАЯ ДОЛИНА»", Vector3(at.x, 9.5, at.z + d + 0.3), 0.0, Color(0.9, 0.9, 1.0) * 0.2, 0.03)

func _ski(at: Vector3) -> void:
	# lodge with a party bar, then a chairlift up the mountain to the north
	city._building(B, body, at.x - 40, at.x + 40, at.z - 30, at.z + 10, 9, "house_b", false, "slate")
	city._building(B, body, at.x + 48, at.x + 80, at.z - 20, at.z + 10, 7, "house_s", false, "slate")
	neon_sign(self, "СКИ-КУРОРТ «СЕВЕРНЫЙ»", Vector3(at.x, 7.5, at.z + 10.4), 0.0, Color(0.2, 0.8, 1.0), 0.016)
	neon_sign(self, "ТУСОВКА", Vector3(at.x + 64, 5.0, at.z + 10.4), 0.0, Color(1.0, 0.2, 0.7), 0.012)
	_glow(Vector3(at.x + 64, 4, at.z + 14), Color(1.0, 0.2, 0.7), 4.0, 16.0)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.25
	pole.bottom_radius = 0.35
	pole.height = 12.0
	var cable_pts: Array[Vector3] = []
	lift_bottom = at + Vector3(0, 0, 13)
	var z := at.z - 40.0
	while z > -1850.0:
		var x := at.x - 20.0
		var y := terrain.height(x, z)
		var mi := MeshInstance3D.new()
		mi.mesh = pole
		mi.position = Vector3(x, y + 6.0, z)
		add_child(mi)
		cable_pts.append(Vector3(x, y + 12.0, z))
		z -= 120.0
	lift_top = cable_pts[-1] + Vector3(6, -11.5, 0)
	lift_top.y = terrain.height(lift_top.x, lift_top.z) + 0.5
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.15, 0.15, 0.16)
	steel.metallic = 0.8
	for i in cable_pts.size() - 1:
		var a := cable_pts[i]
		var b := cable_pts[i + 1]
		var cm := CylinderMesh.new()
		cm.top_radius = 0.04
		cm.bottom_radius = 0.04
		cm.height = a.distance_to(b)
		cm.radial_segments = 4
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = steel
		mi.position = (a + b) / 2
		mi.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
		add_child(mi)

func _pier(at: Vector3) -> void:
	# wooden deck from the shore into the lake, a fishing hut at the root
	var y := 0.4
	B.box("trim", at.x - 1.5, at.x + 1.5, y - 0.2, y, at.z, at.z + 140)
	city._box_col(body, at.x - 1.5, at.x + 1.5, -4, y, at.z, at.z + 140)
	for k in range(0, 141, 10):
		B.box("trim", at.x - 1.6, at.x - 1.3, -3, y, at.z + k, at.z + k + 0.3)
		B.box("trim", at.x + 1.3, at.x + 1.6, -3, y, at.z + k, at.z + k + 0.3)
	city._building(B, body, at.x - 12, at.x - 4, at.z - 14, at.z - 6, 3.2, "house_b", false, "slate")
	neon_sign(self, "РЫБАЛКА", Vector3(at.x - 8, 3.2, at.z - 5.7), 0.0, Color(0.3, 1.0, 0.5), 0.008)
