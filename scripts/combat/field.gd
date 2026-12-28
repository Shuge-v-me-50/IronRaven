extends RefCounted
## 只处理地形。单位占位由调用方传入，便于分别计算当前、假设和反向的路径。

const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const PASSABLE := ".dgsb"
const OPAQUE := "#tr"

var width := 0
var height := 0
var _rows := PackedStringArray()


func setup(data: Dictionary) -> bool:
	var rows = data.get("rows", [])
	if not (rows is Array or rows is PackedStringArray) or rows.is_empty():
		return false
	if not rows[0] is String or rows[0].is_empty():
		return false
	var w: int = rows[0].length()
	if not data.get("width", w) is int or not data.get("height", rows.size()) is int:
		return false
	if data.get("width", w) != w or data.get("height", rows.size()) != rows.size():
		return false
	for row in rows:
		if not row is String or row.length() != w:
			return false
		for symbol in row:
			if not (symbol in PASSABLE or symbol in OPAQUE or symbol == "~"):
				return false
	width = w
	height = rows.size()
	_rows = PackedStringArray(rows).duplicate()
	return true


func in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < width and pos.y >= 0 and pos.y < height


func tile(pos: Vector2i) -> String:
	return _rows[pos.y][pos.x] if in_bounds(pos) else ""


func is_walkable(pos: Vector2i) -> bool:
	return in_bounds(pos) and _rows[pos.y][pos.x] in PASSABLE


func _opaque(pos: Vector2i) -> bool:
	return _rows[pos.y][pos.x] in OPAQUE


## 格心到格心的整数射线，两个方向的结果一致。正好穿过角点时两侧都堵才挡线。
func has_los(start: Vector2i, end: Vector2i) -> bool:
	if not in_bounds(start) or not in_bounds(end) or _opaque(start):
		return false
	var span := (end - start).abs()
	var step := (end - start).sign()
	var crossing_x := span.y
	var crossing_y := span.x
	var cursor := start
	while cursor != end:
		if crossing_x == crossing_y:
			if _opaque(cursor + Vector2i(step.x, 0)) and _opaque(cursor + Vector2i(0, step.y)):
				return false
			cursor += step
			crossing_x += 2 * span.y
			crossing_y += 2 * span.x
		elif crossing_x < crossing_y:
			cursor.x += step.x
			crossing_x += 2 * span.y
		else:
			cursor.y += step.y
			crossing_y += 2 * span.x
		if _opaque(cursor):
			return false
	return true


func can_aim(skill: Dictionary, origin: Vector2i, pos: Vector2i) -> bool:
	if skill.target == "self" and pos != origin:
		return false
	var delta := (pos - origin).abs()
	var distance := delta.x + delta.y
	return (
		distance >= skill.min_range and distance <= skill.max_range
		and (not skill.los or has_los(origin, pos))
	)


func cells(skill: Dictionary, origin: Vector2i) -> Array:
	var result := []
	var reach: int = mini(skill.max_range, width + height)
	for y in range(maxi(0, origin.y - reach), mini(height, origin.y + reach + 1)):
		var dx := reach - absi(origin.y - y)
		for x in range(maxi(0, origin.x - dx), mini(width, origin.x + dx + 1)):
			var pos := Vector2i(x, y)
			if can_aim(skill, origin, pos):
				result.append(pos)
	return result


## 地形代价只有 1 和 2，按代价分桶的 Dijkstra 无需在每一步排序。
## 正向搜索记录最短路前驱。反向搜索从所有目标同时出发，仍按进入地块收费。
func distances(starts: Array, blocked: Dictionary, budget: int,
		previous: Dictionary = {}, reverse := false, max_step := 2) -> Dictionary:
	var costs := {}
	var buckets := [[], [], []]
	for start in starts:
		if not costs.has(start):
			costs[start] = 0
			buckets[0].append(start)
	var pending := costs.size()
	var cost := 0
	while pending > 0 and cost < budget:
		var bucket: Array = buckets[cost % 3]
		for pos in bucket:
			pending -= 1
			if costs[pos] != cost:
				continue
			for step in DIRECTIONS:
				var cell: Vector2i = pos + step
				if not is_walkable(cell) or blocked.has(cell):
					continue
				# 远期寻路也不能进入单次移动力不足的地块。反向搜索按正向的终点收费，
				# 因此被击退到灌木里的慢单位仍可正常向平地迈出第一步。
				var step_cost := 2 if tile(pos if reverse else cell) == "g" else 1
				if step_cost > max_step:
					continue
				var next := cost + step_cost
				if next > budget or (costs.has(cell) and costs[cell] <= next):
					continue
				costs[cell] = next
				if not reverse:
					previous[cell] = pos
				buckets[next % 3].append(cell)
				pending += 1
		bucket.clear()
		cost += 1
	return costs
