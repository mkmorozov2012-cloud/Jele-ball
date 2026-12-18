class_name Hud
extends CanvasLayer
## HUD: district, clock, money, health, wanted stars, weapon/ammo, objective, prompts, toasts,
## big centre messages and a rotating minimap (top-down camera in a SubViewport) with a target blip.

var district := Label.new()
var clock := Label.new()
var speed := Label.new()
var hint := Label.new()
var toast := Label.new()
var money := Label.new()
var stars := Label.new()
var ammo := Label.new()
var objective := Label.new()
var prompt := Label.new()
var big := Label.new()
var health := ProgressBar.new()
var crosshair := Label.new()
var map_vp := SubViewport.new()
var map_cam := Camera3D.new()
var map_rect := TextureRect.new()
var blip := ColorRect.new()
var arrow := Label.new()
var _toast_t := 0.0
var _big_t := 0.0
const MAP_PX := 300
const MAP_M := 420.0

func _label(l: Label, size: int, pos: Vector2) -> void:
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_font_size_override("font_size", size)
	l.position = pos
	add_child(l)

func _ready() -> void:
	# minimap first so labels draw on top
	map_vp.size = Vector2i(MAP_PX, MAP_PX)
	map_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	map_vp.own_world_3d = false
	add_child(map_vp)
	map_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	map_cam.size = MAP_M
	map_cam.cull_mask = 0xFFFFF & ~2  # no grass / near trees on the minimap
	map_cam.far = 2000.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.15, 0.2)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.9, 0.9)
	env.ambient_light_energy = 1.2
	map_cam.environment = env
	map_vp.add_child(map_cam)
	var frame := Panel.new()
	frame.position = Vector2(34, 1080 - MAP_PX - 64)
	frame.size = Vector2(MAP_PX + 12, MAP_PX + 12)
	add_child(frame)
	map_rect.texture = map_vp.get_texture()
	map_rect.position = frame.position + Vector2(6, 6)
	map_rect.size = Vector2(MAP_PX, MAP_PX)
	add_child(map_rect)
	arrow.text = "▲"
	_label(arrow, 22, map_rect.position + Vector2(MAP_PX / 2 - 9, MAP_PX / 2 - 15))
	arrow.add_theme_color_override("font_color", Color(1, 1, 1))
	blip.color = Color(1, 0.85, 0.1)
	blip.size = Vector2(12, 12)
	blip.visible = false
	add_child(blip)
	_label(district, 24, Vector2(40, 1080 - 50))
	_label(clock, 30, Vector2(1740, 30))
	_label(money, 34, Vector2(1640, 70))
	money.add_theme_color_override("font_color", Color(0.55, 1.0, 0.55))
	_label(stars, 34, Vector2(1590, 116))
	stars.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	_label(ammo, 22, Vector2(1560, 165))
	_label(speed, 36, Vector2(1340, 990))
	_label(hint, 15, Vector2(420, 1052))
	hint.text = "WASD · Shift бег/газ · Space прыжок · F транспорт · E действие · ЛКМ огонь · ПКМ прицел · 1-3 оружие · R перезарядка · F5 сохранить · Esc мышь"
	_label(toast, 24, Vector2(40, 40))
	_label(objective, 24, Vector2(560, 40))
	objective.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4))
	_label(prompt, 26, Vector2(760, 820))
	_label(big, 72, Vector2(0, 420))
	big.size = Vector2(1920, 120)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(crosshair, 28, Vector2(952, 522))
	crosshair.text = "+"
	health.position = Vector2(46, 1080 - 58)
	health.size = Vector2(MAP_PX, 8)
	health.show_percentage = false
	health.max_value = 100
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.2, 0.85, 0.3)
	health.add_theme_stylebox_override("fill", sb)
	add_child(health)
	district.position = Vector2(46, 1080 - MAP_PX - 100)

func show_toast(t: String, sec := 4.0) -> void:
	toast.text = t
	_toast_t = sec

func show_big(t: String, sec := 3.0, col := Color.WHITE) -> void:
	big.text = t
	big.add_theme_color_override("font_color", col)
	_big_t = sec

## Minimap follows `at`, turns with the camera; `target` (or null) gets a blip clamped to the edge.
func update_map(at: Vector3, cam_yaw: float, target) -> void:
	map_cam.global_position = at + Vector3(0, 600, 0)
	map_cam.global_rotation = Vector3(-PI / 2, cam_yaw, 0)
	blip.visible = target != null
	if target != null:
		var rel: Vector3 = (target - at).rotated(Vector3.UP, -cam_yaw)
		var px := Vector2(rel.x, rel.z) / MAP_M * MAP_PX
		var lim := MAP_PX / 2.0 - 8.0
		if absf(px.x) > lim or absf(px.y) > lim:
			px *= lim / maxf(absf(px.x), absf(px.y))
		blip.position = map_rect.position + Vector2(MAP_PX / 2.0, MAP_PX / 2.0) + px - blip.size / 2

func _process(dt: float) -> void:
	_toast_t -= dt
	_big_t -= dt
	toast.visible = _toast_t > 0
	big.visible = _big_t > 0
