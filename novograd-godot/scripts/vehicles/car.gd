class_name Car
extends VehicleBody3D
## Drivable car built from the Blender GLB (nodes Body, Wheel_FL/FR/RL/RR; materials Paint, Glass, ...).

const SPECS := {
	"vesta": {"name": "Vesta Compact", "L": 3.9, "W": 1.72, "H": 1.48, "r": 0.31, "accel": 7.0, "vmax": 44.0, "mass": 1000.0, "steer": 0.62},
	"orion": {"name": "Orion Sedan", "L": 4.7, "W": 1.82, "H": 1.45, "r": 0.33, "accel": 8.0, "vmax": 52.0, "mass": 1400.0, "steer": 0.56},
	"taxi": {"name": "Taxi Novograd", "L": 4.7, "W": 1.82, "H": 1.45, "r": 0.33, "accel": 7.5, "vmax": 48.0, "mass": 1400.0, "steer": 0.56},
	"strela": {"name": "Strela GT", "L": 4.4, "W": 1.88, "H": 1.3, "r": 0.33, "accel": 12.0, "vmax": 68.0, "mass": 1300.0, "steer": 0.5},
	"bizon": {"name": "Bizon Muscle", "L": 4.9, "W": 1.92, "H": 1.32, "r": 0.35, "accel": 11.5, "vmax": 64.0, "mass": 1650.0, "steer": 0.52},
	"taiga": {"name": "Taiga SUV", "L": 4.8, "W": 1.96, "H": 1.8, "r": 0.39, "accel": 7.5, "vmax": 50.0, "mass": 2100.0, "steer": 0.55},
	"gruz": {"name": "Gruz Pickup", "L": 5.3, "W": 1.96, "H": 1.85, "r": 0.4, "accel": 7.0, "vmax": 46.0, "mass": 2200.0, "steer": 0.52},
	"volna": {"name": "Volna Van", "L": 5.0, "W": 1.96, "H": 2.15, "r": 0.35, "accel": 5.5, "vmax": 40.0, "mass": 2400.0, "steer": 0.55},
	"komet": {"name": "Komet Hyper", "L": 4.6, "W": 2.0, "H": 1.18, "r": 0.33, "accel": 16.0, "vmax": 85.0, "mass": 1350.0, "steer": 0.48},
	"patrol": {"name": "Patrol NPD", "L": 4.8, "W": 1.86, "H": 1.47, "r": 0.34, "accel": 10.0, "vmax": 60.0, "mass": 1500.0, "steer": 0.55},
}
const COLORS := [Color("#1f2a36"), Color("#bdc3c7"), Color("#7b2d26"), Color("#f4f4f0"), Color("#2e4a62"), Color("#111111"), Color("#c0392b"), Color("#27ae60"), Color("#d35400")]

var type := "orion"
var spec: Dictionary
var driven := false
var _steer := 0.0
var ai := false              # police chase driver
var ai_target := Vector3.ZERO
var crew := 0
var siren := false:
	set(v):
		siren = v
		if v and not _bar:
			_bar = [OmniLight3D.new(), OmniLight3D.new()]
			for k in 2:
				_bar[k].light_color = Color(1, 0.1, 0.1) if k == 0 else Color(0.1, 0.3, 1)
				_bar[k].omni_range = 9.0
				_bar[k].position = Vector3(0.5 if k == 0 else -0.5, spec.H + 0.2, 0)
				add_child(_bar[k])
			_snd = Sfx.make_loop(self, "siren", -4.0)
			_snd.play()
var _bar = null
var _snd: AudioStreamPlayer3D
var _stuck := 0.0
var _rev := 0.0
var _t := 0.0
var hp := 100.0
var wrecked := false
var _prev_v := Vector3.ZERO
var _smoke: GPUParticles3D
signal exploded(car: Car)

func hurt(dmg: float, _from := Vector3.ZERO) -> void:
	if wrecked:
		return
	hp -= dmg
	if hp < 40.0 and not _smoke:
		_smoke = Car.particles(Color(0.25, 0.25, 0.25, 0.6), false, 40, 2.5)
		_smoke.position = Vector3(0, spec.H * 0.8, spec.L * 0.35)
		add_child(_smoke)
	if hp <= 0.0:
		_explode()

func _explode() -> void:
	wrecked = true
	driven = false
	ai = false
	siren = false
	if _snd:
		_snd.stop()
	var fire := Car.particles(Color(1.0, 0.45, 0.1, 0.9), true, 60, 1.6)
	fire.position = Vector3(0, spec.H * 0.7, 0)
	add_child(fire)
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.5, 0.15)
	l.light_energy = 8.0
	l.omni_range = 18.0
	l.position = Vector3(0, 2, 0)
	add_child(l)
	apply_central_impulse(Vector3(randf_range(-1, 1), 4.0, randf_range(-1, 1)) * mass)
	apply_torque_impulse(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * mass * 1.5)
	for mi in find_children("*", "MeshInstance3D", true, false):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.05, 0.045, 0.04)
		m.roughness = 1.0
		mi.material_override = m
	exploded.emit(self)

## Billboard smoke / fire.
static func particles(col: Color, emissive: bool, amount: int, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 15.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 3.0
	pm.gravity = Vector3(0, 0.6, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.5
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.6))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, col)
	grad.set_color(1, Color(col.r * 0.3, col.g * 0.3, col.b * 0.3, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.2, 1.2)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if emissive else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	if emissive:
		m.albedo_color = Color(3, 3, 3)
	q.material = m
	p.draw_pass_1 = q
	return p

func setup(t: String, paint: Color) -> void:
	type = t
	spec = SPECS[t]
	mass = spec.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, spec.H * 0.32, 0.1)
	var scn := Car.model(t, paint)
	add_child(scn)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(spec.W * 0.95, spec.H * 0.62, spec.L * 0.97)
	cs.shape = box
	cs.position = Vector3(0, spec.r + spec.H * 0.31 - 0.05, 0)
	add_child(cs)
	for wn in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
		var mesh: Node3D = scn.find_child(wn, true, false)
		var w := VehicleWheel3D.new()
		w.name = wn + "_W"
		var p: Vector3 = mesh.position if mesh else Vector3(0.8, spec.r, 1.4)
		w.position = p + Vector3(0, 0.16, 0)
		w.wheel_radius = spec.r
		w.wheel_rest_length = 0.18
		w.suspension_travel = 0.22
		w.suspension_stiffness = 45.0
		w.suspension_max_force = spec.mass * 30.0
		w.damping_compression = 2.0
		w.damping_relaxation = 2.6
		w.wheel_friction_slip = 2.6
		w.wheel_roll_influence = 0.12
		w.use_as_steering = wn.begins_with("Wheel_F")
		w.use_as_traction = true
		add_child(w)
		if mesh:
			mesh.owner = null
			mesh.reparent(w, false)
			mesh.position = Vector3.ZERO

## The GLB with its Paint material swapped for a clear-coated colour (taxi and patrol keep their livery).
static func model(t: String, paint: Color) -> Node3D:
	var scn: Node3D = load("res://assets/cars/%s.glb" % t).instantiate()
	for mi in scn.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(s)
			if mat and mat.resource_name == "Paint" and t != "taxi" and t != "patrol":
				var c := StandardMaterial3D.new()
				c.albedo_color = paint
				c.metallic = 0.5
				c.roughness = 0.3
				c.clearcoat_enabled = true
				c.clearcoat = 1.0
				c.clearcoat_roughness = 0.08
				m.set_surface_override_material(s, c)
	return scn

func _physics_process(dt: float) -> void:
	# crash damage from sudden changes of velocity
	var dv := (linear_velocity - _prev_v).length()
	_prev_v = linear_velocity
	if dv > 7.0 and not wrecked:
		hurt((dv - 7.0) * 5.0)
	if wrecked:
		engine_force = 0.0
		brake = mass * 0.05
		return
	var thr := 0.0
	var brk := 0.0
	var st := 0.0
	var hand := false
	if driven:
		thr = Input.get_action_strength("forward") - Input.get_action_strength("back")
		st = Input.get_action_strength("left") - Input.get_action_strength("right")
		hand = Input.is_action_pressed("jump")
	elif ai:
		var local := global_basis.inverse() * (ai_target - global_position)
		var ang := atan2(local.x, local.z)
		var d := local.length()
		st = clampf(ang * 2.0, -1.0, 1.0)
		thr = 1.0 if d > 30.0 else clampf(d / 30.0, 0.0, 1.0) * 0.6
		if absf(ang) > 2.0 and d < 40.0:
			thr = -1.0
			st = -st
		# unstick: back up for a moment when blocked
		_stuck = _stuck + dt if linear_velocity.length() < 1.0 and d > 20.0 else 0.0
		if _stuck > 2.0:
			_rev = 1.5
			_stuck = 0.0
		if _rev > 0.0:
			_rev -= dt
			thr = -1.0
			st = -st
	var fwd_speed := linear_velocity.dot(global_basis.z)
	# reverse only once (nearly) stopped; otherwise "back" brakes
	if thr < 0 and fwd_speed > 1.0:
		brk = -thr * spec.mass * 0.012
		thr = 0
	elif thr > 0 and fwd_speed < -1.0:
		brk = thr * spec.mass * 0.012
		thr = 0
	# per-wheel force (all four wheels drive), fading out towards top speed; reverse is slow
	var vmax: float = spec.vmax * (0.25 if thr < 0 else 1.0)
	engine_force = thr * spec.mass * spec.accel / 4.0 * clampf(1.0 - absf(fwd_speed) / vmax, 0.0, 1.0)
	apply_central_force(-linear_velocity * linear_velocity.length() * 0.42) # air drag
	var lim: float = spec.steer * (1.0 - 0.6 * clampf(absf(fwd_speed) / 40.0, 0, 1))
	_steer = move_toward(_steer, st * lim, dt * 2.5)
	steering = _steer
	brake = brk + (spec.mass * 0.02 if hand else 0.0) + (0.0 if driven or ai else spec.mass * 0.01)
	if _bar:
		_t += dt
		var on := fmod(_t, 0.5) < 0.25
		_bar[0].light_energy = 5.0 if on and siren else 0.0
		_bar[1].light_energy = 5.0 if not on and siren else 0.0
	for w in get_children():
		if w is VehicleWheel3D and hand and w.name.begins_with("Wheel_R"):
			w.wheel_friction_slip = 1.1
		elif w is VehicleWheel3D:
			w.wheel_friction_slip = 2.6

func speed_kmh() -> float:
	return linear_velocity.length() * 3.6
