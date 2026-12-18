class_name Aircraft
extends CharacterBody3D
## Flyable plane and helicopter (arcade flight), models built from primitives. Forward is -Z.
## Plane: Shift throttle up, Space throttle down, W/S nose down/up, A/D roll (steer on the ground).
## Helicopter: Shift climb, Space descend, W/S tilt forward/back, A/D turn.

const STALL := 34.0
var kind := "plane"
var driven := false
var spec := {"L": 11.0, "W": 3.0, "H": 3.0}
var throttle := 0.0
var speed := 0.0          # plane: airspeed along the nose
var fall := 0.0           # plane: sink when slow
var yaw := 0.0
var pitch := 0.0
var roll := 0.0
var rotor := 0.0          # 0..1 spin-up
var crashed := false
var model := Node3D.new()
var _prop: Node3D
var _tail_rotor: Node3D
var linear_velocity: Vector3:
	get: return velocity

func setup(k: String, paint: Color) -> void:
	kind = k
	add_child(model)
	var body_m := StandardMaterial3D.new()
	body_m.albedo_color = paint
	body_m.metallic = 0.3
	body_m.roughness = 0.35
	body_m.clearcoat_enabled = true
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.92, 0.92, 0.9)
	white.roughness = 0.4
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.05, 0.08, 0.1)
	glass.metallic = 0.8
	glass.roughness = 0.05
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.08, 0.08)
	dark.roughness = 0.6
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	if kind == "plane":
		spec = {"L": 10.0, "W": 11.0, "H": 3.0}
		_part(_capsule(0.75, 9.0), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 1.6, 0)), white)
		_part(_sphere(0.62, 0.5), Transform3D(Basis().scaled(Vector3(1, 0.8, 2.2)), Vector3(0, 2.15, -1.4)), glass)
		_part(_box(Vector3(11.0, 0.14, 1.7)), Transform3D(Basis(), Vector3(0, 1.25, -0.6)), body_m)        # wing
		_part(_box(Vector3(3.6, 0.1, 0.9)), Transform3D(Basis(), Vector3(0, 1.75, 4.0)), body_m)          # stabiliser
		_part(_box(Vector3(0.12, 1.6, 1.2)), Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 2.45, 4.0)), body_m) # fin
		_part(_box(Vector3(5.0, 0.12, 0.25)), Transform3D(Basis(), Vector3(0, 1.6, 0.2)), body_m)          # stripe
		for x in [-1.4, 1.4]:
			_part(_box(Vector3(0.08, 1.0, 0.08)), Transform3D(Basis(), Vector3(x, 0.75, -0.3)), dark)
			_part(_cyl(0.3, 0.18), Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(x, 0.3, -0.3)), dark)
		_part(_cyl(0.22, 0.14), Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(0, 0.22, -3.4)), dark)
		_part(_box(Vector3(0.06, 0.8, 0.06)), Transform3D(Basis(), Vector3(0, 0.6, -3.4)), dark)
		_prop = Node3D.new()
		_prop.position = Vector3(0, 1.6, -4.65)
		model.add_child(_prop)
		var blade := MeshInstance3D.new()
		blade.mesh = _box(Vector3(2.2, 0.18, 0.05))
		blade.material_override = dark
		_prop.add_child(blade)
		box.size = Vector3(2.0, 2.2, 9.5)
		cs.position = Vector3(0, 1.3, 0)
	else:
		spec = {"L": 11.0, "W": 2.6, "H": 3.4}
		_part(_sphere(1.25, 2.5), Transform3D(Basis().scaled(Vector3(1, 1, 1.6)), Vector3(0, 1.75, -0.3)), body_m)
		_part(_sphere(1.0, 2.0), Transform3D(Basis().scaled(Vector3(1.05, 0.9, 1.1)), Vector3(0, 1.95, -1.4)), glass)
		_part(_cyl(0.25, 6.0), Transform3D(Basis(Vector3.RIGHT, PI / 2) * Basis().scaled(Vector3(1, 1, 1)), Vector3(0, 2.0, 4.0)), body_m)
		_part(_box(Vector3(0.1, 1.4, 0.9)), Transform3D(Basis(), Vector3(0, 2.5, 6.8)), body_m)
		_part(_cyl(0.12, 0.6), Transform3D(Basis(), Vector3(0, 3.2, -0.3)), dark)
		for x in [-1.0, 1.0]:
			_part(_cyl(0.07, 4.2), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 0.12, -0.3)), dark)
			for z in [-1.3, 0.8]:
				_part(_box(Vector3(0.06, 0.6, 0.06)), Transform3D(Basis(Vector3.FORWARD, x * 0.3), Vector3(x * 0.9, 0.4, z)), dark)
		_prop = Node3D.new()
		_prop.position = Vector3(0, 3.5, -0.3)
		model.add_child(_prop)
		for a in [0.0, PI / 2]:
			var bl := MeshInstance3D.new()
			bl.mesh = _box(Vector3(11.0, 0.05, 0.32))
			bl.material_override = dark
			bl.rotation.y = a
			_prop.add_child(bl)
		_tail_rotor = Node3D.new()
		_tail_rotor.position = Vector3(0.2, 2.5, 6.9)
		model.add_child(_tail_rotor)
		var tb := MeshInstance3D.new()
		tb.mesh = _box(Vector3(0.04, 1.6, 0.15))
		tb.material_override = dark
		_tail_rotor.add_child(tb)
		box.size = Vector3(2.4, 2.6, 5.0)
		cs.position = Vector3(0, 1.4, -0.3)
	cs.shape = box
	add_child(cs)
	floor_max_angle = deg_to_rad(25)
	floor_snap_length = 0.5

func _part(mesh: Mesh, xf: Transform3D, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xf
	model.add_child(mi)

static func _box(s: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = s
	return m

static func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	return m

static func _sphere(r: float, h: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	return m

static func _cyl(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	return m

func place(at: Vector3, heading: float) -> void:
	global_position = at
	yaw = heading
	_apply_rot()

func speed_kmh() -> float:
	return velocity.length() * 3.6

func altitude() -> float:
	return global_position.y

func _apply_rot() -> void:
	global_basis = Basis.from_euler(Vector3(pitch, yaw, roll))

func _physics_process(dt: float) -> void:
	if crashed:
		velocity.y -= 9.8 * dt
		velocity.x = move_toward(velocity.x, 0, dt * 10)
		velocity.z = move_toward(velocity.z, 0, dt * 10)
		move_and_slide()
		return
	if kind == "plane":
		_plane(dt)
	else:
		_heli(dt)
	var before := velocity
	move_and_slide()
	# crash: a hard hit on anything that is not a gentle landing
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var n := col.get_normal()
		var into := -before.dot(n)
		var level := absf(roll) < 0.35 and pitch > -0.2
		if into > 9.0 and not (n.y > 0.8 and level and into < 12.0):
			_crash()
			return
	if _prop:
		_prop.rotate_object_local(Vector3.FORWARD if kind == "plane" else Vector3.UP, dt * (throttle if kind == "plane" else rotor) * 60.0)
	if _tail_rotor:
		_tail_rotor.rotate_object_local(Vector3.RIGHT, dt * rotor * 70.0)

func _plane(dt: float) -> void:
	var pin := 0.0
	var rin := 0.0
	if driven:
		throttle = clampf(throttle + (Input.get_action_strength("run") * 0.5 - Input.get_action_strength("jump") * 0.7) * dt, 0.0, 1.0)
		pin = Input.get_action_strength("back") - Input.get_action_strength("forward")
		rin = Input.get_action_strength("left") - Input.get_action_strength("right")
	else:
		throttle = move_toward(throttle, 0.0, dt)
	var fwd := -global_basis.z
	var ground := is_on_floor()
	var thrust := throttle * 15.0
	var drag := 0.0033 * speed * speed + (0.6 if ground else 0.0) + (4.0 if ground and throttle < 0.05 else 0.0)
	speed = maxf(0.0, speed + (thrust - drag - 9.8 * fwd.y) * dt)
	var ctrl := clampf(speed / 30.0, 0.0, 1.0)
	if ground:
		roll = move_toward(roll, 0.0, dt * 2.0)
		yaw += rin * 0.6 * clampf(speed / 8.0, 0.0, 1.0) * dt
		# rotate for take-off only above stall speed
		pitch = clampf(pitch + pin * 0.6 * dt * (1.0 if speed > STALL else 0.0), 0.0, 0.25)
		if speed <= STALL:
			pitch = move_toward(pitch, 0.0, dt)
		fall = 0.0
	else:
		pitch = clampf(pitch + pin * 1.1 * ctrl * dt, -1.2, 1.2)
		roll = clampf(roll + rin * 1.8 * ctrl * dt, -1.3, 1.3)
		if absf(rin) < 0.1:
			roll = move_toward(roll, 0.0, dt * 0.6)
		yaw += sin(roll) * 0.9 * ctrl * dt
		# not enough lift: sink and let the nose drop
		var lift := clampf(speed / STALL, 0.0, 1.0)
		fall = move_toward(fall, (1.0 - lift * lift) * 25.0, dt * 9.8 * (1.0 - lift * lift + 0.2))
		if lift < 1.0:
			pitch = move_toward(pitch, -0.3, dt * 0.4 * (1.0 - lift))
	_apply_rot()
	velocity = -global_basis.z * speed + Vector3.DOWN * fall
	if ground and velocity.y < 0.0:
		velocity.y = -1.0

func _heli(dt: float) -> void:
	var up := 0.0
	var tilt := 0.0
	var turn := 0.0
	rotor = move_toward(rotor, 1.0 if driven else 0.0, dt / 3.0)
	throttle = rotor
	if driven:
		up = Input.get_action_strength("run") - Input.get_action_strength("jump")
		tilt = Input.get_action_strength("forward") - Input.get_action_strength("back")
		turn = Input.get_action_strength("left") - Input.get_action_strength("right")
	var ground := is_on_floor()
	yaw += turn * 1.3 * rotor * dt
	pitch = lerpf(pitch, -tilt * 0.32 * rotor, minf(1.0, dt * 2.5))
	roll = lerpf(roll, turn * 0.12 * clampf(velocity.length() / 20.0, 0, 1), minf(1.0, dt * 2.5))
	if ground and up <= 0.0:
		pitch = 0.0
		roll = 0.0
	_apply_rot()
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var hv := Vector3(velocity.x, 0, velocity.z)
	hv += fwd * (tilt * 24.0 * rotor) * dt
	hv -= hv * 0.45 * dt
	if ground:
		hv = hv.move_toward(Vector3.ZERO, dt * 8.0)
	var vy := velocity.y
	var lift := rotor * rotor
	vy += (up * 9.0 * lift - 9.8 * (1.0 - lift)) * dt
	if lift > 0.9 and absf(up) < 0.1:
		vy = move_toward(vy, 0.0, dt * 6.0)  # auto-hover
	vy = clampf(vy, -14.0, 12.0)
	velocity = hv + Vector3.UP * vy

func _crash() -> void:
	crashed = true
	throttle = 0.0
	rotor = 0.0
	speed = 0.0
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.45, 0.1)
	fire.light_energy = 12.0
	fire.omni_range = 25.0
	fire.position = Vector3(0, 2, 0)
	add_child(fire)
	var tw := create_tween()
	tw.tween_property(fire, "light_energy", 2.0, 4.0)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.06, 0.05, 0.05)
		m.roughness = 1.0
		mi.material_override = m
	model.rotation = Vector3(0.25, 0, 0.6)
