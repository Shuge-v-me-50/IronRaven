extends SceneTree

const Catalog := preload("res://scripts/content/catalog.gd")
const Progress := preload("res://scripts/content/progress.gd")
var failures: Array[String] = []
var path := "user://tests/content/progress_%s_%s.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func check(condition: bool, why: String) -> void:
	if not condition:
		failures.append(why)


func _init() -> void:
	var db := Catalog.new()
	_test_progress(db)
	_test_recovery(db)
	_test_invalid_data(db)
	_test_write_failure(db)
	for suffix in ["", ".tmp", ".bak"]:
		var file_path: String = path + suffix
		if FileAccess.file_exists(file_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file_path))
	var test_folder := ProjectSettings.globalize_path(path.get_base_dir())
	var prefix := path.get_file() + ".preserved_"
	for file in DirAccess.get_files_at(test_folder):
		if file.begins_with(prefix):
			DirAccess.remove_absolute(test_folder.path_join(file))
	print("PROGRESS failures=%d" % failures.size())
	for why in failures:
		push_error(why)
	quit(0 if failures.is_empty() else 1)


func _test_progress(db: Catalog) -> void:
	var p := Progress.new(db, path)
	check(p.roster == ["captain", "ranger", "cleric"] and p.unlocked == 0, "初始队伍或委托错误")
	check(not p.finish_contract(1, true, 6).saved, "越关结算")
	check(not p.equip("captain", "wind_charm"), "能提前使用战利品")
	check(not p.equip("cleric", "yew_bow"), "职业限制失效")
	var lose := p.finish_contract(0, false, 1, ["ranger", "ranger"])
	check(lose.xp == 10 and lose.saved and p.xp.ranger == 10 and p.xp.captain == 0, "战败经验错误")
	check(p.unlocked == 0 and p.cleared.is_empty(), "战败后解锁了委托")
	var win := p.finish_contract(0, true, 3)
	check(win.saved and win.first and win.xp == 100 and win.leveled.size() == 3, "首通经验或存档失败")
	check(win.reward == "wind_charm" and p.inventory.has(win.reward), "首通丢失风羽坠")
	check(p.roster.back() == "duelist" and p.levels.duelist == 2 and p.unlocked == 1, "首通未招募双剑客")
	check(p.equip("captain", "wind_charm"), "战利品未能装备")
	check(p.equip("ranger", "wind_charm") and p.equipped("captain","charm") == "", "装备转交失败")
	var replay := p.finish_contract(0, true, 2)
	check(replay.saved and not replay.first and replay.reward == "", "重复领取奖励")
	check(p.xp.ranger == 0 and p.levels.ranger == 3 and p.levels.captain == 2, "跨级经验结算错误")
	check(p.finish_contract(1, true, 1).reward == "iron_mail", "次关掉落错误")
	check(p.equip("captain", "iron_mail") and p.owner_of("oak_shield") == "", "换装未卸下旧物")
	check(p.finish_contract(2, true, 1).reward == "raven_blade", "尾关掉落错误")
	check(p.equip("duelist", "raven_blade"), "无法使用鸦刃")
	var read := Progress.new(db, path)
	check(read.last_error == "" and read.unlocked == 2 and read.cleared == [0, 1, 2], "进度丢失")
	check(read.levels == p.levels and read.xp == p.xp and read.levels.ranger is int, "等级或经验读档错误")
	check(read.inventory == p.inventory and read.loadouts == p.loadouts, "装备读档错误")
	check(read.unequip("duelist", "weapon") and read.owner_of("raven_blade") == "", "卸下装备失败")
	var ally := {"id": "cap_1", "unit": "captain", "side": 0, "level": 1, "bonus": {"atk": 4}}
	var enemy := {"id": "cap_2", "unit": "captain", "side": 1, "level": 1, "gear": []}
	var state := read.resolve_unit(ally)
	check(state.atk == 13 + read.levels.captain - 1 and state.def == 5, "带入营地养成失败")
	check(ally.level == 1 and not ally.has("gear"), "改变了关卡出生点")
	check(read.resolve_unit(enemy) == db.resolve_unit(enemy), "敌方意外获得了养成加成")
	read.finish_contract(2, false, 1000)
	check(read.levels.duelist == 20 and read.xp.duelist == 0, "等级未封顶")
	check(read.reset() and read.roster.size() == 3 and read.unlocked == 0, "进度重置失败")
	var custom := read.finish_contract(0, true, 0, [], "iron_mail")
	check(custom.first and custom.reward == "iron_mail", "地图指定装备无效")


func _test_recovery(db: Catalog) -> void:
	var p := Progress.new(db, path)
	check(p.unlocked == 1 and p.equip("cleric", "iron_mail"), "恢复测试准备失败")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{")
	f.close()
	var backup := Progress.new(db, path)
	check(backup.unlocked == 1 and not backup.last_error.is_empty(), "没有从备份恢复")
	check(backup.equip("ranger", "iron_mail"), "恢复后无法继续保存")
	check(Progress.new(db, path).owner_of("iron_mail") == "ranger", "恢复后的主档无效")
	var current := FileAccess.get_file_as_string(path)
	_write(path + ".tmp", current)
	_write(path, "{\"version\":")
	var partial := Progress.new(db, path)
	check(partial.owner_of("iron_mail") == "ranger", "主档被截断时未采用临时文件")
	_write(path + ".tmp", "[]")
	check(partial.load_game() and partial.owner_of("iron_mail") == "", "临时档损坏时未回退备份")
	_write(path + ".bak", "{}")
	check(not partial.load_game() and partial.unlocked == 1, "读档失败污染当前进度")
	var fresh := Progress.new(db, path)
	check(fresh.unlocked == 0 and fresh.roster.size() == 3, "存档全部损坏后无法新开游戏")
	check(fresh.save_game() and fresh.last_error.is_empty(), "损坏后无法另存新进度")


func _test_invalid_data(db: Catalog) -> void:
	var valid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var broken := [
		{"version": "1"}, {"version": Progress.SAVE_VERSION + 1}, {"cleared": [1]}, {"cleared": ["0"]},
		{"cleared": [0, 1, 2, 3]}, {"cleared": {}}, {"levels": []}, {"xp": null},
		{"inventory": ["oak_shield", "oak_shield"]}, {"inventory": ["missing"]},
		{"inventory": [false]}, {"inventory": []},
		{"levels": {"captain": 1.5, "ranger": 1, "cleric": 1}},
		{"levels": {"captain": "1", "ranger": 1, "cleric": 1}},
		{"xp": {"captain": 100, "ranger": 0, "cleric": 0}},
		{"loadouts": {"captain": ["oak_shield"], "ranger": ["oak_shield"], "cleric": []}},
		{"loadouts": {"captain": ["yew_bow"], "ranger": [], "cleric": []}},
		{"loadouts": {"captain": {}, "ranger": [], "cleric": []}},
		{"inventory": ["oak_shield", "iron_mail"], "loadouts": {
			"captain": ["oak_shield", "iron_mail"], "ranger": [], "cleric": []}},
	]
	for patch in broken:
		var row := valid.duplicate(true)
		row.merge(patch, true)
		_write(path, JSON.stringify(row))
		var recovery := Progress.new(db, path)
		check(recovery.last_error != "" and recovery.roster == Progress.INITIAL_ROSTER,
			"坏档未退回备份 " + str(patch))
	_write(path, "x".repeat(131073))
	check(Progress.new(db, path).last_error != "", "未拒绝超长存档")
	_write(path, JSON.stringify(valid))
	print("PROGRESS invalid saves rejected=%d" % (broken.size() + 1))


func _test_write_failure(db: Catalog) -> void:
	# 用测试文件模拟不可用的父目录，不改系统权限。
	var p := Progress.new(db, path + "/save.json")
	var old := p.loadouts.duplicate(true)
	check(not p.equip("ranger", "oak_shield") and p.loadouts == old, "换装写盘失败未回滚")
	check(not p.unequip("captain", "armor") and p.loadouts == old, "卸装写盘失败未回滚")
	var award := p.finish_contract(0, true, 3)
	check(not award.saved and p.unlocked == 1 and p.last_error != "", "结算写盘失败丢失本场进度")
	check(not p.reset() and p.unlocked == 1 and p.roster.size() == 4, "重置写盘失败未回滚")
	var memory := Progress.new(db, "")
	check(memory.finish_contract(0, true, 3).saved and memory.unlocked == 1, "内存模式无效")


func _write(target: String, content: String) -> void:
	var file := FileAccess.open(target, FileAccess.WRITE)
	file.store_string(content)
	file.close()
