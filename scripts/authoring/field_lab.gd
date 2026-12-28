@tool
extends "res://scripts/ui/page.gd"
## 关卡检查与试战台。加载原生地图资源或从手绘 TileMapLayer 读取指定矩形。
## 在 Godot 2D 视图中使用真实战场绘制器预览。F6 将当前配置独立交给工坊或试战。
##
## 仅读取已保存的原场景。点击「另建项目地图」会新建文件，已有地图和战役进度保持原样。

const Maps = preload("res://scripts/maps/map_library.gd")
const Board = preload("res://scripts/view/board.gd")
const Field = preload("res://scripts/maps/battlefield.gd")
const Catalog = preload("res://scripts/content/catalog.gd")
const Sample = preload("res://scripts/maps/tilemap_adapter.gd")
const Game = preload("res://scenes/main.tscn")
const Importer = preload("res://scripts/authoring/draft_import.gd")

@export_group("关卡来源")
@export_enum("地图资源", "原图取样", "工坊草稿") var 来源: int = 0:
	set(v):
		来源 = v
		_changed()
## 将 data/maps 里的关卡资源或从工坊导出的 .tres 拖到这里。
@export var 关卡资源: Resource = preload("res://data/maps/ford.tres"):
	set(v):
		关卡资源 = v
		_changed()
## 如果选择了原图取样，位置使用原 TileMapLayer 的格坐标，宽高均为 4 到 18。
@export var 原图区域: Rect2i = Sample.SAMPLE_REGION:
	set(v):
		原图区域 = v
		_changed()
## 关闭后只读取地形，用户可在 F6 进入工坊后自行放置单位。
@export var 取样时部署队伍 := true:
	set(v):
		取样时部署队伍 = v
		_changed()

@export_group("工坊导入")
## 选择本地工坊的 JSON 文件名。留空自动预览最近一次保存的有效草稿。
@export var 草稿文件 := "":
	set(value):
		草稿文件 = value
		_changed()
@export_tool_button("预览最新草稿", "Folder") var 最新草稿: Callable = newest_draft
## 例 north_pass。留空沿用原编号。若与已有项目文件同名则提示另选编号。
@export var 新地图编号 := ""
## 在 res://data/maps 中创建独立 .tres，不自动改动战役目录。
@export_tool_button("另建项目地图", "Save") var 另建地图: Callable = create_map

@export_group("预览与运行")
@export_enum("试战", "进入工坊") var 运行方式: int = 0:
	set(v):
		运行方式 = v
		_changed()
@export var 显示网格 := true:
	set(v):
		显示网格 = v
		queue_redraw()
@export var 俯视模式 := false:
	set(v):
		俯视模式 = v
		queue_redraw()
@export var 简化树木 := false:
	set(v):
		简化树木 = v
		queue_redraw()
## 角色、地图布局或原场景变化后点击刷新，检查配置问题。
@export_tool_button("刷新与检查关卡", "Reload") var 刷新: Callable = rebuild

var board := Board.new()
var data := {}
var actors := {}
var issues: Array[String] = []
var draft_errors: Array[String] = []
var _pending := false
var _warn := ""
var importer := Importer.new()
var _notice := ""
var _failure := false


func _ready() -> void:
	_prepare()
	rebuild()
	# 预览是静态的。关闭页面的自动帧更新及运行时输入。
	set_process(false)
	set_process_unhandled_input(false)
	if not Engine.is_editor_hint():
		_launch.call_deferred()


func _validate_property(property: Dictionary) -> void:
	if property.name != &"草稿文件" or not Engine.is_editor_hint():
		return
	var files := PackedStringArray([""])
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(Maps.DIR)):
		for file in DirAccess.get_files_at(Maps.DIR):
			if file.ends_with(".json") and not file.contains(","):
				files.append(file)
	property.hint = PROPERTY_HINT_ENUM_SUGGESTION
	property.hint_string = ",".join(files)


func newest_draft() -> void:
	来源 = 2
	草稿文件 = ""
	notify_property_list_changed()
	rebuild()


func create_map() -> void:
	# 创建操作使用可见预览快照，避免在此处意外切换到其他文件。
	if not Engine.is_editor_hint():
		return
	if _pending:
		rebuild()
	if not issues.is_empty():
		_failure = true
		_notice = issues[0]
	else:
		var path := importer.create_field(data, db, 新地图编号)
		_failure = path.is_empty()
		_notice = importer.message
		if not _failure:
			var api := Engine.get_singleton("EditorInterface")
			var fs = api.call("get_resource_filesystem")
			fs.call("update_file", path)
	queue_redraw()


func _changed() -> void:
	if is_node_ready() and not _pending:
		_pending = true
		rebuild.call_deferred()


func rebuild() -> void:
	_pending = false
	db = Catalog.new()
	data = {}
	actors = {}
	issues.clear()
	draft_errors.clear()
	_warn = ""
	_notice = ""
	_failure = false
	if 来源 == 2:
		data = importer.from_workshop(db, 草稿文件)
		if data.is_empty():
			draft_errors.append(importer.message)
	elif 来源 == 1:
		data = Sample.sample_original(原图区域, 取样时部署队伍)
		if data.is_empty():
			draft_errors.append("无法取样，请检查范围、地形和连通区域，或关闭自动部署。")
	elif 关卡资源 is Field:
		data = 关卡资源.record()
	else:
		draft_errors.append("请从 data/maps 拖入一个关卡资源。")
	if draft_errors.is_empty():
		draft_errors = Maps.validate(data, db, false)
	issues = draft_errors.duplicate()
	if draft_errors.is_empty():
		issues = Maps.validate(data, db)
		for spawn in data.spawns:
			var u: Dictionary = db.resolve_unit(spawn)
			if not u.is_empty():
				actors[u.id] = u
		if Maps.isolated(data):
			_warn = "存在隔离区域，近战单位可能无法抵达。"
	issues.append_array(db.validate())
	if Engine.is_editor_hint() and is_inside_tree():
		update_configuration_warnings()
	queue_redraw()


func _get_configuration_warnings() -> PackedStringArray:
	var result := PackedStringArray(issues)
	if _warn != "":
		result.append(_warn)
	return result


func _launch() -> void:
	if not draft_errors.is_empty() or not is_inside_tree():
		return
	var game := Game.instantiate()
	game.memory_only = true
	var launch := 运行方式 == 0 and issues.is_empty()
	game.starting_page = "battle" if launch else "workshop"
	game.starting_args = {"map":data.duplicate(true), "test":true}
	add_child(game)
	if not issues.is_empty():
		game.toast(issues[0], true)


func _draw() -> void:
	if _body == null:
		return
	if not draft_errors.is_empty():
		backdrop()
		txt("关卡检查", 69, 92, 32, GOLD, -1, 0, true)
		for i in mini(10, draft_errors.size()):
			txt(draft_errors[i], 72, 190 + i * 42, 21, RED, 1270)
		return
	if data.is_empty():
		return
	board.render(self, data, actors, Rect2(30, 113, 957, 603), {
		"mode":"edit", "grid":显示网格, "flat":俯视模式, "dim_props":简化树木
	})
	rect(Rect2(0,0,1440,82), INK)
	rule(0,81,1440,OCHRE)
	picture("iron/ui/raven", Rect2(33,15,53,53))
	txt("关卡调校台", 102, 21, 30, CREAM, 230, 0, true)
	txt("独立预览    /    选择根节点，在检查器中切换来源与运行方式", 296, 30, 17, MUTED, 790)
	txt("F6    " + ("进入工坊" if 运行方式 == 1 or not issues.is_empty() else "立即试战"), 1150, 25, 20, GOLD, 245, 2, true)
	box(Rect2(1014,109,402,675), PANEL, OCHRE, true)
	txt(data.name, 1042,134,27,GOLD,347,0,true)
	txt("%d × %d     ·     %s     ·     %s" % [data.width,data.height,Maps.BIOMES[data.biome],Maps.GOALS[data.objective]],1042,184,17,MUTED,351)
	rule(1043,229,345)
	var ok := issues.is_empty()
	diamond(Vector2(1050,262),5,TEAL if ok else RED)
	txt("检查通过" if ok else "检查未通过",1066,248,20,TEAL if ok else RED,304,0,true)
	var source: String = "地图资源  ·  " + data.id
	if 来源 == 1:
		source = "原图  (%d, %d)" % [原图区域.position.x,原图区域.position.y]
	elif 来源 == 2:
		source = "工坊  ·  " + importer.file_name
	para(issues[0] if not ok else (_warn if _warn else source),Rect2(1043,290,344,55),16,
		RED if not ok else (GOLD if _warn else MUTED))
	rule(1043,353,345)
	var lineup := actors.values()
	lineup.sort_custom(func(a,b): return a.spd > b.spd)
	txt("先手顺序",1043,375,20,CREAM,-1,0,true)
	txt("速度",1324,379,16,MUTED,55,2)
	for i in mini(lineup.size(), 7):
		var u: Dictionary = lineup[i]
		var y := 420 + i*47
		portrait(u.art,Rect2(1042,y,37,37),u.side)
		txt(u.name,1093,y+6,17,TEAL if u.side == 0 else RED,103)
		txt("%d 级 %s" % [u.level, db.jobs[u.job].name],1196,y+7,15,MUTED,114)
		roman(str(u.spd),1322,y+7,16,CREAM,55,2)
	if lineup.size() > 7:
		txt("另有 %d 个单位" % (lineup.size()-7),1045,746,14,MUTED)
	box(Rect2(24,731,964,53),INK,EDGE)
	var footer := "F6 使用独立进度。点「预览最新草稿」读取工坊 JSON，再点「另建项目地图」创建 .tres。"
	txt(_notice if _notice else footer,44,746,16,RED if _failure else (TEAL if _notice else CREAM),922)
