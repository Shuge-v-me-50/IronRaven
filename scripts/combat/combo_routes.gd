extends RefCounted
## 借助同一个 preview_from 查找合法连招。范围技能的施法中心和触发者可以不同。

static func find(sim, destinations: Dictionary, skills: Dictionary) -> Dictionary:
	var options := {}
	if sim.active.is_empty() or sim.result != "":
		return options
	var actor: Dictionary = sim.units[sim.active]
	for key in actor.skills:
		if not sim.is_ready(key):
			continue
		var ability: Dictionary = skills[key]
		if ability.consume == "" or ability.target != "enemy":
			continue
		var marked := []
		var targets := []
		for unit in sim.units.values():
			if unit.side != actor.side and unit.hp > 0:
				targets.append(unit)
				if unit.statuses.has(ability.consume):
					marked.append(unit)
		if marked.is_empty():
			continue
		for center in (marked if ability.radius == 0 else targets):
			for cell in destinations:
				if options.has(cell):
					continue
				var diff: Vector2i = (cell - center.pos).abs()
				var distance := diff.x + diff.y
				if distance < ability.min_range or distance > ability.max_range:
					continue
				for hit in sim.preview_from(actor.id, key, cell, center.pos):
					if hit.combo:
						options[cell] = {"key":key, "target":center.id, "center":center.pos,
							"enemy":hit.id, "amount":hit.amount, "kill":hit.kill,
							"consumed":hit.consumed, "delay":hit.delay}
						break
	return options


## 技能栏对同一状态的多种接招分别提示，不只提示站位推荐中的第一种。
static func can_chain(sim, key: String, targets: Array) -> bool:
	for pos in targets:
		for hit in sim.preview(key, pos):
			if hit.combo:
				return true
	return false
