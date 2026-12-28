extends SceneTree
## 独立规则回归测试。运行 godot --headless --path . --script res://tests/combat/run.gd

const Battle := preload("res://scripts/combat/battle.gd")
const SKILLS := {
	"strike": {"power": 0},
	"heavy": {"power": 3},
	"risk": {"target": "self", "power": 200},
	"shot": {"min_range": 2, "max_range": 5},
	"sprint": {"delay": 50},
	"aim": {"apply": "mark", "max_range": 5},
	"finisher": {"consume": "mark", "combo_power": 6, "combo_delay": 30, "cooldown": 2},
	"bash": {"apply": "break", "push": 2},
	"shove": {"push": 2, "radius": 1, "max_range": 4},
	"pierce": {"consume": "break", "combo_power": 4, "max_range": 6},
	"curse": {"apply": "slow", "max_range": 5},
	"ignite": {"apply": "burn", "max_range": 5},
	"blast": {"radius": 2, "max_range": 5, "consume": "mark", "combo_power": 6},
	"ward": {"kind": "guard", "target": "ally", "min_range": 0, "max_range": 3,
		"radius": 1, "power": 5, "cooldown": 2},
	"brace": {"kind": "guard", "target": "self", "power": 7, "apply": "guard"},
	"heal": {"kind": "heal", "target": "ally", "min_range": 0, "max_range": 3, "power": 4},
	"arc": {"max_range": 6, "los": false},
}

var checks := 0
var failures := 0


func _initialize() -> void:
	_initiative()
	_movement()
	_sight()
	_combo()
	_pushes()
	_support()
	_expiration()
	_burn()
	_endings()
	_invalid()
	_ai()
	print("Combat tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _unit(id: String, side: int, x: int, y := 0, speed := 10, skills := ["strike"],
		hp := 40, move := 3) -> Dictionary:
	return {
		"id": id, "side": side, "pos": Vector2i(x, y), "leader": false,
		"skills": skills, "hp": hp, "max_hp": hp, "atk": 8, "def": 3, "spd": speed, "mov": move,
	}


func _battle(rows: Array, roster: Array, extra := {}) -> RefCounted:
	var map := {"width": rows[0].length(), "height": rows.size(), "rows": rows}
	map.merge(extra, true)
	var sim := Battle.new()
	sim.setup(map, roster, SKILLS)
	return sim


func _state(sim) -> Array:
	return [sim.units, sim.active, sim.clock, sim.turn, sim.result, sim.reason, sim.moved,
		sim.can_undo, sim.events, sim.reachable(), sim.timeline(8)].duplicate(true)


func _initiative() -> void:
	var sim := _battle(["..."], [_unit("a", 0, 0, 0, 20, ["sprint"]), _unit("b", 1, 1)])
	_check(sim.active == "a" and sim.clock == 50 and sim.turn == 1, "first action")
	var forecast := [{"id": "a", "time": 50}, {"id": "a", "time": 100}, {"id": "b", "time": 100}]
	_check(sim.timeline(3) == forecast, "stable spawn order for ties")
	_check(sim.timeline(-5) == [] and sim.timeline(0) == [], "empty timeline")
	_check(sim.act("sprint", Vector2i(1, 0)), "fast attack")
	_check(sim.active == "a" and sim.clock == 75 and sim.turn == 2, "consecutive action")
	_check(sim.wait_turn() and sim.active == "b" and sim.clock == 100, "advance")
	_check(sim.effective("a", "def") == 5 and sim.units.a.statuses.guard == 1, "defend by waiting")
	_check(sim.act("strike", Vector2i.ZERO) and sim.units.a.hp == 37, "wait mitigation")
	_check(sim.act("sprint", Vector2i.RIGHT) and sim.effective("a", "def") == 3, "wait expires")


func _movement() -> void:
	var sim := _battle([".ggg...", "...#...", ".~....."], [
		_unit("a", 0, 0, 0, 10, ["strike"], 40, 7), _unit("b", 1, 6), _unit("c", 0, 0, 2),
	])
	var routes: Dictionary = sim.reachable()
	_check(routes[Vector2i.ZERO] == 0 and routes[Vector2i.RIGHT] == 2, "bush entry")
	_check(not routes.has(Vector2i(0, 2)) and not routes.has(Vector2i(6, 0)), "occupied cells")
	_check(not routes.has(Vector2i(1, 2)) and not routes.has(Vector2i(3, 1)), "solid and water")
	_check(sim.path_to(Vector2i(-1, 0)) == [] and sim.path_to(Vector2i.ZERO) == [Vector2i.ZERO], "path bounds")
	_check(not sim.move_to(Vector2i.ZERO) and not sim.undo_move(), "cannot spend move on origin")
	var end := Vector2i(2, 1)
	var path := [Vector2i.ZERO, Vector2i.DOWN, Vector2i(1, 1), end]
	_check(sim.path_to(end) == path and routes[end] == 3, "least-cost walk")
	_check(sim.move_to(end) and sim.units.a.pos == end and sim.moved and sim.can_undo, "move")
	_check(sim.events == [{"type": "move", "id": "a", "path": path}], "move event")
	_check(sim.unit_at(Vector2i.ZERO) == "" and sim.unit_at(end) == "a", "move occupancy")
	_check(sim.reachable() == {end: 0} and not sim.move_to(Vector2i.DOWN), "move at most once")
	_check(sim.undo_move() and not sim.moved and not sim.can_undo, "undo")
	path.reverse()
	_check(sim.events[0].path == path and sim.unit_at(end) == "" and sim.unit_at(Vector2i.ZERO) == "a", "undo path")
	_check(sim.move_to(Vector2i.RIGHT) and sim.effective("a", "def") == 4, "bush defense")
	_check(sim.wait_turn() and not sim.undo_move() and not sim.moved, "commit move")
	sim = _battle([".ggg..", "......"], [_unit("a", 0, 0, 0, 10, ["strike"], 40, 6), _unit("b", 1, 5)])
	_check(sim.reachable()[Vector2i(4, 0)] == 6 and sim.path_to(Vector2i(4, 0)).size() == 7, "longer path saves bush cost")
	sim = _battle(["..."], [_unit("a", 0, 0), _unit("b", 1, 1)])
	_check(sim.reachable().size() == 1 and sim.path_to(Vector2i(2, 0)).is_empty(), "cannot cross an occupied cell")


func _sight() -> void:
	var sim := _battle([".~..t.", ".#...r", ".t#...", "......"], [
		_unit("a", 0, 0, 0, 10, ["shot", "arc"]), _unit("b", 1, 3),
		_unit("c", 0, 2), _unit("d", 1, 5),
	])
	_check(sim.targets("shot") == [Vector2i(3, 0)], "water and intervening units allow shots")
	_check(sim.targets("arc") == [Vector2i(3, 0), Vector2i(5, 0)], "ignore solid cover when configured")
	_check(not sim.has_los(Vector2i.ZERO, Vector2i(5, 0)), "tree blocks")
	_check(not sim.has_los(Vector2i(3, 1), Vector2i(5, 1)), "ruin blocks endpoint")
	_check(not sim.has_los(Vector2i(0, 1), Vector2i(3, 1)), "rock blocks")
	_check(not sim.has_los(Vector2i(-1, 0), Vector2i.ONE), "off board")
	_check(sim.has_los(Vector2i(1, 0), Vector2i(2, 1)), "single corner")
	_check(not sim.has_los(Vector2i(0, 2), Vector2i(2, 0)), "blocked diagonal")
	_check(Vector2i.RIGHT not in sim.skill_cells("shot") and Vector2i(2, 0) in sim.skill_cells("shot"), "minimum range")
	_check(sim.skill_cells_from("b", "strike", Vector2i(3, 1)).has(Vector2i(3, 0)), "inspect enemy")
	_check(sim.skill_cells_from("b", "strike", Vector2i.ZERO) == [], "occupied origin")
	for y in 4:
		for x in 6:
			for v in 4:
				for u in 6:
					var a := Vector2i(x, y)
					var b := Vector2i(u, v)
					_check(sim.has_los(a, b) == sim.has_los(b, a), "LOS symmetry %s %s" % [a, b])
	sim = _battle([".#", "r."], [_unit("a", 0, 0), _unit("b", 1, 1, 1)])
	_check(not sim.has_los(Vector2i.ZERO, Vector2i.ONE), "cannot fire between two touching blockers")


func _combo() -> void:
	var sim := _battle(["sg...", "....."], [
		_unit("a", 0, 0, 0, 10, ["aim", "blast"]), _unit("c", 0, 1, 1, 10, ["finisher", "strike"]),
		_unit("b", 1, 1), _unit("d", 1, 2),
	])
	var before := _state(sim)
	var shot: Array = sim.preview("aim", Vector2i.RIGHT)
	_check(shot.size() == 1 and shot[0].amount == 5 and shot[0].applied == "mark", "high ground and bush")
	_check(sim.preview_from("a", "aim", Vector2i(0, 1), Vector2i.RIGHT)[0].amount == 4, "moved preview uses new terrain")
	_check(sim.preview("aim", Vector2i.ONE) == [] and _state(sim) == before, "preview is pure")
	_check(sim.act("aim", Vector2i.RIGHT) and sim.events == shot, "aim preview equals event")
	_check(sim.units.b.statuses.mark == 2 and sim.active == "c", "mark applied")
	var area: Array = sim.preview_from("a", "blast", Vector2i.ZERO, Vector2i.RIGHT)
	_check(area.size() == 2 and area[0].combo and area[0].amount == 11 and not area[1].combo, "per-target combo")
	_check(area[1].amount == 6 and sim.units.b.statuses.mark == 2, "no splash to ally or premature consume")
	var combo: Array = sim.preview("finisher", Vector2i.RIGHT)
	_check(combo[0].amount == 10 and combo[0].consumed == "mark" and combo[0].delay == 30, "finisher preview")
	_check(sim.act("finisher", Vector2i.RIGHT) and sim.events == combo, "finisher preview equals event")
	_check(sim.units.b.hp == 25 and sim.units.b.statuses == {} and sim.units.b.time == 130, "combo damage and delay")
	_check(sim.active == "d" and sim.units.c.cooldowns == {"finisher": 2}, "delayed turn and cooldown")
	for n in [2, 1, 0]:
		for _step in 4:
			if sim.active == "c":
				break
			sim.wait_turn()
		_check(sim.active == "c" and sim.units.c.cooldowns.get("finisher", 0) == n, "cooldown tick %d" % n)
		_check(sim.is_ready("finisher") == (n == 0), "ready %d" % n)
		_check(sim.skill_cells("finisher").has(Vector2i.RIGHT), "cooldown keeps geometry")
		if n > 0:
			before = _state(sim)
			_check(sim.targets("finisher") == [] and not sim.act("finisher", Vector2i.RIGHT), "cooldown rejects cast")
			_check(before == _state(sim), "cooldown attempt leaves state")
			sim.wait_turn()
	_check(sim.act("finisher", Vector2i.RIGHT) and not sim.events[0].combo, "consumption permanent")


func _pushes() -> void:
	var sim := _battle(["....#."], [
		_unit("a", 0, 0, 0, 10, ["bash"]), _unit("c", 0, 5, 0, 10, ["pierce"]), _unit("b", 1, 1),
	])
	var hit: Dictionary = sim.preview("bash", Vector2i.RIGHT)[0]
	_check(hit.to == Vector2i(3, 0) and not hit.blocked, "full push preview")
	_check(sim.act("bash", Vector2i.RIGHT) and sim.events[0] == hit, "bash")
	_check(sim.events[1] == {"type": "push", "id": "b", "from": Vector2i.RIGHT, "to": hit.to}, "push event")
	_check(sim.unit_at(hit.to) == "b" and sim.unit_at(Vector2i.RIGHT) == "", "push occupancy")
	_check(sim.effective("b", "def") == 1 and sim.units.b.statuses["break"] == 2, "break defense")
	_check(not sim.act("pierce", hit.to), "push moved target behind cover")
	sim = _battle(["......"], [
		_unit("a", 0, 0, 0, 10, ["bash"]), _unit("c", 0, 5, 0, 10, ["pierce"]), _unit("b", 1, 1),
	])
	sim.act("bash", Vector2i.RIGHT)
	_check(sim.act("pierce", hit.to) and sim.events[0].amount == 11 and sim.events[0].combo, "defense before consumption")
	_check(sim.effective("b", "def") == 3, "break consumed")
	for row in ["...#", "...~", "...t", "...r", "..."]:
		sim = _battle([row], [_unit("a", 0, 0, 0, 10, ["bash"]), _unit("b", 1, 1)])
		hit = sim.preview("bash", Vector2i.RIGHT)[0]
		_check(hit.to == Vector2i(2, 0) and hit.blocked, "partial push %s" % row)
		_check(sim.act("bash", Vector2i.RIGHT) and sim.unit_at(hit.to) == "b", "partial push commit")
	sim = _battle(["....."], [
		_unit("a", 0, 0, 0, 10, ["bash", "shove"]), _unit("b", 1, 1), _unit("d", 1, 2),
	])
	hit = sim.preview("bash", Vector2i.RIGHT)[0]
	_check(hit.to == Vector2i.RIGHT and hit.blocked, "living blocker")
	var hits: Array = sim.preview("shove", Vector2i.RIGHT)
	_check(hits.size() == 2 and hits[0].id == "d" and hits[0].to == Vector2i(4, 0), "push farthest first")
	_check(hits[1].to == Vector2i(3, 0) and sim.act("shove", Vector2i.RIGHT), "push into freed cell")
	_check(sim.unit_at(Vector2i(4, 0)) == "d" and sim.unit_at(Vector2i(3, 0)) == "b", "chain occupancy")
	sim = _battle(["....."], [
		_unit("a", 0, 0, 0, 10, ["shove"]), _unit("b", 1, 1), _unit("d", 1, 2, 0, 10, ["strike"], 2),
	])
	hits = sim.preview("shove", Vector2i.RIGHT)
	_check(hits[0].kill and hits[0].amount == 2 and hits[1].to == Vector2i(3, 0), "dead body does not block")
	_check(sim.act("shove", Vector2i.RIGHT) and sim.events[1] == {"type": "death", "id": "d"}, "death event")
	_check(sim.units.d.hp == 0 and sim.unit_at(Vector2i(2, 0)) == "" and sim.active == "b", "dead excluded")
	sim = _battle(["....", "...."], [_unit("a", 0, 0, 0, 10, ["shove"]), _unit("b", 1, 1, 1)])
	_check(sim.preview("shove", Vector2i.ONE)[0].to == Vector2i(3, 1), "diagonal horizontal tie")


func _support() -> void:
	var sim := _battle(["...."], [
		_unit("a", 0, 0, 0, 10, ["ward", "heal", "brace", "strike"]),
		_unit("b", 1, 2, 0, 10, ["strike", "aim"]), _unit("c", 0, 1),
	])
	_check(sim.targets("heal") == [Vector2i.ZERO, Vector2i.RIGHT], "ally includes self")
	_check(sim.targets("brace") == [Vector2i.ZERO] and sim.preview("brace", Vector2i.RIGHT) == [], "self only")
	_check(sim.preview_from("a", "ward", Vector2i(3, 0), Vector2i.ZERO) == [], "virtual origin vacated")
	var hypothetical: Array = sim.preview_from("a", "ward", Vector2i(3, 0), Vector2i.RIGHT)
	_check(hypothetical.size() == 1 and hypothetical[0].id == "c", "virtual caster outside area")
	var ward: Array = sim.preview("ward", Vector2i.RIGHT)
	_check(ward.size() == 2 and ward[0].amount == 5 and ward[1].amount == 5, "friendly shield area")
	_check(sim.act("ward", Vector2i.RIGHT) and sim.units.a.shield == 5 and sim.units.c.shield == 5, "ward commit")
	_check(sim.units.b.shield == 0 and sim.effective("a", "def") == 3, "shield separate from guard")
	var shot: Dictionary = sim.preview("aim", Vector2i.ZERO)[0]
	_check(shot.absorbed == 5 and shot.amount == 0 and not shot.kill, "fully absorbed")
	_check(sim.act("aim", Vector2i.ZERO) and sim.units.a.shield == 0 and sim.units.a.hp == 40, "shield spent")
	sim.wait_turn()
	_check(sim.preview("heal", Vector2i.ZERO)[0].amount == 0, "full health cap")
	_check(sim.act("brace", Vector2i.ZERO) and sim.units.a.statuses.guard == 2, "own buff full duration")
	_check(sim.effective("a", "def") == 5 and sim.units.a.shield == 7, "guard defense and shield")
	_check(sim.act("aim", Vector2i.ZERO) and sim.events[0].absorbed == 3 and sim.units.a.shield == 4, "guard before shield")
	var ally := _unit("c", 0, 1)
	ally.hp = 33
	sim = _battle(["...."], [_unit("a", 0, 0, 0, 10, ["heal"]), _unit("b", 1, 3), ally])
	_check(sim.preview("heal", Vector2i.RIGHT)[0].amount == 7, "no overheal")
	_check(sim.act("heal", Vector2i.RIGHT) and sim.units.c.hp == 40 and sim.events[0].amount == 7, "healing amount")


func _expiration() -> void:
	for pair in [["aim", "mark"], ["bash", "break"], ["curse", "slow"]]:
		var sim := _battle([".."], [_unit("a", 0, 0, 0, 10, [pair[0]]), _unit("b", 1, 1)])
		_check(sim.act(pair[0], Vector2i.RIGHT) and sim.units.b.statuses[pair[1]] == 2, "applied %s" % pair[1])
		if pair[1] == "slow":
			_check(sim.effective("b", "spd") == 7, "slow speed")
			var expected := [100, 200, 243, 300, 386, 400, 486, 500, 586, 600]
			_check(sim.timeline(10).map(func(row): return row.time) == expected, "timeline models slow expiry")
		_check(sim.act("strike", Vector2i.ZERO) and sim.units.b.statuses[pair[1]] == 1, "first action tick")
		_check(sim.wait_turn() and sim.units.b.statuses[pair[1]] == 1 and sim.active == "b", "other action does not tick")
		_check(sim.act("strike", Vector2i.ZERO) and not sim.units.b.statuses.has(pair[1]), "second action expires")
		_check(sim.effective("b", "spd") == 10 and sim.effective("b", "def") == 3, "effective reset")


func _burn() -> void:
	var sim := _battle([".."], [_unit("a", 0, 0, 0, 10, ["ignite"]), _unit("b", 1, 1)])
	sim.act("ignite", Vector2i.RIGHT)
	_check(sim.units.b.hp == 32 and sim.events[1].source == "burn", "burn starts before command")
	sim.wait_turn()
	sim.wait_turn()
	_check(sim.units.b.hp == 29 and sim.events[1].amount == 3, "burn on second turn")
	sim.wait_turn()
	sim.wait_turn()
	_check(sim.units.b.hp == 29 and sim.events.size() == 1 and not sim.units.b.statuses.has("burn"), "burn expired")
	sim = _battle(["..."], [
		_unit("a", 0, 0, 0, 10, ["ignite"]), _unit("b", 1, 1, 0, 10, ["strike"], 7), _unit("d", 1, 2),
	])
	sim.act("ignite", Vector2i.RIGHT)
	_check(sim.events[1].amount == 2 and sim.events[2].type == "death", "burn clamps to remaining hp")
	_check(sim.active == "d" and sim.turn == 2 and sim.unit_at(Vector2i.RIGHT) == "", "burn skips dead without extra command")
	sim = _battle([".."], [_unit("a", 0, 0, 0, 10, ["ignite"]), _unit("b", 1, 1, 0, 10, ["strike"], 8)])
	sim.act("ignite", Vector2i.RIGHT)
	_check(sim.result == "win" and sim.active == "" and sim.timeline(5).is_empty(), "burn finishes battle")
	_check(sim.turn == 1, "fatal start effect costs no command")
	sim = _battle([".."], [_unit("a", 0, 0, 0, 10, ["ignite"]), _unit("b", 1, 1, 0, 10, ["strike"], 11)])
	sim.act("ignite", Vector2i.RIGHT)
	_check(sim.timeline(6) == [{"id": "b", "time": 100}, {"id": "a", "time": 200}], "timeline stops at fatal burn")
	sim = _battle([".."], [_unit("a", 0, 0, 0, 10, ["brace"]), _unit("b", 1, 1, 0, 10, ["ignite"])])
	sim.act("brace", Vector2i.ZERO)
	sim.act("ignite", Vector2i.ZERO)
	_check(sim.units.a.hp == 37 and sim.units.a.shield == 4, "burn ignores remaining shield")


func _endings() -> void:
	var leader := _unit("b", 1, 1, 0, 10, ["strike"], 3)
	leader.leader = true
	var sim := _battle(["..."], [_unit("a", 0, 0), leader, _unit("d", 1, 2)], {"objective": "leader", "limit": 1})
	_check(sim.act("strike", Vector2i.RIGHT) and sim.result == "win" and sim.units.d.hp == 40, "leader on last action")
	_check(sim.turn == 1 and not sim.reason.is_empty() and sim.timeline(5) == [], "terminal fields")
	var before := _state(sim)
	_check(not sim.move_to(Vector2i.RIGHT) and not sim.undo_move() and not sim.wait_turn(), "terminal movement locked")
	_check(not sim.act("strike", Vector2i.RIGHT) and sim.preview("strike", Vector2i.RIGHT) == [], "terminal casts locked")
	_check(sim.plan_ai().skill == "" and _state(sim) == before, "terminal AI safe")
	var capture := {"objective": "capture", "target": Vector2i.RIGHT, "limit": 1}
	sim = _battle(["...."], [_unit("a", 0, 0), _unit("b", 1, 3)], capture)
	_check(sim.timeline(10).size() == 1 and sim.move_to(Vector2i.RIGHT) and sim.result == "", "capture only at end of action")
	_check(sim.undo_move() and sim.move_to(Vector2i.RIGHT) and sim.wait_turn() and sim.result == "win", "capture by wait")
	sim = _battle(["..."], [_unit("a", 0, 1), _unit("b", 1, 2)], capture)
	_check(sim.result == "" and sim.act("strike", Vector2i(2, 0)) and sim.result == "win", "capture by skill")
	sim = _battle(["..."], [_unit("a", 0, 0), _unit("b", 1, 1, 0, 11)], capture)
	_check(sim.wait_turn() and sim.result == "lose" and sim.turn == 1, "enemy cannot capture, limit defeats")
	sim = _battle(["..."], [_unit("a", 0, 0), leader], {"objective": "capture", "target": Vector2i(2, 0)})
	_check(sim.act("strike", Vector2i.RIGHT) and sim.result == "win", "elimination overrides capture")
	sim = _battle([".."], [_unit("a", 0, 0, 0, 10, ["strike"], 1), _unit("b", 1, 1, 0, 11)])
	_check(sim.act("strike", Vector2i.ZERO) and sim.result == "lose" and sim.units.a.hp == 0, "defeat")
	_check(_battle([".."], [_unit("a", 0, 0)]).result == "win", "no enemy")
	_check(_battle([".."], [_unit("b", 1, 1)]).result == "lose", "no ally")


func _invalid() -> void:
	var sim := Battle.new()
	_check(sim.reachable() == {} and sim.plan_ai().skill == "" and not sim.wait_turn(), "unconfigured query")
	var roster := [_unit("a", 0, 0), _unit("b", 1, 2)]
	var packed := _unit("a", 0, 0)
	packed.skills = PackedStringArray(["strike"])
	sim.setup({"rows": PackedStringArray(["..."])}, [packed, roster[1]], SKILLS)
	_check(sim.is_ready("strike") and sim.in_bounds(Vector2i(2, 0)), "packed data")
	var map := {"rows": ["..."]}
	var skills := SKILLS.duplicate(true)
	var inputs := [map, roster, skills].duplicate(true)
	sim.setup(map, roster, skills)
	_check(sim.move_to(Vector2i.RIGHT), "valid setup")
	var before := _state(sim)
	_check(sim.preview("shot", Vector2i(2, 0)) == [] and sim.skill_cells("shot") == [], "unequipped skill")
	_check(not sim.act("bad", Vector2i(2, 0)) and not sim.act("strike", Vector2i.ZERO), "unknown and empty")
	_check(not sim.act("strike", Vector2i.RIGHT) and not sim.move_to(Vector2i(2, 0)), "wrong side and occupancy")
	_check(sim.targets("bad") == [] and sim.reachable("bad") == {} and sim.effective("bad", "spd") == 0, "unknown IDs")
	_check(sim.skill_cells_from("bad", "strike", Vector2i.ZERO) == [] and sim.effective("a", "bad") == 0, "invalid queries")
	_check(_state(sim) == before, "invalid command leaves prior events and state")
	_check([map, roster, skills] == inputs, "caller owns inputs")
	map.rows[0] = "###"
	roster[0].skills.clear()
	skills.strike.power = 1000
	_check(sim.is_walkable(Vector2i.ZERO) and sim.preview("strike", Vector2i(2, 0))[0].amount == 5, "simulation owns copies")
	sim.setup({"rows": ["..."]}, inputs[1], SKILLS)
	_check(not sim.moved and sim.events == [] and sim.clock == 100 and sim.active == "a", "setup reset")
	for bad_map in [{}, {"rows": null}, {"rows": ["..", "."]}, {"rows": [1]},
			{"rows": ["..."], "width": 4}, {"rows": ["..."], "height": "1"},
			{"rows": ["..?"]}, {"rows": ["..."], "objective": "bogus"}, {"rows": ["..."], "objective": "leader"},
			{"rows": ["..."], "limit": -1}, {"rows": ["..."], "objective": "capture", "target": 0}]:
		sim.setup(bad_map, inputs[1], SKILLS)
		_check(sim.result == "lose" and sim.active == "" and not sim.wait_turn(), "invalid map %s" % [bad_map])
	for bad in [{}, null, _unit("a", 1, 1), _unit("b", 1, 0), _unit("b", 1, 3),
			_unit("b", 1, 1, 0, 0), _unit("b", 1, 1, 0, 10, [null])]:
		sim.setup({"rows": ["..."]}, [_unit("a", 0, 0), bad], SKILLS)
		_check(sim.result == "lose" and sim.units == {} and sim.unit_at(Vector2i.ZERO) == "", "reject bad unit")
	for bad in [null, {"power": "5"}, {"delay": 0}, {"kind": "bad"}, {"consume": "bad"}, {"min_range": 4}]:
		sim.setup({"rows": ["..."]}, inputs[1], {"strike": bad})
		_check(not sim.is_ready("strike") and sim.plan_ai().skill == "", "bad skills disabled")


func _ai() -> void:
	var sim := _battle([".#...", ".#...", ".#...", "....."], [_unit("a", 0, 0), _unit("b", 1, 2)])
	var before := _state(sim)
	var plan: Dictionary = sim.plan_ai()
	_check(plan.dest == Vector2i(0, 3) and plan.skill == "", "AI detour")
	_check(plan == sim.plan_ai() and _state(sim) == before, "planning pure and repeatable")
	sim = _battle(["....."], [_unit("a", 0, 0), _unit("b", 1, 1)], {"objective": "capture", "target": Vector2i.ZERO})
	plan = sim.plan_ai()
	_check(plan.dest == Vector2i.ZERO and plan.skill == "strike", "AI holds objective while attacking")
	sim = _battle(["...~..."], [_unit("a", 0, 0, 0, 10, ["shot"]), _unit("b", 1, 6)])
	plan = sim.plan_ai()
	_check(plan.skill == "shot" and plan.dest.x > 0 and plan.dest.x < 3, "AI ranged over water")
	_check(sim.move_to(plan.dest) and sim.plan_ai().dest == plan.dest and sim.act(plan.skill, plan.target), "AI after moving")
	sim = _battle(["..."], [_unit("a", 0, 0, 0, 10, ["shot"]), _unit("b", 1, 1)])
	_check(sim.plan_ai().skill == "", "no room for minimum range")
	sim = _battle(["..~.."], [_unit("a", 0, 0), _unit("b", 1, 4)], {"limit": 3})
	_check(sim.plan_ai().skill == "", "disconnected safe")
	sim = _battle(["....."], [_unit("a", 0, 0), _unit("b", 1, 4)], {"objective": "capture", "target": Vector2i(2, 0)})
	_check(sim.plan_ai().dest == Vector2i(2, 0), "AI reaches open objective")
	sim = _battle(["..."], [
		_unit("a", 0, 0, 0, 10, ["aim", "heavy"]), _unit("c", 0, 2, 0, 10, ["finisher"]), _unit("b", 1, 1),
	])
	plan = sim.plan_ai()
	_check(plan.skill == "aim" and sim.act(plan.skill, plan.target), "AI sets up partner")
	plan = sim.plan_ai()
	_check(plan.skill == "finisher" and sim.act(plan.skill, plan.target) and sim.events[0].combo, "AI follows through")
	sim = _battle(["..#."], [
		_unit("a", 0, 0, 0, 10, ["aim", "heavy", "risk"]), _unit("c", 0, 3, 0, 10, ["finisher"]), _unit("b", 1, 1),
	])
	_check(sim.plan_ai().skill == "heavy", "AI avoids friendly fire and unreachable followups")
