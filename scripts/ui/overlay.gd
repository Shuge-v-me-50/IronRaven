extends "res://scripts/ui/page.gd"
## 全局遮罩与提示，底页仍可绘制，但不会推进战斗或响应热键。

var mode := ""
var details := {}
var _notice := ""
var _expires := 0.0
var _bad := false
var _slider := ""
var _restored_focus: WeakRef
const GUIDES := [
	[
		["按速度行动", "速度越快，等待越短。头像下方显示距出手的等待刻数。瞄准后，顶部按该招的实际效果重排行动序，后续行动按普通攻击估算。"],
		["移动与攻击", "点击蓝格移动，金边格能接招。按 1 至 4 选择战技，Tab 切换目标，回车施放。出招前可按 Z 撤回移动。空格待机防御。"],
		["查看战场", "点击角色查看能力和威胁范围。V 切换俯视，Shift 点击可穿透立绘。滚轮缩放，中键平移，R 复位。右键或 Esc 返回。"],
		["完成委托", "可按要求歼敌、击败首领，或到达金旗后在该格结束行动。若全歼敌军也会获胜。行动上限包含敌我双方。"],
	],
	[
		["标记与追击", "猎手的点射或祭司的烙印可标记敌人。盾卫用重斩消耗标记，追加 6 点伤害并延后对方 30 刻。双剑客的追斩也能接招。"],
		["破甲与防御", "盾击使敌人破甲，防御降低 2，还能击退一格。猎手可用贯穿箭消耗破甲追加 6 点伤害。护盾先于生命承受伤害。"],
		["地势与射线", "灌木消耗 2 点移动力，可减少 1 点所受伤害。石台让攻击伤害增加 1。水可隔岸射击，树、石头和断柱阻挡视线。"],
		["佣兵成长", "每次击杀参战佣兵各得 10 经验，胜利再加 70，满 100 升级。首通获得装备与 2 枚铁徽，重玩胜利获 1 枚。铁徽可在营地锻造装备。"],
	],
	[
		["地形", "在关卡工坊中拖动笔刷绘制，右键可取样。切换俯视或简景查看被树木遮住的格子。连续一笔可以一次撤销。"],
		["布兵", "点选角色，调整阵营、等级、装备品阶及属性。按 L 查看名册。每张地图至少需要一名友军与一名敌军。"],
		["胜利目标", "在关卡页切换目标。首领战需指定一名敌方首领。占领战需选择可行走的旗点。行动上限设置为 0 时不限时。"],
		["推演与试战", "工坊按 F6 自动推演、F5 手动试战。试战可用 Ctrl+Z 或战报回溯最近 32 次我方行动，无需消耗战役资源。"],
	],
]


func show_dialog(kind: String, args: Dictionary = {}) -> void:
	if mode.is_empty():
		var owner := get_viewport().gui_get_focus_owner()
		if owner:
			_restored_focus = weakref(owner)
			owner.release_focus()
	mode = kind
	details = args
	if app.current:
		app.current.blocked = true
	_regions.clear()
	queue_redraw()


func clear_notice() -> void:
	_notice = ""
	_expires = 0


func close() -> void:
	mode = ""
	details = {}
	_slider = ""
	if app.current and is_instance_valid(app.current):
		app.current.blocked = false
	if _restored_focus != null:
		var previous = _restored_focus.get_ref()
		if previous and previous.is_inside_tree() and previous.visible:
			previous.grab_focus()
		_restored_focus = null
	_regions.clear()


func notify(message: String, bad: bool) -> void:
	_notice = message
	_bad = bad
	_expires = elapsed + (4.0 if bad else 2.3)


func paint() -> void:
	if not mode.is_empty():
		veil()
		match mode:
			"ask": _question()
			"settings": _settings()
			"guide": _guide()
	if _notice != "" and elapsed < _expires:
		var w := clampf(_body.get_string_size(_notice, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 76, 180, 1050)
		var in_edit: bool = app.page_id == "workshop"
		var r := Rect2((518 if in_edit else 720) - w * 0.5, 157 if in_edit else 105, w, 48)
		var col := RED if _bad else TEAL
		box(r, Color("0c1c23fa"), col.darkened(0.3))
		diamond(r.position + Vector2(23, 24), 5, col)
		txt(_notice, r.position.x + 42, r.position.y + 12, 17, CREAM, w - 57)


func _question() -> void:
	box(Rect2(433, 273, 574, 264), PANEL, OCHRE, true)
	txt(details.title, 462, 300, 27, GOLD, 510, 0, true)
	rule(462, 349, 510)
	para(details.message, Rect2(462, 366, 510, 77), 18, CREAM, 9)
	button(Rect2(628, 459, 142, 48), "取消", close)
	button(Rect2(787, 459, 186, 48), details.label, _confirm, "gold")


func _confirm() -> void:
	var callback: Callable = details.confirm
	close()
	if callback.is_valid():
		callback.call()


func _settings() -> void:
	box(Rect2(392, 100, 656, 610), PANEL, OCHRE, true)
	txt("游戏设置", 437, 128, 29, GOLD, -1, 0, true)
	button(Rect2(915, 132, 88, 38), "关闭", close, "quiet")
	rule(437, 189, 566)
	for i in 2:
		var field := "music_volume" if i == 0 else "sfx_volume"
		var y := 218 + i * 60
		var vol: float = app.get(field)
		txt("背景音乐" if i == 0 else "动作音效", 439, y + 5, 18)
		var r := Rect2(655, y, 263, 35)
		var hot := hit(r.grow(5), _grab.bind(field))
		meter(Rect2(655, y + 15, 263, 6), vol, GOLD if hot else TEAL)
		diamond(Vector2(655 + 263 * vol, y + 18), 8, GOLD)
		txt("%d%%" % roundi(100 * vol), 928, y + 6, 17, CREAM, 74, 2)
	rule(437, 333, 566)
	var rows := [
		["静音", "muted"], ["全屏    F11", "fullscreen"], ["战斗网格", "show_grid"],
		["自动跟随行动者", "auto_focus"], ["减弱镜头震动", "reduced_motion"], ["行动速度", "speed"],
	]
	for i in rows.size():
		var y := 352 + i * 53
		var k: String = rows[i][1]
		txt(rows[i][0], 439, y + 6, 18)
		if k == "speed":
			for j in 3:
				var rate := 1.0 + 0.5 * j
				button(Rect2(728 + j * 94, y, 86, 38), "%s 倍" % str(rate).trim_suffix(".0"), _rate.bind(rate), "active" if app.speed == rate else "plain")
		else:
			var value: bool = app.is_full() if k == "fullscreen" else app.get(k)
			button(Rect2(890, y, 112, 38), "已开启" if value else "已关闭", _toggle.bind(k), "active" if value else "plain")


func _toggle(k: String) -> void:
	if k == "fullscreen":
		app.toggle_full()
	else:
		app.set(k, not app.get(k))
		app.apply_settings()


func _grab(k: String) -> void:
	_slider = k
	_slide()


func _slide() -> void:
	app.set(_slider, snappedf(clampf((mouse.x - 655) / 263, 0, 1), 0.01))
	app.muted = false
	app.apply_settings(false)


func _rate(speed: float) -> void:
	app.speed = speed
	app.apply_settings()


func _guide() -> void:
	box(Rect2(302, 77, 836, 656), PANEL, OCHRE, true)
	picture("iron/ui/raven", Rect2(347, 109, 48, 48))
	txt("铁鸦手册", 410, 114, 30, CREAM, -1, 0, true)
	button(Rect2(993, 112, 101, 42), "关闭", close)
	for i in 3:
		button(Rect2(348 + 252 * i, 181, 240, 44), ["战场指令", "连招与成长", "关卡工坊"][i], _tab.bind(i), "active" if i == details.tab else "plain")
	for i in 4:
		var entry: Array = GUIDES[details.tab][i]
		var y := 253 + 113 * i
		diamond(Vector2(355, y + 14), 5, GOLD)
		txt(entry[0], 374, y, 20, GOLD, -1, 0, true)
		para(entry[1], Rect2(375, y + 37, 705, 64), 17, CREAM, 9)
		if i < 3:
			rule(350, y + 99, 742, Color(EDGE, 0.55))


func _tab(tab: int) -> void:
	details.tab = tab


func on_event(event: InputEvent) -> bool:
	if mode == "":
		return false
	if event is InputEventKey:
		if event.keycode == KEY_ESCAPE:
			close()
		elif event.keycode == KEY_ENTER and mode == "ask":
			_confirm()
		elif mode == "guide" and event.keycode in [KEY_LEFT, KEY_RIGHT]:
			_tab(posmod(details.tab + (1 if event.keycode == KEY_RIGHT else -1), 3))
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			close()
		elif not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _slider != "":
			app.apply_settings()
			_slider = ""
	elif event is InputEventMouseMotion and _slider != "":
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_slide()
		else:
			_slider = ""
			app.apply_settings()
	return true
