extends RefCounted
## 管理一场战斗从输入、规则结算、过场到奖赏的生命周期。
## 操作者与 AI 走相同的命令接口。该层只向外发出表现信号，规则只依赖 battle.gd。

const Battle = preload("res://scripts/combat/battle.gd")
const Maps = preload("res://scripts/maps/map_library.gd")
const NONE := Vector2i(-1, -1)
const STATES := {"guard":"守备", "break":"破甲", "slow":"迟滞", "burn":"灼烧", "mark":"标记"}
const TYPES := {"damage":"伤害", "heal":"治疗", "guard":"护盾"}

signal walked(id: String, path: Array)
signal acted(id: String, action: Dictionary, target: Vector2i, before: Dictionary, events: Array)
signal turn_started(id: String)
signal finished(won: bool)

var sim := Battle.new()
var data: Dictionary
var timeline := []
var movement := {}
var journal := []
var test := false
var index := 0
var autoplay := false
var combo_count := 0
var kills := 0
var ally_loss := 0
var outcome := {}
var participants := []
var error := ""
var busy := false
var actor := ""
var stamp := 0
var round_no := 1
var _db
var _progress
var _next := ""
var _decision := {}
var _countdown := 0.0
var _stale := 0
var _last_formation := ""
var _stale_actors := {}
var stalemate := false

# 仅手动试战页面启用回溯。正式委托、无画面自动推演和一般单元测试均不创建历史。
const HISTORY_MAX := 32
var _capture_history := false
var _history: Array[Dictionary] = []


func start(info: Dictionary, catalog, progress) -> void:
	_db = catalog
	_progress = progress
	# 同一控制器可以在原地载入另一场试战，信号连接保持不变。
	journal = []
	outcome = {}
	participants = []
	error = ""
	actor = ""
	busy = false
	kills = 0
	combo_count = 0
	ally_loss = 0
	_next = ""
	movement.clear()
	timeline.clear()
	_history.clear()
	set_auto(false)
	index = info.get("index", 0)
	data = info.get("map", {}).duplicate(true)
	test = info.get("test", false)
	_capture_history = test and info.get("rewind", false)
	var validation := Maps.validate(data, catalog)
	if not validation.is_empty():
		error = validation[0]
		return
	if not test and (progress == null or index < 0 or index >= progress.book.ids().size() or index > progress.unlocked or data.id != progress.book.ids()[index]):
		error = "尚未解锁此委托"
		return
	var resolved := []
	for spawn in data.spawns:
		var unit: Dictionary = catalog.resolve_unit(spawn) if test else progress.resolve_unit(spawn)
		if unit.is_empty():
			error = "无法创建战斗单位"
			return
		if unit.side == 0 and unit.unit not in participants:
			participants.append(unit.unit)
		resolved.append(unit)
	sim.setup(data, resolved, catalog.skills)
	if sim.result != "":
		error = sim.reason
		return
	_begin()


func _begin() -> void:
	_decision = {}
	actor = sim.active
	round_no = sim.turn
	stamp = sim.clock
	timeline = sim.timeline(8)
	movement = sim.reachable()
	_countdown = 0.58
	if _capture_history and sim.units[actor].side == 0:
		if _history.size() >= HISTORY_MAX:
			_history.pop_front()
		# 记录行是追加后不再修改的值，仅复制数组，避免重复复制完整战报。
		_history.append({"turn":sim.turn, "state":sim.branch(), "journal":journal.duplicate(),
			"combo_count":combo_count, "kills":kills, "ally_loss":ally_loss})
	turn_started.emit(actor)


## 返回最近的我方行动起点。在移动后允许回到本次行动起点。
func previous_turn() -> int:
	if not _capture_history or busy:
		return -1
	for i in range(_history.size()-1, -1, -1):
		var n: int = _history[i].turn
		if n < sim.turn or sim.moved or sim.result != "":
			return n
	return -1


func can_rewind(turn: int) -> bool:
	if turn < 1 or not test or not _capture_history or busy:
		return false
	for record in _history:
		if record.turn == turn:
			return true
	return false


## 将状态、时钟、冷却、死亡、结算计数和战报一起回退。新操作从这里分支。
func rewind_to(turn: int) -> bool:
	if not can_rewind(turn):
		return false
	while _history.back().turn != turn:
		_history.pop_back()
	var chosen: Dictionary = _history.pop_back()
	sim = chosen.state
	journal = chosen.journal
	kills = chosen.kills
	combo_count = chosen.combo_count
	ally_loss = chosen.ally_loss
	outcome = {}
	_next = ""
	set_auto(false)
	_begin()
	return true


func ready_for_human() -> bool:
	return error == "" and actor != "" and not busy and not autoplay and sim.result == "" and sim.units[actor].side == 0


func step(delta: float) -> void:
	if error != "" or busy or not outcome.is_empty() or actor == "":
		return
	if ready_for_human():
		return
	_countdown -= delta
	if _countdown > 0:
		return
	if _decision.is_empty():
		_decision = sim.plan_ai()
		if _decision.dest != sim.units[actor].pos and not sim.moved and walk(_decision.dest):
			return
	if _decision.skill != "" and use(_decision.skill, _decision.target):
		return
	wait_action()


func set_auto(enabled: bool) -> void:
	autoplay = enabled
	_decision.clear()
	_countdown = 0.24
	_stale = 0
	_last_formation = ""
	_stale_actors.clear()
	stalemate = false


func walk(dest: Vector2i) -> bool:
	if busy or not sim.move_to(dest):
		return false
	busy = true
	_next = "moved"
	walked.emit(actor, sim.events[0].path)
	return true


func undo() -> bool:
	if busy or not sim.undo_move():
		return false
	busy = true
	_next = "moved"
	walked.emit(actor, sim.events[0].path)
	return true


func use(key: String, dest: Vector2i) -> bool:
	if busy or not _db.skills.has(key):
		return false
	var snapshot := sim.units.duplicate(true)
	if not sim.act(key, dest):
		return false
	_report(_db.skills[key], dest, snapshot)
	return true


func wait_action() -> bool:
	if busy or actor == "":
		return false
	var snapshot := sim.units.duplicate(true)
	if not sim.wait_turn():
		return false
	_report({}, snapshot[actor].pos, snapshot)
	return true


func _report(action: Dictionary, target: Vector2i, before: Dictionary) -> void:
	busy = true
	_next = "acted"
	var u: Dictionary = before[actor]
	var skill_name := str(action.get("name", "待机"))
	var entries := []
	var combo := false
	for e in sim.events:
		var receiver: String = before[e.id].name
		if TYPES.has(e.type):
			var part := "%s %s%d" % [receiver, {"guard":"盾+", "damage":"−", "heal":"+"}[e.type], e.amount]
			if e.get("source", "") == "burn":
				part += " 灼烧"
			if e.absorbed:
				part += " 格挡%d" % e.absorbed
			if e.combo:
				part += " 连招"
				combo = true
				if u.side == 0:
					combo_count += 1
			if e.kill:
				part += " 击倒"
			elif e.applied != "":
				part += " " + STATES.get(e.applied, "")
			if e.delay:
				part += " 延后%d刻" % e.delay
			entries.append(part)
		elif e.type == "wait":
			entries.append("获得守备")
		elif e.type == "push":
			entries.append(receiver + " 被击退")
		elif e.type == "death":
			if before[e.id].side == 1:
				kills += 1
			else:
				ally_loss += 1
	journal.append({"index":round_no, "stamp":stamp, "id":actor, "name":u.name, "art":u.art,
		"side":u.side, "skill":skill_name, "combo":combo, "description":"    ".join(entries)})
	if journal.size() > 256:
		journal.pop_front()
	acted.emit(actor, action, target, before, sim.events)


## 由视图在路径或动作动画完整播放后调用。快进、自动测试可直接调用。
func settle() -> void:
	if not busy:
		return
	busy = false
	if _next == "moved":
		movement = sim.reachable()
		_countdown = 0.20
		return
	if sim.result != "":
		_pay()
		return
	# 开放自制图可能被水完全分隔。自动演练在僵局时交还控制权，手动玩法不受影响。
	if autoplay:
		var positions := ""
		var living := 0
		for unit in sim.units.values():
			if unit.hp > 0:
				living += 1
				positions += "%s:%d@%s|" % [unit.id, unit.hp, unit.pos]
		if positions != _last_formation:
			_stale_actors.clear()
			_stale = 0
			_last_formation = positions
		else:
			_stale += 1
			# 先等低速单位真正行动过。仍有远程战技待冷却时也不能抢先中止。
			var waiting := false
			for key in sim.units[actor].cooldowns:
				var info: Dictionary = _db.skills[key]
				if info.kind == "damage" and info.target == "enemy":
					waiting = true
			if not waiting:
				_stale_actors[actor] = true
		if _stale >= maxi(10, living * 2) and _stale_actors.size() == living:
			stalemate = true
			autoplay = false
			_stale = 0
	_begin()


func _pay() -> void:
	if not outcome.is_empty():
		return
	actor = ""
	autoplay = false
	timeline = []
	movement = {}
	var won := sim.result == "win"
	if test:
		outcome = {"xp":0, "leveled":[], "reward":"", "first":false, "saved":false, "medals":0}
	else:
		outcome = _progress.finish_contract(index, won, kills, participants, data.reward)
	finished.emit(won)


func danger(id: String) -> Dictionary:
	var result := {}
	if not sim.units.has(id) or sim.units[id].hp <= 0:
		return result
	var u: Dictionary = sim.units[id]
	var origins := sim.reachable(id)
	for key in u.skills:
		if u.cooldowns.has(key) or not _db.skills.has(key) or _db.skills[key].target != "enemy":
			continue
		var centers := {}
		for dest in origins:
			for pos in sim.skill_cells_from(id, key, dest):
				result[pos] = true
				if _db.skills[key].radius <= 0 or centers.has(pos):
					continue
				centers[pos] = true
				var victim := sim.unit_at(pos)
				if victim != "" and sim.units[victim].side != u.side:
					# 范围效果可越过最后一格掩体。只有存在合法施法中心才会波及其他人。
					for hit in sim.preview_from(id, key, dest, pos):
						result[hit.from] = true
	return result
