extends RefCounted
## 右侧编辑栏。控件只派发命令，角色面板直接展示内容仓库合成后的战斗数值。

const Maps := preload("res://scripts/maps/map_library.gd")
const LEFT := 1054
const RIGHT := 1404
const WIDTH := RIGHT - LEFT
const SLOT_NAMES := {"weapon": "武器", "armor": "防具", "charm": "饰品"}

var p
var gear_hint := ""


func paint(page) -> void:
	p = page
	gear_hint = ""
	p.box(p.SIDEBAR, p.PANEL, p.EDGE, true)
	var labels := ["地形", "布兵", "关卡"]
	for i in 3:
		var tab: String = p.TABS[i]
		p.button(Rect2(LEFT + 119 * i, 168, 112, 42), labels[i], p.change_tab.bind(tab),
			"active" if tab == p.section else "quiet", "", true, 19)
	p.rule(LEFT, 220, WIDTH)
	match p.section:
		"terrain": _terrain()
		"units":
			if p.selected != p.NONE:
				_unit_detail()
			else:
				_palette()
		"rules": _rules()


func _terrain() -> void:
	var tools := ["brush", "fill", "pick"]
	var labels := ["画笔", "填充", "取样"]
	var tips := ["连续拖动绘制，整笔可撤销  B", "填充四邻相连的同类地形  F", "从棋盘选取地形  I 或右键"]
	for i in tools.size():
		p.button(Rect2(LEFT + 119 * i, 234, 112, 36), labels[i], p.tool.bind(tools[i]),
			"active" if p.brush == tools[i] else "plain", tips[i])
	var tiles := Maps.TERRAIN.keys()
	for i in tiles.size():
		var terrain: String = tiles[i]
		var tile: Array = Maps.TERRAIN[terrain]
		var r := Rect2(LEFT + 119 * (i % 3), 285 + 107 * floori(i / 3.0), 112, 99)
		var selected: bool = p.terrain == terrain
		var hot: bool = p.hit(r, p.paint_with.bind(terrain), "%s  %d\n%s" % [tile[0], i + 1, tile[1]])
		_card(r, selected, hot)
		p.board.tile_icon(p, terrain, Rect2(r.position.x + 19, r.position.y + 6, 74, 59))
		p.txt(str(i + 1), r.position.x + 8, r.position.y + 5, 13, p.GOLD if selected else p.MUTED, 16)
		p.txt(tile[0], r.position.x + 2, r.position.y + 67, 17, p.GOLD if selected else p.CREAM, 108, 1)
	var active: Array = Maps.TERRAIN[p.terrain]
	p.diamond(Vector2(LEFT + 5, 638), 4, p.GOLD)
	p.txt(active[0], LEFT + 19, 624, 20, p.GOLD, 78, 0, true)
	p.txt(active[1], LEFT + 108, 627, 16, p.CREAM, WIDTH - 108, 2)
	p.rule(LEFT, 670, WIDTH)
	p.txt("翻转地图", LEFT, 685, 17, p.CREAM)
	p.txt("地形、单位与旗点同步", LEFT + 97, 687, 15, p.MUTED, WIDTH - 97, 2)
	p.button(Rect2(LEFT, 727, 171, 42), "左右翻转", p.mirror.bind(true), "plain", "可撤销整张地图的翻转")
	p.button(Rect2(LEFT + 179, 727, 171, 42), "上下翻转", p.mirror.bind(false), "plain", "可撤销整张地图的翻转")


func _card(r: Rect2, selected: bool, hot: bool) -> void:
	var shade: Color = p.INK.lerp(p.PANEL, 0.55)
	if selected:
		shade = p.SUB.lerp(p.GOLD, 0.11)
	elif hot:
		shade = p.SUB
	p.rect(r, shade, p.GOLD if selected or hot else p.EDGE, 2 if selected else 1)
	if selected:
		p.diamond(r.position + Vector2(r.size.x - 11, 11), 4, p.GOLD)


func _team_and_level(current_side: int, current_level: int, y: float) -> void:
	for i in 2:
		var r := Rect2(LEFT + 76 * i, y, 70, 35)
		var active := current_side == i
		var tone: Color = p.TEAL if i == 0 else p.RED
		var hot: bool = p.hit(r, p.unit_side.bind(i), "切换阵营")
		p.rect(r, p.INK.lerp(tone, 0.23 if active else (0.11 if hot else 0.03)),
			tone if active or hot else p.EDGE, 2 if active else 1)
		p.txt("我方" if i == 0 else "敌军", r.position.x, y + 6, 16, tone if active else p.CREAM, 70, 1)
	p.txt("等级", LEFT + 165, y + 7, 16, p.MUTED)
	_stepper(LEFT + 209, y, 141, 35, "level", current_level, 1, 20)


func _stepper(x: float, y: float, w: float, h: float, field: String, value: int, low: int, high: int) -> void:
	var label: String = str(value)
	var name: String = Maps.STATS.get(field, "")
	if not name.is_empty():
		name += "加成"
		if value > 0:
			label = "+" + label
	elif field == "limit":
		name = "行动上限"
		if value == 0:
			label = "不限"
	elif field == "level":
		name = "等级"
	var info := {"field": field, "name": name, "value": value, "low": low, "high": high}
	p.button(Rect2(x, y, 33, h), "−", p.adjust_number.bind(field, value, -1, low, high),
		"plain", "减少 1  ·  按住 Shift 减少 10", value > low, 17)
	p.button(Rect2(x + 35, y, w - 70, h), label, p.dialog.bind("number", info),
		"quiet", "点击输入数字", true, 16)
	p.button(Rect2(x + w - 33, y, 33, h), "+", p.adjust_number.bind(field, value, 1, low, high),
		"plain", "增加 1  ·  按住 Shift 增加 10", value < high, 17)


func _turn_palette(direction: int) -> void:
	p.library_page += direction


func _palette() -> void:
	var tools := ["place", "select", "erase"]
	var labels := ["放置", "选择", "清除"]
	var tips := ["选择模板后点空格布兵", "点选单位编辑，拖动移动", "点击单位即可移除，支持撤销"]
	for i in tools.size():
		p.button(Rect2(LEFT + 119 * i, 234, 112, 36), labels[i], p.unit_mode.bind(tools[i]),
			"active" if p.unit_tool == tools[i] else "plain", tips[i])
	_team_and_level(p.side, p.level, 285)
	var entries: Array = p.db.units.keys()
	var pages := maxi(1, ceili(entries.size() / 8.0))
	p.library_page = clampi(p.library_page, 0, pages - 1)
	p.txt("角色模板", LEFT, 338, 17, p.GOLD, 170, 0, true)
	if pages > 1:
		p.button(Rect2(RIGHT - 126, 333, 34, 30), "‹", _turn_palette.bind(-1), "plain", "", p.library_page > 0)
		p.txt("%d/%d" % [p.library_page + 1, pages], RIGHT - 92, 338, 15, p.MUTED, 58, 1)
		p.button(Rect2(RIGHT - 34, 333, 34, 30), "›", _turn_palette.bind(1), "plain", "", p.library_page < pages - 1)
	else:
		p.txt("已部署 %d / %d" % [p.ed.data.spawns.size(), Maps.UNIT_LIMIT], LEFT + 146, 340, 15, p.MUTED, WIDTH - 146, 2)
	var start: int = p.library_page * 8
	var description := ""
	for i in mini(8, entries.size() - start):
		var id: String = entries[start + i]
		var unit: Dictionary = p.db.units[id]
		var job: Dictionary = p.db.jobs[unit.job]
		var r := Rect2(LEFT + 179 * (i % 2), 375 + 84 * floori(i / 2.0), 171, 76)
		var hot: bool = p.hit(r, p.choose_unit.bind(id))
		if hot:
			description = job.desc
		var selected: bool = id == p.template and p.unit_tool == "place"
		_card(r, selected, hot)
		p.portrait(unit.art, Rect2(r.position + Vector2(9, 10), Vector2(56, 56)), p.side, selected)
		p.txt(unit.name, r.position.x + 74, r.position.y + 13, 17, p.GOLD if selected else p.CREAM, 88)
		p.txt(job.name, r.position.x + 74, r.position.y + 39, 15, p.MUTED, 88)
	p.rule(LEFT, 720, WIDTH)
	var help := "点选棋盘上的单位，编辑装备与属性"
	if p.unit_tool == "erase":
		help = "点选要移除的单位，右键结束清除"
	elif p.unit_tool == "place" and p.db.units.has(p.template):
		help = "当前放置   %s  ·  %s  ·  %d 级" % [p.db.units[p.template].name, "我方" if p.side == 0 else "敌军", p.level]
	if description != "":
		p.txt(description, LEFT, 730, 15, p.CREAM, WIDTH, 1)
		p.txt(help, LEFT, 756, 14, p.MUTED, WIDTH, 1)
	else:
		p.txt(help, LEFT, 743, 16, p.CREAM, WIDTH, 1)


func _unit_detail() -> void:
	var spawn: Dictionary = p.ed.spawn_at(p.selected)
	if spawn.is_empty() or not p.doc.units.has(spawn.id):
		_palette()
		return
	var unit: Dictionary = p.doc.units[spawn.id]
	var job: Dictionary = p.db.jobs[unit.job]
	p.button(Rect2(LEFT, 233, 118, 35), "返回布兵", p.unit_mode.bind("place"), "plain", "选择其他角色模板")
	var moving: bool = p.unit_tool == "move"
	p.button(Rect2(LEFT + 126, 233, 109, 35), "取消移动" if moving else "移动",
		p.unit_mode.bind("inspect" if moving else "move"), "active" if moving else "plain", "点击目的地，也可直接拖动单位")
	p.button(Rect2(LEFT + 243, 233, 107, 35), "移除", p.remove_selected, "danger", "移除单位  Delete")
	p.portrait(unit.art, Rect2(LEFT, 282, 59, 59), unit.side, true)
	p.txt(unit.name, LEFT + 70, 279, 20, p.GOLD, 110, 0, true)
	p.txt(job.name, LEFT + 182, 284, 15, p.MUTED, 82)
	for i in mini(4, unit.skills.size()):
		var key: String = unit.skills[i]
		var skill: Dictionary = p.db.skills[key]
		var r := Rect2(LEFT + 69 + 34 * i, 310, 28, 28)
		var tip: String = skill.name + "  ·  点击预览射程\n" + skill.desc
		var hot: bool = p.hit(r, p.show_range.bind(key), tip)
		if hot or p.overlay_key == key:
			p.rect(r.grow(1), p.SUB, p.GOLD)
		p.skill_icon(skill, r)
	p.button(Rect2(LEFT + 206, 309, 58, 30), "走位", p.show_range.bind(p.Document.WALK),
		"active" if p.overlay_key == p.Document.WALK else "quiet", "预览移动范围  ·  点击技能图标可查看射程", true, 15)
	p.button(Rect2(RIGHT - 76, 289, 76, 38), "更换", p.dialog.bind("template"), "plain", "更换角色模板并恢复新模板的默认装备", true, 16)
	_team_and_level(unit.side, unit.level, 352)
	p.button(Rect2(LEFT, 399, 118, 32), "已设首领" if unit.leader else "设为首领", p.edit_spawn.bind({"leader": not unit.leader}),
		"active" if unit.leader else "plain", "新首领会替代同阵营的旧首领", true, 16)
	p.txt("坐标  %d, %d" % [p.selected.x, p.selected.y], LEFT + 128, 405, 15, p.MUTED, 122)
	p.button(Rect2(RIGHT - 92, 399, 92, 32), "清空加成", p.edit_spawn.bind({"bonus": null}),
		"quiet", "保留等级与装备", spawn.has("bonus"), 15)
	p.rule(LEFT, 443, WIDTH)
	p.txt("属性", LEFT + 2, 451, 14, p.MUTED, 52)
	p.txt("每级", LEFT + 58, 451, 14, p.MUTED, 56, 1)
	p.txt("个体加成", LEFT + 128, 451, 14, p.MUTED, 143, 1)
	p.txt("实际", RIGHT - 61, 451, 14, p.MUTED, 61, 1)
	var bonus: Dictionary = spawn.get("bonus", {})
	for i in Maps.STATS.size():
		var key: String = Maps.STATS.keys()[i]
		var y := 475 + 32 * i
		p.txt(Maps.STATS[key], LEFT + 2, y + 3, 16, p.CREAM)
		var growth: int = job.growth[key]
		p.txt("%+d" % growth if growth else "—", LEFT + 58, y + 3, 16, p.MUTED, 56, 1)
		_stepper(LEFT + 128, y, 143, 28, key, bonus.get(key, 0), -99, 99)
		p.txt(str(unit[key]), RIGHT - 61, y + 3, 17, p.TEAL, 61, 1)
	p.rule(LEFT, 642, WIDTH)
	p.txt("装备与品阶", LEFT, 656, 17, p.GOLD, 126, 0, true)
	if p.button(Rect2(LEFT + 143, 649, 103, 32), "恢复默认", p.edit_spawn.bind({"gear": null}),
			"quiet", "", spawn.has("gear") or spawn.has("ranks"), 15):
		gear_hint = "恢复角色模板装备，清除所有品阶"
	if p.button(Rect2(LEFT + 251, 649, 99, 32), "全部卸下", p.edit_spawn.bind({"gear": []}),
			"quiet", "", not unit.gear.is_empty(), 15):
		gear_hint = "清空所有装备与品阶，保留空装备栏"
	for i in SLOT_NAMES.size():
		var slot: String = SLOT_NAMES.keys()[i]
		var gear_id := ""
		for id in unit.gear:
			if p.db.gear[id].slot == slot:
				gear_id = id
		var gear: Dictionary = p.db.gear.get(gear_id, {})
		var y := 685 + 32 * i
		p.icon(slot, Rect2(LEFT + 1, y + 2, 24, 24))
		p.txt(SLOT_NAMES[slot], LEFT + 34, y + 4, 15, p.MUTED)
		var forgeable: bool = gear_id != "" and p.db.can_forge(gear_id)
		var width := 139 if forgeable else WIDTH - 90
		var current: int = spawn.get("ranks", {}).get(gear_id, 0)
		var field := Rect2(LEFT + 90, y, width, 28)
		if p.hover(field):
			gear_hint = "点击选择" + SLOT_NAMES[slot] if gear_id == "" else _gear_tip(gear_id, current)
		_field(field, gear.get("name", "未装备"),
			p.dialog.bind("gear", {"slot": slot, "current": gear_id}), "")
		if forgeable:
			for rank in p.db.MAX_RANK + 1:
				var r := Rect2(LEFT + 234 + rank * 40, y, 36, 28)
				if p.button(r, "+%d" % rank, _set_rank.bind(gear_id, rank),
						"active" if current == rank else "plain", "", true, 15):
					gear_hint = _gear_tip(gear_id, rank)


func _gear_tip(id: String, rank: int) -> String:
	var stats: Dictionary = p.db.gear_stats(id, rank)
	var parts := PackedStringArray()
	for key in Maps.STATS:
		if stats[key] != 0:
			parts.append("%s %+d" % [Maps.STATS[key], stats[key]])
	var label: String = p.db.gear[id].name + ("  +%d   ·   仅此单位，不消耗战役铁徽" % rank if p.db.can_forge(id) else "  ·  不可锻造")
	return label + ("\n" + "    ".join(parts) if not parts.is_empty() else "")


func _set_rank(id: String, rank: int) -> void:
	p.apply_edit(p.doc.set_gear_rank(p.selected, id, rank))


func _field(r: Rect2, label: String, action: Callable, tip: String) -> void:
	var hot: bool = p.hit(r, action, tip)
	p.rect(r, p.SUB if hot else p.INK, p.GOLD if hot else p.EDGE)
	var y := r.position.y + (r.size.y - 21) * 0.5
	p.txt(label, r.position.x + 11, y, 16, p.CREAM, r.size.x - 44)
	p.txt("›", r.end.x - 28, y - 2, 19, p.GOLD, 24, 1)


func _rules() -> void:
	var map: Dictionary = p.ed.data
	p.txt("关卡名", LEFT, 244, 16, p.MUTED)
	_field(Rect2(LEFT + 75, 235, 275, 38), map.name, p.dialog.bind("name"), "编辑名称  ·  最多 24 字")
	p.txt("简介", LEFT, 294, 16, p.MUTED)
	_field(Rect2(LEFT + 75, 285, 275, 38), "添加关卡简介" if map.intro.is_empty() else map.intro.replace("\n", " "),
		p.dialog.bind("intro"), "编辑关卡简介  ·  最多 320 字")
	p.txt("环境", LEFT, 345, 16, p.MUTED)
	for i in Maps.BIOMES.size():
		var id: String = Maps.BIOMES.keys()[i]
		p.button(Rect2(LEFT + 75 + i * 94, 336, 87, 38), Maps.BIOMES[id], p.metadata.bind({"biome": id}),
			"active" if map.biome == id else "plain", "", true, 16)
	p.txt("尺寸", LEFT, 396, 16, p.MUTED)
	_field(Rect2(LEFT + 75, 387, 275, 38), "%d 列   ×   %d 行" % [map.width, map.height],
		p.dialog.bind("resize"), "左上角固定，缩小会裁掉边缘地块")
	p.rule(LEFT, 442, WIDTH)
	p.txt("胜利条件", LEFT, 457, 18, p.GOLD, 120, 0, true)
	if map.objective != "eliminate":
		p.txt("全歼敌军也能获胜", LEFT + 124, 460, 15, p.MUTED, WIDTH - 124, 2)
	for i in Maps.GOALS.size():
		var id: String = Maps.GOALS.keys()[i]
		p.button(Rect2(LEFT + 119 * i, 491, 112, 37), Maps.GOALS[id], p.metadata.bind({"objective": id}),
			"active" if map.objective == id else "plain", "", true, 16)
	match map.objective:
		"capture":
			p.txt("旗点  %d, %d" % [map.target.x, map.target.y], LEFT, 548, 16, p.CREAM, 174)
			p.button(Rect2(LEFT + 187, 540, 163, 36), "取消放置" if p.set_flag else "放置旗点", p.flag_tool,
				"active" if p.set_flag else "plain", "左键点击可通行格，右键取消", true, 16)
		"leader":
			var leader := "请在布兵页指定敌军首领"
			for unit in p.doc.units.values():
				if unit.side == 1 and unit.leader:
					leader = "敌军首领  ·  " + unit.name
			p.txt(leader, LEFT, 548, 15, p.CREAM, 232)
			p.button(Rect2(RIGHT - 111, 540, 111, 36), "前往布兵", p.unit_mode.bind("select"), "plain", "", true, 16)
		_:
			p.txt("击败所有敌军后完成关卡", LEFT, 550, 16, p.MUTED, WIDTH)
	p.txt("行动上限", LEFT, 598, 16, p.CREAM)
	p.txt("双方合计", LEFT + 86, 600, 14, p.MUTED)
	_stepper(LEFT + 177, 590, 173, 37, "limit", map.limit, 0, 999)
	p.txt("奖励", LEFT, 650, 16, p.MUTED)
	var reward: String = p.db.gear.get(map.reward, {}).get("name", "无")
	_field(Rect2(LEFT + 75, 641, 275, 38), reward, p.dialog.bind("reward"), "设置奖励装备  ·  试战不发放奖励")
	p.rule(LEFT, 696, WIDTH)
	var issues: Array = p.doc.issues
	var ready := issues.is_empty()
	var tint: Color = p.TEAL if ready else p.RED
	p.diamond(Vector2(LEFT + 5, 722), 4, tint)
	p.txt("可以试战" if ready else "请先调整", LEFT + 20, 710, 17, tint)
	p.button(Rect2(RIGHT - 99, 706, 99, 32), "检查详情", p.show_checks, "quiet", "", true, 15)
	var status: String = Maps.goal_text(map) if ready else issues[0]
	if p.doc.disconnected:
		status = "部分目标隔水或隔墙，建议核对路线"
	p.txt(status, LEFT, 750, 15, p.MUTED, WIDTH)
