class_name Wildlife
extends Node3D
## Animals in the forests and the snow: graze, wander, flee from people and cars; wolves and bears
## attack someone on foot who comes too close. Hunting pays (trophy money). Legs swing procedurally.

const SPECIES := {
	"deer": {"walk": 1.6, "run": 11.0, "hp": 40.0, "r": 0.35, "h": 0.85, "pay": 150, "angry": false},
	"moose": {"walk": 1.4, "run": 9.0, "hp": 120.0, "r": 0.55, "h": 1.35, "pay": 300, "angry": false},
	"bear": {"walk": 1.3, "run": 8.5, "hp": 160.0, "r": 0.6, "h": 0.7, "pay": 400, "angry": true},
	"wolf": {"walk": 1.8, "run": 10.0, "hp": 50.0, "r": 0.3, "h": 0.55, "pay": 100, "angry": true},
	"fox": {"walk": 1.4, "run": 8.0, "hp": 20.0, "r": 0.18, "h": 0.32, "pay": 60, "angry": false},
	"boar": {"walk": 1.2, "run": 7.0, "hp": 70.0, "r": 0.35, "h": 0.5, "pay": 120, "angry": false},
}
const MAX := 26

class Animal:
	var kind: String
	var root: Node3D
	var legs: Array[Node3D] = []
	var head: Node3D
	var tail: Node3D
	var yaw := 0.0
	var mode := "graze"    # graze, walk, flee, attack, dead
	var t := 0.0
	var phase := 0.0
	var speed := 0.0
	var hp := 50.0
	var from := Vector3.ZERO
	var bite := 0.0

var main: Node
var animals: Array[Animal] = []
var rng := RandomNumberGenerator.new()
var _scenes := {}

func setup(m: Node) -> void:
	main = m
	rng.seed = 21
	for k in SPECIES:
		_scenes[k] = load("res://assets/animals/%s.glb" % k)

func _focus() -> Vector3:
	var pl: Player = main.player
	return pl.vehicle.global_position if pl.vehicle else pl.global_position

func _spawn(p: Vector3) -> void:
	var st := Terrain.state_index(p.x)
	if st == 1:
		return
	var ang := rng.randf() * TAU
	var q := p + Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(45.0, 170.0)
	var terr: Terrain = main.terrain
	if Terrain.state_index(q.x) == 1 or terr._flat_mask(q.x, q.z) > 0.05:
		return
	var h := terr.height(q.x, q.z)
	if h < 0.5 or h > 330.0:
		return
	var pool := ["deer", "deer", "deer", "boar", "boar", "fox", "fox", "wolf", "bear"] if st == 0 else ["moose", "moose", "deer", "fox", "wolf", "wolf", "bear"]
	var kind: String = pool[rng.randi() % pool.size()]
	# wolves come in packs
	var n := rng.randi_range(2, 4) if kind == "wolf" else (rng.randi_range(1, 3) if kind == "deer" else 1)
	for i in n:
		var a := Animal.new()
		a.kind = kind
		a.root = _scenes[kind].instantiate()
		add_child(a.root)
		for c in a.root.find_children("*", "Node3D", true, false):
			if c.name.begins_with("Leg_"):
				a.legs.append(c)
			elif c.name == "Head":
				a.head = c
			elif c.name == "Tail":
				a.tail = c
		var o := q + Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6))
		o.y = terr.height(o.x, o.z)
		a.root.global_position = o
		a.yaw = rng.randf() * TAU
		a.hp = SPECIES[kind].hp
		a.t = rng.randf_range(2, 8)
		animals.append(a)

## Nearest living animal hit by segment a->b (sphere around the body).
func ray_hit(a: Vector3, b: Vector3) -> Animal:
	var best: Animal = null
	var bd := 1e9
	for an in animals:
		if an.mode == "dead":
			continue
		var sp: Dictionary = SPECIES[an.kind]
		var c := an.root.global_position + Vector3(0, sp.h, 0)
		var cp := Geometry3D.get_closest_point_to_segment(c, a, b)
		if cp.distance_to(c) < sp.r * 1.4:
			var d := a.distance_to(cp)
			if d < bd:
				bd = d
				best = an
	return best

func hurt(an: Animal, dmg: float) -> void:
	an.hp -= dmg
	if an.hp <= 0.0 and an.mode != "dead":
		an.mode = "dead"
		an.t = 0.0
		var tw := create_tween()
		tw.tween_property(an.root, "rotation:z", PI / 2, 0.4)
		var pay: int = SPECIES[an.kind].pay
		main.game.money += pay
		main.hud.show_toast("Охотничий трофей: +$%d" % pay, 3)
	elif an.mode != "dead":
		an.mode = "attack" if SPECIES[an.kind].angry else "flee"
		an.from = main.player.global_position
		an.t = 10.0

func alarm(at: Vector3, r: float) -> void:
	for an in animals:
		if an.mode != "dead" and an.mode != "attack" and an.root.global_position.distance_to(at) < r:
			an.mode = "flee"
			an.from = at
			an.t = rng.randf_range(6, 10)

func _process(dt: float) -> void:
	if not main:
		return
	var p := _focus()
	for k in 4:
		if animals.size() < MAX:
			_spawn(p)
	var pl: Player = main.player
	var i := 0
	while i < animals.size():
		var an := animals[i]
		var pos := an.root.global_position
		var d := pos.distance_to(p)
		if d > 260.0 or (an.mode == "dead" and an.t > 60.0):
			an.root.queue_free()
			animals.remove_at(i)
			continue
		_think(an, pos, p, d, pl, dt)
		i += 1

func _think(an: Animal, pos: Vector3, p: Vector3, d: float, pl: Player, dt: float) -> void:
	var sp: Dictionary = SPECIES[an.kind]
	an.t -= dt
	if an.mode == "dead":
		an.t += 2.0 * dt
		return
	# run-over
	if pl.vehicle and d < sp.r + 2.0 and pl.vehicle.linear_velocity.length() > 5.0:
		hurt(an, 1000.0)
		return
	# react to the player
	if an.mode in ["graze", "walk"]:
		if sp.angry and not pl.vehicle and d < 18.0 and pl.health > 0.0:
			an.mode = "attack"
			an.t = 12.0
		elif d < (60.0 if pl.vehicle else 28.0):
			an.mode = "flee"
			an.from = p
			an.t = rng.randf_range(5, 9)
	var want_speed := 0.0
	var dir := Vector3(sin(an.yaw), 0, cos(an.yaw))
	match an.mode:
		"graze":
			if an.t <= 0.0:
				an.mode = "walk"
				an.t = rng.randf_range(3, 8)
				an.yaw += rng.randf_range(-1.5, 1.5)
		"walk":
			want_speed = sp.walk
			if an.t <= 0.0:
				an.mode = "graze"
				an.t = rng.randf_range(3, 10)
		"flee":
			var away := pos - an.from
			away.y = 0
			an.yaw = lerp_angle(an.yaw, atan2(away.x, away.z), minf(1.0, dt * 4.0))
			want_speed = sp.run
			if an.t <= 0.0:
				an.mode = "walk"
				an.t = 3.0
		"attack":
			var to := p - pos
			to.y = 0
			an.yaw = lerp_angle(an.yaw, atan2(to.x, to.z), minf(1.0, dt * 6.0))
			want_speed = sp.run if d > sp.r + 1.2 else 0.0
			an.bite -= dt
			if d < sp.r + 1.6 and an.bite <= 0.0 and not pl.vehicle:
				an.bite = 1.0
				pl.hurt(18.0 if an.kind == "bear" else 9.0)
			if an.t <= 0.0 or pl.vehicle or pl.health <= 0.0:
				an.mode = "walk"
				an.t = 4.0
	an.speed = move_toward(an.speed, want_speed, dt * 8.0)
	var np := pos + Vector3(sin(an.yaw), 0, cos(an.yaw)) * an.speed * dt
	var terr: Terrain = main.terrain
	np.y = terr.height(np.x, np.z)
	if np.y < 0.2 and pos.y >= 0.2:   # do not walk into water or onto the road
		an.yaw += PI * 0.5
		np = pos
	an.root.global_position = np
	an.root.rotation.y = an.yaw
	# procedural gait: diagonal pairs swing together, faster and wider when running
	an.phase += dt * (an.speed * 2.6 + (0.0 if an.speed > 0.1 else 0.0))
	var amp := clampf(an.speed / 4.0, 0.0, 1.0) * 0.55 + (0.12 if an.speed > 0.1 else 0.0)
	for k in an.legs.size():
		var leg := an.legs[k]
		var diag := 0.0 if leg.name in ["Leg_FL", "Leg_RR"] else PI
		leg.rotation.x = sin(an.phase + diag) * amp
	if an.head:
		an.head.rotation.x = lerpf(an.head.rotation.x, 0.6 if an.mode == "graze" else 0.0, minf(1.0, dt * 2.0))
	if an.tail:
		an.tail.rotation.y = sin(an.phase * 0.7 + 1.0) * 0.2
