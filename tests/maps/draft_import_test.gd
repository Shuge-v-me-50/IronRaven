extends SceneTree
## 校验工坊保存 → 编辑器导入 → 战役引用，不写入正式地图或进度。
const Importer := preload("res://scripts/authoring/draft_import.gd")
const Maps := preload("res://scripts/maps/map_library.gd")
const Catalog := preload("res://scripts/content/catalog.gd")
const Lab := preload("res://scenes/authoring/field_lab.tscn")
const EditorDocument := preload("res://scripts/ui/workshop/document.gd")
var db := Catalog.new()
var checks := 0
var failures := 0
var dir := "user://tests/drafts_%s_%s" % [OS.get_process_id(),Time.get_ticks_usec()]


func _initialize() -> void:
	_run.call_deferred()


func verify(ok: bool, context: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(context)


func _run() -> void:
	var model := Importer.new()
	model.source.directory = dir
	model.target_dir = dir
	var document := EditorDocument.new(db)
	document.library.directory = dir
	document.start({})
	var u: Dictionary = document.ed.data.spawns[0]
	verify(model.from_workshop(db).is_empty(), "no saved draft")
	verify(document.set_gear_rank(u.pos, "oak_shield", 2), "ranked unit")
	verify(document.ed.update({"name":"白桦桥头","objective":"leader"}), "custom goal")
	verify(document.ed.configure(Vector2i(5,4),{"leader":true}), "enemy leader")
	document.refresh()
	verify(document.save(), "draft save")
	var expected := document.ed.data.duplicate(true)
	var json_before := FileAccess.get_file_as_string(document.json_path())
	var selected := model.from_workshop(db)
	verify(selected==expected and model.file_name==expected.id+".json","most recent")
	verify(model.from_workshop(db, "nosuch.json").is_empty(),"missing draft")
	verify(model.from_workshop(db,"../"+expected.id+".json").is_empty(),"relative path")
	verify(model.from_workshop(db,expected.id+".json")==expected,"explicit selection")
	for key in ["../other","bad name","AUX","con","Lpt9","ford","B".repeat(65),"7x"]:
		verify(model.create_field(selected,db,key)=="","reject "+key)
	var field_file := model.create_field(selected,db,"test_north")
	verify(field_file == dir.path_join("test_north.tres"),"new project resource")
	var new_data := expected.duplicate(true)
	new_data.id = "test_north"
	var field = ResourceLoader.load(field_file,"",ResourceLoader.CACHE_MODE_IGNORE)
	if field != null:
		verify(field.record()==new_data,"import exact")
		verify(field.record().spawns[0].ranks.oak_shield==2,"rank persisted")
	var original := FileAccess.get_file_as_string(field_file)
	verify(model.create_field(selected,db,"test_north")=="","no overwrite")
	verify(FileAccess.get_file_as_string(field_file)==original,"preserve existing")
	verify(FileAccess.get_file_as_string(document.json_path())==json_before,"preserve original draft")
	var lab = Lab.instantiate()
	lab.importer = model
	lab.来源 = 2
	lab.运行方式 = 1
	root.add_child(lab)
	for i in 4:
		await process_frame
	verify(lab.issues.is_empty() and lab.data==expected,"lab JSON preview")
	verify(lab.actors[u.id].hp == 40,"lab rank applied")
	var app = lab.get_child(0)
	verify(app.page_id=="workshop" and app.current.ed.data.id!=expected.id,"non-destructive independent copy")
	app.sound.music("off")
	app.sound.set_levels(0,0)
	await create_timer(0.22).timeout
	app.queue_free()
	await process_frame
	await process_frame
	lab.草稿文件 = "none.json"
	await process_frame
	await process_frame
	verify(not lab.draft_errors.is_empty() and lab.data.is_empty(),"bad selection handled")
	lab.newest_draft()
	await process_frame
	await process_frame
	verify(lab.data==expected,"newest button recovers")
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot/showcase"))
		root.get_texture().get_image().save_png("res://.godot/showcase/draft_import.png")
	lab.queue_free()
	await process_frame
	var blank := Maps.empty()
	verify(model.create_field(blank,db,"empty")=="","block incomplete draft")
	verify(selected==expected and document.ed.data==expected,"does not change in-memory document")
	for path in [field_file, document.json_path()]:
		if not path.is_empty() and FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	print("Draft import: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
