extends Node3D
## NOVOGRAD (Godot): builds the world, spawns the hero and cars, handles F (enter/exit car) and Esc.
## Test hook: `-- --shot=<png> [--view=x,z,yaw,pitch] [--time=h] [--frames=n] [--drive]` saves a screenshot and quits.

var city := City.new()
var sky := SkyRig.new()
var player := Player.new()
var rig := CameraRig.new()
var hud := Hud.new()
var cars: Array[Car] = []
var _frame := 0
var _args := {}

func _ready() -> void:
	Controls.setup()
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else ""
	add_child(sky)
	add_child(city)
	city.build()
	sky.city = city
	add_child(player)
	player.global_position = Vector3(City.line_at(City.GRID / 2) + 11.0, City.CURB + 0.1, City.line_at(City.GRID / 2) + 30.0)
	add_child(rig)
	rig.target = player
	rig.global_position = player.global_position
	add_child(hud)
	_spawn_cars()
	if _args.has("skyE"):
		sky.sky_mat.energy_multiplier = float(_args.skyE)
	if _args.has("amb"):
		sky.env.ambient_light_energy = float(_args.amb)
		sky.amb_override = float(_args.amb)
	if _args.has("nossr"):
		sky.env.ssr_enabled = false
	if _args.has("nosdfgi"):
		sky.env.sdfgi_enabled = false
	if _args.has("time"):
		sky.time = float(_args.time)
	if _args.has("shot"):
		sky.running = false
		if _args.has("view"):
			var v: PackedStringArray = _args.view.split(",")
			player.global_position = Vector3(float(v[0]), City.CURB + 0.2, float(v[1]))
			rig.yaw = float(v[2])
			rig.pitch = float(v[3])
			player.facing = rig.yaw + PI
		if _args.has("drive"):
			var c := _nearest_car(1e9)
			_enter(c)
			Input.action_press("forward")
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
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

func _nearest_car(r: float) -> Car:
	var best: Car = null
	for c in cars:
		var d := c.global_position.distance_to(player.global_position)
		if d < r:
			r = d
			best = c
	return best

func _enter(c: Car) -> void:
	if not c:
		return
	player.set_driving(c)
	c.driven = true
	rig.target = c
	rig.yaw = atan2(-c.global_basis.z.x, -c.global_basis.z.z) + PI

func _exit_car() -> void:
	var c := player.vehicle
	c.driven = false
	player.global_position = c.global_position - c.global_basis.x * (c.spec.W / 2 + 0.8) + Vector3(0, 0.3, 0)
	player.set_driving(null)
	rig.target = player

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("car"):
		if player.vehicle:
			if player.vehicle.linear_velocity.length() < 6:
				_exit_car()
		else:
			var c := _nearest_car(4.5)
			if c:
				_enter(c)
	elif e.is_action_pressed("menu"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	elif e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(_dt: float) -> void:
	player.view_yaw = rig.yaw
	var at: Vector3 = player.vehicle.global_position if player.vehicle else player.global_position
	hud.district.text = city.district_at(at)
	hud.clock.text = "%02d:%02d" % [int(sky.time), int(fmod(sky.time, 1.0) * 60)]
	hud.speed.text = ("%d км/ч" % int(player.vehicle.speed_kmh())) if player.vehicle else ""
	if _args.has("debug") and Engine.get_process_frames() == 10:
		var aabb := AABB()
		for mi in player.model.find_children("*", "MeshInstance3D", true, false):
			aabb = aabb.merge(mi.global_transform * mi.get_aabb())
		print("player ", player.global_position, " model aabb ", aabb, " visible ", player.model.visible)
		print("cam ", rig.cam.global_position, " fwd ", -rig.cam.global_basis.z, " arm ", rig.arm.get_hit_length())
		print("sun dir ", -sky.sun.global_basis.z, " energy ", sky.sun.light_energy)
		print("car0 ", cars[0].global_position, " ", cars[0].type)
		get_tree().quit()
	if _args.has("shot"):
		_frame += 1
		var frames: PackedStringArray = _args.get("frames", "40").split(",")
		if str(_frame) in frames:
			var path: String = _args.shot if frames.size() == 1 else _args.shot.replace(".png", "_%d.png" % _frame)
			if DisplayServer.get_name() != "headless":
				get_viewport().get_texture().get_image().save_png(path)
			print("shot saved ", path, " car_speed=", player.vehicle.speed_kmh() if player.vehicle else -1.0, " pos=", at)
			if str(_frame) == frames[-1]:
				get_tree().quit()
