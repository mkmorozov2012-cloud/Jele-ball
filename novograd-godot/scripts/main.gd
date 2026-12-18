extends Node3D
## NOVOGRAD (Godot): builds the world, spawns the hero and cars, handles F (enter/exit car) and Esc.
## Test hook: `-- --shot=<png> [--view=x,z,yaw,pitch] [--time=h] [--frames=n] [--drive]` saves a screenshot and quits.

var terrain := Terrain.new()
var marks := Landmarks.new()
var towns: Array[City] = [City.new(Vector3.ZERO, 22, "metro"), City.new(Vector3(-4000, 0, 0), 8, "town"), City.new(Vector3(4000, 0, 0), 6, "ski")]
var city: City = towns[0]
var sky := SkyRig.new()
var player := Player.new()
var rig := CameraRig.new()
var hud := Hud.new()
var cars: Array[Car] = []
var aircraft: Array[Aircraft] = []
var traffic := Traffic.new()
var sfx := Sfx.new()
var combat := Combat.new()
var police := Police.new()
var game := Game.new()
var wildlife := Wildlife.new()
var crowd := Crowd.new()
var _frame := 0
var args := {}

func _ready() -> void:
	Controls.setup()
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	add_child(sky)
	for t in towns:
		terrain.towns.append([t.origin.x, t.origin.z, t.half])
		terrain.flats.append([t.origin.x, t.origin.z, t.half + 20.0, t.half + 20.0])
	marks.plan(terrain)
	var t0 := Time.get_ticks_msec()
	add_child(terrain)
	terrain.build(self)
	var grass := Grass.new()
	grass.terrain = terrain
	add_child(grass)
	var t1 := Time.get_ticks_msec()
	for t in towns:
		add_child(t)
		t.build()
	add_child(marks)
	marks.build(city)
	print("world built: terrain %d ms, towns+landmarks %d ms" % [t1 - t0, Time.get_ticks_msec() - t1])
	sky.cities = towns
	add_child(player)
	player.global_position = Vector3(city.line_x(11) + 11.0, City.CURB + 0.1, city.line_z(11) + 30.0)
	add_child(rig)
	rig.target = player
	rig.global_position = player.global_position
	add_child(hud)
	add_child(traffic)
	traffic.setup(towns, player)
	add_child(crowd)
	crowd.setup(towns, player, traffic)
	add_child(sfx)
	combat.main = self
	add_child(combat)
	police.main = self
	add_child(police)
	player.terrain = terrain
	add_child(wildlife)
	wildlife.setup(self)
	crowd.hit_by_car.connect(func(at): on_crime("hit", at))
	game.setup.call_deferred(self)
	add_child(game)
	_spawn_cars()
	_spawn_aircraft()
	if args.has("amb"):
		sky.env.ambient_light_energy = float(args.amb)
		sky.amb_override = float(args.amb)
	if args.has("novol"):
		sky.env.volumetric_fog_enabled = false
	if args.has("noss"):
		sky.env.ssao_enabled = false
		sky.env.ssil_enabled = false
	if args.has("nossr"):
		sky.env.ssr_enabled = false
	if args.has("nosdfgi"):
		sky.env.sdfgi_enabled = false
	if args.has("time"):
		sky.time = float(args.time)
	if args.has("shot"):
		sky.running = false
		if args.has("view"):
			var v: PackedStringArray = args.view.split(",")
			player.global_position = Vector3(float(v[0]), maxf(terrain.height(float(v[0]), float(v[1])), 0.0) + City.CURB + 0.3, float(v[1]))
			rig.yaw = float(v[2])
			rig.pitch = float(v[3])
			player.facing = rig.yaw + PI
		if args.has("cam"): # free camera for overview shots: x,y,z,yaw,pitch
			var v: PackedStringArray = args.cam.split(",")
			var cam := Camera3D.new()
			cam.far = 9000
			add_child(cam)
			cam.global_position = Vector3(float(v[0]), float(v[1]), float(v[2]))
			cam.rotation = Vector3(float(v[4]), float(v[3]), 0)
			cam.make_current()
		if args.has("pilot"):
			var a: Aircraft = null
			for x in aircraft:
				if x.kind == args.pilot:
					a = x
					break
			player.global_position = a.global_position + Vector3(3, 0, 0)
			_enter(a)
			Input.action_press("run")
		if args.has("drive"):
			var c := _nearest_car(1e9)
			_enter(c)
			Input.action_press("forward")
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if args.has("test"):
		_autotest.call_deferred()
	hud.show_toast("Добро пожаловать в NOVOGRAD. Подойдите к машине и нажмите F.", 6)

func _spawn_cars() -> void:
	var types := Car.SPECS.keys()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# a sports car next to the spawn point, then kerbside / lot cars around the city
	var spots: Array = [[player.global_position + Vector3(-6.5, -City.CURB, 4), PI]]
	var rest := city.car_spots.duplicate()
	var p0 := player.global_position
	rest.sort_custom(func(a, b): return a[0].distance_squared_to(p0) < b[0].distance_squared_to(p0))
	spots.append_array(rest)
	for s in spots.slice(0, 60):
		var c := Car.new()
		var t: String = "komet" if cars.is_empty() else types[rng.randi() % types.size()]
		c.setup(t, Car.COLORS[rng.randi() % Car.COLORS.size()])
		add_child(c)
		c.global_position = s[0] + Vector3(0, 0.6, 0)
		c.rotation.y = s[1]
		cars.append(c)
		track(c)

## Planes on the runways, helicopters on the aprons and on the casino roof.
func _spawn_aircraft() -> void:
	var spots := [["plane", Vector3(-500, 0, -1140), -PI / 2, Color("#c0392b")], ["heli", Vector3(100, 0, -1050), PI, Color("#1f2a36")],
		["plane", Vector3(-4450, 0, 1000), -PI / 2, Color("#2980b9")], ["heli", Vector3(-3800, 0, 1040), 0.0, Color("#27ae60")],
		["plane", Vector3(4180, 0, 1450), -PI / 2, Color("#f39c12")], ["heli", Vector3(4800, 0, 1495), 0.0, Color("#c0392b")],
		["heli", Vector3(0, City.CURB + 95.2, 1017), 0.0, Color("#111111")]]
	for s in spots:
		var a := Aircraft.new()
		a.setup(s[0], s[3])
		add_child(a)
		a.place(s[1] + Vector3(0, 0.3, 0), s[2])
		aircraft.append(a)

func _nearest_air(r: float) -> Aircraft:
	var best: Aircraft = null
	for a in aircraft:
		var d := a.global_position.distance_to(player.global_position)
		if d < r and not a.crashed:
			r = d
			best = a
	return best

func _nearest_car(r: float) -> Car:
	var best: Car = null
	for c in cars:
		var d := c.global_position.distance_to(player.global_position)
		if d < r:
			r = d
			best = c
	return best

func _enter(c) -> void:
	if not c:
		return
	player.set_driving(c)
	c.driven = true
	rig.target = c
	if c is Aircraft:
		rig.yaw = c.yaw
		hud.show_toast("Самолёт: Shift газ, Space сброс, W/S нос, A/D крен" if c.kind == "plane" else "Вертолёт: Shift вверх, Space вниз, W/S наклон, A/D поворот", 6)
	else:
		rig.yaw = atan2(-c.global_basis.z.x, -c.global_basis.z.z) + PI

## Pull the driver out of an AI car: it becomes a real drivable car.
## Explosions: hurt whoever is inside or close, scare people, call the police in town.
func track(c: Car) -> void:
	c.exploded.connect(func(car: Car):
		var at := car.global_position
		sfx.play("explosion", at, 6.0)
		crowd.alarm(at, 80.0)
		wildlife.alarm(at, 150.0)
		if player.vehicle == car:
			_exit_car()
			player.hurt(200.0)
		elif player.global_position.distance_to(at) < 6.0:
			player.hurt(60.0)
		for o in cars:
			if o != car and is_instance_valid(o) and o.global_position.distance_to(at) < 6.0:
				o.hurt(60.0))

func on_crime(kind: String, at: Vector3) -> void:
	police.crime(kind, at)

func arrest() -> void:
	game.arrested()

func force_exit() -> void:
	if player.vehicle:
		_exit_car()

func spawn_car_at(t: String, at: Vector3) -> void:
	var c := Car.new()
	c.setup(t, Car.COLORS[randi() % Car.COLORS.size()])
	add_child(c)
	c.global_position = at
	cars.append(c)
	track(c)

func _steal(tc: Traffic.TCar) -> void:
	if not tc:
		return
	var xf := tc.body.global_transform
	traffic.take(tc)
	var c := Car.new()
	c.setup(tc.type, tc.paint)
	add_child(c)
	c.global_transform = Transform3D(xf.basis, xf.origin + Vector3(0, 0.4, 0))
	cars.append(c)
	track(c)
	_enter(c)
	crowd.alarm(xf.origin, 25.0)
	if randf() < 0.5:
		on_crime("steal", xf.origin)
	hud.show_toast("Угнано: " + Car.SPECS[tc.type].name, 3)

func _exit_car() -> void:
	var c = player.vehicle
	c.driven = false
	player.global_position = c.global_position - c.global_basis.x * (c.spec.W / 2 + 0.8) + Vector3(0, 0.3, 0)
	if c is Aircraft: # step out next to the cockpit, on the ground below
		var at: Vector3 = c.global_position + Vector3(-cos(c.yaw), 0, sin(c.yaw)) * 2.5
		at.y = maxf(at.y, terrain.height(at.x, at.z)) + 0.5
		player.global_position = at
	player.set_driving(null)
	rig.target = player

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("car"):
		if player.vehicle:
			if player.vehicle.linear_velocity.length() < 6 or (player.vehicle is Car and player.vehicle.wrecked) or (player.vehicle is Aircraft and player.vehicle.crashed):
				_exit_car()
		else:
			var c = _nearest_air(7.0)
			if not c:
				c = _nearest_car(4.5)
			if c:
				_enter(c)
			else:
				_steal(traffic.nearest(player.global_position, 5.0))
	elif e.is_action_pressed("save"):
		game.save_game()
	elif e.is_action_pressed("menu"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	elif e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(_dt: float) -> void:
	player.view_yaw = rig.yaw
	var at: Vector3 = player.vehicle.global_position if player.vehicle else player.global_position
	var dn := ""
	for t in towns:
		dn = t.district_at(at)
		if dn != "":
			break
	hud.update_map(at, rig.yaw, game.target() if game.mission else null)
	if player.health <= 0.0 and not hud.big.visible:
		hud.show_big("ВЫ ПОГИБЛИ", 3.0, Color(1, 0.25, 0.25))
	hud.district.text = Terrain.STATES[Terrain.state_index(at.x)] + ("  ·  " + dn if dn != "" else "")
	hud.clock.text = "%02d:%02d" % [int(sky.time), int(fmod(sky.time, 1.0) * 60)]
	hud.speed.text = ("%d км/ч" % int(player.vehicle.speed_kmh())) if player.vehicle else ""
	if player.vehicle is Aircraft:
		var a: Aircraft = player.vehicle
		hud.speed.text = "%d км/ч   высота %d м   %s %d%%" % [int(a.speed_kmh()), int(a.global_position.y - maxf(terrain.height(a.global_position.x, a.global_position.z), Terrain.WATER_Y)), "газ" if a.kind == "plane" else "ротор", int(a.throttle * 100)]
	if args.has("debug") and Engine.get_process_frames() == 10:
		var aabb := AABB()
		for mi in player.model.find_children("*", "MeshInstance3D", true, false):
			aabb = aabb.merge(mi.global_transform * mi.get_aabb())
		print("player ", player.global_position, " model aabb ", aabb, " visible ", player.model.visible)
		print("cam ", rig.cam.global_position, " fwd ", -rig.cam.global_basis.z, " arm ", rig.arm.get_hit_length())
		print("sun dir ", -sky.sun.global_basis.z, " energy ", sky.sun.light_energy)
		print("car0 ", cars[0].global_position, " ", cars[0].type)
		get_tree().quit()
	if args.has("pilot") and player.vehicle is Aircraft:
		var pf := Engine.get_physics_frames()
		var a: Aircraft = player.vehicle
		if a.kind == "plane":
			if pf == 900: Input.action_press("back")
			if pf == 960: Input.action_release("back")
			if pf == 1000: Input.action_release("run")
		else:
			if pf == 400: Input.action_release("run"); Input.action_press("forward")
		if pf % 150 == 0:
			print("pilot pf=", pf, " pos=", a.global_position.snapped(Vector3.ONE * 0.1), " v=", int(a.speed_kmh()), " pitch=", snappedf(a.pitch, 0.01), " crashed=", a.crashed, " floor=", a.is_on_floor())
	if args.has("zoo") and _frame == 2:
		# one of each species in a row in front of the camera, frozen in a walk pose
		var fwd := Vector3(-sin(rig.yaw), 0, -cos(rig.yaw))
		var side := Vector3(fwd.z, 0, -fwd.x)
		var k := 0
		for kind in Wildlife.SPECIES:
			var a := Wildlife.Animal.new()
			a.kind = kind
			a.root = load("res://assets/animals/%s.glb" % kind).instantiate()
			add_child(a.root)
			var apos := player.global_position + fwd * 12.0 + side * (k - 2.5) * 3.2
			apos.y = terrain.height(apos.x, apos.z)
			a.root.global_position = apos
			a.root.rotation.y = rig.yaw + PI / 2
			for c in a.root.find_children("Leg_*", "Node3D", true, false):
				c.rotation.x = 0.3 if c.name in ["Leg_FL", "Leg_RR"] else -0.3
			k += 1
	if args.has("lookanimal") and wildlife.animals.size() > 0 and _frame == 30:
		var an = wildlife.animals[0]
		for x in wildlife.animals:
			if x.root.global_position.distance_to(player.global_position) < an.root.global_position.distance_to(player.global_position):
				an = x
		var d: Vector3 = an.root.global_position - player.global_position
		player.global_position += d - d.normalized() * 32.0
		player.global_position.y = terrain.height(player.global_position.x, player.global_position.z) + 0.3
		rig.yaw = atan2(-d.x, -d.z)
		rig.cam.fov = 35
		print("look at ", an.kind)
	if args.has("shot"):
		_frame += 1
		var frames: PackedStringArray = args.get("frames", "40").split(",")
		if str(_frame) in frames:
			var path: String = args.shot if frames.size() == 1 else args.shot.replace(".png", "_%d.png" % _frame)
			if DisplayServer.get_name() != "headless":
				get_viewport().get_texture().get_image().save_png(path)
			print("shot saved ", path, " phys=", Engine.get_physics_frames(), " traffic=", traffic.cars.size(), " peds=", crowd.peds.size(), " animals=", wildlife.animals.size(), " car_speed=", player.vehicle.speed_kmh() if player.vehicle else -1.0, " pos=", at)
			if str(_frame) == frames[-1]:
				get_tree().quit()

# ------------------------------------------------------------------------------- headless gameplay test
func _aim_at(t: Vector3) -> void:
	for k in 3:
		var d := t - rig.cam.global_position
		rig.yaw = atan2(-d.x, -d.z)
		rig.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		rig.idle = 0.0
		await get_tree().process_frame

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _autotest() -> void:
	await _wait(3.0)
	print("T start peds=", crowd.peds.size(), " traffic=", traffic.cars.size(), " money=", game.money)
	# shoot the nearest pedestrian
	var best = null
	for pe in crowd.peds:
		if best == null or pe.root.global_position.distance_to(player.global_position) < best.root.global_position.distance_to(player.global_position):
			best = pe
	await _aim_at(best.root.global_position + Vector3(0, 1.1, 0))
	for k in 3:
		await _aim_at(best.root.global_position + Vector3(0, 1.1, 0))
		Input.action_press("fire")
		await _wait(0.05)
		Input.action_release("fire")
		await _wait(0.3)
	await _wait(0.5)
	var down := crowd.peds.filter(func(p): return p.mode == "down").size()
	print("T shot: ped dist=", snappedf(best.root.global_position.distance_to(player.global_position), 0.1), " down=", down, " stars=", police.stars, " ammo=", combat.ammo_text())
	for k in 3:
		await _wait(8.0)
		print("T police: cars=", police.cars.size(), " cops=", police.cops.size(), " health=", player.health, " stars=", police.stars, " nearest car=", int(police.cars.map(func(c): return c.global_position.distance_to(player.global_position)).min() if police.cars.size() > 0 else -1))
	print("T police: cars=", police.cars.size(), " cops=", police.cops.size(), " health=", player.health, " stars=", police.stars)
	police.clear()
	player.health = 100.0
	# casino, fishing
	player.global_position = Vector3(0, 0.4, 1056)
	await _wait(0.5)
	var m0: int = game.money
	for p in game.places:
		if p.kind == "casino":
			game._use(p, player)
	print("T casino: money ", m0, " -> ", game.money)
	player.global_position = Vector3(3300, 0.8, 700)
	await _wait(0.5)
	for p in game.places:
		if p.kind == "fish":
			game._use(p, player)
	await _wait(8.0)
	print("T fish: caught=", game.fish, " money=", game.money)
	# ski from the top of the lift
	for p in game.places:
		if p.kind == "lift":
			player.global_position = p.pos + Vector3(0, 0.3, 0)
			await _wait(0.3)
			game._use(p, player)
	var top := player.global_position
	await _wait(12.0)
	print("T ski: from ", top.snapped(Vector3.ONE), " to ", player.global_position.snapped(Vector3.ONE), " v=", snappedf(player.velocity.length(), 0.1), " skiing=", player.skiing)
	# mission start + save
	game._start_mission(4)
	print("T mission: ", game.mission.name if game.mission else "none", " objective=", hud.objective.text)
	spawn_car_at("orion", player.global_position + Vector3(4, 1, 0))
	var vc: Car = cars[-1]
	await _wait(30)
	var h0 := player.health
	for i in 12:
		vc.hurt(10.0)
	await _wait(30)
	print("T car: wrecked=", vc.wrecked, " hp=", vc.hp, " player health ", h0, " -> ", player.health)
	game.save_game()
	print("T saved: ", FileAccess.file_exists(Game.SAVE))
	get_tree().quit()
