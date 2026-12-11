extends Node2D
## 横屏肉鸽大地图 · 原版二次元美术（第一版）
## 地图、行走与刷怪规则在 map_data.gd；这里负责画面、战斗与界面。

const Map = preload("res://map_data.gd")

const ZOOM := 0.95
const HERO_CANVAS := 400.0
const ENEMY_CANVAS := 300.0
const FEET_Y := 0.90
const BODY := 0.86
const HERO_HEIGHT := 172.0
const BULLET_SPEED := 950.0
const ATTACK_RANGE := 640.0
const WAVE_SECONDS := 20.0

const HEROES := [
	{"id": "10019", "name": "白洲梓"},
	{"id": "20017", "name": "槌永日和"},
	{"id": "10099", "name": "小鸟游星野"},
	{"id": "20007", "name": "初音未来"},
]
const ENEMY_TYPES := {
	"runner": {"h": 112.0, "speed": 150.0, "hp": 24.0, "dmg": 6.0, "xp": 2.0},
	"rifle": {"h": 118.0, "speed": 112.0, "hp": 36.0, "dmg": 8.0, "xp": 3.0},
	"raider": {"h": 115.0, "speed": 135.0, "hp": 30.0, "dmg": 7.0, "xp": 3.0},
	"grenadier": {"h": 118.0, "speed": 100.0, "hp": 46.0, "dmg": 9.0, "xp": 4.0},
	"engineer": {"h": 116.0, "speed": 105.0, "hp": 42.0, "dmg": 8.0, "xp": 4.0},
	"machinegun": {"h": 120.0, "speed": 95.0, "hp": 58.0, "dmg": 9.0, "xp": 5.0},
	"armored": {"h": 122.0, "speed": 90.0, "hp": 72.0, "dmg": 10.0, "xp": 6.0},
	"shield": {"h": 122.0, "speed": 85.0, "hp": 84.0, "dmg": 10.0, "xp": 6.0},
	"siege": {"h": 135.0, "speed": 70.0, "hp": 140.0, "dmg": 14.0, "xp": 10.0},
	"commander": {"h": 210.0, "speed": 82.0, "hp": 900.0, "dmg": 20.0, "xp": 40.0},
}
const UPGRADES := [
	{"id": "dmg", "name": "火力强化", "desc": "伤害 +25%"},
	{"id": "rate", "name": "速射", "desc": "射击间隔 -18%"},
	{"id": "multi", "name": "多重弹", "desc": "每次多发 1 颗子弹"},
	{"id": "pierce", "name": "贯穿弹", "desc": "子弹多穿透 1 个敌人"},
	{"id": "speed", "name": "轻装", "desc": "移动速度 +10%"},
	{"id": "hp", "name": "体能强化", "desc": "生命上限 +25 并回满"},
]


class Player:
	var pos := Vector2.ZERO
	var face := Vector2(0.0, 1.0)
	var hp := 100.0
	var max_hp := 100.0
	var speed := 260.0
	var fire_interval := 0.42
	var fire_cd := 0.0
	var damage := 12.0
	var bullets := 1
	var pierce := 0
	var level := 1
	var xp := 0.0
	var xp_next := 12.0
	var dash_cd := 0.0
	var dash_time := 0.0
	var dash_dir := Vector2.ZERO
	var invuln := 0.0
	var fire_anim := 0.0
	var hero := 0


class Enemy:
	var node: Sprite2D
	var pos := Vector2.ZERO
	var kind := ""
	var hp := 1.0
	var max_hp := 1.0
	var speed := 100.0
	var dmg := 1.0
	var xp := 1.0
	var radius := 24.0
	var flash := 0.0
	var boss := false


class Bullet:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var life := 0.0
	var pierce := 0
	var dmg := 0.0
	var hit: Array = []


class Spark:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var life := 0.0
	var max_life := 0.3
	var size := 5.0
	var color := Color.WHITE


var map: Map
var rng := RandomNumberGenerator.new()
var font: Font
var world_tex: Texture2D
var bg: Sprite2D
var shadows: Node2D
var layer: Node2D
var fx: Node2D
var cam: Camera2D
var hud: Control
var card_box: StyleBoxFlat
var tex_cache := {}

var player := Player.new()
var player_sprite: Sprite2D
var enemies: Array = []
var bullets: Array = []
var sparks: Array = []

var elapsed := 0.0
var wave := 1
var wave_timer := 0.0
var spawn_timer := 0.0
var flow_timer := 0.0
var kills := 0
var state := "play"
var upgrades: Array = []
var banner := 0.0
var banner_text := ""
var show_minimap := true
var show_debug := false
var cam_pos := Vector2.ZERO
var joy_active := false
var joy_origin := Vector2.ZERO
var joy_pos := Vector2.ZERO
var no_enemies := false
var hide_hud := false
var shot_path := ""
var shot_delay := 3.0
var shot_at := Vector2(-1.0, -1.0)
var shot_done := false


func _ready() -> void:
	map = Map.new()
	rng.randomize()
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "sans-serif"])
	card_box = StyleBoxFlat.new()
	card_box.bg_color = Color(0.10, 0.16, 0.30, 0.94)
	card_box.set_corner_radius_all(16)
	card_box.set_border_width_all(3)
	card_box.border_color = Color(0.55, 0.85, 1.0)
	_parse_args()
	_build_scene()
	_reset_game()


func _build_scene() -> void:
	world_tex = _tex("res://art/bg/world.png")
	bg = Sprite2D.new()
	bg.texture = world_tex
	bg.centered = false
	add_child(bg)

	shadows = Node2D.new()
	shadows.draw.connect(_draw_shadows)
	add_child(shadows)

	layer = Node2D.new()
	layer.y_sort_enabled = true
	add_child(layer)

	fx = Node2D.new()
	fx.draw.connect(_draw_fx)
	add_child(fx)

	player_sprite = _make_sprite(world_tex, HERO_HEIGHT, HERO_CANVAS)
	layer.add_child(player_sprite)

	cam = Camera2D.new()
	cam.zoom = Vector2(ZOOM, ZOOM)
	add_child(cam)

	var canvas := CanvasLayer.new()
	add_child(canvas)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_hud)
	hud.visible = not hide_hud
	canvas.add_child(hud)


func _tex(path: String) -> Texture2D:
	if not tex_cache.has(path):
		tex_cache[path] = load(path)
	return tex_cache[path]


func _make_sprite(tex: Texture2D, height: float, canvas: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	var k := height / (BODY * canvas)
	s.scale = Vector2(k, k)
	s.offset = Vector2(0.0, -(FEET_Y - 0.5) * canvas)
	return s


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--shot-delay="):
			shot_delay = float(a.substr(13))
		elif a.begins_with("--shot-at="):
			var xy := a.substr(10).split(",")
			shot_at = Vector2(float(xy[0]), float(xy[1]))
		elif a == "--noenemies":
			no_enemies = true
		elif a == "--nohud":
			hide_hud = true
		elif a == "--debug":
			show_debug = true


func _reset_game() -> void:
	for e in enemies:
		e.node.queue_free()
	enemies.clear()
	bullets.clear()
	sparks.clear()
	player = Player.new()
	player.pos = Map.START if shot_at.x < 0.0 else shot_at
	cam_pos = _camera_target(player.pos)
	elapsed = 0.0
	wave = 1
	wave_timer = 0.0
	spawn_timer = 0.8
	flow_timer = 0.0
	kills = 0
	state = "play"
	upgrades.clear()
	banner = 2.6
	banner_text = "第 1 波"
	_refresh_player_sprite()


func _process(delta: float) -> void:
	if state == "play":
		elapsed += delta
		_update_player(delta)
		_update_waves(delta)
		_update_enemies(delta)
		_update_bullets(delta)
	_update_sparks(delta)
	cam_pos = cam_pos.lerp(_camera_target(player.pos), 1.0 - exp(-12.0 * delta))
	cam.position = cam_pos
	shadows.queue_redraw()
	fx.queue_redraw()
	hud.queue_redraw()
	_handle_shot(delta)


func _view_size() -> Vector2:
	return get_viewport_rect().size / ZOOM


func _view_rect() -> Rect2:
	var vs := _view_size()
	return Rect2(cam_pos - vs * 0.5, vs)


func _camera_target(p: Vector2) -> Vector2:
	var vs := _view_size()
	var t := Vector2(Map.WORLD.x * 0.5, Map.WORLD.y * 0.5)
	if Map.WORLD.x > vs.x:
		t.x = clampf(p.x, vs.x * 0.5, Map.WORLD.x - vs.x * 0.5)
	if Map.WORLD.y > vs.y:
		t.y = clampf(p.y, vs.y * 0.5, Map.WORLD.y - vs.y * 0.5)
	return t


# ---------- 玩家 ----------

func _read_move() -> Vector2:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	if v == Vector2.ZERO and joy_active:
		var d := joy_pos - joy_origin
		if d.length() > 14.0:
			v = d / 90.0
	if v.length() > 1.0:
		v = v.normalized()
	return v


func _update_player(delta: float) -> void:
	player.dash_cd = maxf(0.0, player.dash_cd - delta)
	player.invuln = maxf(0.0, player.invuln - delta)
	player.fire_anim = maxf(0.0, player.fire_anim - delta)
	var dir := _read_move()
	var speed := player.speed
	var step := dir
	if player.dash_time > 0.0:
		player.dash_time -= delta
		speed *= 2.6
		step = player.dash_dir
	player.pos = map.resolve(player.pos + step * speed * delta, Map.PLAYER_R)
	if dir.length() > 0.1:
		player.face = dir.normalized()

	player.fire_cd -= delta
	if player.fire_cd <= 0.0:
		var target: Enemy = _nearest_enemy(player.pos, ATTACK_RANGE)
		if target != null:
			_fire(target)
			player.fire_cd = player.fire_interval
			player.face = (target.pos - player.pos).normalized()
			player.fire_anim = 0.22
		else:
			player.fire_cd = 0.08
	_refresh_player_sprite()


func _refresh_player_sprite() -> void:
	var hero: Dictionary = HEROES[player.hero]
	var back := player.face.y < 0.0
	var state := "front"
	if back:
		state = "fire" if player.fire_anim > 0.0 else "back"
	player_sprite.texture = _tex("res://art/hero/%s_%s.png" % [hero.id, state])
	player_sprite.flip_h = player.face.x > 0.0 if back else player.face.x < 0.0
	player_sprite.position = player.pos
	var alpha := 0.55 if (player.invuln > 0.0 and int(player.invuln * 20.0) % 2 == 0) else 1.0
	player_sprite.modulate = Color(1.0, 1.0, 1.0, alpha)


func _dash() -> void:
	if player.dash_cd > 0.0 or state != "play":
		return
	var dir := _read_move()
	player.dash_dir = dir.normalized() if dir.length() > 0.1 else player.face
	player.dash_time = 0.18
	player.dash_cd = 1.2
	player.invuln = maxf(player.invuln, 0.3)


func _nearest_enemy(p: Vector2, max_dist: float) -> Enemy:
	var best: Enemy = null
	var best_d := max_dist
	for e in enemies:
		var d: float = e.pos.distance_to(p)
		if d < best_d:
			best_d = d
			best = e
	return best


func _fire(target: Enemy) -> void:
	var base := (target.pos - player.pos).normalized()
	var n := player.bullets
	for i in n:
		var ang := (float(i) - (n - 1) * 0.5) * 0.14
		var b := Bullet.new()
		b.pos = player.pos + Vector2(0.0, -70.0)
		b.vel = base.rotated(ang) * BULLET_SPEED
		b.life = 0.85
		b.pierce = player.pierce
		b.dmg = player.damage
		bullets.append(b)


func _hurt_player(dmg: float) -> void:
	player.hp -= dmg
	player.invuln = 0.6
	_burst(player.pos + Vector2(0.0, -70.0), Color(1.0, 0.45, 0.5), 10)
	if player.hp <= 0.0:
		player.hp = 0.0
		state = "over"


# ---------- 波次与敌人 ----------

func _wave_pool(w: int) -> Array:
	match w:
		1:
			return ["runner"]
		2:
			return ["runner", "rifle"]
		3:
			return ["runner", "rifle", "raider"]
		4:
			return ["runner", "rifle", "raider", "grenadier", "engineer"]
		5:
			return ["runner", "rifle", "raider", "machinegun", "armored", "shield"]
	return ["runner", "rifle", "raider", "grenadier", "engineer", "machinegun", "armored", "shield", "siege"]


func _update_waves(delta: float) -> void:
	banner = maxf(0.0, banner - delta)
	wave_timer += delta
	spawn_timer -= delta
	var interval := maxf(0.22, 1.05 - 0.07 * wave)
	var cap := mini(90, 12 + 9 * wave)
	if not no_enemies and spawn_timer <= 0.0 and enemies.size() < cap:
		spawn_timer = interval
		var pool := _wave_pool(wave)
		_spawn_enemy(pool[rng.randi_range(0, pool.size() - 1)])
	if wave_timer >= WAVE_SECONDS:
		wave_timer = 0.0
		wave += 1
		banner = 2.6
		banner_text = "第 %d 波" % wave
		if wave % 5 == 0 and not no_enemies:
			_spawn_enemy("commander")
			banner_text = "第 %d 波 · 首领出现" % wave


func _spawn_enemy(kind: String) -> void:
	var p := map.find_spawn(player.pos, _view_rect(), rng, 40.0)
	if p.x < 0.0:
		return
	var t: Dictionary = ENEMY_TYPES[kind]
	var e := Enemy.new()
	e.kind = kind
	e.pos = p
	e.boss = kind == "commander"
	e.hp = float(t.hp) * (1.0 + 0.12 * (wave - 1))
	e.max_hp = e.hp
	e.speed = float(t.speed) * rng.randf_range(0.92, 1.08)
	e.dmg = t.dmg
	e.xp = t.xp
	e.radius = Map.ENEMY_R * (1.9 if e.boss else 1.0)
	e.node = _make_sprite(_tex("res://art/enemy/%s.png" % kind), t.h, ENEMY_CANVAS)
	e.node.position = e.pos
	layer.add_child(e.node)
	enemies.append(e)


func _update_enemies(delta: float) -> void:
	flow_timer -= delta
	if flow_timer <= 0.0:
		flow_timer = 0.2
		map.update_flow(player.pos)
	var buckets := {}
	for e in enemies:
		var key := Vector2i(int(e.pos.x / 64.0), int(e.pos.y / 64.0))
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(e)
	for i in range(enemies.size() - 1, -1, -1):
		var e: Enemy = enemies[i]
		var to_p := player.pos - e.pos
		var desired: Vector2
		if map.has_los(e.pos, player.pos):
			desired = to_p.normalized()
		else:
			desired = map.flow_dir(e.pos, to_p)
		var sep := Vector2.ZERO
		var key := Vector2i(int(e.pos.x / 64.0), int(e.pos.y / 64.0))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var arr: Array = buckets.get(Vector2i(key.x + dx, key.y + dy), [])
				for o in arr:
					if o == e:
						continue
					var d: Vector2 = e.pos - o.pos
					var l := d.length()
					var min_d: float = e.radius + o.radius
					if l < min_d and l > 0.01:
						sep += d / l * (min_d - l)
		e.pos = map.resolve(e.pos + (desired * e.speed + sep * 6.0) * delta, e.radius)
		e.node.position = e.pos
		e.node.flip_h = desired.x > 0.0
		e.flash = maxf(0.0, e.flash - delta)
		e.node.modulate = Color(2.2, 2.2, 2.2, 1.0) if e.flash > 0.0 else Color.WHITE
		if to_p.length() < e.radius + Map.PLAYER_R and player.invuln <= 0.0:
			_hurt_player(e.dmg)
		if e.hp <= 0.0:
			_kill(i)


func _kill(index: int) -> void:
	var e: Enemy = enemies[index]
	_burst(e.pos + Vector2(0.0, -e.radius * 2.0), Color(1.0, 0.85, 0.45), 14 if e.boss else 7)
	e.node.queue_free()
	enemies.remove_at(index)
	kills += 1
	player.xp += e.xp
	if player.xp >= player.xp_next:
		_level_up()


func _level_up() -> void:
	player.xp -= player.xp_next
	player.level += 1
	player.xp_next = 12.0 + player.level * 8.0
	var pool := UPGRADES.duplicate()
	upgrades.clear()
	for i in 3:
		var pick: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
		pool.erase(pick)
		upgrades.append(pick)
	state = "upgrade"


func _choose_upgrade(index: int) -> void:
	if state != "upgrade" or index < 0 or index >= upgrades.size():
		return
	var up: Dictionary = upgrades[index]
	match up.id:
		"dmg":
			player.damage *= 1.25
		"rate":
			player.fire_interval *= 0.82
		"multi":
			player.bullets += 1
		"pierce":
			player.pierce += 1
		"speed":
			player.speed *= 1.10
		"hp":
			player.max_hp += 25.0
			player.hp = player.max_hp
	upgrades.clear()
	state = "play"
	if player.xp >= player.xp_next:
		_level_up()


# ---------- 子弹与特效 ----------

func _update_bullets(delta: float) -> void:
	for i in range(bullets.size() - 1, -1, -1):
		var b: Bullet = bullets[i]
		b.pos += b.vel * delta
		b.life -= delta
		var gone := b.life <= 0.0 or not map.is_free(b.pos)
		if not gone:
			for e in enemies:
				if b.hit.has(e):
					continue
				if e.pos.distance_to(b.pos + Vector2(0.0, 70.0)) < e.radius + 14.0 or e.pos.distance_to(b.pos) < e.radius + 14.0:
					e.hp -= b.dmg
					e.flash = 0.08
					b.hit.append(e)
					_burst(b.pos, Color(0.6, 0.9, 1.0), 4)
					if b.pierce > 0:
						b.pierce -= 1
					else:
						gone = true
						break
		if gone:
			bullets.remove_at(i)


func _burst(p: Vector2, color: Color, count: int) -> void:
	for i in count:
		var s := Spark.new()
		s.pos = p
		s.vel = Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(80.0, 320.0)
		s.life = rng.randf_range(0.18, 0.4)
		s.max_life = s.life
		s.size = rng.randf_range(4.0, 9.0)
		s.color = color
		sparks.append(s)


func _update_sparks(delta: float) -> void:
	for i in range(sparks.size() - 1, -1, -1):
		var s: Spark = sparks[i]
		s.pos += s.vel * delta
		s.vel *= 0.9
		s.life -= delta
		if s.life <= 0.0:
			sparks.remove_at(i)


func _draw_shadows() -> void:
	_shadow(player.pos, 34.0)
	for e in enemies:
		_shadow(e.pos, e.radius * 1.25)


func _shadow(p: Vector2, r: float) -> void:
	shadows.draw_set_transform(p, 0.0, Vector2(1.0, 0.42))
	shadows.draw_circle(Vector2.ZERO, r, Color(0.05, 0.08, 0.2, 0.24))
	shadows.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_fx() -> void:
	for b in bullets:
		var tail: Vector2 = b.pos - b.vel.normalized() * 34.0
		fx.draw_line(tail, b.pos, Color(0.45, 0.85, 1.0, 0.55), 9.0, true)
		fx.draw_circle(b.pos, 9.0, Color(0.55, 0.9, 1.0, 0.9))
		fx.draw_circle(b.pos, 5.0, Color.WHITE)
	for s in sparks:
		var k: float = s.life / s.max_life
		fx.draw_circle(s.pos, s.size * k, Color(s.color.r, s.color.g, s.color.b, k))
	if show_debug:
		for r in map.rects:
			fx.draw_rect(r, Color(1.0, 0.2, 0.2, 0.9), false, 3.0)
		for c in map.circles:
			fx.draw_arc(Vector2(c.x, c.y), c.z, 0.0, TAU, 48, Color(1.0, 0.2, 0.2, 0.9), 3.0)
		fx.draw_arc(player.pos, Map.SPAWN_MIN_DIST, 0.0, TAU, 64, Color(1.0, 0.9, 0.2, 0.9), 3.0)
		fx.draw_rect(_view_rect(), Color(1.0, 1.0, 1.0, 0.9), false, 4.0)


# ---------- 界面 ----------

func _text(pos: Vector2, text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	hud.draw_string_outline(font, pos, text, align, width, size, 6, Color(0.05, 0.08, 0.18, 0.9))
	hud.draw_string(font, pos, text, align, width, size, color)


func _bar(rect: Rect2, ratio: float, color: Color, label: String) -> void:
	hud.draw_rect(rect.grow(3.0), Color(0.05, 0.08, 0.18, 0.8))
	hud.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y)), color)
	_text(Vector2(rect.position.x + 8.0, rect.end.y - 5.0), label, 18, Color.WHITE)


func _draw_hud() -> void:
	if not hud.visible:
		return
	var vs := get_viewport_rect().size
	_bar(Rect2(28.0, 24.0, 320.0, 28.0), player.hp / player.max_hp, Color(0.96, 0.36, 0.46), "生命 %d / %d" % [ceili(player.hp), int(player.max_hp)])
	_bar(Rect2(28.0, 62.0, 320.0, 16.0), player.xp / player.xp_next, Color(0.36, 0.76, 1.0), "Lv.%d" % player.level)
	@warning_ignore("integer_division")
	var mins := int(elapsed) / 60
	var secs := int(elapsed) % 60
	_text(Vector2(vs.x * 0.5 - 240.0, 50.0), "第 %d 波   %02d:%02d" % [wave, mins, secs], 32, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 480.0)
	_text(Vector2(vs.x * 0.5 - 240.0, 84.0), "击败 %d   敌人 %d" % [kills, enemies.size()], 22, Color(1.0, 0.95, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 480.0)
	_text(Vector2(28.0, vs.y - 30.0), "WASD/方向键 移动 · Shift 冲刺 · Tab 换角色 · M 小地图 · F1 碰撞显示", 18, Color(1.0, 1.0, 1.0, 0.85))

	if show_minimap:
		var mw := 270.0
		var mh := mw * Map.WORLD.y / Map.WORLD.x
		var mr := Rect2(vs.x - mw - 24.0, 24.0, mw, mh)
		hud.draw_rect(mr.grow(4.0), Color(0.05, 0.08, 0.18, 0.75))
		hud.draw_texture_rect(world_tex, mr, false, Color(1.0, 1.0, 1.0, 0.92))
		var k := mw / Map.WORLD.x
		for e in enemies:
			hud.draw_circle(mr.position + e.pos * k, 4.0 if e.boss else 2.2, Color(1.0, 0.25, 0.3))
		hud.draw_circle(mr.position + player.pos * k, 4.5, Color(0.2, 0.85, 1.0))
		var v := _view_rect()
		hud.draw_rect(Rect2(mr.position + v.position * k, v.size * k), Color(1.0, 1.0, 1.0, 0.95), false, 2.0)
		_text(Vector2(mr.end.x - 420.0, mr.end.y + 24.0), "全图 %d×%d · 视野是屏幕的 %.2f 倍" % [int(Map.WORLD.x), int(Map.WORLD.y), Map.WORLD.x * Map.WORLD.y / (v.size.x * v.size.y)], 16, Color(1.0, 1.0, 1.0, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 420.0)

	if banner > 0.0:
		_text(Vector2(vs.x * 0.5 - 400.0, 190.0), banner_text, 54, Color(1.0, 0.95, 0.6, clampf(banner * 1.5, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, 800.0)

	if joy_active:
		hud.draw_arc(joy_origin, 90.0, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.5), 4.0)
		hud.draw_circle(joy_origin + (joy_pos - joy_origin).limit_length(90.0), 34.0, Color(1.0, 1.0, 1.0, 0.45))

	if state == "upgrade":
		hud.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.02, 0.04, 0.12, 0.55))
		_text(Vector2(vs.x * 0.5 - 400.0, 260.0), "升级！选择一项强化", 46, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 800.0)
		for i in upgrades.size():
			var r := _card_rect(i, vs)
			hud.draw_style_box(card_box, r)
			var up: Dictionary = upgrades[i]
			_text(Vector2(r.position.x, r.position.y + 62.0), "%d  %s" % [i + 1, up.name], 34, Color(1.0, 0.95, 0.6), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			_text(Vector2(r.position.x + 20.0, r.position.y + 130.0), up.desc, 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 40.0)
	elif state == "over":
		hud.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.12, 0.02, 0.06, 0.6))
		_text(Vector2(vs.x * 0.5 - 400.0, vs.y * 0.5 - 40.0), "战斗结束", 72, Color(1.0, 0.6, 0.65), HORIZONTAL_ALIGNMENT_CENTER, 800.0)
		_text(Vector2(vs.x * 0.5 - 400.0, vs.y * 0.5 + 30.0), "坚持到第 %d 波 · 击败 %d" % [wave, kills], 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 800.0)
		_text(Vector2(vs.x * 0.5 - 400.0, vs.y * 0.5 + 90.0), "按 R 或点击屏幕重新开始", 26, Color(1.0, 0.95, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 800.0)


func _card_rect(i: int, vs: Vector2) -> Rect2:
	var w := 400.0
	var h := 200.0
	var gap := 40.0
	var x := (vs.x - (w * 3.0 + gap * 2.0)) * 0.5 + i * (w + gap)
	return Rect2(x, vs.y * 0.5 - h * 0.5 + 30.0, w, h)


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			_on_key(k.keycode)
	elif event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if m.button_index == MOUSE_BUTTON_RIGHT and m.pressed:
			_dash()
		elif m.button_index == MOUSE_BUTTON_LEFT:
			if m.pressed:
				if state == "upgrade":
					var vs := get_viewport_rect().size
					for i in upgrades.size():
						if _card_rect(i, vs).has_point(m.position):
							_choose_upgrade(i)
				elif state == "over":
					_reset_game()
				else:
					joy_active = true
					joy_origin = m.position
					joy_pos = m.position
			else:
				joy_active = false
	elif event is InputEventMouseMotion and joy_active:
		var mm := event as InputEventMouseMotion
		joy_pos = mm.position


func _on_key(code: Key) -> void:
	match code:
		KEY_SHIFT:
			_dash()
		KEY_TAB:
			player.hero = (player.hero + 1) % HEROES.size()
			banner = 1.6
			banner_text = HEROES[player.hero].name
		KEY_M:
			show_minimap = not show_minimap
		KEY_F1:
			show_debug = not show_debug
		KEY_R:
			if state == "over":
				_reset_game()
		KEY_1, KEY_KP_1:
			_choose_upgrade(0)
		KEY_2, KEY_KP_2:
			_choose_upgrade(1)
		KEY_3, KEY_KP_3:
			_choose_upgrade(2)


func _handle_shot(delta: float) -> void:
	if shot_path == "" or shot_done:
		return
	shot_delay -= delta
	if shot_delay > 0.0:
		return
	shot_done = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shot_path)
	get_tree().quit()
