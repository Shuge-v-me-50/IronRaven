extends "res://scripts/ui/page.gd"
## 战术操作页。实时输入只发布合法命令；敌我共享战斗状态机与动画。
## 菜单和全局弹窗开启时不会推进 AI，也不会改动队伍或工作稿。

const Board = preload("res://scripts/view/board.gd")
const Maps = preload("res://scripts/maps/map_library.gd")
const Encounter = preload("res://scripts/combat/encounter.gd")
const Motion = preload("res://scripts/view/battle_motion.gd")
const Chain = preload("res://scripts/combat/combo_routes.gd")
const Hud = preload("res://scripts/view/battle_hud.gd")
const Panels = preload("res://scripts/view/battle_panels.gd")
const FIELD := Rect2(30, 99, 1380, 548)
const NONE := Vector2i(-1, -1)

var board := Board.new()
var flow := Encounter.new()
var motion := Motion.new()
var hud := Hud.new()
var panels := Panels.new()
var sim = flow.sim
var context := {}
var skill := ""
var targets := []
var coverage := []
var inspect := ""
var threat := {}
var combos := {}
var cursor := NONE
var route := []
var preview := []
var prediction := {}
var aim := []
var modal := ""
var scroll := 0
var zoom := 1.0
var flat := false
var pan := Vector2.ZERO
var _dragging := false
var _reset_pointer := true
var _mouse_at := DEAD
var _anim_hint := ""
var _hint_remaining := 0.0
var _turn_banner := 0.0
var _navigation_drift := Vector2.ZERO
var _follow := false
var _ui_lock := 0.0
var _keyboard := false
var _stats := {}


func enter(info: Dictionary) -> void:
	context = info.duplicate(true)
	flow.walked.connect(_walked)
	flow.acted.connect(_acted)
	flow.turn_started.connect(_turn)
	flow.finished.connect(_finished)
	context.rewind = context.get("test", false)
	flow.start(context, db, progress)
	if flow.error.is_empty():
		flat = context.get("view", {}).get("flat", false)
		motion.flat = flat
		board.frame(flow.data, FIELD, {"zoom":zoom, "pan":pan, "flat":flat})


func tick(delta: float) -> void:
	if modal != "" or flow.error != "":
		return
	_ui_lock = maxf(0.0, _ui_lock - delta)
	var dt: float = minf(delta, 0.1) * app.speed
	_hint_remaining = maxf(0.0, _hint_remaining - dt)
	_turn_banner = maxf(0.0, _turn_banner - dt)
	if _follow and app.auto_focus and flow.actor != "":
		_show_cell(sim.units[flow.actor].pos)
	_follow = false
	if flow.busy:
		if motion.advance(dt, app.reduced_motion):
			flow.settle()
			if flow.ready_for_human():
				combos = Chain.find(sim, flow.movement, db.skills)
			_reset_pointer = true
			if flow.stalemate:
				app.toast("双方陷入僵局，已停止自动战斗")
				flow.stalemate = false
	else:
		flow.step(dt)
	if not flow.busy and flow.ready_for_human() and not _dragging:
		if not _keyboard and (mouse != _mouse_at or _reset_pointer):
			_mouse_at = mouse
			_update_pointer(_mouse_cell(mouse))
	_reset_pointer = false


func _turn(id: String) -> void:
	sim = flow.sim
	_clear()
	_stats = {}
	combos = Chain.find(sim, flow.movement, db.skills) if flow.ready_for_human() else {}
	_follow = true
	_ui_lock = 0.09
	_turn_banner = 0.75
	if sim.units[id].side == 0 and not flow.autoplay:
		app.sound.play_sfx("turn")


func _walked(id: String, path: Array) -> void:
	_clear()
	_stats.clear()
	motion.moving(id, path, app.sound)
	motion.advance(0.0001, app.reduced_motion)


func _acted(id: String, action: Dictionary, target: Vector2i, before: Dictionary, reports: Array) -> void:
	_clear()
	motion.action(id, action, target, before, reports, app.sound)
	_anim_hint = before[id].name + "    ·    " + action.get("name", "待机防御")
	_hint_remaining = 0.95
	if app.auto_focus:
		_show_cell(target)


func _finished(won: bool) -> void:
	_clear()
	_ui_lock = 0.24
	app.overlay.clear_notice()
	app.sound.music("off")
	app.sound.play_sfx("win" if won else "lose")
	modal = "result"


func _clear() -> void:
	_keyboard = false
	skill = ""
	inspect = ""
	threat = {}
	route = []
	preview = []
	prediction = {}
	aim = []
	cursor = NONE
	targets = []
	coverage = []
	_reset_pointer = true


func _choose_skill(i: int) -> void:
	if not flow.ready_for_human() or modal != "":
		return
	var unit: Dictionary = sim.units[flow.actor]
	if i < 0 or i >= unit.skills.size():
		return
	var key: String = unit.skills[i]
	if not sim.is_ready(key):
		app.toast("战技冷却中", true)
		return
	if skill == key:
		_clear()
		return
	_clear()
	skill = key
	targets = sim.targets(skill)
	coverage = sim.skill_cells(skill)
	if db.skills[skill].target == "self":
		_key_cursor(unit.pos)
	else:
		_update_pointer(_mouse_cell(mouse))


func _inspect(id: String) -> void:
	if modal != "" or flow.busy or not sim.units.has(id) or sim.units[id].hp <= 0:
		return
	var current := inspect
	_clear()
	if id == current:
		return
	inspect = id
	var u: Dictionary = sim.units[id]
	if u.side == 1:
		if not _stats.has(id):
			_stats[id] = flow.danger(id)
		threat = _stats[id]
	_show_cell(u.pos)


func _mouse_cell(pos: Vector2) -> Vector2i:
	if pos.y < 102 or pos.y > 645 or not Rect2(0, 0, 1440, 810).has_point(pos):
		return NONE
	if pos.x < 330 and pos.y > 587:
		return NONE
	if inspect != "" and hud.inspect_box(sim.units[inspect]).has_point(pos):
		return NONE
	var cell := board.pick(pos)
	var body := board.pick_actor(pos)
	# 站在斜前方的模型会遮住身后格心。格心保留移动热区，Shift 可穿透整个模型。
	var offset := (pos - board.point(cell)).abs() / board.scale
	if Maps.inside(flow.data, cell) and Input.is_key_pressed(KEY_SHIFT):
		return cell
	if skill == "" and inspect == "" and not sim.moved and cell in flow.movement and sim.unit_at(cell) == "":
		if offset.x + 2.0 * offset.y <= 9.5:
			return cell
	# 瞄准时优先命中身体与底座。
	if body != "" and sim.units.has(body):
		if skill != "" and cell in targets and sim.units[body].pos not in targets:
			return cell
		if skill != "" and sim.units[body].pos in targets:
			return sim.units[body].pos
		if not Maps.inside(flow.data, cell) or sim.unit_at(cell) == "" or sim.units[body].pos == cell:
			return sim.units[body].pos
	if Maps.inside(flow.data, cell):
		return cell
	return NONE


func _update_pointer(cell: Vector2i) -> void:
	cursor = cell
	route = []
	preview = []
	prediction = {}
	aim = []
	if not flow.ready_for_human() or cursor == NONE:
		return
	if skill != "":
		if cursor in targets:
			prediction = sim.forecast(skill, cursor)
			for event in prediction.get("immediate", []):
				if event.type in ["damage", "heal", "guard"] and not event.has("source"):
					preview.append(event)
			for hit in preview:
				aim.append(hit.from)
		return
	if inspect == "" and cursor in flow.movement and not sim.moved:
		route = sim.path_to(cursor)


func _click(cell: Vector2i) -> void:
	if not flow.ready_for_human() or _ui_lock > 0:
		return
	if cell == NONE:
		_clear()
		return
	var id: String = sim.unit_at(cell)
	if skill != "":
		if cell in targets:
			flow.use(skill, cell)
		elif id == "" and cell in flow.movement and not sim.moved:
			# 明确要求先退出瞄准，防止误点时意外移动。
			app.toast("正在瞄准，右键返回移动")
		else:
			app.toast("请选择高亮的有效目标", true)
		return
	if id != "":
		_inspect(id)
	elif inspect != "":
		_clear()
	elif not sim.moved and cell in flow.movement:
		flow.walk(cell)
	elif sim.moved:
		app.toast("本次已移动，可撤回或选择战技")
	elif not Maps.passable(flow.data, cell):
		app.toast("这里无法通行", true)
	else:
		app.toast("超出本次移动范围", true)


func _undo() -> void:
	if flow.ready_for_human() and sim.can_undo:
		flow.undo()


func _rewind(turn := -1) -> void:
	if not flow.test or flow.busy:
		return
	if turn == -1:
		turn = flow.previous_turn()
	if not flow.can_rewind(turn):
		app.toast("没有更早的我方行动")
		return
	modal = ""
	_dragging = false
	scroll = 0
	motion = Motion.new()
	motion.flat = flat
	_hint_remaining = 0
	if flow.rewind_to(turn):
		app.sound.music("battle")
		app.toast("已回到第 %d 次行动    ·    %s" % [turn,sim.units[flow.actor].name])


func _wait() -> void:
	if flow.ready_for_human() and _ui_lock <= 0 and modal == "":
		flow.wait_action()


func _cancel(pause_if_empty := true) -> void:
	if modal == "result":
		return
	if modal != "":
		modal = ""
	elif skill != "" or inspect != "":
		_clear()
	elif sim.can_undo and flow.ready_for_human():
		_undo()
	elif pause_if_empty:
		_pause()


func _pause() -> void:
	_dragging = false
	modal = "pause"


func _log() -> void:
	modal = "log"
	scroll = 0
	_dragging = false


func _dismiss() -> void:
	modal = "result" if not flow.outcome.is_empty() else ""
	_reset_pointer = true


func _back() -> void:
	if flow.test:
		if context.has("session"):
			app.go("workshop", {"session":context.session, "view":context.get("view", {})})
		else:
			app.go("workshop", {"map":context.get("map", {})})
	else:
		app.go("contracts", {"index":flow.index})


func _request_back() -> void:
	if flow.test or modal == "result" or flow.error != "":
		_back()
	else:
		app.ask("撤离战场", "本次委托尚未完成。撤离后将回到出征前的状态。", "撤离", _back)


func _restart() -> void:
	app.go("battle", context)


func _ask_restart() -> void:
	app.ask("重新开战", "舍弃本局行动，从最初的站位重新开始。", "重新开始", _restart)


func _next() -> void:
	if flow.index + 1 < Maps.CONTRACTS.size() and sim.result == "win":
		app.go("contracts", {"index":flow.index + 1})
	else:
		_back()


func _auto() -> void:
	if modal != "" or sim.result != "":
		return
	flow.set_auto(not flow.autoplay)
	_clear()
	combos = Chain.find(sim, flow.movement, db.skills) if flow.ready_for_human() else {}
	app.toast("已开启自动战斗" if flow.autoplay else "已恢复手动操作")


func _toggle_grid() -> void:
	app.show_grid = not app.show_grid
	app.apply_settings()


func _toggle_flat() -> void:
	if modal != "":
		return
	flat = not flat
	motion.flat = flat
	_reset_view()
	board.frame(flow.data,FIELD,{"flat":flat})
	if flow.busy:
		motion.advance(0,app.reduced_motion)


func _reset_view() -> void:
	pan = Vector2.ZERO
	zoom = 1.0
	_reset_pointer = true


func _show_cell(cell: Vector2i) -> void:
	var pos := board.point(cell)
	var at := Vector2(clampf(pos.x, 193, 1180 if inspect == "" else 1060), clampf(pos.y, 200, 595))
	pan += at - pos
	_limit_pan()


func _limit_pan() -> void:
	var limit := Vector2(maxf(140, board.view_size.x * 0.45), maxf(90, board.view_size.y * 0.43))
	pan = pan.clamp(-limit, limit)
	_reset_pointer = true


func _zoom(change: float, focus: Vector2) -> void:
	var old := zoom
	zoom = clampf(snappedf(zoom + change, 0.1), 0.7, 2.5)
	pan = (focus - FIELD.get_center()) - (focus - FIELD.get_center() - pan) * (zoom / old)
	_limit_pan()


func _cycle_target(direction: int) -> void:
	var list := targets.duplicate()
	if skill == "":
		for u in sim.units.values():
			if u.hp > 0 and u.side == 1:
				list.append(u.pos)
	if list.is_empty():
		return
	var idx := list.find(cursor)
	if idx == -1 and inspect != "":
		idx = list.find(sim.units[inspect].pos)
	var next: Vector2i = list[0 if idx < 0 else posmod(idx + direction, list.size())]
	if skill == "":
		_inspect(sim.unit_at(next))
	_show_cell(next)
	_key_cursor(next)


func _key_cursor(cell: Vector2i) -> void:
	if Maps.inside(flow.data, cell):
		_reset_pointer = false
		_keyboard = true
		_navigation_drift = Vector2.ZERO
		_update_pointer(cell)


func paint() -> void:
	if not flow.error.is_empty():
		backdrop()
		header("战场检查", "", _back)
		txt(flow.error, 155, 362, 25, RED, 1130, 1)
		button(Rect2(635, 426, 170, 50), "返回", _back)
		return
	var visible: Dictionary = motion.visible_units(sim.units)
	var opts := {"mode":"battle", "grid":app.show_grid, "pan":pan, "zoom":zoom, "flat":flat, "inspect":inspect,
		"cursor":cursor, "active":flow.actor, "threat":threat, "path":route, "targets":targets, "coverage":coverage,
		"area":aim, "friendly":skill != "" and db.skills[skill].target != "enemy"}
	if flow.actor != "":
		opts.selected = visible[flow.actor].pos if motion.kind != "move" else NONE
	if flow.ready_for_human() and skill == "" and inspect == "":
		opts.reachable = flow.movement
		if not combos.has(visible[flow.actor].pos):
			opts.combo_cells = combos
	motion.apply(opts)
	board.render(self, flow.data, visible, FIELD, opts)
	motion.paint(self, board)
	hud.paint(self, visible)
	if modal != "":
		veil()
		panels.paint(self)


func on_event(event: InputEvent) -> bool:
	if not flow.error.is_empty():
		if event is InputEventKey and event.keycode == KEY_ESCAPE:
			_back()
		return true
	if event is InputEventKey and event.keycode == KEY_Z and (event.ctrl_pressed or event.meta_pressed):
		if flow.test:
			_rewind()
		elif flow.ready_for_human() and modal == "":
			_undo()
		return true
	if modal != "":
		return panels.handle(self, event)
	if event is InputEventMouseMotion:
		# 缩放、窗口焦点和鼠标形状变化也可能让 Godot 再次发送相同位置。
		# 只有真实移动超过两个设计像素才从键盘切换回鼠标瞄准。
		if _keyboard:
			_navigation_drift += event.relative
			if _navigation_drift.length_squared() > 4.0:
				_keyboard = false
		if _dragging:
			if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
				pan += event.relative
				_limit_pan()
			else:
				_dragging = false
			return true
		return false
	if event is InputEventMouseButton:
		if event.pressed:
			_keyboard = false
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = event.pressed
			cursor = NONE
			_reset_pointer = true
			return true
		if not event.pressed:
			return false
		match event.button_index:
			MOUSE_BUTTON_RIGHT:
				_cancel(false)
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP:
				if event.position.y > 95 and event.position.y < 645:
					_zoom(0.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.1, event.position)
			MOUSE_BUTTON_LEFT:
				if event.position.y > 96 and event.position.y < 645 and not (inspect != "" and hud.inspect_box(sim.units[inspect]).has_point(event.position)):
					_click(_mouse_cell(event.position))
		return true
	if event is InputEventKey:
		var k: int = event.keycode
		match k:
			KEY_ESCAPE: _cancel()
			KEY_G: _toggle_grid()
			KEY_V: _toggle_flat()
			KEY_R: _reset_view()
			KEY_L: _log()
			KEY_A: _auto()
			KEY_F: app.cycle_speed()
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: _zoom(0.1, FIELD.get_center())
			KEY_MINUS, KEY_KP_SUBTRACT: _zoom(-0.1, FIELD.get_center())
			_:
				if not flow.ready_for_human() or _ui_lock > 0:
					return true
				match k:
					KEY_1, KEY_2, KEY_3, KEY_4: _choose_skill(k - KEY_1)
					KEY_Z, KEY_BACKSPACE: _undo()
					KEY_SPACE: _wait()
					KEY_TAB: _cycle_target(-1 if event.shift_pressed else 1)
					KEY_ENTER, KEY_KP_ENTER:
						if cursor != NONE:
							_click(cursor)
						elif skill != "" and targets.size() == 1:
							_click(targets[0])
					KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT:
						var pos: Vector2i = cursor if cursor != NONE else sim.units[flow.actor].pos
						var dirs := {KEY_UP:Vector2i.UP, KEY_DOWN:Vector2i.DOWN, KEY_LEFT:Vector2i.LEFT, KEY_RIGHT:Vector2i.RIGHT}
						_key_cursor(pos + dirs[k])
					_: return false
		return true
	return false


func request_close() -> bool:
	if flow.test and context.has("session") and (context.session.dirty() or context.get("view", {}).get("created", false)):
		app.ask("退出游戏", "关卡工坊还有未保存的修改。退出将丢失这些改动。", "仍然退出", app.quit_game)
		return true
	if modal != "result" and flow.error == "":
		app.ask("退出游戏", "本局战斗尚未结束，退出将放弃本局行动。", "退出游戏", app.quit_game)
		return true
	return false
