class_name CameraRig
extends Node3D
## Third-person orbit camera with wall avoidance (SpringArm3D). Behind the car when driving.

const SENS := 0.0025
var yaw := 0.0
var pitch := -0.2
var target: Node3D
var arm := SpringArm3D.new()
var cam := Camera3D.new()
var idle := 0.0

func _ready() -> void:
	arm.spring_length = 4.2
	arm.margin = 0.3
	add_child(arm)
	arm.add_child(cam)
	cam.fov = 62
	cam.far = 5000
	cam.current = true

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * SENS
		pitch = clampf(pitch - e.relative.y * SENS, -1.2, 0.9)
		idle = 0.0

func _process(dt: float) -> void:
	if not target:
		return
	idle += dt
	var car := target as Car
	var air := target as Aircraft
	var want := 4.2
	var h := 1.6
	if air:
		want = 14.0 + air.spec.L * 0.4
		h = 3.0
		arm.collision_mask = 1
		if idle > 1.2 and air.velocity.length() > 2.0:
			yaw = lerp_angle(yaw, air.yaw, minf(1.0, dt * 2.0))
			pitch = lerpf(pitch, -0.15, minf(1.0, dt * 2.0))
		cam.fov = lerpf(cam.fov, 62 + clampf(air.velocity.length() / 80.0, 0, 1) * 12, minf(1.0, dt * 3))
	elif car:
		want = 5.5 + car.spec.L * 0.6
		h = car.spec.H + 0.5
		arm.collision_mask = 1
		# swing back behind the car when the mouse is idle
		var v := car.linear_velocity
		if idle > 1.2 and v.length() > 3.0:
			var behind := atan2(-car.global_basis.z.x, -car.global_basis.z.z) + PI
			if v.dot(car.global_basis.z) < 0:
				behind += PI
			yaw = lerp_angle(yaw, behind, minf(1.0, dt * 2.5))
			pitch = lerpf(pitch, -0.18, minf(1.0, dt * 2.0))
		cam.fov = lerpf(cam.fov, 62 + clampf(v.length() / 40.0, 0, 1) * 14, minf(1.0, dt * 3))
	else:
		cam.fov = lerpf(cam.fov, 62, minf(1.0, dt * 3))
	global_position = global_position.lerp(target.global_position + Vector3(0, h, 0), minf(1.0, dt * 18.0))
	rotation = Vector3(pitch, yaw, 0)
	arm.spring_length = lerpf(arm.spring_length, want, minf(1.0, dt * 4.0))
	if not car and not air: # over-the-shoulder offset
		arm.position = Vector3(0.45, 0, 0)
	else:
		arm.position = Vector3.ZERO
