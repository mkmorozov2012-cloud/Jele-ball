class_name Cop
extends CharacterBody3D
## Police officer on foot: runs to the player, shoots when in range with line of sight.

var main: Node
var hp := 60.0
var dead := false
var model: Node3D
var anim: AnimationPlayer
var _cool := 1.0
var _los := false
var _los_t := 0.0

func setup(m: Node) -> void:
	main = m
	set_meta("cop", true)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	floor_snap_length = 0.35
	model = Character.create({"Jacket": Color(0.06, 0.1, 0.22), "Shirt": Color(0.15, 0.22, 0.4), "Pants": Color(0.05, 0.07, 0.14), "Shoes": Color(0.02, 0.02, 0.02)}, ["M1", "M2", "M3", "F1"][randi() % 4])
	add_child(model)
	anim = Character.anim_player(model)
	for n in ["Walk", "Run", "Idle"]:
		anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	anim.play("Run")

func hurt(dmg: float, _from: Vector3) -> void:
	if dead:
		return
	hp -= dmg
	if hp <= 0.0:
		dead = true
		anim.stop()
		for c in get_children():
			if c is CollisionShape3D:
				c.disabled = true
		var tw := create_tween()
		tw.tween_property(model, "rotation:x", -PI / 2, 0.35)
		tw.parallel().tween_property(model, "position:y", 0.25, 0.35)
		main.on_crime("cop_killed", global_position)
		get_tree().create_timer(25.0).timeout.connect(queue_free)

func _physics_process(dt: float) -> void:
	if dead:
		return
	var pl: Player = main.player
	var tgt: Vector3 = pl.vehicle.global_position if pl.vehicle else pl.global_position
	var to := tgt - global_position
	to.y = 0
	var d := to.length()
	_los_t -= dt
	if _los_t <= 0.0:
		_los_t = 0.3
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.5, 0), tgt + Vector3(0, 1.0, 0))
		q.exclude = [get_rid(), pl.get_rid()]
		if pl.vehicle:
			q.exclude.append(pl.vehicle.get_rid())
		_los = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	var face := atan2(to.x, to.z)
	model.rotation.y = lerp_angle(model.rotation.y, face, minf(1.0, dt * 10.0))
	var want := Vector3.ZERO
	if d > 12.0 or not _los:
		want = to / maxf(d, 0.01) * 4.6
		if anim.current_animation != "Run":
			anim.play("Run", 0.2)
	else:
		if anim.current_animation != "Idle":
			anim.play("Idle", 0.2)
		_cool -= dt
		if _cool <= 0.0 and main.police.stars > 0 and pl.health > 0.0:
			_cool = randf_range(0.8, 1.3)
			_shoot(tgt, d)
	if d < 1.4:
		want = Vector3.ZERO
	velocity.x = want.x
	velocity.z = want.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * dt
	if is_on_wall() and is_on_floor() and want.length() > 0.1:
		velocity.y = 1.6
	move_and_slide()

func _shoot(tgt: Vector3, d: float) -> void:
	var pl: Player = main.player
	var muzzle := global_position + Vector3(0, 1.4, 0)
	var chance := clampf(0.6 - d * 0.012, 0.15, 0.6)
	if pl.vehicle and pl.vehicle.linear_velocity.length() > 8.0:
		chance *= 0.4
	var hit := randf() < chance
	var end := tgt + Vector3(0, 1.0, 0) + (Vector3.ZERO if hit else Vector3(randf_range(-2, 2), randf_range(-0.5, 1.5), randf_range(-2, 2)))
	main.combat._tracer(muzzle, end)
	main.sfx.play("pistol", muzzle, -3.0)
	if hit:
		pl.hurt(7.0 * (0.5 if pl.vehicle else 1.0))
