extends SceneTree
## 每张教学模板都用手动解法和自动推演独立验证，并演练工坊入口。
const Main = preload("res://scenes/main.tscn")
const Catalog = preload("res://scripts/content/catalog.gd")
const Maps = preload("res://scripts/maps/map_library.gd")
const Trial = preload("res://scripts/combat/encounter.gd")
const Simulation = preload("res://scripts/ui/workshop/simulation.gd")
const Moves = preload("res://scripts/combat/combo_routes.gd")
var db := Catalog.new()
var checks := 0
var failures := 0
var game


func _initialize() -> void:
	run.call_deferred()


func verify(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(why)


func frame(label := "") -> void:
	for i in 3:
		await process_frame
	if "--capture" in OS.get_cmdline_user_args() and label != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot/showcase"))
		root.get_texture().get_image().save_png("res://.godot/showcase/"+label+".png")


func click(x: int, y: int) -> void:
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = Vector2(x,y)
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e,true)


func use_key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	root.push_input(e,true)
	e.pressed=false
	root.push_input(e,true)


func run() -> void:
	var drills := Maps.drills(db)
	verify(drills.size()>=3,"expected three starter drills")
	if drills.size()<3:
		quit(1)
		return
	for d in drills.slice(0,3):
		var t := Trial.new()
		t.start({"test":true,"map":d,"rewind":true},db,null)
		verify(t.error == "" and t.ready_for_human(),"starts on player")
		match d.id:
			"drill_01_mark":
				var aim := Vector2i(4,2)
				verify(t.use("sight",aim),"mark")
				t.settle()
				var step := Vector2i(4,3)
				verify(Moves.find(t.sim,t.movement,db.skills).has(step),"combo approach")
				verify(t.walk(step),"approach")
				t.settle()
				verify(t.use("cleave",aim),"cleave")
				t.settle()
			"drill_02_shove":
				verify(t.use("bash",Vector2i(3,3)),"bash")
				t.settle()
				verify(t.sim.unit_at(Vector2i(4,3))=="raider_2","push")
				verify(t.use("pierce",Vector2i(4,3)),"pierce")
				t.settle()
			"drill_03_sprint":
				verify(t.sim.effective(t.actor,"spd")==19,"speed build")
				verify(t.walk(d.target),"reach flag")
				t.settle()
				verify(t.wait_action(),"secure")
				t.settle()
				var off: Dictionary = d.duplicate(true)
				off.spawns[0].ranks.erase("wind_charm")
				var slow := Trial.new()
				slow.start({"test":true,"map":off},db,null)
				verify(slow.actor=="bowman_1","unequipped reverses order")
				slow.set_auto(true)
				for i in 2:
					slow.step(1)
					slow.settle()
				verify(slow.sim.result=="lose","limit matters")
		verify(t.sim.result=="win" and t.sim.turn==d.limit and not t.outcome.saved,d.id+" solution")
		var simulation := Simulation.new(d,db)
		for i in 100:
			if simulation.status!="running":
				break
			simulation.advance()
			await process_frame
		simulation.collect(true)
		print("%s manual %s, automatic %s / %d actions" % [d.id,t.sim.result,simulation.status,simulation.actions])
		verify(simulation.status=="win" and simulation.actions==d.limit, d.id+" automatic")
	game = Main.instantiate()
	game.memory_only = true
	game.starting_page = "workshop"
	root.add_child(game)
	await frame()
	var w = game.current
	w.doc.library.directory = "user://tests/drill_menu_"+str(OS.get_process_id())
	click(143,113)
	await frame()
	click(710,189)
	await frame("drills")
	verify(w.sheet.drills and w.sheet.entries.size()>=3,"drills menu")
	click(515,262)
	await frame()
	verify(w.ed.data.id!="drill_01_mark" and w.ed.data.name=="两步破阵","practice clone")
	use_key(KEY_F6)
	for i in 60:
		await process_frame
		if w.sheet.simulation != null and w.sheet.simulation.status!="running":
			break
	await frame("drill_simulation")
	verify(w.sheet.simulation != null and w.sheet.simulation.status=="win","run from editor")
	use_key(KEY_F5)
	await frame("practice")
	verify(game.page_id=="battle" and game.current.flow.test,"test start")
	game.current._back()
	await frame()
	w=game.current
	w.doc.library.directory = "user://tests/drill_menu_"+str(OS.get_process_id())
	click(143,113)
	await frame()
	click(816,192)
	await frame("original_map")
	verify(w.ed.data.name=="石岸驿道" and w.ed.data.spawns.size()==6,"source map from workshop")
	game.sound.music("off")
	game.sound.set_levels(0,0)
	await create_timer(0.18).timeout
	game.queue_free()
	await frame()
	print("Drills: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
