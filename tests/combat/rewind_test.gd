extends SceneTree
## 试战回溯的可重现性。验证我方决策点、移动后、胜负、死亡、状态、战报和容量上限。

const Catalog = preload("res://scripts/content/catalog.gd")
const Progress = preload("res://scripts/content/progress.gd")
const Maps = preload("res://scripts/maps/map_library.gd")
const Encounter = preload("res://scripts/combat/encounter.gd")
const Game = preload("res://scenes/main.tscn")
var checks := 0
var failures := 0
var db := Catalog.new()
var game


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(msg)


func snapshot(f) -> Dictionary:
	var sim = f.sim
	return {"units":sim.units, "actor":sim.active, "events":sim.events, "turn":sim.turn, "clock":sim.clock,
		"result":sim.result, "reason":sim.reason, "timeline":sim.timeline(8), "log":f.journal,
		"count":[f.combo_count,f.kills,f.ally_loss],"movement":sim.reachable()}.duplicate(true)


func fast_finish(f) -> void:
	f.set_auto(true)
	for step in 250:
		f.step(2.0)
		f.settle()
		if f.sim.result != "" or f.stalemate:
			break


func test_match(data: Dictionary) -> void:
	var progress := Progress.new(db,"")
	var inventory := progress._snapshot().duplicate(true)
	var f := Encounter.new()
	f.start({"map":data,"test":true,"rewind":true},db,progress)
	var start := snapshot(f)
	check(f.previous_turn() == -1 and not f.rewind_to(0),"no earlier action")
	var decisions := {}
	f.set_auto(true)
	for i in 200:
		if f.sim.result != "":
			break
		if not f.sim.moved and f.sim.units[f.actor].side == 0:
			decisions[f.sim.turn] = snapshot(f)
		f.step(1.0)
		check(f.busy and not f.rewind_to(1),"busy cannot branch")
		f.settle()
	var final := snapshot(f)
	check(f.sim.result != "" and not f.outcome.saved,"test completed "+data.id)
	var keys := decisions.keys()
	keys.reverse()
	for turn in keys.slice(0,4):
		check(f.rewind_to(turn), "restore " + str(turn))
		check(snapshot(f)==decisions[turn] and f.ready_for_human(),"state and event equality")
		check(f.outcome.is_empty() and not f.stalemate,"no stale settlement")
		for unit in f.sim.units.values():
			if unit.hp > 0:
				check(f.sim.unit_at(unit.pos) == unit.id,"occupied grid restored")
		fast_finish(f)
		check(snapshot(f)==final,"same result from same inputs " + str(turn))
	if decisions.size() <= Encounter.HISTORY_MAX and decisions.has(1):
		check(f.rewind_to(1) and snapshot(f)==start,"full return")
		check(f.previous_turn()==-1 and not f.can_rewind(2),"later states discarded")
		var pos: Vector2i = f.sim.units[f.actor].pos
		for dest in f.movement:
			if dest != pos:
				check(f.walk(dest),"move before branching")
				f.settle()
				check(f.previous_turn()==1 and f.rewind_to(1) and snapshot(f)==start,"restore start after move")
				break
		check(f.wait_action(),"choose a different branch")
		f.settle()
		check(f.journal.size()==1 and f.journal[0].skill=="待机","branch has new log")
	check(progress._snapshot()==inventory,"no campaign writes")
	f.start({"map":Maps.builtin("ford"),"index":0,"rewind":true},db,progress)
	check(not f.test and f.journal.is_empty() and f.outcome.is_empty() and f.kills==0,"restart controller")
	fast_finish(f)
	check(f.sim.result=="win" and f.previous_turn()==-1 and not f.rewind_to(1),"campaign cannot rewind")
	check(progress.cleared==[0] and progress.medals==2,"one reward")


func test_limit() -> void:
	var f := Encounter.new()
	var data := Maps.builtin("ford")
	f.start({"map":data,"test":true,"rewind":true},db,null)
	for i in 350:
		f.wait_action()
		f.settle()
	check(f._history.size()==Encounter.HISTORY_MAX,"bounded to 32")
	check(not f.can_rewind(1),"old snapshots evicted")
	var n: int = f.previous_turn()
	check(f.rewind_to(n) and f.sim.turn == n,"rewind after log truncation")
	check(f.journal.back().index==n-1 and f.journal.size()<=256,"bounded journal")


func frame(label: String = "") -> void:
	for i in 3:
		await process_frame
	if label != "" and "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot/showcase"))
		root.get_texture().get_image().save_png("res://.godot/showcase/" + label + ".png")


func click(x: int, y: int) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.pressed = down
		event.position = Vector2(x,y)
		event.button_index = MOUSE_BUTTON_LEFT
		root.push_input(event,true)


func test_ui() -> void:
	game = Game.instantiate()
	game.memory_only = true
	game.starting_page = "workshop"
	root.add_child(game)
	await frame()
	var draft = game.current.ed
	game.current.playtest()
	await frame()
	var b = game.current
	b._auto()
	for i in 1000:
		b.tick(0.1)
		if b.modal=="result":
			break
	await frame("trial_result")
	check(b.modal=="result" and b.flow.previous_turn()>0,"UI settled")
	click(970,145)
	await frame("trial_log")
	check(b.modal=="log","result history")
	click(1074,114)
	await frame()
	check(b.modal=="result","history close returns to result")
	var last: int = b.flow.previous_turn()
	click(455,149)
	await frame()
	check(b.modal=="" and b.sim==b.flow.sim and b.sim.turn==last and not b.flow.autoplay,"step back")
	b._log()
	await frame()
	for i in 7:
		var j: int = b.flow.journal.size()-1-i
		if j>=0 and b.flow.journal[j].side==0:
			var expected: int = b.flow.journal[j].index
			click(1060,193+i*68)
			await frame()
			check(b.sim.turn==expected and b.modal=="","select a turn")
			break
	var next: int = b.flow.previous_turn()
	var k := InputEventKey.new()
	k.keycode = KEY_Z
	k.pressed = true
	k.ctrl_pressed = true
	root.push_input(k,true)
	await frame("rewound")
	check(b.modal=="" and b.sim.turn==next,"hotkey")
	b._back()
	await frame()
	check(game.current.ed==draft and not draft.dirty(),"unmodified workshop")
	game.sound.music("off")
	game.sound.set_levels(0,0)
	await create_timer(0.2).timeout
	game.queue_free()
	await frame()


func run() -> void:
	for key in Maps.CONTRACTS:
		test_match(Maps.builtin(key))
	test_limit()
	await test_ui()
	print("Trial rewind: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
