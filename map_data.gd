extends RefCounted
## 地图数据：2×2 镜像拼出的 3344×1882 世界、障碍、寻路网格。
## 底图 bg_academy_street_birdseye_v001.png 为 1672×941，四角是建筑，
## 上下两条边是宽路口，左右两条边是窄巷；镜像后四条边都能无缝对接。

const TILE := Vector2(1672.0, 941.0)
const WORLD := Vector2(3344.0, 1882.0)
const CELL := 32.0
const PLAYER_R := 26.0
const ENEMY_R := 24.0
const START := Vector2(836.0, 470.0)
const SPAWN_MIN_DIST := 240.0

## 单块底图里的障碍，x0, y0, x1, y1 为底图坐标
const TILE_RECTS := [
	[0, 0, 300, 300],        # 左上：楼体与围栏露台
	[0, 250, 155, 525],      # 左中：屋顶花园楼
	[170, 445, 250, 505],    # 树池
	[385, 0, 475, 92],       # 上沿花箱
	[1385, 0, 1672, 235],    # 右上：玻璃幕墙楼
	[1330, 150, 1400, 235],  # 右上：围栏平台
	[1440, 200, 1672, 520],  # 右中：带雨棚的楼与店面
	[1395, 455, 1545, 520],  # 灌木花箱
	[0, 655, 165, 941],      # 左下：楼顶
	[165, 700, 250, 941],    # 左下：玻璃立面
	[250, 770, 300, 941],
	[300, 840, 390, 941],
	[1440, 700, 1672, 941],  # 右下：楼体
	[1500, 650, 1672, 700],  # 右下：露台栏杆
	[1415, 850, 1440, 941],
	[1395, 910, 1415, 941],
]
## 单块底图里的圆形障碍，x, y, 半径
const TILE_CIRCLES := [
	[205, 385, 90],   # 左侧行道树
	[1420, 290, 95],  # 右侧行道树
	[1500, 425, 95],
	[70, 615, 80],    # 左边缘灌木
	[365, 900, 70],   # 下方树
	[1390, 915, 55],  # 右下角树
]

var rects: Array[Rect2] = []
var circles: Array[Vector3] = []
var cols := 0
var rows := 0
var blocked := PackedByteArray()
var cell_obs: Array = []
var free_cells := PackedInt32Array()
var dist := PackedInt32Array()


func _init() -> void:
	for qy in 2:
		for qx in 2:
			for r in TILE_RECTS:
				rects.append(_mirror_rect(r, qx, qy))
			for c in TILE_CIRCLES:
				circles.append(_mirror_circle(c, qx, qy))
	cols = int(ceil(WORLD.x / CELL))
	rows = int(ceil(WORLD.y / CELL))
	var n := cols * rows
	blocked.resize(n)
	dist.resize(n)
	cell_obs.resize(n)
	var pad := PLAYER_R + 2.0
	for i in n:
		cell_obs[i] = []
		var p := cell_center(i)
		var hit := false
		for r in rects:
			if _rect_dist(p, r) < pad:
				hit = true
				break
		if not hit:
			for c in circles:
				if p.distance_to(Vector2(c.x, c.y)) < c.z + pad:
					hit = true
					break
		blocked[i] = 1 if hit else 0
		if not hit:
			free_cells.append(i)
	var reach := 50.0
	for idx in rects.size():
		_register_cells(idx, rects[idx].grow(reach))
	for idx in circles.size():
		var c := circles[idx]
		_register_cells(rects.size() + idx, Rect2(c.x - c.z - reach, c.y - c.z - reach, (c.z + reach) * 2.0, (c.z + reach) * 2.0))


func _register_cells(idx: int, area: Rect2) -> void:
	var x0 := maxi(0, int(floor(area.position.x / CELL)))
	var y0 := maxi(0, int(floor(area.position.y / CELL)))
	var x1 := mini(cols, int(ceil(area.end.x / CELL)))
	var y1 := mini(rows, int(ceil(area.end.y / CELL)))
	for cy in range(y0, y1):
		for cx in range(x0, x1):
			cell_obs[cy * cols + cx].append(idx)


func _mirror_rect(r: Array, qx: int, qy: int) -> Rect2:
	var x0: float = r[0]
	var y0: float = r[1]
	var x1: float = r[2]
	var y1: float = r[3]
	if qx == 1:
		x0 = 2.0 * TILE.x - r[2]
		x1 = 2.0 * TILE.x - r[0]
	if qy == 1:
		y0 = 2.0 * TILE.y - r[3]
		y1 = 2.0 * TILE.y - r[1]
	return Rect2(x0, y0, x1 - x0, y1 - y0)


func _mirror_circle(c: Array, qx: int, qy: int) -> Vector3:
	var x: float = c[0]
	var y: float = c[1]
	if qx == 1:
		x = 2.0 * TILE.x - x
	if qy == 1:
		y = 2.0 * TILE.y - y
	return Vector3(x, y, c[2])


static func _rect_dist(p: Vector2, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return sqrt(dx * dx + dy * dy)


func cell_index(p: Vector2) -> int:
	var cx := int(floor(p.x / CELL))
	var cy := int(floor(p.y / CELL))
	if cx < 0 or cy < 0 or cx >= cols or cy >= rows:
		return -1
	return cy * cols + cx


func cell_center(i: int) -> Vector2:
	@warning_ignore("integer_division")
	var cy := i / cols
	var cx := i % cols
	return Vector2((cx + 0.5) * CELL, (cy + 0.5) * CELL)


func is_free(p: Vector2) -> bool:
	var c := cell_index(p)
	return c >= 0 and blocked[c] == 0


func nearest_free_cell(p: Vector2) -> int:
	var best := -1
	var best_d := INF
	for c in free_cells:
		var d := cell_center(c).distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = c
	return best


## 把圆推出所有障碍并限制在地图内
func resolve(p: Vector2, r: float) -> Vector2:
	p.x = clampf(p.x, r, WORLD.x - r)
	p.y = clampf(p.y, r, WORLD.y - r)
	for it in 3:
		var c := cell_index(p)
		if c < 0:
			break
		var moved := false
		for idx in cell_obs[c]:
			if idx < rects.size():
				var q := _push_rect(p, r, rects[idx])
				if q != p:
					p = q
					moved = true
			else:
				var cc := circles[idx - rects.size()]
				var d := p - Vector2(cc.x, cc.y)
				var l := d.length()
				var min_d := r + cc.z
				if l < min_d:
					if l < 0.001:
						d = Vector2(0.0, -1.0)
						l = 1.0
					p = Vector2(cc.x, cc.y) + d / l * min_d
					moved = true
		if not moved:
			break
	p.x = clampf(p.x, r, WORLD.x - r)
	p.y = clampf(p.y, r, WORLD.y - r)
	return p


static func _push_rect(p: Vector2, r: float, rect: Rect2) -> Vector2:
	var cx := clampf(p.x, rect.position.x, rect.end.x)
	var cy := clampf(p.y, rect.position.y, rect.end.y)
	var d := Vector2(p.x - cx, p.y - cy)
	var l := d.length()
	if l >= r:
		return p
	if l > 0.0001:
		return Vector2(cx, cy) + d / l * r
	var left := p.x - rect.position.x
	var right := rect.end.x - p.x
	var top := p.y - rect.position.y
	var bottom := rect.end.y - p.y
	var m := minf(minf(left, right), minf(top, bottom))
	if m == left:
		return Vector2(rect.position.x - r, p.y)
	if m == right:
		return Vector2(rect.end.x + r, p.y)
	if m == top:
		return Vector2(p.x, rect.position.y - r)
	return Vector2(p.x, rect.end.y + r)


## 从玩家所在格做广度优先，得到每个可通行格到玩家的步数
func update_flow(p: Vector2) -> void:
	dist.fill(-1)
	var start := cell_index(p)
	if start < 0:
		return
	if blocked[start] == 1:
		start = nearest_free_cell(p)
		if start < 0:
			return
	var queue := PackedInt32Array([start])
	dist[start] = 0
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		@warning_ignore("integer_division")
		var cy := c / cols
		var cx := c % cols
		var d := dist[c] + 1
		if cx > 0:
			_visit(c - 1, d, queue)
		if cx < cols - 1:
			_visit(c + 1, d, queue)
		if cy > 0:
			_visit(c - cols, d, queue)
		if cy < rows - 1:
			_visit(c + cols, d, queue)


func _visit(n: int, d: int, queue: PackedInt32Array) -> void:
	if blocked[n] == 0 and dist[n] == -1:
		dist[n] = d
		queue.append(n)


func flow_dir(p: Vector2, fallback: Vector2) -> Vector2:
	var c := cell_index(p)
	if c < 0 or dist[c] < 0:
		return fallback.normalized()
	@warning_ignore("integer_division")
	var cy := c / cols
	var cx := c % cols
	var best := c
	var best_d := dist[c]
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var nx := cx + dx
			var ny := cy + dy
			if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
				continue
			var n := ny * cols + nx
			if blocked[n] == 1 or dist[n] < 0:
				continue
			if dx != 0 and dy != 0 and (blocked[cy * cols + nx] == 1 or blocked[ny * cols + cx] == 1):
				continue
			if dist[n] < best_d:
				best_d = dist[n]
				best = n
	if best == c:
		return fallback.normalized()
	return (cell_center(best) - p).normalized()


func has_los(a: Vector2, b: Vector2) -> bool:
	var length := a.distance_to(b)
	var steps := int(length / 16.0) + 1
	for i in range(1, steps):
		if not is_free(a.lerp(b, float(i) / steps)):
			return false
	return true


## 在屏幕外的可通行格里随机找一个点，且离玩家不小于 SPAWN_MIN_DIST
func find_spawn(player: Vector2, view: Rect2, rng: RandomNumberGenerator, margin: float) -> Vector2:
	if free_cells.is_empty():
		return Vector2(-1.0, -1.0)
	var grown := view.grow(margin)
	for i in 120:
		var c := free_cells[rng.randi_range(0, free_cells.size() - 1)]
		var p := cell_center(c)
		if grown.has_point(p):
			continue
		if p.distance_to(player) < SPAWN_MIN_DIST:
			continue
		return p
	return Vector2(-1.0, -1.0)


## 从某个格出发能走到的所有可通行格（用于检查有没有走不到的地方）
func reachable_from(start_cell: int) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(cols * rows)
	if start_cell < 0 or blocked[start_cell] == 1:
		return seen
	var queue := PackedInt32Array([start_cell])
	seen[start_cell] = 1
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		@warning_ignore("integer_division")
		var cy := c / cols
		var cx := c % cols
		if cx > 0:
			_mark(c - 1, seen, queue)
		if cx < cols - 1:
			_mark(c + 1, seen, queue)
		if cy > 0:
			_mark(c - cols, seen, queue)
		if cy < rows - 1:
			_mark(c + cols, seen, queue)
	return seen


func _mark(n: int, seen: PackedByteArray, queue: PackedInt32Array) -> void:
	if blocked[n] == 0 and seen[n] == 0:
		seen[n] = 1
		queue.append(n)
