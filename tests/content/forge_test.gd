extends SceneTree
## 使用独立临时存档和内存战役，验证锻造、旧档迁移与试战隔离。

const Catalog := preload("res://scripts/content/catalog.gd")
const Progress := preload("res://scripts/content/progress.gd")
const Ledger := preload("res://scripts/ui/camp/ledger.gd")
const Maps := preload("res://scripts/maps/map_library.gd")
const Encounter := preload("res://scripts/combat/encounter.gd")

var db := Catalog.new()
var path := "user://tests/content/forge_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var checks := 0
var invalid := 0
var failures: Array[String] = []


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)


func _initialize() -> void:
	_rewards_and_upgrades()
	_encounter()
	_dynamic_forge()
	_migration()
	_invalid_files()
	_rollback()
	for suffix in ["", ".tmp", ".bak"]:
		var test_file := ProjectSettings.globalize_path(path + suffix)
		if FileAccess.file_exists(test_file):
			DirAccess.remove_absolute(test_file)
	print("FORGE checks=%d invalid=%d failures=%d" % [checks, invalid, failures.size()])
	for issue in failures:
		push_error(issue)
	quit(0 if failures.is_empty() else 1)


func _rewards_and_upgrades() -> void:
	var p := Progress.new(db, path)
	var ledger := Ledger.new(db, p)
	var db_gear := db.gear.duplicate(true)
	_check(p.medals == 0 and p.ranks.size() == p.inventory.size(), "初始铁徽或品阶")
	for item in p.inventory:
		_check(p.ranks[item] == 0 and p.gear_stats(item) == db.gear[item].stats, "初始装备数值")
	_check(not p.forge("bad") and not p.forge("wind_charm") and not p.forge("oak_shield"), "越权锻造")
	_check(p.finish_contract(1, true, 4).medals == 0 and p.medals == 0, "越关发放")
	_check(p.finish_contract(0, false, 1).medals == 0 and p.medals == 0, "失败发放")
	_check(p.finish_contract(0, true, 3).medals == 2 and p.medals == 2, "首通发放")
	_check(p.ranks.wind_charm == 0 and p.ranks.twin_knives == 0, "入队和奖励物未登记")
	var no_gear := p.resolve_unit({"unit": "captain"})
	_check(p.forge_cost("wind_charm") == 1 and p.forge("wind_charm"), "在库物品无法强化")
	_check(p.ranks.wind_charm == 1 and p.medals == 1 and p.owner_of("wind_charm") == "", "库存强化副作用")
	_check(p.resolve_unit({"unit": "captain"}) == no_gear, "库存物品生效")
	_check(ledger.preview("captain", "charm", "wind_charm").spd == 14, "试穿未计算品阶")
	_check(ledger.preview("captain", "charm", "wind_charm", true).spd == 15, "下一品阶预览错误")
	_check(p.ranks.wind_charm == 1 and p.medals == 1, "锻造预览改变了存档")
	_check(p.forge_cost("wind_charm") == 2 and not p.forge("wind_charm") and p.medals == 1, "二阶费用")
	_check(p.finish_contract(0, true, 3).medals == 1 and p.medals == 2, "重玩发放")
	_check(p.equip("ranger", "wind_charm") and p.forge("wind_charm"), "穿戴时升级")
	_check(p.ranks.wind_charm == 2 and p.medals == 0, "升至二阶")
	_check(p.forge_cost("wind_charm") == 0 and not p.forge("wind_charm"), "满级溢出")
	_check(ledger.preview("ranger", "charm", "wind_charm", true).spd == 18, "预览超过满级")
	_check(p.resolve_unit({"unit": "ranger"}).spd == 18, "满级风羽坠数值")
	_check(p.equip("captain", "wind_charm") and p.ranks.wind_charm == 2, "转交丢失品阶")
	_check(p.resolve_unit({"unit": "captain"}).spd == 15 and p.resolve_unit({"unit": "ranger"}).spd == 14,
		"转交后加成对象错误")
	_check(ledger.preview("captain", "charm", "").spd == 11, "卸下预览仍有加成")
	_check(ledger.item_name("wind_charm") == "风羽坠 +2" and ledger.bonus_text("wind_charm") == "速度 +4",
		"营地标题或数值错误")
	var spawn := {"unit": "captain", "side": 0, "bonus": {"hp": 4, "spd": -15}}
	var initial := spawn.duplicate(true)
	_check(p.resolve_unit(spawn).spd == 1 and spawn == initial, "下限应用顺序或关卡加成被修改")
	spawn.side = 1
	spawn.gear = ["wind_charm"]
	_check(p.resolve_unit(spawn) == db.resolve_unit(spawn), "敌军获得佣兵锻造")
	spawn.unit = "raider"
	spawn.side = 0
	_check(p.resolve_unit(spawn) == db.resolve_unit(spawn), "未入队友军获得佣兵锻造")
	_check(p.finish_contract(1, true, 2).medals == 2 and p.ranks.iron_mail == 0, "第二份奖励")
	_check(p.forge("iron_mail") and p.forge("twin_knives"), "护甲、武器无法锻造")
	_check(p.gear_stats("iron_mail").hp == 2 and p.gear_stats("twin_knives").atk == 2, "每级加成错误")
	_check(p.equip("captain", "iron_mail"), "无法穿戴一级锁子甲")
	var cap := p.resolve_unit({"unit": "captain"})
	_check(cap.hp == cap.max_hp and cap.hp == 36 + 4 * (cap.level - 1) + 2, "护甲未增加最大生命")
	var read := Progress.new(db, path)
	_check(read.ranks == p.ranks and read.medals == p.medals and read.last_error == "", "重读后丢失品阶")
	_check(read.medals is int and read.ranks.wind_charm is int, "JSON 浮点数未还原")
	_check(db.gear == db_gear, "基础配置遭到修改")
	_check(read.reset() and read.medals == 0 and read.ranks.size() == 3 and read.ranks.oak_shield == 0,
		"重置没有清除锻造")


func _encounter() -> void:
	var p := Progress.new(db, "")
	p.finish_contract(0, true, 3)
	p.forge("oak_shield")
	var field := Maps.builtin("ford")
	for is_test in [true, false]:
		var fight := Encounter.new()
		var before := p._snapshot().duplicate(true)
		fight.start({"map": field, "index": 0, "test": is_test}, db, p)
		_check(fight.error == "", "无法进入战斗")
		for unit in fight.sim.units.values():
			if unit.unit == "captain":
				_check(unit.max_hp == (36 if is_test else 42), "正式战役与试战的属性未隔离")
		fight.set_auto(true)
		for i in 400:
			fight.step(1.0)
			fight.settle()
			if not fight.outcome.is_empty():
				break
		_check(fight.sim.result == "win", "未完成委托")
		if is_test:
			_check(p._snapshot() == before and fight.outcome.get("medals", 0) == 0, "工坊试战发放奖励")
		else:
			_check(p.medals == 2 and fight.outcome.medals == 1, "正式战斗发放次数错误")


func _dynamic_forge() -> void:
	var local := Catalog.new()
	var p := Progress.new(local, "")
	p.finish_contract(0, true, 3)
	local.gear.yew_bow.forge = {"hp": 0, "atk": 0, "def": 0, "spd": 0, "mov": 0}
	_check(p.forge_cost("yew_bow") == 0 and not p.forge("yew_bow") and p.medals == 2, "空加成仍扣费")
	local.gear.yew_bow.forge = {"hp": 1, "atk": 2, "def": 3, "spd": 4, "mov": 5}
	var before := p.resolve_unit({"unit": "ranger"})
	_check(p.forge("yew_bow"), "自定义加成锻造失败")
	var after := p.resolve_unit({"unit": "ranger"})
	for key in Catalog.STAT_KEYS:
		_check(after[key] - before[key] == local.gear.yew_bow.forge[key], "自定义加成无效 " + key)


func _migration() -> void:
	var p := Progress.new(db, path)
	p.finish_contract(0, true, 3)
	p.finish_contract(0, true, 3)
	p.finish_contract(1, true, 2)
	p.equip("captain", "wind_charm")
	var legacy: Dictionary = p._snapshot().duplicate(true)
	legacy.version = 1
	legacy.erase("medals")
	legacy.erase("ranks")
	legacy.erase("contracts")
	legacy.erase("members")
	_write(legacy)
	var original := FileAccess.get_file_as_string(path)
	var read := Progress.new(db, path)
	_check(read.medals == 4 and read.ranks.size() == read.inventory.size(), "旧档首通铁徽补发")
	_check(read.ranks.values().max() == 0 and read.loadouts == p.loadouts and read.levels == p.levels, "旧档穿戴或等级变化")
	_check(FileAccess.get_file_as_string(path) == original, "加载时自动覆写旧档")
	_check(read.load_game() and read.medals == 4, "重复加载旧档叠加铁徽")
	_check(read.forge("wind_charm"), "旧档不能锻造")
	var read_again := Progress.new(db, path)
	_check(read_again.medals == 3 and read_again.ranks.wind_charm == 1, "重载后再次补发")
	_check(int(JSON.parse_string(FileAccess.get_file_as_string(path)).version) == 2, "未迁移存档版本")
	_check(read_again.save_game(), "无法准备可恢复备份")


func _invalid_files() -> void:
	var valid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var broken: Array = []
	for key in ["medals", "ranks"]:
		var absent := valid.duplicate(true)
		absent.erase(key)
		broken.append(absent)
		var mixed := valid.duplicate(true)
		mixed.version = 1
		mixed.erase(key)
		broken.append(mixed)
	for bad in [-1, 0.5, 2147483648, "3", false, null, [], {}]:
		broken.append(valid.merged({"medals": bad}, true))
	for bad in [-1, 1.2, 3, 99999999, "2", true, null, [], {}]:
		var row := valid.duplicate(true)
		row.ranks.wind_charm = bad
		broken.append(row)
	var unknown := valid.duplicate(true)
	unknown.ranks.erase("wind_charm")
	unknown.ranks.raven_blade = 1
	broken.append(unknown)
	broken.append(valid.merged({"ranks": []}, true))
	broken.append(valid.merged({"ranks": {}}, true))
	broken.append(valid.merged({"version": 1}, true))
	for bad in broken:
		_write(bad)
		var recovered := Progress.new(db, path)
		_check(not recovered.last_error.is_empty() and recovered.medals == 3 and recovered.ranks.wind_charm == 1,
			"未从备份恢复，第 %d 组" % invalid)
		invalid += 1
	_write(valid)


func _rollback() -> void:
	var p := Progress.new(db, path + "/unwritable.json")
	p.finish_contract(0, true, 3)
	var before := p._snapshot().duplicate(true)
	_check(not p.forge("wind_charm") and not p.last_error.is_empty(), "无法写入时仍返回成功")
	_check(p._snapshot() == before, "写盘失败未恢复余额或品阶")
	_check(not p.reset() and p._snapshot() == before, "重置失败未恢复锻造状态")


func _write(data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
