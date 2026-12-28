@tool
@icon("res://asset/grove/icons/star.png")
class_name IronRavenSkill
extends Resource
## 战斗技能。攻击、治疗、护盾共用同一组施法和连招参数。

@export_group("技能")
## 唯一技能 ID，供职业引用。
@export var id: String = ""
## 技能名，建议 2 至 4 字。
@export var name: String = ""
## 技能栏图标。
@export_enum("sword", "shield", "arrow", "mark", "heal", "sun", "dagger", "bolt", "axe", "skull", "fire", "star")
var icon: String = "sword"
## 效果简介，优先说明附加状态与连招条件。
@export_multiline var desc: String = ""
## 效果。damage 伤害，heal 治疗，guard 护盾。
@export_enum("damage", "heal", "guard") var kind: String = "damage"
## 目标。enemy 敌军，ally 友军含自己，self 仅自己。
@export_enum("enemy", "ally", "self") var target: String = "enemy"
## 伤害为攻击 + 威力 − 防御，治疗为攻击 + 威力，护盾为固定威力。
@export var power: int = 0

@export_group("距离和时机")
## 最短施法距离。允许对自己使用时设为 0。
@export_range(0, 32, 1, "or_greater") var min_range: int = 1
## 最远施法距离，横竖格数相加。
@export_range(0, 32, 1, "or_greater") var max_range: int = 1
## 效果覆盖目标周围的格数，0 为单体。
@export_range(0, 12, 1, "or_greater") var radius: int = 0
## 是否要求能看见目标。
@export var los: bool = true
## 施放后不可使用的自身行动次数。
@export_range(0, 10, 1, "or_greater") var cooldown: int = 0
## 本次行动后的等待百分比，100 为正常，数值越低越快。
@export_range(1, 300, 1, "or_greater", "suffix:%") var delay: int = 100

@export_group("状态与连招")
## 附加状态。依次为无、标记、破甲、迟滞、灼烧、守备。
@export_enum("无", "mark", "break", "slow", "burn", "guard") var apply: String = "无"
## 消耗目标身上的指定状态后触发连招。
@export_enum("无", "mark", "break", "slow", "burn", "guard") var consume: String = "无"
## 触发连招时增加的威力。
@export_range(0, 30, 1, "or_greater") var combo_power: int = 0
## 触发连招时额外延后目标行动的时间刻度。
@export_range(0, 300, 1, "or_greater") var combo_delay: int = 0
## 将目标推离施法者的格数。
@export_range(0, 5, 1, "or_greater") var push: int = 0


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "desc": desc, "icon": icon, "kind": kind, "target": target,
		"min_range": min_range, "max_range": max_range, "radius": radius, "power": power,
		"cooldown": cooldown, "delay": delay,
		"apply": "" if apply == "无" else apply,
		"consume": "" if consume == "无" else consume,
		"combo_power": combo_power, "combo_delay": combo_delay, "push": push, "los": los,
	}
