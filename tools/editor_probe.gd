@tool
extends EditorPlugin
## 仅由 tools/editor_check.py 在新建、带标记的隔离项目中临时注册，不安装到实际工程。

const MARKER := "res://.editor_test_only"
const MAIN := "res://scenes/main.tscn"
const FIELD := "res://scenes/authoring/field_lab.tscn"
const UNIT := "res://scenes/authoring/unit_lab.tscn"
var count := 0
var failures := 0


func _enter_tree() -> void:
	if FileAccess.file_exists(MARKER) and ProjectSettings.get_setting("application/config/custom_user_dir_name").begins_with("IronRavenProbe_"):
		_run.call_deferred()


func _wait(n := 10) -> void:
	for i in n:
		await get_tree().process_frame


func _assert(ok: bool, item: String) -> void:
	count += 1
	if not ok:
		failures += 1
		push_error("EDITOR CHECK  " + item)


func _active(path: String) -> Node:
	for i in 140:
		await _wait(1)
		var node := EditorInterface.get_edited_scene_root()
		if node and node.scene_file_path == path:
			await _wait()
			return node
	_assert(false, "opening " + path)
	return null


func _run() -> void:
	await _wait(40)
	EditorInterface.open_scene_from_path(MAIN)
	var home = await _active(MAIN)
	if not home:
		_end()
		return
	_assert(Engine.is_editor_hint() and home._desk!=null, "editor preview")
	_assert(home.sound==null and home.progress==null,"editor must not start music / read campaign")
	_assert(home._desk.lineup.size()==6 and home._desk.issues.is_empty(),"actual desk")
	home.切换地图.call()
	_assert(home._desk.field.id=="watch", "next level")
	home.配置检查.call()
	_assert(home._desk.issues.is_empty(),"check refreshed")
	home.战役目录.call()
	await _wait()
	_assert(EditorInterface.get_inspector().get_edited_object()==home.Catalog.CAMPAIGN, "inspect book")
	home.角色调校.call()
	var unit = await _active(UNIT)
	if not unit:
		_end()
		return
	_assert(unit.preview.state.unit=="captain", "unit preview")
	unit.预览等级=7
	unit.试穿装备=load("res://data/gear/iron_mail.tres")
	unit.试穿品阶=2
	unit.攻击加成=-1
	unit.速度加成=3
	unit.刷新配置.call()
	await _wait()
	_assert(unit.preview.state.hp==64 and unit.preview.state.def==5 and unit.preview.state.atk==14 and unit.preview.state.spd==14,"preview armor")
	home.关卡调校.call()
	var field = await _active(FIELD)
	if not field:
		_end()
		return
	_assert(field.data.id=="ford" and field.issues.is_empty(),"first map")
	field.来源=1
	await _wait()
	_assert(field.data.width==12 and field.data.height==10 and field.actors.size()==6,"original sample")
	var data: Dictionary = field.data.duplicate(true)
	data.id = "probe_draft"
	data.spawns[0].ranks = {"oak_shield":2}
	var library=field.Maps.new()
	_assert(library.save_map(data,field.db),"new JSON")
	field.最新草稿.call()
	await _wait()
	_assert(field.data==data and field.actors[data.spawns[0].id].hp==40,"draft import")
	field.新地图编号="probe_new_map"
	field.另建地图.call()
	await _wait(20)
	var path := "res://data/maps/probe_new_map.tres"
	_assert(not field._failure and FileAccess.file_exists(path),"create resource")
	var imported = ResourceLoader.load(path,"",ResourceLoader.CACHE_MODE_IGNORE)
	_assert(imported and imported.id=="probe_new_map" and imported.record().spawns==data.spawns,"round trip")
	_assert(EditorInterface.get_resource_filesystem().get_file_type(path)!="", "visible in FileSystem")
	field.另建地图.call()
	_assert(field._failure and field._notice.contains("已被占用"),"no overwrite")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://maps/probe_draft.json"))
	_end()


func _end() -> void:
	print("Editor workflow: %d checks, %d failures" % [count, failures])
	get_tree().quit(0 if failures==0 else 1)
