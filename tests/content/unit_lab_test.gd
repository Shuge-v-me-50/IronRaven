extends SceneTree
## 独立场景测试。无需主界面、自动加载、插件或战役进度。

const LabScene := preload("res://scenes/authoring/unit_lab.tscn")
const Lab := preload("res://scripts/authoring/unit_lab.gd")
const Catalog := preload("res://scripts/content/catalog.gd")
const Progress := preload("res://scripts/content/progress.gd")

var db := Catalog.new()
var lab: Lab
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, problem: String) -> void:
	checks += 1
	if not ok:
		failures.append(problem)


func _frame(name: String = "") -> void:
	await process_frame
	await process_frame
	if not name.is_empty() and "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot/showcase"))
		var path := "res://.godot/showcase/lab_%s_%dx%d.png" % [name, image.get_width(), image.get_height()]
		_check(image.save_png(path) == OK, "截图失败 " + path)


func _click(x: int, y: int) -> void:
	var event := InputEventMouseButton.new()
	event.position = Vector2(x, y)
	event.pressed = true
	event.button_index = MOUSE_BUTTON_LEFT
	lab._gui_input(event)


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	lab._unhandled_key_input(event)


func _hover(x: int, y: int) -> void:
	var event := InputEventMouseMotion.new()
	event.position = Vector2(x, y)
	lab._gui_input(event)


func _run() -> void:
	var script: Script = Lab
	for file: Script in [script, script.get_base_script(), Lab.Model, Catalog, Lab.UnitData, Lab.GearData]:
		_check(file.is_tool(), file.resource_path + " 缺少 @tool")
	lab = LabScene.instantiate()
	root.add_child(lab)
	await _frame("initial")
	_check(lab.preview.get("error") == "" and lab.preview.get("state", {}).get("unit") == "captain",
		"场景默认角色错误")
	var exposed := []
	for prop in lab.get_property_list():
		if prop.usage & PROPERTY_USAGE_EDITOR:
			exposed.append(prop.name)
		if prop.name == "刷新配置":
			_check(prop.hint == PROPERTY_HINT_TOOL_BUTTON, "刷新操作未注册为编辑器按钮")
		if prop.name == "试穿品阶":
			_check(prop.type == TYPE_INT and prop.hint == PROPERTY_HINT_ENUM and prop.hint_string == "+0,+1,+2",
				"检查器的品阶菜单未正确注册")
		if prop.name in ["角色模板", "试穿装备"]:
			_check(prop.hint == PROPERTY_HINT_RESOURCE_TYPE and prop.hint_string == "Resource",
				"无法拖入 .tres " + prop.name + " hint=" + prop.hint_string)
	for field in ["角色模板", "预览等级", "试穿装备", "试穿品阶", "保留其他默认装备", "刷新配置",
			"生命加成", "攻击加成", "防御加成", "速度加成", "移动加成"]:
		_check(field in exposed, "检查器未显示 " + field)
	var original: Dictionary = lab.角色模板.to_dict()
	lab.试穿品阶 = 99
	await _frame()
	_check(lab.试穿品阶 == Progress.MAX_RANK and lab.preview.rank == 0 and lab.preview.state == lab.preview.before,
		"无试穿件时品阶影响了默认装备")
	lab.试穿品阶 = -1
	_check(lab.试穿品阶 == 0, "品阶下限未生效")
	_click(1351, 127)
	_click(1140, 228)
	await _frame()
	_check(lab.preview.state.level == 2 and lab.preview.state.hp == 41, "运行预览等级与生命未更新")
	_click(343, 531)
	await _frame()
	_check(lab.preview.state.gear.is_empty(), "未取消默认装备")
	_click(387, 586)
	await _frame()
	_check(lab.preview.state.gear.size() == 1, "未试穿单件")
	_click(365, 620)
	await _frame()
	_check(lab.试穿品阶 == 2 and lab.preview.rank == 2, "点击品阶按钮无效")
	_click(1061, 38)
	await _frame()
	_check(lab.试穿品阶 == 0 and lab.preview.state == db.resolve_unit({"unit": "captain"}), "还原参数不完整")
	lab.预览等级 = 7
	lab.攻击加成 = -1
	lab.速度加成 = 3
	lab.试穿装备 = lab._model.gear_for("iron_mail")
	await _frame("armor")
	_check(lab.preview.state.gear == ["iron_mail"] and lab.preview.state.def == 5, "同部位叠加")
	_check(lab.preview.skills[1].chain.skill == "贯穿箭" and lab.preview.skills[2].chain.skill == "点射",
		"连招伙伴查询错误")
	_check(lab.preview.skills[2].chain.delay == 30, "重斩未显示连招延后")
	var armor: Dictionary = lab.试穿装备.to_dict()
	_key(KEY_1)
	await _frame()
	_check(lab.preview.rank == 1 and lab.preview.state.hp == 62, "数字键 1 未模拟一阶护甲")
	_key(KEY_KP_2)
	await _frame("forged")
	_check(lab.preview.before.hp == 60 and lab.preview.state.hp == 64 and lab.preview.state.max_hp == 64,
		"二阶护甲生命或换装前数值错误")
	_check(lab.preview.rows[0].forge == 4 and lab.preview.rows[0].delta == 4 and
		lab.preview.rows[2].equipment == 2 and lab.preview.rows[2].delta == 1, "装备、锻造、换装差值未分离")
	_check(lab.preview.items.armor.stats.hp == 4 and lab.preview.items.armor.stats.def == 2 and
		lab.试穿装备.to_dict() == armor and lab._model.db.gear.iron_mail == armor, "单件预览改写了装备配置")
	_hover(243, 710)
	await _frame("breakdown")
	_check(lab._tooltip.contains("锁子甲 +2") and lab._tooltip.contains("每阶   生命 +2"),
		"单件提示中缺少实际品阶和每阶加成")
	_hover(-1, -1)
	_key(KEY_R)
	await _frame()
	_check(lab.preview.rank == 2 and lab.preview.state.hp == 64, "刷新丢失品阶或重复计算锻造")
	lab.试穿装备 = lab._model.gear_for("wind_charm")
	_key(KEY_0)
	await _frame()
	_check(lab.preview.state.gear.size() == 2 and lab.preview.state.spd == 16, "不同部位未保留默认装备")
	lab.保留其他默认装备 = false
	await _frame()
	_check(lab.preview.state.def == 3 and lab.preview.state.gear == ["wind_charm"], "单件模式错误")
	_key(KEY_2)
	await _frame("charm")
	_check(lab.preview.state.spd == 18 and lab.preview.rows[3].delta == 4 and lab.preview.rows[2].delta == -1,
		"单件模式没有对照同级默认装备")
	lab.保留其他默认装备 = true
	lab.试穿装备 = lab._model.gear_for("yew_bow")
	await _frame("restricted")
	_check(lab.preview.state.gear == ["oak_shield"] and not lab.preview.warning.is_empty(), "职业限制无效")
	_check(lab.preview.rank == 0 and lab.preview.state == lab.preview.before and
		not lab._get_configuration_warnings().is_empty(), "不兼容的试穿件泄漏了品阶或未显示警告")
	lab.角色模板 = lab._model.unit_for("ranger")
	await _frame("ranger")
	_check(lab.preview.state.gear == ["yew_bow"] and lab.preview.warning.is_empty(), "换人后未更新职业限制")
	_check(lab.preview.items.weapon.rank == 2 and lab.preview.state.atk == 15 and lab.preview.rows[1].delta == 2,
		"升级原有武器的试穿品阶不正确")
	var packed := PackedScene.new()
	_check(packed.pack(lab) == OK, "无法在内存中打包预览场景")
	var copy: Lab = packed.instantiate()
	_check(copy.角色模板 == lab.角色模板 and copy.预览等级 == 7 and copy.试穿装备 == lab.试穿装备 and copy.试穿品阶 == 2,
		"场景预览参数未保留")
	copy.free()
	lab.试穿装备 = lab.角色模板
	await _frame()
	_check(not lab.preview.warning.is_empty() and lab.preview.state.unit == "ranger", "拖错试穿资源未提示")
	lab.试穿装备 = lab._model.gear_for("yew_bow")
	lab.角色模板 = lab.试穿装备
	await _frame()
	_check(not lab.preview.error.is_empty() and not lab.preview.has("state"), "拖错角色资源未提示")
	lab.角色模板 = null
	await _frame()
	_check(not lab.preview.error.is_empty() and not lab.preview.has("state"), "模板缺失时残留旧数据")
	_click(1302, 39)
	await _frame()
	_check(lab.preview.state.unit == "captain", "空模板无法恢复选择")
	_check(lab.角色模板.to_dict() == original, "预览改写了角色配置")
	lab.刷新配置.call()
	_check(lab.preview.state.gear == ["oak_shield"], "重新读取后未保留当前预览设置")
	_compare_all()
	_check_errors()
	_key(KEY_HOME)
	lab.角色模板 = lab._model.unit_for("baron")
	lab.预览等级 = 20
	lab.防御加成 = -99
	lab.移动加成 = -99
	await _frame("baron")
	_check(lab.preview.state.def == 0 and lab.preview.state.mov == 1, "最低属性限制未生效")
	_check(lab.preview.rows[2].clamped and lab.preview.rows[4].clamped and lab.试穿品阶 == 0, "未提示下限或复位品阶")
	_check_custom_unit()
	_check(Catalog.new().validate().is_empty(), "调校后内容仓库出现错误")
	print("UNIT_LAB units=%d gear=%d checks=%d failures=%d" % [
		db.units.size(), db.gear.size(), checks, failures.size(),
	])
	for error in failures:
		push_error(error)
	lab.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


func _compare_all() -> void:
	var bonus := {"hp": -1, "atk": 3, "def": -2, "spd": 1, "mov": -1}
	var progress := Progress.new(db, "")
	for id in db.units:
		var template: Resource = lab._model.unit_for(id)
		var original: Dictionary = template.to_dict()
		# 让所有角色都以已入队的身份试算，不借用正式进度。
		progress.roster = [id]
		for level in [1, 6, 20]:
			progress.levels[id] = level
			var before := db.resolve_unit({"unit": id, "level": level, "bonus": bonus})
			for item in [""] + db.gear.keys():
				var sample := lab._model.gear_for(item)
				var accepted := sample != null and db.can_equip(id, item)
				for keep in [true, false]:
					var retained: Array = template.gear.duplicate() if keep else []
					if accepted:
						for old in template.gear:
							if db.gear[old].slot == db.gear[item].slot:
								retained.erase(old)
						retained.push_front(item)
					progress.loadouts[id] = retained
					for rank in range(Progress.MAX_RANK + 1):
						progress.ranks = {item: rank} if accepted else {}
						var preview := lab._model.preview(template, level, sample, keep, bonus, rank)
						var battle := progress.resolve_unit({"unit": id, "bonus": bonus})
						var camp := lab._model.preview(template, level, sample, keep, {}, rank)
						var label := "%s %s +%d %d 级 保留=%s" % [id, item, rank, level, keep]
						_check(preview.state == battle and preview.before == before, label + " 战斗或基准不符")
						_check(camp.state == progress.preview_loadout(id, retained), label + " 营地不符")
						for piece in preview.items.values():
							_check(piece.stats == progress.gear_stats(piece.id), label + " 单件数值不符")
						for row in preview.rows:
							var expected: int = db.gear[item].forge[row.id] * rank if accepted else 0
							var sum: int = row.base + row.growth + row.personal + row.equipment + row.forge + row.extra
							_check(row.forge == expected and maxi(0 if row.id == "def" else 1, sum) == battle[row.id]
								and row.before == before[row.id] and row.delta == battle[row.id] - before[row.id],
								label + " 分项求和错误 " + row.id)
		_check(original == template.to_dict(), id + " 配置在预览时发生改变")


func _check_errors() -> void:
	var model := Lab.Model.new()
	model.refresh()
	var captain := model.unit_for("captain")
	var mail := model.gear_for("iron_mail")
	var test := model.preview(captain.duplicate(), 1, null, true, {})
	_check(test.error.contains("ID") and not test.has("state"), "同 ID 角色错误地借用了已有模板")
	test = model.preview(captain, 1, mail.duplicate(), true, {}, 2)
	_check(test.warning.contains("ID") and test.state == test.before, "同 ID 试穿件借用了已有装备")
	test = model.preview(captain, 1, Lab.GearData.new(), false, {}, 2)
	_check(not test.warning.is_empty() and test.state.gear.is_empty(), "未收录的装备进入单件预览")

	# 仅修改仓库的局部快照，覆盖自建装备、职业和强负加成。
	var local: Catalog = model.db
	local.gear.iron_mail.forge = {"hp": 1, "atk": 2, "def": 3, "spd": 4, "mov": 5}
	var bonus := {"hp": -38, "atk": -99, "def": -10, "spd": -12, "mov": -12}
	var original := bonus.duplicate()
	test = model.preview(captain, 1, mail, true, bonus, 9)
	_check(test.rank == 2 and test.state.hp == 1 and test.state.atk == 1 and test.state.def == 1 and
		test.state.spd == 7 and test.state.mov == 2, "五项锻造或下限应用顺序错误")
	_check(test.rows[0].delta == 0 and test.rows[2].delta == 1 and test.rows[4].delta == 1 and
		bonus == original, "差值未按下限后的结果比较，或关卡配置被修改")
	local.gear.iron_mail.forge = {"hp": 0, "atk": 0, "def": 0, "spd": 0, "mov": 0}
	test = model.preview(captain, 1, mail, true, {}, 2)
	_check(not test.forgeable and test.rank == 0 and test.items.armor.rank == 0 and
		test.state.def == 5 and not test.warning.is_empty(), "无锻造属性的护甲未退回 +0")
	local.gear.iron_mail.slot = "wrong"
	test = model.preview(captain, 1, mail, true, {}, 2)
	_check(test.warning.contains("部位") and test.state == test.before, "错误部位产生了不可见加成")
	local.gear.iron_mail.slot = "armor"
	local.units.captain.gear.append("iron_mail")
	model.issues = local.validate()
	test = model.preview(captain, 1, null, true, {})
	_check(test.warning.contains("重复") and test.state.gear == ["oak_shield"], "重复槽位没有提示或错误叠加")
	local.jobs.captain.skills[0] = "unknown"
	test = model.preview(captain, 1, null, true, {})
	_check(test.warning.contains("unknown") and test.skills.size() == 3, "未知技能中断了剩余技能预览")
	local.units.captain.job = "missing_job"
	test = model.preview(captain, 1, null, true, {})
	_check(test.error.contains("missing_job") and not test.has("state"), "缺少职业时仍显示上一角色")


func _check_custom_unit() -> void:
	var model := Lab.Model.new()
	model.refresh()
	var unit := Lab.UnitData.new()
	unit.id = "scout"
	unit.name = "斥候"
	unit.art = "ranger"
	unit.job = "pathfinder"
	unit.gear = ["oak_shield"]
	var job: Dictionary = model.db.jobs.ranger.duplicate(true)
	job.id = unit.job
	job.name = "寻路者"
	var item := Lab.GearData.new()
	item.id = "scout_boots"
	item.name = "猎靴"
	item.jobs = [unit.job]
	item.slot = "charm"
	item.spd = -1
	item.forge_mov = 1
	model.db.units[unit.id] = unit.to_dict()
	model.db.jobs[job.id] = job
	model.db.gear[item.id] = item.to_dict()
	var test := model.preview(unit, 4, item, true, {}, 2)
	_check(test.state.art == "ranger" and test.state.job == "pathfinder" and test.skills.size() == 4,
		"自建角色无法复用立绘或新职业")
	_check(test.state.gear.size() == 2 and test.rows[3].delta == -1 and test.rows[4].delta == 2,
		"自定义负属性装备与锻造计算错误")
	test = model.preview(model.unit_for("ranger"), 4, item, true, {}, 2)
	_check(test.warning.contains("职业") and test.state == test.before, "复用立绘错误地绕过了职业限制")
