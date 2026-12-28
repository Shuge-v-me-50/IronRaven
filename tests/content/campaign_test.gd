extends SceneTree
## 真实出生点配固定结算。第二关不击杀直接占点、先打倒三名敌人再占点都能进入第三关。

const Catalog := preload("res://scripts/content/catalog.gd")
const Progress := preload("res://scripts/content/progress.gd")
const Maps := preload("res://scripts/maps/map_library.gd")

var db := Catalog.new()
var failures: Array[String] = []


func _init() -> void:
	_play([3, 0, 1])
	_play([3, 3, 1])
	for error in failures:
		push_error(error)
	print("CAMPAIGN routes=2 failures=%d" % failures.size())
	quit(0 if failures.is_empty() else 1)


func _play(kills: Array) -> void:
	var p := Progress.new(db, "")
	var wearers := ["captain", "ranger", "duelist"]
	var earned := 0
	for index in Progress.CONTRACTS.size():
		var field := Maps.builtin(Progress.CONTRACTS[index])
		var errors := Maps.validate(field, db)
		if not errors.is_empty():
			failures.append_array(errors)
			return
		if index > p.unlocked or field.reward != Progress.DEFAULT_REWARDS[index]:
			failures.append(field.id + " 委托顺序或奖励不同步")
			return
		var members := []
		for spawn in field.spawns:
			var state := p.resolve_unit(spawn)
			if spawn.side == 1:
				if state != db.resolve_unit(spawn):
					failures.append(field.id + " 敌军受到了营地加成")
				continue
			var id: String = spawn.unit
			if id not in p.roster or id in members:
				failures.append(field.id + " 未入队或重复部署 " + id)
				return
			members.append(id)
			var base := db.resolve_unit(spawn.merged({"level": 1, "gear": []}, true))
			var level := 1 + floori(float(earned) / 100)
			var hp: int = base.hp + (level - 1) * db.jobs[state.job].growth.hp
			if state.level != level or p.xp[id] != earned % 100:
				failures.append(field.id + " 等级经验异常 " + id)
			if state.hp != hp or state.max_hp != hp or state.gear != p.loadouts[id]:
				failures.append(field.id + " 血量或装备异常 " + id)
			if id == "captain" and index >= 1 and state.spd != base.spd + 2:
				failures.append(field.id + " 风羽坠未带入")
			if id == "ranger" and index >= 2 and state.def != base.def + 2:
				failures.append(field.id + " 锁子甲未带入")
			state.hp = 0
			state.gear.clear()
		if members.size() != p.roster.size():
			failures.append(field.id + " 出战人数与当前佣兵不符")
		var result := p.finish_contract(index, true, kills[index], members, field.reward)
		if not result.first or not result.saved or result.reward != field.reward:
			failures.append(field.id + " 结算丢失战利品")
		if not p.equip(wearers[index], result.reward):
			failures.append(field.id + " 战利品无法穿戴")
		earned += 70 + 10 * kills[index]
	var replay := Maps.builtin("keep")
	for spawn in replay.spawns:
		if spawn.unit != "duelist":
			continue
		var state := p.resolve_unit(spawn)
		var base := db.resolve_unit(spawn.merged({"level": state.level, "gear": []}, true))
		if state.atk != base.atk + 3 or state.hp != state.max_hp:
			failures.append("重玩时鸦刃或满血状态丢失")
	if p.cleared != [0, 1, 2]:
		failures.append("通关记录异常")
