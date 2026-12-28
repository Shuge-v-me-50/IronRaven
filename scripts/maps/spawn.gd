@tool
@icon("res://asset/grove/icons/mark.png")
class_name IronRavenSpawn
extends Resource
## 一处出生点。unit 对应 data/units 中的角色模板，可在不同关卡重复使用。
## id 用于在战场上区分同模板的实例，例如 scout_1 和 scout_2。

@export var id: String = "unit_1"
@export var unit: String = "captain"
@export_enum("佣兵团", "敌军") var side: int = 0
@export var pos: Vector2i
@export_range(1, 20) var level: int = 1
@export var leader: bool = false
## 默认使用模板装备。开启后可为这一个实例指定装备，空数组即卸下全部装备。
@export var override_gear: bool = false
@export var gear: PackedStringArray = []
## 仅此实例的装备品阶。键填当前穿戴的装备编号，值填 1 或 2，未填即 +0。
## 关闭自选装备时可为模板默认装备设置品阶。工坊试战不消耗战役铁徽。
@export var ranks: Dictionary[String, int] = {}
## 个体加成，支持 hp / atk / def / spd / mov，可填负数。
@export var bonus: Dictionary[String, int] = {}


func record() -> Dictionary:
	var out := {"id": id, "unit": unit, "side": side, "pos": pos, "level": level, "leader": leader}
	if override_gear:
		out.gear = Array(gear)
	if not ranks.is_empty():
		out.ranks = ranks.duplicate()
	if not bonus.is_empty():
		out.bonus = bonus.duplicate()
	return out


func configure(data: Dictionary) -> void:
	id = data.id
	unit = data.unit
	side = data.side
	pos = data.pos
	level = data.level
	leader = data.leader
	override_gear = data.has("gear")
	gear = PackedStringArray(data.get("gear", []))
	ranks.assign(data.get("ranks", {}))
	bonus.assign(data.get("bonus", {}))
