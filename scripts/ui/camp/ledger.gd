extends RefCounted
## 营地的物品来源、属性比较与连招查询。预览只读取战役进度，不改动装备。

const Catalog := preload("res://scripts/content/catalog.gd")
const Progress := preload("res://scripts/content/progress.gd")

const STAT_NAMES := {"hp": "生命", "atk": "攻击", "def": "防御", "spd": "速度", "mov": "移动"}
const SLOT_NAMES := {"weapon": "武器", "armor": "护甲", "charm": "饰品"}
const STATES := {"mark": "标记", "break": "破甲", "slow": "迟滞", "burn": "灼烧", "guard": "守备"}
const ICONS := {
	"oak_shield": "shield", "yew_bow": "arrow", "ash_staff": "sun", "twin_knives": "dagger",
	"wind_charm": "charm", "iron_mail": "armor", "raven_blade": "sword",
}

var _db: Catalog
var _progress: Progress
var _sources := {}
var members: Array = []
var joins_after := {}


func _init(db: Catalog, progress: Progress) -> void:
	_db = db
	_progress = progress
	# 已入队名单优先。后续按战役顺序预告新成员和最早可得的装备。
	var campaign := progress.book
	members = progress.roster.duplicate()
	for id in campaign.roster_for(campaign.maps.size()):
		if db.units.has(id) and id not in members:
			members.append(id)
	for id in campaign.initial_roster:
		_record_loadout(id, "")
	for field in campaign.maps:
		if field == null:
			continue
		for id in campaign.members_after(field.id):
			joins_after[id] = field.title
			_record_loadout(id, field.title)
		if db.gear.has(field.reward) and not _sources.has(field.reward):
			_sources[field.reward] = "首通「%s」" % field.title


func _record_loadout(unit: String, title: String) -> void:
	if not _db.units.has(unit):
		return
	var note := "首通「%s」后，" % title if title != "" else ""
	for item in _db.units[unit].gear:
		if not _sources.has(item) and _db.can_equip(unit, item):
			_sources[item] = note + "%s入队时带来" % _db.units[unit].name


func item_icon(item: String, slot: String) -> String:
	return ICONS.get(item, slot)


func source(item: String) -> String:
	return _sources.get(item, "尚未获得")


func item_name(item: String) -> String:
	var rank: int = _progress.ranks.get(item, 0)
	var title: String = _db.gear[item].name
	return "%s +%d" % [title, rank] if rank else title


func bonus_text(item: String) -> String:
	var parts := PackedStringArray()
	var gains := _progress.gear_stats(item)
	for stat in Catalog.STAT_KEYS:
		var value: int = gains[stat]
		if value:
			parts.append("%s %+d" % [STAT_NAMES[stat], value])
	return "  ".join(parts)


## 直接统计实际穿戴的装备。若负加成触发下限，用合计反推会高估装备收益。
func stat_detail(state: Dictionary, key: String) -> String:
	var job: Dictionary = _db.jobs[state.job]
	var base: int = job.stats[key]
	var personal: int = _db.units[state.unit].bonus[key]
	var growth: int = job.growth[key] * (state.level - 1)
	var gear := 0
	var forge := 0
	for item in state.gear:
		var original: int = _db.gear[item].stats[key]
		gear += original
		forge += int(_progress.gear_stats(item)[key]) - original
	var detail := "职业 %d  ·  个人 %+d  ·  成长 %+d" % [base, personal, growth]
	detail += "\n装备基础 %+d  ·  锻造 %+d  ·  合计 %d" % [gear, forge, state[key]]
	if base + personal + growth + gear + forge < state[key]:
		detail += "（已取下限）"
	return detail


## 仅列出下一次锻造会改变的数值。背包中的物品也可以直接比较。
func forge_preview(item: String) -> String:
	if _progress.forge_cost(item) == 0:
		return ""
	var before := _progress.gear_stats(item)
	var after := _progress.gear_stats(item, _progress.ranks[item] + 1)
	var parts := PackedStringArray()
	for stat in Catalog.STAT_KEYS:
		if before[stat] != after[stat]:
			var old := "%+d" % before[stat] if before[stat] else "0"
			parts.append("%s %s → %+d" % [STAT_NAMES[stat], old, after[stat]])
	return "  ".join(parts)


func job_text(item: String) -> String:
	var jobs := PackedStringArray()
	for id in _db.gear[item].jobs:
		jobs.append(_db.jobs[id].name)
	return "、".join(jobs) if not jobs.is_empty() else "全部职业"


## 顺序固定为当前、可装备、可转交、职业不符、未获得。空字符串表示可卸下当前装备。
func choices(unit: String, slot: String) -> Array:
	var current := _progress.equipped(unit, slot)
	var own := []
	var free := []
	var transferable := []
	var unavailable := []
	var locked := []
	for id in _progress.inventory:
		if _db.gear[id].slot != slot:
			continue
		if current == id:
			own.append(id)
		elif not _db.can_equip(unit, id):
			unavailable.append(id)
		elif _progress.owner_of(id).is_empty():
			free.append(id)
		else:
			transferable.append(id)
	for id in _sources:
		if _db.gear.has(id) and _db.gear[id].slot == slot and id not in _progress.inventory:
			locked.append(id)
	if current != "":
		own.append("")
	return own + free + transferable + unavailable + locked


func preview(unit: String, slot: String, item: String, upgrade := false) -> Dictionary:
	var current := _progress.equipped(unit, slot)
	var gear: Array = _progress.loadouts[unit].duplicate()
	gear.erase(current)
	if item != "":
		gear.append(item)
	return _progress.preview_loadout(unit, gear, item if upgrade else "")


func transferable_to(unit: String, item: String) -> bool:
	return item in _progress.inventory and _db.can_equip(unit, item) and _progress.owner_of(item) != unit


## 优先列出已入队佣兵。以实际职业技能查找连招，新增角色可直接加入。
func partners(selected: Dictionary, unit: String) -> Array:
	if selected.apply == "" and selected.consume == "":
		return []
	var matches := []
	for id in _progress.roster:
		if id == unit:
			continue
		for skill_id in _db.jobs[_db.units[id].job].skills:
			var other: Dictionary = _db.skills[skill_id]
			if selected.apply != "" and selected.apply == other.consume:
				matches.append({"unit": id, "skill": other, "first": false, "state": selected.apply})
			if selected.consume != "" and selected.consume == other.apply:
				matches.append({"unit": id, "skill": other, "first": true, "state": selected.consume})
	return matches


static func reach(skill: Dictionary) -> String:
	if skill.target == "self":
		return "自身"
	if skill.min_range == skill.max_range:
		return "%d 格" % skill.max_range
	return "%d 至 %d 格" % [skill.min_range, skill.max_range]


static func cooldown(skill: Dictionary) -> String:
	return "无冷却" if skill.cooldown == 0 else "冷却 %d 次" % skill.cooldown
