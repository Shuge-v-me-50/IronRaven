extends SceneTree
## 真实营地与全局确认弹窗。仅用内存战役，可附加 -- --capture 导出到 .godot/showcase。

const Game := preload("res://scenes/main.tscn")
var game
var checks := 0
var errors: Array[String] = []
var captures := false


func _initialize() -> void:
	captures = "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors.append(label)


func _frame(label := "") -> void:
	await process_frame
	await process_frame
	await process_frame
	if not captures or label.is_empty():
		return
	await RenderingServer.frame_post_draw
	var directory := ProjectSettings.globalize_path("res://.godot/showcase")
	DirAccess.make_dir_recursive_absolute(directory)
	var result := root.get_texture().get_image().save_png(directory.path_join("forge_" + label + ".png"))
	_check(result == OK, "截图失败 " + label)


func _click(x: float, y: float) -> void:
	var event := InputEventMouseButton.new()
	event.position = Vector2(x, y)
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	var page = game.current if game.overlay.mode.is_empty() else game.overlay
	page._unhandled_input(event)


func _run() -> void:
	game = Game.instantiate()
	game.memory_only = true
	game.starting_page = "camp"
	root.add_child(game)
	game.sound.music("off")
	game.sound.set_levels(0, 0)
	var p = game.progress
	var page = game.current
	await _frame()
	_click(1111, 261)
	await _frame("poor")
	_click(1095, 316)
	_check(p.medals == 0 and game.overlay.mode == "", "铁徽不足时仍能申请锻造")
	_click(1111, 160)
	await _frame()
	p.finish_contract(0, true, 3)
	await _frame("camp")
	_click(1100, 330)
	await _frame("preview")
	_check(page._items[page._selected] == "wind_charm", "未优先选中战利品")
	_click(1095, 316)
	await _frame("confirm")
	_check(game.overlay.mode == "ask" and page.blocked, "未打开确认模态框")
	_check("速度 +2 → +3" in game.overlay.details.get("message", ""), "确认前未预告饰品变化")
	_check("剩余 1 枚" in game.overlay.details.get("message", ""), "确认前未预告花费")
	_click(688, 484)
	await _frame()
	_check(p.ranks.wind_charm == 0 and p.medals == 2 and not page.blocked, "取消后扣费或未解除遮罩")
	_click(1095, 316)
	await _frame()
	var action: Callable = game.overlay.details.confirm
	_click(880, 483)
	await _frame("success")
	_check(p.medals == 1 and p.ranks.wind_charm == 1, "确认后未强化")
	_check(p.owner_of("wind_charm") == "" and page._dialog == "gear", "锻造改变了装备归属")
	_check(page._ledger.preview("captain", "charm", "wind_charm").spd == 14, "锻造后预览未更新")
	action.call()
	_check(p.medals == 1 and p.ranks.wind_charm == 1, "过期确认可重复扣费")
	game.overlay.clear_notice()
	_click(1095, 316)
	await _frame()
	_check(game.overlay.mode == "" and p.medals == 1, "铁徽不足时可继续强化")
	_click(1021, 642)
	game.overlay.clear_notice()
	await _frame("equipped")
	_check(page._dialog == "" and p.resolve_unit({"unit": "captain"}).spd == 14, "锻造后穿戴错误")
	p.finish_contract(0, true, 3)
	_click(1100, 330)
	await _frame()
	_click(1095, 316)
	await _frame("worn")
	_check("艾德里" in game.overlay.details.get("message", ""), "穿戴时未提示持有者")
	_click(880, 483)
	game.overlay.clear_notice()
	await _frame("max")
	_check(p.ranks.wind_charm == 2 and p.medals == 0, "二阶确认错误")
	_check(p.resolve_unit({"unit": "captain"}).spd == 15, "已穿戴装备强化未生效")
	_click(1095, 316)
	_check(game.overlay.mode == "", "满阶后仍可继续")
	_click(1111, 160)
	await _frame()
	_click(146, 308)
	await _frame()
	_click(1100, 330)
	await _frame("transfer")
	_check(page._ledger.preview("ranger", "charm", "wind_charm").spd == 18, "转交预览忽略品阶")
	_click(1021, 642)
	await _frame()
	_click(880, 483)
	game.overlay.clear_notice()
	await _frame("ranger")
	_check(p.ranks.wind_charm == 2 and p.owner_of("wind_charm") == "ranger", "转交后未保留品阶")
	_check(p.resolve_unit({"unit": "ranger"}).spd == 18, "转交后锻造效果无效")
	game.queue_free()
	await create_timer(0.18).timeout
	print("FORGE_UI checks=%d failures=%d" % [checks, errors.size()])
	for message in errors:
		push_error(message)
	quit(0 if errors.is_empty() else 1)
