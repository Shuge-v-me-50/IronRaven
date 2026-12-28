extends SceneTree
## 入口预览仅实例化项目内资源，对用户存档无依赖。
const Entry := preload("res://scenes/main.tscn")
const Desk := preload("res://scripts/authoring/desk.gd")
const Maps := preload("res://scripts/maps/map_library.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_test.call_deferred()


func _check(value: bool, context: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(context)


func _test() -> void:
	var app := Entry.instantiate()
	_check(app.get_script().is_tool(), "main editor script")
	var tools := []
	for property in app.get_property_list():
		if property.hint == PROPERTY_HINT_TOOL_BUTTON:
			tools.append(property.name)
	for key in ["关卡调校","角色调校","战役目录","切换地图","配置检查"]:
		_check(key in tools and app.get(key).is_valid(), key)
	app.free()
	var control := Desk.new()
	root.add_child(control)
	var snapshot := []
	for id in Maps.CONTRACTS:
		var record := Maps.builtin(id)
		snapshot.append(record)
		_check(control.issues.is_empty(), "catalog")
		_check(control.field == record and control.lineup.size() == record.spawns.size(),"map "+id)
		for actor in control.lineup.values():
			_check(control.db.units.has(actor.unit),"preview actor")
		await process_frame
		await process_frame
		if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var out := ProjectSettings.globalize_path("res://.godot/showcase/")
			DirAccess.make_dir_recursive_absolute(out)
			_check(root.get_texture().get_image().save_png(out.path_join("desk_"+id+".png")) == OK, "desk screenshot")
		control.next_map()
	_check(control.entry == 0, "wrap")
	for i in Maps.CONTRACTS.size():
		_check(Maps.builtin(Maps.CONTRACTS[i]) == snapshot[i], "intact")
	control.queue_free()
	await process_frame
	print("Desk: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
