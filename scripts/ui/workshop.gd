extends "res://scripts/ui/page.gd"
## 关卡工坊。所有地图改动由 EditSession 提交，试战只传地图的独立副本。

const Board := preload("res://scripts/view/board.gd")
const Maps := preload("res://scripts/maps/map_library.gd")
const Document := preload("res://scripts/ui/workshop/document.gd")
const Inspector := preload("res://scripts/ui/workshop/inspector.gd")
const Sheets := preload("res://scripts/ui/workshop/sheets.gd")
const NONE := Vector2i(-1, -1)
const AREA := Rect2(18, 149, 1000, 579)
const SIDEBAR := Rect2(1036, 150, 386, 642)
const TABS := ["terrain", "units", "rules"]
const MIN_ZOOM := 0.7
const MAX_ZOOM := 2.0

var doc: Document
var ed
var board := Board.new()
var panel := Inspector.new()
var sheet := Sheets.new()

var section := "terrain"
var terrain := "."
var brush := "brush"
var unit_tool := "place"
var template := "captain"
var side := 0
var level := 1
var library_page := 0
var selected := NONE
var overlay_key := ""
var set_flag := false
var grid := true
var flat := false
var dim_props := false
var zoom := 1.0
var pan := Vector2.ZERO

var _pointer := NONE
var _gesture := ""
var _previous := NONE
var _last_brush_pos := Vector2.ZERO
var _press_pos := Vector2.ZERO
var _start_pan := Vector2.ZERO
var _drag_button := MOUSE_BUTTON_LEFT
var _brush_error := ""


func enter(info: Dictionary) -> void:
	doc = Document.new(db)
	doc.start(info)
	ed = doc.ed
	# 失去窗口焦点时收笔。切回来后即使没有收到原来的松键事件，也不会继续涂绘。
	if not get_window().focus_exited.is_connected(_finish_gesture):
		get_window().focus_exited.connect(_finish_gesture)
	var view: Dictionary = info.get("view", {})
	section = view.get("section", "terrain")
	terrain = view.get("terrain", ".")
	brush = view.get("brush", "brush")
	unit_tool = view.get("unit_tool", "place")
	template = view.get("template", "captain")
	side = view.get("side", 0)
	level = view.get("level", 1)
	library_page = view.get("library_page", 0)
	selected = view.get("selected", NONE)
	overlay_key = view.get("overlay_key", "")
	grid = view.get("grid", true)
	flat = view.get("flat", false)
	dim_props = view.get("dim_props", false)
	zoom = view.get("zoom", 1.0)
	pan = view.get("pan", Vector2.ZERO)
	_validate_selection()


func _view() -> Dictionary:
	return {
		"section": section, "terrain": terrain, "brush": brush, "unit_tool": unit_tool,
		"template": template, "side": side, "level": level, "library_page": library_page,
		"selected": selected, "overlay_key": overlay_key, "grid": grid, "flat": flat, "dim_props": dim_props,
		"zoom": zoom, "pan": pan, "saved": doc.saved, "created": doc.created,
	}


func _validate_selection() -> void:
	if section not in TABS:
		section = "terrain"
	if not db.units.has(template) and not db.units.is_empty():
		template = db.units.keys()[0]
	var focus: Dictionary = ed.spawn_at(selected)
	if focus.is_empty() or not doc.units.has(focus.id):
		selected = NONE
		overlay_key = ""
		if unit_tool in ["inspect", "move"]:
			unit_tool = "select"
	elif not doc.issues.is_empty() or (overlay_key != Document.WALK and overlay_key not in doc.units[focus.id].skills):
		overlay_key = ""
	if ed.data.objective != "capture":
		set_flag = false


func tick(_delta: float) -> void:
	sheet.tick()


func _exit_tree() -> void:
	sheet.shutdown()
	super()


func paint() -> void:
	_pointer = _cell(mouse) if sheet.mode == "" else NONE
	var focus: String = ed.spawn_at(selected).get("id", "") if section == "units" else ""
	var opts := {
		"mode": "edit", "active": focus, "cursor": _pointer,
		"selected": selected if section == "units" else NONE, "grid": grid,
		"flat": flat, "zoom": zoom, "pan": pan, "dim_props": dim_props,
	}
	if focus != "" and overlay_key != "" and _gesture != "unit":
		opts.merge(doc.overlay(focus, overlay_key))
	board.render(self, ed.data, doc.units, AREA, opts)
	_draw_preview()
	var title := "%s    ·    %d × %d    ·    %s" % [
		ed.data.name, ed.data.width, ed.data.height, Maps.BIOMES[ed.data.biome]]
	header("关卡工坊", title, back)
	_toolbar()
	panel.paint(self)
	_viewbar()
	if sheet.mode != "":
		veil()
		sheet.paint(self)


func _toolbar() -> void:
	box(Rect2(18, 86, 1404, 54))
	button(Rect2(30, 95, 71, 36), "新建", new_map, "quiet", "新建空白地图  Ctrl+N")
	button(Rect2(107, 95, 71, 36), "打开", open_map, "quiet", "本地草稿与内置关卡  Ctrl+O")
	button(Rect2(185, 95, 76, 36), "保存", save_map, "plain", "保存 JSON 草稿  Ctrl+S")
	button(Rect2(269, 95, 104, 36), "另存副本", save_copy, "quiet", "使用新文件保存  Ctrl+Shift+S")
	button(Rect2(380, 95, 108, 36), "导出资源", export_map, "quiet", "导出 Godot .tres 地图资源")
	button(Rect2(494, 95, 96, 36), "地图目录", open_folder, "quiet", "打开本地地图文件夹")
	rect(Rect2(601, 100, 1, 26), EDGE)
	button(Rect2(615, 95, 72, 36), "撤销", history.bind(false), "plain", "撤销  Ctrl+Z", ed.can_undo())
	button(Rect2(695, 95, 72, 36), "重做", history.bind(true), "plain", "重做  Ctrl+Y", ed.can_redo())
	var modified: bool = doc.needs_prompt()
	var status := "尚未保存" if not doc.saved else "已保存"
	if modified:
		status = "有未保存的更改"
	var tone: Color = GOLD if modified or not doc.saved else TEAL
	diamond(Vector2(795, 113), 4, tone)
	txt(status, 809, 102, 16, tone, 149)
	button(Rect2(960, 95, 157, 36), "我方 %d  ·  敌方 %d  ›" % doc.counts, show_roster,
		"quiet", "查看已部署单位，点击定位  L", not doc.units.is_empty(), 15)
	var ready := doc.issues.is_empty()
	var warning := not ready or doc.disconnected
	var label := "检查通过" if not warning else ("地形提示" if ready else "待调整 %d" % doc.issues.size())
	button(Rect2(1129, 95, 118, 36), label, show_checks, "plain" if warning else "quiet",
		"查看开局顺序与自动推演  F6", true, 16)
	button(Rect2(1260, 93, 148, 40), "开始试战", playtest, "gold", "使用当前布兵与装备试战  F5")


func _viewbar() -> void:
	box(Rect2(18, 738, 1000, 54))
	var position_text := "棋盘"
	if _pointer != NONE:
		position_text = "%d, %d  ·  %s" % [_pointer.x, _pointer.y, Maps.TERRAIN[Maps.at(ed.data, _pointer)][0]]
		var unit: Dictionary = ed.spawn_at(_pointer)
		if not unit.is_empty():
			position_text = "%d, %d  ·  %s" % [_pointer.x, _pointer.y, db.units[unit.unit].name]
	if panel.gear_hint.is_empty():
		txt(position_text, 34, 754, 16, GOLD, 154)
		txt(_hint(), 192, 754, 15, CREAM, 308)
	else:
		# 品阶说明占用原有提示栏，不覆盖右侧属性与换装控件。
		var lines := panel.gear_hint.split("\n")
		txt(lines[0], 34, 754 if lines.size() == 1 else 742, 16, GOLD, 459)
		if lines.size() > 1:
			txt(lines[1], 34, 765, 15, CREAM, 459)
	button(Rect2(503, 748, 36, 34), "−", zoom_by.bind(-0.1), "plain", "缩小棋盘", zoom > MIN_ZOOM)
	button(Rect2(543, 748, 68, 34), "%d%%" % roundi(zoom * 100), reset_view, "quiet", "缩放与平移复位  Home", true, 16)
	button(Rect2(615, 748, 36, 34), "+", zoom_by.bind(0.1), "plain", "放大棋盘", zoom < MAX_ZOOM)
	button(Rect2(665, 748, 74, 34), "网格", toggle.bind("grid"), "active" if grid else "plain", "显示格线  G", true, 16)
	button(Rect2(746, 748, 74, 34), "俯视", toggle.bind("flat"), "active" if flat else "plain", "切换俯视图  V", true, 16)
	button(Rect2(827, 748, 74, 34), "简景", toggle.bind("props"), "active" if dim_props else "plain",
		"缩小高大的地形物件", not flat, 16)
	button(Rect2(908, 748, 94, 34), "快捷键", show_help, "quiet", "查看全部快捷键  F1", true, 16)


func _hint() -> String:
	if _gesture == "pan":
		return "拖动平移  ·  松开结束"
	if section == "terrain":
		match brush:
			"fill": return "点击填充相连地形  ·  右键取样"
			"pick": return "点击地块取样并切回画笔"
		return "左键拖绘  ·  右键取样  ·  滚轮缩放"
	if section == "units":
		if _gesture == "unit" or unit_tool == "move":
			return "选定空格移动  ·  右键取消"
		if selected != NONE and overlay_key != "":
			var id: String = ed.spawn_at(selected).id
			var overlay := doc.overlay(id, overlay_key)
			if overlay.has("reachable"):
				return "可移动至 %d 格  ·  Esc 关闭预览" % maxi(0, overlay.reachable.size() - 1)
			if overlay.has("targets"):
				var skill: Dictionary = db.skills[overlay_key]
				return "%s  ·  射程 %d 至 %d  ·  目标 %d" % [
					skill.name, skill.min_range, skill.max_range, overlay.targets.size()]
		match unit_tool:
			"erase": return "点选移除单位  ·  右键取消"
			"place": return "点空格布兵  ·  按住 Shift 精确选格"
		return "拖动移动  ·  右键取样  ·  L 查看全员"
	if set_flag:
		return "点选地块放置旗点  ·  右键取消"
	return "滚轮缩放  ·  按住中键拖动平移"


func _draw_preview() -> void:
	if _pointer == NONE or _gesture == "pan" or section != "units":
		return
	if not Maps.passable(ed.data, _pointer) or Maps.spawn_at(ed.data, _pointer) >= 0:
		return
	var key := ""
	if unit_tool == "place":
		key = template
	elif _gesture == "unit" or unit_tool == "move":
		key = ed.spawn_at(selected).get("unit", "")
	if not db.units.has(key):
		return
	var center := board.point(_pointer)
	var size := clampf(64.0 * zoom * 9.0 / maxi(ed.data.width, ed.data.height), 35.0, 82.0)
	picture("iron/cast/" + db.units[key].art, Rect2(center.x - size * 0.5, center.y - size * 0.87, size, size),
		Color(1.0, 1.0, 1.0, 0.58))


func _cell(pos: Vector2, exact := false) -> Vector2i:
	if AREA.has_point(pos):
		if _gesture == "unit" and pos.distance_to(_press_pos) < 5.0:
			return selected
		var cell := board.pick(pos)
		# 选中立绘时以脚下地块为准。移动落点、旗点和地形绘制始终使用光标下的格子。
		var inspect_actor := (section == "units" and unit_tool != "move") or (section == "rules" and not set_flag)
		if inspect_actor and _gesture != "unit" and _gesture != "pan" and not exact and not Input.is_key_pressed(KEY_SHIFT):
			# 前排立绘会压住后排脚边。保留每个已占格中心的独立命中区域。
			if pos.distance_to(board.point(cell)) <= board.scale * 7 and Maps.spawn_at(ed.data, cell) >= 0:
				return cell
			var actor := board.pick_actor(pos)
			if doc.units.has(actor):
				return doc.units[actor].pos
		if Maps.inside(ed.data, cell):
			return cell
	return NONE


func toggle(key: String) -> void:
	match key:
		"grid": grid = not grid
		"flat": flat = not flat
		"props": dim_props = not dim_props


func reset_view() -> void:
	zoom = 1.0
	pan = Vector2.ZERO


func zoom_by(amount: float, anchor := AREA.get_center()) -> void:
	var previous := zoom
	zoom = clampf(snappedf(zoom + amount, 0.1), MIN_ZOOM, MAX_ZOOM)
	pan += (anchor - AREA.get_center() - pan) * (1.0 - zoom / previous)
	_limit_pan()


func _limit_pan() -> void:
	var bounds := AREA.size * 0.48
	pan = pan.clamp(-bounds, bounds)


func change_tab(tab: String) -> void:
	_finish_gesture()
	section = tab
	set_flag = false
	if tab == "units" and selected != NONE:
		unit_tool = "inspect"


func paint_with(id: String) -> void:
	change_tab("terrain")
	terrain = id
	if brush == "pick":
		brush = "brush"


func tool(id: String) -> void:
	change_tab("terrain")
	brush = id


func choose_unit(id: String) -> void:
	template = id
	unit_mode("place")


func unit_mode(mode: String) -> void:
	change_tab("units")
	unit_tool = mode
	overlay_key = ""
	if mode not in ["move", "inspect"]:
		selected = NONE


func inspect(cell: Vector2i) -> void:
	if not ed.spawn_at(cell).is_empty():
		selected = cell
		unit_mode("inspect")


func show_roster() -> void:
	if doc.units.is_empty():
		unit_mode("place")
		return
	dialog("roster")


func locate(id: String) -> void:
	if not doc.units.has(id):
		return
	sheet.hide()
	inspect(doc.units[id].pos)
	var pos := board.point(selected)
	if not AREA.grow(-44).has_point(pos):
		pan += AREA.get_center() - pos
		_limit_pan()


func cycle_unit(direction: int) -> void:
	var ids := doc.units.keys()
	if ids.is_empty():
		return
	var index := ids.find(ed.spawn_at(selected).get("id", ""))
	if index < 0:
		index = -1 if direction > 0 else 0
	locate(ids[posmod(index + direction, ids.size())])


func show_range(key: String) -> void:
	if not doc.issues.is_empty():
		app.toast("请先完成布兵和关卡设置", true)
		return
	unit_tool = "inspect"
	overlay_key = "" if overlay_key == key else key


func apply_edit(changed: bool, silent := false) -> bool:
	if changed:
		doc.refresh(false)
		_validate_selection()
	elif not silent and ed.last_error != "":
		app.toast(ed.last_error, true)
	return changed


func _sfx(id: String) -> void:
	if app and app.sound:
		app.sound.play_sfx(id)


func history(redo: bool) -> void:
	_finish_gesture()
	var id: String = ed.spawn_at(selected).get("id", "")
	if apply_edit(ed.redo() if redo else ed.undo()):
		if doc.units.has(id):
			selected = doc.units[id].pos
			unit_tool = "inspect"


func mirror(horizontal: bool) -> void:
	var id: String = ed.spawn_at(selected).get("id", "")
	if apply_edit(ed.mirror(horizontal)) and doc.units.has(id):
		selected = doc.units[id].pos
		unit_tool = "inspect"


func edit_spawn(patch: Dictionary) -> void:
	if apply_edit(ed.configure(selected, patch)):
		if patch.get("leader", false):
			app.toast("已指定首领")


func remove_selected() -> void:
	if selected != NONE and apply_edit(ed.remove(selected)):
		app.toast("已移除单位，可撤销")


func metadata(patch: Dictionary) -> void:
	apply_edit(ed.update(patch))


func flag_tool() -> void:
	set_flag = not set_flag


func unit_side(value: int) -> void:
	if selected == NONE:
		side = value
		if unit_tool != "place":
			unit_mode("place")
	else:
		edit_spawn({"side": value})


func set_number(field: String, value: int) -> void:
	match field:
		"level":
			if selected == NONE:
				level = value
			else:
				edit_spawn({"level": value})
		"limit":
			metadata({"limit": value})
		_:
			apply_edit(doc.bonus(selected, field, value))


func adjust_number(field: String, value: int, change: int, low: int, high: int) -> void:
	# 连点有时会落在同一绘制帧，必须读回最新值，不能沿用按钮上一次显示的数字。
	if field == "limit":
		value = ed.data.limit
	elif field == "level":
		value = level if selected == NONE else ed.spawn_at(selected).level
	elif selected != NONE:
		value = ed.spawn_at(selected).get("bonus", {}).get(field, 0)
	var amount := change * (10 if Input.is_key_pressed(KEY_SHIFT) else 1)
	set_number(field, clampi(value + amount, low, high))


func _stamp(cell: Vector2i) -> void:
	if cell == _previous:
		return
	if cell != NONE:
		var changed: bool = ed.paint(cell, terrain) if _previous == NONE else ed.paint_line(_previous, cell, terrain)
		# 画笔只改地形。棋盘直接读取最新的行，避免每个采样点重建单位和连通性检查。
		if changed:
			_sfx("paint")
		elif ed.last_error != "":
			_brush_error = ed.last_error
	_previous = cell


func _drag_stamp(pos: Vector2) -> void:
	var cell := _cell(pos)
	if cell == NONE and _previous != NONE:
		# 高速拖出棋盘时，最后一个事件可能已在很远的地方。沿线找到最后一个可见格。
		var start := _last_brush_pos
		var end := pos
		for i in 12:
			var middle := (start + end) * 0.5
			if _cell(middle) == NONE:
				end = middle
			else:
				start = middle
		_stamp(_cell(start))
	# 离开棋盘时断开笔迹。下一次进入不会跨越整张图连线。
	_stamp(cell)
	_last_brush_pos = pos


func _sample(cell: Vector2i) -> void:
	if cell != NONE:
		terrain = Maps.at(ed.data, cell)
		brush = "brush"


func _secondary(cell: Vector2i) -> void:
	if _gesture != "":
		_cancel_gesture()
	elif section == "terrain":
		_sample(cell)
	elif section == "units":
		if unit_tool in ["erase", "move"]:
			unit_tool = "inspect" if selected != NONE else "select"
			return
		var spawn: Dictionary = ed.spawn_at(cell)
		if spawn.is_empty():
			unit_mode("select")
		else:
			side = spawn.side
			level = spawn.level
			choose_unit(spawn.unit)
			app.toast("已选用%s · 等级 %d" % [db.units[spawn.unit].name, level])
	else:
		set_flag = false


func _place_or_select(cell: Vector2i) -> void:
	if unit_tool == "erase":
		if not ed.spawn_at(cell).is_empty() and apply_edit(ed.remove(cell)):
			_sfx("unequip")
		return
	if unit_tool == "move":
		_move_unit(cell)
		return
	if not ed.spawn_at(cell).is_empty():
		inspect(cell)
		_gesture = "unit"
		return
	if unit_tool == "place":
		if apply_edit(ed.place(cell, template, side, level)):
			_sfx("equip")
	else:
		unit_mode("select")


func _move_unit(cell: Vector2i) -> void:
	if cell == NONE:
		return
	if ed.move(selected, cell):
		selected = cell
		apply_edit(true)
		unit_tool = "inspect"
		_sfx("step")
	elif cell == selected:
		unit_tool = "inspect"
	elif ed.last_error != "":
		app.toast(ed.last_error, true)


func _primary(cell: Vector2i) -> void:
	if cell == NONE:
		return
	match section:
		"terrain":
			match brush:
				"brush":
					_gesture = "brush"
					_previous = NONE
					_last_brush_pos = _press_pos
					_brush_error = ""
					ed.begin_stroke()
					_stamp(cell)
				"fill":
					if apply_edit(ed.fill(cell, terrain)):
						_sfx("paint")
				"pick":
					_sample(cell)
		"units":
			_place_or_select(cell)
		"rules":
			if set_flag:
				if apply_edit(ed.set_target(cell)) or cell == ed.data.target:
					set_flag = false
			elif not ed.spawn_at(cell).is_empty():
				inspect(cell)


func _finish_gesture() -> void:
	if _gesture == "brush":
		var changed: bool = ed.end_stroke()
		if changed:
			apply_edit(true)
		elif _brush_error != "":
			app.toast(_brush_error, true)
	_gesture = ""
	_previous = NONE


func _cancel_gesture() -> void:
	if _gesture == "brush":
		ed.cancel_stroke()
	elif _gesture == "pan":
		pan = _start_pan
	_gesture = ""
	_previous = NONE


func on_event(event: InputEvent) -> bool:
	if sheet.mode != "":
		return sheet.on_event(self, event)
	if event is InputEventKey and event.pressed and not event.echo:
		return _shortcut(event)
	if event is InputEventMouseMotion:
		if _gesture == "pan":
			pan = _start_pan + event.position - _press_pos
			_limit_pan()
		elif _gesture == "brush":
			_drag_stamp(event.position)
		return _gesture != ""
	if not event is InputEventMouseButton:
		return false
	var cell := _cell(event.position, event.shift_pressed)
	if not event.pressed:
		if _gesture != "" and event.button_index == _drag_button:
			if _gesture == "unit" and event.position.distance_to(_press_pos) >= 5.0:
				_move_unit(cell)
			elif _gesture == "brush":
				_drag_stamp(event.position)
			_finish_gesture()
			return true
		return false
	if event.button_index == MOUSE_BUTTON_RIGHT and _gesture != "":
		_cancel_gesture()
		return true
	if not AREA.has_point(event.position):
		return false
	if event.button_index == MOUSE_BUTTON_RIGHT:
		_secondary(cell)
		return true
	if _gesture != "":
		return true
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_by(0.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.1, event.position)
		return true
	_press_pos = event.position
	_drag_button = event.button_index
	if event.button_index == MOUSE_BUTTON_MIDDLE or (event.button_index == MOUSE_BUTTON_LEFT and Input.is_key_pressed(KEY_SPACE)):
		_start_pan = pan
		_gesture = "pan"
	elif event.button_index == MOUSE_BUTTON_LEFT:
		_primary(cell)
	return true


func _shortcut(event: InputEventKey) -> bool:
	var key := event.keycode
	if event.ctrl_pressed or event.meta_pressed:
		match key:
			KEY_N: new_map()
			KEY_O: open_map()
			KEY_S:
				if event.shift_pressed:
					save_copy()
				else:
					save_map()
			KEY_Z: history(event.shift_pressed)
			KEY_Y: history(true)
			_: return false
		return true
	if key == KEY_ESCAPE:
		if _gesture != "":
			_cancel_gesture()
		elif set_flag:
			set_flag = false
		elif section == "units" and unit_tool == "move":
			unit_tool = "inspect"
		elif section == "units" and overlay_key != "":
			overlay_key = ""
		elif section == "units" and (selected != NONE or unit_tool == "erase"):
			unit_mode("select")
		elif section == "terrain" and brush != "brush":
			brush = "brush"
		else:
			back()
		return true
	if _gesture != "":
		return true
	match key:
		KEY_SPACE: return true
		KEY_TAB: change_tab(TABS[posmod(TABS.find(section) + (-1 if event.shift_pressed else 1), TABS.size())])
		KEY_HOME, KEY_R: reset_view()
		KEY_G: toggle("grid")
		KEY_V: toggle("flat")
		KEY_B: tool("brush")
		KEY_F: tool("fill")
		KEY_I: tool("pick")
		KEY_U: change_tab("units")
		KEY_M: change_tab("rules")
		KEY_L: show_roster()
		KEY_BRACKETLEFT: cycle_unit(-1)
		KEY_BRACKETRIGHT: cycle_unit(1)
		KEY_DELETE:
			if section == "units":
				remove_selected()
		KEY_F1: show_help()
		KEY_F5: playtest()
		KEY_F6: simulate()
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD: zoom_by(0.1)
		KEY_MINUS, KEY_KP_SUBTRACT: zoom_by(-0.1)
		_:
			if key >= KEY_1 and key <= KEY_9:
				paint_with(Maps.TERRAIN.keys()[key - KEY_1])
			else:
				return false
	return true


func dialog(mode: String, options := {}) -> void:
	_finish_gesture()
	sheet.show(self, mode, options)


func show_checks() -> void:
	_recheck()
	dialog("checks")


func _recheck() -> void:
	_finish_gesture()
	doc.refresh()
	_validate_selection()


func simulate() -> void:
	_recheck()
	dialog("simulation" if doc.issues.is_empty() else "checks")


func show_help() -> void:
	dialog("help")


func _leave(action: Callable) -> void:
	_finish_gesture()
	if doc.needs_prompt():
		dialog("leave", {"action": action})
	else:
		action.call()


func back() -> void:
	_leave(_go_home)


func _go_home() -> void:
	app.go("home")


func request_close() -> bool:
	_finish_gesture()
	if not doc.needs_prompt():
		return false
	dialog("leave", {"action": _quit})
	return true


func _quit() -> void:
	if app.has_method("quit_game"):
		app.quit_game()
	else:
		get_tree().quit()


func new_map() -> void:
	_leave(dialog.bind("new"))


func open_map() -> void:
	_leave(dialog.bind("open"))


func opened() -> void:
	sheet.hide()
	section = "terrain"
	terrain = "."
	brush = "brush"
	unit_tool = "place"
	selected = NONE
	overlay_key = ""
	set_flag = false
	_pointer = NONE
	reset_view()
	_validate_selection()


func save_map() -> bool:
	_finish_gesture()
	if not doc.save():
		app.toast(doc.last_error, true)
		return false
	_sfx("save")
	app.toast("已保存草稿 · " + ed.data.name)
	return true


func save_copy() -> void:
	dialog("copy")


func open_folder() -> void:
	if not doc.ensure_directory():
		app.toast(doc.last_error, true)
		return
	if OS.shell_open(ProjectSettings.globalize_path(doc.library.directory)) != OK:
		app.toast("无法打开地图目录", true)


func export_map() -> void:
	_recheck()
	if not doc.issues.is_empty():
		dialog("checks")
	elif FileAccess.file_exists(doc.resource_path()):
		app.ask("替换已导出的关卡", "将覆盖地图目录中的同名 .tres 资源。草稿不会改变。", "替换", _write_resource)
	else:
		_write_resource()


func _write_resource() -> void:
	if doc.export_tres():
		app.toast("已导出至地图目录 · " + ed.data.id + ".tres")
	else:
		app.toast(doc.last_error, true)


func playtest() -> void:
	_recheck()
	if not doc.issues.is_empty():
		dialog("checks")
		return
	app.go("battle", {"test": true, "map": ed.data.duplicate(true), "session": ed, "view": _view()})
