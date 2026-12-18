class_name Crowd
extends Node3D
## Pedestrians around the player: walk around their block on the sidewalk, cross at zebras when the
## light lets them, stop to idle, flee from danger (alarm) and get knocked down by cars.

const MAX_PEDS := 80
const R_SPAWN := 110.0
const R_KILL := 150.0
const IN := 1.8           # walking line inside the kerb
const SIGNS := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]

class Ped:
	var root: Node3D
	var anim: AnimationPlayer
	var town: City
	var b := 0           # block index
	var k := 0           # corner we walk towards
	var dir := 1
	var mode := "walk"   # walk, wait, cross, idle, flee, down
	var t := 0.0
	var target := Vector3.ZERO
	var speed := 1.4
	var flee_from := Vector3.ZERO
	var cross_axis := 0

var towns: Array[City] = []
var player: Player
var traffic: Traffic
var peds: Array[Ped] = []
var rng := RandomNumberGenerator.new()
var _shirts := [Color("#c0392b"), Color("#2980b9"), Color("#ecf0f1"), Color("#16a085"), Color("#f39c12"), Color("#8e44ad"), Color("#2c3e50"), Color("#d35400"), Color("#7f8c8d")]
var _pants := [Color("#1c2833"), Color("#34495e"), Color("#5d4037"), Color("#212121"), Color("#3e5c76"), Color("#bfa77a")]
var _skin := [Color("#f1c27d"), Color("#e0ac69"), Color("#c68642"), Color("#8d5524"), Color("#ffdbac")]

func setup(t: Array[City], p: Player, tr: Traffic) -> void:
	towns = t
	player = p
	traffic = tr
	rng.seed = 8

func _corner(town: City, b: int, k: int) -> Vector3:
	var bl: Dictionary = town.blocks[b]
	var s: Vector2 = SIGNS[k]
	var x: float = bl.x1 - IN if s.x > 0 else bl.x0 + IN
	var z: float = bl.z1 - IN if s.y > 0 else bl.z0 + IN
	return Vector3(x, City.CURB, z)

func _spawn() -> void:
	var p: Vector3 = _focus()
	var town: City = null
	for t in towns:
		if absf(p.x - t.origin.x) < t.half + 100 and absf(p.z - t.origin.z) < t.half + 100:
			town = t
	if not town:
		return
	var ang := rng.randf() * TAU
	var q: Vector3 = p + Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(25.0, R_SPAWN)
	var b := town.block_at(q)
	if b < 0:
		return
	var pe := Ped.new()
	pe.town = town
	pe.b = b
	pe.k = rng.randi() % 4
	pe.dir = 1 if rng.randf() < 0.5 else -1
	var a := _corner(town, b, (pe.k - pe.dir + 4) % 4)
	var c := _corner(town, b, pe.k)
	var pos := a.lerp(c, rng.randf())
	if pos.distance_to(p) < 22.0:
		return
	var body: String = Character.BODIES[rng.randi() % Character.BODIES.size()]
	var female := body.begins_with("F")
	pe.root = Character.create({"Skin": _skin[rng.randi() % _skin.size()], "Shirt": _shirts[rng.randi() % _shirts.size()],
		"Jacket": _shirts[rng.randi() % _shirts.size()] if rng.randf() < 0.5 else _pants[rng.randi() % _pants.size()],
		"Pants": _pants[rng.randi() % _pants.size()], "Hair": Color(0.05, 0.04, 0.03).lerp(Color(0.6, 0.45, 0.25), rng.randf())},
		body, female and rng.randf() < 0.8)
	add_child(pe.root)
	pe.root.global_position = pos
	pe.anim = Character.anim_player(pe.root)
	for n in ["Walk", "Run", "Idle"]:
		pe.anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	pe.anim.play("Walk")
	pe.anim.seek(rng.randf() * 1.0)
	pe.speed = rng.randf_range(1.2, 1.6)
	pe.target = c
	peds.append(pe)

signal hit_by_car(at: Vector3)
signal killed(at: Vector3)

## Knock a pedestrian down (shot or run over); it lies there and despawns later.
func knock(pe: Ped, push := Vector3.ZERO) -> void:
	if pe.mode == "down":
		return
	pe.mode = "down"
	pe.t = 0.0
	pe.anim.stop()
	pe.root.global_position += push
	var tw := create_tween()
	tw.tween_property(pe.root, "rotation:x", -PI / 2, 0.35)
	tw.parallel().tween_property(pe.root, "position:y", pe.root.position.y + 0.25, 0.35)
	alarm(pe.root.global_position, 40.0)
	killed.emit(pe.root.global_position)

## First standing pedestrian hit by the segment a->b (capsule test).
func ray_hit(a: Vector3, b: Vector3) -> Ped:
	var best: Ped = null
	var bd := 1e9
	for pe in peds:
		if pe.mode == "down":
			continue
		var p := pe.root.global_position
		var cp := Geometry3D.get_closest_points_between_segments(a, b, p + Vector3(0, 0.3, 0), p + Vector3(0, 1.6, 0))
		if cp[0].distance_to(cp[1]) < 0.38:
			var d := a.distance_to(cp[0])
			if d < bd:
				bd = d
				best = pe
	return best

func _focus() -> Vector3:
	return player.vehicle.global_position if player.vehicle else player.global_position

## Everyone within r of `at` runs away (gunshots, crashes, explosions).
func alarm(at: Vector3, r: float) -> void:
	for pe in peds:
		if pe.mode != "down" and pe.root.global_position.distance_to(at) < r:
			pe.mode = "flee"
			pe.t = rng.randf_range(5.0, 9.0)
			pe.flee_from = at

func _process(dt: float) -> void:
	if not player:
		return
	var p: Vector3 = _focus()
	for k in 2:
		if peds.size() < MAX_PEDS:
			_spawn()
	var car_v: Vector3 = player.vehicle.linear_velocity if player.vehicle else Vector3.ZERO
	var i := 0
	while i < peds.size():
		var pe := peds[i]
		var pos := pe.root.global_position
		if pos.distance_to(p) > R_KILL or (pe.mode == "down" and pe.t < -25.0):
			pe.root.queue_free()
			peds.remove_at(i)
			continue
		# run over by the player's car
		if player.vehicle and pe.mode != "down" and car_v.length() > 4.0 and Vector2(pos.x - p.x, pos.z - p.z).length() < 2.0:
			knock(pe, car_v.normalized() * 2.0)
			hit_by_car.emit(pos)
		_step(pe, pos, dt)
		i += 1

func _step(pe: Ped, pos: Vector3, dt: float) -> void:
	pe.t -= dt
	match pe.mode:
		"down":
			return
		"idle":
			_play(pe, "Idle", 1.0)
			if pe.t <= 0:
				pe.mode = "walk"
			return
		"wait":
			_play(pe, "Idle", 1.0)
			if traffic.light(pe.cross_axis) == 2 and fmod(traffic.clock, Traffic.CYCLE / 2) < 7.0:
				pe.mode = "cross"
			return
		"flee":
			var away := pos - pe.flee_from
			away.y = 0
			if away.length() < 0.1:
				away = Vector3(1, 0, 0)
			_move(pe, pos, pos + away.normalized() * 10.0, 5.0, dt)
			_play(pe, "Run", 1.0)
			if pe.t <= 0:
				_reattach(pe)
			return
	var sp := pe.speed
	if pe.mode == "cross":
		sp *= 1.3
	if _move(pe, pos, pe.target, sp, dt):
		_arrived(pe)
	_play(pe, "Walk", sp / 1.6)

## Returns true when the target is reached.
func _move(pe: Ped, pos: Vector3, to: Vector3, sp: float, dt: float) -> bool:
	var d := to - pos
	d.y = 0
	var l := d.length()
	if l < 0.05:
		return true
	var stepv := minf(l, sp * dt)
	pos += d / l * stepv
	var floor_y := City.CURB if pe.town.block_at(pos) >= 0 and _on_walk(pe.town, pos) else 0.0
	pos.y = lerpf(pos.y, floor_y, minf(1.0, dt * 12.0))
	pe.root.global_position = pos
	pe.root.rotation.y = lerp_angle(pe.root.rotation.y, atan2(d.x, d.z), minf(1.0, dt * 8.0))
	return stepv >= l - 0.01

func _on_walk(town: City, pos: Vector3) -> bool:
	var bl: Dictionary = town.blocks[town.block_at(pos)]
	return pos.x > bl.x0 and pos.x < bl.x1 and pos.z > bl.z0 and pos.z < bl.z1

func _arrived(pe: Ped) -> void:
	if pe.mode == "cross":
		pe.mode = "walk"
		pe.b = pe.town.block_at(pe.target)
		pe.k = _nearest_corner(pe)
	var r := rng.randf()
	if r < 0.08:
		pe.mode = "idle"
		pe.t = rng.randf_range(3.0, 12.0)
	elif r < 0.33:
		# cross the road at the zebra next to this corner
		var s: Vector2 = SIGNS[pe.k]
		var along_x := rng.randf() < 0.5
		var jump := City.ROAD + 2.0 * IN
		var to := pe.target + (Vector3(s.x * jump, 0, 0) if along_x else Vector3(0, 0, s.y * jump))
		var nb := pe.town.block_at(to)
		if nb >= 0:
			pe.mode = "wait"
			pe.cross_axis = 0 if along_x else 1
			pe.target = to
			return
	pe.k = (pe.k + pe.dir + 4) % 4
	pe.target = _corner(pe.town, pe.b, pe.k)

func _nearest_corner(pe: Ped) -> int:
	var best := 0
	var bd := 1e9
	for k in 4:
		var d := _corner(pe.town, pe.b, k).distance_to(pe.root.global_position)
		if d < bd:
			bd = d
			best = k
	return best

func _reattach(pe: Ped) -> void:
	var b := pe.town.block_at(pe.root.global_position)
	if b < 0:
		pe.t = -100.0   # left town: let it despawn
		pe.mode = "down"
		pe.root.visible = false
		return
	pe.b = b
	pe.k = _nearest_corner(pe)
	pe.target = _corner(pe.town, b, pe.k)
	pe.mode = "walk"

func _play(pe: Ped, n: String, speed: float) -> void:
	if pe.anim.current_animation != n:
		pe.anim.play(n, 0.25)
	pe.anim.speed_scale = speed
