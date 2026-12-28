extends SceneTree
## 使用工坊实际绘制的热区验证交互。所有草稿与导出只写入本次创建的隔离目录。
## 可选 -- --screens 把指定页面截图保存到系统临时目录，需启用图形渲染。

const Workshop := preload("res://scripts/ui/workshop.gd")
const Catalog := preload("res://scripts/content/catalog.gd")
const Maps := preload("res://scripts/maps/map_library.gd")

class AppDouble:
	extends RefCounted
	var db = Catalog.new()
	var progress
	var sound
	var notices := []
	var next_page := ""
	var state := {}
	var confirmation: Callable
	var muted := true
	func toast(label: String, error := false) -> void:
		notices.append([label, error])
	func go(id: String, args := {}) -> void:
		next_page = id
		state = args
	func ask(_title: String, _body: String, _ok: String, callback: Callable) -> void:
		confirmation = callback
	func settings() -> void:
		pass
	func toggle_mute() -> void:
		muted = not muted

var app := AppDouble.new()
var page: Workshop
var failures := 0
var checks := 0
var root_dir := ""
var capture := false
var image_dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root_dir = "user://workshop_ui_test_%d_%d/" % [Time.get_ticks_usec(), randi()]
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(root_dir)):
		push_error("Test directory collision")
		quit(1)
		return
	capture = "--screens" in OS.get_cmdline_user_args()
	if capture:
		image_dir = OS.get_environment("TEMP").path_join("iron_raven_workshop_%d" % Time.get_ticks_usec())
		DirAccess.make_dir_recursive_absolute(image_dir)
		print("Workshop screenshots: " + image_dir)
	_show({})
	await _frame("terrain")
	for test in [_picking, _tactical_tools, _ground, _placement, _configuration, _rules, _files,
			_return_from_battle, _dialogs, _native, _expanded, _crowded]:
		if await test.call() != true:
			_check(false, "test interrupted " + str(test.get_method()))
			break
	page.queue_free()
	await process_frame
	var path := ProjectSettings.globalize_path(root_dir)
	if DirAccess.dir_exists_absolute(path):
		for file in DirAccess.get_files_at(path):
			if file.get_extension() in ["json", "tres", "part"]:
				DirAccess.remove_absolute(path.path_join(file))
		_check(DirAccess.remove_absolute(path) == OK, "remove isolated draft directory")
	print("Workshop UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _show(info: Dictionary) -> void:
	page = Workshop.new()
	root.add_child(page)
	page.setup(app, info)
	page.doc.library.directory = root_dir


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _frame(label := "") -> void:
	await process_frame
	await process_frame
	if label == "":
		return
	_check(page._regions.size() > 0, label + " has controls")
	var occupied := []
	for region in page._regions:
		var hit: Rect2 = region[0]
		_check(page.FULL.encloses(hit), label + " bounds " + str(hit))
		for other in occupied:
			if hit.intersects(other):
				_check(false, "%s overlapping controls %s %s" % [label, hit, other])
		occupied.append(hit)
	if capture:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image != null and image.save_png(image_dir.path_join(label + ".png")) == OK, "capture " + label)


func _button(pos: Vector2, down: bool, index := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.button_index = index
	event.pressed = down
	page._unhandled_input(event)


func _move(pos: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	page._unhandled_input(event)


func _click(pos: Vector2, index := MOUSE_BUTTON_LEFT) -> void:
	_button(pos, true, index)
	_button(pos, false, index)


func _key(key: Key, ctrl := false, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	page._unhandled_input(event)


func _at(x: int, y: int) -> Vector2:
	return page.board.point(Vector2i(x, y))


func _picking() -> bool:
	_key(KEY_U)
	await _frame()
	var slot: Dictionary = page.ed.data.spawns[0]
	var body: Rect2 = page.board.actor_rect(slot.id)
	_check(body.has_area(), "actor bounds available")
	_click(body.get_center())
	await _frame("selected")
	_check(page.selected == slot.pos and page.unit_tool == "inspect", "click unit body")
	_click(Vector2(1283, 321))
	await _frame("movement")
	_check(page.overlay_key == page.Document.WALK and page.doc.overlay(slot.id, page.overlay_key).reachable.has(slot.pos), "movement overlay")
	_click(Vector2(1137, 327))
	await _frame("coverage")
	_check(page.overlay_key == "slash" and page.doc.overlay(slot.id, "slash").coverage.size() == 4, "skill overlay")
	_key(KEY_ESCAPE)
	_check(page.overlay_key == "" and page.selected == slot.pos, "escape closes overlay first")
	_click(Vector2(1186, 108))
	await _frame("opening")
	_check(page.sheet.mode == "checks" and page.doc.opening_order().front().id == "ranger_1", "timeline before testing")
	_key(KEY_ESCAPE)
	await _frame()
	_click(body.get_center(), MOUSE_BUTTON_RIGHT)
	_check(page.template == slot.unit and page.unit_tool == "place" and page.level == slot.level, "right-click unit sample")
	_key(KEY_V)
	await _frame("flat")
	for unit in page.doc.units.values():
		_check(page._cell(page.board.point(unit.pos)) == unit.pos, "flat unit " + unit.id)
	_key(KEY_V)
	_key(KEY_B)
	await _frame()
	return true


func _settled() -> bool:
	for i in 300:
		if page.sheet.simulation == null:
			return false
		if page.sheet.simulation.status != "running":
			return true
		await process_frame
	return false


func _tactical_tools() -> bool:
	var original: Dictionary = page.ed.data.duplicate(true)
	var original_name: String = app.db.units.captain.name
	app.db.units.captain.name = ""
	page.show_checks()
	_check(not page.doc.issues.is_empty(), "check uses current catalog")
	app.db.units.captain.name = original_name
	_key(KEY_F6)
	_check(page.doc.issues.is_empty() and page.sheet.mode == "simulation", "corrected tactical data rechecked")
	_key(KEY_ESCAPE)
	await _frame()
	_click(Vector2(1012, 115))
	await _frame("roster")
	_check(page.sheet.mode == "roster" and page.sheet.entries.size() == 6, "toolbar roster")
	_click(Vector2(908, 484))
	await _frame()
	_check(page.ed.spawn_at(page.selected).id == "raider_5", "second identical raider by roster")
	_key(KEY_BRACKETRIGHT)
	_check(page.ed.spawn_at(page.selected).id == "captain_0", "cycle wraps")
	_key(KEY_BRACKETLEFT)
	_check(page.ed.spawn_at(page.selected).id == "raider_5", "cycle backward")
	_key(KEY_F6)
	_check(page.sheet.mode == "simulation" and page.sheet.simulation.actions == 0, "F6 starts without blocking for combat")
	var cancelled = page.sheet.simulation
	page.tick(0.0)
	_check(cancelled.pending(), "batch started")
	_key(KEY_ESCAPE)
	_check(page.sheet.mode == "" and page.sheet.simulation == null, "cancel while batch in flight")
	_click(Vector2(62, 105))
	_check(page.sheet.mode == "", "just-dismissed dialog never leaks previous button regions")
	page.show_checks()
	await _frame()
	_click(Vector2(778, 572))
	_check(page.sheet.mode == "simulation", "button starts simulation from checks")
	_check(await _settled(), "automatic simulation finishes")
	await _frame("simulation")
	var result = page.sheet.simulation
	_check(not cancelled.pending() and cancelled.actions <= cancelled.BATCH_STEPS, "cancelled batch collected without advancing")
	_check(result.status == "win" and result.actions > 0 and result.kills == 3, "automatic simulation report")
	_check(page.ed.data == original and not page.ed.can_undo() and not page.doc.needs_prompt() and app.next_page == "", "simulation leaves document and app untouched")
	var first: String = result.survivors[0][0].id
	_click(Vector2(392, 478))
	_check(page.sheet.mode == "" and page.selected == page.doc.units[first].pos, "survivor links to original spawn")
	_key(KEY_F6)
	_check(await _settled(), "repeat simulation")
	await _frame()
	_click(Vector2(998, 651))
	_check(app.next_page == "battle" and app.state.test and app.state.map == original, "trial restarts from initial formation")
	app.state.map.spawns.clear()
	_check(page.ed.data == original, "trial does not share spawn data")
	app.next_page = ""
	app.state = {}
	page.unit_mode("place")
	_key(KEY_B)
	_key(KEY_TAB, false, true)
	_check(page.section == "rules", "reverse tab")
	_key(KEY_TAB)
	await _frame()
	return true


func _ground() -> bool:
	_check(page.ed.data.id != "ford" and page.ed.data.name == Maps.builtin("ford").name, "default independent map")
	_check(page.doc.counts == [3, 3] and page.doc.issues.is_empty(), "initial trial ready")
	_check(not page.request_close(), "unchanged close")
	_click(Vector2(64, 108))
	await _frame("new")
	_check(page.sheet.mode == "new" and page.sheet.input.has_focus(), "new modal focus")
	page.sheet.input.text = "棋盘试验"
	_click(Vector2(664, 377))
	_click(Vector2(727, 477))
	_click(Vector2(899, 581))
	await _frame()
	_check(page.sheet.mode == "" and page.ed.data.width == 10 and page.ed.data.biome == "amber", "size and environment")
	_check(page.request_close() and page.sheet.mode == "leave", "window close guarded")
	await _frame("unsaved")
	_click(Vector2(739, 488))
	await _frame()
	_check(page.sheet.mode == "" and not page.doc.issues.is_empty(), "cancel close")
	_click(Vector2(1227, 333))
	_check(page.terrain == "d", "terrain swatch")
	var previous_units: Dictionary = page.doc.units
	_button(_at(1, 3), true)
	_move(_at(4, 3))
	_check(is_same(previous_units, page.doc.units), "no roster rebuild while drawing")
	_button(_at(5, 3), false)
	_check(not is_same(previous_units, page.doc.units), "refresh on completed stroke")
	_check(page.ed.data.rows[3] == ".ddddd....", "continuous drag line")
	_button(_at(1, 7), true)
	_move(_at(18, 7))
	_move(_at(0, 5))
	_button(_at(0, 5), false)
	_check(page.ed.data.rows[7] == ".ddddddddd" and page.ed.data.rows[6] == ".........." and page.ed.data.rows[5] == "d.........", "fast stroke to edge without connecting across re-entry")
	_key(KEY_Z, true)
	_check(page.ed.data.rows[7] == ".........." and page.ed.data.rows[5] == "..........", "one undo for exit and re-entry")
	_button(_at(1, 4), true)
	_move(_at(8, 4))
	_click(Vector2(1135, 400), MOUSE_BUTTON_RIGHT)
	_button(_at(8, 4), false)
	_check(page.ed.data.rows[4] == ".........." and page._gesture == "", "right click outside board cancels stroke")
	_key(KEY_Z, true)
	_check(page.ed.data.rows[3] == "..........", "one undo entire line")
	_key(KEY_Y, true)
	_check(page.ed.data.rows[3] == ".ddddd....", "redo line")
	_key(KEY_3)
	_button(_at(2, 2), true)
	_move(_at(2, 5))
	_key(KEY_ESCAPE)
	_button(_at(2, 5), false)
	_check(page.ed.data.rows[3] == ".ddddd...." and page.ed.data.rows[2] == "..........", "cancel stroke")
	_key(KEY_F)
	_click(_at(4, 3))
	_check(page.ed.data.rows[3] == ".ggggg....", "four-neighbor fill")
	_click(_at(0, 0), MOUSE_BUTTON_RIGHT)
	_check(page.terrain == "." and page.brush == "brush", "sample terrain")
	_click(Vector2(1138, 748))
	_check(page.ed.data.rows[3] == "....ggggg.", "horizontal mirror")
	_click(Vector2(1311, 748))
	_check(page.ed.data.rows[5] == "....ggggg.", "vertical mirror")
	_key(KEY_G)
	_key(KEY_V)
	_check(not page.grid and page.flat, "view toggles")
	_click(_at(4, 3), MOUSE_BUTTON_WHEEL_UP)
	_check(page.zoom > 1.0, "wheel zoom")
	_button(Vector2(330, 400), true, MOUSE_BUTTON_MIDDLE)
	_move(Vector2(472, 445))
	_button(Vector2(472, 445), false, MOUSE_BUTTON_MIDDLE)
	_check(page.pan.length() > 50, "pan")
	_key(KEY_HOME)
	_key(KEY_G)
	_key(KEY_V)
	_check(page.zoom == 1.0 and page.pan == Vector2.ZERO, "view reset")
	await _frame()
	return true


func _placement() -> bool:
	_click(Vector2(1231, 182))
	await _frame("palette")
	_check(page.section == "units" and page.unit_tool == "place", "unit page")
	_click(Vector2(1118, 413))
	_click(_at(2, 3))
	_check(page.ed.spawn_at(Vector2i(2, 3)).unit == "captain", "place captain")
	_click(Vector2(1169, 304))
	_click(Vector2(1382, 302))
	_click(Vector2(1130, 583))
	_click(_at(5, 2))
	var enemy: Dictionary = page.ed.spawn_at(Vector2i(5, 2))
	_check(enemy.unit == "raider" and enemy.side == 1 and enemy.level == 2, "enemy placement settings")
	_click(_at(6, 4))
	_check(page.doc.counts == [1, 2], "repeated placement")
	_click(Vector2(1358, 249))
	_click(_at(6, 4))
	_check(page.doc.counts == [1, 1], "erase tool")
	_click(Vector2(1214, 248))
	_button(_at(2, 3), true)
	_move(_at(3, 4))
	_button(_at(3, 4), false)
	await _frame("unit")
	_check(page.selected == Vector2i(3, 4) and page.ed.spawn_at(Vector2i(2, 3)).is_empty(), "drag existing unit")
	_click(Vector2(1228, 247))
	_click(_at(5, 2))
	_check(page.selected == Vector2i(3, 4) and page.unit_tool == "move", "reject occupied target")
	_click(_at(1, 2))
	_check(page.selected == Vector2i(1, 2) and page.unit_tool == "inspect", "move button")
	_key(KEY_Z, true)
	_check(page.selected == Vector2i(3, 4), "undo follows selected instance")
	_key(KEY_Y, true)
	_check(page.selected == Vector2i(1, 2), "redo follows selected instance")
	await _frame()
	return true


func _configuration() -> bool:
	var pos := page.selected
	_click(Vector2(1384, 367))
	_check(page.ed.spawn_at(pos).level == 2, "per-instance level")
	_click(Vector2(1171, 369))
	_check(page.ed.spawn_at(pos).side == 1 and page.doc.counts == [0, 2], "change side")
	await _frame()
	_click(Vector2(1082, 369))
	_click(Vector2(1116, 415))
	_check(page.ed.spawn_at(pos).leader and page.ed.spawn_at(pos).side == 0, "leader toggle")
	_click(Vector2(1307, 486))
	_check(page.ed.spawn_at(pos).bonus.hp == 1, "health stepper")
	_click(Vector2(1307, 486))
	_check(page.ed.spawn_at(pos).bonus.hp == 2, "two clicks in one frame are cumulative")
	_click(Vector2(1196, 486))
	await _frame()
	_click(Vector2(1251, 519))
	await _frame("number")
	_check(page.sheet.mode == "number", "type a bonus")
	page.sheet.input.text = "101"
	_click(Vector2(912, 508))
	_check(page.sheet.mode == "number" and not page.sheet.message.is_empty(), "numeric range")
	page.sheet.input.text = "-4"
	_click(Vector2(912, 508))
	await _frame()
	_check(page.ed.spawn_at(pos).bonus == {"hp": 1, "atk": -4}, "negative bonus")
	_click(Vector2(1350, 416))
	_check(not page.ed.spawn_at(pos).has("bonus"), "reset all bonuses")
	_click(Vector2(1229, 701))
	await _frame("gear")
	_check(page.sheet.mode == "gear" and "raven_blade" in page.sheet.entries and "yew_bow" not in page.sheet.entries, "class filtering")
	_click(Vector2(619, 316))
	await _frame("equipped")
	_check("raven_blade" in page.ed.spawn_at(pos).gear, "wear item")
	var id: String = page.ed.spawn_at(pos).id
	var atk: int = page.doc.units[id].atk
	var hp: int = page.doc.units[id].hp
	_click(Vector2(1384, 699))
	_click(Vector2(1346, 730))
	_move(Vector2(1384, 699))
	await _frame("ranked")
	_check(page.ed.spawn_at(pos).ranks == {"raven_blade": 2, "oak_shield": 1}, "rank two worn items directly")
	_check(page.doc.units[id].atk == atk + 2 and page.doc.units[id].hp == hp + 2, "ranked inspector stats")
	_check(page._tip.is_empty() and page.panel.gear_hint.contains("攻击 +5") and page.panel.gear_hint.contains("铁徽"), "preview avoids obscuring stats and shows no campaign cost")
	_key(KEY_Z, true)
	_check(page.ed.spawn_at(pos).ranks == {"raven_blade": 2}, "undo one equipment rank only")
	_key(KEY_Y, true)
	_key(KEY_F6)
	_check(page.sheet.simulation._flow.sim.units[id].atk == atk + 2 and page.sheet.simulation._flow.sim.units[id].hp == hp + 2, "simulation receives ranked gear")
	_key(KEY_ESCAPE)
	await _frame()
	_click(Vector2(1306, 730))
	_check(page.ed.spawn_at(pos).ranks == {"raven_blade": 2}, "reset single armor rank")
	_click(Vector2(1362, 668))
	await _frame()
	_check(page.ed.spawn_at(pos).gear == [] and not page.ed.spawn_at(pos).has("ranks"), "unequip all drops ranks")
	_click(Vector2(1258, 663))
	_check(not page.ed.spawn_at(pos).has("gear"), "restore defaults")
	await _frame()
	_click(Vector2(1384, 730))
	await _frame("rank_default")
	_check(page.ed.spawn_at(pos).ranks == {"oak_shield": 2} and not page.ed.spawn_at(pos).has("gear"), "rank inherited equipment")
	_click(Vector2(1258, 663))
	_check(not page.ed.spawn_at(pos).has("ranks") and page.doc.units[id].hp == hp, "restore resets rank on template equipment")
	await _frame()
	_click(Vector2(1230, 761))
	await _frame()
	_click(Vector2(619, 316))
	await _frame()
	var spd: int = page.doc.units[id].spd
	_click(Vector2(1384, 761))
	await _frame("rank_charm")
	_check(page.doc.units[id].spd == spd + 2 and page.panel.gear_hint.contains("速度 +4"), "charm rank and visible speed preview")
	_click(Vector2(1258, 663))
	app.db.gear.oak_shield.forge.hp = 0
	await _frame("rank_fixed")
	_click(Vector2(1384, 730))
	_check(page.sheet.mode == "gear", "non-forgeable equipment offers replacement only")
	_key(KEY_ESCAPE)
	app.db.gear.oak_shield.forge.hp = 2
	await _frame()
	_click(Vector2(1362, 311))
	await _frame("template")
	_click(Vector2(663, 275))
	await _frame()
	_check(page.ed.spawn_at(pos).unit == "ranger" and page.ed.spawn_at(pos).level == 2, "swap template keep level")
	_key(KEY_DELETE)
	_check(page.ed.spawn_at(pos).is_empty() and page.selected == page.NONE, "delete selected instance")
	_key(KEY_Z, true)
	_check(page.ed.spawn_at(pos).unit == "ranger", "restore removed unit")
	return true


func _rules() -> bool:
	_key(KEY_M)
	await _frame("rules")
	_click(Vector2(1243, 252))
	await _frame("rename")
	page.sheet.input.text = "薄暮驿站"
	_click(Vector2(911, 506))
	await _frame()
	_check(page.ed.data.name == "薄暮驿站", "rename")
	_click(Vector2(1180, 305))
	await _frame("intro")
	page.sheet.input.text = "在哨塔升起战旗。\n小心河岸的弓手。"
	_click(Vector2(923, 596))
	await _frame()
	_check(page.ed.data.intro.contains("\n"), "multiline intro")
	_click(Vector2(1369, 353))
	_check(page.ed.data.biome == "mist", "switch biome")
	_click(Vector2(1302, 406))
	await _frame("resize")
	_click(Vector2(537, 348))
	_click(Vector2(918, 533))
	await _frame()
	_check(page.ed.data.width == 9 and page.ed.data.height == 9, "resize")
	_click(Vector2(1232, 508))
	_check(page.ed.data.objective == "leader" and not page.doc.issues.is_empty(), "missing leader")
	_key(KEY_F5)
	await _frame("checks")
	_check(page.sheet.mode == "checks" and app.next_page == "", "invalid trial blocked")
	_key(KEY_F6)
	_check(page.sheet.mode == "checks" and page.sheet.simulation == null, "invalid simulation blocked")
	await _frame()
	_click(Vector2(963, 575))
	_check(page.section == "units", "jump to roster")
	await _frame()
	_click(_at(5, 2))
	await _frame()
	_click(Vector2(1101, 416))
	_check(page.doc.issues.is_empty(), "set enemy leader")
	_key(KEY_F6)
	_check(page.sheet.mode == "simulation" and page.sheet.simulation.leaders[0].id == page.ed.spawn_at(page.selected).id, "recheck leader after fixing issue")
	_key(KEY_ESCAPE)
	_key(KEY_M)
	await _frame()
	_click(Vector2(1341, 511))
	await _frame("capture")
	_click(Vector2(1325, 557))
	_click(_at(5, 3))
	_check(page.ed.data.target == Vector2i(5, 3) and not page.set_flag, "place flag")
	_click(Vector2(1318, 605))
	await _frame()
	page.sheet.input.text = "120"
	_click(Vector2(924, 505))
	_check(page.ed.data.limit == 120, "set shared limit")
	await _frame()
	_click(Vector2(1191, 655))
	await _frame("reward")
	_click(Vector2(641, 303))
	_check(page.ed.data.reward != "", "set reward")
	return true


func _files() -> bool:
	_key(KEY_S, true)
	_check(page.doc.saved and not page.doc.needs_prompt() and FileAccess.file_exists(page.doc.json_path()), "save draft")
	_key(KEY_S, true, true)
	await _frame("copy")
	var first := page.doc.json_path()
	page.sheet.input.text = "试战地图副本"
	_click(Vector2(906, 506))
	await _frame()
	_check(page.ed.data.name == "试战地图副本" and page.doc.json_path() != first and FileAccess.file_exists(first), "copy")
	_click(Vector2(433, 117))
	_check(FileAccess.file_exists(page.doc.resource_path()), "export via toolbar")
	_click(Vector2(433, 117))
	_check(app.confirmation.is_valid(), "confirm overwrite")
	_key(KEY_O, true)
	await _frame("files")
	_check(page.sheet.mode == "open" and page.sheet.entries.size() == 2, "local drafts")
	var damaged := root_dir.path_join("damaged_draft.json")
	var writer := FileAccess.open(damaged, FileAccess.WRITE)
	writer.store_string("{")
	writer.close()
	_click(Vector2(930, 188))
	await _frame("files_warning")
	_check(page.sheet.entries.size() == 2 and page.sheet.rejected.size() == 1, "valid drafts available alongside read error")
	_click(Vector2(688, 680))
	await _frame("files_invalid")
	_check(page.sheet.showing_errors and page.sheet.rejected[0].file == "damaged_draft.json" and not page.sheet.rejected[0].error.is_empty(), "draft filename and cause")
	_check(FileAccess.get_file_as_string(damaged) == "{", "no writes to damaged file")
	_click(Vector2(724, 680))
	await _frame()
	_check(not page.sheet.showing_errors and page.sheet.entries.size() == 2, "right back to valid drafts")
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(damaged)) == OK, "remove isolated damaged fixture")
	_click(Vector2(929, 191))
	await _frame()
	_check(page.sheet.rejected.is_empty(), "refresh clears handled errors")
	var saved_directory: String = page.doc.library.directory
	page.doc.library.directory = root_dir.path_join("unreadable")
	var isolated := ProjectSettings.globalize_path(page.doc.library.directory)
	_check(DirAccess.make_dir_recursive_absolute(isolated) == OK, "create isolated unreadable fixtures")
	for i in 6:
		var invalid := FileAccess.open(page.doc.library.directory.path_join("bad_%d.json" % i), FileAccess.WRITE)
		invalid.store_string("{}")
		invalid.close()
	_click(Vector2(930, 189))
	await _frame()
	_check(page.sheet.showing_errors and page.sheet.rejected.size() == 6 and page.sheet.entries.is_empty(), "all malformed drafts show explanations")
	_key(KEY_RIGHT)
	await _frame("files_invalid_last")
	_check(page.sheet.page_index == 1, "keyboard pages through rejected files")
	for i in 6:
		DirAccess.remove_absolute(isolated.path_join("bad_%d.json" % i))
	_check(DirAccess.remove_absolute(isolated) == OK, "remove isolated unreadable fixtures")
	page.doc.library.directory = saved_directory
	_click(Vector2(930, 189))
	await _frame()
	_click(Vector2(541, 261))
	_check(page.doc.saved, "load local draft")
	await _frame()
	_click(Vector2(133, 111))
	await _frame()
	_click(Vector2(562, 191))
	await _frame("builtin")
	_check(page.sheet.entries.size() == 3, "builtin list")
	_click(Vector2(601, 348))
	await _frame()
	_check(page.ed.data.id not in Maps.CONTRACTS and page.ed.data.name == Maps.builtin("watch").name, "open independent builtin copy")
	return true


func _return_from_battle() -> bool:
	page.metadata({"name": "试战后回来"})
	page.inspect(page.ed.data.spawns[0].pos)
	page.zoom_by(0.2)
	var before: Dictionary = page.ed.data.duplicate(true)
	var session = page.ed
	var selected := page.selected
	await _frame()
	_click(Vector2(1342, 116))
	_check(app.next_page == "battle" and app.state.test and app.state.session == session, "trial route")
	app.state.map.spawns.clear()
	_check(page.ed.data == before, "trial has independent map copy")
	page.queue_free()
	await process_frame
	_show({"session": app.state.session, "view": app.state.view})
	await _frame("return")
	_check(page.ed.data == before and page.selected == selected and page.section == "units", "return selection")
	_check(is_equal_approx(page.zoom, 1.2) and page.doc.needs_prompt() and page.ed.can_undo(), "return settings, dirty and undo")
	_key(KEY_Z, true)
	_check(not page.doc.needs_prompt() and page.ed.data.name != before.name, "undo after trial")
	return true


func _dialogs() -> bool:
	_key(KEY_F1)
	await _frame("help")
	var initial: Dictionary = page.ed.data.duplicate(true)
	_click(Vector2(213, 108))
	_click(Vector2(27, 413))
	_key(KEY_N, true)
	_check(page.sheet.mode == "help" and page.ed.data == initial and not page.doc.saved, "modal captures shortcuts and clicks")
	_key(KEY_ESCAPE)
	await _frame()
	page.metadata({"limit": 46})
	page.back()
	await _frame()
	_click(Vector2(900, 487))
	_check(app.next_page == "home" and page.doc.saved and not page.doc.needs_prompt(), "save and exit")
	return true


func _native_key(code: Key, ctrl := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		event.ctrl_pressed = ctrl
		root.push_input(event, true)


func _native() -> bool:
	app.next_page = ""
	page.dialog("name")
	await _frame()
	page.sheet.input.text = "实际键盘提交"
	_native_key(KEY_ENTER)
	await _frame()
	_check(page.sheet.mode == "" and page.ed.data.name == "实际键盘提交", "native line edit enter")
	page.dialog("name")
	await _frame()
	page.sheet.input.text = "放弃这一段"
	_native_key(KEY_ESCAPE)
	await _frame()
	_check(page.sheet.mode == "" and page.ed.data.name == "实际键盘提交", "native line edit escape")
	page.dialog("intro")
	await _frame()
	page.sheet.input.text = "甲\n乙"
	_native_key(KEY_ENTER, true)
	await _frame()
	_check(page.sheet.mode == "" and page.ed.data.intro == "甲\n乙", "native multiline ctrl-enter")
	page.dialog("intro")
	await _frame()
	page.sheet.input.text = "不提交"
	_native_key(KEY_ESCAPE)
	await _frame()
	_check(page.sheet.mode == "" and page.ed.data.intro == "甲\n乙", "native multiline escape")
	_check(app.next_page == "", "native shortcut never leaves underlying page")
	return true


func _expanded() -> bool:
	# 仓库只属于测试实例。额外模板和装备检验翻页，避免把首屏数量写死。
	for i in 4:
		var unit: Dictionary = app.db.units.captain.duplicate(true)
		unit.id = "extra_unit_%d" % i
		unit.name = "试验佣兵%d" % i
		app.db.units[unit.id] = unit
		var item: Dictionary = app.db.gear.raven_blade.duplicate(true)
		item.id = "extra_gear_%d" % i
		item.name = "工坊试刀%d" % i
		app.db.gear[item.id] = item
	page.unit_mode("place")
	await _frame()
	_click(Vector2(1384, 345))
	await _frame("extra_templates")
	_check(page.library_page == 1, "palette next page")
	_click(Vector2(1103, 408))
	_check(page.template == "extra_unit_0", "pick additional template")
	page.inspect(page.ed.data.spawns[0].pos)
	await _frame()
	_click(Vector2(1361, 310))
	await _frame()
	_click(Vector2(840, 450), MOUSE_BUTTON_WHEEL_DOWN)
	await _frame()
	_check(page.sheet.page_index == 1, "template selector wheel")
	_click(Vector2(444, 271))
	await _frame()
	_check(page.ed.spawn_at(page.selected).unit == "extra_unit_1", "change to second page template")
	_click(Vector2(1270, 700))
	await _frame()
	_click(Vector2(951, 634))
	await _frame()
	_check(page.sheet.page_index == 1, "equipment next page")
	_click(Vector2(621, 238))
	await _frame()
	_check("extra_gear_2" in page.ed.spawn_at(page.selected).gear, "equip second page item")
	for i in 6:
		_check(page.doc.save_as("额外草稿%d" % i), "save additional draft")
	page.open_map()
	await _frame()
	_click(Vector2(1044, 677))
	await _frame()
	_check(page.sheet.page_index == 1, "map library next page")
	var file: String = page.sheet.entries[5].file
	_click(Vector2(452, 251))
	await _frame()
	_check(page.doc.saved and page.doc.json_path().get_file() == file, "open second page map")
	page.tool("brush")
	page.paint_with("s")
	_button(_at(2, 1), true)
	root.focus_exited.emit()
	var state: Dictionary = page.ed.data.duplicate(true)
	_move(_at(2, 3))
	_check(page.ed.data == state and page._gesture == "", "focus loss releases brush")
	return true


func _crowded() -> bool:
	var map := Maps.empty(18, 18)
	map.limit = 1
	for i in Maps.UNIT_LIMIT:
		var pos := Vector2i(i % 8 + 1, floori(i / 8.0) + 1) if i != 31 else Vector2i(17, 17)
		map.spawns.append({"id": "guard_%d" % i, "unit": "captain", "side": int(i == 31),
			"pos": pos, "level": 1, "leader": i == 31})
	_check(page.doc.load_map(map, false), "full 18 by 18 map")
	page.opened()
	page.unit_mode("select")
	await _frame("crowded")
	for unit in page.doc.units.values():
		var point := page.board.point(unit.pos)
		_check(page._cell(point) == unit.pos, "each crowded footprint selectable " + unit.id)
	var body := page.board.actor_rect("guard_9").get_center()
	_check(page._cell(body, true) == page.board.pick(body), "shift bypasses overlapping sprites")
	_key(KEY_L)
	await _frame("roster_full")
	for i in 3:
		_key(KEY_PAGEDOWN)
	await _frame("roster_last")
	_check(page.sheet.page_index == 3, "all deployed units paginated")
	_click(Vector2(858, 241))
	await _frame()
	_check(page.ed.spawn_at(page.selected).id == "guard_31", "last instance selected")
	_key(KEY_F6)
	_check(await _settled(), "full roster simulation finishes")
	await _frame("simulation_full")
	_check(page.sheet.simulation.status == "lose" and page.sheet.simulation.survivors[0].size() == 31, "all portraits fit")
	_move(Vector2(381, 460))
	await _frame("simulation_focus")
	_check(page._tip == "", "unit details avoid overlaying adjacent portraits")
	_click(Vector2(846, 652))
	_check(page.sheet.mode == "" and page.ed.spawn_at(page.selected).id == "guard_31", "return retains selection")
	_key(KEY_F6)
	var active = page.sheet.simulation
	page.tick(0.0)
	_check(active.pending(), "shutdown with worker in flight")
	root.remove_child(page)
	_check(not active.pending(), "worker collected on page removal")
	return true
