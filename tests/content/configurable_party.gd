extends SceneTree
## 在独立战役副本中添加成员，模拟招募、跨关、读盘、重复通关和 32 人预览。
const Catalog = preload("res://scripts/content/catalog.gd")
const Progress = preload("res://scripts/content/progress.gd")
const Maps = preload("res://scripts/maps/map_library.gd")
const Main = preload("res://scenes/main.tscn")
const Book = preload("res://scripts/content/campaign.gd")
const Field = preload("res://scripts/maps/battlefield.gd")
var db := Catalog.new()
var checks := 0
var failures := 0
var file := "user://tests/party_%d_%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]


func _initialize() -> void:
	_run.call_deferred()


func test(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(what)


func _frame(file_name := "") -> void:
	for i in 3:
		await process_frame
	if file_name != "" and DisplayServer.get_name() != "headless" and "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot/showcase"))
		root.get_texture().get_image().save_png("res://.godot/showcase/" + file_name + ".png")


func _click(x: int, y: int) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = Vector2(x,y)
		event.pressed = down
		event.button_index = MOUSE_BUTTON_LEFT
		root.push_input(event,true)


func _test_existing_progress() -> void:
	var slot := file+".roster"
	var p := Progress.new(db,slot)
	p.finish_contract(0,true,3)
	p.forge("wind_charm")
	p.equip("captain","wind_charm")
	var original := FileAccess.get_file_as_string(slot)
	var book := Catalog.CAMPAIGN.duplicate(true) as Book
	book.recruits["bowman"] = "ford"
	book.recruits["hexer"] = "watch"
	var load1 := Progress.new(db,slot,book)
	test(load1.last_error.is_empty() and load1.roster.size()==5,"old save admits unlocked new recruit")
	test(load1.levels.bowman==2 and not load1.levels.has("hexer"),"future recruit stays locked")
	test(load1.ranks.wind_charm==1 and load1.owner_of("wind_charm")=="captain","retain original gear")
	test(load1.medals==1 and load1.xp.ranger==0,"no extra rewards on load")
	test(FileAccess.get_file_as_string(slot)==original,"upgrade never writes during read")
	var legacy: Dictionary = JSON.parse_string(original)
	legacy.erase("members")
	var stream := FileAccess.open(slot,FileAccess.WRITE)
	stream.store_string(JSON.stringify(legacy))
	stream.close()
	var migrated := Progress.new(db,slot,book)
	test(migrated.roster==load1.roster and migrated.levels==load1.levels,"pre-list v2 save")
	test(migrated.finish_contract(1,true,3).joined==["hexer"],"new hire added once")
	var again := Progress.new(db,slot,book)
	test(again.roster.size()==6 and again.medals==3 and again.ranks.wind_charm==1,"migration persisted")
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(slot+suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(slot+suffix))


func _run() -> void:
	_test_existing_progress()
	var book := Catalog.CAMPAIGN.duplicate(true) as Book
	book.initial_roster = ["cleric", "ranger"]
	book.recruits = {"captain":"ford","raider":"watch","duelist":"watch","baron":"keep"}
	test(book.problems().is_empty(),"valid roster")
	var p := Progress.new(db,file,book)
	test(p.roster==["cleric","ranger"],"custom initial members")
	var first: Dictionary = p.finish_contract(0,true,3,["cleric"])
	test(first.joined==["captain"] and first.saved and p.levels.captain==2 and p.levels.ranger==1,"join and level")
	test(p.finish_contract(0,true,1).joined==[] and p.roster.size()==3,"no duplicates")
	var second := p.finish_contract(1,true,0)
	test(second.joined==["raider","duelist"] and p.equipped("duelist","weapon")=="twin_knives","multiple recruits")
	test(p.forge("twin_knives") and p.ranks.twin_knives==1, "forge new recruit weapon")
	test(p.finish_contract(2,true,1).joined==["baron"],"last recruit")
	var restored := Progress.new(db,file,book)
	test(restored.roster==book.roster_for(3) and p._snapshot()==restored._snapshot(), "extended roster save roundtrip")
	book.initial_roster.append("cleric")
	test(not book.problems().is_empty(),"repeated member")
	book.initial_roster.pop_back()
	book.recruits["cleric"] = "bad_map"
	test(book.problems().size()>=2,"bad objective and duplicate init")
	for suffix in ["", ".bak", ".tmp"]:
		var path := ProjectSettings.globalize_path(file+suffix)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var map := Maps.empty(12,11)
	map.id = "lineup"
	map.name = "两军对阵"
	for i in 32:
		var side := int(i>=16)
		map.spawns.append({"id":"u_%d"%i,"unit":Catalog.ART_IDS[(i%4)+side*4],"level":i%19+1,
			"leader":i==16, "pos":Vector2i(1+i%8, i/8+side*6),"side":side})
	test(Maps.validate(map,db).is_empty(),"large party")
	var field := Field.new()
	field.configure(map)
	Maps.BOOK.maps.append(field)
	var game = Main.instantiate()
	game.memory_only = true
	game.starting_page = "contracts"
	game.starting_args = {"index": Maps.CONTRACTS.size()-1}
	root.add_child(game)
	await _frame("large_team")
	var view = game.current
	for hot in view._regions:
		test(view.FULL.encloses(hot[0]),"all preview buttons on screen")
	_click(795,671)
	await _frame("allies_full")
	test(view._roster_side==0 and view._allies.size()==16, "expanded ally lineup")
	_click(1104,655)
	await _frame("allies_page_2")
	test(view._roster_offset==1,"roster second page")
	_click(1104,149)
	await _frame()
	_click(1209,670)
	await _frame("enemies_full")
	test(view._roster_side==1 and view._foes.size()==16, "expanded enemy lineup")
	_click(1104,149)
	await _frame()
	test(view._roster_side==-1 and view.index==Maps.CONTRACTS.size()-1, "dismiss without changing chapter")
	game.sound.music("off")
	game.sound.set_levels(0,0)
	await create_timer(0.25).timeout
	game.queue_free()
	await _frame()
	Maps.BOOK.maps.pop_back()
	test(Maps.CONTRACTS==["ford","watch","keep"], "restore original book")
	print("Configurable party: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
