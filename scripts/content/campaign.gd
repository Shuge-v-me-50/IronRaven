@tool
@icon("res://asset/grove/icons/weapon.png")
class_name IronRavenCampaign
extends Resource
## 战役目录。将工坊导出的 .tres 放进项目，在 maps 末尾加一项并拖入资源。
## 关卡名称、地形和奖励从各自的地图读取。已发行存档建议只追加新关卡。

const Field = preload("res://scripts/maps/battlefield.gd")

@export var region: String = "灰河边境"
## 初始队伍。新入队佣兵的等级与队伍首位成员相同。
@export var initial_roster: Array[String] = ["captain", "ranger", "cleric"]
## 以新成员的角色模板 ID 为键、招募所需的关卡 ID 为值。例如 duelist 对应 ford。
@export var recruits: Dictionary[String, String] = {}
## 顺序同时决定解锁条件。每张关卡的 ID 应当唯一。
@export var maps: Array[Field] = []
## 可选的作战提示。以关卡 ID 为键。
@export var tactics: Dictionary[String, String] = {}
## 全部委托完成时的结尾。
@export_multiline var epilogue: String = "所有委托均已完成，可在营地调整装备后重玩。"


func ids() -> Array:
	var result := []
	for field in maps:
		if field != null:
			result.append(field.id)
	return result


func rewards() -> Array:
	var result := []
	for field in maps:
		if field != null:
			result.append(field.reward)
	return result


func find_field(id: String) -> Resource:
	for field in maps:
		if field != null and field.id == id:
			return field
	return null


func members_after(id: String) -> Array:
	var result := []
	for member in recruits:
		if recruits[member] == id and member not in initial_roster:
			result.append(member)
	return result


## 第 N 张委托结算后的可用名单。按章节顺序排列，同章按配置顺序。
func roster_for(cleared_count: int) -> Array:
	var result := []
	for id in initial_roster:
		if not result.has(id):
			result.append(id)
	for i in clampi(cleared_count, 0, maps.size()):
		if maps[i] != null:
			for member in members_after(maps[i].id):
				if not result.has(member):
					result.append(member)
	return result


func problems() -> Array[String]:
	var errors: Array[String] = []
	if maps.is_empty():
		errors.append("战役中还没有关卡")
	var seen := {}
	for i in maps.size():
		var field := maps[i]
		if field == null:
			errors.append("第 %d 份委托未指定地图" % (i+1))
		elif not field.id.is_valid_ascii_identifier() or seen.has(field.id):
			errors.append("第 %d 份委托的 ID 无效或重复" % (i+1))
		else:
			seen[field.id] = true
	if initial_roster.is_empty():
		errors.append("请为战役指定至少一名初始佣兵")
	var members := {}
	for member in initial_roster:
		if not member.is_valid_ascii_identifier() or members.has(member):
			errors.append("初始成员 ID 无效或重复  ·  %s" % member)
		members[member] = true
	for member in recruits:
		if not member.is_valid_ascii_identifier() or members.has(member):
			errors.append("招募成员 ID 无效或重复  ·  %s" % member)
		if not seen.has(recruits[member]):
			errors.append("%s 的招募条件指向未知关卡 %s" % [member, recruits[member]])
	return errors
