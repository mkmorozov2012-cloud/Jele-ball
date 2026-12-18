class_name Combat
extends Node3D
## Player weapons: 1 pistol, 2 SMG, 3 rifle, Q holster. RMB aim, LMB fire, R reload.
## Hits pedestrians (capsule test), police officers and anything solid (sparks).

const SPECS := {
	"pistol": {"name": "Пистолет", "dmg": 34.0, "rate": 0.28, "mag": 12, "spread": 0.008, "snd": "pistol", "price": 0},
	"smg": {"name": "Пистолет-пулемёт", "dmg": 16.0, "rate": 0.08, "mag": 30, "spread": 0.03, "snd": "smg", "price": 2500},
	"rifle": {"name": "Винтовка", "dmg": 45.0, "rate": 0.14, "mag": 30, "spread": 0.012, "snd": "rifle", "price": 6000},
}
var main: Node
var owned := {"pistol": {"mag": 12, "reserve": 60}}
var current := "pistol"
var armed := true
var _cool := 0.0
var _reload := 0.0
var _flash := OmniLight3D.new()
var _tracer_mat := StandardMaterial3D.new()

signal shot_fired(at: Vector3)

func _ready() -> void:
	_flash.light_color = Color(1.0, 0.75, 0.4)
	_flash.omni_range = 6.0
	_flash.light_energy = 0.0
	add_child(_flash)
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(4.0, 3.2, 1.8)

func ammo_text() -> String:
	if not armed:
		return "Кулаки"
	var w: Dictionary = owned[current]
	return "%s  %d / %d" % [SPECS[current].name, w.mag, w.reserve] + ("  (перезарядка)" if _reload > 0 else "")

func give(w: String, ammo: int) -> void:
	if not owned.has(w):
		owned[w] = {"mag": 0, "reserve": 0}
	owned[w].reserve += ammo
	current = w
	armed = true

func aiming() -> bool:
	return armed and not main.player.vehicle and Input.is_action_pressed("aim")

func _process(dt: float) -> void:
	_cool -= dt
	_flash.light_energy = maxf(0.0, _flash.light_energy - dt * 120.0)
	var pl: Player = main.player
	if pl.vehicle or pl.health <= 0.0:
		return
	for k in [["w1", "pistol"], ["w2", "smg"], ["w3", "rifle"]]:
		if Input.is_action_just_pressed(k[0]) and owned.has(k[1]):
			current = k[1]
			armed = true
			_reload = 0.0
	if Input.is_action_just_pressed("w0"):
		armed = false
	if not armed:
		return
	var w: Dictionary = owned[current]
	if _reload > 0.0:
		_reload -= dt
		if _reload <= 0.0:
			var take: int = mini(SPECS[current].mag - w.mag, w.reserve)
			w.mag += take
			w.reserve -= take
		return
	if Input.is_action_just_pressed("reload") and w.mag < SPECS[current].mag and w.reserve > 0:
		_reload = 1.4
		return
	if Input.is_action_pressed("aim") or Input.is_action_pressed("fire"):
		pl.facing = main.rig.yaw + PI
	if Input.is_action_pressed("fire") and _cool <= 0.0 and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or main.args.has("test")):
		if w.mag <= 0:
			if w.reserve > 0:
				_reload = 1.4
			return
		w.mag -= 1
		_cool = SPECS[current].rate
		_fire()

func _fire() -> void:
	var spec: Dictionary = SPECS[current]
	var cam: Camera3D = main.rig.cam
	var pl: Player = main.player
	var muzzle := pl.global_position + Vector3(0, 1.4, 0) + Vector3(-sin(main.rig.yaw), 0, -cos(main.rig.yaw)) * 0.6
	var spread: float = spec.spread * (0.4 if aiming() else 1.0)
	var dir := (-cam.global_basis.z + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
	var from := cam.global_position
	var to := from + dir * 400.0
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [pl.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = hit.position if hit else to
	var ped: Crowd.Ped = main.crowd.ray_hit(from, end)
	var beast: Wildlife.Animal = main.wildlife.ray_hit(from, end)
	if beast and not ped:
		end = beast.root.global_position + Vector3(0, Wildlife.SPECIES[beast.kind].h, 0)
		main.wildlife.hurt(beast, spec.dmg)
	elif ped:
		end = ped.root.global_position + Vector3(0, 1.1, 0)
		main.crowd.knock(ped, dir * 0.4)
		main.on_crime("murder", end)
	elif hit:
		var col: Object = hit.collider
		if col and col.has_method("hurt"):
			col.hurt(spec.dmg, pl.global_position)
		_spark(hit.position, hit.normal)
	_flash.global_position = muzzle
	_flash.light_energy = 6.0
	_tracer(muzzle, end)
	main.sfx.play(spec.snd, muzzle)
	main.crowd.alarm(muzzle, 60.0)
	main.wildlife.alarm(muzzle, 120.0)
	if Terrain.state_index(muzzle.x) == 1 or main.crowd.peds.size() > 0 and main.crowd.peds.any(func(pe): return pe.root.global_position.distance_to(muzzle) < 60.0):
		main.on_crime("shots", muzzle)
	shot_fired.emit(muzzle)

func _tracer(a: Vector3, b: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.012
	cm.bottom_radius = 0.012
	cm.height = a.distance_to(b)
	cm.radial_segments = 4
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _tracer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = (a + b) / 2
	if a.distance_to(b) > 0.01:
		mi.global_basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	get_tree().create_timer(0.05).timeout.connect(mi.queue_free)

func _spark(at: Vector3, n: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.8, 0.5)
	l.omni_range = 2.0
	l.light_energy = 3.0
	add_child(l)
	l.global_position = at + n * 0.1
	get_tree().create_timer(0.06).timeout.connect(l.queue_free)
	main.sfx.play("impact", at, -8.0)
