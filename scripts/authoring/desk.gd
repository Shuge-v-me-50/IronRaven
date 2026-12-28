@tool
extends "res://scripts/ui/page.gd"
## 主场景的只读项目总览，仅由 Godot 编辑器挂载。自检和资源预览都只使用源数据。

const Catalog = preload("res://scripts/content/catalog.gd")
const Maps = preload("res://scripts/maps/map_library.gd")
const Board = preload("res://scripts/view/board.gd")
var board := Board.new()
var issues: Array[String] = []
var field := {}
var lineup := {}
var entry := 0
var map_names := []


func _ready() -> void:
	_prepare()
	set_process(false)
	set_process_unhandled_input(false)
	refresh()


func refresh() -> void:
	db = Catalog.new()
	issues = db.validate()
	field.clear()
	lineup.clear()
	map_names.clear()
	var order := Maps.CONTRACTS
	entry = posmod(entry, maxi(1, order.size()))
	for i in order.size():
		var map := Maps.builtin(order[i])
		var errors := Maps.validate(map, db)
		map_names.append(map.get("name", order[i]))
		for problem in errors:
			issues.append("%s  ·  %s" % [order[i], problem])
		if i == entry and errors.is_empty():
			field = map
			for spawn in map.spawns:
				var u: Dictionary = db.resolve_unit(spawn)
				if not u.is_empty():
					lineup[u.id] = u
	queue_redraw()


func next_map() -> void:
	entry += 1
	refresh()


func _draw() -> void:
	if db == null or _body == null:
		return
	if not field.is_empty():
		board.render(self, field, lineup, Rect2(523, 144, 886, 548),
			{"mode":"preview", "grid":true, "dim_props":false})
	else:
		backdrop()
	rect(Rect2(0,0,492,810), Color("0b1c24f9"))
	rect(Rect2(491,0,2,810), OCHRE)
	picture("iron/ui/raven",Rect2(47,43,71,71))
	picture("iron/ui/logotype",Rect2(151,44,283,69))
	rule(50,146,389, OCHRE)
	txt("创作工作台",50,174,29,CREAM,267,0,true)
	roman("G O D O T    4 . 8",264,186,14,GOLD,177,2)
	var rows := [
		["关卡工坊","运行项目后按 E 进入，绘制地形与布兵。","weapon"],
		["关卡调校台","检查地图资源，按 F6 试战或进入工坊。","shield"],
		["角色调校台","预览职业、成长、装备品阶与连招。","charm"],
		["战役目录","调整委托顺序，追加工坊导出的地图。","star"]
	]
	for i in rows.size():
		var r: Array = rows[i]
		var y := 243+i*100
		rect(Rect2(48,y+5,54,54),SUB,EDGE)
		icon(r[2],Rect2(56,y+13,38,38))
		txt(r[0],123,y,21,GOLD,300,0,true)
		txt(r[1],123,y+38,16,CREAM,344)
		rule(50,y+79,388,Color(EDGE,0.60))
	txt("选中场景根节点，在检查器打开各项工具。",49,672,18,TEAL,406)
	txt("运行主场景",49,734,16,MUTED)
	roman("F5",151,731,22,CREAM)
	txt("打开帮助",278,734,16,MUTED)
	roman("F1",368,731,22,CREAM)
	box(Rect2(523,31,886,84),PANEL,EDGE)
	if not field.is_empty():
		var map_title := "%02d   %s" % [entry+1,field.name]
		txt(map_title,546,50,28,CREAM,411,0,true)
		txt("%s  ·  %d × %d  ·  %d 人" % [Maps.GOALS[field.objective],field.width,field.height,lineup.size()],934,62,17,GOLD,445,2)
	else:
		txt("地图预览不可用",546,55,24,RED,481,0,true)
	if issues.is_empty():
		box(Rect2(523,699,886,82),PANEL,EDGE)
		diamond(Vector2(555,741),6,TEAL)
		txt("配置检查通过",577,726,20,TEAL,224,0,true)
		var counts := [map_names.size(),db.units.size(),db.jobs.size(),db.skills.size(),db.gear.size()]
		txt("%d 张地图     %d 名角色     %d 种职业     %d 个战技     %d 件装备" % counts,770,729,17,CREAM,607,2)
	else:
		box(Rect2(523,601,886,180),PANEL,RED)
		txt("有 %d 项配置需要检查" % issues.size(),549,623,20,RED,802,0,true)
		for i in mini(3,issues.size()):
			txt(issues[i],548,663+i*31,16,CREAM,822)
