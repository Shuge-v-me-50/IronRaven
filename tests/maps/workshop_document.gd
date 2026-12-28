extends SceneTree
## 工坊文件操作自测。所有写入位于本次新建的隔离目录。

const Maps := preload("res://scripts/maps/map_library.gd")
const WorkshopDoc := preload("res://scripts/ui/workshop/document.gd")
const Catalog := preload("res://scripts/content/catalog.gd")
var checks := 0
var failures := 0
var db := Catalog.new()
var doc := WorkshopDoc.new(db)


func _initialize() -> void:
	var root := "user://workshop_test_" + str(Time.get_ticks_usec()) + "_" + str(randi()) + "/"
	var path := ProjectSettings.globalize_path(root)
	if DirAccess.dir_exists_absolute(path):
		push_error("Test directory collision")
		quit(1)
		return
	doc.library.directory = root
	_check(_run(), "test returned")
	if DirAccess.dir_exists_absolute(path):
		for file in DirAccess.get_files_at(path):
			if file.get_extension() in ["json", "tres", "part"]:
				DirAccess.remove_absolute(path.path_join(file))
		_check(DirAccess.remove_absolute(path) == OK, "remove isolated test directory")
	print("Workshop files: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label + " | " + doc.last_error)


func _run() -> bool:
	doc.start({})
	var ed := doc.ed
	_check(ed.data.id not in Maps.CONTRACTS and not doc.saved and not doc.needs_prompt(), "initial independent fork")
	_check(doc.units.size() == 6 and doc.counts == [3, 3] and doc.issues.is_empty(), "preview roster")
	var cell: Vector2i = ed.data.spawns[0].pos
	var id: String = ed.data.spawns[0].id
	_check(doc.opening_order()[0].id == "ranger_1", "initial order")
	_check(doc.bonus(cell, "spd", 10), "raise captain speed")
	doc.refresh()
	_check(doc.opening_order()[0].id == id, "speed changes order")
	_check(doc.bonus(cell, "spd", 0), "remove speed increase")
	doc.refresh()
	_check(doc.opening_order()[0].id == "ranger_1" and not ed.dirty(), "restored order")
	_check(doc.overlay(id, WorkshopDoc.WALK).reachable.has(cell), "movement preview")
	_check(doc.overlay(id, "brace").targets == [cell], "self preview")
	_check(doc.overlay("unknown", "slash").is_empty(), "invalid preview")
	_check(doc.wear(cell, "armor", "iron_mail") and doc.needs_prompt(), "override armor")
	doc.refresh()
	_check(doc.units[id].gear == ["iron_mail"], "only one armor slot")
	_check(doc.wear(cell, "weapon", "raven_blade"), "add weapon")
	doc.refresh()
	_check(doc.wear(cell, "armor", ""), "remove armor")
	doc.refresh()
	_check(doc.units[id].gear == ["raven_blade"], "weapon preserved")
	_check(doc.bonus(cell, "hp", 7) and doc.bonus(cell, "def", -2), "bonus adjustments")
	_check(doc.bonus(cell, "hp", 0) and ed.spawn_at(cell).bonus == {"def": -2}, "remove one bonus")
	_check(doc.save() and doc.saved and not doc.needs_prompt() and ed.can_undo(), "save keeps history")
	var first := ed.data.duplicate(true)
	var first_file: String = first.id + ".json"
	_check(doc.library.read_map(first_file, db) == first, "saved JSON readable")
	_check(ed.update({"name": "测试换名"}) and doc.save() and doc.library.library(db).size() == 1, "overwrite own draft")
	_check(doc.export_tres() and FileAccess.file_exists(doc.resource_path()), "export native map")
	var old := ed.data.duplicate(true)
	_check(not doc.save_as("") and ed.data == old and ed.can_undo(), "failed save as retains map")
	_check(doc.save_as(doc.copy_title()) and doc.saved and not ed.can_undo(), "save as opens new copy")
	_check(ed.data.id != first.id and doc.library.library(db).size() == 2, "unique copy")
	_check(doc.library.read_map(first_file, db) == old, "original file unchanged")
	_check(doc.load_map(old, false, true) and doc.saved and ed.data == old, "open file")
	_check(doc.crop_count(4, 4) == 6, "warn about cropped units")
	_check(doc.create("新建测试", 8, 6, "mist") and doc.needs_prompt(), "new map prompts")
	_check(not doc.issues.is_empty() and doc.units.is_empty(), "new draft not playable")
	_check(doc.opening_order() == [] and doc.overlay(id, WorkshopDoc.WALK).is_empty(), "unfinished map skips preview")
	_check(not doc.export_tres() and not FileAccess.file_exists(doc.resource_path()), "incomplete map export rejected")
	_check(doc.save() and not doc.needs_prompt(), "incomplete draft save")
	_check(ed.place(Vector2i.ZERO, "captain", 0), "edit after save")
	var next := WorkshopDoc.new(db)
	next.start({"session": ed, "view": {"created": false, "saved": true}})
	_check(next.ed == ed and next.saved and next.needs_prompt(), "trial keeps live session")
	_check(next.ed.undo() and not next.needs_prompt(), "undo back to saved state")
	return true
