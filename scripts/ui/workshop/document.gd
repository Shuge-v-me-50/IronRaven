extends RefCounted
## 工坊文档。只用地图库的 JSON 读写接口，内置地图一律编辑副本。

const Maps := preload("res://scripts/maps/map_library.gd")
const Session := preload("res://scripts/maps/edit_session.gd")
const Battle := preload("res://scripts/combat/battle.gd")
const WALK := "@move"

var ed: Session
var library := Maps.new()
var units := {}
var counts := [0, 0]
var issues: Array[String] = []
var disconnected := false
var last_error := ""
var saved := false
var created := false
var _db
var _preview: Battle
var _ranges := {}
var _timeline := []
var _catalog_issues: Array[String] = []


func _init(db) -> void:
	_db = db
	ed = Session.new(db)


func start(info: Dictionary) -> void:
	if info.get("session") is Session:
		ed = info.session
		saved = info.get("view", {}).get("saved", false)
		created = info.get("view", {}).get("created", false)
		refresh()
		return
	var fallback := Maps.builtin(Maps.CONTRACTS[0]) if not Maps.CONTRACTS.is_empty() else Maps.empty()
	var initial: Dictionary = info.get("map", fallback)
	# 从已存储的 Godot 资源回到编辑时总是先分离副本，避免覆盖同名本地草稿。
	if initial.is_empty() or not load_map(initial, true):
		load_map(Maps.empty(), false)


func refresh(check_catalog := true) -> void:
	_preview = null
	_ranges = {}
	_timeline = []
	units = {}
	counts = [0, 0]
	for spawn in ed.data.spawns:
		var unit: Dictionary = _db.resolve_unit(spawn)
		if not unit.is_empty():
			units[spawn.id] = unit
			counts[spawn.side] += 1
	issues = ed.errors()
	# 地图内的编辑不会修改仓库。载入文档及进入检查、试战时再核对外部内容。
	if check_catalog:
		_catalog_issues = _db.validate()
	issues.append_array(_catalog_issues)
	disconnected = issues.is_empty() and Maps.isolated(ed.data)


## 只有查看开局顺序或范围时才构建模拟器。地图发生变化后丢弃预览，避免绘制时反复寻路。
func _simulation() -> Battle:
	if not issues.is_empty():
		return null
	if _preview == null:
		_preview = Battle.new()
		_preview.setup(ed.data, units.values(), _db.skills)
	return _preview


func opening_order() -> Array:
	var sim := _simulation()
	if sim != null and _timeline.is_empty():
		_timeline = sim.timeline(6)
	return _timeline


func overlay(id: String, key: String) -> Dictionary:
	if key == "" or not units.has(id) or not issues.is_empty():
		return {}
	if not _ranges.has(id):
		_ranges[id] = {}
	if _ranges[id].has(key):
		return _ranges[id][key]
	var sim := _simulation()
	var options := {}
	if key == WALK:
		options.reachable = sim.reachable(id)
	elif key in units[id].skills and _db.skills.has(key):
		var origin: Vector2i = units[id].pos
		options.coverage = sim.skill_cells_from(id, key, origin)
		options.friendly = _db.skills[key].target != "enemy"
		options.targets = []
		for unit in units.values():
			if not sim.preview_from(id, key, origin, unit.pos).is_empty():
				options.targets.append(unit.pos)
	_ranges[id][key] = options
	return options


func _unique_id() -> String:
	var key := Maps.make_id()
	while FileAccess.file_exists(library.directory.path_join(key + ".json")) or key == ed.data.get("id", ""):
		key = Maps.make_id()
	return key


func load_map(map: Dictionary, fork: bool, from_file := false) -> bool:
	last_error = ""
	var data := map.duplicate(true)
	if fork or data.get("id", "") in Maps.CONTRACTS:
		data.id = _unique_id()
	if not ed.open(data):
		last_error = ed.last_error
		return false
	saved = from_file and not fork and FileAccess.file_exists(json_path())
	created = false
	refresh()
	return true


func create(title: String, width: int, height: int, biome: String) -> bool:
	var data := Maps.empty(width, height)
	data.id = _unique_id()
	data.name = title
	data.biome = biome
	if not load_map(data, false):
		return false
	created = true
	return true


func needs_prompt() -> bool:
	return created or ed.dirty()


func json_path() -> String:
	return library.directory.path_join(ed.data.id + ".json")


func resource_path() -> String:
	return library.directory.path_join(ed.data.id + ".tres")


func save() -> bool:
	last_error = ""
	ed.end_stroke()
	if not library.save_map(ed.data, _db):
		last_error = library.last_error
		return false
	ed.mark_saved()
	saved = true
	created = false
	return true


## 写成功后才切换文档，以免写盘失败丢失历史。
func save_as(title: String) -> bool:
	last_error = ""
	var copy := ed.data.duplicate(true)
	copy.id = _unique_id()
	copy.name = title
	if not library.save_map(copy, _db):
		last_error = library.last_error
		return false
	return load_map(copy, false, true)


func ensure_directory() -> bool:
	last_error = ""
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(library.directory))
	if err != OK:
		last_error = "无法创建地图目录"
		return false
	return true


func export_tres() -> bool:
	if not ensure_directory():
		return false
	var result := library.export_resource(ed.data, _db, resource_path())
	if result != OK:
		last_error = library.last_error if result == ERR_INVALID_DATA else "无法写入地图资源"
		return false
	return true


## 每个装备部位仅保留一件，卸下最后一件时保留显式空列表。
func wear(cell: Vector2i, slot: String, gear_id: String) -> bool:
	var spawn := ed.spawn_at(cell)
	if spawn.is_empty():
		return false
	var loadout := []
	for id in spawn.get("gear", _db.units[spawn.unit].gear):
		if _db.gear[id].slot != slot:
			loadout.append(id)
	if not gear_id.is_empty():
		loadout.append(gear_id)
	return ed.configure(cell, {"gear": loadout})


func set_gear_rank(cell: Vector2i, gear_id: String, rank: int) -> bool:
	var ranks: Dictionary = ed.spawn_at(cell).get("ranks", {})
	ranks[gear_id] = rank
	return ed.configure(cell, {"ranks": ranks})


func bonus(cell: Vector2i, stat: String, value: int) -> bool:
	var spawn := ed.spawn_at(cell)
	var patch: Dictionary = spawn.get("bonus", {})
	if value == 0:
		patch.erase(stat)
	else:
		patch[stat] = value
	return ed.configure(cell, {"bonus": patch})


func crop_count(width: int, height: int) -> int:
	var total := 0
	for spawn in ed.data.spawns:
		if spawn.pos.x >= width or spawn.pos.y >= height:
			total += 1
	return total


func copy_title() -> String:
	return ed.data.name.left(19).strip_edges() + " · 副本"
