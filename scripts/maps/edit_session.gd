extends RefCounted
## 关卡编辑会话。data 由会话管理，界面通过下面的命令提交修改。
## 各快照相互独立，开图、编辑、撤销和重做后重新读取 data。

const Maps := preload("res://scripts/maps/map_library.gd")
const HISTORY_LIMIT := 100
const MAP_FIELDS := ["name", "intro", "objective", "limit", "biome", "reward"]
const UNIT_FIELDS := ["unit", "side", "level", "leader", "bonus", "gear", "ranks"]

var data := {}
var last_error := ""

var _db
var _saved := {}
var _past: Array[Dictionary] = []
var _future: Array[Dictionary] = []
var _stroke := {}


func _init(db) -> void:
	_db = db


## 可打开尚未布兵、缺少首领等草稿。无效输入保留之前的会话和历史。
func open(map: Dictionary) -> bool:
	last_error = ""
	if not map.get("reward", "") is String:
		return _fail("奖励需要填写装备编号")
	var problems := Maps.validate(map, _db, false)
	if not problems.is_empty():
		return _fail(problems[0])
	data = map.duplicate(true)
	data.reward = map.get("reward", "")
	_saved = data.duplicate(true)
	_past.clear()
	_future.clear()
	_stroke = {}
	return true


func errors(playable := true) -> Array[String]:
	return Maps.validate(data, _db, playable)


func spawn_at(cell: Vector2i) -> Dictionary:
	if data.is_empty():
		return {}
	var index := Maps.spawn_at(data, cell)
	return data.spawns[index].duplicate(true) if index >= 0 else {}


func dirty() -> bool:
	return data != _saved


## 成功写盘后由外部调用。以内容判脏，撤销或重做到保存点时会自动恢复干净状态。
func mark_saved() -> bool:
	end_stroke()
	if not dirty():
		return false
	_saved = data.duplicate(true)
	return true


func can_undo() -> bool:
	return not _past.is_empty() or _stroke_changed()


func can_redo() -> bool:
	return not _future.is_empty() and not _stroke_changed()


func undo() -> bool:
	last_error = ""
	if not can_undo():
		return false
	end_stroke()
	_future.append(data.duplicate(true))
	data = _past.pop_back()
	return true


func redo() -> bool:
	last_error = ""
	if not can_redo():
		return false
	end_stroke()
	_past.append(data.duplicate(true))
	data = _future.pop_back()
	return true


## 多次修改即时可见，直到落笔才写一条历史。空笔划或取消笔划都保留原有重做分支。
func begin_stroke() -> bool:
	last_error = ""
	if not _opened() or not _stroke.is_empty():
		return false
	_stroke = data.duplicate(true)
	return true


func _stroke_changed() -> bool:
	return not _stroke.is_empty() and _stroke != data


func end_stroke() -> bool:
	last_error = ""
	var changed := _stroke_changed()
	if changed:
		_record(_stroke)
	_stroke = {}
	return changed


func cancel_stroke() -> bool:
	last_error = ""
	var changed := _stroke_changed()
	if changed:
		data = _stroke
	_stroke = {}
	return changed


func _record(previous: Dictionary) -> void:
	_past.append(previous)
	if _past.size() > HISTORY_LIMIT:
		_past.pop_front()
	_future.clear()


func _fail(message: String) -> bool:
	last_error = message
	return false


func _opened() -> bool:
	if data.is_empty():
		return _fail("请先打开或新建关卡")
	return true


func _inside(cell: Vector2i) -> bool:
	if not _opened():
		return false
	if not Maps.inside(data, cell):
		return _fail("所选位置超出地图边界")
	return true


func _empty_cell(cell: Vector2i) -> bool:
	if not _inside(cell):
		return false
	if not Maps.passable(data, cell):
		return _fail("此地形不能布兵")
	if Maps.spawn_at(data, cell) >= 0:
		return _fail("此处已有单位")
	return true


func _selected(cell: Vector2i) -> int:
	if not _inside(cell):
		return -1
	var index := Maps.spawn_at(data, cell)
	if index < 0:
		last_error = "此处没有单位"
	return index


## 统一提交。候选快照通过草稿校验后才替换当前数据，失败不污染历史。
func _commit(next: Dictionary) -> bool:
	if data == next:
		return false
	var problems := Maps.validate(next, _db, false)
	if not problems.is_empty():
		return _fail(problems[0])
	if _stroke.is_empty():
		_record(data.duplicate(true))
	data = next
	return true


func _can_paint(cell: Vector2i, terrain: String) -> bool:
	if not _inside(cell):
		return false
	if not Maps.TERRAIN.has(terrain):
		return _fail("未知地形")
	if terrain in Maps.BLOCKED and Maps.spawn_at(data, cell) >= 0:
		return _fail("请先移走这里的单位")
	return Maps.at(data, cell) != terrain


func _write_tile(rows: Array, cell: Vector2i, terrain: String) -> void:
	var row: String = rows[cell.y]
	row[cell.x] = terrain
	rows[cell.y] = row


func paint(cell: Vector2i, terrain: String) -> bool:
	last_error = ""
	if not _can_paint(cell, terrain):
		return false
	var next := data.duplicate(true)
	_write_tile(next.rows, cell, terrain)
	return _commit(next)


func _reserved_cells(terrain: String) -> Dictionary:
	var reserved := {}
	if terrain in Maps.BLOCKED:
		for spawn in data.spawns:
			reserved[spawn.pos] = true
	return reserved


## 在拖动采样点之间补齐地块。按长轴逐格插值，整数加权保证来回拖动覆盖相同格子。
func paint_line(from: Vector2i, to: Vector2i, terrain: String) -> bool:
	last_error = ""
	if from == to:
		return paint(from, terrain)
	if not _inside(from) or not _inside(to):
		return false
	if not Maps.TERRAIN.has(terrain):
		return _fail("未知地形")
	var next := data.duplicate(true)
	var reserved := _reserved_cells(terrain)
	var span := (to - from).abs()
	var steps := maxi(span.x, span.y)
	for i in steps + 1:
		var weight := from * (steps - i) + to * i
		var cell := Vector2i(roundi(float(weight.x) / steps), roundi(float(weight.y) / steps))
		if not reserved.has(cell):
			_write_tile(next.rows, cell, terrain)
	return _commit(next)


## 按原地形四邻连通。填入阻挡地形时保留单位脚下的原地块，仍可继续填到另一侧。
func fill(cell: Vector2i, terrain: String) -> bool:
	last_error = ""
	if not _can_paint(cell, terrain):
		return false
	var next := data.duplicate(true)
	var source := Maps.at(data, cell)
	var reserved := _reserved_cells(terrain)
	var todo := [cell]
	var visited := {}
	while not todo.is_empty():
		var current: Vector2i = todo.pop_back()
		if visited.has(current) or not Maps.inside(data, current) or Maps.at(data, current) != source:
			continue
		visited[current] = true
		if not reserved.has(current):
			_write_tile(next.rows, current, terrain)
		for step in Maps.ORTHO:
			todo.append(current + step)
	return _commit(next)


func _new_id(unit_id: String) -> String:
	var used := {}
	for spawn in data.spawns:
		used[spawn.id] = true
	var serial := used.size()
	var prefix := unit_id.left(60)
	var id := "%s_%d" % [prefix, serial]
	while used.has(id):
		serial += 1
		id = "%s_%d" % [prefix, serial]
	return id


func place(cell: Vector2i, unit_id: String, side: int, level: int = 1) -> bool:
	last_error = ""
	if not _empty_cell(cell):
		return false
	if data.spawns.size() >= Maps.UNIT_LIMIT:
		return _fail("单关最多 %d 名角色" % Maps.UNIT_LIMIT)
	if not _db.units.has(unit_id):
		return _fail("找不到角色模板")
	var next := data.duplicate(true)
	next.spawns.append({
		"id": _new_id(unit_id), "unit": unit_id, "pos": cell,
		"side": side, "level": level, "leader": false,
	})
	return _commit(next)


func remove(cell: Vector2i) -> bool:
	last_error = ""
	var index := _selected(cell)
	if index < 0:
		return false
	var next := data.duplicate(true)
	next.spawns.remove_at(index)
	return _commit(next)


func move(from: Vector2i, to: Vector2i) -> bool:
	last_error = ""
	var index := _selected(from)
	if index < 0 or from == to or not _empty_cell(to):
		return false
	var next := data.duplicate(true)
	next.spawns[index].pos = to
	return _commit(next)


## gear = null 恢复模板装备，gear = [] 卸下全部。bonus 和 ranks 为完整替换，null 或 {} 清空。
## 变更模板时保留实例 ID，如未同时指定 gear，恢复新模板的默认装备。未保留的装备会丢弃品阶。
func configure(cell: Vector2i, patch: Dictionary) -> bool:
	last_error = ""
	var index := _selected(cell)
	if index < 0:
		return false
	var next := data.duplicate(true)
	var spawn: Dictionary = next.spawns[index]
	if patch.has("unit"):
		if not patch.unit is String or not _db.units.has(patch.unit):
			return _fail("找不到角色模板")
		if patch.unit != spawn.unit:
			spawn.erase("ranks")
			if not patch.has("gear"):
				spawn.erase("gear")
	if patch.has("side") and (not patch.side is int or patch.side not in [0, 1]):
		return _fail("阵营设置无效")
	if patch.has("leader") and not patch.leader is bool:
		return _fail("首领标记无效")
	for key in patch:
		if key not in UNIT_FIELDS:
			return _fail("不能修改这个单位字段")
		var value = patch[key]
		match key:
			"gear":
				if value == null:
					spawn.erase("gear")
				elif value is Array or value is PackedStringArray:
					spawn.gear = Array(value).duplicate(true)
				else:
					return _fail("装备列表有误")
			"bonus", "ranks":
				if value == null or (value is Dictionary and value.is_empty()):
					spawn.erase(key)
				elif value is Dictionary:
					spawn[key] = value.duplicate(true)
				else:
					return _fail("单位加成格式错误" if key == "bonus" else "装备品阶格式错误")
			_:
				spawn[key] = value
	# 所有字段处理完后再核对，保证同时指定模板、装备与品阶时与字典顺序无关。
	if spawn.has("ranks") and (patch.has("ranks") or patch.has("gear")):
		if patch.has("ranks"):
			var problem := Maps.rank_error(spawn, _db)
			if not problem.is_empty():
				return _fail(problem)
		for id in spawn.ranks.keys():
			if spawn.ranks[id] == 0 or (not patch.has("ranks") and id not in spawn.get("gear", [])):
				spawn.ranks.erase(id)
		if spawn.ranks.is_empty():
			spawn.erase("ranks")
	if spawn.leader and (patch.has("leader") or patch.has("side")):
		for other in next.spawns:
			if other.side == spawn.side and other.id != spawn.id:
				other.leader = false
	return _commit(next)


func set_target(cell: Vector2i) -> bool:
	last_error = ""
	if not _inside(cell):
		return false
	if not Maps.passable(data, cell):
		return _fail("请把旗点放在可通行的地块")
	var next := data.duplicate(true)
	next.target = cell
	return _commit(next)


func update(patch: Dictionary) -> bool:
	last_error = ""
	if not _opened():
		return false
	var next := data.duplicate(true)
	for key in patch:
		if key not in MAP_FIELDS:
			return _fail("不能修改这个关卡字段")
		if key == "reward" and (not patch[key] is String or (patch[key] != "" and not _db.gear.has(patch[key]))):
			return _fail("未知奖励装备")
		next[key] = patch[key]
	return _commit(next)


## 左上角固定，新增格子铺草地。裁掉的单位随本次修改一同进入历史。
func resize(width: int, height: int) -> bool:
	last_error = ""
	if not _opened():
		return false
	if mini(width, height) < Maps.MIN_SIDE or maxi(width, height) > Maps.MAX_SIDE:
		return _fail("地图边长需在 %d 到 %d 格之间" % [Maps.MIN_SIDE, Maps.MAX_SIDE])
	if data.width == width and data.height == height:
		return false
	var next := data.duplicate(true)
	next.width = width
	next.height = height
	next.rows = []
	for y in height:
		var row: String = data.rows[y].left(width) if y < data.height else ""
		next.rows.append(row + ".".repeat(width - row.length()))
	for i in range(next.spawns.size() - 1, -1, -1):
		if not Maps.inside(next, next.spawns[i].pos):
			next.spawns.remove_at(i)
	next.target = data.target.clamp(Vector2i.ZERO, Vector2i(width - 1, height - 1))
	return _commit(next)


func _mirror_cell(cell: Vector2i, horizontal: bool) -> Vector2i:
	if horizontal:
		return Vector2i(data.width - 1 - cell.x, cell.y)
	return Vector2i(cell.x, data.height - 1 - cell.y)


func mirror(horizontal: bool) -> bool:
	last_error = ""
	if not _opened():
		return false
	var next := data.duplicate(true)
	if horizontal:
		for y in next.height:
			next.rows[y] = next.rows[y].reverse()
	else:
		next.rows.reverse()
	for spawn in next.spawns:
		spawn.pos = _mirror_cell(spawn.pos, horizontal)
	next.target = _mirror_cell(data.target, horizontal)
	return _commit(next)
