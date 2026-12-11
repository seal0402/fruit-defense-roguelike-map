extends SceneTree
## 无窗口检查地图：尺寸、可通行比例、连通性、刷怪规则。
## 运行：Godot --headless --path <工程目录> -s map_check.gd

const Map = preload("res://map_data.gd")
const ZOOM := 0.95


func _init() -> void:
	var m := Map.new()
	var n := m.cols * m.rows
	var free := m.free_cells.size()
	print("世界 %d x %d，网格 %d x %d（格 %d px）" % [int(Map.WORLD.x), int(Map.WORLD.y), m.cols, m.rows, int(Map.CELL)])
	print("可通行格 %d / %d = %.1f%%（障碍已按玩家半径 %.0f 膨胀）" % [free, n, 100.0 * free / n, Map.PLAYER_R])
	var start := m.cell_index(Map.START)
	print("出生点 (%.0f, %.0f) 可通行: %s" % [Map.START.x, Map.START.y, m.blocked[start] == 0])
	var seen := m.reachable_from(start)
	var unreachable := 0
	for c in m.free_cells:
		if seen[c] == 0:
			unreachable += 1
	print("从出生点走不到的可通行格: %d" % unreachable)

	var vs := Vector2(1920.0, 1080.0) / ZOOM
	print("--- 视野与地图面积 ---")
	for aspect in [[16.0, 9.0], [19.5, 9.0], [20.0, 9.0], [21.0, 9.0], [4.0, 3.0]]:
		var a: float = aspect[0] / aspect[1]
		var logical := Vector2(maxf(1920.0, 1080.0 * a), maxf(1080.0, 1920.0 / a))
		var view := logical / ZOOM
		var ratio := Map.WORLD.x * Map.WORLD.y / (view.x * view.y)
		print("屏幕 %.1f:9 → 视野 %d x %d，地图是视野面积的 %.2f 倍（多 %.0f%%），可通行面积是视野的 %.2f 倍" % [
			aspect[0], int(view.x), int(view.y), ratio, (ratio - 1.0) * 100.0,
			free * Map.CELL * Map.CELL / (view.x * view.y)])

	print("--- 刷怪检查（1000 次/位置，视野按 16:9） ---")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261103
	var positions := [
		Map.START, Vector2(1672, 585), Vector2(836, 941), Vector2(2508, 941),
		Vector2(2508, 470), Vector2(2508, 1412), Vector2(836, 1412),
		Vector2(1200, 110), Vector2(1200, 1770), Vector2(500, 941), Vector2(2844, 941),
	]
	var bad := 0
	for p in positions:
		var cam := Vector2(clampf(p.x, vs.x * 0.5, Map.WORLD.x - vs.x * 0.5), clampf(p.y, vs.y * 0.5, Map.WORLD.y - vs.y * 0.5))
		var view := Rect2(cam - vs * 0.5, vs)
		var ok := 0
		var on_screen := 0
		var too_close := 0
		var on_wall := 0
		for i in 1000:
			var sp := m.find_spawn(p, view, rng, 40.0)
			if sp.x < 0.0:
				continue
			ok += 1
			if view.grow(40.0).has_point(sp):
				on_screen += 1
			if sp.distance_to(p) < Map.SPAWN_MIN_DIST:
				too_close += 1
			if not m.is_free(sp):
				on_wall += 1
		var view_inside := view.position.x >= 0.0 and view.position.y >= 0.0 and view.end.x <= Map.WORLD.x and view.end.y <= Map.WORLD.y
		print("玩家 (%.0f, %.0f) 可通行=%s 视野在地图内=%s：成功 %d，屏幕内 %d，距离不足 %d，障碍上 %d" % [
			p.x, p.y, m.is_free(p), view_inside, ok, on_screen, too_close, on_wall])
		if ok < 1000 or on_screen > 0 or too_close > 0 or on_wall > 0 or not view_inside or not m.is_free(p):
			bad += 1
	print("刷怪检查: %s" % ("全部通过" if bad == 0 else "有 %d 个位置不合格" % bad))
	quit()
