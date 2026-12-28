@tool
extends Resource
## 属性配置。职业使用基础值，角色和装备使用增减量。

@export_group("五项属性")
## 生命上限。属性相加后最低为 1。
@export var hp: int = 0
## 攻击。也影响治疗量。
@export var atk: int = 0
## 防御。伤害结算时从攻击中扣除。
@export var def: int = 0
## 速度。数值越高，两次行动之间的等待越短。
@export var spd: int = 0
## 移动点。进入灌木需消耗两点。
@export var mov: int = 0


func stats() -> Dictionary:
	return {"hp": hp, "atk": atk, "def": def, "spd": spd, "mov": mov}
