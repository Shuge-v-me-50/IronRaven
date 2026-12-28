extends SceneTree
## 纯内存测试。运行 godot --headless --path . --script res://tests/maps/edit_session_test.gd

const Editor := preload("res://scripts/maps/edit_session.gd")
const Maps := preload("res://scripts/maps/map_library.gd")
const Catalog := preload("res://scripts/content/catalog.gd")
const A := Vector2i.ZERO
const B := Vector2i.RIGHT
const C := Vector2i(2, 0)
const D := Vector2i(3, 0)

var db := Catalog.new()
var ed := Editor.new(db)
var checks := 0
var failures := 0


func _initialize() -> void:
	for group in [_opening, _strokes, _history, _terrain, _lines, _units, _loadouts, _metadata, _geometry, _roundtrip, _mixed]:
		if group.call() != true:
			_check(false, "test interrupted: %s" % group.get_method())
	print("Edit session: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("%s [%s]" % [label, ed.last_error])


func _new(width := 5, height := 4) -> void:
	_check(ed.open(Maps.empty(width, height)), "open blank draft")


func _opening() -> bool:
	_check(not ed.paint(A, "g") and not ed.last_error.is_empty(), "open before edit")
	_check(ed.spawn_at(A) == {} and not ed.errors().is_empty(), "unopened reads")
	var original := Maps.builtin("ford")
	var reference := original.duplicate(true)
	_check(ed.open(original), "open campaign map")
	_check(not ed.dirty() and not ed.can_undo() and not ed.can_redo(), "clean history")
	var cell: Vector2i = original.spawns.front().pos
	original.rows.clear()
	original.spawns[0].level = 8
	_check(ed.data == reference, "deep copy on open")
	var snapshot := ed.spawn_at(cell)
	snapshot.level = 19
	_check(ed.data == reference and ed.spawn_at(cell) == reference.spawns[0], "copy selected unit")
	_check(ed.configure(cell, {"level": 5}) and ed.dirty(), "modify copy")
	_check(not ed.open({}) and ed.can_undo() and ed.dirty(), "invalid open keeps history")
	_check(ed.undo() and ed.data == reference, "undo to opened map")
	_new()
	_check(not ed.can_redo() and not ed.dirty() and not ed.can_undo(), "open clears history")
	_check(ed.errors(false).is_empty() and not ed.errors().is_empty(), "draft vs playable")
	return true


func _strokes() -> bool:
	_new()
	var original := ed.data.duplicate(true)
	_check(ed.begin_stroke() and not ed.begin_stroke(), "nested stroke ignored")
	_check(ed.paint(A, "d") and ed.paint(B, "s") and ed.paint(C, "g"), "brush changes")
	_check(ed.data.rows[0] == "dsg.." and ed.can_undo() and ed.dirty(), "live stroke")
	_check(not ed.paint(B, "s") and ed.last_error == "", "same tile no-op")
	_check(not ed.paint(Vector2i(-1, 0), "#") and ed.last_error != "", "invalid cell during stroke")
	_check(ed.end_stroke() and not ed.end_stroke(), "stroke recorded once")
	var painted := ed.data.duplicate(true)
	_check(ed.undo() and ed.data == original and not ed.can_undo(), "stroke undo")
	_check(ed.begin_stroke() and ed.paint(A, "t") and not ed.can_redo(), "pending edit masks redo")
	_check(ed.cancel_stroke() and ed.data == original and ed.can_redo(), "cancel keeps prior future")
	_check(ed.begin_stroke() and ed.paint(A, "g") and ed.paint(A, "."), "stroke restored initial cell")
	_check(not ed.end_stroke() and ed.can_redo() and not ed.can_undo(), "no-op keeps redo")
	_check(ed.redo() and ed.data == painted and not ed.can_redo(), "restore whole stroke")
	_check(ed.begin_stroke() and ed.paint(D, "s") and ed.undo() and ed.data == painted, "undo ends stroke")
	_check(ed.redo() and ed.data.rows[0] == "dsgs.", "redo interrupted stroke")
	_check(ed.begin_stroke() and ed.paint(A, "b") and ed.mark_saved(), "save ends active stroke")
	_check(not ed.dirty() and ed.undo() and ed.dirty() and ed.redo() and not ed.dirty(), "saved inside stroke")
	_check(ed.begin_stroke() and ed.paint(A, "g") and ed.open(original), "open closes active stroke")
	_check(not ed.end_stroke() and not ed.cancel_stroke() and ed.data == original, "old stroke discarded")
	return true


func _history() -> bool:
	_new()
	var old := ed.data
	_check(ed.paint(A, "s"), "first action")
	old.rows[0] = "ttttt"
	_check(ed.undo() and ed.data.rows[0] == "....." and not ed.dirty(), "old reference cannot corrupt undo")
	_check(not ed.paint(A, ".") and not ed.paint(A, "?") and ed.can_redo(), "no-op and rejected edit preserve redo")
	_check(ed.redo() and ed.mark_saved() and not ed.dirty() and not ed.mark_saved(), "saved state")
	_check(ed.undo() and ed.dirty() and ed.paint(A, "g") and not ed.can_redo(), "branch truncates redo")
	_check(ed.paint(A, "s") and not ed.dirty(), "same content clean on another branch")
	_new()
	for i in Editor.HISTORY_LIMIT + 10:
		_check(ed.update({"limit": i + 1}), "history write %d" % i)
	for i in Editor.HISTORY_LIMIT:
		_check(ed.undo(), "history undo %d" % i)
	_check(not ed.undo() and ed.data.limit == 10 and ed.dirty(), "oldest history clipped")
	for i in Editor.HISTORY_LIMIT:
		_check(ed.redo(), "history redo %d" % i)
	_check(not ed.redo() and ed.data.limit == Editor.HISTORY_LIMIT + 10, "redo boundary")
	return true


func _terrain() -> bool:
	var field := Maps.empty(5, 4)
	field.rows = [".d...", "d....", "..d..", "..d.."]
	_check(ed.open(field) and ed.fill(A, "s"), "fill isolated cell")
	_check(ed.data.rows == ["sd...", "d....", "..d..", "..d.."], "diagonal separate")
	_check(ed.place(C, "captain", 0) and ed.place(Vector2i(4, 2), "raider", 1), "reserve unit cells")
	for terrain in ["~", "#", "t", "r"]:
		_check(not ed.paint(C, terrain) and ed.last_error != "", "cannot block unit")
		_check(not ed.fill(C, terrain) and ed.last_error != "", "cannot start blocker fill on unit")
	_check(ed.fill(D, "#"), "flood fill protects units")
	_check(ed.data.rows == ["sd.##", "d####", "##d#.", "##d##"], "flood result")
	_check(ed.errors().is_empty(), "isolated groups still playable")
	_check(ed.undo() and ed.data.rows[0] == "sd..." and ed.data.spawns.size() == 2, "one undo for entire fill")
	_check(ed.paint(C, "g") and ed.fill(C, "s") and ed.data.rows[0] == "sds..", "passable under unit")
	_check(not ed.fill(C, "s") and ed.last_error == "", "same fill no-op")
	_check(not ed.fill(Vector2i(5, 1), "d") and not ed.paint(A, "gg"), "invalid paint")
	_new(18, 18)
	_check(ed.fill(A, "~") and ed.data.rows[17] == "~".repeat(18), "full flood")
	_check(ed.undo() and not ed.dirty(), "full flood undo")
	return true


func _lines() -> bool:
	_new()
	_check(ed.place(B, "raider", 1), "line obstacle")
	_check(ed.paint_line(A, D, "t") and ed.data.rows[0] == "t.tt.", "skip reserved cell")
	_check(ed.undo() and ed.data.rows[0] == ".....", "single undo per segment")
	_check(ed.paint_line(A, D, "g") and ed.data.rows[0] == "gggg.", "passable terrain crosses unit")
	_check(not ed.paint_line(D, A, "g") and not ed.paint_line(A, D, "?"), "repaint and invalid terrain")
	_check(not ed.paint_line(A, Vector2i(5, 0), "d") and ed.data.rows[0] == "gggg.", "reject whole invalid segment")
	_check(not ed.paint_line(B, B, "~") and ed.paint_line(A, A, "d"), "zero length segment")
	_new()
	_check(ed.begin_stroke() and ed.paint_line(A, Vector2i(4, 2), "d"), "diagonal stroke")
	_check(ed.data.rows == ["d....", ".dd..", "...dd", "....."], "interpolated cell centers")
	_check(not ed.paint_line(Vector2i(4, 2), A, "d"), "diagonal symmetry")
	_check(ed.paint_line(Vector2i(4, 2), Vector2i(4, 0), "d") and ed.end_stroke(), "vertical segment in stroke")
	_check(ed.undo() and not ed.dirty() and not ed.can_undo(), "one undo for many segments")
	return true


func _units() -> bool:
	_new()
	_check(ed.paint(B, "t") and not ed.place(B, "captain", 0), "cannot place on tree")
	_check(not ed.place(A, "missing", 0) and not ed.place(A, "captain", 2), "invalid template and side")
	_check(not ed.place(A, "captain", 0, 0) and not ed.place(A, "captain", 0, 21), "invalid level")
	_check(ed.place(A, "captain", 0, 20) and not ed.place(A, "ranger", 1), "one unit per cell")
	_check(ed.place(C, "captain", 1) and ed.place(D, "captain", 1), "repeat templates")
	_check(ed.remove(C) and ed.place(C, "captain", 1), "replace after gap")
	_check(ed.spawn_at(A).id != ed.spawn_at(C).id and ed.spawn_at(C).id != ed.spawn_at(D).id, "IDs unique")
	_check(ed.configure(A, {"leader": true}) and ed.configure(C, {"leader": true}), "one leader each")
	_check(ed.configure(D, {"leader": true}) and not ed.spawn_at(C).leader and ed.spawn_at(A).leader, "leader handoff")
	_check(ed.undo() and ed.spawn_at(C).leader and not ed.spawn_at(D).leader, "atomic leader undo")
	_check(ed.configure(C, {"side": 0}) and ed.spawn_at(C).leader and not ed.spawn_at(A).leader, "leader changes side")
	_check(ed.undo() and ed.spawn_at(A).leader and ed.spawn_at(C).side == 1, "side undo")
	var unit := ed.spawn_at(A)
	_check(not ed.move(A, A) and not ed.move(A, C) and not ed.move(A, B), "invalid destination")
	_check(not ed.move(B, D) and not ed.remove(B) and not ed.configure(B, {"level": 2}), "missing unit")
	_check(ed.move(A, Vector2i.ONE) and ed.spawn_at(A) == {}, "move unit")
	unit.pos = Vector2i.ONE
	_check(ed.spawn_at(Vector2i.ONE) == unit and ed.data.spawns.front() == unit, "move preserves data and turn order")
	_check(ed.remove(Vector2i.ONE) and ed.undo() and ed.spawn_at(Vector2i.ONE) == unit, "remove undo")
	_new(6, 6)
	for i in Maps.UNIT_LIMIT:
		_check(ed.place(Vector2i(i % 6, floori(i / 6.0)), "raider", i % 2), "unit limit %d" % i)
	_check(not ed.place(Vector2i(5, 5), "cleric", 0) and ed.data.spawns.size() == Maps.UNIT_LIMIT, "unit limit")
	return true


func _loadouts() -> bool:
	_new()
	_check(ed.place(A, "captain", 0) and ed.place(B, "raider", 1), "loadout roster")
	var base := ed.spawn_at(A)
	var template := db.resolve_unit(base)
	_check(not base.has("gear") and template.gear == ["oak_shield"], "default gear")
	var patch := {"gear": ["raven_blade", "iron_mail", "wind_charm"], "bonus": {"hp": 3, "def": -1}}
	_check(ed.configure(A, patch), "override gear and bonus")
	patch.gear.clear()
	patch.bonus.hp = 83
	var equipped := ed.spawn_at(A)
	var state := db.resolve_unit(equipped)
	_check(state.gear.size() == 3 and state.hp == template.hp + 3 and state.def == template.def, "patch deep copy")
	_check(state.atk == template.atk + 3 and state.spd == template.spd + 2, "equipped stats")
	_check(ed.configure(A, {"gear": []}) and db.resolve_unit(ed.spawn_at(A)).gear.is_empty(), "explicit no gear")
	_check(ed.configure(A, {"gear": null}) and not ed.spawn_at(A).has("gear"), "restore template gear")
	_check(db.resolve_unit(ed.spawn_at(A)).gear == template.gear, "defaults resolve again")
	_check(ed.configure(A, {"bonus": {}}) and ed.spawn_at(A) == base, "clear bonus")
	_check(ed.configure(A, {"bonus": {"mov": 99, "atk": -99}}) and ed.configure(A, {"bonus": null}), "bonus limits")
	_check(ed.configure(A, {"gear": PackedStringArray(["raven_blade"])}), "packed gear")
	_check(ed.configure(A, {"unit": "ranger"}) and ed.spawn_at(A).id == base.id, "template keeps ID")
	_check(not ed.spawn_at(A).has("gear") and db.resolve_unit(ed.spawn_at(A)).gear == ["yew_bow"], "new template defaults")
	_check(ed.undo() and ed.spawn_at(A).gear == ["raven_blade"], "undo restores previous gear")
	_check(ed.configure(A, {"unit": "ranger", "gear": ["yew_bow"]}) and ed.spawn_at(A).has("gear"), "explicit gear on change")
	var before := ed.data.duplicate(true)
	for bad in [
		{"gear": ["raven_blade"]}, {"gear": ["missing"]}, {"gear": ["oak_shield", "iron_mail"]},
		{"gear": ["wind_charm", "wind_charm"]}, {"gear": [42]}, {"gear": "yew_bow"},
		{"bonus": {"atk": 100}}, {"bonus": {"mov": -100}}, {"bonus": {"atk": 0.5}},
		{"bonus": {"unknown": 2}}, {"bonus": 4}, {"side": -1, "leader": true},
		{"level": 0}, {"leader": 1}, {"side": 0.5}, {"side": "1", "leader": true}, {"unit": "missing"}, {"unit": 2},
		{"id": "raider_1"}, {"pos": B}, {"level": 2, "hp": 12}, {"unit": "captain", "gear": ["yew_bow"]},
	]:
		_check(not ed.configure(A, bad) and ed.last_error != "" and ed.data == before, "reject unit patch %s" % [bad])
	_check(ed.undo() and ed.spawn_at(A).unit == "captain", "failed patches create no history")
	return true


func _metadata() -> bool:
	_new()
	var original := ed.data.duplicate(true)
	var patch := {
		"name": "营垒争夺", "intro": "突入内城。", "limit": 999,
		"biome": "mist", "objective": "capture", "reward": "wind_charm",
	}
	_check(ed.update(patch), "metadata update")
	for key in patch:
		_check(ed.data[key] == patch[key], "field %s" % key)
	_check(ed.undo() and ed.data == original and ed.redo(), "single atomic metadata patch")
	_check(not ed.update(patch) and ed.last_error == "", "idempotent metadata")
	_check(ed.update({"reward": "", "intro": "", "limit": 0}), "optional fields clear")
	var before := ed.data.duplicate(true)
	for bad in [
		{"name": "   "}, {"name": "长".repeat(25)}, {"name": 8}, {"intro": "a".repeat(321)},
		{"biome": "unknown"}, {"objective": "missing"}, {"reward": "missing"}, {"reward": false},
		{"limit": -1}, {"limit": 1000}, {"limit": "1"}, {"width": 6}, {"spawns": []},
		{"name": "不能部分应用", "id": "ford"},
	]:
		_check(not ed.update(bad) and ed.last_error != "" and ed.data == before, "reject map patch %s" % [bad])
	_check(ed.place(A, "captain", 0) and ed.place(B, "raider", 1), "metadata roster")
	_check(ed.set_target(A) and ed.errors().is_empty(), "allow occupied target")
	_check(not ed.set_target(A) and not ed.set_target(Vector2i(-1, -1)), "invalid target")
	_check(ed.paint(D, "~") and not ed.set_target(D) and ed.data.target == A, "reject water target")
	_check(ed.set_target(C) and ed.paint(C, "#"), "allow unfinished flag draft")
	_check(ed.errors(false).is_empty() and not ed.errors(true).is_empty(), "blocked flag not playable")
	_check(ed.update({"objective": "leader"}) and ed.errors(false).is_empty() and not ed.errors().is_empty(), "missing leader draft")
	_check(ed.configure(B, {"leader": true}) and ed.errors().is_empty(), "assign required leader")
	return true


func _geometry() -> bool:
	var field := Maps.empty(6, 5)
	field.rows = ["dg.bst", ".g..d.", "....~~", ".r..#.", "t...s."]
	field.target = Vector2i(5, 4)
	_check(ed.open(field), "open geometry")
	_check(ed.place(A, "captain", 0) and ed.place(field.target, "baron", 1, 5), "corner units")
	_check(ed.configure(field.target, {"leader": true, "gear": [], "bonus": {"spd": -2}}), "corner leader")
	var original := ed.data.duplicate(true)
	_check(ed.mirror(true) and ed.data.rows[0] == "tsb.gd", "horizontal terrain")
	_check(ed.data.target == Vector2i(0, 4) and ed.spawn_at(ed.data.target).leader, "horizontal target and units")
	_check(ed.data.spawns[0].id == original.spawns[0].id and ed.data.spawns[0].pos == Vector2i(5, 0), "order unchanged")
	_check(ed.mirror(true) and ed.data == original, "two horizontal mirrors restore map")
	_check(ed.mirror(false) and ed.data.rows[0] == "t...s." and ed.data.rows[4] == "dg.bst", "vertical terrain")
	_check(ed.data.target == Vector2i(5, 0) and ed.spawn_at(ed.data.target).bonus.spd == -2, "vertical target and units")
	_check(ed.mirror(false) and ed.data == original, "two vertical mirrors restore map")
	_check(not ed.resize(6, 5) and not ed.resize(3, 5) and not ed.resize(18, 19), "reject size")
	_check(ed.data == original, "invalid resize unchanged")
	_check(ed.resize(4, 4) and ed.data.rows == ["dg.b", ".g..", "....", ".r.."], "crop anchored top left")
	_check(ed.data.spawns.size() == 1 and ed.data.target == Vector2i(3, 3), "crop drops unit and clamps target")
	_check(ed.undo() and ed.data == original and ed.redo(), "restore cropped metadata")
	_check(ed.resize(7, 6) and ed.data.rows == ["dg.b...", ".g.....", ".......", ".r.....", ".......", "......."], "expand with grass")
	_check(ed.data.spawns.size() == 1 and ed.undo() and ed.undo() and ed.data == original, "expansion cannot revive a removed unit")
	_check(ed.resize(4, 8) and ed.data.target == Vector2i(3, 4) and ed.data.rows[4] == "t...", "mixed expansion and crop")
	_new(5, 5)
	_check(not ed.mirror(true) and not ed.mirror(false) and not ed.can_undo(), "symmetric map is no-op")
	return true


func _roundtrip() -> bool:
	var library := Maps.new()
	_new()
	_check(ed.update({"objective": "leader"}) and ed.place(A, "cleric", 0), "incomplete draft")
	var source := Maps.encode(ed.data)
	_check(library.decode(source, db) == ed.data and ed.errors(false).is_empty(), "draft roundtrip")
	_check(ed.configure(A, {"gear": [], "bonus": {"hp": 3, "def": -1}}), "custom spawn")
	_check(ed.place(B, "raider", 1, 8) and ed.configure(B, {"leader": true}), "complete draft")
	_check(ed.errors().is_empty(), "draft ready")
	var roundtrip := library.decode(Maps.encode(ed.data), db)
	_check(roundtrip == ed.data and roundtrip.spawns[0].gear == [] and not roundtrip.spawns[1].has("gear"), "preserve gear mode")
	var resource := Maps.Field.new()
	resource.configure(roundtrip)
	_check(resource.record() == ed.data, "native resource roundtrip")
	_check(ed.open(resource.record()) and ed.configure(A, {"bonus": {"hp": -1}}), "edit typed bonus")
	_check(ed.undo() and ed.data == roundtrip, "undo after native resource")
	for id in Maps.CONTRACTS:
		var campaign := Maps.builtin(id)
		_check(ed.open(campaign) and ed.errors().is_empty(), "load " + id)
		_check(ed.begin_stroke() and ed.mirror(true) and ed.mirror(false) and ed.end_stroke(), "combined geometry " + id)
		_check(ed.errors().is_empty() and library.decode(Maps.encode(ed.data), db) == ed.data, "roundtrip " + id)
		_check(ed.undo() and ed.data == campaign and not ed.can_undo() and not ed.dirty(), "restore " + id)
	return true


func _mixed() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 921703
	var terrain := Maps.TERRAIN.keys()
	var library := Maps.new()
	_check(ed.open(Maps.builtin("watch")), "mixed start")
	var snapshots := [ed.data.duplicate(true)]
	for i in 96:
		var cell := Vector2i(rng.randi_range(0, ed.data.width - 1), rng.randi_range(0, ed.data.height - 1))
		var tile: String = terrain[rng.randi_range(0, terrain.size() - 1)]
		var changed := false
		match i % 8:
			0:
				changed = ed.paint_line(cell, ed.data.target, tile)
			1:
				changed = ed.mirror(rng.randi_range(0, 1) == 1)
			2:
				changed = ed.set_target(cell)
			3:
				changed = ed.resize(rng.randi_range(4, 15), rng.randi_range(4, 16))
			4:
				changed = ed.place(cell, "captain", rng.randi_range(0, 1), rng.randi_range(1, 20))
			5:
				changed = ed.fill(cell, tile)
			6:
				changed = ed.update({"limit": i})
			7:
				changed = ed.paint(cell, tile)
		_check(changed == (ed.data != snapshots.back()), "accurate change flag %d" % i)
		_check(ed.errors(false).is_empty() and library.decode(Maps.encode(ed.data), db) == ed.data, "draft invariant %d" % i)
		if changed:
			snapshots.append(ed.data.duplicate(true))
	for i in range(snapshots.size() - 2, -1, -1):
		_check(ed.undo() and ed.data == snapshots[i], "mixed undo %d" % i)
	_check(not ed.dirty() and not ed.can_undo(), "return to opened draft")
	for i in range(1, snapshots.size()):
		_check(ed.redo() and ed.data == snapshots[i], "mixed redo %d" % i)
	_check(not ed.can_redo(), "mixed final state")
	return true
