extends SceneTree
## 验证扩展流程。只向当前进程内的资源添加一张刚导出的地图，恢复后文件不变。

const Game = preload("res://scenes/main.tscn")
const Maps = preload("res://scripts/maps/map_library.gd")
const Field = preload("res://scripts/maps/battlefield.gd")
const Catalog = preload("res://scripts/content/catalog.gd")
const Progress = preload("res://scripts/content/progress.gd")
const Adapter = preload("res://scripts/maps/tilemap_adapter.gd")
var fails := 0
var total := 0
var tmp := "user://tests/content/append_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	total += 1
	if not ok:
		fails += 1
		push_error(label)


func frame() -> void:
	await process_frame
	await process_frame
	await process_frame


func run() -> void:
	var db := Catalog.new()
	var file := tmp + ".json"
	var p := Progress.new(db, file)
	var start := Maps.CONTRACTS.size()
	for i in start:
		check(p.finish_contract(i,true,3).saved,"clear mission")
	var data := Adapter.sample_original()
	if data.is_empty():
		data = Maps.builtin("ford").duplicate(true)
	data.id = "custom_outpost"
	data.name = "第四道防线"
	data.reward = ""
	var path := tmp + ".tres"
	var lib := Maps.new()
	check(lib.export_resource(data, db, path) == OK, "export native resource")
	var new_field = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if not new_field is Field:
		check(false,"reimport native resource")
		clean()
		quit(1)
		return
	check(new_field.record() == data,"native map identity")
	Maps.BOOK.maps.append(new_field)
	check(Maps.CONTRACTS.size() == start+1 and Progress.CONTRACTS == Maps.CONTRACTS, "synchronized")
	check(Catalog.DEFAULT_REWARDS.size() == Maps.CONTRACTS.size(), "optional rewards")
	check(db.validate().is_empty(),"new map accepted")
	var old := Progress.new(db, file)
	check(old.unlocked == start and old.cleared.size()==start,"append-only campaign compatibility")
	var game = Game.instantiate()
	game.memory_only = true
	root.add_child(game)
	game.progress = old
	game.go("contracts",{"index": start})
	await frame()
	check(game.current.index==start and game.current.fields.size()==start+1,"fourth map listed")
	check(game.current.fields[start].name==data.name,"custom resource path")
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot/showcase"))
		root.get_texture().get_image().save_png("res://.godot/showcase/fourth.png")
	game.current._launch()
	await frame()
	check(game.page_id=="battle" and game.current.flow.data.id==data.id,"launch extra contract")
	game.current.flow.set_auto(true)
	for i in 1600:
		game.current.tick(0.1)
		if game.current.modal=="result":
			break
	await frame()
	check(game.current.sim.result=="win" and game.current.flow.outcome.reward=="","final without gear")
	var extra := Progress.new(db,file)
	check(extra.cleared.size()==start+1 and extra.last_error=="","new save")
	game.sound.music("off")
	game.sound.set_levels(0,0)
	await create_timer(0.2).timeout
	game.queue_free()
	await frame()
	Maps.BOOK.maps.append(new_field)
	check(not Maps.BOOK.problems().is_empty(), "duplicate id")
	Maps.BOOK.maps.pop_back()
	Maps.BOOK.maps.pop_back()
	check(Maps.CONTRACTS.size()==start and db.validate().is_empty(),"initial campaign restored")
	clean()
	print("Extension test: %d checks, %d failures" % [total,fails])
	quit(1 if fails else 0)


func clean() -> void:
	for suffix in [".json",".json.bak",".json.tmp",".tres"]:
		var path := ProjectSettings.globalize_path(tmp+suffix)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
