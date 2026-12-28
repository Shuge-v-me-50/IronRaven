extends SceneTree

const Catalog := preload("res://scripts/content/catalog.gd")
var failures: Array[String] = []


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _init() -> void:
	var db := Catalog.new()
	failures.append_array(db.validate())
	check(db.units.keys().slice(0, 8) == Catalog.ART_IDS, "面板角色顺序错误")
	check(db.can_equip("captain", "iron_mail"), "通用装备应该可用")
	check(not db.can_equip("ranger", "raven_blade"), "职业限制未生效")
	check(not db.can_equip("unknown", "iron_mail"), "不存在的单位能穿戴装备")
	var spawn := {
		"id": "cap_2", "unit": "captain", "level": 2, "bonus": {"hp": 2, "atk": 2},
		"gear": ["iron_mail", "oak_shield", "ash_staff", "wind_charm", "raven_blade"],
		"pos": Vector2i(2, 3), "side": 1, "leader": true,
	}
	var initial := spawn.duplicate(true)
	var state := db.resolve_unit(spawn)
	check(state.get("id") == "cap_2" and state.get("pos") == spawn.pos, "实例与位置丢失")
	check(state.get("leader") and state.get("side") == 1, "阵营或首领标志丢失")
	check(state.get("hp") == 42 and state.get("max_hp") == 42, "生命合成错误")
	check(state.get("atk") == 15 and state.get("spd") == 13, "攻击、速度合成错误")
	check(state.get("def") == 5 and state.get("mov") == 4, "防御、移动合成错误")
	check(state.get("gear", []).size() == 3, "非法或同槽装备未被过滤")
	if not state.is_empty():
		state.gear.clear()
		state.skills.clear()
		check(spawn == initial, "污染了出生点")
		check(db.jobs.captain.skills.size() == 4, "污染了职业配置")
		check(db.resolve_unit({"unit": "captain"}).def == 4, "默认装备未生效")
		check(db.resolve_unit({"unit": "captain", "gear": []}).def == 3, "显式空装备无效")
		check(db.resolve_unit({"unit": "ranger", "level": 99}).level == 20, "等级上限失效")
		check(db.resolve_unit({"unit": "cleric", "level": 0}).level == 1, "等级下限失效")
		check(db.resolve_unit({"unit": "bad"}).is_empty(), "未知模板未拒绝")
		db.jobs.captain.skills.append("missing")
		db.skills.sight.apply = "bad"
		db.gear.iron_mail.jobs.append("missing")
		db.units.captain.gear.append("iron_mail")
		check(db.validate().size() >= 5, "校验未覆盖技能、状态、部位及职业")
		check(Catalog.new().validate().is_empty(), "污染了资源缓存")
	print("CATALOG units=%d jobs=%d skills=%d gear=%d failures=%d" % [
		db.units.size(), db.jobs.size(), db.skills.size(), db.gear.size(), failures.size(),
	])
	for message in failures:
		push_error(message)
	quit(0 if failures.is_empty() else 1)
