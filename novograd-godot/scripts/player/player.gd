class_name Player
extends CharacterBody3D
## On-foot hero: WASD relative to the camera, Shift run, Space jump. Model faces the movement direction.

const WALK := 2.4
const RUN := 6.5
const JUMP := 4.6
const GRAVITY := 9.81

var model: Node3D
var anim: AnimationPlayer
var facing := 0.0
var view_yaw := 0.0          # camera yaw, set by the camera rig
var vehicle = null           # Car or Aircraft
var health := 100.0

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50)
	model = Character.create({"Jacket": Color(0.08, 0.08, 0.09), "Shirt": Color(0.85, 0.85, 0.85), "Pants": Color(0.12, 0.16, 0.28)}, "M1")
	add_child(model)
	anim = Character.anim_player(model)
	for n in ["Walk", "Run", "Idle", "Crouch", "Sit"]:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	anim.play("Idle")

func _physics_process(dt: float) -> void:
	if vehicle:
		return
	var inp := Input.get_vector("left", "right", "forward", "back")
	var fwd := Vector3(-sin(view_yaw), 0, -cos(view_yaw))
	var right := Vector3(cos(view_yaw), 0, -sin(view_yaw))
	var dir := fwd * -inp.y + right * inp.x
	var running := Input.is_action_pressed("run")
	var target := dir * (RUN if running else WALK)
	var k := 10.0 if is_on_floor() else 2.0
	velocity.x = lerpf(velocity.x, target.x, minf(1.0, dt * k))
	velocity.z = lerpf(velocity.z, target.z, minf(1.0, dt * k))
	if is_on_floor():
		if Input.is_action_just_pressed("jump"):
			velocity.y = JUMP
	else:
		velocity.y -= GRAVITY * dt
	# step up kerbs: nudge up when walking into a low ledge
	if is_on_wall() and is_on_floor() and dir.length() > 0.1:
		velocity.y = maxf(velocity.y, 1.6)
	move_and_slide()
	if dir.length() > 0.1:
		facing = lerp_angle(facing, atan2(dir.x, dir.z), minf(1.0, dt * 12.0))
	model.rotation.y = facing
	var sp := Vector2(velocity.x, velocity.z).length()
	if not is_on_floor() and velocity.y > 0.5:
		_play("Jump", 1.0)
	elif sp > 4.0:
		_play("Run", sp / 6.0)
	elif sp > 0.4:
		_play("Walk", sp / 1.6)
	else:
		_play("Idle", 1.0)

func _play(n: String, speed: float) -> void:
	if anim.current_animation != n:
		anim.play(n, 0.2)
	anim.speed_scale = speed

func set_driving(car) -> void:
	vehicle = car
	visible = car == null
	for c in get_children():
		if c is CollisionShape3D:
			c.disabled = car != null
