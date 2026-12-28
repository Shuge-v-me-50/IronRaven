@tool
@icon("res://asset/grove/icons/armor.png")
class_name IronRavenGear
extends "res://scripts/content/stats.gd"
## 装备。继承的五项属性表示穿戴时的加成。

@export_group("装备")
## 唯一装备 ID。营地中每个 ID 只有一件。
@export var id: String = ""
## 装备名，建议 2 至 6 字。
@export var name: String = ""
## 部位。weapon 武器，armor 护甲，charm 饰品。
@export_enum("weapon", "armor", "charm") var slot: String = "weapon"
## 可用职业 ID，留空表示全职业可用。
@export var jobs: Array[String] = []
## 装备说明。
@export_multiline var desc: String = ""

@export_group("每次锻造增加", "forge_")
## 每升一级增加的生命上限。五项均为 0 时无法锻造。
@export_range(0, 99, 1) var forge_hp: int = 0
## 每升一级增加的攻击。
@export_range(0, 99, 1) var forge_atk: int = 0
## 每升一级增加的防御。
@export_range(0, 99, 1) var forge_def: int = 0
## 每升一级增加的速度。
@export_range(0, 99, 1) var forge_spd: int = 0
## 每升一级增加的移动。
@export_range(0, 99, 1) var forge_mov: int = 0


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "slot": slot,
		"stats": stats(), "jobs": jobs.duplicate(), "desc": desc,
		"forge": {
			"hp": forge_hp, "atk": forge_atk, "def": forge_def,
			"spd": forge_spd, "mov": forge_mov,
		},
	}
