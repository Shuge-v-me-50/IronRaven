extends "res://scripts/ui/page.gd"
## 从同一地图资源显示委托情报和战场预览，无需维护缩略图。
const Maps = preload("res://scripts/maps/map_library.gd")
const Board = preload("res://scripts/view/board.gd")

var board := Board.new()
var fields := []
var index := 0
var _units := {}
var _allies := []
var _foes := []
var _error := ""
const PER_PAGE := 3
const ROSTER_PAGE := 10
var _roster_side := -1
var _roster_offset := 0


func enter(info: Dictionary) -> void:
	var issues := Maps.BOOK.problems()
	if not issues.is_empty():
		_error = issues[0]
		return
	for id in Maps.CONTRACTS:
		var data := Maps.builtin(id)
		if data.is_empty():
			_error = "无法读取关卡  ·  " + id
			return
		var problems := Maps.validate(data, db)
		if not problems.is_empty():
			_error = "%s  ·  %s" % [data.get("name", id), problems[0]]
			return
		fields.append(data)
	_select(clampi(info.get("index", progress.unlocked), 0, fields.size() - 1))


func _select(i: int) -> void:
	index = i
	_roster_side = -1
	_allies.clear()
	_foes.clear()
	_units.clear()
	for s in fields[index].spawns:
		var u: Dictionary = progress.resolve_unit(s)
		if u.is_empty():
			_error = "无法解析出战单位 " + s.unit
			return
		_units[u.id] = u
		if u.side == 0:
			_allies.append(u)
		else:
			_foes.append(u)


func _back() -> void:
	if _roster_side >= 0:
		_close_team()
	else:
		app.go("home")


func _launch() -> void:
	if _error.is_empty() and index <= progress.unlocked:
		app.go("battle", {"index":index, "map":fields[index]})


func _camp() -> void:
	app.go("camp", {"from":"contracts", "index": index})


func paint() -> void:
	if not _error.is_empty():
		backdrop()
		header("战役委托", "", _back)
		txt(_error, 260, 370, 21, RED, 920, 1)
		return
	var field: Dictionary = fields[index]
	var locked: bool = index > progress.unlocked
	board.render(self, field, _units, Rect2(496, 125, 903, 504), {"mode":"preview", "grid":false, "dim_props":false})
	rect(Rect2(0, 76, 456, 734), Color("09181ef7"))
	rect(Rect2(455, 76, 1, 734), Color("816f50"))
	header("战役委托", "%s    /    已完成 %d · %d" % [Maps.BOOK.region, progress.cleared.size(), fields.size()], _back)
	var start := (index / PER_PAGE) * PER_PAGE
	if fields.size() > PER_PAGE:
		button(Rect2(867, 17, 98, 42), "上一页", _select.bind(maxi(0, start - PER_PAGE)), "plain", "", start > 0)
		txt("%d / %d" % [start / PER_PAGE + 1, ceili(float(fields.size())/PER_PAGE)], 973, 26, 17, GOLD, 82, 1)
		button(Rect2(1064, 17, 98, 42), "下一页", _select.bind(start + PER_PAGE), "plain", "", start + PER_PAGE < fields.size())
	for i in range(start, mini(start + PER_PAGE, fields.size())):
		_row(i)
	rule(40, 400, 377, Color("806d53"))
	txt(field.name, 40, 418, 30, CREAM, 372, 0, true)
	para(field.intro, Rect2(41, 474, 376, 96), 17, MUTED, 9)
	var paid: bool = index in progress.cleared
	var prize: Dictionary = db.gear.get(field.reward, {})
	txt("首通奖励" if not paid else "重玩奖励", 41, 591, 15, MUTED)
	var seals: int = progress.REPLAY_MEDALS if paid else progress.FIRST_MEDALS
	txt("铁徽  +%d" % seals, 275, 588, 17, GOLD, 135, 2, true)
	if not prize.is_empty():
		icon(prize.slot, Rect2(38, 620, 39, 39))
		txt(prize.name, 88, 619, 21, GOLD, 141, 0, true)
		txt(prize.desc, 89, 651, 15, MUTED, 325)
		if paid:
			txt("首通已领取", 284, 624, 15, TEAL, 125, 2)
	else:
		txt("胜利可得铁徽与参战经验", 42, 623, 17, CREAM)
	button(Rect2(39, 707, 379, 61), "完成前一章后解锁" if locked else ("再次出征" if paid else "开始战斗"),
		_launch, "gold", "", not locked, 21)
	# 预览只展示实际编队和胜利条件，锁定关卡仍可规划。
	box(Rect2(484, 99, 338, 52), PANEL, Color("627371"))
	diamond(Vector2(506, 125), 5, GOLD)
	txt(Maps.goal_text(field), 526, 112, 18, CREAM, 201)
	txt("%d 次行动" % field.limit if field.limit > 0 else "不限时", 698, 115, 15, MUTED, 104, 2)
	button(Rect2(1270, 99, 138, 47), "在工坊打开", _fork, "plain", "以这张地图为起点制作新关卡")
	box(Rect2(483, 632, 926, 147), Color("0c2028f5"), EDGE)
	_team_strip(_allies,0,504,605,58,4)
	_team_strip(_foes,1,860,928,51,6)
	button(Rect2(1253, 649, 132, 43), "佣兵营地", _camp, "active")
	rule(504, 710, 883, Color(EDGE, 0.7))
	txt("作战建议", 504, 731, 16, TEAL)
	txt(Maps.BOOK.tactics.get(field.id, Maps.goal_text(field)), 605, 729, 17, CREAM, 669)
	button(Rect2(1281, 720, 106, 41), "手册  F1", _help, "quiet")
	if _roster_side >= 0:
		veil()
		_roster()


func _team_strip(team: Array, side: int, title_x: float, x: float, spacing: int, capacity: int) -> void:
	var label := "敌军" if side else "出战队员"
	var hint := "查看%s  ·  %d 人" % [label,team.size()]
	var hot := hit(Rect2(title_x,646,x-title_x-4,48),_open_team.bind(side),hint)
	txt(label+" ›",title_x,658,16,CREAM if hot else (RED if side else GOLD),x-title_x-7)
	var shown := capacity-1 if team.size() > capacity else team.size()
	for j in shown:
		var u: Dictionary = team[j]
		var r := Rect2(x + j*spacing,646,48,48)
		var can_equip: bool = side==0 and u.unit in progress.roster
		var info := "%s  ·  %d 级 %s\n生命 %d   攻击 %d   防御 %d   速度 %d" % [u.name,u.level,db.jobs[u.job].name,u.hp,u.atk,u.def,u.spd]
		var shortcut: Callable = _camp_unit.bind(u.unit) if can_equip else _open_team.bind(side)
		var over := hit(r, shortcut, info+"\n"+("点击前往营地" if can_equip else hint))
		portrait(u.art,r,side,over or u.leader)
	if team.size() > shown:
		button(Rect2(x+shown*spacing,646,48,48),"+%d" % (team.size()-shown),_open_team.bind(side),"plain",hint)


func _open_team(side: int) -> void:
	_roster_side = side
	_roster_offset = 0
	_regions.clear()


func _close_team() -> void:
	_roster_side = -1
	_regions.clear()


func _page_team(offset: int) -> void:
	var team := _allies if _roster_side == 0 else _foes
	var limit := maxi(0,(team.size()-1)/ROSTER_PAGE)
	_roster_offset = clampi(_roster_offset + offset,0,limit)


func _roster() -> void:
	var team := _allies if _roster_side == 0 else _foes
	var title := "出战队员" if _roster_side == 0 else "敌军情报"
	var team_color := TEAL if _roster_side == 0 else RED
	var count := team.size()
	var offset := _roster_offset * ROSTER_PAGE
	var pages := maxi(1, ceili(float(count)/ROSTER_PAGE))
	box(Rect2(248,105,944,600),PANEL,OCHRE,true)
	txt("%s    ·    %d 人" % [title,count],281,131,25,GOLD,512,0,true)
	button(Rect2(1055,129,103,41),"关闭",_close_team)
	rule(281,185,877)
	for i in mini(ROSTER_PAGE,count-offset):
		var u: Dictionary = team[offset+i]
		var r := Rect2(281+(i%2)*445,204+(i/2)*81,432,72)
		var at := r.position
		var can_open: bool = u.side == 0 and u.unit in progress.roster
		var info := PackedStringArray()
		for key in u.skills:
			info.append(db.skills[key].name)
		var tip_text := "  ·  ".join(info)
		if can_open:
			tip_text += "\n点击前往营地"
		var hot := hit(r,_camp_unit.bind(u.unit),tip_text,can_open)
		rect(r, SUB if hot else INK, GOLD if hot else EDGE)
		portrait(u.art,Rect2(at+Vector2(10,9),Vector2(54,54)),u.side,u.leader)
		txt(u.name,at.x+77,at.y+8,18,team_color,105,0,true)
		txt("%s    %d 级" % [db.jobs[u.job].name,u.level],at.x+195,at.y+11,15,CREAM,129)
		txt("首领" if u.leader else "(%d, %d)" % [u.pos.x,u.pos.y],at.x+321,at.y+11,15,GOLD if u.leader else MUTED,94,2)
		txt("生命 %d    攻 %d    防 %d    速 %d    移 %d" % [u.hp,u.atk,u.def,u.spd,u.mov],at.x+77,at.y+41,15,MUTED,341)
	rule(281,619,877)
	txt("属性按开战前的等级与装备计算。",281,646,16,MUTED,478)
	if pages > 1:
		button(Rect2(863,638,97,41),"上一页",_page_team.bind(-1),"plain","",_roster_offset>0)
		txt("%d / %d" % [_roster_offset+1,pages],962,647,17,GOLD,94,1)
		button(Rect2(1060,638,98,41),"下一页",_page_team.bind(1),"plain","",_roster_offset+1<pages)


func _fork() -> void:
	var fork: Dictionary = fields[index].duplicate(true)
	fork.id = Maps.make_id()
	app.go("workshop", {"map":fork})


func _camp_unit(id: String) -> void:
	app.go("camp", {"from":"contracts", "index":index, "unit":id})


func _help() -> void:
	app.guide()


func _row(i: int) -> void:
	var field: Dictionary = fields[i]
	var r := Rect2(33, 109 + 94*(i % PER_PAGE), 390, 81)
	var hot := hit(r, _select.bind(i))
	var selected := i == index
	var done: bool = i in progress.cleared
	var locked: bool = i > progress.unlocked
	rect(r, Color("253e43") if selected else (SUB if hot else Color("10232b")), GOLD if selected else EDGE)
	if selected:
		rect(Rect2(r.position, Vector2(4, 81)), GOLD)
	roman("%02d" % (i+1), 52, r.position.y+24, 25, GOLD if selected else MUTED)
	txt(field.name, 106, r.position.y+10, 21, CREAM if not locked or selected else MUTED, 210, 0, true)
	txt(Maps.GOALS[field.objective] + "    ·    " + Maps.BIOMES[field.biome], 106, r.position.y+47, 15, MUTED)
	txt("已完成" if done else ("未解锁" if locked else "可出征"), 316, r.position.y+29, 16,
		TEAL if done else (MUTED if locked else GOLD), 88, 2)


func on_event(event: InputEvent) -> bool:
	if _roster_side >= 0:
		if event is InputEventMouseButton and event.pressed:
			match event.button_index:
				MOUSE_BUTTON_RIGHT: _close_team()
				MOUSE_BUTTON_WHEEL_DOWN: _page_team(1)
				MOUSE_BUTTON_WHEEL_UP: _page_team(-1)
		elif event is InputEventKey:
			match event.keycode:
				KEY_ESCAPE, KEY_ENTER: _close_team()
				KEY_LEFT, KEY_PAGEUP: _page_team(-1)
				KEY_RIGHT, KEY_PAGEDOWN: _page_team(1)
				KEY_TAB: _open_team(1-_roster_side)
		return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_back()
		return true
	if event is InputEventKey:
		if event.keycode == KEY_ESCAPE:
			_back()
			return true
		if not _error.is_empty():
			return true
		match event.keycode:
			KEY_W, KEY_UP, KEY_LEFT: _select(posmod(index - 1, fields.size()))
			KEY_S, KEY_DOWN, KEY_RIGHT: _select(posmod(index + 1, fields.size()))
			KEY_ENTER, KEY_KP_ENTER: _launch()
			KEY_C: _camp()
			_: return false
		return true
	return false
