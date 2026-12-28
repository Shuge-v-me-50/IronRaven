extends RefCounted
## 战役进度。UI 通过 equip、unequip 和 finish_contract 修改，读取字段可直接展示。

const Catalog := preload("res://scripts/content/catalog.gd")
const DEFAULT_SAVE := "user://iron_raven.json"
const SAVE_VERSION := 2
const FIRST_MEDALS := 2
const REPLAY_MEDALS := 1
const FORGE_COSTS := [1, 2]
const MAX_RANK := Catalog.MAX_RANK
const MAX_MEDALS := 2_147_483_647
static var CONTRACTS: Array:
	get: return Catalog.CAMPAIGN.ids()
static var DEFAULT_REWARDS: Array:
	get: return Catalog.DEFAULT_REWARDS
static var INITIAL_ROSTER: Array:
	get: return Catalog.CAMPAIGN.roster_for(0)
const Book = preload("res://scripts/content/campaign.gd")
var book: Book
const XP_PER_LEVEL := 100
const MAX_LEVEL := Catalog.MAX_LEVEL
const WIN_XP := 70
const KILL_XP := 10

var unlocked: int = 0
var cleared: Array = []
var roster: Array = []
var inventory: Array = []
var levels: Dictionary = {}
var xp: Dictionary = {}
var loadouts: Dictionary = {}
var medals: int = 0
var ranks: Dictionary = {}
var last_error: String = ""

var _db: Catalog
var _path: String


## 传入空路径可在内存中试玩。正常游戏仅在发生修改时写盘。
func _init(db: Catalog, save_path: String = DEFAULT_SAVE, campaign: Book = Catalog.CAMPAIGN) -> void:
	_db = db
	book = campaign
	_path = save_path
	_start_campaign()
	load_game()


func _start_campaign() -> void:
	unlocked = 0
	cleared = []
	roster = []
	inventory = []
	levels = {}
	xp = {}
	loadouts = {}
	medals = 0
	ranks = {}
	for id in book.roster_for(0):
		_recruit(id, 1)


func _recruit(id: String, level: int) -> void:
	if id in roster or not _db.units.has(id):
		return
	roster.append(id)
	levels[id] = level
	xp[id] = 0
	loadouts[id] = []
	for item in _db.units.get(id, {}).get("gear", []):
		if item not in inventory and _db.can_equip(id, item):
			inventory.append(item)
			ranks[item] = 0
			loadouts[id].append(item)


func equipped(unit_id: String, slot: String) -> String:
	for item in loadouts.get(unit_id, []):
		if _db.gear[item].slot == slot:
			return item
	return ""


func owner_of(gear_id: String) -> String:
	for id in roster:
		if gear_id in loadouts[id]:
			return id
	return ""


## 查询装备总加成。可指定品阶进行预览，不会改动背包或模板。
func gear_stats(gear_id: String, rank: int = -1) -> Dictionary:
	return _db.gear_stats(gear_id, int(ranks.get(gear_id, 0)) if rank == -1 else rank)


## 0 表示未获得、已满级或未设置任何锻造加成。
func forge_cost(gear_id: String) -> int:
	if gear_id not in inventory or not _db.gear.has(gear_id):
		return 0
	var rank: int = ranks.get(gear_id, 0)
	if rank < 0 or rank >= MAX_RANK:
		return 0
	return FORGE_COSTS[rank] if _db.can_forge(gear_id) else 0


## 锻造只改变这件物品的品阶。持有者和穿戴部位保持不变。
func forge(gear_id: String) -> bool:
	var cost := forge_cost(gear_id)
	if cost == 0:
		last_error = "这件装备无法继续锻造。"
		return false
	if medals < cost:
		last_error = "铁徽不足，还需 %d 枚。" % (cost - medals)
		return false
	var before := medals
	var rank: int = ranks[gear_id]
	medals -= cost
	ranks[gear_id] = rank + 1
	if save_game():
		return true
	medals = before
	ranks[gear_id] = rank
	return false


## 同一物品只有一份。转交和换装作为一次修改写入，写入失败时恢复装备。
func equip(unit_id: String, gear_id: String) -> bool:
	if unit_id not in roster or gear_id not in inventory or not _db.can_equip(unit_id, gear_id):
		last_error = "佣兵未入队、尚未获得装备或职业不符。"
		return false
	var owner := owner_of(gear_id)
	if owner == unit_id:
		last_error = ""
		return true
	var old := loadouts.duplicate(true)
	if owner != "":
		loadouts[owner].erase(gear_id)
	loadouts[unit_id].erase(equipped(unit_id, _db.gear[gear_id].slot))
	loadouts[unit_id].append(gear_id)
	if save_game():
		return true
	loadouts = old
	return false


func unequip(unit_id: String, slot: String) -> bool:
	var item := equipped(unit_id, slot)
	if item.is_empty():
		last_error = "该部位没有装备。"
		return false
	var old := loadouts.duplicate(true)
	loadouts[unit_id].erase(item)
	if save_game():
		return true
	loadouts = old
	return false


## 只覆盖已入队友方的等级与装备。保留出生点的 ID、位置、首领标志和关卡加成。
func resolve_unit(spawn: Dictionary) -> Dictionary:
	var id: String = spawn.get("unit", "")
	if spawn.get("side", 0) != 0 or id not in roster:
		return _db.resolve_unit(spawn)
	return _resolve_loadout(spawn, loadouts[id])


## 营地换装与战役使用同一套合成逻辑。传入的预览装备不会写回真实装备栏。
func preview_loadout(unit_id: String, gear: Array, forge_next: String = "") -> Dictionary:
	if unit_id not in roster:
		return {}
	return _resolve_loadout({"unit": unit_id}, gear, forge_next)


func _resolve_loadout(spawn: Dictionary, gear: Array, forge_next: String = "") -> Dictionary:
	var merged := spawn.duplicate()
	merged.level = levels[spawn.unit]
	merged.gear = gear
	merged.ranks = ranks.duplicate()
	if forge_next != "" and forge_cost(forge_next) > 0:
		merged.ranks[forge_next] += 1
	return _db.resolve_unit(merged)


## 击杀经验由参战者共享，失败也保留。participants 使用模板 ID，空数组代表当前全队。
func finish_contract(
	index: int, won: bool, kills: int, participants: Array = [], reward_id: String = ""
) -> Dictionary:
	var result := {"xp": 0, "leveled": [], "reward": "", "first": false, "saved": false, "medals": 0}
	result.joined = []
	var contracts := book.ids()
	if index < 0 or index > unlocked or index >= contracts.size():
		last_error = "委托尚未开放。"
		return result
	var amount := (WIN_XP if won else 0) + maxi(0, kills) * KILL_XP
	result.xp = amount
	for id in roster:
		if not participants.is_empty() and id not in participants:
			continue
		var total := int(xp[id]) + amount
		var next := mini(MAX_LEVEL, int(levels[id]) + floori(float(total) / XP_PER_LEVEL))
		if next > levels[id]:
			result.leveled.append(id)
		levels[id] = next
		xp[id] = 0 if next == MAX_LEVEL else total % XP_PER_LEVEL
	if won and index not in cleared:
		result.first = true
		cleared.append(index)
		unlocked = mini(contracts.size() - 1, index + 1)
		for member in book.members_after(contracts[index]):
			if member not in roster and _db.units.has(member):
				_recruit(member, levels[roster.front()] if not roster.is_empty() else 1)
				result.joined.append(member)
		var reward: String = reward_id if _db.gear.has(reward_id) else book.rewards()[index]
		if _db.gear.has(reward) and reward not in inventory:
			inventory.append(reward)
			ranks[reward] = 0
			result.reward = reward
	if won:
		var award := FIRST_MEDALS if result.first else REPLAY_MEDALS
		result.medals = mini(award, MAX_MEDALS - medals)
		medals += result.medals
	result.saved = save_game()
	return result


func reset() -> bool:
	var previous := _snapshot()
	previous.roster = roster
	_start_campaign()
	if save_game():
		return true
	_restore(previous)
	return false


func _snapshot() -> Dictionary:
	# 保存当时的名册，用来区分损坏的角色数据和更新后新增的成员。
	return {
		"version": SAVE_VERSION, "cleared": cleared, "inventory": inventory,
		"contracts": book.ids().slice(0, cleared.size()), "members": roster.duplicate(),
		"levels": levels, "xp": xp, "loadouts": loadouts,
		"medals": medals, "ranks": ranks,
	}


func _restore(data: Dictionary) -> void:
	cleared = data.cleared
	unlocked = maxi(0, mini(book.ids().size() - 1, cleared.size()))
	roster = data.roster
	levels = data.levels
	xp = data.xp
	inventory = data.inventory
	loadouts = data.loadouts
	medals = data.medals
	ranks = data.ranks


## 不在当前对象上解析。只有整个候选存档验证通过才替换内存数据。
func load_game() -> bool:
	last_error = ""
	if _path.is_empty():
		return true
	var found := false
	for suffix in ["", ".tmp", ".bak"]:
		var file_path: String = _path + suffix
		if not FileAccess.file_exists(file_path):
			continue
		found = true
		var data := _read_valid(file_path)
		if data.is_empty():
			continue
		_restore(data)
		if suffix != "":
			last_error = "主存档不可用，已恢复有效副本。"
		return true
	if found:
		last_error = "存档损坏或版本不兼容，保留当前进度。"
	return false


## 先写入并回读临时文件，备份最近一次有效进度，再以同目录重命名提交。
func save_game() -> bool:
	last_error = ""
	if _path.is_empty():
		return true
	var path := ProjectSettings.globalize_path(_path)
	var temp := path + ".tmp"
	var backup := path + ".bak"
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return _fail_save("无法创建存档目录")
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return _fail_save("无法创建临时存档")
	file.store_string(JSON.stringify(_snapshot()))
	file.flush()
	var written := file.get_error() == OK
	file.close()
	if not written or _read_valid(temp).is_empty():
		return _fail_save("临时存档校验失败")
	# 修订资料时可能暂时移除旧职业或关卡。不可读的原档先保留，避免开发时误覆盖。
	var primary := _read_valid(path)
	if primary.is_empty() and FileAccess.file_exists(path):
		var archive := path + ".preserved_%d_%d" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()]
		if DirAccess.copy_absolute(path, archive) != OK:
			return _fail_save("无法保留原始存档")
	if not primary.is_empty():
		if DirAccess.copy_absolute(path, backup) != OK:
			return _fail_save("无法备份当前存档")
	elif _read_valid(backup).is_empty():
		if DirAccess.copy_absolute(temp, backup) != OK:
			return _fail_save("无法创建首份备份")
	if DirAccess.rename_absolute(temp, path) != OK:
		return _fail_save("无法替换主存档")
	return true


func _fail_save(reason: String) -> bool:
	last_error = reason + "，请检查磁盘与写入权限。"
	return false


func _read_valid(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 1024 * 128:
		return {}
	var parser := JSON.new()
	var status := parser.parse(file.get_as_text())
	file.close()
	if status != OK or not (parser.data is Dictionary):
		return {}
	var data: Dictionary = parser.data
	if not _integer_between(data.get("version"), 1, SAVE_VERSION):
		return {}
	for key in ["levels", "xp", "loadouts"]:
		if not (data.get(key) is Dictionary):
			return {}
	if not (data.get("cleared") is Array) or not (data.get("inventory") is Array):
		return {}
	var contracts := book.ids()
	if data.cleared.size() > contracts.size():
		return {}
	if data.has("contracts") and (not data.contracts is Array or data.contracts != contracts.slice(0, data.cleared.size())):
		return {}
	for i in data.cleared.size():
		if not _integer_between(data.cleared[i], i, i):
			return {}
		data.cleared[i] = i
	var expected := book.roster_for(data.cleared.size())
	if expected.is_empty():
		return {}
	# 第一版和早期第二版没有成员清单。只对完整的旧版默认三人或四人档补齐新增角色。
	if data.has("members"):
		if not data.members is Array or data.members.is_empty():
			return {}
		var unique := {}
		for id in data.members:
			if not id is String or id not in expected or unique.has(id):
				return {}
			unique[id] = true
		data.roster = data.members.duplicate()
	else:
		data.roster = expected.duplicate()
		var original := ["captain","ranger","cleric"]
		if not data.cleared.is_empty():
			original.append("duelist")
		if expected.size() > original.size() and data.levels.size() == original.size():
			for id in original:
				if not expected.has(id):
					return {}
			data.roster = original
	var owned := {}
	for item in data.inventory:
		if not (item is String) or not _db.gear.has(item) or owned.has(item):
			return {}
		owned[item] = true
	if not _validate_forge(data, owned):
		return {}
	for key in ["levels", "xp", "loadouts"]:
		if data[key].size() != data.roster.size():
			return {}
	var worn := {}
	for id in data.roster:
		if not _db.units.has(id) or not _integer_between(data.levels.get(id), 1, MAX_LEVEL):
			return {}
		if not _integer_between(data.xp.get(id), 0, XP_PER_LEVEL - 1):
			return {}
		data.levels[id] = int(data.levels[id])
		data.xp[id] = int(data.xp[id])
		if data.levels[id] == MAX_LEVEL and data.xp[id] != 0:
			return {}
		if not (data.loadouts.get(id) is Array):
			return {}
		var slots := []
		for item in data.loadouts[id]:
			if not (item is String) or not owned.has(item) or worn.has(item):
				return {}
			if not _db.can_equip(id, item) or _db.gear[item].slot in slots:
				return {}
			worn[item] = id
			slots.append(_db.gear[item].slot)
	# 先验证旧成员的全部字段，再按新目录添加已满足招募条件者。
	# 不从原持有者身上夺走装备。加载保持只读，下一次正常保存才更新文件。
	var existing_level: int = data.levels[data.roster[0]]
	for id in expected:
		if id in data.roster:
			continue
		if not _db.units.has(id):
			return {}
		data.levels[id] = existing_level
		data.xp[id] = 0
		data.loadouts[id] = []
		for item in _db.units[id].gear:
			if item not in data.inventory and _db.can_equip(id, item):
				data.inventory.append(item)
				data.ranks[item] = 0
				data.loadouts[id].append(item)
	data.roster = expected
	return data


func _validate_forge(data: Dictionary, owned: Dictionary) -> bool:
	# 旧档没有重复通关次数。仅按已首通的委托补发，首次正常保存后永久转为第二版。
	if int(data.version) == 1:
		if data.has("medals") or data.has("ranks"):
			return false
		data.medals = data.cleared.size() * FIRST_MEDALS
		data.ranks = {}
		for id in owned:
			data.ranks[id] = 0
		return true
	if not _integer_between(data.get("medals"), 0, MAX_MEDALS):
		return false
	if not data.get("ranks") is Dictionary or data.ranks.size() != owned.size():
		return false
	data.medals = int(data.medals)
	for id in owned:
		if not _integer_between(data.ranks.get(id), 0, MAX_RANK):
			return false
		data.ranks[id] = int(data.ranks[id])
	return true


static func _integer_between(value: Variant, low: int, high: int) -> bool:
	if not (value is int or value is float):
		return false
	return value >= low and value <= high and value == int(value)
