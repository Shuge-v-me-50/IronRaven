extends "res://scripts/ui/page.gd"
## 营地。正式战役共用 progress，装备弹窗仅在明确确认时提交修改。

const Ledger := preload("res://scripts/ui/camp/ledger.gd")
const Campaign := preload("res://scripts/content/progress.gd")
const Effects := preload("res://scripts/combat/effects.gd")
const ROSTER_PANEL := Rect2(32, 99, 266, 684)
const ROSTER_ROWS := 4
const PARTNER_ROWS := 2
const HERO_PANEL := Rect2(314, 99, 544, 684)
const GEAR_PANEL := Rect2(874, 99, 534, 269)
const SKILL_PANEL := Rect2(874, 384, 534, 399)
const GEAR_DIALOG := Rect2(237, 118, 966, 574)
const SKILL_DIALOG := Rect2(320, 127, 800, 556)
const SLOT_ORDER := ["weapon", "armor", "charm"]
const STAT_ICONS := ["heal", "sword", "shield", "bolt", "arrow"]
const STAT_MAX := {"hp": 115, "atk": 32, "def": 8, "spd": 20, "mov": 7}
const STAT_HINTS := {
	"hp": "每场战斗开始时，生命值恢复至上限。",
	"atk": "提高伤害和治疗量。站上石台可额外增加 1 点攻击。",
	"def": "抵消受到的直接伤害。灌木提供 1 点额外防御。",
	"spd": "速度越高，行动间隔越短。通常等待约 %d 刻。",
	"mov": "在一次行动中可消耗的移动点。进入灌木需要 2 点。",
}
const EQUIP_ROWS := 5
const STATUS_NOTE := {
	"mark": "标记可由同伴的追击技能消耗。",
	"break": "破甲使防御降低 2 点。",
	"slow": "迟滞使速度降低 3 点。",
	"burn": "灼烧使目标在行动开始时失去 3 点生命。",
	"guard": "守备使防御增加 2 点。",
}

var _ledger: Ledger
var _origin := "home"
var _contract := 0
var _hero := ""
var _roster_page := 0
var _partner_page := 0
var _dialog := ""
var _slot := ""
var _items: Array = []
var _selected := 0
var _first_row := 0
var _ability := ""
var _intro_time := 0.0


func enter(info: Dictionary) -> void:
	_ledger = Ledger.new(db, progress)
	_origin = info.get("from", "home")
	_contract = info.get("index", 0)
	_hero = ""
	_roster_page = 0
	_dismiss()
	if not progress.roster.is_empty():
		var requested: String = info.get("unit", "")
		_switch(requested if requested in progress.roster else progress.roster.front())
	_intro_time = 0.0


func tick(delta: float) -> void:
	_intro_time = minf(1.0, _intro_time + delta * 4.1)


func paint() -> void:
	backdrop()
	var hint := "方向键切换佣兵"
	if _ledger.members.size() > ROSTER_ROWS:
		hint += "  ·  1 至 4 选择本页  ·  Page Up / Down 翻页"
	header("佣兵营地", hint, _back)
	if progress.roster.is_empty():
		_draw_roster()
		txt("暂无已入队佣兵", 314, 410, 22, MUTED, 1094, 1)
		return
	if _hero not in progress.roster:
		_switch(progress.roster.front())
	var state: Dictionary = progress.resolve_unit({"unit": _hero})
	_draw_roster()
	_draw_profile(state)
	_draw_gear()
	_draw_skills(state)
	if _dialog == "gear":
		veil()
		_equipment_dialog(state)
	elif _dialog == "skill":
		veil()
		_skill_dialog(state)


func _back() -> void:
	if _dialog != "":
		_dismiss()
		return
	app.go(_origin, {"index": _contract})


func _dismiss() -> void:
	_dialog = ""
	_ability = ""
	_items = []
	_first_row = 0


func _switch(id: String) -> void:
	if id not in progress.roster:
		return
	_dismiss()
	_roster_page = floori(float(_ledger.members.find(id)) / ROSTER_ROWS)
	if id != _hero:
		_hero = id
		_intro_time = 0.0


func _next_hero(direction: int) -> void:
	if progress.roster.is_empty():
		return
	var index: int = progress.roster.find(_hero)
	_switch(progress.roster[posmod(index + direction, progress.roster.size())])


func _turn_roster(direction: int) -> void:
	var next := _roster_page + direction
	var first := next * ROSTER_ROWS
	if first < 0 or first >= _ledger.members.size():
		return
	_roster_page = next
	# 整页未入队时允许查看条件，保留当前角色。
	if _ledger.members[first] in progress.roster:
		_switch(_ledger.members[first])


func _draw_roster() -> void:
	box(ROSTER_PANEL)
	picture("iron/ui/raven", Rect2(52, 116, 33, 33))
	txt("佣兵名册", 95, 116, 21, GOLD, 122, 0, true)
	var members := _ledger.members
	txt("%d / %d" % [progress.roster.size(), members.size()], 202, 120, 16, MUTED, 73, 2)
	rule(51, 164, 228)
	var first := _roster_page * ROSTER_ROWS
	for i in mini(ROSTER_ROWS, members.size() - first):
		var id: String = members[first + i]
		var member: Dictionary = db.units[id]
		var row := Rect2(46, 181 + 93 * i, 238, 82)
		var active := id == _hero
		var joined: bool = id in progress.roster
		var gate: String = _ledger.joins_after.get(id, "")
		var note := "首通「%s」后，%s加入佣兵团。" % [gate, member.name] if gate != "" else "尚未入队"
		var over := hit(row, _switch.bind(id), "" if joined else note, joined)
		if active or (over and joined and _dialog == ""):
			rect(row, Color("#214441") if active else SUB, GOLD if active else EDGE)
		elif i > 0:
			rule(54, row.position.y - 6, 222, Color(EDGE, 0.33))
		if active:
			rect(Rect2(row.position.x, row.position.y, 3, row.size.y), GOLD)
		portrait(member.art, Rect2(58, row.position.y + 11, 60, 60), 0, active)
		if not joined:
			rect(Rect2(58, row.position.y + 11, 60, 60), Color(INK, 0.63))
		var label: Color = GOLD if active else (CREAM if joined else MUTED)
		txt(member.name, 132, row.position.y + 13, 20, label, 133, 0, true)
		if joined:
			txt(db.jobs[member.job].name, 132, row.position.y + 46, 15, MUTED, 76)
			txt("%d 级" % progress.levels[id], 202, row.position.y + 46, 15, CREAM, 67, 2)
		else:
			txt("首通%s后入队" % gate if gate != "" else note, 132, row.position.y + 46, 15, MUTED, 145)
	rule(51, 562, 228)
	var paged := members.size() > ROSTER_ROWS
	if paged:
		var pages := ceili(float(members.size()) / ROSTER_ROWS)
		button(Rect2(48, 573, 72, 34), "上页", _turn_roster.bind(-1), "plain", "Page Up", _roster_page > 0, 16)
		txt("%d / %d" % [_roster_page + 1, pages], 121, 579, 16, GOLD, 88, 1)
		button(Rect2(210, 573, 72, 34), "下页", _turn_roster.bind(1), "plain", "Page Down", _roster_page + 1 < pages, 16)
		draw_set_transform(Vector2(0, 31))
	_draw_campsite()
	if paged:
		draw_set_transform(Vector2.ZERO)
	var offset := 19 if paged else 0
	txt("参战佣兵共享经验", 47, 697 + offset, 17, CREAM, 236, 1, true)
	txt("胜利 +%d    每次击杀 +%d" % [Campaign.WIN_XP, Campaign.KILL_XP],
		42, 731 + offset, 15, MUTED, 246, 1)


## 在名册下方用关卡原画搭起营帐，八帧旗帜和篝火各自循环。
func _draw_campsite() -> void:
	picture("grove/props/pine", Rect2(53, 578, 69, 91), Color("#789988"))
	picture("grove/props/aspen", Rect2(190, 576, 65, 92), Color("#a39b76"))
	_sprite("banner_blue", Rect2(190, 582, 68, 68), 6.0)
	picture("grove/props/camp_tent", Rect2(78, 582, 115, 96))
	picture("grove/props/crate", Rect2(63, 636, 55, 43))
	picture("grove/props/barrel", Rect2(108, 647, 33, 34))
	var center := Vector2(195, 655)
	for i in 5:
		draw_circle(center, 16.0 + 5.4 * i + 1.6 * sin(elapsed * 7.0 + i),
			Color(1.0, 0.49, 0.12, 0.052))
	_sprite("firepit", Rect2(168, 624, 52, 52), 9.0)
	for i in 7:
		var phase := fposmod(elapsed * 0.70 + i * 0.293, 1.0)
		var x := center.x + sin(phase * 5.0 + i * 7.7) * (3.0 + phase * 9.0)
		rect(Rect2(x, 645.0 - 32.0 * phase, 2, 2), Color(GOLD, 1.0 - phase))


func _sprite(id: String, target: Rect2, speed: float) -> void:
	var sprite := texture("grove/props/anim/" + id)
	if not sprite:
		return
	var width := sprite.get_width() / 8.0
	var frame := int(elapsed * speed) % 8
	draw_texture_rect_region(sprite, target, Rect2(width * frame, 0, width, sprite.get_height()))


func _gradient(area: Rect2, a: Color, b: Color, vertical := false) -> void:
	var top := area.position
	var end := area.end
	var vertices := PackedVector2Array([top, Vector2(end.x, top.y), end, Vector2(top.x, end.y)])
	draw_polygon(vertices, PackedColorArray([a, a if vertical else b, b, b if vertical else a]))


func _draw_profile(state: Dictionary) -> void:
	box(HERO_PANEL, PANEL, EDGE)
	var scene := Rect2(315, 100, 542, 327)
	var valley := texture("iron/ui/valley")
	if valley:
		draw_texture_rect_region(valley, scene, Rect2(499, 0, 850, 513))
	_gradient(scene, Color("#0d2326f7"), Color("#1227292e"))
	_gradient(Rect2(315, 100, 312, 327), Color(INK, 0.68), Color(INK, 0.0))
	_gradient(Rect2(315, 183, 542, 244), Color(PANEL, 0.0), Color(PANEL, 1.0), true)
	var job: Dictionary = db.jobs[state.job]
	var entry: float = 1.0 - pow(1.0 - _intro_time, 3)
	var body := Rect2(560 + 11 * (1.0 - entry), 126, 278, 278)
	picture("iron/cast/" + state.art, Rect2(body.position + Vector2(4, 5), body.size), Color(INK, 0.58))
	picture("iron/cast/" + state.art, body, Color(Color.WHITE, 0.72 + 0.28 * entry))
	diamond(Vector2(348, 144), 4, GOLD)
	txt(job.name, 362, 131, 18, GOLD, 173)
	txt(state.name, 343, 164, 38, CREAM, 208, 0, true)
	var at_cap: bool = state.level >= Campaign.MAX_LEVEL
	var xp: int = progress.xp[_hero]
	txt("%d 级" % state.level, 345, 234, 18, GOLD, 74)
	var caption := "已满级" if at_cap else "经验  %d / %d" % [xp, Campaign.XP_PER_LEVEL]
	txt(caption, 409, 236, 15, CREAM, 140, 2)
	meter(Rect2(345, 266, 204, 7), 1.0 if at_cap else float(xp) / Campaign.XP_PER_LEVEL, GOLD)
	para(db.units[_hero].bio, Rect2(345, 299, 210, 111), 16, CREAM, 7)
	rule(340, 435, 492)
	diamond(Vector2(586, 435), 5, GOLD)
	txt("战斗属性", 342, 456, 22, GOLD, 172, 0, true)
	txt("当前", 449, 461, 15, MUTED, 72, 2)
	txt("每级成长", 717, 461, 15, MUTED, 111, 2)
	for i in Ledger.STAT_NAMES.size():
		var key: String = Ledger.STAT_NAMES.keys()[i]
		var value: int = state[key]
		var growth: int = job.growth[key]
		var y := 510 + i * 51
		icon(STAT_ICONS[i], Rect2(344, y, 27, 27))
		txt(Ledger.STAT_NAMES[key], 381, y + 1, 18, CREAM, 80)
		txt(str(value), 445, y - 1, 21, CREAM, 76, 2, true)
		var cap := maxf(float(STAT_MAX[key]), value + (0 if at_cap else growth))
		var track := Rect2(543, y + 10, 177, 7)
		meter(track, value / cap, TEAL)
		if not at_cap and growth > 0 and value < cap:
			var start := roundf(track.size.x * value / cap)
			var end := roundf(track.size.x * minf(1.0, (value + growth) / cap))
			rect(Rect2(track.position.x + start, y + 10, end - start, 7), Color(TEAL, 0.34))
		var gain := "%+d" % growth if growth and not at_cap else "—"
		txt(gain, 742, y + 1, 18, TEAL if gain != "—" else MUTED, 83, 2)
		var region := Rect2(343, y - 7, 484, 42)
		if hover(region):
			_stat_tip(region, key, state)
		if i < Ledger.STAT_NAMES.size() - 1:
			rule(343, y + 39, 484, Color(EDGE, 0.25))


func _stat_tip(area: Rect2, key: String, state: Dictionary) -> void:
	var hint: String = STAT_HINTS[key]
	if key == "spd":
		hint = hint % Effects.wait_ticks(state.spd)
	hit(area, Callable(), _ledger.stat_detail(state, key) + "\n" + hint, false)


func _draw_gear() -> void:
	box(GEAR_PANEL)
	txt("随身装备", 898, 116, 22, GOLD, 210, 0, true)
	_medal_balance(1034, 131)
	txt("选择部位换装或锻造", 1164, 122, 15, MUTED, 217, 2)
	rule(897, 163, 487)
	for i in SLOT_ORDER.size():
		var slot: String = SLOT_ORDER[i]
		var item: String = progress.equipped(_hero, slot)
		var y := 171 + i * 61
		var row := Rect2(889, y, 503, 60)
		var hot := hit(row, _open_slot.bind(slot)) and _dialog == ""
		if hot:
			rect(row, SUB, EDGE)
		_item_icon(item, slot, Rect2(902, y + 8, 44, 44))
		txt(Ledger.SLOT_NAMES[slot], 963, y + 19, 16, MUTED, 56)
		if item == "":
			txt("未装备", 1027, y + 18, 17, MUTED, 125)
		else:
			txt(_ledger.item_name(item), 1027, y + 17, 18, CREAM, 134, 0, true)
			txt(_ledger.bonus_text(item), 1158, y + 18, 16, TEAL, 183, 2)
		_chevron(1368, y + 30, hot)
		if i < 2:
			rule(960, y + 60, 417, Color(EDGE, 0.35))


## 青蓝绶带、八角银徽、金色鸦纹。与装备图标分开，避免把铁徽误认成饰品。
func _medal_balance(x: float, y: float) -> void:
	var p := Vector2(x, y - 2)
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-8, 4), p + Vector2(-2, 5), p + Vector2(-3, 16),
		p + Vector2(-7, 13), p + Vector2(-11, 15),
	]), Color("449897"))
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(8, 4), p + Vector2(2, 5), p + Vector2(3, 16),
		p + Vector2(7, 13), p + Vector2(11, 15),
	]), Color("368387"))
	var rim := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 8:
		var ray := Vector2.from_angle(PI * (i + 0.5) * 0.25)
		rim.append(p + ray * 11.9)
		inner.append(p + ray * 9.4)
	draw_colored_polygon(rim, Color("bacac8"))
	draw_colored_polygon(inner, Color("3d555a"))
	picture("iron/ui/raven", Rect2(p.x - 7, p.y - 7, 14, 14))
	txt("铁徽  %d" % progress.medals, x + 21, y - 11, 17, GOLD, 124, 0, true)
	hit(Rect2(x - 14, y - 17, 134, 35), Callable(),
		"完成委托获得铁徽，首通 2 枚，重玩获胜 1 枚。\n锻造至 +1 消耗 1 枚，再升至 +2 消耗 2 枚。", false)


func _item_icon(item: String, slot: String, area: Rect2) -> void:
	var empty := item == ""
	rect(area, Color(INK, 0.8), Color(EDGE, 0.7) if empty else EDGE)
	icon(_ledger.item_icon(item, slot), area.grow(-5), Color(MUTED, 0.42) if empty else Color.WHITE)


func _chevron(x: float, y: float, active: bool) -> void:
	var center := Vector2(x + (2.0 if active else 0.0), y)
	draw_polyline(PackedVector2Array([center + Vector2(-4, -6), center + Vector2(2, 0),
		center + Vector2(-4, 6)]), GOLD if active else MUTED, 2.0)


func _draw_skills(state: Dictionary) -> void:
	box(SKILL_PANEL)
	txt("职业战技", 898, 401, 22, GOLD, 190, 0, true)
	txt("选择战技查看连招", 1140, 406, 15, MUTED, 241, 2)
	rule(897, 447, 487)
	for i in state.skills.size():
		var skill: Dictionary = db.skills[state.skills[i]]
		var y: int = 456 + i * 78
		var row := Rect2(889, y, 503, 77)
		var hot := hit(row, _show_skill.bind(skill.id)) and _dialog == ""
		if hot:
			rect(row, SUB, EDGE)
		skill_icon(skill, Rect2(902, y + 16, 44, 44))
		txt(skill.name, 962, y + 10, 19, CREAM, 143, 0, true)
		txt("普通攻击" if i == 0 else Ledger.cooldown(skill), 1134, y + 12, 15,
			MUTED, 206, 2)
		txt(skill.desc, 962, y + 41, 16, MUTED, 391)
		_chevron(1368, y + 38, hot)
		if i < state.skills.size() - 1:
			rule(959, y + 77, 418, Color(EDGE, 0.35))


func _open_slot(slot: String) -> void:
	_dialog = "gear"
	_slot = slot
	_items = _ledger.choices(_hero, _slot)
	_selected = 0
	_first_row = 0
	for i in _items.size():
		if _ledger.transferable_to(_hero, _items[i]):
			_choose(i)
			break


func _choose(index: int) -> void:
	if _items.is_empty():
		return
	_selected = clampi(index, 0, _items.size() - 1)
	_first_row = clampi(_first_row, maxi(0, _selected - EQUIP_ROWS + 1), _selected)


func _change_slot(direction: int) -> void:
	_open_slot(SLOT_ORDER[posmod(SLOT_ORDER.find(_slot) + direction, SLOT_ORDER.size())])


func _equipment_dialog(state: Dictionary) -> void:
	box(GEAR_DIALOG, PANEL, OCHRE, true)
	portrait(state.art, Rect2(267, 139, 45, 45), 0, true)
	txt(state.name, 328, 144, 25, CREAM, 122, 0, true)
	txt("%s  ·  %d 级" % [db.jobs[state.job].name, state.level], 458, 151, 16, MUTED, 192)
	_medal_balance(731, 163)
	txt("首通 +2  ·  重玩获胜 +1", 853, 153, 15, MUTED, 198, 2)
	button(Rect2(1072, 144, 101, 39), "关闭", _dismiss)
	rule(267, 200, 906)
	rect(Rect2(686, 218, 1, 446), Color(EDGE, 0.65))
	for i in SLOT_ORDER.size():
		var slot: String = SLOT_ORDER[i]
		button(Rect2(266 + i * 135, 219, 127, 41), Ledger.SLOT_NAMES[slot],
			_open_slot.bind(slot), "active" if slot == _slot else "plain")
	if _items.is_empty():
		txt("暂时没有这类装备", 267, 382, 17, MUTED, 394, 1)
		txt("完成委托可获得新装备。", 716, 382, 18, CREAM, 455, 1)
		return
	for i in mini(EQUIP_ROWS, _items.size()):
		_equipment_row(_first_row + i, 275 + i * 69)
	if _items.size() > EQUIP_ROWS:
		button(Rect2(267, 626, 80, 37), "上移", _choose.bind(_selected - 1),
			"plain", "", _selected > 0)
		txt("%d / %d" % [_selected + 1, _items.size()], 358, 631, 16, MUTED, 209, 1)
		button(Rect2(578, 626, 80, 37), "下移", _choose.bind(_selected + 1),
			"plain", "", _selected < _items.size() - 1)
	else:
		txt("各部位限一件，可在佣兵之间转交。", 267, 634, 15, MUTED, 396)
	_equipment_detail(state, _items[_selected])


func _equipment_row(index: int, y: int) -> void:
	var item: String = _items[index]
	var row := Rect2(266, y, 397, 64)
	var selected := index == _selected
	var hot := hit(row, _choose.bind(index))
	if selected or hot:
		rect(row, SUB, GOLD if selected else EDGE)
	if selected:
		rect(Rect2(266, y, 3, 64), GOLD)
	var title := "卸下装备"
	var note := "放回仓库"
	var tag := ""
	var label := MUTED
	if item != "":
		var owner: String = progress.owner_of(item)
		title = _ledger.item_name(item)
		note = _ledger.bonus_text(item)
		if item not in progress.inventory:
			tag = "未获得"
			note = _ledger.source(item)
		elif not db.can_equip(_hero, item):
			tag = "职业不符"
			label = RED
		elif owner == _hero:
			tag = "已装备"
			label = GOLD
		elif owner != "":
			tag = "%s持有" % db.units[owner].name
			label = BLUE
		else:
			tag = "在库"
			label = TEAL
	_item_icon(item, _slot, Rect2(280, y + 10, 44, 44))
	txt(title, 339, y + 8, 18, CREAM, 163, 0, true)
	txt(note, 339, y + 35, 15, MUTED, 298)
	txt(tag, 498, y + 10, 15, label, 146, 2)


func _equipment_detail(state: Dictionary, item: String) -> void:
	var current: String = progress.equipped(_hero, _slot)
	var remove := item == ""
	var subject := current if remove else item
	var owner: String = progress.owner_of(item)
	var valid: bool = remove or db.can_equip(_hero, item)
	var can_change := remove or _ledger.transferable_to(_hero, item)
	var upgrade: bool = item == current and progress.forge_cost(item) > 0
	var sample := _ledger.preview(_hero, _slot, item, upgrade) if valid else state
	var label := "装备"
	var prompt := "确认后立即保存。"
	var info_color := MUTED
	if remove:
		label = "确认卸下"
		prompt = "卸下后，%s将回到仓库。" % _ledger.item_name(current)
	elif item not in progress.inventory:
		label = "未获得"
		prompt = _ledger.source(item)
		info_color = GOLD
	elif not valid:
		label = "职业不符"
		prompt = "%s无法使用这件装备。" % db.jobs[state.job].name
		info_color = RED
	elif item == current:
		label = "已装备"
		prompt = "选择左侧的「卸下装备」可放回仓库。"
	elif owner != "":
		label = "转交并装备"
		prompt = "将从%s身上卸下这件装备。" % db.units[owner].name
		info_color = BLUE
	elif current != "":
		label = "替换装备"
		prompt = "原装备%s将回到仓库。" % _ledger.item_name(current)
	_item_icon(subject, _slot, Rect2(715, 222, 60, 60))
	var title: String = ("卸下" if remove else "") + _ledger.item_name(subject)
	txt(title, 794, 222, 23, GOLD, 372, 0, true)
	var rank: int = progress.ranks.get(subject, 0)
	var description: String = db.gear[subject].desc if rank == 0 else _ledger.bonus_text(subject)
	txt(description, 794, 258, 16, CREAM, 381)
	if item in progress.inventory:
		_forge_row(item, rank)
	else:
		txt("适用职业", 716, 306, 15, MUTED, 104)
		txt(_ledger.job_text(subject), 811, 304, 16, CREAM if valid else RED, 360)
	rule(715, 345, 458)
	txt("战斗属性", 715, 361, 16, MUTED)
	txt("当前", 830, 361, 16, MUTED, 100, 2)
	var comparison := "锻造后" if upgrade else ("卸下后" if remove else "装备后")
	txt(comparison, 970, 361, 16, MUTED, 96, 2)
	txt("变化", 1087, 361, 16, MUTED, 83, 2)
	for i in Ledger.STAT_NAMES.size():
		var key: String = Ledger.STAT_NAMES.keys()[i]
		var diff: int = sample[key] - state[key]
		var y := 398 + i * 33
		var color := TEAL if diff > 0 else (RED if diff < 0 else MUTED)
		icon(STAT_ICONS[i], Rect2(716, y - 1, 23, 23))
		txt(Ledger.STAT_NAMES[key], 749, y, 17, CREAM, 70)
		txt(str(state[key]), 830, y, 17, CREAM, 98, 2)
		txt("›", 944, y - 1, 18, MUTED, 42, 1)
		txt(str(sample[key]) if valid else "—", 990, y, 17, color if diff else CREAM, 75, 2)
		txt("%+d" % diff if diff else "—", 1087, y, 17, color, 83, 2)
	rule(715, 569, 458)
	txt(prompt, 716, 582, 16, info_color, 457)
	button(Rect2(715, 618, 152, 47), "取消", _dismiss)
	button(Rect2(879, 618, 294, 47), label, _request_change, "gold", "", can_change, 18)


func _forge_row(item: String, rank: int) -> void:
	var cost: int = progress.forge_cost(item)
	var ready: bool = cost > 0 and cost <= progress.medals
	var title := "锻造  ·  %d 枚铁徽" % cost
	var gain := _ledger.forge_preview(item)
	var hint := ""
	var summary := "下一级  " + gain
	if rank == Campaign.MAX_RANK:
		title = "锻造已满级"
		summary = "卸下或转交不会改变品阶。"
	elif cost == 0:
		title = "不可锻造"
		summary = "这件装备没有锻造加成。"
	elif not ready:
		hint = "还需 %d 枚铁徽，完成委托即可获得。" % (cost - progress.medals)
	var compatible: bool = db.can_equip(_hero, item)
	txt("适用  " + _ledger.job_text(item), 716, 286, 14, MUTED if compatible else RED, 286)
	txt(summary, 716, 310, 16, TEAL if cost else MUTED, 287)
	button(Rect2(1017, 294, 156, 44), title, _request_forge.bind(item, rank),
		"active", hint, ready, 16)


func _request_forge(item: String, rank: int) -> void:
	if _dialog != "gear" or _items.is_empty() or _items[_selected] != item:
		return
	var cost: int = progress.forge_cost(item)
	if cost == 0 or progress.medals < cost or progress.ranks[item] != rank:
		return
	var owner: String = progress.owner_of(item)
	var location := "锻造后仍留在仓库。" if owner == "" else "锻造后仍由%s装备。" % db.units[owner].name
	var prompt := "消耗 %d 枚铁徽，剩余 %d 枚。%s\n%s" % [
		cost, progress.medals - cost, location, _ledger.forge_preview(item),
	]
	app.ask("锻造%s至 +%d" % [db.gear[item].name, rank + 1], prompt,
		"确认锻造", _commit_forge.bind(item, rank, progress.medals))


func _commit_forge(item: String, rank: int, balance: int) -> void:
	if _dialog != "gear" or _items.is_empty() or _items[_selected] != item:
		return
	if progress.medals != balance or progress.ranks.get(item) != rank:
		app.toast("铁徽或装备品阶已变化，请重新确认。", true)
		return
	if not progress.forge(item):
		app.toast(progress.last_error, true)
		return
	if app.sound:
		app.sound.play_sfx("equip")
	app.toast("锻造完成  ·  %s  ·  剩余 %d 枚铁徽" % [_ledger.item_name(item), progress.medals])


func _request_change() -> void:
	if _items.is_empty() or _dialog != "gear":
		return
	var item: String = _items[_selected]
	if item == "":
		_apply_change(_hero, _slot, "", "")
	elif _ledger.transferable_to(_hero, item):
		var owner: String = progress.owner_of(item)
		if owner == "":
			_apply_change(_hero, _slot, item, "")
			return
		var body := "将%s的%s交给%s，%s的%s栏会空出。" % [
			db.units[owner].name, _ledger.item_name(item), db.units[_hero].name,
			db.units[owner].name, Ledger.SLOT_NAMES[_slot],
		]
		var old: String = progress.equipped(_hero, _slot)
		if old != "":
			body += "%s将放回仓库。" % _ledger.item_name(old)
		app.ask("转交装备", body, "确认转交", _apply_change.bind(_hero, _slot, item, owner))


func _apply_change(unit: String, slot: String, item: String, owner: String) -> void:
	if unit != _hero or slot != _slot or _dialog != "gear":
		return
	if item != "" and progress.owner_of(item) != owner:
		_open_slot(slot)
		app.toast("装备持有者已变化，请重新选择。", true)
		return
	var remove := item == ""
	var old: String = progress.equipped(unit, slot)
	var ok: bool = progress.unequip(unit, slot) if remove else progress.equip(unit, item)
	if not ok:
		app.toast(progress.last_error, true)
		return
	_dismiss()
	if app.sound:
		app.sound.play_sfx("unequip" if remove else "equip")
	var item_name := _ledger.item_name(old if remove else item)
	app.toast("%s已%s%s" % [db.units[unit].name, "卸下" if remove else "装备", item_name])


func _show_skill(id: String) -> void:
	_dialog = "skill"
	_ability = id
	_partner_page = 0


func _show_partner(unit: String, ability: String) -> void:
	_switch(unit)
	_show_skill(ability)


func _browse_skill(direction: int) -> void:
	var list: Array = db.jobs[db.units[_hero].job].skills
	_show_skill(list[posmod(list.find(_ability) + direction, list.size())])


func _turn_partners(direction: int) -> void:
	var count := _ledger.partners(db.skills[_ability], _hero).size()
	var next := _partner_page + direction
	if next >= 0 and next * PARTNER_ROWS < count:
		_partner_page = next


func _skill_dialog(state: Dictionary) -> void:
	box(SKILL_DIALOG, PANEL, OCHRE, true)
	var skill: Dictionary = db.skills[_ability]
	var index: int = state.skills.find(_ability)
	skill_icon(skill, Rect2(350, 156, 64, 64))
	txt(skill.name, 438, 156, 27, GOLD, 213, 0, true)
	txt("%s  ·  %s" % [state.name, "普通攻击" if index == 0 else db.jobs[state.job].name],
		439, 198, 16, MUTED, 295)
	button(Rect2(986, 158, 100, 40), "关闭", _dismiss)
	rule(353, 241, 734)
	var waiting := "%d%% · %d 刻" % [skill.delay, Effects.wait_ticks(state.spd, skill.delay)]
	var target: String = {"self": "自身", "ally": "友军", "enemy": "敌军"}[skill.target]
	var coverage := "单体" if skill.radius == 0 else "半径 %d 格" % skill.radius
	var labels := ["目标", "射程", "范围", "冷却", "行动等待"]
	var values := [target, Ledger.reach(skill), coverage, "无" if not skill.cooldown else "%d 次" % skill.cooldown, waiting]
	for i in labels.size():
		var x := 355 + i * 146
		if i > 0:
			rect(Rect2(x - 3, 260, 1, 54), EDGE)
		txt(labels[i], x, 259, 15, MUTED, 140, 1)
		txt(values[i], x, 287, 19, CREAM, 140, 1, true)
	var strength := "基础伤害 %d，再扣除目标防御" % (state.atk + skill.power)
	if skill.kind == "heal":
		strength = "恢复 %d 点生命" % maxi(0, state.atk + skill.power)
	elif skill.kind == "guard":
		strength = "获得 %d 点护盾" % maxi(0, skill.power)
	var sight := "需要视线" if skill.los else "无视遮挡"
	rect(Rect2(353, 342, 734, 91), Color(INK, 0.55), Color(EDGE, 0.58))
	txt(strength, 374, 356, 18, CREAM, 526, 0, true)
	txt(sight, 925, 359, 15, MUTED, 141, 2)
	txt(skill.desc, 374, 393, 17, TEAL, 687)
	var pairs := _ledger.partners(skill, _hero)
	if pairs.is_empty():
		txt("实战用法", 354, 452, 20, GOLD, 300, 0, true)
		var advice := ""
		if skill.apply != "":
			advice = "%s状态持续至目标完成两次行动。" % STATUS_NOTE[skill.apply]
		elif skill.kind == "guard":
			advice = "护盾会优先吸收直接伤害。站在相邻格的同伴能一起受护。"
		elif skill.kind == "heal":
			advice = "可对自己使用。优先治疗即将受到攻击的同伴，恢复量不会超过生命上限。"
		elif skill.radius:
			advice = "瞄准相邻的敌人。范围伤害只会波及与目标同阵营的单位。"
		elif skill.delay < 100:
			advice = "行动等待缩短 %d%%，有机会在对手下一次行动前再次出手。" % (100 - skill.delay)
		else:
			advice = "站上石台可提高 1 点攻击。目标藏身灌木时，受到的伤害会减少 1 点。"
		para(advice, Rect2(355, 501, 707, 72), 17, CREAM, 10)
	else:
		txt("连招搭档", 354, 450, 20, GOLD, 286, 0, true)
		var pages := ceili(float(pairs.size()) / PARTNER_ROWS)
		txt("同一状态只可消耗一次", 526, 454, 15, MUTED, 313 if pages > 1 else 559, 2)
		if pages > 1:
			button(Rect2(864, 446, 69, 33), "上页", _turn_partners.bind(-1), "plain", "Page Up", _partner_page > 0, 15)
			txt("%d / %d" % [_partner_page + 1, pages], 934, 453, 15, GOLD, 80, 1)
			button(Rect2(1016, 446, 69, 33), "下页", _turn_partners.bind(1), "plain", "Page Down", _partner_page + 1 < pages, 15)
		var first := _partner_page * PARTNER_ROWS
		for i in mini(pairs.size() - first, PARTNER_ROWS):
			var pair: Dictionary = pairs[first + i]
			var friend: Dictionary = db.units[pair.unit]
			var y := 488 + i * 49
			var row := Rect2(349, y - 3, 744, 47)
			if hit(row, _show_partner.bind(pair.unit, pair.skill.id),
					"查看%s的「%s」" % [friend.name, pair.skill.name]):
				rect(row, SUB, EDGE)
			portrait(friend.art, Rect2(354, y, 41, 41))
			var us := "%s · %s" % [state.name, skill.name]
			var them := "%s · %s" % [friend.name, pair.skill.name]
			txt(them if pair.first else us, 412, y + 9, 17, CREAM, 163)
			txt("→", 579, y + 8, 18, GOLD, 42, 1)
			txt(us if pair.first else them, 638, y + 9, 17, CREAM, 176)
			var finisher: Dictionary = skill if pair.first else pair.skill
			var effect := "消耗%s  ·  伤害 +%d" % [Ledger.STATES[pair.state], finisher.combo_power]
			if finisher.combo_delay:
				effect += "  ·  延后 %d 刻" % finisher.combo_delay
			txt(effect, 816, y + 10, 15, TEAL, 269, 2)
	rule(353, 595, 734)
	button(Rect2(353, 613, 168, 43), "上一战技", _browse_skill.bind(-1), "plain", "", state.skills.size() > 1)
	txt("%d / %d" % [index + 1, state.skills.size()], 550, 624, 17, MUTED, 340, 1)
	button(Rect2(918, 613, 168, 43), "下一战技", _browse_skill.bind(1), "plain", "", state.skills.size() > 1)


func on_event(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_back()
			return true
		if _dialog != "":
			var panel := GEAR_DIALOG if _dialog == "gear" else SKILL_DIALOG
			if event.button_index == MOUSE_BUTTON_LEFT and not panel.has_point(event.position):
				_dismiss()
			elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
				if _dialog == "gear":
					_choose(_selected + step)
				else:
					_browse_skill(step)
			return true
		if ROSTER_PANEL.has_point(event.position) and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_turn_roster(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			return true
	if not (event is InputEventKey and event.pressed and not event.echo):
		return false
	var key: Key = event.keycode
	if key == KEY_ESCAPE:
		_back()
		return true
	if key in [KEY_PAGEUP, KEY_PAGEDOWN] and _dialog != "gear":
		var direction := 1 if key == KEY_PAGEDOWN else -1
		if _dialog == "skill":
			_turn_partners(direction)
		else:
			_turn_roster(direction)
		return true
	var forward: bool = key in [KEY_RIGHT, KEY_DOWN, KEY_E] or (key == KEY_TAB and not event.shift_pressed)
	var reverse: bool = key in [KEY_LEFT, KEY_UP, KEY_Q] or (key == KEY_TAB and event.shift_pressed)
	if forward or reverse:
		var step := 1 if forward else -1
		if _dialog == "gear":
			if key in [KEY_UP, KEY_DOWN]:
				_choose(_selected + step)
			else:
				_change_slot(step)
		elif _dialog == "skill":
			_browse_skill(step)
		else:
			_next_hero(step)
		return true
	if _dialog == "gear" and key in [KEY_ENTER, KEY_KP_ENTER]:
		_request_change()
		return true
	if _dialog == "" and key >= KEY_1 and key <= KEY_4:
		var index := _roster_page * ROSTER_ROWS + int(key) - int(KEY_1)
		if index < _ledger.members.size():
			_switch(_ledger.members[index])
		return true
	return _dialog != ""
