@tool
extends RefCounted
## 将已有 TileMapLayer 按地图坐标逐格取样，不增删地块，不把源场景加入场景树。

const Maps := preload("res://scripts/maps/map_library.gd")
const Catalog := preload("res://scripts/content/catalog.gd")
const ORIGINAL := "res://scenes/battle/battle.tscn"
const SAMPLE_REGION := Rect2i(17, -13, 12, 10)
const DEFAULT_TERRAIN := {0: "d", 1: ".", 2: "s", 3: "~"}
const FORMATION := [
	["captain", 0, Vector2i(6, 7)], ["ranger", 0, Vector2i(4, 8)], ["cleric", 0, Vector2i(7, 9)],
	["raider", 1, Vector2i(5, 4)], ["bowman", 1, Vector2i(4, 1)], ["raider", 1, Vector2i(9, 3)],
]


## mapping 的整数键覆盖地形集 0，Vector2i(地形集, 地形编号) 精确匹配并优先。
## 未绘制用 "empty"，未识别或未设地形用 "unknown"。缺少对应兜底时整次返回 {}。
static func extract(layer: TileMapLayer, region: Rect2i, mapping: Dictionary = {}) -> Dictionary:
	if not is_instance_valid(layer) or layer.tile_set == null:
		return {}
	if mini(region.size.x, region.size.y) < Maps.MIN_SIDE or maxi(region.size.x, region.size.y) > Maps.MAX_SIDE:
		return {}
	if not _valid_mapping(mapping):
		return {}
	var rows := []
	for y in region.size.y:
		var row := ""
		for x in region.size.x:
			var cell := region.position + Vector2i(x, y)
			var symbol := _symbol(layer, cell, mapping)
			if symbol == "":
				return {}
			row += symbol
		rows.append(row)
	var data := Maps.empty(region.size.x, region.size.y)
	data.rows = rows
	return data


static func _valid_mapping(mapping: Dictionary) -> bool:
	for key in mapping:
		if not mapping[key] is String or not Maps.TERRAIN.has(mapping[key]):
			return false
		if key is int and key >= 0:
			continue
		if key is Vector2i and key.x >= 0 and key.y >= 0:
			continue
		if not key is String or key not in ["empty", "unknown"]:
			return false
	return true


static func _symbol(layer: TileMapLayer, cell: Vector2i, mapping: Dictionary) -> String:
	if layer.get_cell_source_id(cell) < 0:
		return mapping.get("empty", "")
	var tile := layer.get_cell_tile_data(cell)
	if tile != null and tile.terrain_set >= 0 and tile.terrain >= 0:
		var key := Vector2i(tile.terrain_set, tile.terrain)
		if mapping.has(key):
			return mapping[key]
		if key.x == 0:
			if mapping.has(key.y):
				return mapping[key.y]
			if DEFAULT_TERRAIN.has(key.y):
				return DEFAULT_TERRAIN[key.y]
	return mapping.get("unknown", "")


## 仅从本项目自带的旧场景获取示例，读取磁盘上的已保存版本。
static func sample_original(region: Rect2i = SAMPLE_REGION, deploy := true, mapping: Dictionary = {}) -> Dictionary:
	if not ResourceLoader.exists(ORIGINAL, "PackedScene"):
		return {}
	var packed := ResourceLoader.load(ORIGINAL, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null:
		return {}
	var layer := _snapshot(packed.get_state())
	if layer == null:
		return {}
	var data := extract(layer, region, mapping)
	layer.free()
	if data.is_empty() or (deploy and not _deploy(data)):
		return {}
	data.name = "石岸驿道"
	data.intro = "斧兵截住了沿河的驿道。让猎手标记前哨，再由盾卫接上重斩，夺回石岸。"
	if not deploy:
		data.intro = ""
	if not Maps.validate(data, Catalog.new(), deploy).is_empty():
		return {}
	return data


## 读取原场景直接保存的两个属性，仅在树外建立临时图层。
## 这样即使用户后来添加了相机控制器或其他游戏脚本，也不会构造整棵场景。
static func _snapshot(state: SceneState) -> TileMapLayer:
	for index in state.get_node_count():
		if state.get_node_type(index) != &"TileMapLayer":
			continue
		if state.get_node_path(index) not in [^"./TileMapLayer", ^"TileMapLayer"]:
			continue
		var tiles: TileSet
		var bytes := PackedByteArray()
		for prop in state.get_node_property_count(index):
			match state.get_node_property_name(index, prop):
				&"tile_set":
					tiles = state.get_node_property_value(index, prop) as TileSet
				&"tile_map_data":
					var value = state.get_node_property_value(index, prop)
					if value is PackedByteArray:
						bytes = value.duplicate()
		if tiles == null or bytes.is_empty():
			return null
		var layer := TileMapLayer.new()
		layer.tile_set = tiles
		layer.tile_map_data = bytes
		return layer
	return null


## 修改原图后，优先保留可用的预设站位，再为受影响的单位寻找最近空格。
## 六人均放在最大的四邻连通陆地上，没有足够位置时放弃取样。
static func _deploy(data: Dictionary) -> bool:
	var land := _largest_land(data)
	if land.size() < FORMATION.size():
		return false
	var cells := []
	for entry in FORMATION:
		if land.has(entry[2]):
			cells.append(entry[2])
			land.erase(entry[2])
		else:
			cells.append(null)
	for i in FORMATION.size():
		var entry: Array = FORMATION[i]
		if cells[i] == null:
			var best: int = data.width + data.height
			for cell in land:
				var delta: Vector2i = (cell - entry[2]).abs()
				if delta.x + delta.y < best:
					cells[i] = cell
					best = delta.x + delta.y
			land.erase(cells[i])
		data.spawns.append({
			"id": "%s_%d" % [entry[0], i], "unit": entry[0], "side": entry[1],
			"level": 1, "leader": false, "pos": cells[i],
		})
	return true


static func _largest_land(data: Dictionary) -> Dictionary:
	var seen := {}
	var largest := {}
	for y in data.height:
		for x in data.width:
			var start := Vector2i(x, y)
			if seen.has(start) or not Maps.passable(data, start):
				continue
			var land := {}
			var todo := [start]
			while not todo.is_empty():
				var cell: Vector2i = todo.pop_back()
				if seen.has(cell) or not Maps.passable(data, cell):
					continue
				seen[cell] = true
				land[cell] = true
				for step in Maps.ORTHO:
					todo.append(cell + step)
			if land.size() > largest.size():
				largest = land
	return largest
