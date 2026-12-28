@tool
@icon("res://asset/grove/icons/weapon.png")
class_name IronRavenJob
extends "res://scripts/content/stats.gd"
## 职业。继承的五项属性表示一级时的基础值。

@export_group("职业")
## 唯一职业 ID，供角色和装备限制引用。
@export var id: String = ""
## 职业名。
@export var name: String = ""
## 技能 ID，按技能栏顺序排列，首项须为无冷却的普通攻击。
@export var skills: Array[String] = []
## 角色定位与连招提示。
@export_multiline var desc: String = ""

@export_group("每级增加", "gain_")
## 每升一级增加的生命上限。
@export var gain_hp: int = 0
## 每升一级增加的攻击。
@export var gain_atk: int = 0
## 每升一级增加的防御。
@export var gain_def: int = 0
## 每升一级增加的速度。
@export var gain_spd: int = 0
## 每升一级增加的移动点。
@export var gain_mov: int = 0


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "desc": desc, "skills": skills.duplicate(),
		"stats": stats(),
		"growth": {
			"hp": gain_hp, "atk": gain_atk, "def": gain_def,
			"spd": gain_spd, "mov": gain_mov,
		},
	}
