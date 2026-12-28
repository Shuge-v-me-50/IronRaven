extends SceneTree
## Godot 2D 调校台自检。只读原地图，不写入玩家存档。

const Lab = preload("res://scenes/authoring/field_lab.tscn")
const Maps = preload("res://scripts/maps/map_library.gd")
const Adapter = preload("res://scripts/maps/tilemap_adapter.gd")
const Data = preload("res://scripts/maps/battlefield.gd")
const Catalog = preload("res://scripts/content/catalog.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func _frame() -> void:
	for i in 4:
		await process_frame


func _shot(file: String) -> void:
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var dupe := root.get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot/showcase"))
		_check(dupe.save_png("res://.godot/showcase/" + file + ".png") == OK, "screenshot " + file)


func _run() -> void:
	var lab = Lab.instantiate()
	root.add_child(lab)
	await _frame()
	_check(lab.data.id == "ford" and lab.actors.size() == 6 and lab.issues.is_empty(), "default map")
	_check(lab.get_child_count() == 1, "F6 startup")
	var game = lab.get_child(0)
	_check(game.memory_only and game.page_id == "battle" and game.current.flow.test, "F6 uses a memory-only test")
	game.current._back()
	await _frame()
	_check(game.page_id == "workshop" and game.current.ed.data.id != "ford", "authoring returns an independent copy")
	game.sound.music("off")
	game.sound.set_levels(0,0)
	await create_timer(0.2).timeout
	game.queue_free()
	await _frame()
	lab.queue_redraw()
	await _frame()
	await _shot("field_lab")
	var accepted := false
	for prop in lab.get_property_list():
		if prop.name == "关卡资源":
			accepted = prop.hint == PROPERTY_HINT_RESOURCE_TYPE and prop.hint_string == "Resource"
	_check(accepted, "inspector accepts native resources")
	for id in Maps.CONTRACTS:
		lab.关卡资源 = load("res://data/maps/%s.tres" % id)
		await _frame()
		_check(lab.issues.is_empty() and lab.data.id == id, "record " + id)
		for item in lab.data.spawns:
			_check(lab.actors[item.id] == lab.db.resolve_unit(item), "same stats " + item.id)
	lab.关卡资源 = load("res://data/gear/ash_staff.tres")
	await _frame()
	_check(not lab.draft_errors.is_empty(), "invalid resource warning")
	lab.来源 = 1
	await _frame()
	_check(lab.issues.is_empty() and lab.data.rows == Adapter.sample_original().rows, "sample original")
	await _shot("source")
	lab.取样时部署队伍 = false
	lab.原图区域 = Rect2i(5,1,9,9)
	await _frame()
	_check(lab.data.width == 9 and lab.actors.is_empty() and lab.draft_errors.is_empty() and not lab.issues.is_empty(), "terrain-only draft")
	lab.原图区域 = Rect2i(-999,-1,9,10)
	await _frame()
	_check(not lab.draft_errors.is_empty(), "out of bounds")
	lab.queue_free()
	await _frame()
	_bad_data()
	print("Field lab: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _bad_data() -> void:
	var library := Maps.new()
	var db := Catalog.new()
	for k in ["id","name","intro","biome","objective","width","height","rows","spawns","target","limit"]:
		var data := Maps.builtin("ford").duplicate(true)
		data.erase(k)
		_check(not Maps.validate(data, db).is_empty(), "missing " + k)
	for k in ["format","id","objective","target","spawns","width","height","limit","rows","intro","reward"]:
		var root_data: Dictionary = JSON.parse_string(Maps.encode(Maps.builtin("ford")))
		root_data[k] = "1" if k in ["format","width","height","limit","objective","reward"] else 23
		_check(library.decode(JSON.stringify(root_data),db).is_empty(), "malformed " + k)
	var doc := Maps.builtin("keep")
	var writable := Data.new()
	writable.configure(doc)
	_check(writable.record() == doc,"Godot round trip")
