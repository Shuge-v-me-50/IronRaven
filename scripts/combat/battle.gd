extends RefCounted
## 单局战斗。外部按只读方式访问单位与事件，通过 move_to / undo_move / act / wait_turn 下令。
## 只持有传入数据的独立副本，无场景树、存档、渲染或随机数依赖。

const Field := preload("res://scripts/combat/field.gd")
const Effects := preload("res://scripts/combat/effects.gd")
const Tactics := preload("res://scripts/combat/tactics.gd")
const NO_CELL := Vector2i(-1, -1)

var units := {}
var active := ""
var clock := 0
var turn := 1
var moved := false
var can_undo := false
var result := ""
var reason := ""
var events := []

var _field := Field.new()
var _skills := {}
var _occupied := {}
var _objective := "eliminate"
var _limit := 0
var _target := NO_CELL
var _last_path := []


func setup(map: Dictionary, resolved: Array, skills: Dictionary) -> void:
	units = {}
	events = []
	active = ""
	clock = 0
	turn = 1
	result = ""
	reason = ""
	_reset_move()
	_field = Field.new()
	_skills = {}
	_occupied = {}
	if not _field.setup(map) or not _read_objective(map):
		_finish("lose", "地图或关卡目标无效")
		return
	for key in skills:
		if key is String and key != "" and skills[key] is Dictionary:
			var skill := Effects.read_skill(skills[key])
			if not skill.is_empty():
				_skills[key] = skill
	var leader_count := 0
	for entry in resolved:
		if not entry is Dictionary or not _add_unit(entry):
			units = {}
			_occupied = {}
			_finish("lose", "单位属性、编号或出生位置无效")
			return
		if entry.side == 1 and entry.get("leader", false):
			leader_count += 1
	if _objective == "leader" and leader_count != 1:
		_finish("lose", "需指定一名敌方首领")
		return
	if not _check_result():
		_start_turn()


func _read_objective(map: Dictionary) -> bool:
	if map.get("objective", "eliminate") not in ["eliminate", "leader", "capture"]:
		return false
	if not map.get("limit", 0) is int or map.get("limit", 0) < 0:
		return false
	_objective = map.get("objective", "eliminate")
	_limit = map.get("limit", 0)
	_target = NO_CELL
	if _objective == "capture":
		if not map.get("target") is Vector2i or not is_walkable(map.target):
			return false
		_target = map.target
	return true


func _add_unit(raw: Dictionary) -> bool:
	if not raw.get("id") is String or raw.id.is_empty() or units.has(raw.id):
		return false
	if not raw.get("pos") is Vector2i or not is_walkable(raw.pos):
		return false
	if not raw.get("side") is int or raw.side not in [0, 1] or not raw.get("leader", false) is bool:
		return false
	for key in ["hp", "atk", "def", "spd", "mov"]:
		if not raw.get(key) is int or raw[key] < 0:
			return false
	var max_hp = raw.get("max_hp", raw.hp)
	if not max_hp is int or max_hp < raw.hp or max_hp < 1 or raw.spd < 1:
		return false
	if raw.hp > 0 and _occupied.has(raw.pos):
		return false
	var list = raw.get("skills", [])
	if not (list is Array or list is PackedStringArray):
		return false
	for skill_id in list:
		if not skill_id is String:
			return false
	var unit := raw.duplicate(true)
	unit.max_hp = max_hp
	unit.skills = list.duplicate()
	unit.leader = raw.get("leader", false)
	unit.time = Effects.wait_ticks(unit.spd)
	unit.shield = 0
	unit.statuses = {}
	unit.cooldowns = {}
	units[unit.id] = unit
	if unit.hp > 0:
		_occupied[unit.pos] = unit.id
	return true


## 只在行动起点截取内存快照。共享本局只读地形与技能，所有会变动的字段独立复制。
## 由新对象继续结算，旧对象可继续用于对照。快照不支持反序列化外部输入。
func branch():
	if active == "" or moved or not result.is_empty():
		return null
	return _copy_position()


## 在一个独立局面中先执行选中的技能，再估算通常行动。
## 支持已经移动的施法者。这里只投影一次行动，不会触发角色成长、战报或动画。
func forecast(skill_id: String, pos: Vector2i, count := 8) -> Dictionary:
	if active.is_empty() or not is_ready(skill_id):
		return {}
	var copy = _copy_position()
	if not copy.act(skill_id, pos):
		return {}
	return {
		"timeline":copy.timeline(maxi(0, count)), "result":copy.result, "reason":copy.reason,
		"clock":copy.clock, "next":copy.active, "wait":copy.units[active].time - clock,
		"immediate":copy.events
	}


func _copy_position():
	var copy = get_script().new()
	copy.moved = moved
	copy.can_undo = can_undo
	copy._last_path = _last_path.duplicate()
	copy.units = units.duplicate(true)
	copy.active = active
	copy.clock = clock
	copy.turn = turn
	copy.events = events.duplicate(true)
	copy._field = _field
	copy._skills = _skills
	copy._occupied = _occupied.duplicate()
	copy._objective = _objective
	copy._limit = _limit
	copy._target = _target
	return copy


func in_bounds(pos: Vector2i) -> bool:
	return _field.in_bounds(pos)


## 只查询地形，单位占位另查 unit_at。
func is_walkable(pos: Vector2i) -> bool:
	return _field.is_walkable(pos)


func has_los(start: Vector2i, end: Vector2i) -> bool:
	return _field.has_los(start, end)


func unit_at(pos: Vector2i) -> String:
	return _occupied.get(pos, "")


func effective(id: String, stat: String) -> int:
	if not units.has(id):
		return 0
	var unit: Dictionary = units[id]
	return Effects.stat(unit, stat, _field.tile(unit.pos))


func _live(id: String) -> bool:
	return units.has(id) and units[id].hp > 0


func _routes(id: String, previous: Dictionary) -> Dictionary:
	if result != "" or not _live(id):
		return {}
	var unit: Dictionary = units[id]
	if moved and id == active:
		return {unit.pos: 0}
	return _field.distances([unit.pos], _occupied, unit.mov, previous)


func reachable(id: String = "") -> Dictionary:
	return _routes(active if id.is_empty() else id, {})


func path_to(pos: Vector2i) -> Array:
	var previous := {}
	if not _routes(active, previous).has(pos):
		return []
	var path := [pos]
	while previous.has(pos):
		pos = previous[pos]
		path.append(pos)
	path.reverse()
	return path


func _reset_move() -> void:
	moved = false
	can_undo = false
	_last_path = []


func _relocate(unit: Dictionary, pos: Vector2i) -> void:
	_occupied.erase(unit.pos)
	unit.pos = pos
	_occupied[pos] = unit.id


func move_to(pos: Vector2i) -> bool:
	if moved or active == "" or unit_at(pos) != "" or not is_walkable(pos):
		return false
	var path := path_to(pos)
	if path.size() < 2:
		return false
	_relocate(units[active], pos)
	_last_path = path
	moved = true
	can_undo = true
	events = [{"type": "move", "id": active, "path": path.duplicate()}]
	return true


func undo_move() -> bool:
	if not can_undo or active == "":
		return false
	_last_path.reverse()
	_relocate(units[active], _last_path.back())
	events = [{"type": "move", "id": active, "path": _last_path}]
	_reset_move()
	return true


func _equipped(id: String, skill_id: String) -> bool:
	return result == "" and _live(id) and _skills.has(skill_id) and skill_id in units[id].skills


func is_ready(skill_id: String) -> bool:
	return _equipped(active, skill_id) and not units[active].cooldowns.has(skill_id)


func _valid_origin(id: String, origin: Vector2i) -> bool:
	var occupant := unit_at(origin)
	return is_walkable(origin) and (occupant == "" or occupant == id)


## 射程与视线不因冷却而消失。假设站位的移动合法性由调用方通过 reachable 判断。
func skill_cells_from(id: String, skill_id: String, origin: Vector2i) -> Array:
	if not _equipped(id, skill_id) or not _valid_origin(id, origin):
		return []
	return _field.cells(_skills[skill_id], origin)


func skill_cells(skill_id: String) -> Array:
	if active == "":
		return []
	return skill_cells_from(active, skill_id, units[active].pos)


func _can_target(actor: Dictionary, skill: Dictionary, origin: Vector2i,
		target: Dictionary, pos: Vector2i) -> bool:
	if skill.target == "self" and actor.id != target.id:
		return false
	if (actor.side != target.side) != (skill.target == "enemy"):
		return false
	return _field.can_aim(skill, origin, pos)


func targets(skill_id: String) -> Array:
	var cells := []
	if is_ready(skill_id):
		var actor: Dictionary = units[active]
		for id in units:
			var unit: Dictionary = units[id]
			if unit.hp > 0 and _can_target(actor, _skills[skill_id], actor.pos, unit, unit.pos):
				cells.append(unit.pos)
	return cells


func preview(skill_id: String, pos: Vector2i) -> Array:
	if active == "":
		return []
	return preview_from(active, skill_id, units[active].pos, pos)


## 把施法者视作位于 origin，原位置随即腾空。对任一存活单位均可查询。
func preview_from(id: String, skill_id: String, origin: Vector2i, pos: Vector2i) -> Array:
	if not _equipped(id, skill_id) or not _valid_origin(id, origin):
		return []
	var actor: Dictionary = units[id]
	if actor.cooldowns.has(skill_id):
		return []
	var center_id := id if pos == origin else unit_at(pos)
	if center_id == "" or (center_id == id and pos != origin):
		return []
	var center: Dictionary = units[center_id]
	var skill: Dictionary = _skills[skill_id]
	if not _can_target(actor, skill, origin, center, pos):
		return []
	return _estimate(actor, skill, origin, center, pos)


func _estimate(actor: Dictionary, skill: Dictionary, origin: Vector2i,
		center: Dictionary, pos: Vector2i) -> Array:
	var attack := Effects.stat(actor, "atk", _field.tile(origin))
	var defense := Effects.stat(center, "def", _field.tile(pos))
	var hits := [Effects.estimate(center, pos, skill, attack, defense)]
	if skill.radius > 0:
		for id in units:
			var unit: Dictionary = units[id]
			if id == center.id or unit.hp <= 0 or center.side != unit.side:
				continue
			var cell: Vector2i = origin if id == actor.id else unit.pos
			var delta := (cell - pos).abs()
			if delta.x + delta.y <= skill.radius:
				defense = Effects.stat(unit, "def", _field.tile(cell))
				hits.append(Effects.estimate(unit, cell, skill, attack, defense))
	if skill.push > 0:
		Effects.plan_pushes(hits, _field, _occupied, actor, origin, skill.push)
	return hits


func act(skill_id: String, pos: Vector2i) -> bool:
	var hits := preview(skill_id, pos)
	if hits.is_empty():
		return false
	events = []
	var fresh := ""
	for hit in hits:
		var target: Dictionary = units[hit.id]
		Effects.apply_hit(target, hit)
		events.append(hit)
		if hit.id == active:
			fresh = hit.applied
		if hit.kill:
			_die(target)
	for hit in hits:
		if hit.to != hit.from:
			_relocate(units[hit.id], hit.to)
			events.append({"type": "push", "id": hit.id, "from": hit.from, "to": hit.to})
	_end_turn(skill_id, fresh)
	return true


func wait_turn() -> bool:
	if active == "":
		return false
	events = [{"type": "wait", "id": active, "applied": "guard"}]
	_end_turn("", "")
	return true


func _die(unit: Dictionary) -> void:
	_occupied.erase(unit.pos)
	events.append({"type": "death", "id": unit.id})


## 先按本次有效速度排下次行动，再消耗本次行动对应的持续时间。
func _end_turn(skill_id: String, fresh: String) -> void:
	var actor: Dictionary = units[active]
	var skill: Dictionary = _skills.get(skill_id, {})
	actor.time += Effects.wait_ticks(effective(active, "spd"), skill.get("delay", 100))
	Effects.tick(actor.statuses, fresh)
	Effects.tick(actor.cooldowns)
	if skill_id.is_empty():
		actor.statuses.guard = maxi(1, actor.statuses.get("guard", 0))
	elif skill.cooldown > 0:
		actor.cooldowns[skill_id] = skill.cooldown
	_reset_move()
	if _check_result(active):
		return
	if _limit > 0 and turn >= _limit:
		_finish("lose", "已用尽行动次数")
		return
	_start_turn()
	if active != "":
		turn += 1


## 同刻按传入的出生顺序稳定破平，与运行时哈希值无关。
func _earliest(roster: Dictionary) -> String:
	var first := ""
	for id in roster:
		var unit: Dictionary = roster[id]
		if unit.hp > 0 and (first == "" or unit.time < roster[first].time):
			first = id
	return first


func _start_turn() -> void:
	while true:
		active = _earliest(units)
		if active == "":
			_finish("lose", "我方全军覆没")
			return
		var actor: Dictionary = units[active]
		clock = actor.time
		if not actor.statuses.has("burn"):
			return
		var lost := mini(3, actor.hp)
		actor.hp -= lost
		events.append({
			"type": "damage", "id": active, "amount": lost, "combo": false,
			"source": "burn", "kill": actor.hp == 0, "absorbed": 0, "applied": "",
			"consumed": "", "delay": 0, "from": actor.pos, "to": actor.pos, "blocked": false,
		})
		if actor.hp > 0:
			return
		_die(actor)
		if _check_result():
			return
		# 灼烧致死时没有执行指令，行动次数留给下一名存活者。


func _check_result(completed := "") -> bool:
	var friends := 0
	var foes := 0
	var leaders := 0
	for id in units:
		var unit: Dictionary = units[id]
		if unit.hp <= 0:
			continue
		if unit.side == 0:
			friends += 1
		else:
			foes += 1
			leaders += int(unit.leader)
	if friends == 0:
		_finish("lose", "我方全军覆没")
	elif foes == 0:
		_finish("win", "敌军已被歼灭")
	elif _objective == "leader" and leaders == 0:
		_finish("win", "敌方首领已被击败")
	elif _objective == "capture" and _live(completed):
		var actor: Dictionary = units[completed]
		if actor.side == 0 and actor.pos == _target:
			_finish("win", "我方已占领目标据点")
	return result != ""


func _finish(outcome: String, description: String) -> void:
	result = outcome
	reason = description
	active = ""
	_reset_move()


## 估算后续普通行动，保留已确定的延迟、迟滞和灼烧。预测中没有新的技能或状态。
func timeline(count: int) -> Array:
	var order := []
	if active == "" or count <= 0:
		return order
	if _limit > 0:
		count = mini(count, _limit - turn + 1)
	var queue := {}
	var alive := [0, 0]
	for id in units:
		var unit: Dictionary = units[id]
		if unit.hp > 0:
			alive[unit.side] += 1
			queue[id] = {
				"time": unit.time, "spd": unit.spd, "hp": unit.hp,
				"slow": unit.statuses.get("slow", 0), "burn": unit.statuses.get("burn", 0),
			}
	while order.size() < count:
		var id := _earliest(queue)
		if id == "":
			break
		var actor: Dictionary = queue[id]
		if not order.is_empty() and actor.burn > 0:
			actor.hp -= 3
			if actor.hp <= 0:
				var fallen: Dictionary = units[id]
				alive[fallen.side] -= 1
				if alive[fallen.side] == 0 or (_objective == "leader" and fallen.side == 1 and fallen.leader):
					break
				continue
		order.append({"id": id, "time": actor.time})
		actor.time += Effects.wait_ticks(actor.spd - (3 if actor.slow > 0 else 0))
		actor.slow -= 1
		actor.burn -= 1
	return order


func plan_ai() -> Dictionary:
	if active == "":
		return {"dest": NO_CELL, "skill": "", "target": NO_CELL}
	return Tactics.choose(self, _field, _occupied, _skills, _objective, _target)
