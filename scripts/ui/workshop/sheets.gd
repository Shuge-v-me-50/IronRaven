extends RefCounted
## 工坊弹窗。文本输入使用原生控件，支持输入法、选区及系统剪贴板。

const Maps := preload("res://scripts/maps/map_library.gd")
const TileAdapter := preload("res://scripts/maps/tilemap_adapter.gd")
const Simulation := preload("res://scripts/ui/workshop/simulation.gd")
const SLOTS := {"weapon": "武器", "armor": "防具", "charm": "饰品"}
const PREVIEW := {
	".": Color("68814f"), "g": Color("365b45"), "d": Color("ab8658"),
	"s": Color("a7a498"), "b": Color("e3b577"), "~": Color("335f71"),
	"#": Color("4b5354"), "r": Color("565b5f"), "t": Color("224638"),
}
const HELP := [
	["Ctrl + N / O", "新建 / 打开关卡"], ["Ctrl + S", "保存草稿"],
	["Ctrl + Shift + S", "另存副本"], ["Ctrl + Z / Y", "撤销 / 重做"],
	["F5 / F6", "试战 / 自动推演"], ["Tab / Shift + Tab", "切换编辑页"],
	["滚轮 / + / −", "缩放棋盘"], ["中键 / 空格拖动", "平移棋盘"],
	["Home", "复位视角"], ["G / V", "网格 / 俯视"],
	["数字 1 至 9", "选择地形"], ["B / F / I", "画笔 / 填充 / 取样"],
	["U / M", "布兵 / 关卡"], ["Delete", "移除选中单位"],
	["L / [ / ]", "名册 / 上一人 / 下一人"], ["Shift + 单击", "忽略立绘，按格选取"],
	["右键", "取样或取消操作"], ["Esc", "取消 / 返回"],
]

var mode := ""
var info := {}
var message := ""
var input: Control
var p
var page_index := 0
var builtin := false
var drills := false
var entries := []
var rejected := []
var showing_errors := false
var simulation: Simulation
var _retired: Simulation
var width := 9
var height := 9
var biome := "river"


func show(page, kind: String, options := {}) -> void:
	hide()
	p = page
	p._regions.clear()
	if p.app.has_method("dismiss_toast"):
		p.app.dismiss_toast()
	mode = kind
	info = options
	page_index = 0
	match mode:
		"new":
			width = 9
			height = 9
			biome = "river"
			_line(Rect2(462, 288, 516, 46), "新战场", 24)
		"resize":
			width = p.ed.data.width
			height = p.ed.data.height
		"open":
			_open_list(false)
		"simulation":
			simulation = Simulation.new(p.ed.data, p.db)
		"roster":
			for side in 2:
				for unit in p.doc.units.values():
					if unit.side == side:
						entries.append(unit.id)
			var selected: String = p.ed.spawn_at(p.selected).get("id", "")
			page_index = floori(maxi(0, entries.find(selected)) / float(_page_size()))
		"copy", "name":
			_line(Rect2(462, 352, 516, 47), p.doc.copy_title() if kind == "copy" else p.ed.data.name, 24)
		"number":
			_line(Rect2(462, 352, 516, 47), str(info.value), 5)
		"intro":
			var multi := TextEdit.new()
			multi.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			multi.text = p.ed.data.intro
			multi.placeholder_text = "填写这场战斗的背景或作战提示"
			_mount(multi, Rect2(432, 266, 576, 221))
			multi.text_changed.connect(_clear_error)
		"template":
			entries = p.db.units.keys()
		"reward", "gear":
			entries = [""]
			var spawn: Dictionary = p.ed.spawn_at(p.selected)
			for id in p.db.gear:
				if kind == "reward" or (not spawn.is_empty() and p.db.gear[id].slot == info.slot and p.db.can_equip(spawn.unit, id)):
					entries.append(id)


func hide() -> void:
	if mode != "":
		p._regions.clear()
	mode = ""
	if simulation != null and simulation.pending():
		_retired = simulation
	simulation = null
	info = {}
	message = ""
	entries = []
	rejected = []
	showing_errors = false
	if is_instance_valid(input):
		input.hide()
		input.release_focus()
		input.queue_free()
	input = null


func tick() -> void:
	# 窗口关闭后不再推进旧对局。急速重复打开时也只保留一个在途的后台任务。
	if _retired != null:
		if not _retired.collect():
			return
		_retired = null
	if simulation != null:
		simulation.advance()


func shutdown() -> void:
	if _retired != null:
		_retired.collect(true)
	if simulation != null:
		simulation.collect(true)


func _mount(node: Control, bounds: Rect2) -> void:
	input = node
	p.add_child(node)
	p.style_input(node, 19)
	node.position = bounds.position
	node.size = bounds.size
	node.gui_input.connect(_text_key)
	node.grab_focus()


func _line(bounds: Rect2, value: String, limit: int) -> void:
	var line := LineEdit.new()
	line.text = value
	line.max_length = limit
	line.select_all_on_focus = true
	_mount(line, bounds)
	line.text_submitted.connect(func(_text): _submit())
	line.text_changed.connect(func(_text): _clear_error())
	line.select_all()


func _clear_error() -> void:
	message = ""


func _text_key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		input.accept_event()
		hide()
	elif mode == "intro" and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and (event.ctrl_pressed or event.meta_pressed):
		input.accept_event()
		_submit()


func on_event(_page, event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			hide()
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and mode in ["new", "resize", "copy", "name", "number"]:
			_submit()
		elif event.keycode == KEY_F1 and mode == "help":
			hide()
		elif event.keycode == KEY_L and mode == "roster":
			hide()
		elif event.keycode == KEY_F6 and mode == "checks":
			p.simulate()
		elif event.keycode == KEY_F5 and mode in ["checks", "simulation"]:
			_start()
		elif _page_count() > 1:
			match event.keycode:
				KEY_PAGEUP, KEY_LEFT: _step_page(-1)
				KEY_PAGEDOWN, KEY_RIGHT: _step_page(1)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			hide()
		elif event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP] and _page_count() > 1:
			_step_page(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
	return true


func paint(page) -> void:
	p = page
	match mode:
		"new", "resize": _size_sheet()
		"copy", "name", "intro", "number": _text_sheet()
		"open": _open_sheet()
		"leave": _leave_sheet()
		"checks": _checks_sheet()
		"simulation": _simulation_sheet()
		"roster": _roster_sheet()
		"help": _help_sheet()
		"gear", "reward": _items_sheet()
		"template": _template_sheet()


func _frame(r: Rect2, title: String) -> void:
	p.box(r, p.PANEL, p.EDGE, true)
	p.txt(title, r.position.x + 32, r.position.y + 22, 25, p.GOLD, r.size.x - 140, 0, true)
	p.button(Rect2(r.end.x - 93, r.position.y + 23, 64, 32), "关闭", hide, "quiet", "返回编辑  Esc", true, 16)
	p.rule(r.position.x + 32, r.position.y + 70, r.size.x - 64)


func _actions(r: Rect2, label: String) -> void:
	p.button(Rect2(r.end.x - 284, r.end.y - 70, 111, 42), "取消", hide)
	p.button(Rect2(r.end.x - 163, r.end.y - 70, 131, 42), label, _submit, "gold")


func _error_or(text: String, x: float, y: float, w: float, color: Color) -> void:
	p.txt(message if message != "" else text, x, y, 16, p.RED if message != "" else color, w)


func _text_sheet() -> void:
	var bounds := Rect2(430, 253, 580, 304)
	var title := "编辑关卡名"
	var hint := "最多 24 字"
	var action := "完成"
	match mode:
		"copy":
			title = "另存副本"
			hint = "原文件保持不变，保存后会切换到新副本。"
			action = "保存副本"
		"number":
			title = info.name
			hint = "请输入 %d 到 %d 之间的整数" % [info.low, info.high]
			if info.field == "limit":
				hint += "  ·  0 表示不限"
		"intro":
			bounds = Rect2(400, 165, 640, 480)
			title = "编辑关卡简介"
			hint = "%d / 320 字    ·    Ctrl + Enter 完成" % input.text.length()
	_frame(bounds, title)
	_error_or(hint, bounds.position.x + 32, input.position.y + input.size.y + 19, bounds.size.x - 64, p.MUTED)
	_actions(bounds, action)


func _submit() -> void:
	var value: String = input.text.strip_edges() if is_instance_valid(input) else ""
	if mode in ["new", "name", "copy"] and value.is_empty():
		message = "请填写关卡名"
		input.grab_focus()
		return
	match mode:
		"new":
			if not p.doc.create(value, width, height, biome):
				message = p.doc.last_error
				return
			p.opened()
			return
		"resize":
			if p.apply_edit(p.ed.resize(width, height)):
				p.reset_view()
		"copy":
			if not p.doc.save_as(value):
				message = p.doc.last_error
				return
			p.app.toast("已保存并切换到副本 · " + value)
		"name":
			p.metadata({"name": value})
		"intro":
			if input.text.length() > 320:
				message = "简介最多 320 字，当前 %d 字" % input.text.length()
				input.grab_focus()
				return
			p.metadata({"intro": input.text})
		"number":
			if not value.is_valid_int() or int(value) < info.low or int(value) > info.high:
				message = "请输入 %d 到 %d 之间的整数" % [info.low, info.high]
				input.grab_focus()
				return
			p.set_number(info.field, int(value))
	hide()


func _choose_biome(id: String) -> void:
	biome = id


func _change_side(horizontal: bool, amount: int) -> void:
	if horizontal:
		width = clampi(width + amount, Maps.MIN_SIDE, Maps.MAX_SIDE)
	else:
		height = clampi(height + amount, Maps.MIN_SIDE, Maps.MAX_SIDE)


func _size_stepper(x: float, y: float, horizontal: bool) -> void:
	var number := width if horizontal else height
	p.txt("列数" if horizontal else "行数", x, y + 9, 17, p.CREAM)
	p.button(Rect2(x + 60, y, 42, 41), "−", _change_side.bind(horizontal, -1), "plain", "", number > Maps.MIN_SIDE)
	p.txt(str(number), x + 103, y + 8, 19, p.GOLD, 86, 1)
	p.button(Rect2(x + 190, y, 42, 41), "+", _change_side.bind(horizontal, 1), "plain", "", number < Maps.MAX_SIDE)


func _size_sheet() -> void:
	var create := mode == "new"
	var r := Rect2(430, 177, 580, 456) if create else Rect2(430, 226, 580, 358)
	_frame(r, "新建关卡" if create else "调整地图尺寸")
	var y := 358 if create else 326
	_size_stepper(462, y, true)
	_size_stepper(746, y, false)
	if create:
		p.txt("关卡名", 462, 256, 16, p.MUTED)
		p.txt("环境", 462, 426, 16, p.MUTED)
		for i in Maps.BIOMES.size():
			var id: String = Maps.BIOMES.keys()[i]
			p.button(Rect2(462 + i * 175, 458, 166, 40), Maps.BIOMES[id], _choose_biome.bind(id),
				"active" if id == biome else "plain")
		_error_or("初始地形为草地  ·  每边 4 至 18 格", 462, 518, 516, p.MUTED)
	else:
		var cropped: int = p.doc.crop_count(width, height)
		var shrink: bool = width < p.ed.data.width or height < p.ed.data.height
		p.txt("保留左上角，新增区域铺草地。", 462, 393, 17, p.CREAM, 516)
		var hint := "可在编辑器里撤销本次调整"
		if shrink:
			hint = "将裁掉边缘地块，移除 %d 名越界单位。可撤销。" % cropped
		_error_or(hint, 462, 435, 516, p.RED if cropped > 0 else p.MUTED)
	_actions(r, "创建地图" if create else "应用尺寸")


func _leave_sheet() -> void:
	_frame(Rect2(406, 268, 628, 274), "还有未保存的更改")
	p.txt("是否先保存《%s》？" % p.ed.data.name, 438, 366, 19, p.CREAM, 564)
	_error_or("不保存将丢弃本次更改。", 438, 407, 566, p.MUTED)
	p.button(Rect2(438, 467, 130, 44), "不保存", _continue.bind(false), "danger")
	p.button(Rect2(708, 467, 110, 44), "取消", hide)
	p.button(Rect2(829, 467, 173, 44), "保存并继续", _continue.bind(true), "gold")


func _continue(save: bool) -> void:
	if save and not p.save_map():
		message = p.doc.last_error
		return
	var after: Callable = info.action
	hide()
	after.call()


func _open_list(use_builtin: bool) -> void:
	p._regions.clear()
	builtin = use_builtin
	drills = false
	entries = []
	rejected = []
	showing_errors = false
	page_index = 0
	message = ""
	if builtin:
		for id in Maps.CONTRACTS:
			var map := Maps.builtin(id)
			var errors := Maps.validate(map,p.db,false)
			if errors.is_empty():
				entries.append({"map": map})
			else:
				rejected.append({"file":id+".tres","error":errors[0]})
		showing_errors = entries.is_empty() and not rejected.is_empty()
	else:
		entries = p.doc.library.library(p.db, rejected)
		showing_errors = entries.is_empty() and not rejected.is_empty()
		var utc_offset: int = Time.get_time_zone_from_system().bias * 60
		for entry in entries:
			entry.stamp = Time.get_datetime_string_from_unix_time(entry.time + utc_offset, true).left(16)


func _drills() -> void:
	p._regions.clear()
	builtin = true
	drills = true
	showing_errors = false
	message = ""
	page_index = 0
	entries = []
	rejected = []
	for map in Maps.drills(p.db):
		entries.append({"map":map})


func _reload_entries() -> void:
	if drills:
		_drills()
	else:
		_open_list(builtin)


func _sample_source() -> void:
	var sample := TileAdapter.sample_original()
	if sample.is_empty():
		message = "原场景的默认取样区域不可用，请检查地形与坐标"
		return
	if not p.doc.load_map(sample, true):
		message = p.doc.last_error
		return
	p.opened()
	p.app.toast("已从原地图取样 12 × 10 格")


func _open_selected(index: int) -> void:
	var entry: Dictionary = entries[index]
	var data: Dictionary = entry.map if builtin else p.doc.library.read_map(entry.file, p.db)
	if data.is_empty():
		message = p.doc.library.last_error
		return
	if not p.doc.load_map(data, builtin, not builtin):
		message = p.doc.last_error
		return
	p.opened()
	p.app.toast("已打开内置副本" if builtin else "已打开草稿")


func _page_size() -> int:
	if mode == "roster":
		return 10
	if mode == "template":
		return 9
	return 5


func _page_count() -> int:
	var total := rejected.size() if showing_errors else entries.size()
	return maxi(1, ceili(float(total) / _page_size()))


func _step_page(direction: int) -> void:
	var next := clampi(page_index + direction, 0, _page_count() - 1)
	if next != page_index:
		page_index = next
		p._regions.clear()


func _pager(x: float, y: float) -> void:
	var count := _page_count()
	if count <= 1:
		return
	p.button(Rect2(x, y, 81, 35), "上一页", _step_page.bind(-1), "plain", "", page_index > 0, 15)
	p.txt("%d / %d" % [page_index + 1, count], x + 82, y + 7, 16, p.MUTED, 79, 1)
	p.button(Rect2(x + 162, y, 81, 35), "下一页", _step_page.bind(1), "plain", "", page_index + 1 < count, 15)


func _mini_map(map: Dictionary, area: Rect2) -> void:
	p.rect(area, p.INK)
	var size := minf(area.size.x / map.width, area.size.y / map.height)
	var origin := area.get_center() - Vector2(map.width, map.height) * size * 0.5
	for y in map.height:
		for x in map.width:
			var a := (origin + Vector2(x, y) * size).round()
			var b := (origin + Vector2(x + 1, y + 1) * size).round()
			p.rect(Rect2(a, b - a), PREVIEW.get(map.rows[y][x], p.EDGE))
	for spawn in map.spawns:
		var center := origin + (Vector2(spawn.pos) + Vector2(0.5, 0.5)) * size
		p.diamond(center, maxf(1.8, size * 0.47), p.TEAL if spawn.side == 0 else p.RED)


func _open_sheet() -> void:
	_frame(Rect2(323, 82, 794, 646), "打开关卡")
	p.button(Rect2(355, 170, 153, 39), "我的草稿", _open_list.bind(false), "plain" if builtin else "active")
	p.button(Rect2(518, 170, 124, 39), "内置关卡", _open_list.bind(true), "active" if builtin and not drills else "plain")
	p.button(Rect2(652, 170, 114, 39), "练习模板", _drills, "active" if drills else "plain")
	p.button(Rect2(776, 170, 121, 39), "从原图取样", _sample_source, "plain", "从原始 TileMapLayer 读取石岸驿道\n保留原场景，新建可编辑副本", true, 16)
	p.button(Rect2(902, 171, 77, 37), "刷新", _reload_entries, "quiet")
	p.button(Rect2(987, 171, 98, 37), "地图目录", p.open_folder, "plain", "把关卡 JSON 放在这里，然后刷新", true, 16)
	if showing_errors:
		_rejected_files()
		return
	if entries.is_empty() and builtin:
		p.txt("没有可用的关卡，请检查地图资源",355,342,21,p.GOLD,730,1,true)
	elif entries.is_empty():
		p.txt("暂时没有本地草稿", 355, 342, 22, p.GOLD, 730, 1, true)
		p.txt("可打开内置关卡作为副本，或将关卡 JSON 放入地图目录后刷新。", 355, 390, 16, p.MUTED, 730, 1)
		p.button(Rect2(633, 448, 174, 42), "查看内置关卡", _open_list.bind(true))
	var offset := _page_size() * page_index
	for i in mini(_page_size(), entries.size() - offset):
		var index := i + offset
		var entry: Dictionary = entries[index]
		var data: Dictionary = entry.map
		var r := Rect2(355, 227 + i * 82, 730, 74)
		var hot: bool = p.hit(r, _open_selected.bind(index), data.intro.replace("\n", " ") if builtin else entry.file)
		p.rect(r, p.SUB if hot else p.INK, p.GOLD if hot else p.EDGE)
		_mini_map(data, Rect2(r.position.x + 9, r.position.y + 8, 82, 58))
		p.txt(data.name, r.position.x + 108, r.position.y + 10, 18, p.CREAM, 431)
		var line := "%s  ·  %d × %d  ·  %s  ·  %d 人" % [
			Maps.BIOMES[data.biome], data.width, data.height, Maps.GOALS[data.objective], data.spawns.size()]
		p.txt(line, r.position.x + 108, r.position.y + 40, 15, p.MUTED, 421)
		var right := "编辑副本" if builtin else "打开"
		p.txt(right, r.end.x - 180, r.position.y + (24 if builtin else 10), 16, p.GOLD, 158, 2)
		if not builtin:
			p.txt(entry.stamp, r.end.x - 195, r.position.y + 40, 14, p.MUTED, 173, 2)
	var hint := "内置关卡将另建可编辑副本" if builtin else "共 %d 份草稿  ·  按最近修改排序" % entries.size()
	if drills:
		hint = "悬停查看打法    ·    点击编辑，F5 试战"
		if entries.size() <= 3 and not entries.is_empty():
			p.rule(355,504,730)
			p.txt("练习技巧",356,533,19,p.GOLD,163,0,true)
			p.para("先按 F6 自动推演，再修改出手速度或装备品阶，观察胜负变化。\n手动试战中按 Ctrl+Z 回溯，地图和战役进度保持不变。",Rect2(356,575,727,78),16,p.MUTED,11)
	if not rejected.is_empty() and message == "":
		p.txt("可用草稿 %d 份" % entries.size(), 355, 669, 16, p.MUTED, 191)
		p.button(Rect2(561, 661, 240, 35), "未读取 %d 份  ·  查看原因" % rejected.size(), _toggle_errors, "danger", "", true, 16)
	else:
		_error_or(hint, 355, 669, 462, p.MUTED)
	_pager(842, 661)


func _toggle_errors() -> void:
	showing_errors = not showing_errors
	page_index = 0
	message = ""
	p._regions.clear()


func _rejected_files() -> void:
	var offset := page_index * _page_size()
	for i in mini(_page_size(), rejected.size() - offset):
		var entry: Dictionary = rejected[offset + i]
		var r := Rect2(355, 227 + i * 82, 730, 74)
		p.rect(r, p.INK, p.EDGE)
		p.diamond(r.position + Vector2(20, 23), 4, p.RED)
		p.txt(entry.file, 391, r.position.y + 10, 17, p.CREAM, 676)
		p.txt(entry.error, 391, r.position.y + 39, 16, p.RED, 676)
		if entry.file.length() > 39 or entry.error.length() > 41:
			p.hit(r, Callable(), entry.file + "\n" + entry.error, false)
	_error_or("修正文件后点刷新，原文件未改动。", 355, 669, 294, p.MUTED)
	if not entries.is_empty():
		p.button(Rect2(654, 661, 147, 35), "返回可用草稿", _toggle_errors, "plain", "", true, 16)
	_pager(842, 661)


func _choose_item(id: String) -> void:
	if mode == "reward":
		p.metadata({"reward": id})
	elif info.current != id:
		p.apply_edit(p.doc.wear(p.selected, info.slot, id))
	hide()


func _items_sheet() -> void:
	var reward := mode == "reward"
	var current: String = p.ed.data.reward if reward else info.current
	_frame(Rect2(414, 132, 612, 546), "关卡奖励" if reward else "选择" + SLOTS[info.slot])
	var offset := page_index * _page_size()
	for i in mini(_page_size(), entries.size() - offset):
		var id: String = entries[offset + i]
		var item: Dictionary = p.db.gear.get(id, {})
		var r := Rect2(446, 219 + 77 * i, 548, 69)
		var hot: bool = p.hit(r, _choose_item.bind(id), item.get("desc", ""))
		var active := current == id
		p.rect(r, p.SUB if hot or active else p.INK, p.GOLD if hot or active else p.EDGE)
		if id == "":
			p.txt("无奖励" if reward else "卸下此部位", r.position.x + 19, r.position.y + 21, 17, p.CREAM)
		else:
			p.icon(item.slot, Rect2(r.position + Vector2(13, 14), Vector2(42, 42)))
			p.txt(item.name, r.position.x + 68, r.position.y + 8, 18, p.CREAM, 364)
			p.txt(item.desc, r.position.x + 68, r.position.y + 36, 15, p.MUTED, 456)
		if active:
			p.txt("当前", r.end.x - 71, r.position.y + 12, 15, p.GOLD, 56, 2)
	p.txt("试战不会发放奖励" if reward else "仅列出本职业可用的装备", 446, 624, 15, p.MUTED, 277)
	_pager(751, 615)


func _change_template(id: String) -> void:
	p.edit_spawn({"unit": id})
	hide()


func _roster_sheet() -> void:
	var shift := (5 - clampi(ceili(entries.size() / 2.0), 2, 5)) * 41
	_frame(Rect2(308, 113 + shift, 824, 584 - shift * 2), "布兵名册    ·    我方 %d    敌军 %d" % p.doc.counts)
	var offset := page_index * _page_size()
	var hint := "点击定位到布兵格    ·    编辑时按 [ 或 ] 切换单位"
	for i in mini(_page_size(), entries.size() - offset):
		var id: String = entries[offset + i]
		var unit: Dictionary = p.doc.units[id]
		var r := Rect2(340 + (i % 2) * 386, 204 + shift + floori(i / 2.0) * 82, 374, 74)
		var selected: bool = unit.pos == p.selected
		var hot: bool = p.hit(r, p.locate.bind(id))
		if hot:
			hint = "点击定位并编辑    ·    单位编号  " + id
		p.rect(r, p.SUB if hot or selected else p.INK, p.GOLD if hot or selected else p.EDGE)
		p.portrait(unit.art, Rect2(r.position + Vector2(10, 10), Vector2(54, 54)), unit.side, selected)
		p.txt(unit.name, r.position.x + 78, r.position.y + 9, 18, p.CREAM, 178)
		var team := "我方" if unit.side == 0 else "敌军"
		p.txt(team + ("首领" if unit.leader else ""), r.end.x - 108, r.position.y + 10,
			16, p.TEAL if unit.side == 0 else p.RED, 91, 2)
		p.txt("%s  ·  等级 %d" % [p.db.jobs[unit.job].name, unit.level],
			r.position.x + 78, r.position.y + 39, 15, p.MUTED, 174)
		p.txt("坐标 %d, %d" % [unit.pos.x, unit.pos.y], r.end.x - 119, r.position.y + 39, 15, p.GOLD, 102, 2)
	p.rule(340, 619 - shift, 760)
	p.txt(hint, 340, 644 - shift, 16, p.MUTED, 501)
	_pager(857, 637 - shift)


func _simulation_sheet() -> void:
	var sim := simulation
	var running := sim.status == "running"
	_frame(Rect2(334, 111, 772, 588), "自动推演    ·    " + p.ed.data.name)
	var titles := {"running": "推演中", "win": "我方胜利", "lose": "我方战败",
		"stalemate": "战局僵持", "capped": "推演中止", "error": "推演失败"}
	var color: Color = p.GOLD
	if sim.status == "win":
		color = p.TEAL
	elif sim.status in ["lose", "error"]:
		color = p.RED
	var title: String = titles[sim.status]
	var reason := sim.reason
	if running:
		title += "·".repeat(1 + floori(p.elapsed * 4) % 3)
		reason = "双方自动行动，最多推演 %d 次行动。可随时返回编辑。" % Simulation.ACTION_CAP
	p.txt(title, 366, 200, 25, color, 141, 0, true)
	p.txt(reason, 513, 207, 17, p.CREAM, 561)
	var stats := [["双方行动", sim.actions], ["行动刻度", sim.clock], ["我方击杀", sim.kills], ["我方连招", sim.combos]]
	for i in stats.size():
		var x := 366 + i * 180
		p.rect(Rect2(x, 254, 168, 81), p.INK, p.EDGE)
		p.txt(stats[i][0], x, 264, 15, p.MUTED, 168, 1)
		p.roman(str(stats[i][1]), x, 288, 29, p.GOLD, 168, 1)
	var leader := "敌军首领    未指定"
	if sim.leaders.size() == 1:
		var target: Dictionary = sim.leaders[0]
		leader = "敌军首领    %s  ·  %s" % [p.doc.units[target.id].name, "已击败" if target.hp == 0 else "存活"]
	elif sim.leaders.size() > 1:
		var fallen := 0
		for target in sim.leaders:
			fallen += int(target.hp == 0)
		leader = "敌军首领    已击败 %d / %d" % [fallen, sim.leaders.size()]
	p.txt(leader, 366, 356, 17, p.CREAM, 384)
	var limit: int = p.ed.data.limit
	var limit_label := "不限行动" if limit == 0 else "限 %d 次行动" % limit
	p.txt(Maps.GOALS[p.ed.data.objective] + "  ·  " + limit_label, 754, 357, 16, p.MUTED, 320, 2)
	p.rule(366, 393, 708)
	var hovered := _survivors(0, 366)
	var enemy := _survivors(1, 730)
	if not enemy.is_empty():
		hovered = enemy
	p.rule(366, 615, 708)
	if not hovered.is_empty():
		var unit: Dictionary = p.doc.units[hovered.id]
		p.txt("%s%s  ·  等级 %d  ·  生命 %d / %d" % [unit.name, "（首领）" if unit.leader else "",
			unit.level, hovered.hp, unit.max_hp], 366, 629, 16, p.CREAM, 378)
		p.txt("出发 %d, %d    →    现处 %d, %d    ·    点击编辑" % [unit.pos.x, unit.pos.y, hovered.pos.x, hovered.pos.y],
			366, 657, 15, p.MUTED, 378)
	else:
		p.txt("草稿与战役进度保持不变" if running else "点击存活头像可返回编辑", 366, 647, 15, p.MUTED, 329)
	p.button(Rect2(757, 633, 150, 42), "返回编辑", hide, "plain", "停止推演，返回地图  Esc")
	p.button(Rect2(919, 633, 155, 42), "开始试战", _start, "gold", "从初始布兵开始  F5")


func _survivors(side: int, x: int) -> Dictionary:
	var hovered := {}
	var alive: Array = simulation.survivors[side]
	var color: Color = p.TEAL if side == 0 else p.RED
	var label := "我方存活" if side == 0 else "敌军存活"
	p.diamond(Vector2(x + 5, 421), 4, color)
	p.txt("%s    %d / %d" % [label, alive.size(), p.doc.counts[side]], x + 19, 408, 17, color, 320)
	if alive.is_empty():
		p.txt("无存活单位", x, 499, 17, p.MUTED, 344, 1)
		return hovered
	var columns := 5 if alive.size() <= 10 else (6 if alive.size() <= 18 else 8)
	var size := 58 if columns == 5 else (45 if columns == 6 else 36)
	var spacing := 70 if columns == 5 else (55 if columns == 6 else 42)
	for i in alive.size():
		var item: Dictionary = alive[i]
		var unit: Dictionary = p.doc.units[item.id]
		var r := Rect2(x + (i % columns) * spacing, 448 + floori(float(i) / columns) * (size + 5), size, size)
		p.portrait(unit.art, r, side, unit.leader)
		p.meter(Rect2(r.position.x, r.end.y - 4, size, 4), float(item.hp) / unit.max_hp, color)
		if p.hit(r, p.locate.bind(item.id)):
			hovered = item
			p.brackets(r.grow(2), p.GOLD, 6)
		if alive.size() <= 5:
			p.txt(unit.name, r.position.x - 4, 519, 15, p.CREAM, size + 8, 1)
			p.txt("%d/%d" % [item.hp, unit.max_hp], r.position.x - 5, 549, 14, color, size + 10, 1)
	return hovered


func _template_sheet() -> void:
	_frame(Rect2(319, 136, 802, 538), "更换角色模板")
	var spawn: Dictionary = p.ed.spawn_at(p.selected)
	var hint := "保留等级、阵营与加成，使用新模板的默认装备。"
	var offset := page_index * _page_size()
	for i in mini(_page_size(), entries.size() - offset):
		var id: String = entries[offset + i]
		var template: Dictionary = p.db.units[id]
		var job: Dictionary = p.db.jobs[template.job]
		var r := Rect2(351 + 250 * (i % 3), 226 + 122 * floori(i / 3.0), 238, 110)
		var hot: bool = p.hit(r, _change_template.bind(id))
		if hot:
			hint = job.desc
		var active: bool = id == spawn.unit
		p.rect(r, p.SUB if hot or active else p.INK, p.GOLD if hot or active else p.EDGE)
		p.portrait(template.art, Rect2(r.position + Vector2(15, 17), Vector2(76, 76)), spawn.side, active)
		p.txt(template.name, r.position.x + 105, r.position.y + 24, 18, p.GOLD if active else p.CREAM, 122)
		p.txt(job.name, r.position.x + 105, r.position.y + 56, 16, p.MUTED, 122)
	p.txt(hint, 351, 614, 16, p.MUTED, 492)
	_pager(846, 607)


func _checks_sheet() -> void:
	var issues: Array = p.doc.issues
	_frame(Rect2(386, 184, 668, 442), "试战检查")
	var data: Dictionary = p.ed.data
	p.txt(data.name + "    ·    " + Maps.GOALS[data.objective], 418, 274, 19, p.CREAM, 604)
	p.txt("我方 %d 人    ·    敌军 %d 人" % p.doc.counts, 418, 311, 16, p.MUTED, 604)
	p.rule(418, 353, 604)
	if issues.is_empty():
		p.txt("布兵与关卡规则检查通过", 418, 370, 19, p.TEAL)
		var description := "试战使用当前布兵与装备，不改变战役进度。"
		if p.doc.disconnected:
			description = "部分目标没有步行路线。可继续试战，请确认能达成胜利条件。"
		p.txt(description, 418, 405, 16, p.GOLD if p.doc.disconnected else p.MUTED, 604)
		p.txt("预计顺序", 418, 457, 17, p.CREAM)
		p.txt("行动刻度", 418, 496, 15, p.MUTED)
		var order: Array = p.doc.opening_order()
		var hovered := {}
		for i in order.size():
			var item: Dictionary = order[i]
			var actor: Dictionary = p.doc.units[item.id]
			var x := 527 + 86 * i
			var r := Rect2(x, 443, 49, 49)
			p.portrait(actor.art, r, actor.side, i == 0)
			p.txt(str(item.time), x, 498, 15, p.GOLD if i == 0 else p.CREAM, 49, 1)
			if p.hit(r, p.locate.bind(actor.id)):
				hovered = actor
				p.brackets(r.grow(2), p.GOLD, 6)
			if i + 1 < order.size():
				p.diamond(Vector2(x + 67, 467), 2, p.EDGE)
		if hovered.is_empty():
			p.txt("点击头像可定位到布兵格", 418, 563, 15, p.MUTED, 255)
		else:
			p.txt("%s  ·  %s  ·  等级 %d" % [hovered.name, "我方" if hovered.side == 0 else "敌军", hovered.level],
				418, 547, 16, p.CREAM, 279)
			p.txt("速度 %d  ·  坐标 %d, %d" % [hovered.spd, hovered.pos.x, hovered.pos.y], 418, 575, 15, p.MUTED, 279)
		p.button(Rect2(707, 551, 151, 44), "自动推演", p.simulate, "plain", "双方全自动行动，无需进入战场  F6")
		p.button(Rect2(870, 551, 152, 44), "开始试战", _start, "gold", "亲自指挥试战  F5")
	else:
		for i in mini(4, issues.size()):
			p.diamond(Vector2(424, 389 + i * 35), 4, p.RED)
			p.txt(issues[i], 441, 376 + i * 35, 17, p.CREAM, 581)
		p.txt("未完成的地图可以保存为草稿", 418, 562, 16, p.MUTED, 316)
		p.button(Rect2(753, 551, 126, 44), "关卡设置", _fix_tab.bind("rules"))
		p.button(Rect2(890, 551, 132, 44), "前往布兵", _fix_tab.bind("units"), "gold")


func _start() -> void:
	hide()
	p.playtest()


func _fix_tab(tab: String) -> void:
	hide()
	p.change_tab(tab)
	if tab == "units":
		p.unit_mode("place")


func _help_sheet() -> void:
	_frame(Rect2(310, 143, 820, 524), "工坊快捷键")
	for i in HELP.size():
		var x := 342 + 389 * floori(i / 9.0)
		var y := 235 + 41 * (i % 9)
		p.txt(HELP[i][0], x, y, 16, p.GOLD, 168)
		p.txt(HELP[i][1], x + 171, y, 16, p.CREAM, 191)
	p.rule(342, 607, 756)
	p.txt("按住 Shift 点击加减按钮，每次调整 10 点。点击数值可直接输入。", 342, 623, 16, p.MUTED, 756)
