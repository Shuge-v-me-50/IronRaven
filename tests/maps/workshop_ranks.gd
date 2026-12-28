extends SceneTree
## 工坊实例装备品阶。所有战役数据只驻留内存，地图写入本次独有的临时目录。

const Maps := preload("res://scripts/maps/map_library.gd")
const Catalog := preload("res://scripts/content/catalog.gd")
const Progress := preload("res://scripts/content/progress.gd")
const Encounter := preload("res://scripts/combat/encounter.gd")
const Document := preload("res://scripts/ui/workshop/document.gd")
const Simulation := preload("res://scripts/ui/workshop/simulation.gd")

var db := Catalog.new()
var doc := Document.new(db)
var ed := doc.ed
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label + " | " + ed.last_error)


func _run() -> void:
	doc.library.directory = "user://workshop_rank_%d_%d/" % [Time.get_ticks_usec(), randi()]
	var path := ProjectSettings.globalize_path(doc.library.directory)
	if DirAccess.dir_exists_absolute(path):
		push_error("Test directory collision")
		quit(1)
		return
	for test in [_editing, _strict_data, _roundtrip, _campaign]:
		_check(await test.call() == true, "completed " + str(test.get_method()))
	if DirAccess.dir_exists_absolute(path):
		for file in DirAccess.get_files_at(path):
			if file.get_extension() in ["json", "tres", "part"]:
				DirAccess.remove_absolute(path.path_join(file))
		_check(DirAccess.remove_absolute(path) == OK, "isolated folder cleaned")
	print("Workshop ranks: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _editing() -> bool:
	doc.start({})
	var original := ed.data.duplicate(true)
	var cell: Vector2i = original.spawns[0].pos
	var id: String = original.spawns[0].id
	var base_hp: int = doc.units[id].hp
	_check(not ed.spawn_at(cell).has("ranks") and not ed.dirty(), "no ranks by default")
	_check(doc.set_gear_rank(cell, "oak_shield", 2), "rank default gear")
	doc.refresh()
	_check(not ed.spawn_at(cell).has("gear") and doc.units[id].hp == base_hp + 4, "preview keeps template gear")
	_check(doc.set_gear_rank(cell, "oak_shield", 0) and ed.data == original and not ed.dirty(), "return to exact original")
	_check(ed.undo() and ed.spawn_at(cell).ranks.oak_shield == 2, "undo rank reset")
	_check(ed.redo() and not ed.dirty(), "redo rank reset")
	_check(doc.set_gear_rank(cell, "oak_shield", 1) and ed.configure(cell, {"gear": null}) and not ed.dirty(), "reset even when already using default equipment")
	var patch := {"ranks": {"raven_blade": 1, "oak_shield": 2}, "gear": ["raven_blade", "oak_shield", "wind_charm"]}
	_check(ed.configure(cell, patch), "rank patch before equipment field")
	patch.ranks.clear()
	_check(ed.spawn_at(cell).ranks == {"raven_blade": 1, "oak_shield": 2}, "no caller alias")
	doc.refresh()
	_check(doc.opening_order()[0].id != id, "unranked charm still slower")
	_check(doc.set_gear_rank(cell, "wind_charm", 2), "rank one of three items")
	doc.refresh()
	_check(doc.opening_order()[0].id == id and doc.units[id].spd == 15, "charm changes initiative")
	_check(doc.wear(cell, "weapon", "twin_knives"), "replace blade")
	_check(ed.spawn_at(cell).ranks == {"oak_shield": 2, "wind_charm": 2}, "only retained items keep ranks")
	_check(doc.wear(cell, "weapon", "raven_blade") and not ed.spawn_at(cell).ranks.has("raven_blade"), "re-equipped item starts at zero")
	_check(doc.wear(cell, "charm", "") and ed.spawn_at(cell).ranks == {"oak_shield": 2}, "remove just one ranked item")
	_check(ed.configure(cell, {"gear": []}) and not ed.spawn_at(cell).has("ranks"), "unequip all clears ranks")
	_check(ed.undo() and ed.spawn_at(cell).ranks.oak_shield == 2, "undo restores equipment and rank together")
	_check(ed.configure(cell, {"unit": "ranger", "gear": ["oak_shield"]}) and not ed.spawn_at(cell).has("ranks"), "new template cannot inherit old rank even with same item")
	_check(ed.configure(cell, {"ranks": {"oak_shield": 2}, "unit": "captain", "gear": null}), "explicit rank with template switch")
	_check(not ed.spawn_at(cell).has("gear") and ed.spawn_at(cell).ranks.oak_shield == 2, "ranked default after switch")
	_check(ed.configure(cell, {"unit": "cleric"}) and not ed.spawn_at(cell).has("ranks"), "template restores default without ranks")
	return true


func _strict_data() -> bool:
	doc.start({})
	var cell: Vector2i = ed.data.spawns[0].pos
	var original := ed.data.duplicate(true)
	for invalid in [[], "2", true, 2, {"unknown": 1}, {"raven_blade": 0}, {"raven_blade": 1},
			{"oak_shield": -1}, {"oak_shield": 3}, {"oak_shield": 1.5}, {"oak_shield": "1"},
			{"oak_shield": false}, {"oak_shield": null}, {"oak_shield": []}, {"oak_shield": {}}]:
		var bad := original.duplicate(true)
		bad.spawns[0].ranks = invalid
		_check(not Maps.validate(bad, db, false).is_empty(), "reject invalid native data " + str(invalid))
		_check(doc.library.decode(Maps.encode(bad), db).is_empty() and doc.library.last_error != "", "reject invalid JSON " + str(invalid))
		_check(not ed.configure(cell, {"ranks": invalid}) and ed.last_error != "" and ed.data == original, "atomic rejection " + str(invalid))
	var empty := original.duplicate(true)
	empty.spawns[0].ranks = null
	_check(doc.library.decode(Maps.encode(empty), db).is_empty(), "null not a JSON rank map")
	empty.spawns[0].ranks = {}
	_check(doc.library.decode(Maps.encode(empty), db) == empty, "empty dictionary accepted")
	_check(not ed.configure(cell, {"ranks": {123: 1}}), "reject non-string key")
	_check(not ed.configure(cell, {"ranks": {"oak_shield": 1.0}}), "native data must use int")
	_check(not ed.configure(cell, {"gear": [], "ranks": {"oak_shield": 1}}), "explicit empty equipment rejects default ranks")
	_check(not ed.configure(cell, {"gear": "bad", "ranks": {"oak_shield": 1}}), "malformed equipment rejected before rank processing")
	db.gear.oak_shield.forge.hp = 0
	_check(not doc.set_gear_rank(cell, "oak_shield", 1) and not ed.can_undo(), "reject unforgeable equipment without history")
	db.gear.oak_shield.forge.hp = 2
	_check(ed.configure(cell, {"ranks": {"oak_shield": 2}}) and ed.configure(cell, {"ranks": {}}) and ed.data == original, "clear with empty dictionary")
	_check(doc.set_gear_rank(cell, "oak_shield", 1) and ed.configure(cell, {"ranks": null}) and ed.data == original, "null patch clears ranks")
	return true


func _roundtrip() -> bool:
	doc.start({})
	var original := ed.data.duplicate(true)
	_check(doc.library.decode(Maps.encode(original), db) == original, "legacy JSON unchanged")
	var field := Maps.Field.new()
	field.configure(original)
	_check(field.record() == original, "legacy native map unchanged")
	_check(doc.set_gear_rank(original.spawns[0].pos, "oak_shield", 2), "default gear override")
	_check(ed.configure(original.spawns[3].pos, {"gear": ["iron_mail", "wind_charm"], "ranks": {"iron_mail": 2, "wind_charm": 1}}), "explicit enemy gear")
	var snapshot := ed.data.duplicate(true)
	_check(doc.save() and doc.library.read_map(snapshot.id + ".json", db) == snapshot, "ranked JSON disk roundtrip")
	_check(doc.export_tres(), "ranked native resource saved")
	var loaded = ResourceLoader.load(doc.resource_path(), "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(loaded != null and loaded.record() == snapshot, "ranked native resource disk roundtrip")
	_check(ed.open(loaded.record()) and doc.set_gear_rank(original.spawns[0].pos, "oak_shield", 1), "edit typed rank dictionary")
	_check(loaded.record() == snapshot and ed.undo() and ed.data == snapshot, "native resource independent and edit reversible")
	loaded.spawns[0].configure(original.spawns[0])
	_check(not loaded.spawns[0].record().has("ranks"), "reusing native spawn clears stale ranks")
	return true


func _campaign() -> bool:
	var map := Maps.builtin(Maps.CONTRACTS[0])
	var hero: Dictionary = map.spawns[0]
	hero.ranks = {"oak_shield": 2}
	var guest: Dictionary = map.spawns[1]
	guest.unit = "duelist"
	guest.ranks = {"twin_knives": 2}
	var foe: Dictionary = map.spawns[3]
	foe.unit = hero.unit
	foe.ranks = {"oak_shield": 2}
	var progress := Progress.new(db, "")
	progress.ranks.oak_shield = 1
	progress.medals = 17
	var before := progress.ranks.duplicate(true)
	var snapshot := map.duplicate(true)
	var normal := Encounter.new()
	normal.start({"map": map, "index": 0}, db, progress)
	_check(normal.error == "", "campaign starts with ranked units")
	var trial := Encounter.new()
	trial.start({"map": map, "test": true}, db, progress)
	_check(trial.error == "" and trial.sim.units[hero.id].hp == db.resolve_unit(hero).hp, "trial honors map ranks")
	_check(trial.sim.units[hero.id].hp == normal.sim.units[hero.id].hp + 2, "campaign member uses progress rank only")
	_check(normal.sim.units[guest.id].atk == db.resolve_unit(guest).atk and normal.sim.units[guest.id].atk == trial.sim.units[guest.id].atk, "guest uses map rank")
	_check(normal.sim.units[foe.id].hp == db.resolve_unit(foe).hp and normal.sim.units[foe.id].hp == trial.sim.units[foe.id].hp, "enemy sharing a recruited template uses own rank")
	var run := Simulation.new(map, db)
	_check(run._flow.sim.units == trial.sim.units, "automatic and manual trial use identical ranked formations")
	for i in 300:
		if run.status != "running":
			break
		run.advance()
		await process_frame
	run.collect(true)
	_check(run.status in ["win", "lose"] and run._flow._progress.medals == 0, "ranked simulation finishes in memory")
	_check(progress.medals == 17 and progress.ranks == before and map == snapshot, "campaign currency, forge ranks and source map untouched")
	return true
