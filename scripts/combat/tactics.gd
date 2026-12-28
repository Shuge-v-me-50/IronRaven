extends RefCounted
## 无随机、无写入的一步决策。移动权重来自一次反向寻路，施法价值使用真实技能预览。

const STATUS_VALUE := {"mark": 2.4, "break": 2.8, "slow": 2.0, "burn": 4.5, "guard": 1.5}
const Effects := preload("res://scripts/combat/effects.gd")


static func choose(sim, field, occupied: Dictionary, skills: Dictionary,
		objective: String, target: Vector2i) -> Dictionary:
	var actor: Dictionary = sim.units[sim.active]
	var moves: Dictionary = sim.reachable()
	var choices := []
	var foes := []
	for unit in sim.units.values():
		if unit.hp > 0 and unit.side != actor.side:
			foes.append(unit)
	for key in actor.skills:
		if not sim.is_ready(key):
			continue
		var skill: Dictionary = skills[key]
		var centers := []
		if skill.target == "self":
			centers.append(actor)
		elif skill.target == "enemy":
			centers = foes
		else:
			for unit in sim.units.values():
				if unit.hp > 0 and unit.side == actor.side:
					centers.append(unit)
		choices.append({
			"id": key, "skill": skill, "centers": centers, "high": {}, "normal": {},
			"single": skill.radius == 0 and skill.push == 0,
		})

	var capture: bool = objective == "capture" and actor.side == 0
	var routes := {}
	if moves.size() > 1:
		if capture:
			routes = _routes(field, [target], occupied, actor.pos, actor.mov)
			# 旗点孤悬或当前角色无法到达时，寻找可用的攻击位置。
			capture = routes.has(actor.pos)
		if not capture:
			routes = _routes(field, _attack_origins(field, actor, foes, skills), occupied, actor.pos, actor.mov)
	var decisive := {}
	for foe in foes:
		if objective != "leader" or actor.side == 1 or foe.leader:
			decisive[foe.id] = true
	var decisive_plan := false
	var followups := _partners(sim, actor, choices, skills)
	var best := -INF
	var plan := {"dest": actor.pos, "skill": "", "target": actor.pos}
	for dest in moves:
		var ground: float = -moves[dest] * 0.02
		var tile: String = field.tile(dest)
		if tile == "g":
			ground += 0.5
		if routes.has(dest):
			ground -= routes[dest] * (7.0 if capture else 1.2)
		# 能立即完成任务的指令永远优先。仅在相同胜负优先级内比较战术收益。
		var take_flag: bool = capture and dest == target
		if (take_flag and not decisive_plan) or (take_flag == decisive_plan and ground > best):
			decisive_plan = take_flag
			best = ground
			plan = {"dest": dest, "skill": "", "target": dest}
		for choice in choices:
			var scores: Dictionary = choice.high if tile == "s" else choice.normal
			for center in choice.centers:
				var pos: Vector2i = dest if center.id == actor.id else center.pos
				var delta: Vector2i = (pos - dest).abs()
				var distance := delta.x + delta.y
				if distance < choice.skill.min_range or distance > choice.skill.max_range:
					continue
				# 无位移的单体技能打同一人时，施法地形只区分石台增益。仍须逐格验视线。
				var value: float
				var wins: bool
				if scores.has(center.id):
					if choice.skill.los and not field.has_los(dest, pos):
						continue
					value = scores[center.id].score
					wins = scores[center.id].win
				else:
					var hits: Array = sim.preview_from(actor.id, choice.id, dest, pos)
					if hits.is_empty():
						continue
					value = _score(sim, hits, choice.skill, objective, field, followups)
					wins = _decisive(hits, decisive)
					if choice.single and actor.id != center.id:
						scores[center.id] = {"score":value, "win":wins}
				wins = wins or take_flag
				if value > 0.0 and ((wins and not decisive_plan) or (wins == decisive_plan and ground + value > best)):
					decisive_plan = wins
					best = ground + value
					plan = {"dest": dest, "skill": choice.id, "target": pos}
	return plan


static func _decisive(hits: Array, decisive: Dictionary) -> bool:
	if decisive.is_empty() or hits.size() < decisive.size():
		return false
	var remaining := decisive.size()
	for hit in hits:
		if hit.kill and decisive.has(hit.id):
			remaining -= 1
	return remaining == 0


## 只检查本次能施加的状态。先按连招技能筛选队友，避免每个候选站位重复寻路。
static func _partners(sim, actor: Dictionary, choices: Array, skills: Dictionary) -> Dictionary:
	var followups := {}
	for choice in choices:
		if choice.skill.target == "enemy" and choice.skill.apply != "":
			followups[choice.skill.apply] = {"partners": [], "scores": {}}
	if followups.is_empty():
		return {}
	for ally in sim.units.values():
		if ally.side != actor.side or ally.id == actor.id or ally.hp <= 0:
			continue
		var partner := {"id": ally.id, "time": ally.time, "origins": {}}
		for key in ally.skills:
			if not skills.has(key) or ally.cooldowns.has(key):
				continue
			var skill: Dictionary = skills[key]
			if skill.target != "enemy" or not followups.has(skill.consume):
				continue
			followups[skill.consume].partners.append({"skill": skill, "ally": partner})
	return followups


## 队友在状态到期前有望接招才提高评分。击退后按新落点检查射程与视线。
static func _followup_value(sim, field, options: Dictionary, hit: Dictionary, unit: Dictionary) -> float:
	# 同一目标和落点只计算一次，缓存只活到本次决策结束。
	if not options.scores.has(unit.id):
		options.scores[unit.id] = {}
	var scores: Dictionary = options.scores[unit.id]
	if scores.has(hit.to):
		return scores[hit.to]
	var bonus := 0.0
	var expires: int = unit.time + Effects.wait_ticks(Effects.stat(unit, "spd", ""))
	for option in options.partners:
		var ally: Dictionary = option.ally
		if ally.time > expires:
			continue
		var next: Dictionary = option.skill
		var value: float = 0.55 * next.combo_power + 0.02 * next.combo_delay
		if ally.time > unit.time:
			value *= 0.6
		if value <= bonus:
			continue
		if ally.origins.is_empty():
			ally.origins = sim.reachable(ally.id)
		for cell in ally.origins:
			if cell != hit.to and field.can_aim(next, cell, hit.to):
				bonus = value
				break
	scores[hit.to] = bonus
	return bonus


## 对所有可用的敌对射程反求站位，弓手可以隔水取位。即使本次冷却也能为后续行动铺路。
static func _attack_origins(field, actor: Dictionary, foes: Array, skills: Dictionary) -> Array:
	var origins := {}
	var ranges := {}
	for key in actor.skills:
		if not skills.has(key) or skills[key].target != "enemy":
			continue
		var skill: Dictionary = skills[key]
		var profile := Vector3i(skill.min_range, skill.max_range, int(skill.los))
		if ranges.has(profile):
			continue
		ranges[profile] = true
		for foe in foes:
			for pos in field.cells(skill, foe.pos):
				if field.is_walkable(pos):
					origins[pos] = true
	if origins.is_empty():
		for foe in foes:
			origins[foe.pos] = true
	return origins.keys()


## 先避开所有单位。若友军封门，仍朝可在以后通过的方向靠近，本次移动严格受 reachable 限制。
static func _routes(field, goals: Array, occupied: Dictionary, origin: Vector2i, movement: int) -> Dictionary:
	var budget: int = 2 * field.width * field.height
	var blocked := occupied.duplicate()
	blocked.erase(origin)
	var open := []
	for pos in goals:
		if not blocked.has(pos):
			open.append(pos)
	var routes: Dictionary = field.distances(open, blocked, budget, {}, true, movement)
	if not routes.has(origin):
		routes = field.distances(goals, {}, budget, {}, true, movement)
	return routes


static func _score(sim, hits: Array, skill: Dictionary, objective: String,
		field, followups: Dictionary) -> float:
	var value := 0.0
	var immediate := 0.0
	for hit in hits:
		var unit: Dictionary = sim.units[hit.id]
		# 自定义技能也允许友伤或治疗敌人。AI 只主动选取对本方有利的目标。
		if (unit.side == sim.units[sim.active].side) == (hit.type == "damage"):
			return 0.0
		match hit.type:
			"damage":
				value += hit.amount + 0.85 * hit.absorbed
				var leader: bool = unit.side == 1 and objective == "leader" and unit.leader
				if leader:
					value += 0.65 * hit.amount
				if hit.kill:
					immediate += 28.0
					if leader:
						immediate += 1000.0
				elif hit.combo:
					value += 0.07 * hit.delay
			"heal":
				value += hit.amount * (1.7 if 3 * unit.hp <= unit.max_hp else 1.05)
			"guard":
				value += 0.55 * maxi(0, hit.amount - unit.shield)
		if hit.applied != "" and not unit.statuses.has(hit.applied):
			value += STATUS_VALUE.get(hit.applied, 0.0)
			if followups.has(hit.applied) and not followups[hit.applied].partners.is_empty():
				value += _followup_value(sim, field, followups[hit.applied], hit, unit)
	# 击杀立即生效，持续输出则考虑招式快慢。
	return immediate + value * sqrt(100.0 / skill.delay)
