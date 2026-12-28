@tool
@icon("res://asset/grove/icons/sword.png")
class_name IronRavenUnit
extends "res://scripts/content/stats.gd"
## 佣兵或敌人的模板。继承的五项属性表示个人加成。

@export_group("角色")
## 唯一模板 ID。请使用小写英文、数字和下划线，以字母开头。
@export var id: String = ""
## 中文姓名，建议 2 至 4 字。
@export var name: String = ""
## 职业 ID，对应 data/jobs 目录内的配置。
@export var job: String = ""
## 立绘与棋子共用的美术 ID，多名角色可复用一套美术。
@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, "captain,ranger,cleric,duelist,raider,bowman,hexer,baron")
var art: String = "captain"
## 营地小传。
@export_multiline var bio: String = ""
## 起始装备 ID，每个部位限一件。
@export var gear: Array[String] = []


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "job": job, "art": art,
		"bio": bio, "gear": gear.duplicate(), "bonus": stats(),
	}
