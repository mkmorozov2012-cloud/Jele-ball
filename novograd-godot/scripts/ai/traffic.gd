class_name Traffic
extends Node3D
## AI cars on the town grids around the player: right-hand lanes, traffic lights at every junction,
## queueing behind the car ahead, braking for the player. Cars are kinematic bodies with the real
## car models; take(car) hands one over so the player can steal it.

const LANE := 2.1          # lane centre from the road centre line
const STOP := 12.6         # stop line distance from the junction centre
const CYCLE := 24.0        # light cycle: x-axis green 0-10, amber 10-12, z-axis green 12-22, amber 22-24
const MAX_CARS := 80
const R_SPAWN := 240.0
const R_KILL := 320.0

class TCar:
	var body: AnimatableBody3D
	var type: String
	var paint: Color
	var town: City
	var i: int            # junction we are heading to
	var j: int
	var h: Vector3        # heading (unit, axis-aligned)
	var wps: Array[Vector3] = []
	var stop_at := -1     # index in wps of the stop line point (or -1)
	var speed := 0.0
	var vmax := 12.0
	var yaw := 0.0

var towns: Array[City] = []
var player: Player
var cars: Array[TCar] = []
var clock := 0.0
var rng := RandomNumberGenerator.new()
var _lamp_mats := {}  # "x_red" ... "z_green" -> StandardMaterial3D

func setup(t: Array[City], p: Player) -> void:
	towns = t
	player = p
	rng.seed = 3
	_build_lights()

static func right_of(h: Vector3) -> Vector3:
	return Vector3(-h.z, 0, h.x)

## Light for traffic moving along x (axis 0) or z (axis 1): 0 red, 1 amber, 2 green.
func light(axis: int) -> int:
	var t := fmod(clock, CYCLE)
	if axis == 1:
		t = fmod(t + CYCLE / 2, CYCLE)
	return 2 if t < 10.0 else (1 if t < 12.0 else 0)

func _junction(town: City, i: int, j: int) -> Vector3:
	return Vector3(town.line_x(i), 0, town.line_z(j))

func _plan(c: TCar) -> void:
	# waypoints from here through junction (i, j) and on to the stop line of the next one
	var B := _junction(c.town, c.i, c.j)
	var r1 := right_of(c.h)
	c.wps.clear()
	c.wps.append(B - c.h * STOP + r1 * LANE)
	c.stop_at = 0
	var opts: Array[Vector3] = []
	for h2 in [c.h, Vector3(-c.h.z, 0, c.h.x), Vector3(c.h.z, 0, -c.h.x)]:
		var ni := c.i + int(h2.x)
		var nj := c.j + int(h2.z)
		if ni >= 0 and nj >= 0 and ni <= c.town.grid and nj <= c.town.grid:
			opts.append(h2)
	if opts.is_empty():
		opts.append(-c.h)
	var h2: Vector3 = opts[0] if opts.size() == 1 or rng.randf() < 0.55 else opts[rng.randi() % opts.size()]
	var r2 := right_of(h2)
	var a := c.wps[0]
	var e := B + h2 * STOP + r2 * LANE
	if h2.is_equal_approx(c.h):
		c.wps.append(e)
	else:
		var ctrl := B + r1 * LANE + r2 * LANE
		if h2.is_equal_approx(-c.h):
			ctrl = B + c.h * 6.0
		for k in range(1, 5):
			var t := k / 4.0
			c.wps.append(a.lerp(ctrl, t).lerp(ctrl.lerp(e, t), t))
	c.h = h2
	c.i += int(h2.x)
	c.j += int(h2.z)

func _spawn() -> void:
	var p: Vector3 = player.global_position if not player.vehicle else player.vehicle.global_position
	var town: City = null
	for t in towns:
		if absf(p.x - t.origin.x) < t.half + 300 and absf(p.z - t.origin.z) < t.half + 300:
			town = t
	if not town:
		return
	var ang := rng.randf() * TAU
	var dist := rng.randf_range(60.0, R_SPAWN)
	var q: Vector3 = p + Vector3(cos(ang), 0, sin(ang)) * dist
	var i := clampi(roundi((q.x - town.line_x(0)) / City.BLOCK), 0, town.grid)
	var j := clampi(roundi((q.z - town.line_z(0)) / City.BLOCK), 0, town.grid)
	var dirs := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
	var h: Vector3 = dirs[rng.randi() % 4]
	var ni := i + int(h.x)
	var nj := j + int(h.z)
	if ni < 0 or nj < 0 or ni > town.grid or nj > town.grid:
		return
	var start := _junction(town, i, j) + h * (STOP + 4.0) + right_of(h) * LANE
	if start.distance_to(p) < 50.0:
		return
	for o in cars:
		if o.body.global_position.distance_to(start) < 12.0:
			return
	var c := TCar.new()
	c.town = town
	c.i = ni
	c.j = nj
	c.h = h
	var types := ["vesta", "orion", "orion", "taxi", "taiga", "gruz", "volna", "strela", "bizon", "vesta"]
	c.type = types[rng.randi() % types.size()]
	c.paint = Car.COLORS[rng.randi() % Car.COLORS.size()]
	c.vmax = rng.randf_range(10.0, 14.0) if town.style == "metro" else rng.randf_range(8.0, 11.0)
	c.speed = c.vmax * 0.7
	c.body = AnimatableBody3D.new()
	c.body.sync_to_physics = false
	var spec: Dictionary = Car.SPECS[c.type]
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(spec.W * 0.95, spec.H * 0.75, spec.L * 0.97)
	cs.shape = box
	cs.position = Vector3(0, spec.H * 0.45, 0)
	c.body.add_child(cs)
	c.body.add_child(Car.model(c.type, c.paint))
	add_child(c.body)
	c.yaw = atan2(h.x, h.z)
	c.body.global_transform = Transform3D(Basis(Vector3.UP, c.yaw), start)
	_plan(c)
	cars.append(c)

func _physics_process(dt: float) -> void:
	clock += dt
	_update_lamps()
	if not player:
		return
	var pp: Vector3 = player.global_position if not player.vehicle else player.vehicle.global_position
	for k in 3:
		if cars.size() < MAX_CARS:
			_spawn()
	var i := 0
	while i < cars.size():
		var c := cars[i]
		var pos := c.body.global_position
		if pos.distance_to(pp) > R_KILL:
			c.body.queue_free()
			cars.remove_at(i)
			continue
		_drive(c, pos, pp, dt)
		i += 1

func _drive(c: TCar, pos: Vector3, pp: Vector3, dt: float) -> void:
	var fwd := Vector3(sin(c.yaw), 0, cos(c.yaw))
	var target := c.vmax
	# red light: brake to stop on the line
	if c.stop_at == 0 and c.wps.size() > 0:
		# heading was already switched by _plan; the approach axis is the direction to the stop point
		var to_stop := c.wps[0] - pos
		var axis := 0 if absf(to_stop.x) > absf(to_stop.z) else 1
		var d := to_stop.length()
		var l := light(axis)
		if l == 0 or (l == 1 and d > 8.0):
			target = minf(target, sqrt(maxf(0.0, 2.0 * 4.0 * (d - 1.0))))
	# queue behind cars and stop for the player in front
	var gap := 1e9
	for o in cars:
		if o == c:
			continue
		var rel := o.body.global_position - pos
		var ahead := rel.dot(fwd)
		if ahead > 0.0 and ahead < 26.0 and absf(rel.dot(right_of(fwd))) < 1.9:
			gap = minf(gap, ahead)
	var relp := pp - pos
	var ap := relp.dot(fwd)
	if ap > 0.0 and ap < 22.0 and absf(relp.dot(right_of(fwd))) < 2.2:
		gap = minf(gap, ap)
	if gap < 1e8:
		target = minf(target, maxf(0.0, (gap - 7.5) * 0.9))
	c.speed = move_toward(c.speed, target, dt * (3.0 if target > c.speed else 7.0))
	# follow waypoints
	var step := c.speed * dt
	while step > 0.0 and c.wps.size() > 0:
		var to := c.wps[0] - pos
		to.y = 0
		var d := to.length()
		if d <= step:
			pos = c.wps[0]
			step -= d
			c.wps.pop_front()
			c.stop_at -= 1
			if c.wps.is_empty():
				_plan(c)
		else:
			pos += to / d * step
			step = 0.0
	if c.wps.size() > 0:
		var to := c.wps[0] - pos
		if to.length() > 0.3:
			c.yaw = lerp_angle(c.yaw, atan2(to.x, to.z), minf(1.0, dt * 6.0))
	pos.y = 0.0
	c.body.global_transform = Transform3D(Basis(Vector3.UP, c.yaw), pos)

## Nearest AI car within r of p (for stealing).
func nearest(p: Vector3, r: float) -> TCar:
	var best: TCar = null
	for c in cars:
		var d := c.body.global_position.distance_to(p)
		if d < r:
			r = d
			best = c
	return best

func take(c: TCar) -> void:
	cars.erase(c)
	c.body.queue_free()

# ---------------------------------------------------------------- traffic light visuals
func _build_lights() -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.07
	pole.bottom_radius = 0.09
	pole.height = 3.4
	pole.radial_segments = 6
	var housing := BoxMesh.new()
	housing.size = Vector3(0.36, 1.0, 0.28)
	var lamp := SphereMesh.new()
	lamp.radius = 0.11
	lamp.height = 0.22
	lamp.radial_segments = 8
	lamp.rings = 4
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.065, 0.07)
	dark.roughness = 0.5
	pole.material = dark
	housing.material = dark
	var xf := {"pole": [], "box": [], "x": [], "z": []}
	for t in towns:
		for i in range(1, t.grid):
			for j in range(1, t.grid):
				var B := Vector3(t.line_x(i), City.CURB, t.line_z(j))
				for h in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
					# on the near-right corner of the approach, facing the oncoming cars
					var at: Vector3 = B - h * 10.0 + right_of(h) * 9.0
					var basis := Basis(Vector3.UP, atan2(-h.x, -h.z))
					xf.pole.append(Transform3D(basis, at + Vector3(0, 1.7, 0)))
					xf.box.append(Transform3D(basis, at + Vector3(0, 3.6, 0)))
					xf["x" if absf(h.x) > 0.5 else "z"].append(Transform3D(basis, at + Vector3(0, 3.6, 0)))
	_mm(pole, xf.pole, null)
	_mm(housing, xf.box, null)
	for axis in ["x", "z"]:
		for k in 3:
			var col: Color = [Color(1, 0.1, 0.05), Color(1, 0.6, 0.05), Color(0.1, 1, 0.3)][k]
			var m := StandardMaterial3D.new()
			m.albedo_color = col * 0.2
			m.emission_enabled = true
			m.emission = col
			_lamp_mats["%s%d" % [axis, k]] = m
			var arr: Array = []
			for t3: Transform3D in xf[axis]:
				arr.append(t3.translated_local(Vector3(0, 0.3 - k * 0.3, 0.15)))
			_mm(lamp, arr, m)

func _mm(mesh: Mesh, xfs: Array, mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if mat:
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _update_lamps() -> void:
	if _lamp_mats.is_empty():
		return
	for axis in 2:
		var l := light(axis)
		for k in 3:
			var on := (k == 0 and l == 0) or (k == 1 and l == 1) or (k == 2 and l == 2)
			_lamp_mats["%s%d" % ["xz"[axis], k]].emission_energy_multiplier = 6.0 if on else 0.0
