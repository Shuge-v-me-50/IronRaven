@tool
extends RefCounted
## 从原生资源生成只读配置仓库。战斗使用 resolve_unit 返回的独立副本。

const UNIT_DATA := preload("res://scripts/content/unit_data.gd")
const JOB_DATA := preload("res://scripts/content/job_data.gd")
const SKILL_DATA := preload("res://scripts/content/skill_data.gd")
const GEAR_DATA := preload("res://scripts/content/gear_data.gd")
const ART_IDS := ["captain", "ranger", "cleric", "duelist", "raider", "bowman", "hexer", "baron"]
const STAT_KEYS := ["hp", "atk", "def", "spd", "mov"]
const SLOTS := ["weapon", "armor", "charm"]
const CAMPAIGN := preload("res://data/campaign.tres")
static var DEFAULT_REWARDS: Array:
	get: return CAMPAIGN.rewards()
const STATUS_IDS := ["", "mark", "break", "slow", "burn", "guard"]
const ICON_IDS := [
	"sword", "shield", "arrow", "mark", "heal", "sun",
	"dagger", "bolt", "axe", "skull", "fire", "star",
]
const MAX_LEVEL := 20
const MAX_RANK := 2

var units: Dictionary
var jobs: Dictionary
var skills: Dictionary
var gear: Dictionary
var _errors: Array[String] = []


func _init() -> void:
	units = _read("units", UNIT_DATA, ART_IDS)
	jobs = _read("jobs", JOB_DATA, ART_IDS)
	skills = _read("skills", SKILL_DATA)
	gear = _read("gear", GEAR_DATA)


func _read(folder: String, expected: Script, first: Array = []) -> Dictionary:
	var path := "res://data/%s/" % folder
	var entries := {}
	# ResourceLoader 也能枚举导出后被重映射的资源。
	var files := ResourceLoader.list_directory(path)
	files.sort()
	for file in files:
		if file.get_extension() != "tres":
			continue
		var resource := ResourceLoader.load(path + file)
		if resource == null or resource.get_script() != expected:
			_errors.append("%s%s 未使用对应的配置脚本" % [path, file])
			continue
		var data: Dictionary = resource.to_dict()
		if entries.has(data.id):
			_errors.append("%s%s 的 ID 重复：%s" % [path, file, data.id])
			continue
		entries[data.id] = data
	if entries.is_empty():
		_errors.append("%s 没有有效资源" % path)
	var ordered := {}
	for id in first:
		if entries.has(id):
			ordered[id] = entries[id]
	ordered.merge(entries)
	return ordered


func can_equip(unit_id: String, gear_id: String) -> bool:
	if not units.has(unit_id) or not gear.has(gear_id):
		return false
	var allowed: Array = gear[gear_id].jobs
	var job_id: String = units[unit_id].job
	return jobs.has(job_id) and (allowed.is_empty() or job_id in allowed)


## 无状态计算，供运行时、调校台和自动测试共用。传入的品阶不会写回资源。
func gear_stats(gear_id: String, rank: int = 0) -> Dictionary:
	if not gear.has(gear_id):
		return {}
	var item: Dictionary = gear[gear_id]
	var total: Dictionary = item.stats.duplicate()
	var stage := clampi(rank, 0, MAX_RANK)
	for stat in STAT_KEYS:
		total[stat] += item.forge[stat] * stage
	return total


func can_forge(gear_id: String) -> bool:
	if gear.has(gear_id):
		for stat in STAT_KEYS:
			if gear[gear_id].forge[stat] > 0:
				return true
	return false


## 合成顺序为职业基础、成长、个人、关卡加成、装备。同部位以第一件合法装备为准。
func resolve_unit(spawn: Dictionary) -> Dictionary:
	var unit_id: String = spawn.get("unit", "")
	if not units.has(unit_id):
		return {}
	var template: Dictionary = units[unit_id]
	if not jobs.has(template.job):
		return {}
	var job: Dictionary = jobs[template.job]
	var level := clampi(int(spawn.get("level", 1)), 1, MAX_LEVEL)
	var state := {
		"id": spawn.get("id", unit_id), "unit": unit_id, "name": template.name,
		"art": template.art, "job": template.job, "side": int(spawn.get("side", 0)),
		"pos": spawn.get("pos", Vector2i.ZERO), "leader": bool(spawn.get("leader", false)),
		"level": level, "gear": [], "skills": job.skills.duplicate(),
	}
	var slots := {}
	var bonuses := []
	var ranks: Dictionary = spawn.get("ranks", {}) if spawn.get("ranks", {}) is Dictionary else {}
	for item in spawn.get("gear", template.gear):
		if can_equip(unit_id, item) and not slots.has(gear[item].slot):
			slots[gear[item].slot] = item
			state.gear.append(item)
			var rank = ranks.get(item, 0)
			bonuses.append(gear_stats(item, rank if rank is int else 0))
	var bonus: Dictionary = spawn.get("bonus", {})
	for stat in STAT_KEYS:
		var value := int(job.stats[stat]) + (level - 1) * int(job.growth[stat])
		value += int(template.bonus[stat]) + int(bonus.get(stat, 0))
		for equipped in bonuses:
			value += int(equipped[stat])
		state[stat] = maxi(0 if stat == "def" else 1, value)
	state.max_hp = state.hp
	return state


## 自定义美术只需在 cast 和 faces 里各提供一张同名图。战场缩略图可选。
static func has_art(key: String) -> bool:
	return key.is_valid_ascii_identifier() and ResourceLoader.exists("res://asset/iron/cast/%s.png" % key) and ResourceLoader.exists("res://asset/iron/faces/%s.png" % key)


## 集中报告编辑错误。调用后可在 Inspector 修正资源，再重新构造仓库。
func validate() -> Array[String]:
	var errors: Array[String] = _errors.duplicate()
	var valid_id := RegEx.create_from_string("^[a-z][a-z0-9_]*$")
	for id in CAMPAIGN.roster_for(CAMPAIGN.maps.size()):
		if not units.has(id):
			errors.append("战役名册缺少角色 %s" % id)
	errors.append_array(CAMPAIGN.problems())
	for id in DEFAULT_REWARDS:
		if id != "" and not gear.has(id):
			errors.append("缺少委托战利品 %s" % id)
	for group in [units, jobs, skills, gear]:
		for key in group:
			var data: Dictionary = group[key]
			if valid_id.search(key) == null or key != data.id:
				errors.append("无效或不匹配的配置 ID：%s" % key)
			if data.name.strip_edges().is_empty():
				errors.append("%s 缺少名称" % key)
	for unit in units.values():
		if not jobs.has(unit.job):
			errors.append("%s 未知职业 %s" % [unit.id, unit.job])
		if not has_art(unit.art):
			errors.append("%s 未知美术 %s" % [unit.id, unit.art])
		var slots := []
		for item in unit.gear:
			if not can_equip(unit.id, item):
				errors.append("%s 无法装备 %s" % [unit.id, item])
			elif gear[item].slot in slots:
				errors.append("%s 重复装备部位 %s" % [unit.id, gear[item].slot])
			else:
				slots.append(gear[item].slot)
	for job in jobs.values():
		if job.skills.size() < 1 or job.skills.size() > 4:
			errors.append("%s 须有 1 至 4 个技能" % job.id)
		var known := []
		for id in job.skills:
			if not skills.has(id):
				errors.append("%s 未知技能 %s" % [job.id, id])
			elif id in known:
				errors.append("%s 重复技能 %s" % [job.id, id])
			elif known.is_empty():
				var basic: Dictionary = skills[id]
				if basic.kind != "damage" or basic.target != "enemy" or basic.cooldown != 0:
					errors.append("%s 首项须为无冷却的普通攻击" % job.id)
			known.append(id)
		for stat in STAT_KEYS:
			if job.stats[stat] < (0 if stat == "def" else 1) or job.growth[stat] < 0:
				errors.append("%s 的 %s 基础或成长值无效" % [job.id, stat])
	for item in gear.values():
		if item.slot not in SLOTS:
			errors.append("%s 未知部位 %s" % [item.id, item.slot])
		for job_id in item.jobs:
			if not jobs.has(job_id):
				errors.append("%s 未知职业限制 %s" % [item.id, job_id])
	for skill in skills.values():
		_validate_skill(skill, errors)
	return errors


func _validate_skill(s: Dictionary, errors: Array[String]) -> void:
	if s.icon not in ICON_IDS:
		errors.append("%s 未知技能图标 %s" % [s.id, s.icon])
	if s.kind not in ["damage", "heal", "guard"] or s.target not in ["enemy", "ally", "self"]:
		errors.append("%s 未知效果或目标" % s.id)
	if s.min_range < 0 or s.max_range < s.min_range or s.radius < 0:
		errors.append("%s 无效的距离或半径" % s.id)
	if (s.target == "self" and s.min_range > 0) or (s.target == "enemy" and s.max_range < 1):
		errors.append("%s 无法选中指定目标" % s.id)
	if s.delay <= 0 or s.cooldown < 0 or s.push < 0 or s.combo_power < 0 or s.combo_delay < 0:
		errors.append("%s 无效的等待、冷却、击退或连招参数" % s.id)
	if s.apply not in STATUS_IDS or s.consume not in STATUS_IDS:
		errors.append("%s 使用了未知状态" % s.id)
	if s.consume == "" and (s.combo_power or s.combo_delay):
		errors.append("%s 有连招加成却未指定消耗的状态" % s.id)
