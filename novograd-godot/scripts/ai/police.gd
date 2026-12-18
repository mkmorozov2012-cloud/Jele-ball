class_name Police
extends Node3D
## Wanted level 0-5. Crimes raise it; patrol cars chase and drop officers, a helicopter joins at 4+.
## Stay out of sight long enough and the stars go away. Caught on foot at low heat = arrest.

var main: Node
var stars := 0
var unseen := 0.0
var cars: Array[Car] = []
var cops: Array[Cop] = []
var heli: Aircraft
var _spawn_t := 0.0
var _bust_t := 0.0
var _flash_t := 0.0

func crime(kind: String, _at: Vector3) -> void:
	var before := stars
	match kind:
		"shots": stars = maxi(stars, 1)
		"steal": stars = maxi(stars, 1)
		"hit": stars = mini(stars + 1, 5) if stars < 2 else stars
		"murder": stars = mini(maxi(stars, 1) + (1 if stars < 3 else 0), 5)
		"cop_killed": stars = mini(stars + 1, 5)
		"bank": stars = maxi(stars, 3)
		"heli_crime": stars = maxi(stars, 4)
	unseen = 0.0
	if stars > before:
		main.hud.show_toast("Розыск: " + "★".repeat(stars), 3)

func clear() -> void:
	stars = 0
	for c in cars:
		c.queue_free()
	cars.clear()
	for c in cops:
		c.queue_free()
	cops.clear()
	if heli:
		heli.queue_free()
		heli = null

func _focus() -> Vector3:
	var pl: Player = main.player
	return pl.vehicle.global_position if pl.vehicle else pl.global_position

func _physics_process(dt: float) -> void:
	var p := _focus()
	cops = cops.filter(func(c): return is_instance_valid(c))
	if stars == 0:
		# units go home when far away
		for c in cars.duplicate():
			if c.global_position.distance_to(p) > 200.0:
				cars.erase(c)
				c.queue_free()
			else:
				c.ai = false
		for c in cops.duplicate():
			if c.global_position.distance_to(p) > 120.0:
				cops.erase(c)
				c.queue_free()
		if heli:
			heli.queue_free()
			heli = null
		return
	# spawn
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = 3.0
		if cars.size() < mini(stars + 1, 6):
			_spawn_car(p)
	if stars >= 4 and not heli:
		heli = Aircraft.new()
		heli.setup("heli", Color(0.05, 0.08, 0.2))
		add_child(heli)
		heli.place(p + Vector3(150, 60, 150), 0.0)
		var spot := SpotLight3D.new()
		spot.spot_range = 120.0
		spot.spot_angle = 14.0
		spot.light_energy = 30.0
		spot.rotation.x = -PI / 2
		heli.add_child(spot)
	if heli:
		var want := p + Vector3(sin(main.traffic.clock * 0.3) * 25.0, 40.0, cos(main.traffic.clock * 0.3) * 25.0)
		heli.global_position = heli.global_position.lerp(want, minf(1.0, dt * 0.5))
		heli.yaw = lerp_angle(heli.yaw, atan2(-(p.x - heli.global_position.x), -(p.z - heli.global_position.z)), dt)
		heli.rotor = 1.0
		heli._apply_rot()
	# chase and drop officers
	var seen := heli != null
	for c in cars:
		var d := c.global_position.distance_to(p)
		c.ai_target = _route(c.global_position, p)
		if d < 80.0:
			seen = true
		if c.crew > 0 and ((d < 50.0 and c.linear_velocity.length() < 3.0) or d < 18.0):
			for k in c.crew:
				var cop := Cop.new()
				cop.setup(main)
				add_child(cop)
				cop.global_position = c.global_position + c.global_basis.x * (1.8 if k == 0 else -1.8) + Vector3(0, 0.4, 0)
				cops.append(cop)
			c.crew = 0
			c.ai = false
	for c in cops:
		if not c.dead and c.global_position.distance_to(p) < 55.0:
			seen = true
	if seen:
		unseen = 0.0
	else:
		unseen += dt
		if unseen > 10.0 + stars * 5.0:
			stars = 0
			main.hud.show_toast("Вы ушли от полиции", 3)
			return
	# arrest when cornered at low heat
	var pl: Player = main.player
	var near := false
	for c in cops:
		if not c.dead and c.global_position.distance_to(p) < (3.5 if pl.vehicle else 1.9):
			near = true
	var slow: bool = (pl.vehicle.linear_velocity.length() < 1.0) if pl.vehicle else (pl.velocity.length() < 1.5)
	_bust_t = _bust_t + dt if near and slow and stars <= 2 else 0.0
	if _bust_t > 1.6:
		_bust_t = 0.0
		main.arrest()
	# light bars
	_flash_t += dt

## Next point to drive to: along the town's road grid (no shortcuts through houses), direct when close.
func _route(from: Vector3, p: Vector3) -> Vector3:
	if from.distance_to(p) < 45.0:
		return p
	for t: City in main.towns:
		if absf(from.x - t.origin.x) < t.half + 10 and absf(from.z - t.origin.z) < t.half + 10:
			var lx := t.line_x(clampi(roundi((from.x - t.line_x(0)) / City.BLOCK), 0, t.grid))
			var lz := t.line_z(clampi(roundi((from.z - t.line_z(0)) / City.BLOCK), 0, t.grid))
			var px := t.line_x(clampi(roundi((p.x - t.line_x(0)) / City.BLOCK), 0, t.grid))
			var pz := t.line_z(clampi(roundi((p.z - t.line_z(0)) / City.BLOCK), 0, t.grid))
			if absf(from.z - lz) < 9.0:            # on an east-west road
				if absf(from.x - px) > 10.0:
					return Vector3(px, 0, lz)
				return Vector3(px, 0, p.z)
			if absf(from.x - lx) < 9.0:            # on a north-south road
				if absf(from.z - pz) > 10.0:
					return Vector3(lx, 0, pz)
				return Vector3(p.x, 0, pz)
	return p

func _spawn_car(p: Vector3) -> void:
	var ang := randf() * TAU
	var at := p + Vector3(cos(ang), 0, sin(ang)) * randf_range(90.0, 150.0)
	# snap to the nearest road line of a town, or to the highway, so the car does not start inside a house
	for t: City in main.towns:
		if absf(at.x - t.origin.x) < t.half and absf(at.z - t.origin.z) < t.half:
			var lx := t.line_x(roundi((at.x - t.line_x(0)) / City.BLOCK))
			var lz := t.line_z(roundi((at.z - t.line_z(0)) / City.BLOCK))
			if absf(at.x - lx) < absf(at.z - lz):
				at.x = lx + 2.0
			else:
				at.z = lz + 2.0
	at.y = maxf(main.terrain.height(at.x, at.z), 0.0) + 0.8
	var c := Car.new()
	c.setup("patrol", Color.WHITE)
	add_child(c)
	c.global_position = at
	c.look_at(Vector3(p.x, at.y, p.z), Vector3.UP, true)
	c.ai = true
	c.crew = 2
	c.siren = true
	cars.append(c)
	main.cars.append(c)
	main.track(c)
