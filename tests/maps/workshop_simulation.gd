extends SceneTree
## 工坊推演应与逐步执行的实战 AI 完全一致。全程仅使用内存战役。

const Maps := preload("res://scripts/maps/map_library.gd")
const Catalog := preload("res://scripts/content/catalog.gd")
const Progress := preload("res://scripts/content/progress.gd")
const Encounter := preload("res://scripts/combat/encounter.gd")
const Simulation := preload("res://scripts/ui/workshop/simulation.gd")

var db := Catalog.new()
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	_check(await _exercise() == true, "simulation test returned")
	print("Workshop simulation: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _finish(run: Simulation) -> bool:
	var frames := 0
	var max_jump := 0
	while run.status == "running" and frames < 360:
		var before := run.actions
		run.advance()
		run.advance()
		await process_frame
		max_jump = maxi(max_jump, run.actions - before)
		frames += 1
	_check(max_jump <= Simulation.BATCH_STEPS, "one bounded batch per frame")
	_check(run._task == -1, "worker collected")
	return run.status != "running"


func _exercise() -> bool:
	for id in Maps.CONTRACTS:
		var map := Maps.builtin(id)
		var original := map.duplicate(true)
		var run := Simulation.new(map, db)
		_check(run._flow.test and run._flow._progress._path == "", "isolated campaign " + id)
		_check(await _finish(run), "finished " + id)
		var actual := Encounter.new()
		actual.start({"test": true, "map": map}, db, Progress.new(db, ""))
		actual.set_auto(true)
		for i in 2 * Simulation.ACTION_CAP:
			actual.step(3.0)
			actual.settle()
			if actual.stalemate or not actual.outcome.is_empty():
				break
		_check(run.status == actual.sim.result and run.reason == actual.sim.reason, "battle outcome " + id)
		_check(run.actions == actual.sim.turn and run.clock == actual.sim.clock, "elapsed actions and ticks " + id)
		_check(run.kills == actual.kills and run.combos == actual.combo_count, "kills and combos " + id)
		var living := [[], []]
		var leaders := []
		for unit in actual.sim.units.values():
			if unit.hp > 0:
				living[unit.side].append({"id": unit.id, "hp": unit.hp, "pos": unit.pos})
			if unit.leader and unit.side == 1:
				leaders.append({"id": unit.id, "hp": unit.hp})
		_check(run.survivors == living and run.leaders == leaders, "survivors and leaders " + id)
		_check(map == original and not run._flow.outcome.saved and run._flow._progress.cleared.is_empty(), "no map or campaign writes " + id)
		print("%s %s, %d actions, %d ticks, %d kills, %d combos" % [id, run.status, run.actions, run.clock, run.kills, run.combos])

	var separated := Maps.empty(5, 5)
	separated.rows = ["..~..", "..~..", "..~..", "..~..", "..~.."]
	separated.spawns = [
		{"id": "a", "unit": "captain", "side": 0, "pos": Vector2i.ZERO, "level": 1, "leader": false},
		{"id": "b", "unit": "raider", "side": 1, "pos": Vector2i(4, 4), "level": 1, "leader": true},
	]
	var stalled := Simulation.new(separated, db)
	_check(await _finish(stalled) and stalled.status == "stalemate" and stalled.actions <= 15, "islands stop in stalemate")
	var capped := Simulation.new(separated, db, 3)
	_check(await _finish(capped) and capped.status == "capped" and capped.actions == 3, "safety cap is not a defeat")
	separated.limit = 1
	var limited := Simulation.new(separated, db)
	_check(await _finish(limited) and limited.status == "lose" and limited.actions == 1, "scenario limit is a defeat")
	separated.objective = "capture"
	separated.target = Vector2i(1, 0)
	separated.spawns[0].bonus = {"spd": 99}
	var flag := Simulation.new(separated, db)
	_check(await _finish(flag) and flag.status == "win" and flag.actions == 1 and flag.kills == 0, "moving to flag wins on last action")
	_check(flag.survivors[0][0].pos == separated.target and flag.leaders[0].hp > 0, "result retains final formation")
	separated.objective = "leader"
	separated.spawns[1].pos = Vector2i(1, 0)
	separated.spawns[0].bonus.atk = 99
	separated.spawns.append({"id": "c", "unit": "raider", "side": 1, "pos": Vector2i(4, 4), "level": 1, "leader": false})
	var slain := Simulation.new(separated, db)
	_check(await _finish(slain) and slain.status == "win" and slain.leaders[0].hp == 0, "kill leader")
	_check(slain.kills == 1 and slain.survivors[1].size() == 1 and slain.survivors[1][0].id == "c", "despite identical template only leader fell")
	var bad := Simulation.new(Maps.empty(), db)
	_check(bad.status == "error" and not bad.reason.is_empty() and bad._task == -1, "invalid map has a useful error")
	return true
