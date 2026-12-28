extends SceneTree
## 双边自动对战。选项 --trace、--journey、--gear、--stress 的用法见 docs/战斗规则.md。

const Battle := preload("res://scripts/combat/battle.gd")
const Catalog := preload("res://scripts/content/catalog.gd")
const Progress := preload("res://scripts/content/progress.gd")
const Maps := preload("res://scripts/maps/map_library.gd")

var _db := Catalog.new()
var _failures := 0
var _decisions := 0
var _elapsed := 0
var _slowest := 0
var _trace := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_trace = "--trace" in args
	for i in Maps.CONTRACTS.size():
		var data := Maps.builtin(Maps.CONTRACTS[i])
		var errors := Maps.validate(data, _db)
		if not errors.is_empty():
			_fail("map", str(errors))
			continue
		var roster := []
		for spawn in data.spawns:
			var entry: Dictionary = spawn.duplicate(true)
			if entry.side == 0:
				entry.level = i + 1
			roster.append(_db.resolve_unit(entry))
		var report := _play(data, roster, _trace)
		if report.is_empty():
			continue
		if report != _play(data, roster, false):
			_fail(data.id, "replay diverged")
		print("%s (allies Lv.%d) %s %s | actions=%d, clock=%d, combos=%d, wait=%d | HP %s" % [
			data.id, i + 1, report.result, report.reason, report.actions.size(),
			report.clock, report.combos, report.waits, report.hp,
		])
	_stats("campaign")
	if "--journey" in args:
		_journey(false)
		_journey(true)
		_stats("progression")
	if "--gear" in args:
		_rewards()
		_stats("gear")
	if "--stress" in args:
		_stress()
		_stats("generated")
		_dense()
	print("AI trials: %d failures" % _failures)
	quit(1 if _failures else 0)


## 按实际击杀数结算经验，后续关卡采用在内存中继承的等级和装备。
func _journey(wear_rewards: bool) -> void:
	var progress := Progress.new(_db, "")
	var wearers := ["captain", "ranger", "duelist"]
	for i in Maps.CONTRACTS.size():
		var data := Maps.builtin(Maps.CONTRACTS[i])
		var roster := []
		var members := []
		for spawn in data.spawns:
			roster.append(progress.resolve_unit(spawn))
			if spawn.side == 0:
				members.append(spawn.unit)
		var report := _play(data, roster, false)
		if report.is_empty():
			return
		var kills := 0
		for unit in roster:
			if unit.side == 1 and report.hp[unit.id] == 0:
				kills += 1
		print("journey rewards=%s %s Lv.%d xp=%d %s actions=%d kills=%d" % [
			wear_rewards, data.id, progress.levels.captain, progress.xp.captain,
			report.result, report.actions.size(), kills])
		var won: bool = report.result == "win"
		var summary := progress.finish_contract(i, won, kills, members, data.reward)
		if not summary.saved or (won and not summary.first):
			_fail(data.id, "could not advance in-memory campaign")
			return
		if not won:
			return
		if wear_rewards and not progress.equip(wearers[i], summary.reward):
			_fail(data.id, "unable to equip reward")
			return


## 前两关的奖励各一份。逐一尝试 16 种分配，不读写玩家进度。
func _rewards() -> void:
	var data := Maps.builtin("keep")
	var parties := []
	for spawn in data.spawns:
		if spawn.side == 0:
			parties.append(spawn.id)
	var wins := 0
	for wind in parties:
		for mail in parties:
			var roster := []
			for spawn in data.spawns:
				var entry: Dictionary = spawn.duplicate(true)
				if entry.side == 0:
					entry.level = 3
					entry.gear = []
					if entry.id == wind:
						entry.gear.append("wind_charm")
					if entry.id == mail:
						entry.gear.append("iron_mail")
					entry.gear.append_array(_db.units[entry.unit].gear)
				roster.append(_db.resolve_unit(entry))
			var report := _play(data, roster, false)
			if report.is_empty():
				continue
			wins += int(report.result == "win")
			print("keep wind=%s iron=%s %s actions=%d combos=%d" % [
				wind, mail, report.result, report.actions.size(), report.combos])
	print("keep rewards: %d/%d combinations won" % [wins, parties.size() ** 2])


func _stats(label: String) -> void:
	print("%s plans=%d avg=%.3f ms max=%.3f ms" % [label, _decisions,
		_elapsed * 0.001 / maxi(1, _decisions), _slowest * 0.001])
	_decisions = 0
	_elapsed = 0
	_slowest = 0


func _fail(id: String, detail: String) -> Dictionary:
	_failures += 1
	push_error("%s: %s" % [id, detail])
	return {}


func _play(data: Dictionary, roster: Array, trace: bool) -> Dictionary:
	var sim := Battle.new()
	sim.setup(data, roster, _db.skills)
	var actions := []
	var waits := 0
	var combos := 0
	if sim.result != "":
		return _fail(data.id, "invalid setup: " + sim.reason)
	while sim.result == "" and actions.size() < 500:
		var actor: Dictionary = sim.units[sim.active]
		var time := sim.clock
		var snapshot := [sim.units, sim.active, time, sim.turn, sim.events].duplicate(true)
		var forecast := sim.timeline(5)
		var start := Time.get_ticks_usec()
		var plan := sim.plan_ai()
		var elapsed := Time.get_ticks_usec() - start
		_decisions += 1
		_elapsed += elapsed
		_slowest = maxi(_slowest, elapsed)
		var label := "%s #%d %s" % [data.id, sim.turn, actor.id]
		if [sim.units, sim.active, sim.clock, sim.turn, sim.events] != snapshot:
			return _fail(label, "planning changed state")
		if forecast.is_empty() or forecast[0] != {"id": actor.id, "time": time}:
			return _fail(label, "inconsistent timeline")
		if trace:
			print("%s t=%d %s -> %s, %s %s" % [label, time, actor.pos, plan.dest, plan.skill, plan.target])
		if not sim.reachable().has(plan.dest):
			return _fail(label, "unreachable " + str(plan))
		var projected := sim.preview_from(actor.id, plan.skill, plan.dest, plan.target)
		if plan.dest != actor.pos and not sim.move_to(plan.dest):
			return _fail(label, "illegal move " + str(plan))
		if plan.skill == "":
			waits += 1
			if not sim.wait_turn():
				return _fail(label, "illegal wait")
		else:
			if projected.is_empty() or projected != sim.preview(plan.skill, plan.target):
				return _fail(label, "preview changed after move")
			if plan.target not in sim.targets(plan.skill) or not sim.act(plan.skill, plan.target):
				return _fail(label, "illegal cast " + str(plan))
			for hit in projected:
				if hit not in sim.events:
					return _fail(label, "preview disagrees with effects")
				combos += int(hit.combo)
		if sim.clock < time or sim.can_undo or sim.moved:
			return _fail(label, "action not committed")
		var expected := {}
		for unit in snapshot[0].values():
			expected[unit.id] = [unit.hp, unit.shield]
		for event in sim.events:
			var stats: Array = expected[event.id]
			match event.type:
				"damage":
					stats[0] -= event.amount
					stats[1] -= event.get("absorbed", 0)
				"heal":
					stats[0] += event.amount
				"guard":
					stats[1] += event.amount
		for unit in sim.units.values():
			if [unit.hp, unit.shield] != expected[unit.id] or unit.hp < 0 or unit.hp > unit.max_hp:
				return _fail(label, "event accounting for " + unit.id)
			if (sim.unit_at(unit.pos) == unit.id) != (unit.hp > 0):
				return _fail(label, "occupancy mismatch")
		actions.append([actor.id, time, plan, sim.events])
	if sim.result == "":
		return _fail(data.id, "unfinished after 500 actions")
	var hp := {}
	for unit in sim.units.values():
		hp[unit.id] = unit.hp
	return {"result": sim.result, "reason": sim.reason, "actions": actions, "clock": sim.clock,
		"hp": hp, "combos": combos, "waits": waits}


func _stress() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19830725
	var templates: Array = Catalog.ART_IDS
	var terrains := "......dsbg#~tr"
	var wins := 0
	var losses := 0
	for i in 24:
		var n := 18 if i == 23 else rng.randi_range(7, 12)
		var size := 32 if i == 23 else rng.randi_range(4, 12)
		var rows := []
		var cells := []
		for y in n:
			var row := ""
			for x in n:
				var tile := terrains[rng.randi_range(0, terrains.length() - 1)]
				if x == y:
					tile = "."
				if tile not in "~#tr":
					cells.append(Vector2i(x, y))
				row += tile
			rows.append(row)
		var data := {
			"id": "seed_%d" % i, "rows": rows, "target": cells[0], "limit": 100,
			"objective": ["eliminate", "capture", "leader"][i % 3],
		}
		var roster := []
		for j in size:
			var index := rng.randi_range(0, cells.size() - 1)
			var spawn := {
				"id": "unit_%d" % j, "unit": templates[rng.randi_range(0, templates.size() - 1)],
				"pos": cells[index], "side": j % 2, "leader": j == 1, "level": rng.randi_range(1, 5),
			}
			cells.remove_at(index)
			roster.append(_db.resolve_unit(spawn))
		var report := _play(data, roster, false)
		if not report.is_empty():
			if report.result == "win":
				wins += 1
			else:
				losses += 1
	print("Generated 24 maps: %d wins %d losses" % [wins, losses])


## 编辑器上限的空旷地图。首位角色拥有全图移动力，队友可接招，测试候选动作较多的情况。
func _dense() -> void:
	var rows := []
	for _i in Maps.MAX_SIDE:
		rows.append(".".repeat(Maps.MAX_SIDE))
	var roster := []
	for i in Maps.UNIT_LIMIT:
		var pos := Vector2i(1 + (i % 8) * 2, 2 + floori(i / 8.0) * 4)
		var spawn := {
			"id": "unit_%d" % i, "pos": pos, "side": i % 2,
			"unit": "ranger" if i == 0 else ("captain" if i % 2 == 0 else "raider"),
			"bonus": {"mov": 99, "spd": 10 if i == 0 else 0},
		}
		roster.append(_db.resolve_unit(spawn))
	var sim := Battle.new()
	sim.setup({"rows": rows}, roster, _db.skills)
	var start := Time.get_ticks_usec()
	var plan := sim.plan_ai()
	var elapsed := Time.get_ticks_usec() - start
	print("Dense map origins=%d, plan=%.3f ms" % [sim.reachable().size(), elapsed * 0.001])
	if plan.skill == "" or (plan.dest != sim.units[sim.active].pos and not sim.move_to(plan.dest)):
		_fail("dense", "missing skill or illegal movement")
	elif not sim.act(plan.skill, plan.target):
		_fail("dense", "invalid cast")
