class_name Hud
extends CanvasLayer
## Minimal HUD: district, clock, speed and a hint line.

var district := Label.new()
var clock := Label.new()
var speed := Label.new()
var hint := Label.new()
var toast := Label.new()
var _toast_t := 0.0

func _ready() -> void:
	for l in [district, clock, speed, hint, toast]:
		l.add_theme_color_override("font_color", Color.WHITE)
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		l.add_theme_constant_override("shadow_offset_x", 2)
		l.add_theme_constant_override("shadow_offset_y", 2)
		add_child(l)
	district.add_theme_font_size_override("font_size", 26)
	district.position = Vector2(40, 990)
	clock.add_theme_font_size_override("font_size", 30)
	clock.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	clock.position = Vector2(1760, 30)
	speed.add_theme_font_size_override("font_size", 44)
	speed.position = Vector2(1700, 960)
	hint.add_theme_font_size_override("font_size", 16)
	hint.position = Vector2(560, 1046)
	hint.text = "WASD движение · Shift бег · Space прыжок/ручник · F сесть/выйти из машины · Esc меню"
	toast.add_theme_font_size_override("font_size", 22)
	toast.position = Vector2(40, 40)

func show_toast(t: String, sec := 4.0) -> void:
	toast.text = t
	_toast_t = sec

func _process(dt: float) -> void:
	_toast_t -= dt
	toast.visible = _toast_t > 0
