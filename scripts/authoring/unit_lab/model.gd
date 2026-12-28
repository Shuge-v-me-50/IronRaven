@tool
extends RefCounted
## 调校台独占一份内容仓库。只保留配置快照，试穿与加成都通过战斗出生点传入。

const Catalog := preload("res://scripts/content/catalog.gd")
const UnitData := preload("res://scripts/content/unit_data.gd")
const GearData := preload("res://scripts/content/gear_data.gd")
const MAX_RANK := Catalog.MAX_RANK
const STATES := {"mark": "标记", "break": "破甲", "slow": "迟滞", "burn": "灼烧", "guard": "守备"}

var db: Catalog
var issues: Array[String] = []
var _unit_paths := {}
var _gear_paths := {}


func refresh() -> void:
	db = Catalog.new()
	issues = db.validate()
	_unit_paths = _paths("units", UnitData)
	_gear_paths = _paths("gear", GearData)


func _paths(folder: String, script: Script) -> Dictionary:
	var result := {}
	var root := "res://data/%s/" % folder
	# 与 Catalog 按同一文件顺序保留首个 ID，避免切换时指向重复的副本。
	var files := ResourceLoader.list_directory(root)
	files.sort()
	for filename in files:
		if filename.get_extension() != "tres":
			continue
		var resource := ResourceLoader.load(root + filename)
		if resource != null and resource.get_script() == script and not result.has(resource.id):
			result[resource.id] = root + filename
	return result


func unit_for(id: String) -> Resource:
	return load(_unit_paths[id]) if _unit_paths.has(id) else null


func gear_for(id: String) -> Resource:
	return load(_gear_paths[id]) if _gear_paths.has(id) else null


func next_unit(selected: Resource, direction: int) -> Resource:
	var order := db.units.keys()
	if order.is_empty():
		return null
	var index := order.find(selected.id) if selected is UnitData else -1
	if index < 0:
		return unit_for(order.front() if direction > 0 else order.back())
	return unit_for(order[posmod(index + direction, order.size())])


func next_gear(unit_id: String, selected: Resource, direction: int) -> Resource:
	var order := [""]
	for id in db.gear:
		if not id.is_empty() and db.gear[id].slot in Catalog.SLOTS and db.can_equip(unit_id, id):
			order.append(id)
	var index := order.find(selected.id) if selected is GearData else 0
	return gear_for(order[posmod(maxi(0, index) + direction, order.size())])


func preview(selected: Resource, level: int, sample: Resource, keep_defaults: bool,
		bonuses: Dictionary, rank := 0) -> Dictionary:
	var result := {"warning": "", "error": "", "rows": [], "skills": [], "items": {},
		"sample": "", "rank": 0, "forgeable": false}
	if not (selected is UnitData):
		result.error = "请把 data/units 中的角色资源拖入「角色模板」。"
		return result
	var id: String = selected.id
	if id.is_empty() or not db.units.has(id):
		result.error = "未收录角色 %s。请保存到 data/units 后点击刷新。" % id
		return result
	if selected.resource_path != _unit_paths.get(id, ""):
		result.error = "角色 ID %s 已被其他模板使用。请更换 ID，保存后刷新。" % id
		return result
	var template: Dictionary = db.units[id]
	if not db.jobs.has(template.job):
		result.error = "角色 %s 的职业 %s 不存在。请检查 data/jobs。" % [id, template.job]
		return result
	var spawn := {"unit": id, "level": level, "bonus": bonuses.duplicate()}
	# 切到仅试穿或裸装时，也始终和同等级、同关卡加成的模板默认装比较。
	result.before = db.resolve_unit(spawn)
	for item in result.before.gear:
		if db.gear[item].slot not in Catalog.SLOTS:
			result.error = "默认装备 %s 的部位 %s 无效。请检查 data/gear。" % [item, db.gear[item].slot]
			return result
	spawn.gear = result.before.gear.duplicate() if keep_defaults else []
	_try_item(result, spawn, sample, clampi(rank, 0, MAX_RANK))
	var state := db.resolve_unit(spawn)
	var job: Dictionary = db.jobs[state.job]
	result.state = state
	result.template = template
	result.job = job
	for item in state.gear:
		var gear: Dictionary = db.gear[item].duplicate()
		gear.trial = item == result.sample
		gear.rank = result.rank if gear.trial else 0
		gear.stats = db.gear_stats(item, gear.rank)
		result.items[gear.slot] = gear
	_stat_rows(result, bonuses)
	for skill_id in state.skills:
		if not db.skills.has(skill_id):
			if result.warning == "":
				result.warning = "技能 %s 不存在，请检查职业 %s。" % [skill_id, job.id]
			continue
		var skill: Dictionary = db.skills[skill_id]
		result.skills.append({"data": skill, "chain": _partner(template, skill)})
	if result.warning == "" and not issues.is_empty():
		# 优先显示正在调校的资源问题，其余仍可由根节点的配置警告逐条查看。
		var relevant: Array = [id, job.id, result.sample] + template.gear + state.skills
		result.warning = issues.front()
		for issue in issues:
			if issue.get_slice(" ", 0) in relevant:
				result.warning = issue
				break
	return result


func _try_item(result: Dictionary, spawn: Dictionary, sample: Resource, rank: int) -> void:
	if sample == null:
		return
	if not (sample is GearData) or sample.id.is_empty() or not db.gear.has(sample.id):
		result.warning = "试穿物品未收录，请使用 data/gear 中的装备。"
		return
	var gear: Dictionary = db.gear[sample.id]
	if sample.resource_path != _gear_paths.get(sample.id, ""):
		result.warning = "装备 ID %s 已被其他装备使用。请更换 ID，保存后刷新。" % sample.id
		return
	if gear.slot not in Catalog.SLOTS:
		result.warning = "装备 %s 的部位 %s 无效。请检查 data/gear。" % [sample.id, gear.slot]
		return
	if not db.can_equip(spawn.unit, sample.id):
		result.warning = "职业不符，%s未计入装备。" % gear.name
		return
	# 正式合成只保留同槽位的第一件合法装备，试穿件优先。
	spawn.gear.push_front(sample.id)
	result.sample = sample.id
	result.forgeable = db.can_forge(sample.id)
	if not result.forgeable:
		result.warning = "%s未配置锻造加成，仅按 +0 试穿。" % gear.name
		return
	result.rank = rank
	spawn.ranks = {sample.id: rank}


func _stat_rows(result: Dictionary, bonuses: Dictionary) -> void:
	var state: Dictionary = result.state
	var job: Dictionary = result.job
	for key in Catalog.STAT_KEYS:
		var equipment := 0
		var forge := 0
		for item in result.items.values():
			var base: int = db.gear[item.id].stats[key]
			equipment += base
			forge += int(item.stats[key]) - base
		var growth: int = (state.level - 1) * job.growth[key]
		var personal: int = result.template.bonus[key]
		var extra := int(bonuses.get(key, 0))
		var raw: int = job.stats[key] + growth + personal + equipment + forge + extra
		result.rows.append({
			"id": key, "base": job.stats[key], "gain": job.growth[key],
			"growth": growth, "personal": personal, "equipment": equipment, "forge": forge,
			"extra": extra, "clamped": raw != state[key], "before": result.before[key],
			"total": state[key], "delta": state[key] - result.before[key],
		})


## 内置角色先按默认阵营寻找搭档。自建模板尚未在地图指定阵营，可与各职业组合。
func _partner(template: Dictionary, skill: Dictionary) -> Dictionary:
	if skill.apply == "" and skill.consume == "":
		return {}
	var ally_ids := Catalog.ART_IDS.slice(0, 4)
	for other in db.units.values():
		if other.id == template.id or not db.jobs.has(other.job):
			continue
		if template.id in Catalog.ART_IDS and other.id in Catalog.ART_IDS \
				and (other.id in ally_ids) != (template.id in ally_ids):
			continue
		for skill_id in db.jobs[other.job].skills:
			if not db.skills.has(skill_id):
				continue
			var partner: Dictionary = db.skills[skill_id]
			if skill.apply != "" and partner.consume == skill.apply:
				return {"name": other.name, "skill": partner.name, "first": false,
					"state": STATES.get(skill.apply, skill.apply), "bonus": partner.combo_power,
					"delay": partner.combo_delay}
			if skill.consume != "" and partner.apply == skill.consume:
				return {"name": other.name, "skill": partner.name, "first": true,
					"state": STATES.get(skill.consume, skill.consume), "bonus": skill.combo_power,
					"delay": skill.combo_delay}
	return {}
