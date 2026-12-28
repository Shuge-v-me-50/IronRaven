@tool
@icon("res://asset/grove/icons/shield.png")
class_name IronRavenField
extends Resource
## 铁鸦战记地图库。通过实用的等宽字符图或游戏内关卡工坊编辑。
## 所有坐标从 (0, 0) 开始，字符串的列为 x，行号为 y。

const Spawn = preload("res://scripts/maps/spawn.gd")

@export var id: String = "field"
@export var title: String = "无名渡口"
@export_multiline var intro: String = ""
@export_enum("river", "amber", "mist") var biome: String = "river"
@export_enum("eliminate", "leader", "capture") var objective: String = "eliminate"
## 仅占领战使用，站到此格并完成本次行动即可。
@export var target: Vector2i
## 行动次数上限，包含敌我双方。0 为不限。
@export_range(0, 999) var limit: int = 0
@export var reward: String = ""
## . 草地，d 泥路，g 灌木，s 石台，b 桥，~ 水，# 巨石，t 树，r 断柱
@export_multiline var layout: String = "......\n......\n......\n......\n......\n......"
@export var spawns: Array[Spawn] = []


func record() -> Dictionary:
	var rows := Array(layout.strip_edges().replace("\r", "").split("\n"))
	var all_spawns := []
	for item in spawns:
		if item != null:
			all_spawns.append(item.record())
	return {
		"id": id, "name": title, "intro": intro, "biome": biome,
		"objective": objective, "target": target, "limit": limit, "reward": reward,
		"rows": rows, "width": 0 if rows.is_empty() else rows[0].length(), "height": rows.size(), "spawns": all_spawns,
	}


func configure(data: Dictionary) -> void:
	id = data.id
	title = data.name
	intro = data.intro
	biome = data.biome
	objective = data.objective
	target = data.target
	limit = data.limit
	reward = data.reward
	layout = "\n".join(data.rows)
	spawns.clear()
	for entry in data.spawns:
		var item := Spawn.new()
		item.configure(entry)
		spawns.append(item)
