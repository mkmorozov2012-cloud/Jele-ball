class_name Game
extends Node3D
## Money, places you can use with E (casino, clubs, fishing, ski lift, gun shop, car dealer, bank),
## missions with markers, death / arrest / respawn and the save file.

const SAVE := "user://novograd_save.json"

var main: Node
var money := 500
var done := {}                 # mission id -> true
var places: Array = []         # {pos, kind, label, data}
var mission = null             # current mission dictionary
var step := 0
var timer := 0.0
var fish := 0
var _fishing := 0.0
var _robbing := 0.0
var _bank_cool := 0.0
var _dead_t := 0.0
var _escape_phase := 0
var markers := Node3D.new()

func setup(m: Node) -> void:
	main = m
	add_child(markers)
	var c: City = main.city
	_place(Vector3(0, City.CURB, 1056), "casino", "E — рулетка в казино ($100)")
	for t: City in main.towns:
		for cp in t.club_points:
			_place(cp[0], "club", "E — клуб «%s» ($50)" % cp[1], cp[1])
	_place(Vector3(3300, 0.4, 702), "fish", "E — рыбачить")
	_place(main.marks.lift_bottom, "lift", "E — подъёмник и лыжи ($30)")
	_place(Vector3(12, City.CURB, 60), "guns", "E — АММУНИЦИЯ: купить оружие / патроны")
	_place(Vector3(-3990, City.CURB, 60), "guns", "E — АММУНИЦИЯ: купить оружие / патроны")
	_place(Vector3(12, City.CURB, -40), "dealer", "E — АВТОСАЛОН: спорткар ($8000)")
	_place(c.bank_door, "bank", "Держи E — ограбить банк")
	for mi in MISSIONS.size():
		var ms: Dictionary = MISSIONS[mi]
		_place(ms.start, "mission", "E — миссия «%s»" % ms.name, mi)
	for p in places:
		_beacon(p)
	load_game()

func _place(pos: Vector3, kind: String, label: String, data = null) -> void:
	places.append({"pos": pos, "kind": kind, "label": label, "data": data})

func _beacon(p: Dictionary) -> void:
	var col: Color = {"mission": Color(1, 0.8, 0.1), "casino": Color(1, 0.6, 0.1), "club": Color(1, 0.2, 0.7), "fish": Color(0.3, 0.8, 1),
		"lift": Color(0.6, 0.9, 1), "guns": Color(1, 0.3, 0.2), "dealer": Color(0.3, 1, 0.5), "bank": Color(0.4, 1, 0.4)}.get(p.kind, Color.WHITE)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(col.r * 2.0, col.g * 2.0, col.b * 2.0, 0.35)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cm := CylinderMesh.new()
	cm.top_radius = 1.1
	cm.bottom_radius = 1.1
	cm.height = 1.6
	cm.cap_top = false
	cm.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = p.pos + Vector3(0, 0.8, 0)
	markers.add_child(mi)

# --------------------------------------------------------------------------------------------- missions
const MISSIONS := [
	{"id": "delivery", "name": "Срочная доставка", "start": Vector3(12, 0.15, 14), "reward": 3000, "time": 300.0,
		"steps": [{"text": "Доберитесь до центра Тихой долины на машине", "pos": Vector3(-4000, 0, 30), "r": 25.0, "need": "car"}]},
	{"id": "heli", "name": "Горный рейс", "start": Vector3(112, 0, -1040), "reward": 5000, "time": 420.0,
		"steps": [{"text": "Возьмите вертолёт на аэродроме и долетите до ски-курорта", "pos": Vector3(4000, 0, -620), "r": 45.0, "need": "heli"}]},
	{"id": "plane", "name": "Перегон самолёта", "start": Vector3(-470, 0, -1118), "reward": 7000, "time": 600.0,
		"steps": [{"text": "Перегоните самолёт и посадите на аэродроме Север", "pos": Vector3(4600, 0, 1450), "r": 80.0, "need": "plane_landed"}]},
	{"id": "escape", "name": "Уйти от погони", "start": Vector3(12, 0.15, -70), "reward": 4000, "time": 400.0,
		"steps": [{"text": "Получите 2 звезды розыска", "need": "stars2"}, {"text": "Оторвитесь от полиции", "need": "stars0"}]},
	{"id": "fishing", "name": "Улов для ресторана", "start": Vector3(3320, 0.1, 560), "reward": 1500, "time": 400.0,
		"steps": [{"text": "Поймайте 3 рыбы на причале", "need": "fish3"}]},
	{"id": "visit", "name": "Свидание в колонии", "start": Vector3(-3990, 0.15, -20), "reward": 2000, "time": 240.0,
		"steps": [{"text": "Доезжайте до ворот колонии", "pos": Vector3(-4000, 0, -1070), "r": 20.0, "need": "any"},
			{"text": "Вернитесь в центр городка", "pos": Vector3(-4000, 0, 30), "r": 25.0, "need": "any"}]},
	{"id": "heist", "name": "Большой куш", "start": Vector3(-30, 0.15, 80), "reward": 5000, "time": 600.0,
		"steps": [{"text": "Ограбьте Новоградский банк (держите E внутри)", "need": "robbed"}, {"text": "Уйдите от полиции", "need": "stars0"}]},
	{"id": "ski", "name": "Спуск с вершины", "start": Vector3(4010, 0.15, -20), "reward": 2500, "time": 400.0,
		"steps": [{"text": "Поднимитесь на подъёмнике", "need": "skiing"}, {"text": "Спуститесь на лыжах к базе", "pos": Vector3(4000, 0, -600), "r": 40.0, "need": "any"}]},
]
var _robbed := false

func _start_mission(i: int) -> void:
	mission = MISSIONS[i]
	step = 0
	timer = mission.time
	fish = 0
	_robbed = false
	main.hud.show_big(mission.name, 2.5, Color(1, 0.85, 0.3))

func _fail(why: String) -> void:
	if mission:
		main.hud.show_big("МИССИЯ ПРОВАЛЕНА", 3.0, Color(1, 0.3, 0.3))
		main.hud.show_toast(why, 4)
	mission = null

func _check_step(pl: Player) -> void:
	var s: Dictionary = mission.steps[step]
	var at: Vector3 = pl.vehicle.global_position if pl.vehicle else pl.global_position
	var ok := false
	var need: String = s.need
	var near: bool = s.has("pos") and Vector2(at.x - s.pos.x, at.z - s.pos.z).length() < s.r
	match need:
		"any": ok = near
		"car": ok = near and pl.vehicle is Car
		"heli": ok = near and pl.vehicle is Aircraft and pl.vehicle.kind == "heli"
		"plane_landed": ok = near and pl.vehicle is Aircraft and pl.vehicle.kind == "plane" and pl.vehicle.is_on_floor() and pl.vehicle.speed < 12.0
		"stars2": ok = main.police.stars >= 2
		"stars0": ok = main.police.stars == 0
		"fish3": ok = fish >= 3
		"robbed": ok = _robbed
		"skiing": ok = pl.skiing
	if ok:
		step += 1
		if step >= mission.steps.size():
			money += mission.reward
			done[mission.id] = true
			main.sfx.ui("cash")
			main.hud.show_big("МИССИЯ ВЫПОЛНЕНА  +$%d" % mission.reward, 3.5, Color(0.5, 1, 0.5))
			mission = null
			save_game()

func target():
	if mission and mission.steps[step].has("pos"):
		return mission.steps[step].pos
	return null

# --------------------------------------------------------------------------------------------- frame
func _process(dt: float) -> void:
	var pl: Player = main.player
	var hud: Hud = main.hud
	_bank_cool -= dt
	if pl.health <= 0.0:
		_dead_t += dt
		if _dead_t > 3.5:
			_dead_t = 0.0
			_respawn_hospital()
		return
	if mission:
		timer -= dt
		_check_step(pl)
		if mission:
			hud.objective.text = "%s   %d:%02d" % [mission.steps[step].text, int(timer) / 60, int(timer) % 60]
			if timer <= 0.0:
				_fail("Время вышло")
	if not mission:
		hud.objective.text = ""
	hud.money.text = "$%d" % money
	hud.health.value = pl.health
	hud.stars.text = "★".repeat(main.police.stars) + "☆".repeat(5 - main.police.stars)
	hud.ammo.text = main.combat.ammo_text()
	hud.crosshair.visible = main.combat.aiming() or (Input.is_action_pressed("fire") and not pl.vehicle and main.combat.armed)
	# places
	hud.prompt.text = ""
	if pl.vehicle:
		_fishing = 0.0
		_robbing = 0.0
		return
	var here = null
	for p in places:
		if p.pos.distance_to(pl.global_position) < 2.2 and not (p.kind == "mission" and mission):
			here = p
	if _fishing > 0.0:
		_fishing -= dt
		hud.prompt.text = "Клюёт..."
		if _fishing <= 0.0:
			var v := randi_range(20, 150)
			money += v
			fish += 1
			main.sfx.play("splash", pl.global_position)
			hud.show_toast("Поймали рыбу: +$%d" % v, 3)
		return
	if here == null:
		_robbing = 0.0
		return
	hud.prompt.text = here.label
	if here.kind == "bank":
		if _bank_cool > 0.0:
			hud.prompt.text = "Банк пуст. Приходите через %d с" % int(_bank_cool)
		elif Input.is_action_pressed("interact"):
			_robbing += dt
			hud.prompt.text = "Грабим... %d%%" % int(_robbing / 10.0 * 100)
			if _robbing > 1.0:
				main.police.crime("bank", pl.global_position)
			if _robbing >= 10.0:
				var v := randi_range(15000, 32000)
				money += v
				_robbed = true
				_robbing = 0.0
				_bank_cool = 600.0
				main.sfx.ui("cash")
				hud.show_big("+$%d" % v, 2.5, Color(0.5, 1, 0.5))
		return
	if Input.is_action_just_pressed("interact"):
		_use(here, pl)

func _use(p: Dictionary, pl: Player) -> void:
	var hud: Hud = main.hud
	match p.kind:
		"mission":
			_start_mission(p.data)
		"casino":
			if money < 100:
				hud.show_toast("Нужно $100", 2)
				return
			money -= 100
			if randf() < 0.47:
				money += 200
				main.sfx.ui("cash")
				hud.show_toast("Красное! Выигрыш $200", 3)
			else:
				hud.show_toast("Чёрное. Ставка проиграна", 3)
		"club":
			if money < 50:
				hud.show_toast("Вход $50", 2)
				return
			money -= 50
			pl.health = 100.0
			main.sky.time = fmod(main.sky.time + 2.0, 24.0)
			hud.show_big("Ночь в клубе «%s»" % p.data, 2.5, Color(1, 0.4, 0.8))
		"fish":
			_fishing = randf_range(3.0, 7.0)
		"lift":
			if money < 30:
				hud.show_toast("Билет $30", 2)
				return
			money -= 30
			pl.global_position = main.marks.lift_top
			pl.skiing = true
			hud.show_toast("Лыжи: A/D поворот, S тормоз, E снять лыжи", 5)
		"guns":
			var c: Combat = main.combat
			if not c.owned.has("smg") and money >= 2500:
				money -= 2500
				c.give("smg", 90)
				hud.show_toast("Куплен пистолет-пулемёт (клавиша 2)", 3)
			elif not c.owned.has("rifle") and money >= 6000:
				money -= 6000
				c.give("rifle", 90)
				hud.show_toast("Куплена винтовка (клавиша 3)", 3)
			elif money >= 100:
				money -= 100
				c.owned[c.current].reserve += 60
				hud.show_toast("Патроны +60 ($100)", 2)
			else:
				hud.show_toast("Не хватает денег", 2)
		"dealer":
			if money < 8000:
				hud.show_toast("Спорткар стоит $8000", 2)
				return
			money -= 8000
			main.spawn_car_at(["komet", "strela", "bizon"][randi() % 3], pl.global_position + Vector3(6, 0.5, 0))
			hud.show_toast("Машина ждёт у салона", 3)

# --------------------------------------------------------------------------------------------- death, arrest
func _respawn_hospital() -> void:
	var pl: Player = main.player
	var st := Terrain.state_index(pl.global_position.x)
	var spots := [Vector3(-3988, 0.4, 30), Vector3(11, 0.4, 30), Vector3(4012, 0.4, 30)]
	main.police.clear()
	if pl.vehicle:
		main.force_exit()
	pl.global_position = spots[st]
	pl.health = 100.0
	money = maxi(0, money - 300)
	_fail("Вы погибли")
	main.hud.show_toast("Больница: лечение $300", 4)

func arrested() -> void:
	var pl: Player = main.player
	main.police.clear()
	if pl.vehicle:
		main.force_exit()
	pl.global_position = Vector3(-4000, 0.4, -1060)
	money = maxi(0, money - 500)
	main.combat.owned = {"pistol": {"mag": 12, "reserve": 24}}
	main.combat.current = "pistol"
	_fail("Вы арестованы")
	main.hud.show_big("АРЕСТОВАН", 3.0, Color(0.5, 0.7, 1))
	main.hud.show_toast("Вы отсидели срок в колонии «Тихая долина». Штраф $500, оружие изъято", 6)

# --------------------------------------------------------------------------------------------- save
func save_game() -> void:
	var pl: Player = main.player
	var at: Vector3 = pl.vehicle.global_position if pl.vehicle else pl.global_position
	var d := {"money": money, "done": done, "weapons": main.combat.owned, "pos": [at.x, at.y + 1.0, at.z], "time": main.sky.time}
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
		main.hud.show_toast("Игра сохранена", 2)

func load_game() -> void:
	if main.args.has("fresh") or not FileAccess.file_exists(SAVE):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if typeof(d) != TYPE_DICTIONARY:
		return
	money = int(d.get("money", 500))
	done = d.get("done", {})
	var w: Dictionary = d.get("weapons", {})
	for k in w:
		main.combat.owned[k] = {"mag": int(w[k].mag), "reserve": int(w[k].reserve)}
	var p: Array = d.get("pos", [])
	if p.size() == 3 and not main.args.has("shot"):
		main.player.global_position = Vector3(p[0], p[1], p[2])
	main.sky.time = float(d.get("time", main.sky.time))
	main.hud.show_toast("Сохранение загружено", 3)
