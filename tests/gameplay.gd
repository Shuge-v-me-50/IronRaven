extends SceneTree
## 通过 Viewport 注入鼠标与按键，覆盖实际场景路由、瞄准、试战回原稿和战役结算。
## 实例使用内存进度，所有工坊测试均不保存到玩家目录。-- --capture 输出屏外截图。
const Main = preload("res://scenes/main.tscn")
const Maps = preload("res://scripts/maps/map_library.gd")
const Flow = preload("res://scripts/combat/encounter.gd")
const Progress = preload("res://scripts/content/progress.gd")
var game
var failures := 0
var checks := 0
var capture := false
var folder := "res://.godot/showcase/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	if capture:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	game = Main.instantiate()
	game.memory_only = true
	root.add_child(game)
	await frame()
	for check in [basic_input, workshop_roundtrip, player_action, campaign, outcomes]:
		if await check.call() != true:
			verify(false, "interrupted " + str(check.get_method()))
			break
		if failures:
			break
	game.sound.music("off")
	game.sound.set_levels(0, 0)
	await create_timer(0.25).timeout
	game.queue_free()
	await process_frame
	await process_frame
	print("INTEGRATION  %d checks   %d failures" % [checks, failures])
	quit(1 if failures else 0)


func verify(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("%d. %s" % [checks, msg])


func frame(name := "") -> void:
	for i in 3:
		await process_frame
	if capture and name != "":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		verify(image.save_png(folder + name + ".png") == OK, name + " snapshot")


func click(x: float, y: float, button := MOUSE_BUTTON_LEFT) -> void:
	var move := InputEventMouseMotion.new()
	move.position = Vector2(x,y)
	move.global_position = move.position
	root.push_input(move, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = move.position
		event.global_position = move.position
		event.button_index = button
		event.pressed = pressed
		root.push_input(event, true)


func key(code: Key, ctrl := false) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		event.ctrl_pressed = ctrl
		root.push_input(event, true)


func cell(x: int, y: int) -> void:
	var point: Vector2 = game.current.board.point(Vector2i(x,y))
	click(point.x, point.y)


func advance(seconds: float) -> void:
	var u = game.current
	for i in ceili(seconds / 0.025):
		u.tick(0.025)


func basic_input() -> bool:
	verify(game.page_id == "home", "starting page")
	click(144,745)
	await frame("settings")
	verify(game.overlay.mode == "settings" and game.current.blocked, "settings overlay")
	click(730,235)
	verify(game.music_volume < 0.35, "settings slider")
	key(KEY_ESCAPE)
	await frame()
	verify(game.overlay.mode == "" and not game.current.blocked, "close overlay")
	key(KEY_F1)
	await frame()
	verify(game.overlay.mode == "guide", "manual")
	key(KEY_RIGHT)
	verify(game.overlay.details.tab == 1, "manual tabs")
	key(KEY_F1)
	await frame()
	click(256,438)
	await frame("camp")
	verify(game.page_id == "camp", "camp from menu")
	click(81,35)
	await frame()
	verify(game.page_id == "home", "back from camp")
	return true


func workshop_roundtrip() -> bool:
	click(265,507)
	await frame("workshop")
	verify(game.page_id == "workshop", "workshop from menu")
	if game.page_id != "workshop":
		return false
	var w = game.current
	var source: Dictionary = w.ed.data.duplicate(true)
	key(KEY_2)
	cell(1,2)
	await frame()
	verify(w.ed.dirty() and w.ed.data.rows[2][1] == "d", "paint in arena")
	key(KEY_Z, true)
	verify(w.ed.data == source, "undo edit")
	key(KEY_Y, true)
	verify(w.ed.dirty(), "redo edit")
	key(KEY_U)
	await frame()
	cell(1,5)
	await frame("position")
	verify(w.selected == Vector2i(1,5), "select spawn")
	var state: Dictionary = w.ed.data.duplicate(true)
	var session = w.ed
	key(KEY_F5)
	await frame("playtest")
	verify(game.page_id=="battle" and game.current.flow.test, "F5 route")
	if game.page_id != "battle":
		return false
	verify(game.current.context.session == session, "same draft")
	click(1349,607)
	await frame()
	verify(game.page_id=="workshop" and game.current.ed==session, "return to editor")
	verify(game.current.ed.data==state and game.current.selected==Vector2i(1,5), "preserve undo state and cursor")
	key(KEY_Z,true)
	verify(game.current.ed.data==source, "post-battle undo")
	game.current.playtest()
	await frame()
	key(KEY_A)
	await frame()
	var battle = game.current
	verify(battle.flow.autoplay, "autoplay on")
	advance(100)
	await frame("test_result")
	verify(battle.modal=="result" and not battle.flow.outcome.saved, "test result")
	verify(game.progress.cleared.is_empty() and game.progress.xp.ranger==0 and game.progress.medals == 0, "test economy unchanged")
	click(880,646)
	await frame()
	verify(game.page_id=="workshop" and game.current.ed==session, "return after victory")
	click(73,36)
	await frame()
	verify(game.page_id=="home", "exit workshop")
	return true


func player_action() -> bool:
	click(288,366)
	await frame("contracts")
	verify(game.page_id=="contracts", "contracts")
	click(170,334)
	await frame()
	click(210,737)
	await frame()
	verify(game.page_id=="contracts" and game.current.index==2, "locked contract")
	click(182,149)
	await frame()
	click(210,737)
	await frame("campaign_battle")
	if game.page_id!="battle":
		return false
	var b = game.current
	var sim = b.sim
	advance(0.12)
	verify(sim.active == "ranger_1", "fast ally acts first")
	key(KEY_V)
	await frame("topdown")
	verify(b.flat and b.motion.flat and b.board.pick(b.board.point(Vector2i(2,5)))==Vector2i(2,5), "top-down coordinates")
	cell(2,5)
	advance(0.05)
	verify(b.motion.kind=="move" and absf(b.motion.offsets.ranger_1.y)<=3.0, "top-down horizontal step")
	key(KEY_V)
	advance(0.35)
	verify(not b.flat and sim.units.ranger_1.pos==Vector2i(2,5), "perspective toggle during motion")
	key(KEY_Z)
	advance(0.32)
	await frame()
	cell(5,4)
	await frame("inspect")
	verify(b.inspect=="raider_3" and not b.threat.is_empty(), "inspect enemy")
	key(KEY_ESCAPE)
	await frame()
	verify(b.inspect=="", "dismiss inspect")
	cell(2,5)
	verify(b.flow.busy and sim.moved, "click to move")
	advance(0.40)
	await frame("moved")
	key(KEY_Z)
	advance(0.30)
	await frame()
	verify(not sim.moved and sim.units.ranger_1.pos==Vector2i(1,5), "undo movement")
	click(650,740)
	await frame()
	verify(b.skill=="sight" and b.targets.has(Vector2i(5,4)), "aim with button")
	key(KEY_TAB)
	verify(b._keyboard and b.cursor==Vector2i(5,4),"tab immediately selects target")
	var stationary := InputEventMouseMotion.new()
	stationary.position = Vector2(660,730)
	root.push_input(stationary,true)
	await frame("marked_preview")
	verify(b.preview.size()==1 and b.preview[0].id=="raider_3" and not b.preview[0].combo, "aim preview")
	if b.preview.is_empty():
		return false
	var delta_hp: int = b.preview[0].amount
	var before: int = sim.units.raider_3.hp
	cell(5,4)
	verify(b.flow.busy and sim.units.raider_3.hp==before-delta_hp, "preview equals damage")
	verify(sim.units.raider_3.statuses.has("mark"), "mark applied")
	advance(0.12)
	await frame("archery")
	key(KEY_ESCAPE)
	await frame("pause")
	var previous: float = b.motion.t
	advance(1.2)
	verify(b.modal=="pause" and is_equal_approx(b.motion.t, previous), "pause mid-action")
	key(KEY_ESCAPE)
	for tick in 180:
		advance(0.05)
		if b.flow.ready_for_human():
			break
	await frame()
	verify(sim.active=="captain_0" and b.flow.ready_for_human(), "enemy and next ally")
	verify(b.combos.has(Vector2i(5,5)) and b.combos[Vector2i(5,5)].key == "cleave", "shows a route to a real follow-up")
	await frame("combo_route")
	advance(0.16)
	cell(5,5)
	advance(0.52)
	await frame()
	verify(sim.units.captain_0.pos==Vector2i(5,5), "captain approaches marked foe")
	key(KEY_3)
	await frame()
	key(KEY_TAB)
	await frame("combo_preview")
	verify(not b.preview.is_empty() and b.preview[0].combo, "combo preview")
	if b.preview.is_empty():
		return false
	var enemy_time: int = sim.units.raider_3.time
	cell(5,4)
	verify(sim.units.raider_3.time==enemy_time+30, "combo delay")
	verify(not sim.units.raider_3.statuses.has("mark"), "combo consumes mark")
	advance(0.31)
	await frame("combo")
	advance(0.95)
	key(KEY_L)
	await frame("log")
	verify(b.modal=="log" and b.flow.journal.size()>=3 and b.flow.combo_count>0, "battle log")
	key(KEY_ESCAPE)
	await frame()
	click(1360,52)
	await frame()
	click(683,552)
	await frame("restart_confirm")
	verify(game.overlay.mode == "ask", "restart confirmation")
	click(863,480)
	await frame()
	verify(game.current.sim.turn==1 and game.current.flow.journal.is_empty(), "fresh encounter")
	return true


func campaign() -> bool:
	for i in 3:
		if i > 0:
			await frame()
			verify(game.page_id=="contracts" and game.current.index==i, "next contract")
			click(220,738)
			await frame()
		var b = game.current
		if game.page_id != "battle":
			return false
		verify(not b.flow.test and b.flow.index == i, "campaign level " + str(i))
		if i == 1:
			verify(b.sim.units.duelist_3.level == 2, "new recruit")
		click(1204,67)
		verify(b.flow.autoplay, "delegate to AI")
		advance(160)
		await frame("win_%d" % i)
		verify(b.sim.result == "win" and b.modal=="result", "complete contract " + str(i))
		verify(game.progress.cleared.size() == i+1 and game.progress.inventory.has(b.flow.data.reward), "unlock and reward")
		verify(game.progress.medals == 2*(i+1) and b.flow.outcome.medals==2, "first clear forge currency")
		var progress: Dictionary = game.progress.xp.duplicate(true)
		b.flow.settle()
		verify(progress==game.progress.xp, "pay out exactly once")
		click(894,632)
		await frame()
	verify(game.page_id=="home" and game.progress.unlocked==2, "all three cleared")
	return true


func outcomes() -> bool:
	var progress = Progress.new(game.db,"")
	var modified := Maps.builtin("ford")
	modified.limit = 1
	game.go("battle",{"map":modified, "test":true})
	await frame()
	advance(0.25)
	key(KEY_SPACE)
	advance(1.0)
	await frame("defeat")
	verify(game.current.modal == "result" and game.current.sim.result == "lose", "action limit defeat")
	var s := Flow.new()
	s.start({"map":modified},game.db,progress)
	s.wait_action()
	s.settle()
	verify(s.outcome.saved and progress.cleared.is_empty() and progress.levels.ranger==1,"loss progress")
	var auto := Flow.new()
	var d := Maps.empty(5,5)
	d.rows = ["..~..","..~..","..~..","..~..","..~.."]
	d.spawns = [{"id":"a","unit":"captain","side":0,"pos":Vector2i(0,0),"level":1,"leader":false},
		{"id":"b","unit":"raider","side":1,"pos":Vector2i(4,4),"level":1,"leader":false}]
	auto.start({"map":d, "test":true}, game.db, progress)
	auto.set_auto(true)
	for tick in 50:
		auto.step(3.0)
		auto.settle()
		if auto.stalemate:
			break
	verify(auto.stalemate and not auto.autoplay, "unreachable island auto stops")
	return true
