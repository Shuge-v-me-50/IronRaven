@tool
extends RefCounted
## 关卡的唯一读写边界。随游戏发行的是 Godot 资源，用户分享只接受纯数据 JSON。
## 既可保存尚未布兵的草稿，也可在启动试战之前执行更严格的校验。

const Field = preload("res://scripts/maps/battlefield.gd")
const BOOK = preload("res://data/campaign.tres")
static var CONTRACTS: Array:
	get: return BOOK.ids()
const DIR := "user://maps/"
const MIN_SIDE := 4
const MAX_SIDE := 18
const UNIT_LIMIT := 32
const TERRAIN := {
	".": ["草地", "消耗 1"],
	"d": ["泥路", "消耗 1"],
	"g": ["灌木", "消耗 2 · 减伤 1"],
	"s": ["石台", "消耗 1 · 增伤 1"],
	"b": ["木桥", "消耗 1"],
	"~": ["河水", "无法通行 · 可射击"],
	"#": ["巨石", "阻挡移动与视线"],
	"t": ["树木", "阻挡移动与视线"],
	"r": ["断柱", "阻挡移动与视线"],
}
const BIOMES := {"river": "翠河", "amber": "金秋", "mist": "薄暮"}
const GOALS := {"eliminate": "歼灭敌军", "leader": "击败首领", "capture": "占领据点"}
const STATS := {"hp": "生命", "atk": "攻击", "def": "防御", "spd": "速度", "mov": "移动"}
const BLOCKED := "~#tr"
const ORTHO := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
var last_error := ""
var directory := DIR


static func builtin(id: String) -> Dictionary:
	if not id.is_valid_ascii_identifier():
		return {}
	var assigned = BOOK.find_field(id)
	if assigned is Field:
		return assigned.record()
	var path := "res://data/maps/%s.tres" % id
	if not ResourceLoader.exists(path):
		return {}
	var value = load(path)
	if value is Field:
		return value.record()
	return {}


## 练习模板独立于战役。按文件名排序，作者可直接往目录添加地图资源。
static func drills(db) -> Array:
	var directory_path := "res://data/drills/"
	var result := []
	var files := ResourceLoader.list_directory(directory_path)
	files.sort()
	for file in files:
		if file.get_extension() != "tres":
			continue
		var source = ResourceLoader.load(directory_path + file)
		if source is Field:
			var map: Dictionary = source.record()
			if validate(map, db).is_empty():
				result.append(map)
	return result


static func empty(width := 9, height := 9) -> Dictionary:
	width = clampi(width, MIN_SIDE, MAX_SIDE)
	height = clampi(height, MIN_SIDE, MAX_SIDE)
	var rows := []
	rows.resize(height)
	rows.fill(".".repeat(width))
	return {
		"id": make_id(), "name": "新战场", "intro": "", "biome": "river",
		"width": width, "height": height, "rows": rows, "limit": 0,
		"target": Vector2i(width / 2, height / 2), "objective": "eliminate",
		"reward": "", "spawns": [],
	}


static func make_id() -> String:
	return "map_%s_%04x" % [int(Time.get_unix_time_from_system()), randi() % 65536]


static func inside(data: Dictionary, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < data.width and cell.y < data.height


static func at(data: Dictionary, cell: Vector2i) -> String:
	if not inside(data, cell):
		return "~"
	return data.rows[cell.y][cell.x]


static func passable(data: Dictionary, cell: Vector2i) -> bool:
	return inside(data, cell) and not BLOCKED.contains(at(data, cell))


static func spawn_at(data: Dictionary, cell: Vector2i) -> int:
	for i in data.spawns.size():
		if data.spawns[i].pos == cell:
			return i
	return -1


static func goal_text(data: Dictionary) -> String:
	match data.objective:
		"leader":
			return "击败敌方首领"
		"capture":
			return "在旗点结束行动"
	return "歼灭所有敌军"


## 调用方已经核实角色模板。品阶只可作用于已穿戴装备，包含未覆写的模板默认装备。
static func rank_error(spawn: Dictionary, db) -> String:
	if not spawn.get("ranks") is Dictionary:
		return "装备品阶必须是装备编号与整数的对应表"
	var worn = spawn.get("gear", db.units[spawn.unit].gear)
	if not (worn is Array or worn is PackedStringArray):
		return "装备列表有误"
	for id in spawn.ranks:
		if not id is String or not db.gear.has(id):
			return "装备品阶含有未知装备"
		if id not in worn or not db.can_equip(spawn.unit, id):
			return "无法为未穿戴的%s设置品阶" % db.gear[id].name
		var rank = spawn.ranks[id]
		if not rank is int or rank < 0 or rank > db.MAX_RANK:
			return "装备品阶应为 0 至 %d 的整数" % db.MAX_RANK
		if rank > 0 and not db.can_forge(id):
			return "%s 不能提升品阶" % db.gear[id].name
	return ""


static func validate(data: Dictionary, db, playable := true) -> Array[String]:
	var errors: Array[String] = []
	if data.is_empty() or typeof(data.get("width")) != TYPE_INT or typeof(data.get("height")) != TYPE_INT:
		return ["地图数据缺失"]
	if data.width < MIN_SIDE or data.height < MIN_SIDE or data.width > MAX_SIDE or data.height > MAX_SIDE:
		return ["地图边长需在 %d 到 %d 格之间" % [MIN_SIDE, MAX_SIDE]]
	if not data.get("rows") is Array or data.rows.size() != data.height:
		return ["地形行数有误"]
	for y in data.height:
		var row = data.rows[y]
		if not row is String or row.length() != data.width:
			return ["第 %d 行与地图宽度不匹配" % (y + 1)]
		for c in row:
			if not TERRAIN.has(c):
				return ["第 %d 行包含未知地形" % (y + 1)]
	if not data.get("name") is String or data.name.strip_edges().is_empty() or data.name.length() > 24:
		errors.append("请填写 1 至 24 字的关卡名")
	if not data.get("id") is String or not data.id.is_valid_ascii_identifier() or data.id.length() > 64:
		errors.append("关卡 ID 无效")
	if not BIOMES.has(data.get("biome")) or not GOALS.has(data.get("objective")):
		errors.append("目标类型或环境无效")
		return errors
	if not data.get("intro") is String or data.intro.length() > 320:
		errors.append("关卡简介最多 320 字")
	if not data.get("reward", "") is String or (data.get("reward", "") != "" and not db.gear.has(data.reward)):
		errors.append("找不到关卡奖励装备")
	if not data.get("limit") is int or data.limit < 0 or data.limit > 999:
		errors.append("行动上限应介于 0 和 999 之间")
	if not data.get("target") is Vector2i or not inside(data, data.target):
		errors.append("据点坐标有误")
	elif playable and data.get("objective") == "capture" and not passable(data, data.target):
		errors.append("请把旗点移到可通行的地块")
	if not data.get("spawns") is Array or data.spawns.size() > UNIT_LIMIT:
		errors.append("单关最多 %d 名角色" % UNIT_LIMIT)
		return errors
	var ids := {}
	var positions := {}
	var counts := [0, 0]
	var leaders := 0
	for s in data.spawns:
		if not s is Dictionary or not s.get("pos") is Vector2i or not s.get("side") is int or s.side not in [0, 1]:
			errors.append("无效的角色坐标或阵营")
			continue
		if not s.get("id") is String or s.id.length() > 64 or not s.id.is_valid_ascii_identifier() or ids.has(s.id):
			errors.append("单位 ID 无效或重复")
			continue
		ids[s.id] = true
		if not s.get("unit") is String or not db.units.has(s.unit):
			errors.append("找不到 %s 的角色模板" % s.id)
			continue
		if not s.get("level") is int or s.level < 1 or s.level > 20 or not s.get("leader") is bool:
			errors.append("角色等级或首领标志无效")
			continue
		if not passable(data, s.pos) or positions.has(s.pos):
			errors.append("%s 的出生点被阻挡" % db.units[s.unit].name)
		positions[s.pos] = true
		if s.has("bonus"):
			if not s.bonus is Dictionary:
				errors.append("单位加成格式错误")
			else:
				for k in s.bonus:
					if not STATS.has(k) or not s.bonus[k] is int or absi(s.bonus[k]) > 99:
						errors.append("单位加成不合法")
						break
		if s.has("gear"):
			if not s.gear is Array or s.gear.size() > 3:
				errors.append("装备列表有误")
			else:
				var slots := {}
				for g in s.gear:
					if not g is String or not db.gear.has(g) or not db.can_equip(s.unit, g) or slots.has(db.gear[g].slot):
						errors.append("%s 的装备不适用或槽位冲突" % db.units[s.unit].name)
						break
					slots[db.gear[g].slot] = true
		if s.has("ranks"):
			var problem := rank_error(s, db)
			if not problem.is_empty():
				errors.append("%s  ·  %s" % [s.id, problem])
		counts[s.side] += 1
		if s.leader and s.side == 1:
			leaders += 1
	if playable:
		if counts.min() == 0:
			errors.append("请至少部署一名佣兵与一名敌军")
		if data.get("objective") == "leader" and leaders != 1:
			errors.append("请指定一名敌军为首领")
	return errors


## 目标和路径只发出提示。隔河对射关卡仍可正常试玩。
static func isolated(data: Dictionary) -> bool:
	var visited := {}
	var todo := []
	for s in data.spawns:
		if s.side == 0:
			todo.append(s.pos)
	while not todo.is_empty():
		var p: Vector2i = todo.pop_back()
		if visited.has(p):
			continue
		visited[p] = true
		for step in ORTHO:
			var other: Vector2i = p + step
			if passable(data, other) and not visited.has(other):
				todo.append(other)
	if data.objective == "capture" and not visited.has(data.target):
		return true
	for s in data.spawns:
		if s.side == 1 and not visited.has(s.pos):
			return true
	return false


static func encode(data: Dictionary) -> String:
	var obj := data.duplicate(true)
	obj.format = 1
	obj.target = [data.target.x, data.target.y]
	for s in obj.spawns:
		s.pos = [s.pos.x, s.pos.y]
	return JSON.stringify(obj, "\t", true)


static func _coord(a) -> Vector2i:
	if a is Array and a.size() == 2 and _whole(a[0]) and _whole(a[1]):
		return Vector2i(int(a[0]), int(a[1]))
	return Vector2i(-1, -1)


static func _whole(n) -> bool:
	return (n is int or n is float) and n >= -99999 and n <= 99999 and float(int(n)) == float(n)


func decode(source: String, db) -> Dictionary:
	last_error = "文件格式无效或不是受支持的关卡"
	if source.length() > 256000:
		return {}
	var parser := JSON.new()
	if parser.parse(source) != OK:
		return {}
	var d = parser.data
	if not d is Dictionary or not _whole(d.get("format")) or int(d.format) != 1 or not d.get("spawns") is Array:
		return {}
	if not d.get("reward", "") is String:
		return {}
	d.reward = d.get("reward", "")
	d.erase("format")
	d.target = _coord(d.get("target"))
	for k in ["width", "height", "limit"]:
		if not _whole(d.get(k)):
			return {}
		d[k] = int(d[k])
	for s in d.spawns:
		if not s is Dictionary or not _whole(s.get("side")) or not _whole(s.get("level")):
			return {}
		s.pos = _coord(s.get("pos"))
		s.side = int(s.side)
		s.level = int(s.level)
		if s.get("bonus") is Dictionary:
			for k in s.bonus:
				if not _whole(s.bonus[k]):
					return {}
				s.bonus[k] = int(s.bonus[k])
		if s.get("ranks") is Dictionary:
			for k in s.ranks:
				if not _whole(s.ranks[k]):
					last_error = "装备品阶应为 0 至 %d 的整数" % db.MAX_RANK
					return {}
				s.ranks[k] = int(s.ranks[k])
	var errors := validate(d, db, false)
	if not errors.is_empty():
		last_error = errors[0]
		return {}
	last_error = ""
	return d


func save_map(data: Dictionary, db) -> bool:
	var errors := validate(data, db, false)
	if not errors.is_empty():
		last_error = errors[0]
		return false
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory)) != OK:
		last_error = "无法创建地图文件夹"
		return false
	var file_name: String = directory.path_join(data.id + ".json")
	var temp := file_name + ".part"
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if not f:
		last_error = "无法写入草稿"
		return false
	f.store_string(encode(data))
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if not ok or DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(file_name)) != OK:
		last_error = "保存失败，原有草稿未覆盖"
		return false
	last_error = ""
	return true


func read_map(file_name: String, db) -> Dictionary:
	last_error = "无法读取关卡文件"
	if file_name != file_name.get_file() or not file_name.ends_with(".json"):
		return {}
	var f := FileAccess.open(directory.path_join(file_name), FileAccess.READ)
	if f == null:
		return {}
	if f.get_length() > 256000:
		last_error = "文件超过 250 KiB，请使用工坊导出的 JSON"
		return {}
	var d := decode(f.get_as_text(), db)
	# 文件改名或与别的地图同名时，后续保存不会覆盖 JSON 中自带的原 ID。
	if not d.is_empty():
		var stem := file_name.get_basename()
		if stem.is_valid_ascii_identifier() and stem.length() <= 64 and stem not in CONTRACTS:
			d.id = stem
		else:
			d.id = make_id()
	return d


func library(db, rejected: Array = []) -> Array:
	var result := []
	rejected.clear()
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(directory)):
		return result
	for file_name in DirAccess.get_files_at(directory):
		if file_name.ends_with(".json"):
			var d := read_map(file_name, db)
			if not d.is_empty():
				result.append({"map": d, "file": file_name, "time": FileAccess.get_modified_time(directory.path_join(file_name))})
			else:
				rejected.append({"file": file_name, "error": last_error})
	result.sort_custom(func(a, b): return a.time > b.time)
	return result


func export_resource(data: Dictionary, db, path: String) -> Error:
	var errors := validate(data, db)
	if not errors.is_empty():
		last_error = errors[0]
		return ERR_INVALID_DATA
	var field := Field.new()
	field.configure(data)
	# 先验证可写与实际内容，避免导出中断时破坏上次可用的关卡。
	if path.get_extension() != "tres":
		last_error = "请使用 .tres 扩展名"
		return ERR_INVALID_PARAMETER
	var temp := path.get_basename() + ".writing_" + str(Time.get_ticks_usec()) + ".tres"
	var result := ResourceSaver.save(field, temp)
	if result == OK:
		result = DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(path))
	if result != OK:
		if FileAccess.file_exists(temp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
		last_error = "无法导出关卡资源"
	else:
		last_error = ""
	return result
