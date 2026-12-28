extends SceneTree
## 使用独立内存进度。可在屏幕外以 -- --capture 保存页面预览。

const Catalog := preload("res://scripts/content/catalog.gd")
const Progress := preload("res://scripts/content/progress.gd")
const Camp := preload("res://scripts/ui/camp.gd")

class Host:
	extends RefCounted

	var db := Catalog.new()
	var progress := Progress.new(db, "")
	var sound = null
	var muted := false
	var requested := ""
	var requested_info := {}
	var confirmation := Callable()
	var prompt := ""
	var notice := ""

	func go(scene: String, info: Dictionary = {}) -> void:
		requested = scene
		requested_info = info

	func toast(message: String, _bad := false) -> void:
		notice = message

	func ask(_title: String, body: String, _action: String, accept: Callable) -> void:
		prompt = body
		confirmation = accept

	func toggle_mute() -> void:
		muted = not muted

	func settings() -> void:
		pass


var host := Host.new()
var page := Camp.new()
var failures: Array[String] = []
var checks := 0
var capture := false


func _initialize() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	_run.call_deferred()


func _check(condition: bool, why: String) -> void:
	checks += 1
	if not condition:
		failures.append(why)


func _frame(label: String = "") -> void:
	await process_frame
	await process_frame
	if capture and not label.is_empty():
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot/showcase"))
		_check(frame.save_png("res://.godot/showcase/camp_" + label + ".png") == OK, "预览保存失败")


func _click(x: int, y: int) -> void:
	var event := InputEventMouseButton.new()
	event.position = Vector2(x, y)
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	page._unhandled_input(event)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	page._unhandled_input(event)


func _run() -> void:
	root.add_child(page)
	page.setup(host)
	page.tick(1.0)
	var p := host.progress
	await _frame("roster")
	_check(page._hero == "captain" and p.roster.size() == 3, "初始角色")
	_click(145, 495)
	_check(page._hero == "captain", "误选尚未加入的佣兵")
	_key(KEY_2)
	_check(page._hero == "ranger", "数字键切换")
	_key(KEY_LEFT)
	_check(page._hero == "captain", "方向键切换")
	_click(1111, 207)
	await _frame("restricted")
	_check(page._dialog == "gear" and page._slot == "weapon", "武器栏不能打开")
	_check(page._items.has("yew_bow") and page._items.has("raven_blade"), "缺少职业限制或奖励来源")
	_key(KEY_ENTER)
	_check(p.equipped("captain", "weapon") == "", "错误穿戴了受限武器")
	_key(KEY_RIGHT)
	_key(KEY_DOWN)
	await _frame("remove")
	_key(KEY_ENTER)
	_check(p.owner_of("oak_shield") == "" and page._dialog == "", "卸装操作")
	await _frame()
	_click(1099, 259)
	await _frame()
	_click(1021, 642)
	_check(p.owner_of("oak_shield") == "captain", "无法重新装备")
	await _frame()
	_click(1102, 331)
	await _frame("locked")
	_key(KEY_ENTER)
	_check(p.equipped("captain", "charm") == "", "未获得饰品可用")
	_click(41, 302)
	_check(page._hero == "captain" and page._dialog == "", "点击弹窗外误穿透至名册")
	_key(KEY_ESCAPE)
	_check(host.requested == "home", "首页来源返回失败")
	p.finish_contract(0, true, 3)
	p.finish_contract(1, true, 4)
	p.finish_contract(2, true, 3)
	p.equip("ranger", "wind_charm")
	p.equip("duelist", "iron_mail")
	page.enter({"from": "contracts", "index": 2, "unit": "duelist"})
	page.tick(1.0)
	await _frame("duelist")
	_check(page._hero == "duelist", "传入角色未选中")
	_click(149, 227)
	await _frame()
	_click(1083, 260)
	await _frame("transfer")
	var prior := p.loadouts.duplicate(true)
	_check(page._items[page._selected] == "iron_mail", "未优先选中可转交装备")
	_check(page._ledger.preview("captain", "armor", "iron_mail").def == 5, "替换护甲预览")
	_check(p.loadouts == prior, "预览污染进度")
	_click(1011, 639)
	_check(host.confirmation.is_valid() and "萨恩" in host.prompt, "转交缺少持有者确认")
	host.confirmation = Callable()
	_check(p.loadouts == prior, "转交取消后改变进度")
	_key(KEY_ENTER)
	if host.confirmation.is_valid():
		host.confirmation.call()
	_check(p.equipped("captain", "armor") == "iron_mail" and p.owner_of("oak_shield") == "",
		"转交未替换旧物")
	_check(p.equipped("duelist", "armor") == "", "转交未从原持有者卸下")
	await _frame()
	_click(1066, 650)
	await _frame("combo")
	_check(page._dialog == "skill" and page._ability == "cleave", "重斩详情未打开")
	_check(page._ledger.partners(host.db.skills.cleave, "captain").size() == 2, "缺少猎手或祭司连招")
	_click(519, 507)
	await _frame()
	_check(page._hero == "ranger" and page._ability == "sight", "无法跳到点射详情")
	_click(550, 506)
	await _frame()
	_check(page._hero == "captain" and page._ability == "cleave", "连招搭档无法跳回重斩")
	_key(KEY_RIGHT)
	await _frame("guard")
	_check(page._ability == "brace", "战技翻页失败")
	_key(KEY_ESCAPE)
	var saved_loadouts := p.loadouts.duplicate(true)
	for id in p.roster:
		page._switch(id)
		page.tick(1.0)
		for key in ["weapon", "armor", "charm"]:
			page._open_slot(key)
			for i in page._items.size():
				page._choose(i)
				if page._items[i] == "" or host.db.can_equip(id, page._items[i]):
					var preview := page._ledger.preview(id, key, page._items[i])
					_check(preview.level == p.levels[id], id + " 预览等级不一致")
					_check(preview.gear.count(page._items[i]) == (0 if page._items[i] == "" else 1),
						id + " 预览装备不一致")
				await _frame()
		for id_skill in host.db.jobs[host.db.units[id].job].skills:
			page._show_skill(id_skill)
			await _frame()
		page._dismiss()
	_check(saved_loadouts == p.loadouts, "浏览各个装备预览后进度发生变化")
	p.finish_contract(2, false, 900)
	page._switch("cleric")
	page.tick(1.0)
	await _frame("max")
	_click(67, 38)
	_check(host.requested == "contracts" and host.requested_info.get("index") == 2,
		"委托来源返回或索引丢失")
	print("CAMP checks=%d failures=%d" % [checks, failures.size()])
	for why in failures:
		push_error(why)
	page.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
