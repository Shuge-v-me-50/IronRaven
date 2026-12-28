extends SceneTree
## 使用真实职业与技能资源驱动战斗，覆盖面板技能、两个方向的首发连招及抢先行动。

const Catalog := preload("res://scripts/content/catalog.gd")
const Battle := preload("res://scripts/combat/battle.gd")
const FIELD := {"rows": ["......", "......", "......"]}
var db := Catalog.new()
var failures: Array[String] = []


func check(condition: bool, why: String) -> void:
	if not condition:
		failures.append(why)


func _init() -> void:
	var seen := {}
	for id in Catalog.ART_IDS:
		var actor := db.resolve_unit({"id": "actor", "unit": id, "pos": Vector2i(1, 1),
			"bonus": {"spd": 20}})
		for skill in actor.skills:
			_try_skill(actor, skill)
			seen[skill] = true
	_test_mark()
	_test_break()
	print("SKILLS exercised=%d failures=%d" % [seen.size(), failures.size()])
	for why in failures:
		push_error(why)
	quit(0 if failures.is_empty() else 1)


func _try_skill(actor: Dictionary, skill_id: String) -> void:
	var skill: Dictionary = db.skills[skill_id]
	var opponent := db.resolve_unit({"unit": "raider", "side": 1,
		"pos": actor.pos + Vector2i.RIGHT * maxi(1, skill.min_range)})
	var friend := db.resolve_unit({"id": "friend", "unit": "ranger", "pos": Vector2i(1, 0)})
	friend.hp = 1
	var sim := Battle.new()
	sim.setup(FIELD, [actor, friend, opponent], db.skills)
	var center: Vector2i = {"enemy": opponent.pos, "ally": friend.pos, "self": actor.pos}[skill.target]
	check(center in sim.targets(skill_id), skill_id + " 无法选中目标")
	var preview := sim.preview(skill_id, center)
	if preview.is_empty() or not sim.act(skill_id, center):
		failures.append(skill_id + " 无法施放")
		return
	var event: Dictionary = sim.events[0]
	check(event.type == skill.kind and event.amount == preview[0].amount, skill_id + " 效果不一致")
	if skill.cooldown > 0:
		check(sim.units.actor.cooldowns.get(skill_id) == skill.cooldown, skill_id + " 冷却不符")
	if skill_id == "ward":
		check(sim.units.actor.shield == 5 and sim.units.friend.shield == 5, "祷盾范围不符")
	if skill_id == "mend":
		check(sim.units.friend.hp == 13, "愈合数值不符")


func _opening() -> Battle:
	var sim := Battle.new()
	sim.setup(FIELD, [
		db.resolve_unit({"unit": "captain", "pos": Vector2i(1, 1)}),
		db.resolve_unit({"unit": "ranger", "pos": Vector2i(0, 1)}),
		db.resolve_unit({"unit": "raider", "pos": Vector2i(2, 1), "side": 1}),
	], db.skills)
	return sim


func _test_mark() -> void:
	var sim := _opening()
	var center := Vector2i(2, 1)
	check(sim.active == "ranger" and sim.act("sight", center), "猎手未能先手点射")
	check(sim.active == "captain" and sim.act("cleave", center), "盾卫未能接重斩")
	check(sim.events[0].combo and sim.units.raider.hp == 3, "重斩未触发标记增伤")
	check(not sim.units.raider.statuses.has("mark"), "重斩没有消耗标记")
	check(sim.active == "ranger" and sim.clock < sim.units.raider.time, "组合延迟没有抢到先手")


func _test_break() -> void:
	var sim := _opening()
	sim.wait_turn()
	check(sim.active == "captain" and sim.act("bash", Vector2i(2, 1)), "盾卫未能发起盾击")
	check(sim.units.raider.pos == Vector2i(3, 1), "盾击未击退")
	sim.wait_turn()
	check(sim.active == "ranger" and sim.act("pierce", Vector2i(3, 1)), "猎手未能接贯穿箭")
	check(sim.events[0].combo and not sim.units.raider.statuses.has("break"), "贯穿箭未消耗破甲")
