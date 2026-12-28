extends SceneTree
## 使用 Godot Movie Maker 录制可重复的试玩流程，以视口输入操作真实场景。
## 通过 --write-movie 和 --fixed-fps 30 运行。战役全程在内存，工坊只操作副本。

const Main = preload("res://scenes/main.tscn")
const FPS := 30.0
var game
var mouse
var frames := 0
var is_down := false
var pos := Vector2(470,385)


class DemoPointer:
	extends Control
	var cursor := Vector2(-10,-10)
	var pulse := 0.0
	var visible_pointer := true

	func _process(delta: float) -> void:
		pulse = maxf(0.0,pulse-delta*2.4)
		queue_redraw()

	func _draw() -> void:
		if not visible_pointer:
			return
		if pulse>0:
			draw_arc(cursor, 7+(1-pulse)*25,0,TAU,40,Color(1.0,0.81,0.42,pulse),2.4,true)
		var p := cursor.round()
		var path := PackedVector2Array([p, p+Vector2(7,27), p+Vector2(12,16), p+Vector2(23,12), p])
		draw_colored_polygon(path.slice(0,4),Color("fff5cb"))
		draw_polyline(path,Color("182329"),2.5,true)
		draw_line(p+Vector2(4,5),p+Vector2(8,18),Color("d59d4f"),2)


func _initialize() -> void:
	call_deferred("_demo")


func _delay(duration: float) -> void:
	for i in maxi(1, roundi(duration*FPS)):
		await process_frame
		frames += 1


func _move(destination: Vector2, duration := 0.47) -> void:
	var start := pos
	var n := maxi(1, roundi(duration*FPS))
	mouse.visible_pointer = true
	for i in n:
		var motion := InputEventMouseMotion.new()
		motion.position = start.lerp(destination, smoothstep(0.0,1.0,float(i+1)/n))
		motion.global_position = motion.position
		motion.relative = motion.position-pos
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT if is_down else 0
		pos = motion.position
		mouse.cursor = pos
		root.push_input(motion,true)
		await process_frame
		frames += 1


func _press(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.pressed = down
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	is_down = down
	if down:
		mouse.pulse = 1.0
	root.push_input(e,true)


func _click(x: float, y: float, dwell := 0.13, travel := 0.50) -> void:
	await _move(Vector2(x,y), travel)
	await _delay(dwell)
	_press(true)
	await _delay(0.08)
	_press(false)
	await _delay(0.16)


func _tile(x: int, y: int, dwell := 0.22) -> void:
	var at: Vector2 = game.current.board.point(Vector2i(x,y))
	await _click(at.x,at.y,dwell)


func _key(code: Key, ctrl := false) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.pressed = down
		e.keycode = code
		e.ctrl_pressed = ctrl
		root.push_input(e,true)


func _expect(test: bool, name: String) -> void:
	print("DEMO %.2fs  %s" % [frames/FPS, name])
	if not test:
		push_error("Recording aborted: "+name)
		quit(1)


func _demo() -> void:
	game = Main.instantiate()
	game.memory_only = true
	root.add_child(game)
	mouse = DemoPointer.new()
	mouse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse.visible_pointer = false
	root.add_child(mouse)
	mouse.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _delay(1.95)
	await _click(309,364)
	_expect(game.page_id=="contracts","contract")
	await _delay(1.13)
	await _click(228,733)
	_expect(game.page_id=="battle","battle")
	await _delay(1.0)
	await _click(672,740,0.35)
	await _tile(5,4,0.95)
	_expect(game.current.flow.busy, "point shot")
	await _move(Vector2(925,574),0.46)
	for i in 200:
		if game.current.flow.ready_for_human():
			break
		await _delay(0.033)
	_expect(game.current.flow.actor == "captain_0", "captain")
	await _tile(5,5,0.46)
	await _delay(0.42)
	await _click(851,741,0.26)
	await _tile(5,4,1.05)
	_expect(game.current.flow.combo_count==1, "combo")
	await _delay(0.43)
	await _move(Vector2(1046,562))
	await _delay(0.65)
	await _click(1203,67,0.10)
	_key(KEY_F)
	_key(KEY_F)
	await _move(Vector2(1082,534),0.4)
	mouse.visible_pointer = false
	for i in 960:
		if game.current.modal=="result":
			break
		await _delay(0.033)
	_expect(game.current.sim.result=="win","victory")
	await _delay(1.55)
	await _click(685,635)
	_expect(game.page_id=="camp","camp")
	await _delay(0.76)
	await _click(1184,320)
	await _delay(0.72)
	await _click(1095,316)
	_expect(game.overlay.mode=="ask","forge")
	await _delay(0.68)
	await _click(880,483)
	_expect(game.progress.ranks.get("wind_charm",0)==1, "upgraded")
	await _delay(0.5)
	await _click(1057,640)
	_expect(game.progress.equipped("captain","charm")=="wind_charm","equipped")
	await _delay(0.6)
	if game.current._dialog != "":
		_key(KEY_ESCAPE)
		await _delay(0.24)
	await _click(1080,641)
	await _delay(1.0)
	await _click(522,509)
	await _delay(0.89)
	_key(KEY_ESCAPE)
	await _delay(0.36)
	await _click(66,36)
	_expect(game.page_id=="contracts","return")
	await _delay(0.59)
	await _click(1339,121,0.15,0.85)
	_expect(game.page_id=="workshop","editor")
	await _delay(0.62)
	await _click(1104,441)
	await _move(game.current.board.point(Vector2i(1,4)), 0.56)
	_press(true)
	await _move(game.current.board.point(Vector2i(3,4)), 0.56)
	_press(false)
	await _delay(0.5)
	await _click(648,114,0.2)
	await _click(1231,186)
	await _delay(0.52)
	await _tile(2,3)
	_expect(game.current.selected==Vector2i(2,3), "unit inspector")
	await _click(1283,324)
	await _move(Vector2(955,511),0.42)
	await _delay(0.76)
	await _click(1170,324)
	await _delay(0.72)
	# 单位品阶、关卡推演和试战回溯只使用本次演示的副本。
	await _click(1381,698,0.25)
	_expect(game.current.ed.spawn_at(Vector2i(2,3)).get("ranks",{}).get("twin_knives",0)==2, "trial rank")
	await _delay(0.47)
	await _click(1184,110)
	await _delay(1.05)
	await _click(772,576)
	await _move(Vector2(975,574))
	for i in 180:
		if game.current.sheet.mode=="simulation" and game.current.sheet.simulation.status!="running":
			break
		await _delay(0.033)
	_expect(game.current.sheet.mode=="simulation" and game.current.sheet.simulation.status!="running","simulation")
	await _delay(1.36)
	await _click(993,656)
	_expect(game.page_id=="battle" and game.current.flow.test,"playtest")
	await _delay(0.87)
	await _click(295,611)
	_expect(game.current.flat,"top view")
	await _delay(0.86)
	await _click(295,611)
	await _delay(0.49)
	await _click(1262,759)
	for i in 200:
		if game.current.flow.ready_for_human() and game.current.flow.actor!="duelist_3":
			break
		await _delay(0.033)
	await _delay(0.42)
	await _click(1276,66)
	await _delay(1.13)
	await _click(1077,198)
	_expect(game.current.sim.turn==1 and game.current.modal=="","rewind")
	await _delay(1.10)
	await _click(1367,607)
	_expect(game.page_id=="workshop" and game.current.ed.spawn_at(Vector2i(2,3)).get("ranks",{}).get("twin_knives",0)==2,"editor return")
	mouse.visible_pointer = false
	await _delay(1.40)
	game.sound.music("off")
	await _delay(0.72)
	game.sound.set_levels(0,0)
	await _delay(0.20)
	_expect(true,"end")
	quit()
