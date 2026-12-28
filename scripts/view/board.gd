@tool
extends RefCounted
## 俯瞰棋盘展示层。坐标运算仅在这里发生，所有战斗、编辑命令均使用整数格。
## 渲染输入是只读的。offsets、flash、facing 只影响表现，移动中也不会改变规则快照。

const Maps = preload("res://scripts/maps/map_library.gd")
const NO_CELL := Vector2i(-1, -1)
const GROUND := {
	".": "grass_0", "d": "dirt_0", "g": "brush_1", "s": "stone_2",
	"b": "bridge_base_y", "~": "water_2", "#": "grass_2", "t": "grass_1", "r": "stone_0",
}
const OBSTACLES := {"#": "boulder", "t": "oak", "r": "rune_pillar"}
const FLAT := {
	".": "95b970", "d": "c7a072", "g": "427557", "s": "8a9b9d", "b": "bd8146", "~": "267592",
	"#": "4c5962", "t": "1f5944", "r": "536573",
}
const RIVER := Color("75dac9")
const CORAL := Color("fe745f")
const AMBER := Color("ffcf65")
const WHITE := Color("fff2c2")
const NORMAL := Color.WHITE
const DBASE := "grove/tiles/"
const DPROP := "grove/props/"
const HERO_SCALE := {"captain": 37, "raider": 35, "cleric": 36, "ranger": 35,
	"duelist": 35, "baron": 42, "hexer": 37, "bowman": 35}
const FOLIAGE := ["oak", "pine", "fir", "willow"]
const FLOWERS := ["daisies", "violets", "pebbles", "grass", "fern", "mushrooms"]
const STATUS_COLOR := {"mark": "ffbb6a", "break": "f86b61", "burn": "f59342", "guard": "62cbff", "slow": "c494fa"}
const STATUS_ICON := {"mark":"mark","break":"axe","guard":"shield","burn":"fire","slow":"bolt"}

var scale := 2.0
var origin := Vector2.ZERO
var center := Vector2.ZERO
var view_size := Vector2.ZERO
var _map := {}
var _opts := {}
var _time := 0.0
var _biome := "river"
var _flat := false
var _edit := false
var _preview := false
var _tiles := []
var _last_dims := Vector2i.ZERO
var _actor_bounds := {}
var _now_selected := ""
var _pulsing := 0.0
var _props := []
var _tints := {"river": Color.WHITE, "amber": Color("ffddb0"), "mist": Color("b7c7db")}


func frame(map: Dictionary, area: Rect2, opts: Dictionary) -> void:
	var dims := Vector2i(map.width, map.height)
	_flat = opts.get("flat", false)
	var w := (dims.x + dims.y) * 24 if not _flat else dims.x * 37
	var h := (dims.x + dims.y) * 12 + 52 if not _flat else dims.y * 37 + 8
	var base := minf(area.size.x / w, area.size.y / h)
	scale = minf(2.75, base) * clampf(opts.get("zoom", 1.0), 0.40, 3.0)
	view_size = Vector2(w, h) * scale
	var pan: Vector2 = opts.get("pan", Vector2.ZERO)
	center = (area.get_center() + pan).round()
	if _flat:
		origin = center - (Vector2(dims) - Vector2.ONE) * 18.5 * scale
	else:
		origin = center - Vector2((dims.x - dims.y) * 12, (dims.x + dims.y - 2) * 6 - 18) * scale
	if dims != _last_dims:
		_last_dims = dims
		_tiles.clear()
		for diagonal in dims.x + dims.y - 1:
			for x in range(maxi(0, diagonal - dims.y + 1), mini(dims.x, diagonal + 1)):
				_tiles.append(Vector2i(x, diagonal - x))


func point(cell: Vector2i) -> Vector2:
	if _flat:
		return origin + Vector2(cell) * scale * 37
	return origin + Vector2((cell.x - cell.y) * 24, (cell.x + cell.y) * 12) * scale


func pick(screen: Vector2) -> Vector2i:
	var shift := (screen - origin) / scale
	if _flat:
		return Vector2i((shift / 37.0).round())
	return Vector2i(roundi(shift.x / 48.0 + shift.y / 24.0), roundi(shift.y / 24.0 - shift.x / 48.0))


func pick_actor(screen: Vector2) -> String:
	# 最下方角色优先。半透明的披风与武器不会大幅侵占邻格命中区域。
	var best := ""
	var best_y := -INF
	for key in _actor_bounds:
		var b: Rect2 = _actor_bounds[key]
		if b.has_point(screen) and b.end.y > best_y:
			best = key
			best_y = b.end.y
	return best


func actor_rect(id: String) -> Rect2:
	return _actor_bounds.get(id, Rect2())


func tile_icon(page, terrain: String, r: Rect2) -> void:
	if not GROUND.has(terrain):
		return
	var prop: String = OBSTACLES.get(terrain, "")
	var cell := r
	if not prop.is_empty():
		cell = Rect2(r.position + r.size * Vector2(0, 0.53), r.size * Vector2(1, 0.46))
	if terrain not in ["~", "b"]:
		var height := minf(cell.size.x / 2.0, cell.size.y * 0.69)
		var base := Rect2(cell.get_center() - Vector2(height, height * 0.75), Vector2(height * 2, height * 1.5))
		page.picture(DBASE + "bank", base)
		page.picture(DBASE + GROUND[terrain], Rect2(base.position, Vector2(height * 2, height)), Color.WHITE, false)
	else:
		page.picture(DBASE + GROUND[terrain], cell)
	if not prop.is_empty():
		page.picture(DPROP + prop, Rect2(r.position, r.size * Vector2(1, 0.84)))


func render(page, map: Dictionary, units: Dictionary, area: Rect2, opts: Dictionary = {}) -> void:
	_map = map
	_opts = opts
	_time = page.elapsed
	_edit = opts.get("mode", "") == "edit"
	_preview = opts.get("mode", "") == "preview"
	_biome = map.get("biome", "river")
	_now_selected = opts.get("active", "")
	_pulsing = (1 + sin(_time * 5.0)) * 0.5
	_actor_bounds.clear()
	_props.clear()
	frame(map, area, opts)
	_ocean(page)
	if not _flat and opts.get("surround", not _edit):
		_outskirts(page)
	var cursor: Vector2i = opts.get("cursor", NO_CELL)
	var chosen: Vector2i = opts.get("selected", NO_CELL)
	var reachable: Dictionary = opts.get("reachable", {})
	var threat: Dictionary = opts.get("threat", {})
	var valid: Array = opts.get("targets", [])
	var coverage: Array = opts.get("coverage", [])
	var aim: Array = opts.get("area", [])
	var friendly: bool = opts.get("friendly", false)
	var is_grid: bool = opts.get("grid", not _preview)
	var is_capture: bool = map.objective == "capture"
	var terrain: String
	# Water is lowered uniformly. A single draw pass for the shore keeps bridge edges clean.
	if not _flat:
		for cell in _tiles:
			terrain = map.rows[cell.y][cell.x]
			if terrain != "~":
				_diamond(page, point(cell) + Vector2(1, 12) * scale, 1.12, Color("0c39474d"))
			else:
				var variant := _noise(cell) % 4
				_stamp(page, DBASE + "water_" + str(variant), point(cell) + Vector2.DOWN * 8 * scale, 1.04, Vector2(24, 12), Color("b8f7ef"))
		for cell in _tiles:
			if map.rows[cell.y][cell.x] != "~":
				_land(page, cell, map.rows[cell.y][cell.x])
	for cell in _tiles:
		terrain = map.rows[cell.y][cell.x]
		var pos := point(cell)
		if _flat:
			_flat_tile(page, cell, terrain, pos)
		elif terrain == "~":
			pos.y += 8 * scale
			var v := _noise(cell)
			if v % 7 == 0:
				_props.append(["lilies" if v % 2 == 0 else "lily_pads", cell, 0.78, Vector2(0, -1)])
			elif v % 5 == 0 and cell != cursor:
				_props.append(["reeds", cell, 0.54, Vector2(3, 0)])
		var obstacle := Maps.BLOCKED.contains(terrain)
		if is_grid and (not obstacle or _edit or terrain != "~"):
			var edge := Color("203e3c57") if not _edit else Color("233b3b8c")
			if terrain == "~":
				edge = Color("8de6e85e")
			_diamond(page, pos, 1.0, Color.TRANSPARENT, edge, 1.0)
		if threat.has(cell) and not obstacle:
			_diamond(page, pos, 0.96, Color("d1393d73"), Color("ff92799b"))
		if reachable.has(cell) and cell != chosen and not obstacle:
			_diamond(page, pos, 0.965, Color("0f86b481"), Color("9bf2ffbe"), 1.25)
		if _opts.get("combo_cells", {}).has(cell) and reachable.has(cell):
			_diamond(page, pos, 0.91, Color("ffc14c46"), Color("ffde83f0"), 2)
			page.diamond(pos, 6.5, Color("703c20"))
			page.diamond(pos, 5.0, AMBER)
			page.diamond(pos, 2.0, WHITE)
		if cell in coverage:
			var fill := Color("11b57a60") if friendly else Color("d3563e67")
			var border := Color("affecc9e") if friendly else Color("ffac80c9")
			_diamond(page, pos, 0.95, fill, border, 1.15)
		if cell in valid:
			var color := RIVER if friendly else CORAL
			_diamond(page, pos, 0.97, Color(color, 0.55), color.lightened(0.23), 2.0)
		if cell in aim:
			_diamond(page, pos, 0.98, Color("fadd766b"), WHITE, 2.1)
		if cell == chosen:
			_diamond(page, pos, 0.98, Color("f4c54e5d"), AMBER, 2.5)
		if cell == cursor:
			_diamond(page, pos, 1.0, Color("fff9e039"), Color("193835"), 4.2)
			_diamond(page, pos, 1.0, Color.TRANSPARENT, WHITE, 2.4)
		if is_capture and cell == map.target:
			_diamond(page, pos, 0.87, Color("ebb73986"), AMBER, 2.4)
			if not _flat:
				_props.append(["banner_goal", cell, 0.85, Vector2(0, -2)])
			else:
				page.diamond(pos, 7, AMBER)
		if _flat and OBSTACLES.has(terrain):
			var prop_size := scale * 32
			page.picture(DPROP + OBSTACLES[terrain], Rect2(pos - Vector2.ONE * prop_size / 2, Vector2.ONE * prop_size))
		if not _flat and terrain != "~":
			_collect_prop(terrain, cell)
	var route: Array = opts.get("path", [])
	if route.size() > 1:
		for i in range(1, route.size()):
			var a := point(route[i - 1])
			var b := point(route[i])
			page.draw_line(a, b, Color("114c62c2"), 5, true)
			page.draw_line(a, b, WHITE, 2.5, true)
			page.draw_circle(b, 4.5 if i == route.size() - 1 else 3.0, WHITE)
	_scenery(page, cursor, units)
	if not _flat:
		page.picture("iron/ui/vignette", page.FULL, Color(1, 1, 1, 0.53), false)
	_draw_cast(page, units)
	if not _edit:
		for cell in reachable:
			var at := point(cell)
			if cell == chosen or pick_actor(at) == "":
				continue
			var mark := clampf(3.4 * scale, 4, 10)
			page.diamond(at, mark + 1.0, Color("112631"))
			page.diamond(at, mark, Color("7edfed"))
			page.diamond(at, mark * 0.47, WHITE if cell == cursor else Color("184266"))


func _ocean(page) -> void:
	var tints := {"river": Color("6eaec7"), "amber": Color("a7b1ac"), "mist": Color("73819a")}
	page.picture("iron/ui/surface", page.FULL, tints.get(_biome, NORMAL), false)
	page.rect(page.FULL, Color("071b3140") if not _edit else Color("06172795"))
	if _flat:
		page.rect(page.FULL, Color("0b202cbb"))
		return
	for i in 85:
		var wave := 0.5 + 0.5 * sin(i * 47.2 + _time * (0.9 + i % 4 * 0.3))
		var x := fposmod(i * 431.2 + 10 * sin(i * 2.4 + _time * 0.5), 1450)
		var y := fposmod(i * 313.13 + 7 * sin(i * 41.3), 814)
		var len_px := (i % 7 + 4) * wave * 2.5
		page.rule(x, y, len_px, Color(0.67, 0.97, 0.93, wave * 0.34))
		if i % 2 == 0:
			page.rule(x + len_px * 0.6, y + 3, len_px * 0.6, Color(0.67, 0.89, 0.93, wave * 0.19))
	page.picture("iron/ui/vignette", page.FULL, Color.WHITE, false)


func _outskirts(page) -> void:
	# 景深岛屿和暗色林冠在可玩区域以外，避免遮挡单位。
	if _preview:
		return
	var clumps := [
		[Vector2(49, 245), ["pine", "oak", "aspen", "fir", "signpost", "bush_flower"]],
		[Vector2(1382, 262), ["banner_red", "watchtower", "pine", "wall_y", "wall", "fir"]],
		[Vector2(57, 624), ["pine", "camp_tent", "banner_blue", "crate", "barrel", "firepit"]],
		[Vector2(1380, 665), ["fir", "aspen", "boulder", "pine", "fir", "oak"]]
	]
	var col := Color("88a4a0")
	var pan: Vector2 = _opts.get("pan", Vector2.ZERO)
	for item in clumps:
		var base: Vector2 = item[0] + pan * 0.12
		for y in 4:
			for x in 4:
				if x == 3 and y == 3:
					continue
				var pos := base + Vector2((x - y) * 49, (x + y) * 24.5 - 54)
				var r := Rect2(pos - Vector2(49, 24.5), Vector2(98.5, 73.8))
				page.picture(DBASE + "bank", r, col, false)
		var offsets := [Vector2(-81, 8), Vector2(3, -13), Vector2(88, -2), Vector2(-33, 48), Vector2(52, 44), Vector2(99, 46)]
		for j in item[1].size():
			var name: String = item[1][j]
			var animated := name in ["banner_red", "banner_blue", "firepit"]
			var img: Texture2D = page.texture(DPROP + ("anim/" if animated else "") + name)
			if img == null:
				continue
			var at: Vector2 = base + offsets[j]
			var shape := img.get_size() * (1.72 if j < 3 else 1.46)
			var tint := Color("718e8a") if j < 3 else Color("819a8b")
			if animated:
				shape.x /= 8
				var w := img.get_width() / 8
				var frame := int(_time * 8) % 8
				var region := Rect2(frame*w, 0, w, img.get_height())
				page.draw_texture_rect_region(img, Rect2(at - shape * Vector2(0.5,1), shape), region, tint.lightened(0.15))
			else:
				page.draw_texture_rect(img, Rect2(at - shape * Vector2(0.5, 1), shape), false, tint)


func _noise(p: Vector2i) -> int:
	return absi(hash(Vector3i(p.x, 167, p.y)))


func _flat_tile(page, cell: Vector2i, terrain: String, pos: Vector2) -> void:
	# 同一块像素美术按菱形顶点逆投影到方格，原图边缘的透明像素由底色补齐。
	var n := _noise(cell)
	var key: String = GROUND[terrain]
	match terrain:
		"b":
			var east := Maps.passable(_map,cell+Vector2i.RIGHT)
			var west := Maps.passable(_map,cell+Vector2i.LEFT)
			key = "bridge_x" if east and west else "bridge_y"
		"d": key = "dirt_" + str(n%3)
		".", "t", "#": key = "grass_" + str(n%5)
		"s", "r": key = "stone_" + str(n%3)
		"g": key = "brush_" + str(n%3)
		"~": key = "water_" + str(n%4)
	var im: Texture2D = page.texture(DBASE + key)
	var side := scale*18.5
	var a := (pos - Vector2.ONE*side).round()
	var b := (pos + Vector2.ONE*side).round()
	var r := Rect2(a,b-a)
	page.rect(r, Color(FLAT[terrain]))
	if im == null:
		return
	var uv := PackedVector2Array([Vector2(0.5,0.025),Vector2(0.975,0.5),Vector2(0.5,0.975),Vector2(0.025,0.5)])
	var verts := PackedVector2Array([a, Vector2(b.x,a.y), b, Vector2(a.x,b.y)])
	var tint: Color = _tints.get(_biome, NORMAL)
	if OBSTACLES.has(terrain):
		tint = tint.darkened(0.35)
	page.draw_polygon(verts,PackedColorArray([tint]),uv,im)
	if terrain == "~":
		for dir in Maps.ORTHO:
			if Maps.at(_map,cell+dir) == "~":
				continue
			var edge := pos + Vector2(dir) * (side-1)
			var tangent := Vector2(dir.y,dir.x) * (side-1)
			page.draw_line(edge-tangent,edge+tangent,Color("b7efe39a"),scale*1.2)


func _land(page, cell: Vector2i, terrain: String) -> void:
	var pos := point(cell)
	var n := _noise(cell)
	var tint: Color = _tints.get(_biome, NORMAL)
	var key: String
	if terrain == "b":
		var along_x := int(Maps.passable(_map, cell + Vector2i.LEFT)) + int(Maps.passable(_map, cell + Vector2i.RIGHT))
		var along_y := int(Maps.passable(_map, cell + Vector2i.UP)) + int(Maps.passable(_map, cell + Vector2i.DOWN))
		key = "bridge_base_x" if along_x > along_y else "bridge_base_y"
		_stamp(page, DBASE + key, pos, 1.02, Vector2(24, 12), tint)
		return
	_stamp(page, DBASE + "bank", pos, 1.02, Vector2(24, 12), tint)
	match terrain:
		"s", "r": key = "stone_" + str(n % 3)
		"g": key = "brush_" + str(n % 3)
		"d": key = "dirt_" + str(n % 3)
		_: key = "grass_" + str(n % 5)
	_stamp(page, DBASE + key, pos, 1.012, Vector2(24, 12), tint)
	# 断面末端的波光只落在临水侧。
	for dir in [Vector2i.RIGHT, Vector2i.DOWN]:
		var check: Vector2i = cell + dir
		if Maps.at(_map, check) != "~":
			continue
		var dx := 1 if dir == Vector2i.RIGHT else -1
		var half := pos + Vector2(dx * 12, 18) * scale
		var along := Vector2(-dx * 8, 4) * scale
		var f := sin(_time * 1.7 + n)
		page.draw_line(half - along * 0.68, half + along * (0.7 + f * 0.29), Color(0.58, 0.96, 0.93, 0.41 + 0.19 * f), 1.5)


func _stamp(page, path: String, at: Vector2, factor: float, anchor: Vector2, tint: Color) -> void:
	var im: Texture2D = page.texture(path)
	if im == null:
		return
	var raw := im.get_size()
	var start := at - anchor * factor * scale
	var r := Rect2(start.round(), (start + raw * factor * scale).round() - start.round())
	page.draw_texture_rect(im, r, false, tint)


func _diamond(page, p: Vector2, factor: float, fill: Color, edge := Color.TRANSPARENT, thick := 1.0) -> void:
	if _flat:
		var size := Vector2.ONE * 37 * scale * factor
		page.rect(Rect2(p - size * 0.5, size), fill, edge, thick)
		return
	var w := 24 * scale * factor
	var verts := PackedVector2Array([p + Vector2(-w, 0), p + Vector2(0, -w*0.5), p + Vector2(w, 0), p + Vector2(0, w*0.5)])
	if fill.a > 0:
		page.draw_colored_polygon(verts, fill)
	if edge.a > 0:
		verts.append(verts[0])
		page.draw_polyline(verts, edge, thick, true)


func _collect_prop(terrain: String, cell: Vector2i) -> void:
	var n := _noise(cell)
	match terrain:
		"t":
			var tree: String = FOLIAGE[n % 4]
			if _biome == "amber" or (n % 3 == 0 and _biome != "mist"):
				tree = "aspen"
			elif _biome == "mist":
				tree = "fir" if n % 2 == 0 else "pine"
			_props.append([tree, cell, 0.88 if cell.x * cell.y == 0 else 0.74, Vector2.ZERO])
		"#":
			_props.append(["boulder", cell, 1.0, Vector2.ZERO])
		"r":
			_props.append(["rune_pillar", cell, 0.93, Vector2.ZERO])
		"g":
			_props.append(["bush_flower" if n % 3 == 0 else "bush", cell, 0.56, Vector2(-4, 1)])
		".":
			if n % 4 == 0 or n % 7 == 0:
				_props.append([FLOWERS[n % FLOWERS.size()], cell, 0.75, Vector2(-8 if n % 2 == 0 else 6, 0)])


func _scenery(page, cursor: Vector2i, units: Dictionary) -> void:
	var dim: bool = _opts.get("dim_props", false)
	for entry in _props:
		var key: String = entry[0]
		var cell: Vector2i = entry[1]
		var factor: float = entry[2]
		var is_flag := key == "banner_goal"
		var tex: Texture2D = page.texture(DPROP + ("anim/" if is_flag else "") + key)
		if tex == null:
			continue
		var shape := tex.get_size()
		if is_flag:
			shape.x /= 8
		if dim and shape.y * factor > 21:
			factor = minf(factor, 29.0 / shape.y)
		var at: Vector2 = point(cell) + entry[3] * scale
		var size := (shape * factor * scale).round()
		var r := Rect2((at - size * Vector2(0.5, 1) + Vector2.DOWN * factor * 5 * scale).round(), size)
		var tint: Color = _tints.get(_biome, NORMAL)
		if Maps.inside(_map, cursor) and r.has_point(point(cursor)) and cursor != cell and not _preview:
			tint.a = 0.43
		elif shape.y * factor > 22 and not is_flag:
			for u in units.values():
				if u.hp > 0 and r.grow(-scale * 2).has_point(point(u.pos)):
					# 缩小树冠，保留地块与站位的轮廓。
					size *= 0.60
					r = Rect2((at - size * Vector2(0.5, 1) + Vector2.DOWN * factor * 3 * scale).round(), size)
					break
		if is_flag:
			page.draw_texture_rect_region(tex, r, Rect2(Vector2(int(_time * 8) % 8 * shape.x, 0), shape), tint)
		else:
			page.draw_texture_rect(tex, r, false, tint)


func _draw_cast(page, units: Dictionary) -> void:
	var offsets: Dictionary = _opts.get("offsets", {})
	var facing: Dictionary = _opts.get("facing", {})
	var flash: Dictionary = _opts.get("flash", {})
	var ordered := []
	for id in units:
		var u: Dictionary = units[id]
		if u.hp <= 0:
			continue
		var pos: Vector2 = point(u.pos) + offsets.get(id, Vector2.ZERO) * scale
		ordered.append([pos, id])
	ordered.sort_custom(func(a, b): return a[0].y < b[0].y)
	for pair in ordered:
		var u: Dictionary = units[pair[1]]
		var pos: Vector2 = pair[0]
		var active: bool = u.id == _now_selected
		var color := RIVER if u.side == 0 else CORAL
		var im: Texture2D = page.texture(("iron/minis/" if scale < 2.6 else "iron/cast/") + u.art)
		if im == null:
			im = page.texture("iron/cast/" + u.art)
		if im == null:
			continue
		var height: float = HERO_SCALE.get(u.art, 35)
		if _flat:
			height = 27
			pos.y += 12 * scale
		var w := height * im.get_width() / im.get_height()
		var major := AMBER if active else color
		var ring := maxf(10, scale * 16)
		page.draw_set_transform(pos, 0, Vector2(1, 0.39))
		page.draw_circle(Vector2.ZERO, ring + 2, Color("0c2236bf"), true, -1, true)
		page.draw_circle(Vector2.ZERO, ring, Color(major, 0.43), true, -1, true)
		page.draw_arc(Vector2.ZERO, ring, 0, TAU, 32, major, 3 if active else 2, true)
		if active and _flat:
			page.draw_arc(Vector2.ZERO, ring + 2, 0, TAU, 32, WHITE, 2.0, true)
		if active and not _flat:
			page.draw_arc(Vector2.ZERO, ring + _pulsing * 9, 0, TAU, 40, Color(AMBER, 1 - _pulsing * 0.88), 2, true)
		page.draw_set_transform(Vector2.ZERO)
		var phase := sin(_time * 2.8 + u.pos.x * 1.3 + u.pos.y)
		var shape := Vector2(w * scale, (height + phase * 0.55) * scale).round()
		var r := Rect2((pos + Vector2(0, 1.5 * scale) - shape * Vector2(0.5, 1)).round(), shape)
		_actor_bounds[u.id] = Rect2(r.position + r.size * Vector2(0.14, 0.07), r.size * Vector2(0.72, 0.93))
		var tint: Color = flash.get(u.id, NORMAL)
		var mirrored: bool = facing.get(u.id, u.side == 1)
		if mirrored:
			r.size.x = -r.size.x
		page.draw_texture_rect(im, r, false, tint)
	for pair in ordered:
		_indicators(page, pair[0], units[pair[1]])


func _indicators(page, pos: Vector2, u: Dictionary) -> void:
	var active: bool = u.id == _now_selected
	var color := RIVER if u.side == 0 else CORAL
	var height: float = HERO_SCALE.get(u.art, 35) if not _flat else 12.0
	var top := pos.y - height * scale
	var band_width := clampf(20 * scale, 18, 57)
	if _flat:
		band_width = 27.0 * scale
	var c := pos + Vector2(0, (7 if not _flat else 15) * scale)
	var band := Rect2((c - Vector2(band_width * 0.5, 2)).round(), Vector2(band_width, clampf(2.5 * scale, 3, 6)))
	if not _preview:
		page.rect(band.grow(1.6), Color("08202b"))
		page.meter(band, float(u.hp) / u.max_hp, color)
		if u.get("shield", 0) > 0:
			page.rect(Rect2(band.position - Vector2(0, 3.5), Vector2(band_width * minf(1, float(u.shield) / u.max_hp), 2.5)), Color("9ce2ff"))
		if u.get("statuses", {}).size() > 0:
			var i := 0
			var step := clampf(scale * 9.5, 13.0, 23.0)
			for status in u.statuses:
				var spot := Vector2(band.end.x + 5 + step*(i%2), band.position.y - step*(0.2 + floori(i/2.0)))
				var badge := Rect2((spot - Vector2(0,step*0.5)).round(),Vector2.ONE * roundf(step))
				page.rect(badge,Color("0c1d28f4"),Color(STATUS_COLOR.get(status, "efce86")))
				page.picture("grove/icons/"+STATUS_ICON.get(status,"star"),badge.grow(-1))
				i += 1
	if not _edit and u.pos in _opts.get("targets", []):
		var bounds: Rect2 = _actor_bounds[u.id].grow(5 + _pulsing * 2)
		var highlight := Color("9effdb") if _opts.get("friendly", false) else Color("ffdb9c")
		page.brackets(bounds.grow(1), Color("3b2126"), 12)
		page.brackets(bounds, highlight, 11)
	if u.get("leader", false):
		var p := Vector2(pos.x, top - 7) if not active else Vector2(pos.x + 14, top)
		page.draw_colored_polygon(PackedVector2Array([p + Vector2(-9, -6), p + Vector2(-4, -3), p + Vector2(0, -9),
			p + Vector2(4, -3), p + Vector2(9, -6), p + Vector2(6, 3), p + Vector2(-6, 3)]), AMBER)
		page.rule(p.x - 6, p.y + 4, 12, Color("6c4a21"))
	if active and _flat:
		var s := Vector2.ONE * 35 * scale
		page.brackets(Rect2(pos-s/2,s),AMBER,8)
	elif active:
		var p := Vector2(pos.x, top - 10 - _pulsing * 4)
		var v := PackedVector2Array([p + Vector2(-11, -5), p + Vector2(11, -5), p + Vector2(0, 6), p + Vector2(-11, -5)])
		page.draw_colored_polygon(v.slice(0, 3), AMBER)
		page.draw_polyline(v, Color("573814"), 1.6)
		page.rule(p.x - 8, p.y - 4, 16, WHITE)
	if u.id == _opts.get("inspect", ""):
		page.brackets(_actor_bounds[u.id].grow(3), WHITE, 6)
