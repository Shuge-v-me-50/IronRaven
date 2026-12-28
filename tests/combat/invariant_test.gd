extends SceneTree
## 固定种子、纯内存战斗验收。只使用内容仓库和试战模式，无需读写玩家进度。
## godot --headless --audio-driver Dummy --path . --script res://tests/combat/invariant_test.gd

const Battle := preload("res://scripts/combat/battle.gd")
const Catalog := preload("res://scripts/content/catalog.gd")
const Combos := preload("res://scripts/combat/combo_routes.gd")
const Encounter := preload("res://scripts/combat/encounter.gd")
const Maps := preload("res://scripts/maps/map_library.gd")

var db := Catalog.new()
var checks := 0
var failures := 0


func _initialize() -> void:
	_check(db.validate().is_empty(), "catalog")
	_campaign()
	_burn_and_slow()
	_push_capture()
	_area_combo()
	_ai_paths()
	_isolated_flag()
	_victory()
	_threat()
	_fast_waits()
	print("Battle invariants: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, context: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(context)


func _spawn(id: String, side: int, x: int, bonus := {}, template := "raider") -> Dictionary:
	return {"id": id, "unit": template, "side": side, "pos": Vector2i(x, 0), "level": 1,
		"leader": false, "bonus": bonus}


func _trial(rows: Array, spawns: Array, extra := {}) -> Encounter:
	var data := {"id": "test", "name": "试战", "intro": "", "biome": "river",
		"width": rows[0].length(), "height": rows.size(), "rows": rows, "limit": 0,
		"target": Vector2i.ZERO, "objective": "eliminate", "reward": "", "spawns": spawns}
	data.merge(extra, true)
	var match_test := Encounter.new()
	match_test.start({"map": data, "test": true}, db, null)
	_check(match_test.error == "" and match_test.sim.result == "", "trial: " + match_test.error)
	return match_test


func _play(sim, plan: Dictionary) -> bool:
	if sim.active.is_empty():
		return false
	if plan.dest != sim.units[sim.active].pos and not sim.move_to(plan.dest):
		return false
	return sim.wait_turn() if plan.skill == "" else sim.act(plan.skill, plan.target)


func _state(sim) -> Dictionary:
	return {"clock": sim.clock, "turn": sim.turn, "active": sim.active, "units": sim.units,
		"events": sim.events, "result": sim.result, "reason": sim.reason,
		"moved": sim.moved, "can_undo": sim.can_undo}.duplicate(true)


func _next_cooldowns(sim: Battle, actor: Dictionary, used: String, tag: String) -> Dictionary:
	var expected := {}
	for key in actor.skills:
		var cooldown: int = actor.cooldowns.get(key, 0)
		_check(sim.is_ready(key) == (cooldown == 0), tag + " readiness " + key)
		if cooldown > 1:
			expected[key] = cooldown - 1
		var targets := sim.targets(key)
		for unit in sim.units.values():
			_check(targets.has(unit.pos) == (not sim.preview(key, unit.pos).is_empty()),
				tag + " legal targets " + key)
	if used != "" and db.skills[used].cooldown > 0:
		expected[used] = db.skills[used].cooldown
	return expected


func _campaign() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 711902
	for id in Maps.CONTRACTS:
		var data := Maps.builtin(id)
		var roster := []
		for spawn in data.spawns:
			var entry: Dictionary = spawn.duplicate(true)
			entry.level = rng.randi_range(1, Catalog.MAX_LEVEL)
			entry.bonus = {"spd": rng.randi_range(-12, 12), "mov": rng.randi_range(-4, 4)}
			roster.append(db.resolve_unit(entry))
		var sim := Battle.new()
		var replay := Battle.new()
		sim.setup(data, roster, db.skills)
		replay.setup(data, roster, db.skills)
		_check(sim.result == "", id + " setup")
		for i in 48:
			if sim.result != "":
				break
			var tag := "%s #%d %s" % [id, sim.turn, sim.active]
			var actor: Dictionary = sim.units[sim.active]
			var before := _state(sim)
			var order := sim.timeline(8)
			_check(order.size() > 0 and order[0] == {"id": actor.id, "time": sim.clock}, tag + " clock")
			var plan := sim.plan_ai()
			_check(plan == replay.plan_ai() and sim.reachable().has(plan.dest), tag + " legal plan")
			var projection := sim.preview_from(actor.id, plan.skill, plan.dest, plan.target)
			_check((plan.skill == "") == projection.is_empty(), tag + " forecast")
			var outside := Vector2i(2147483647, -2147483648)
			_check(not sim.move_to(actor.pos) and not sim.move_to(outside)
				and not sim.act(actor.skills[0], outside) and not sim.act("missing", plan.target)
				and before == _state(sim), tag + " invalid command or query mutated state")
			if plan.dest != actor.pos:
				var old: Vector2i = actor.pos
				var path := sim.path_to(plan.dest)
				_check(sim.move_to(plan.dest) and sim.unit_at(old).is_empty()
					and sim.unit_at(plan.dest) == actor.id, tag + " movement")
				path.reverse()
				_check(sim.undo_move() and sim.events[0].path == path and before.units == sim.units
					and sim.unit_at(plan.dest).is_empty() and sim.unit_at(old) == actor.id, tag + " undo")
				_check(sim.move_to(plan.dest) and not sim.move_to(old), tag + " movement commit")
			_check(sim.preview(plan.skill, plan.target) == projection, tag + " terrain preview")
			var unchanged := _state(sim)
			var forecast := sim.forecast(plan.skill, plan.target, 8)
			_check(_state(sim)==unchanged, tag + " projection has no side effects")
			_check(forecast.is_empty() == (plan.skill == ""), tag + " projected action exists")
			var expected := _next_cooldowns(sim, actor, plan.skill, tag)
			_check(_play(sim, plan) and _play(replay, plan), tag + " execute")
			_check(_state(sim) == _state(replay) and sim.clock >= before.clock, tag + " deterministic replay")
			_check(actor.cooldowns == expected, tag + " cooldown")
			if not forecast.is_empty():
				_check(forecast.next==sim.active and forecast.clock==sim.clock, tag+" actor prediction")
				_check(forecast.result==sim.result and forecast.reason==sim.reason,tag+" projected result")
				_check(forecast.immediate==sim.events and forecast.timeline==sim.timeline(8),tag+" timeline")
				_check(forecast.wait==actor.time-before.clock, tag+" time until next turn")
			var actual := sim.events.filter(func(e):
				return e.type in ["damage", "heal", "guard"] and e.get("source") != "burn")
			_check(actual == projection, tag + " preview vs settlement")
			for unit in sim.units.values():
				_check((unit.hp > 0) == (sim.unit_at(unit.pos) == unit.id)
					and sim.is_walkable(unit.pos), tag + " occupancy " + unit.id)
				if unit.id != actor.id:
					_check(unit.cooldowns == before.units[unit.id].cooldowns, tag + " other cooldown")


func _burn_and_slow() -> void:
	# 两个术士同时压制同一目标。灼烧第 2 跳阵亡，预测应跳过该单位，并服从行动上限。
	var rows := ["....", "....", "....", "...."]
	var sim = _trial(rows, [_spawn("ice", 0, 0, {}, "hexer"), _spawn("fire", 0, 1, {}, "hexer"),
		_spawn("foe", 1, 2, {"hp": -10}), _spawn("other", 1, 3)], {"limit": 17}).sim
	var target := Vector2i(2, 0)
	_check(sim.act("hex", target) and sim.act("cinder", target), "status setup")
	var forecast: Array = sim.timeline(30)
	var actual := []
	while sim.result == "" and actual.size() < 30:
		actual.append({"id": sim.active, "time": sim.clock})
		_check(sim.wait_turn(), "timeline advance")
	_check(sim.units.foe.hp == 0 and sim.turn == 17 and sim.result == "lose", "burn and timeout")
	_check(forecast == actual, "timeline diverged with burn and slow")


func _push_capture() -> void:
	# 自制多格击退。最远单位阵亡，腾出落点。其余单位从远到近移动，不能推过岩石。
	var skills := db.skills.duplicate(true)
	skills.quake.push = 3
	skills.quake.radius = 2
	var roster := []
	for spawn in [_spawn("boss", 1, 0, {"spd": 30}, "baron"), _spawn("a", 0, 1),
			_spawn("b", 0, 2), _spawn("c", 0, 3, {"hp": -99})]:
		roster.append(db.resolve_unit(spawn))
	var sim := Battle.new()
	sim.setup({"rows": [".....#"], "objective": "capture", "target": Vector2i(3, 0)},
		roster, skills)
	var expected := sim.preview("quake", Vector2i.RIGHT)
	_check(expected.size() == 3 and expected[0].kill and expected[1].blocked and expected[2].blocked,
		"custom push preview")
	_check(sim.act("quake", Vector2i.RIGHT) and sim.result == "" and sim.units.c.hp == 0
		and sim.unit_at(Vector2i(4, 0)) == "b" and sim.unit_at(Vector2i(3, 0)) == "a",
		"forced movement cannot capture")
	for hit in expected:
		_check(hit in sim.events, "custom hit settlement")
	for i in 8:
		if sim.active == "a" or sim.result != "":
			break
		sim.wait_turn()
	_check(sim.active == "a" and sim.wait_turn() and sim.result == "win", "capture by own action")
	_check(sim.timeline(8).is_empty() and not sim.wait_turn() and not sim.undo_move(), "terminal lock")


func _area_combo() -> void:
	# 重斩改为范围技。以未标记的前排为中心，仍可消耗后排标记。
	var skills := db.skills.duplicate(true)
	skills.cleave.radius = 1
	var roster := []
	for spawn in [_spawn("bow", 0, 3, {}, "ranger"), _spawn("sword", 0, 0, {}, "captain"),
			_spawn("front", 1, 1), _spawn("rear", 1, 2)]:
		roster.append(db.resolve_unit(spawn))
	var sim := Battle.new()
	sim.setup({"rows": ["...."]}, roster, skills)
	_check(sim.act("sight", Vector2i(2, 0)) and sim.active == "sword", "mark rear target")
	var options := Combos.find(sim, sim.reachable(), skills)
	var hits := sim.preview("cleave", Vector2i.RIGHT)
	_check(hits.size() == 2 and not hits[0].combo and hits[1].combo and hits[1].id == "rear",
		"area follow-up preview")
	var previous: int = sim.units.rear.time
	_check(sim.act("cleave", Vector2i.RIGHT) and hits[1] in sim.events
		and not sim.units.rear.statuses.has("mark") and sim.units.rear.time == previous + hits[1].delay,
		"area follow-up delay and consumption")
	_check(options.has(Vector2i.ZERO) and options[Vector2i.ZERO].key == "cleave",
		"legal area follow-up omitted from combo routes")


func _ai_paths() -> void:
	# 两名斧兵均只有一点移动力。上路灌木无法进入，下路可通行。
	var trial := _trial(["..g..", ".....", "#####", "#####"], [
		_spawn("ally", 0, 0, {"mov": -3}), _spawn("foe", 1, 4, {"mov": -3})])
	var sim = trial.sim
	for i in 12:
		var plan: Dictionary = sim.plan_ai()
		_check(_play(sim, plan), "detour command %d" % i)
		if sim.result != "" or plan.skill != "":
			return
	_check(false, "no attack within 12 turns despite passable lower path: %s / %s" % [
		sim.units.ally.pos, sim.units.foe.pos])


func _isolated_flag() -> void:
	# 敌人守着隔河旗点，沿岸前进两格后施放火雨即可全歼。
	var rows := ["...~~~.", "#######", "#######", "#######"]
	var spawns := [_spawn("caster", 0, 0, {"mov": -2}, "hexer"), _spawn("foe", 1, 6, {"hp": -99})]
	var rules := {"objective": "capture", "target": Vector2i(6, 0)}
	var sim = _trial(rows, spawns, rules).sim
	_check(sim.move_to(Vector2i.RIGHT) and sim.wait_turn() and sim.wait_turn()
		and sim.move_to(Vector2i(2, 0)) and sim.act("cinder", rules.target) and sim.result == "win",
		"elimination across water")
	sim = _trial(rows, spawns, rules).sim
	for i in 12:
		if sim.result != "":
			break
		_check(_play(sim, sim.plan_ai()), "isolated flag command %d" % i)
	_check(sim.result == "win", "AI ignored reachable attack positions for an isolated flag")


func _victory() -> void:
	# 剩下一次行动，向左击倒唯一敌人可胜，向右靠近旗点必败。
	var rows := [".........", ".........", ".........", "........."]
	var spawns := [_spawn("ally", 0, 4, {"mov": -1}), _spawn("foe", 1, 0, {"hp": -99})]
	var rules := {"objective": "capture", "target": Vector2i(8, 0), "limit": 1}
	var sim = _trial(rows, spawns, rules).sim
	_check(sim.move_to(Vector2i.RIGHT) and sim.act("chop", Vector2i.ZERO) and sim.result == "win",
		"guaranteed last-turn victory")
	sim = _trial(rows, spawns, rules).sim
	var plan: Dictionary = sim.plan_ai()
	_check(_play(sim, plan) and sim.result == "win", "AI missed immediate victory: %s" % [plan])


func _threat() -> void:
	# 火雨隔水瞄准第 4 格，连带命中射程外第 5 格。
	var trial := _trial([".~~~..", "######", "######", "######"], [
		_spawn("caster", 1, 0, {}, "hexer"), _spawn("near", 0, 4), _spawn("far", 0, 5)])
	var hits: Array = trial.sim.preview("cinder", Vector2i(4, 0))
	_check(hits.size() == 2, "area fixture")
	var danger: Dictionary = trial.danger("caster")
	for hit in hits:
		_check(danger.has(hit.from), "area victim omitted from threat at %s" % [hit.from])


func _fast_waits() -> void:
	# 斧兵速度 12，术士速度 1。前者等 12 次，后者第一次出手就能隔河结束战斗。
	var rows := [".~~~.", "#####", "#####", "#####"]
	var spawns := [_spawn("caster", 0, 0, {"spd": -9}, "hexer"),
		_spawn("foe", 1, 4, {"spd": 3, "hp": -99})]
	var trial := _trial(rows, spawns)
	trial.set_auto(true)
	var direct = _trial(rows, spawns).sim
	for i in 13:
		_check(_play(direct, direct.plan_ai()), "direct command %d" % i)
		if not trial.stalemate:
			trial.step(2.0)
			trial.settle()
	_check(direct.result == "win" and direct.turn == 13, "first ranged attack wins")
	_check(not trial.stalemate and trial.sim.result == direct.result,
		"false stalemate before slow actor's first turn, action %d" % trial.sim.turn)
