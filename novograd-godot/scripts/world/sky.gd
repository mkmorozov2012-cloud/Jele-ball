class_name SkyRig
extends Node3D
## Sun, physical sky, fog and the post effects (SDFGI, SSAO, SSIL, SSR, volumetric fog, glow).
## `time` is the hour of day (0..24); a full day lasts DAY_SECONDS.

const DAY_SECONDS := 24.0 * 60.0
var time := 15.0
var running := true
var sun := DirectionalLight3D.new()
var env := Environment.new()
var sky_mat := PhysicalSkyMaterial.new()
var cities: Array[City] = []
var amb_override := -1.0

func _ready() -> void:
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky_mat.ground_color = Color(0.25, 0.24, 0.22)
	sky_mat.turbidity = 6.0
	sky_mat.mie_coefficient = 0.006
	sky_mat.energy_multiplier = 3.0
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.2
	env.ssil_enabled = true
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.sdfgi_enabled = false # black shadows on the software renderer; to be offered as an 'ultra' option
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.4
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 250.0
	env.fog_depth_end = 5000.0
	env.fog_aerial_perspective = 0.85
	env.fog_sky_affect = 0.2
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0025
	env.volumetric_fog_length = 160.0
	env.volumetric_fog_anisotropy = 0.6
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 260.0
	sun.light_angular_distance = 0.5
	sun.shadow_blur = 1.2
	add_child(sun)
	_apply()

func _process(dt: float) -> void:
	if running:
		time = fmod(time + dt * 24.0 / DAY_SECONDS, 24.0)
	_apply()

func _apply() -> void:
	# sun path: rises at 6, sets at 20, slightly tilted to the south
	var a := (time - 6.0) / 14.0 * PI
	var elev := sin(a) * 62.0
	sun.rotation_degrees = Vector3(-elev, 200.0 - (time - 6.0) * 9.0, 0)
	var day := clampf((elev + 4.0) / 14.0, 0.0, 1.0)
	# below the horizon the same light becomes a dim bluish moon from the opposite side
	if elev > -3.0:
		sun.light_energy = day * 1.6
		sun.light_color = Color(1.0, 0.82, 0.62).lerp(Color(1.0, 0.97, 0.92), clampf(elev / 30.0, 0.0, 1.0))
	else:
		sun.rotation_degrees = Vector3(-35, 40, 0)
		sun.light_energy = 0.12
		sun.light_color = Color(0.6, 0.7, 1.0)
	env.background_energy_multiplier = lerpf(0.05, 1.0, day)
	env.ambient_light_energy = lerpf(0.6, 1.0, day) if amb_override < 0 else amb_override
	env.ambient_light_color = Color(0.25, 0.3, 0.45)
	env.ambient_light_sky_contribution = lerpf(0.4, 1.0, day)
	var night := 1.0 - clampf((elev + 6.0) / 12.0, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("night", night)
	env.fog_light_color = Color(0.55, 0.62, 0.72).lerp(Color(0.05, 0.06, 0.09), night)
	for city in cities:
		if city.mats.has("lamp_lens"):
			city.mats.lamp_lens.emission_energy_multiplier = night * 8.0
	_lamp_pool(night)

# Real lights only for the street lamps nearest to the camera (a fixed pool, moved every 0.5 s).
var _pool: Array[SpotLight3D] = []
var _pool_t := 0.0
func _lamp_pool(night: float) -> void:
	if cities.is_empty():
		return
	if _pool.is_empty():
		for i in 32:
			var l := SpotLight3D.new()
			l.light_color = Color(1.0, 0.8, 0.55)
			l.spot_range = 16.0
			l.spot_angle = 62.0
			l.spot_attenuation = 0.8
			l.rotation_degrees = Vector3(-90, 0, 0)
			l.shadow_enabled = i < 6
			add_child(l)
			_pool.append(l)
	for l in _pool:
		l.visible = night > 0.05
		l.light_energy = night * 9.0
	_pool_t -= get_process_delta_time()
	var cam := get_viewport().get_camera_3d()
	if _pool_t > 0 or not cam or night <= 0.05:
		return
	_pool_t = 0.5
	var c := cam.global_position
	var pts: Array[Vector3] = []
	for city in cities:
		for q in city.lamp_points:
			if absf(q.x - c.x) < 140.0 and absf(q.z - c.z) < 140.0:
				pts.append(q)
	pts.sort_custom(func(a, b): return a.distance_squared_to(c) < b.distance_squared_to(c))
	for i in mini(_pool.size(), pts.size()):
		_pool[i].global_position = pts[i] - Vector3(0, 0.15, 0)
