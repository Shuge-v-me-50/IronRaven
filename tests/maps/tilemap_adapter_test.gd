extends SceneTree
## 原图与内存中独立创建的真实 TileMapLayer 均只读取样，不调用保存。

const Adapter := preload("res://scripts/maps/tilemap_adapter.gd")
const Maps := preload("res://scripts/maps/map_library.gd")
const Catalog := preload("res://scripts/content/catalog.gd")
const Battle := preload("res://scripts/combat/battle.gd")
const Board := preload("res://scripts/view/board.gd")
const CROP := Rect2i(-5, 2, 5, 4)
const PITCH := Vector2i(32, 16)
const SYMBOLS := ["d", ".", "s", "~"]

var db := Catalog.new()
var failures := 0
var checks := 0


func _initialize() -> void:
	for test in [_constructed, _fallback, _snapshot, _formation, _original]:
		_check(test.call() == true, "completed " + str(test.get_method()))
	print("TileMap adapter: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)


## 覆盖负坐标、不同地形集、已绘制但未指定地形的图块和未绘制格。
func _fixture() -> TileMapLayer:
	var tiles := TileSet.new()
	tiles.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	tiles.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	tiles.tile_size = PITCH
	tiles.add_terrain_set()
	for i in 5:
		tiles.add_terrain(0)
	tiles.add_terrain_set()
	tiles.add_terrain(1)
	var atlas := TileSetAtlasSource.new()
	atlas.texture_region_size = PITCH
	var image := Image.create(7 * PITCH.x, PITCH.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	atlas.texture = ImageTexture.create_from_image(image)
	tiles.add_source(atlas, 0)
	for index in 7:
		var pos := Vector2i(index, 0)
		atlas.create_tile(pos)
		var tile := atlas.get_tile_data(pos, 0)
		if index < 5:
			tile.terrain_set = 0
			tile.terrain = index
		elif index == 5:
			tile.terrain_set = 1
			tile.terrain = 0
	var layer := TileMapLayer.new()
	layer.tile_set = tiles
	layer.position = Vector2(632, -489)
	layer.rotation = 0.1
	layer.scale = Vector2(1.25, 2.0)
	var pattern := ["01123", "30110", "11122", "02033"]
	for y in CROP.size.y:
		for x in CROP.size.x:
			layer.set_cell(CROP.position + Vector2i(x, y), 0, Vector2i(int(pattern[y][x]), 0))
	return layer


func _constructed() -> bool:
	var layer := _fixture()
	var before := layer.tile_map_data.duplicate()
	var pose := layer.transform
	var data := Adapter.extract(layer, CROP)
	_check(not data.is_empty(), "constructed layer extracted")
	_check(data.rows == ["d..s~", "~d..d", "...ss", "dsd~~"], "columns and rows kept in place")
	_check(data.width == 5 and data.height == 4 and data.spawns.is_empty(), "draft dimensions")
	_check(Maps.validate(data, db, false).is_empty(), "valid terrain draft")
	_check(not Maps.validate(data, db).is_empty(), "draft has no invented units")
	var mapping := {1: "g", 3: "b", Vector2i(0, 3): "r"}
	var previous := mapping.duplicate(true)
	var custom := Adapter.extract(layer, CROP, mapping)
	_check(custom.rows == ["dggsr", "rdggd", "gggss", "dsdrr"], "partial overrides with precise key priority")
	custom.rows.clear()
	_check(previous == mapping and data.rows.size() == 4, "independent copies")
	_check(Adapter.extract(layer, CROP).rows == data.rows, "repeatable geometry")
	_check(before == layer.tile_map_data and layer.transform == pose, "input untouched")
	_check(layer.map_to_local(Vector2i.RIGHT) - layer.map_to_local(Vector2i.ZERO) == Vector2(16, 8), "fixture x axis")
	_check(layer.map_to_local(Vector2i.DOWN) - layer.map_to_local(Vector2i.ZERO) == Vector2(-16, 8), "fixture y axis")
	layer.free()
	return true


func _fallback() -> bool:
	var no_set := TileMapLayer.new()
	_check(Adapter.extract(null, CROP) == {}, "no layer")
	_check(Adapter.extract(no_set, CROP, {"empty": "."}) == {}, "no tileset")
	no_set.free()
	var layer := _fixture()
	for invalid in [Rect2i(0, 0, -4, 4), Rect2i(0, 0, 4, 3), Rect2i(0, 0, 19, 6), Rect2i(0, 0, 6, 19)]:
		_check(Adapter.extract(layer, invalid, {"empty": "."}) == {}, "reject invalid size " + str(invalid))
	for invalid in [{0: "?"}, {0: "gg"}, {"bad": "."}, {1: 1}, {-1: "b"}, {Vector2i(-1, 0): "."}]:
		_check(Adapter.extract(layer, CROP, invalid) == {}, "reject invalid mapping " + str(invalid))
	var origin := CROP.position
	layer.erase_cell(origin)
	_check(Adapter.extract(layer, CROP) == {}, "empty cell rejected")
	_check(Adapter.extract(layer, CROP, {"unknown": "s"}) == {}, "unknown excludes empty cells")
	_check(Adapter.extract(layer, CROP, {"empty": "~"}).rows[0] == "~..s~", "empty replacement")
	layer.set_cell(origin, 0, Vector2i(4, 0))
	_check(Adapter.extract(layer, CROP) == {}, "unknown terrain ID rejected")
	_check(Adapter.extract(layer, CROP, {4: "t"}).rows[0] == "t..s~", "map additional terrain")
	layer.set_cell(origin, 0, Vector2i(5, 0))
	_check(Adapter.extract(layer, CROP, {0: "s"}) == {}, "set 1 does not inherit set 0")
	_check(Adapter.extract(layer, CROP, {Vector2i(1, 0): "#"}).rows[0] == "#..s~", "precise terrain set")
	layer.set_cell(origin, 0, Vector2i(6, 0))
	_check(Adapter.extract(layer, CROP, {"empty": "g"}) == {}, "tile without terrain is not empty")
	_check(Adapter.extract(layer, CROP, {"unknown": "g"}).rows[0] == "g..s~", "unknown terrain replacement")
	layer.erase_cell(origin + Vector2i.RIGHT)
	var before := layer.tile_map_data.duplicate()
	_check(Adapter.extract(layer, CROP, {"unknown": "g", "empty": "b"}).rows[0] == "gb.s~", "mixed fallbacks")
	_check(before == layer.tile_map_data, "fallback does not fill the source")
	var limit := Adapter.extract(layer, Rect2i(22, -33, 18, 18), {"empty": "d"})
	_check(limit.rows.size() == 18 and limit.rows[17] == "d".repeat(18), "largest accepted empty crop")
	layer.free()
	return true


func _snapshot() -> bool:
	var owner := Node2D.new()
	var scene := PackedScene.new()
	_check(scene.pack(owner) == OK and Adapter._snapshot(scene.get_state()) == null, "absent layer")
	var layer := _fixture()
	layer.name = "TileMapLayer"
	owner.add_child(layer)
	layer.owner = owner
	_check(scene.pack(owner) == OK, "pack fixture")
	var copy := Adapter._snapshot(scene.get_state())
	_check(copy != null and not copy.is_inside_tree(), "standalone snapshot")
	_check(Adapter.extract(copy, CROP).rows == Adapter.extract(layer, CROP).rows, "snapshot from scene properties")
	copy.free()
	layer.name = "AnotherLayer"
	_check(scene.pack(owner) == OK and Adapter._snapshot(scene.get_state()) == null, "ignore unrelated layers")
	layer.name = "TileMapLayer"
	layer.clear()
	_check(scene.pack(owner) == OK, "pack blank layer")
	copy = Adapter._snapshot(scene.get_state())
	_check(Adapter.extract(copy, CROP) == {}, "blank source layer has no default sample")
	if copy != null:
		copy.free()
	owner.free()
	return true


func _formation() -> bool:
	var field := Maps.empty(12, 10)
	field.rows.fill("~".repeat(12))
	field.rows[1] = "....~~~~~~~~"
	field.rows[9] = "......~~~~~~"
	var before: Array = field.rows.duplicate()
	_check(Adapter._deploy(field), "relocate onto six connected cells")
	_check(field.rows == before and field.spawns.size() == 6, "deployment leaves terrain alone")
	_check(Maps.validate(field, db).is_empty() and not Maps.isolated(field), "relocated all valid")
	for spawn in field.spawns:
		_check(spawn.pos.y == 9, "select largest component")
	var flooded := Maps.empty(12, 10)
	flooded.rows.fill("~".repeat(12))
	flooded.rows[3] = ".....~~~~~~~"
	_check(not Adapter._deploy(flooded) and flooded.spawns.is_empty(), "refuse too few dry cells")
	return true


func _original() -> bool:
	# 用户可以调整或移除原场景。缺失场景时只验证空返回，不依赖历史地图的固定行内容。
	if not ResourceLoader.exists(Adapter.ORIGINAL, "PackedScene"):
		_check(Adapter.sample_original() == {}, "missing scene")
		print("Original scene absent, tested graceful fallback.")
		return true
	var bytes := FileAccess.get_file_as_bytes(Adapter.ORIGINAL) if FileAccess.file_exists(Adapter.ORIGINAL) else PackedByteArray()
	var world := (load(Adapter.ORIGINAL) as PackedScene).instantiate()
	var layer := world.get_node_or_null("TileMapLayer") as TileMapLayer
	if layer == null or layer.tile_set == null:
		_check(Adapter.sample_original() == {}, "missing source layer")
		world.free()
		return true
	var region := Adapter.SAMPLE_REGION
	var before := layer.tile_map_data.duplicate()
	var sampled := Adapter.sample_original()
	var expected := []
	var unknown := false
	var counts := {}
	for y in region.size.y:
		var row := ""
		for x in region.size.x:
			var pos := region.position + Vector2i(x, y)
			var tile := layer.get_cell_tile_data(pos)
			if not tile or tile.terrain_set != 0 or tile.terrain < 0 or tile.terrain >= SYMBOLS.size():
				unknown = true
				continue
			var glyph: String = SYMBOLS[tile.terrain]
			counts[glyph] = counts.get(glyph, 0) + 1
			row += glyph
		expected.append(row)
	_check(layer.tile_map_data == before, "scene instance untouched")
	if not bytes.is_empty():
		_check(FileAccess.get_file_as_bytes(Adapter.ORIGINAL) == bytes, "scene file unchanged")
	if unknown:
		_check(sampled == {}, "edited source incomplete")
		world.free()
		return true
	if sampled.is_empty():
		var check := Maps.empty(region.size.x, region.size.y)
		check.rows = expected
		_check(not Adapter._deploy(check), "skip original only when impossible to deploy")
		world.free()
		return true
	_check(sampled.rows == expected and sampled.width == 12 and sampled.height == 10, "all 120 source cells in natural order")
	_check(Maps.validate(sampled, db).is_empty() and not Maps.isolated(sampled), "legal original sample")
	_check(Maps.new().decode(Maps.encode(sampled), db) == sampled, "JSON round trip")
	var source_origin := layer.map_to_local(region.position)
	var dx := layer.map_to_local(region.position + Vector2i.RIGHT) - source_origin
	var dy := layer.map_to_local(region.position + Vector2i.DOWN) - source_origin
	if layer.tile_set.tile_layout == TileSet.TILE_LAYOUT_DIAMOND_DOWN:
		var view := Board.new()
		view.frame(sampled, Rect2(18, 149, 1000, 579), {})
		var start := view.point(Vector2i.ZERO)
		var result_x := view.point(Vector2i.RIGHT) - start
		var result_y := view.point(Vector2i.DOWN) - start
		_check(dx.sign() == result_x.sign() and dy.sign() == result_y.sign(), "source axes agree with board")
		if layer.tile_set.tile_size == PITCH:
			_check(dx == Vector2(16, 8) and dy == Vector2(-16, 8), "original tile pitch")
	print("Sample region ", region, " tiles ", counts, " source axes ", dx, " ", dy)
	world.free()
	var second := Adapter.sample_original()
	_check(second.spawns == sampled.spawns and second.rows == sampled.rows, "stable extraction")
	return _duel(sampled)


func _duel(sampled: Dictionary) -> bool:
	var roster := []
	var sides := [0, 0]
	for spawn in sampled.spawns:
		sides[spawn.side] += 1
		roster.append(db.resolve_unit(spawn))
	_check(sides == [3, 3], "three per side")
	var sim := Battle.new()
	sim.setup(sampled, roster, db.skills)
	var actions := 0
	var combos := 0
	var opening := []
	while sim.result == "" and actions < 250:
		var plan := sim.plan_ai()
		if opening.size() < 5:
			opening.append(sim.active + " " + plan.skill + " " + str(plan.target))
		if plan.dest != sim.units[sim.active].pos and not sim.move_to(plan.dest):
			return false
		if plan.skill == "":
			if not sim.wait_turn():
				return false
		elif not sim.act(plan.skill, plan.target):
			return false
		for event in sim.events:
			combos += int(event.get("combo", false))
		actions += 1
	print("Opening ", opening)
	print("Original sample result=", sim.result, " actions=", actions, " combos=", combos)
	_check(sim.result in ["win", "lose"] and actions > 0, "AI completes trial")
	return true
