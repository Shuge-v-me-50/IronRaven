@tool
extends "res://scripts/authoring/unit_lab/canvas.gd"
## 选中场景根节点，在检查器拖入角色模板。调校参数只用于预览，无需启动主场景或加载存档。

const Model := preload("res://scripts/authoring/unit_lab/model.gd")
const UnitData := preload("res://scripts/content/unit_data.gd")
const GearData := preload("res://scripts/content/gear_data.gd")
const Effects := preload("res://scripts/combat/effects.gd")
const STAT_NAMES := {"hp": "生命", "atk": "攻击", "def": "防御", "spd": "速度", "mov": "移动"}
const STAT_ICONS := ["heal", "sword", "shield", "bolt", "arrow"]
const SLOT_NAMES := {"weapon": "武器", "armor": "护甲", "charm": "饰品"}
const ITEM_ICONS := {
	"oak_shield": "shield", "yew_bow": "arrow", "ash_staff": "sun", "twin_knives": "dagger",
	"iron_mail": "armor", "wind_charm": "charm", "raven_blade": "sword",
}

@export_group("角色预览")
## 从 data/units 拖入任意角色模板。变更职业和技能配置后请点下方刷新。
@export var 角色模板: Resource = preload("res://data/units/captain.tres"):
	set(value):
		角色模板 = value
		_changed()
## 按正式战役的每级成长合成属性。
@export_range(1, Model.Catalog.MAX_LEVEL, 1) var 预览等级 := 1:
	set(value):
		预览等级 = clampi(value, 1, Model.Catalog.MAX_LEVEL)
		_changed()
## 重新读取角色、职业、装备和技能。不会保存或改写任何配置。
@export_tool_button("刷新角色和关联资源", "Reload") var 刷新配置: Callable = refresh_preview

@export_group("装备试穿")
## 拖入 data/gear 的单件装备。职业限制不符时忽略这件装备并提示原因。
@export var 试穿装备: Resource:
	set(value):
		试穿装备 = value
		_changed()
## 仅对可锻造的试穿件生效，其他默认装备均为 +0。留空或职业不符时保留选择供下次试穿。
@export_enum("+0", "+1", "+2") var 试穿品阶 := 0:
	set(value):
		试穿品阶 = clampi(value, 0, Model.MAX_RANK)
		_changed()
## 开启时试穿只替换同一部位。关闭时只保留试穿件，留空即预览裸装。
@export var 保留其他默认装备 := true:
	set(value):
		保留其他默认装备 = value
		_changed()

@export_group("关卡额外加成")
## 模拟出生点的生命加成。下限为合成后 1 点。
@export_range(-99, 99, 1) var 生命加成 := 0:
	set(value):
		生命加成 = clampi(value, -99, 99)
		_changed()
## 额外攻击也会影响治疗。
@export_range(-99, 99, 1) var 攻击加成 := 0:
	set(value):
		攻击加成 = clampi(value, -99, 99)
		_changed()
## 下限为合成后 0 点。
@export_range(-99, 99, 1) var 防御加成 := 0:
	set(value):
		防御加成 = clampi(value, -99, 99)
		_changed()
## 速度影响通常行动的等待刻度。
@export_range(-99, 99, 1) var 速度加成 := 0:
	set(value):
		速度加成 = clampi(value, -99, 99)
		_changed()
## 每次行动的移动点加成。
@export_range(-99, 99, 1) var 移动加成 := 0:
	set(value):
		移动加成 = clampi(value, -99, 99)
		_changed()

var preview: Dictionary = {}
var _model := Model.new()
var _queued := false


func _ready() -> void:
	super._ready()
	refresh_preview()


func refresh_preview() -> void:
	_sprites.clear()
	_model.refresh()
	_rebuild()


func _changed() -> void:
	if not _queued and is_node_ready():
		_queued = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_queued = false
	var bonus := {"hp": 生命加成, "atk": 攻击加成, "def": 防御加成, "spd": 速度加成, "mov": 移动加成}
	preview = _model.preview(角色模板, 预览等级, 试穿装备, 保留其他默认装备, bonus, 试穿品阶)
	queue_redraw()
	if Engine.is_editor_hint() and is_inside_tree():
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	for key in ["error", "warning"]:
		if preview.get(key, "") != "":
			warnings.append(preview[key])
	for issue in _model.issues:
		if issue not in warnings:
			warnings.append(issue)
	return warnings


func _draw() -> void:
	if preview.is_empty():
		return
	_begin()
	_header()
	if preview.error != "":
		_panel(Rect2(245, 277, 950, 243), PANEL, OCHRE, true)
		_picture("iron/ui/raven", Rect2(686, 308, 68, 68))
		_label("待选择角色", 270, 395, 24, GOLD, 900, 1, true)
		_label(preview.error, 270, 453, 18, CREAM, 900, 1)
	else:
		_profile(preview.state, preview.template, preview.job)
		_stats(preview.state)
		_equipment()
		_skills(preview.job)
	_end()


func _header() -> void:
	_picture("iron/ui/raven", Rect2(35, 14, 48, 48))
	_label("角色调校台", 100, 18, 30, CREAM, 188, 0, true)
	var editing := Engine.is_editor_hint()
	var tip := "使用检查器预览参数，F6 可交互查看" if editing else "临时预览  ·  不影响配置与存档"
	var alert: bool = preview.warning != ""
	_label(preview.warning if alert else tip, 289, 27, 16, RED if alert else MUTED, 628)
	if editing:
		_label("选中根节点  ·  从 data/units 拖入角色模板", 952, 26, 17, GOLD, 452, 2)
	else:
		_button(Rect2(989, 17, 124, 42), "还原参数", _reset, "恢复一级、默认装备、+0 品阶与零加成  ·  Home")
		_button(Rect2(1126, 17, 113, 42), "刷新", refresh_preview, "重新读取配置  ·  R")
		_button(Rect2(1252, 17, 152, 42), "下一角色  ›", _step_unit.bind(1), "切换至下一位角色  ·  右方向键", true, true)


func _profile(unit: Dictionary, template: Dictionary, job: Dictionary) -> void:
	_panel(Rect2(32, 96, 403, 391), PANEL, OCHRE, true)
	var scene := Rect2(34, 98, 399, 245)
	var background := _texture("iron/ui/valley")
	if background:
		draw_texture_rect_region(background, scene, Rect2(291, 0, 836, 513), Color("b6c7d0"))
	var corners := PackedVector2Array([Vector2(34, 116), Vector2(433, 116), Vector2(433, 345), Vector2(34, 345)])
	var low := Color(PANEL, 1.0)
	draw_polygon(corners, PackedColorArray([Color(PANEL, 0.02), Color(PANEL, 0.02), low, low]))
	if Model.Catalog.has_art(unit.art):
		var image: String = "iron/cast/" + unit.art
		_picture(image, Rect2(127, 115, 222, 224), Color(BG, 0.62))
		_picture(image, Rect2(123, 111, 222, 224))
	else:
		_label("缺少角色立绘", 45, 205, 19, RED, 377, 1)
	if not Engine.is_editor_hint():
		_button(Rect2(51, 200, 40, 49), "‹", _step_unit.bind(-1), "上一角色  ·  左方向键")
		_button(Rect2(376, 200, 40, 49), "›", _step_unit.bind(1), "下一角色  ·  右方向键")
	_label(unit.name, 56, 345, 28, CREAM, 166, 0, true)
	_label(job.name, 228, 354, 18, GOLD, 182, 2, true)
	_rule(57, 390, 352)
	_paragraph(template.bio, Rect2(57, 407, 355, 70), 16)


func _stats(unit: Dictionary) -> void:
	_panel(Rect2(451, 96, 957, 358))
	_label("属性合成", 475, 113, 23, GOLD, 153, 0, true)
	_label("角色  %s" % unit.unit, 608, 120, 15, MUTED, 141)
	var before := Effects.wait_ticks(preview.before.spd)
	var after := Effects.wait_ticks(unit.spd)
	var wait := "%d → %d" % [before, after] if before != after else str(after)
	_label("通常等待  %s 刻" % wait, 909, 118, 16, BLUE, 235, 2)
	_label("%d 级" % unit.level, 1222, 113, 21, CREAM, 106, 1, true)
	if not Engine.is_editor_hint():
		_button(Rect2(1178, 111, 39, 34), "−", _step_level.bind(-1), "降低等级  ·  下方向键", unit.level > 1)
		_button(Rect2(1334, 111, 39, 34), "+", _step_level.bind(1), "提升等级  ·  上方向键", unit.level < Model.Catalog.MAX_LEVEL)
	_rule(473, 161, 911)
	var headers := ["职业基础", "每级", "累计成长", "个人", "装备基础", "锻造", "关卡加成", "默认装", "试穿后", "变化"]
	var cells := [611, 681, 758, 832, 907, 981, 1091, 1207, 1286, 1360]
	var keys := ["base", "gain", "growth", "personal", "equipment", "forge", "extra", "before", "total", "delta"]
	_label("属性", 478, 177, 15, MUTED)
	for j in headers.size():
		var color := GOLD if keys[j] == "total" else (BLUE if keys[j] == "forge" else MUTED)
		_label(headers[j], cells[j] - 37, 177, 15, color, 74, 1)
	var adjusted := PackedStringArray()
	for i in preview.rows.size():
		var row: Dictionary = preview.rows[i]
		if row.clamped:
			adjusted.append(STAT_NAMES[row.id])
		var y: int = 211 + i * 46
		if i % 2 == 0:
			draw_rect(Rect2(466, y - 3, 927, 43), Color(INSET, 0.51))
		_icon(STAT_ICONS[i], Rect2(477, y + 5, 26, 26))
		_label(STAT_NAMES[row.id], 517, y + 7, 17, CREAM, 71)
		for j in keys.size():
			var v: int = row[keys[j]]
			var label := str(v)
			var tone := CREAM
			if keys[j] == "total":
				tone = GOLD
			elif keys[j] == "before":
				tone = MUTED
			elif keys[j] != "base":
				label = "%+d" % v if v else "—"
				tone = RED if v < 0 else (GREEN if v else Color(MUTED, 0.58))
				if keys[j] == "forge" and v > 0:
					tone = BLUE
			var total: bool = keys[j] == "total"
			_label(label, cells[j] - 33, y + (5 if total else 8),
				20 if total else 17, tone, 66, 1, total)
		if not Engine.is_editor_hint():
			_button(Rect2(1028, y + 4, 29, 28), "−", _step_bonus.bind(i, -1), "减少 1 点关卡加成", row.extra > -99)
			_button(Rect2(1126, y + 4, 29, 28), "+", _step_bonus.bind(i, 1), "增加 1 点关卡加成", row.extra < 99)
	draw_line(Vector2(1168, 175), Vector2(1168, 435), LINE)
	if not adjusted.is_empty():
		_label("已取下限  " + "、".join(adjusted), 758, 120, 15, RED, 221)
	if Rect2(1170, 171, 220, 265).has_point(_pointer):
		_tooltip = "按相同等级和关卡加成，与角色默认的 +0 装备比较。"
	elif Rect2(868, 171, 147, 265).has_point(_pointer):
		_tooltip = "装备基础合计所有已穿戴装备的 +0 加成，锻造只计试穿件的额外加成。"


func _equipment() -> void:
	_panel(Rect2(32, 503, 403, 281))
	_label("装备试穿", 56, 520, 22, GOLD, 145, 0, true)
	var sample := "无试穿件"
	if 试穿装备 is GearData:
		sample = 试穿装备.name
	var mode := "保留默认" if 保留其他默认装备 else "仅试穿件"
	if Engine.is_editor_hint():
		_label(mode, 221, 524, 16, MUTED, 188, 2)
		_label("当前试穿   %s" % sample, 57, 562, 16, BLUE, 351)
	else:
		_button(Rect2(267, 517, 143, 36), mode, _toggle_defaults, "保留或移除其他部位的默认装备")
		_button(Rect2(55, 559, 44, 36), "‹", _step_item.bind(-1), "上一件可用装备  ·  Q")
		_label(sample, 103, 564, 17, BLUE, 260, 1)
		_button(Rect2(366, 559, 44, 36), "›", _step_item.bind(1), "下一件可用装备  ·  E")
	_label("试穿品阶" if preview.forgeable else "预设品阶", 57, 609, 16, MUTED)
	for rank in Model.MAX_RANK + 1:
		var hint := "仅模拟试穿件 +%d，其他装备保持 +0  ·  %d" % [rank, rank]
		_button(Rect2(144 + rank * 91, 604, 84, 33), "+%d" % rank, _set_rank.bind(rank), hint, true, rank == 试穿品阶)
	_rule(56, 648, 355)
	for i in SLOT_NAMES.size():
		var slot: String = SLOT_NAMES.keys()[i]
		var y := 657 + i * 40
		var item: Dictionary = preview.items.get(slot, {})
		var tint := Color.WHITE if not item.is_empty() else Color(MUTED, 0.5)
		if item.get("trial", false):
			draw_rect(Rect2(46, y - 3, 375, 37), HIGHLIGHT)
		_icon(ITEM_ICONS.get(item.get("id", ""), slot), Rect2(56, y, 31, 31), tint)
		_label(SLOT_NAMES[slot], 95, y + 6, 16, MUTED, 44)
		if item.is_empty():
			_label("未装备", 147, y + 6, 16, MUTED)
			continue
		var title := "%s +%d" % [item.name, item.rank] if item.trial else str(item.name)
		_label(title, 147, y + 5, 17, GOLD if item.trial else CREAM, 112, 0, true)
		var effect := _effects(item.stats)
		_label(effect, 261, y + 6, 15, GREEN, 149, 2)
		if Rect2(46, y - 3, 375, 37).has_point(_pointer):
			var base := _effects(_model.db.gear[item.id].stats)
			_tooltip = "%s +%d   ·   %s\n基础   %s\n每阶   %s" % [item.name, item.rank, effect, base, _effects(item.forge)]


func _effects(stats: Dictionary) -> String:
	var parts := PackedStringArray()
	for key in STAT_NAMES:
		if stats[key]:
			parts.append("%s %+d" % [STAT_NAMES[key], stats[key]])
	return "  ".join(parts) if not parts.is_empty() else "无加成"


func _skills(job: Dictionary) -> void:
	_panel(Rect2(451, 470, 957, 314))
	_label("职业战技", 475, 486, 23, GOLD, 140, 0, true)
	_label("%s  ·  %s" % [job.name, job.desc], 610, 493, 16, MUTED, 770)
	_rule(473, 531, 911)
	for i in mini(4, preview.skills.size()):
		var y := 543 + i * 57
		var row: Dictionary = preview.skills[i]
		var skill: Dictionary = row.data
		var custom: String = "grove/skills/" + skill.id
		if _texture(custom):
			_picture(custom, Rect2(477, y + 4, 41, 41))
		elif skill.icon in Model.Catalog.ICON_IDS:
			_icon(skill.icon, Rect2(477, y + 4, 41, 41))
		_label(skill.name, 530, y + 1, 18, CREAM, 112, 0, true)
		_label(skill.id, 530, y + 28, 14, MUTED, 114)
		var desc: String = skill.desc
		var amount: int = preview.state.atk + skill.power
		var value := "伤害 %d − 防御" % amount
		if skill.kind == "heal":
			value = "治疗 %d" % maxi(0, amount)
		elif skill.kind == "guard":
			value = "护盾 %d" % maxi(0, skill.power)
		var reach := "%d 格" % skill.max_range if skill.max_range == skill.min_range else "%d 至 %d 格" % [skill.min_range, skill.max_range]
		if skill.target == "self":
			reach = "自身"
		if skill.radius > 0:
			reach += "  ·  半径 %d" % skill.radius
		_label("%s  ·  %s" % [value, reach], 658, y + 2, 16, CREAM, 305)
		_label(desc, 658, y + 28, 14, MUTED, 303)
		var cooldown := "无冷却" if skill.cooldown == 0 else "冷却 %d 次" % skill.cooldown
		_label(cooldown, 965, y + 2, 16, CREAM, 117, 1)
		var ticks := Effects.wait_ticks(preview.state.spd, skill.delay)
		_label("%d%%  ·  %d 刻" % [skill.delay, ticks], 965, y + 28, 14, MUTED, 117, 1)
		var chain: Dictionary = row.chain
		if not chain.is_empty():
			var partner := "%s · %s" % [chain.name, chain.skill]
			var order := "%s → %s" % [partner, skill.name] if chain.first else "%s → %s" % [skill.name, partner]
			_label(order, 1091, y + 2, 16, GREEN, 290, 2)
			var effect := "消耗%s  ·  威力 +%d" % [chain.state, chain.bonus]
			if chain.delay > 0:
				effect += "  ·  延后 %d 刻" % chain.delay
			_label(effect, 1091, y + 28, 14, MUTED, 290, 2)
		else:
			var condition := "无需前置状态"
			if skill.apply != "":
				condition = "附加%s" % Model.STATES.get(skill.apply, skill.apply)
			if skill.consume != "":
				condition = "消耗%s" % Model.STATES.get(skill.consume, skill.consume)
			_label(condition, 1091, y + 2, 16, CREAM, 290, 2)
			_label("需要视线" if skill.los else "无视遮挡", 1091, y + 28, 14, MUTED, 290, 2)
		if i < preview.skills.size() - 1:
			_rule(475, y + 52, 905, Color(LINE, 0.54))


func _step_unit(amount: int) -> void:
	角色模板 = _model.next_unit(角色模板, amount)


func _step_level(amount: int) -> void:
	预览等级 += amount


func _step_item(amount: int) -> void:
	if preview.has("state"):
		试穿装备 = _model.next_gear(preview.state.unit, 试穿装备, amount)


func _set_rank(rank: int) -> void:
	试穿品阶 = rank


func _step_bonus(index: int, amount: int) -> void:
	match index:
		0: 生命加成 += amount
		1: 攻击加成 += amount
		2: 防御加成 += amount
		3: 速度加成 += amount
		4: 移动加成 += amount


func _toggle_defaults() -> void:
	保留其他默认装备 = not 保留其他默认装备


func _reset() -> void:
	预览等级 = 1
	试穿装备 = null
	试穿品阶 = 0
	保留其他默认装备 = true
	生命加成 = 0
	攻击加成 = 0
	防御加成 = 0
	速度加成 = 0
	移动加成 = 0


func _unhandled_key_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not (event is InputEventKey and event.pressed):
		return
	match event.keycode:
		KEY_RIGHT: _step_unit(1)
		KEY_LEFT: _step_unit(-1)
		KEY_UP: _step_level(1)
		KEY_DOWN: _step_level(-1)
		KEY_Q: _step_item(-1)
		KEY_E: _step_item(1)
		KEY_0, KEY_KP_0: _set_rank(0)
		KEY_1, KEY_KP_1: _set_rank(1)
		KEY_2, KEY_KP_2: _set_rank(2)
		KEY_R: refresh_preview()
		KEY_HOME: _reset()
		_: return
	get_viewport().set_input_as_handled()
