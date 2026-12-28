extends RefCounted
## 数值计算和状态管理。预览、AI 和行动结算均使用同一份效果记录。

const STATUSES := ["", "mark", "break", "slow", "burn", "guard"]
const SKILL_DEFAULTS := {
	"kind": "damage", "target": "enemy", "min_range": 1, "max_range": 1,
	"radius": 0, "power": 0, "cooldown": 0, "delay": 100, "apply": "",
	"consume": "", "combo_power": 0, "combo_delay": 0, "push": 0, "los": true,
}


## 内容仓库负责提示创作者。模拟器也会拒绝异常的技能数据，避免半途执行失败。
static func read_skill(data: Dictionary) -> Dictionary:
	var skill := SKILL_DEFAULTS.duplicate()
	for key in SKILL_DEFAULTS:
		if data.has(key):
			if typeof(data[key]) != typeof(SKILL_DEFAULTS[key]):
				return {}
			skill[key] = data[key]
	if skill.target == "self":
		skill.min_range = data.get("min_range", 0)
		skill.max_range = data.get("max_range", 0)
	if skill.target not in ["ally", "enemy", "self"] or skill.kind not in ["damage", "heal", "guard"]:
		return {}
	if skill.apply not in STATUSES or skill.consume not in STATUSES:
		return {}
	if skill.max_range < skill.min_range or skill.delay < 1:
		return {}
	for key in ["min_range", "radius", "cooldown", "combo_power", "combo_delay", "push"]:
		if skill[key] < 0:
			return {}
	return skill


static func stat(unit: Dictionary, key: String, tile: String) -> int:
	match key:
		"atk":
			return unit.atk + int(tile == "s")
		"def":
			var defense: int = unit.def + int(tile == "g")
			if unit.statuses.has("guard"):
				defense += 2
			if unit.statuses.has("break"):
				defense -= 2
			return defense
		"spd":
			return maxi(1, unit.spd - (3 if unit.statuses.has("slow") else 0))
		"mov", "hp", "max_hp", "shield":
			return unit[key]
		_:
			return 0


static func wait_ticks(speed: int, percent := 100) -> int:
	return maxi(1, roundi(10.0 * percent / maxi(1, speed)))


static func estimate(target: Dictionary, target_pos: Vector2i, skill: Dictionary,
		attack: int, defense: int) -> Dictionary:
	var combo: bool = skill.consume != "" and target.statuses.has(skill.consume)
	var power: int = skill.power + (skill.combo_power if combo else 0)
	var amount := 0
	var absorbed := 0
	match skill.kind:
		"damage":
			var hit := maxi(1, attack + power - defense)
			absorbed = mini(target.shield, hit)
			amount = mini(target.hp, hit - absorbed)
		"heal":
			amount = clampi(attack + power, 0, target.max_hp - target.hp)
		"guard":
			amount = maxi(0, power)
	var kill: bool = skill.kind == "damage" and amount >= target.hp
	return {
		"type": skill.kind, "id": target.id, "amount": amount, "absorbed": absorbed,
		"combo": combo, "kill": kill, "consumed": skill.consume if combo else "",
		"applied": skill.apply if not kill else "",
		"delay": skill.combo_delay if combo and not kill else 0,
		"from": target_pos, "to": target_pos, "blocked": false,
	}


## 先移除全部阵亡者，再处理存活者。最远的单位先被推开，后方单位可进入空出来的格子。
static func plan_pushes(hits: Array, field, occupied: Dictionary,
		actor: Dictionary, origin: Vector2i, push: int) -> void:
	var slots := occupied.duplicate()
	slots.erase(actor.pos)
	slots[origin] = actor.id
	for hit in hits:
		if hit.kill:
			slots.erase(hit.from)
	hits.sort_custom(func(a, b):
		var first: int = absi(a.from.x - origin.x) + absi(a.from.y - origin.y)
		var second: int = absi(b.from.x - origin.x) + absi(b.from.y - origin.y)
		return first > second if first != second else a.id < b.id
	)
	for hit in hits:
		if hit.kill or hit.from == origin:
			continue
		var delta: Vector2i = hit.from - origin
		var step := Vector2i(signi(delta.x), 0) if absi(delta.x) >= absi(delta.y) else Vector2i(0, signi(delta.y))
		slots.erase(hit.from)
		for _index in range(push):
			var cell: Vector2i = hit.to + step
			if not field.is_walkable(cell) or slots.has(cell):
				hit.blocked = true
				break
			hit.to = cell
		slots[hit.to] = hit.id


static func apply_hit(target: Dictionary, hit: Dictionary) -> void:
	match hit.type:
		"damage":
			target.shield -= hit.absorbed
			target.hp -= hit.amount
		"heal":
			target.hp += hit.amount
		"guard":
			target.shield += hit.amount
	if hit.combo:
		target.statuses.erase(hit.consumed)
		target.time += hit.delay
	if hit.applied != "":
		target.statuses[hit.applied] = 2


## 跳过刚施加或刷新的自身状态。冷却在递减之后写入。
static func tick(counters: Dictionary, fresh := "") -> void:
	for key in counters.keys():
		if key == fresh:
			continue
		counters[key] -= 1
		if counters[key] <= 0:
			counters.erase(key)
