extends RefCounted
## 时间线与指令栏只显示规则引擎的实际结果。每个技能独立读取射程、冷却和可命中对象。

const Maps = preload("res://scripts/maps/map_library.gd")
const Timing = preload("res://scripts/combat/effects.gd")
const NO_CELL := Vector2i(-1, -1)
const EFFECT := {"damage":"伤害", "heal":"治疗", "guard":"护盾"}
const STATE_HINTS := {
	"mark":"可用重斩或追斩消耗", "break":"防御降低 2，可接贯穿箭等",
	"slow":"速度降低 3", "burn":"行动开始时失去 3 生命", "guard":"防御增加 2",
}


func paint(p, units: Dictionary) -> void:
	_ribbon(p, units)
	_order(p, units)
	if p.flow.actor != "" and units.has(p.flow.actor):
		_commands(p, units[p.flow.actor])
	if p.flow.actor == "":
		return
	if p.inspect != "" and units.has(p.inspect):
		_details(p, units[p.inspect])
	elif not p.preview.is_empty():
		_forecast(p, units)
	elif p.skill != "" and p.flow.ready_for_human():
		_aim_panel(p)
	elif p._hint_remaining > 0.0 and p.motion.kind == "action":
		_burst(p)
	elif p.cursor != NO_CELL and p.flow.ready_for_human():
		var id: String = p.sim.unit_at(p.cursor)
		if id != "" and id != p.flow.actor:
			_brief(p, units[id])
	_tile_info(p)
	if p.modal == "" and p._turn_banner > 0.0 and p.flow.actor != "" and not p.flow.busy:
		p.rule(412, 94, 614.0 * minf(1, p._turn_banner * 1.5), p.GOLD if units[p.flow.actor].side == 0 else p.RED)


func _ribbon(p, units: Dictionary) -> void:
	var f = p.flow
	var goal := Maps.goal_text(f.data)
	var title := str(f.data.name)
	var alive := 0
	for u in units.values():
		alive += int(u.side == 1 and u.hp > 0)
	p.box(Rect2(16, 15, 345, 80), Color("0c2029f6"), Color("927c58"))
	p.picture("iron/ui/raven", Rect2(32, 31, 46, 47))
	p.txt(title, 90, 23, 22, p.CREAM, 191, 0, true)
	if f.test:
		p.txt("试战", 288, 27, 15, p.TEAL, 52, 2)
	else:
		p.roman("%02d" % (f.index + 1), 299, 26, 19, p.GOLD, 40, 2)
	p.txt(goal, 91, 59, 16, p.GOLD, 167)
	p.txt("敌军 %d" % alive, 245, 59, 16, p.MUTED, 95, 2)
	if f.test and f.data.limit in [1,2] and not f.data.intro.is_empty() and f.sim.result == "":
		p.box(Rect2(17,114,283,164),Color("0c2029f6"),p.EDGE)
		p.txt("战术提示",36,129,18,p.GOLD,135,0,true)
		p.txt("限 %d 次行动" % f.data.limit,162,133,14,p.MUTED,120,2)
		p.para(f.data.intro,Rect2(36,169,246,102),16,p.CREAM,8)
	if f.data.objective == "capture":
		p.hit(Rect2(18, 16, 340, 78), p._show_cell.bind(f.data.target), "定位旗点 · 在此结束行动即可占领")
	elif f.data.objective == "leader":
		for u in units.values():
			if u.side == 1 and u.leader and u.hp > 0:
				p.hit(Rect2(18, 16, 340, 78), p._inspect.bind(u.id), "查看首领  ·  " + u.name)
				break
	p.box(Rect2(1080, 15, 344, 80), Color("0c2029f6"), Color("657472"))
	var turn_label := "行动  %d" % f.round_no
	if f.data.limit > 0:
		turn_label += " / %d" % f.data.limit
	p.txt(turn_label, 1096, 21, 15, p.MUTED, 157)
	p.txt("第 %d 刻" % f.stamp, 1249, 21, 15, p.GOLD, 158, 2)
	var factor := str(p.app.speed).trim_suffix(".0")
	p.button(Rect2(1093, 46, 62, 38), factor+"×", p.app.cycle_speed, "plain", "行动动画速度  F", true, 16)
	p.button(Rect2(1162, 46, 76, 38), "手动" if f.autoplay else "自动", p._auto,
		"active" if f.autoplay else "plain", "切换自动战斗  A", true, 16)
	p.button(Rect2(1245, 46, 72, 38), "战报", p._log, "plain", "查看战斗记录  L", true, 16)
	p.button(Rect2(1324, 46, 87, 38), "菜单", p._pause, "plain", "暂停或离开战斗  Esc", true, 16)


func _order(p, units: Dictionary) -> void:
	var f = p.flow
	var future: bool = not p.prediction.is_empty()
	var slots: Array = p.prediction.timeline if future else f.timeline
	p.box(Rect2(376, 10, 688, 85), Color("0a1b23f4"), p.GOLD if future else Color("78694d"))
	p.txt("出招后" if future else "行动序", 387, 22, 16, p.GOLD, 75, 1, true)
	p.txt("等待刻数", 386, 52, 14, p.MUTED, 76, 1)
	p.rect(Rect2(471, 22, 1, 61), p.EDGE)
	if future and p.prediction.result != "":
		var victory: bool = p.prediction.result == "win"
		var color: Color = p.TEAL if victory else p.RED
		p.diamond(Vector2(502,52),7,color)
		p.txt("此招可获胜" if victory else "此招后将战败",525,37,22,color,178,0,true)
		p.txt(p.prediction.reason,712,42,17,p.CREAM,339)
		return
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var u: Dictionary = units[slot.id]
		var x: int = 490 + 71 * i
		var r := Rect2(x, 18, 50, 50)
		var hot: bool = p.hit(Rect2(x-6, 15, 62, 77), p._inspect.bind(slot.id),
			"%s  ·  %s  ·  %d 级\n第 %d 刻行动，点击查看详情" % [u.name,p.db.jobs[u.job].name,u.level,slot.time], not f.busy)
		p.portrait(u.art, r, u.side, hot or i == 0 or slot.id == p.inspect)
		if i == 0 and not future:
			p.txt("当前", x - 6, 68, 14, p.GOLD, 62, 1)
		else:
			var tone: Color = p.GOLD if future and i == 0 else p.CREAM
			if future and slot.id==f.actor:
				tone = p.TEAL
			p.roman("+%d" % (slot.time - f.stamp), x-7, 69, 14, tone, 64, 1)
		if i < slots.size() - 1:
			p.diamond(Vector2(x+60, 43), 2.5, p.EDGE)


func _commands(p, u: Dictionary) -> void:
	var can: bool = p.flow.ready_for_human()
	var friend: bool = u.side == 0
	var accent: Color = p.TEAL if friend else p.RED
	p.rect(Rect2(0, 645, 1440, 165), Color("091920fb"))
	p.rule(0, 645, 1440, Color("ac8850"))
	p.rect(Rect2(0, 646, 5, 164), accent)
	var face := Rect2(24, 667, 111, 119)
	p.portrait(u.art, face, u.side, false)
	p.hit(face, p._inspect.bind(u.id), "查看当前角色", not p.flow.busy)
	p.txt(u.name, 154, 660, 24, p.CREAM, 161, 0, true)
	p.txt("%s  ·  %d 级" % [p.db.jobs[u.job].name, u.level], 252, 666, 15, p.MUTED, 119, 2)
	p.txt("生命", 155, 703, 15, accent)
	var health := "%d / %d" % [u.hp, u.max_hp]
	if u.get("shield", 0):
		health += "   盾 +%d" % u.shield
	p.txt(health, 191, 700, 17, p.CREAM, 180, 2)
	p.meter(Rect2(155, 728, 216, 7), float(u.hp) / u.max_hp, accent)
	var stats := ["atk", "def", "spd", "mov"]
	for i in 4:
		var k: String = stats[i]
		var v: int = p.sim.effective(u.id, k)
		var color: Color = p.CREAM
		if v != u[k]:
			color = p.TEAL if v > u[k] else p.RED
		p.txt(["攻","防","速","移"][i], 155+i*56, 752, 15, p.MUTED)
		p.roman(str(v), 174+i*56, 751, 18, color, 35)
	p.rect(Rect2(392, 667, 1, 119), Color("42565b"))
	var status := "我方行动" if friend else "敌方行动"
	var instruction := "点击蓝格移动，或直接选择战技"
	if p.flow.autoplay:
		status = "自动战斗"
		instruction = "由战术 AI 指挥，按 A 随时接管"
	elif not friend:
		instruction = "观察敌方走位，轮到我方后可下令"
	elif p.flow.busy:
		instruction = "正在执行指令"
	elif p.inspect != "":
		instruction = "正在查看角色，右键返回"
	elif p.skill != "":
		if p.targets.is_empty():
			instruction = "射程内没有可选目标，右键返回"
		else:
			instruction = "选择发光的目标施放    ·    右键取消"
	elif not p.combos.is_empty():
		var standing: bool = p.combos.has(u.pos)
		var position: Vector2i = u.pos if standing else (p.cursor if p.combos.has(p.cursor) else p.combos.keys()[0])
		var option: Dictionary = p.combos[position]
		var move_text := "已在射程内" if standing else "移动至金边格"
		var name: String = p.db.skills[option.key].name
		var foe: String = p.sim.units[option.enemy].name
		if option.target == option.enemy:
			instruction = "%s，%s可对%s触发连招" % [move_text, name, foe]
		else:
			instruction = "%s，%s瞄准%s可连击%s" % [move_text, name, p.sim.units[option.target].name, foe]
	elif p.sim.moved:
		instruction = "移动完成，请选择战技或待机"
	elif p.sim.turn == 1 and p.flow.data.id == "ford" and u.unit == "ranger":
		instruction = "可先用点射标记桥上斧兵，再用重斩追击"
	p.diamond(Vector2(418, 677), 5, accent)
	p.txt(status, 434, 663, 19, accent, 105, 0, true)
	p.txt(instruction, 550, 665, 16, p.GOLD if can and not p.combos.is_empty() and p.skill == "" and p.inspect == "" else p.MUTED, 543)
	for i in u.skills.size():
		_skill(p, u, i, can)
	var w := 274
	var context := "撤回移动   Z" if p.sim.can_undo else "移动"
	var tip := "撤销刚才的移动  Z" if p.sim.can_undo else "蓝格为可到达的地块"
	var call: Callable = p._undo if p.sim.can_undo else p._clear
	if p.skill != "" or p.inspect != "":
		context = "返回移动" if not p.sim.moved else "取消选择"
		call = p._clear
		tip = "返回指令栏  Esc"
	p.button(Rect2(1138, 664, w, 48), context, call, "active" if not p.sim.moved and p.skill == "" and can else "plain", tip, can, 17)
	p.button(Rect2(1138, 725, w, 61), "待机防御    空格" if can else ("自动行动中" if p.flow.autoplay else "执行行动中"),
		p._wait, "gold", "结束行动并获得守备，防御 +2", can, 19)


func _skill(p, u: Dictionary, i: int, can: bool) -> void:
	var k: String = u.skills[i]
	var s: Dictionary = p.db.skills[k]
	var cooldown: int = u.cooldowns.get(k, 0)
	var active: bool = p.skill == k
	var r := Rect2(414 + i*177, 700, 166, 86)
	var targets: Array = p.sim.targets(k) if can and cooldown == 0 else []
	var combo: bool = s.consume != "" and p.Chain.can_chain(p.sim, k, targets)
	var details := "%s    ·    %s" % [s.name, s.desc]
	var delay := Timing.wait_ticks(p.sim.effective(u.id, "spd"), s.delay)
	details += "\n%s    冷却 %d 次    出手后等待 %d 刻" % [range_label(s), s.cooldown, delay]
	var hot: bool = p.hit(r, p._choose_skill.bind(i), details, can and cooldown == 0)
	var edge: Color = p.GOLD if hot or active else (p.TEAL if combo else Color("455d60"))
	var tint: Color = p.CREAM if cooldown == 0 else Color("869291")
	p.rect(r, Color("334a47") if active else (p.SUB if hot else Color("142932")), edge, 2.0 if active else 1.2)
	if active:
		p.rule(r.position.x + 4, r.position.y + 4, 158, Color("d5b06977"))
		p.brackets(r, p.GOLD, 9)
	var x := r.position.x
	p.skill_icon(s, Rect2(x+8, 716, 51, 51), Color.WHITE if cooldown == 0 else Color("6a777a"))
	p.txt(s.name, x+65, 711, 18, p.GOLD if active else tint, 75, 0, true)
	p.txt(str(i+1), x+142, 705, 13, p.MUTED, 16, 1)
	var extra := "冷却 %d" % cooldown if cooldown > 0 else range_label(s)
	if combo:
		extra = "可连招"
	var fg: Color = p.TEAL if combo else (p.MUTED if cooldown == 0 else p.RED)
	p.txt(extra, x+65, 749, 15, fg, 98)
	if not targets.is_empty() and not active:
		p.diamond(Vector2(x+151, 766), 3.5, p.TEAL if s.target != "enemy" else p.GOLD)


static func range_label(s: Dictionary) -> String:
	if s.target == "self":
		return "自身"
	if s.max_range == s.min_range:
		return "射程 %d" % s.max_range
	return "射程 %d–%d" % [s.min_range, s.max_range]


func _tile_info(p) -> void:
	var cursor: Vector2i = p.cursor
	var x := 18
	if cursor != NO_CELL and Maps.inside(p.flow.data, cursor):
		var ground: Array = Maps.TERRAIN[Maps.at(p.flow.data, cursor)]
		p.box(Rect2(x, 523, 209, 61), Color("0a1c23e5"), Color("728471"))
		p.board.tile_icon(p, Maps.at(p.flow.data, cursor), Rect2(x+9, 531, 55, 44))
		p.txt(ground[0], x+73, 529, 16, p.CREAM, 120)
		p.txt(ground[1], x+73, 557, 13, p.MUTED, 133)
		if p.route.size() > 1:
			p.txt("−%d" % p.flow.movement[cursor], x+124, 528, 16, p.TEAL, 70, 2)
	p.button(Rect2(18, 594, 62, 38), "网格", p._toggle_grid, "active" if p.app.show_grid else "plain", "切换网格  G", true, 15)
	p.button(Rect2(87, 594, 75, 38), "%d%%" % roundi(p.zoom*100), p._reset_view, "plain", "滚轮缩放 · 中键平移 · 点击复位  R", true, 15)
	p.button(Rect2(169, 594, 80, 38), "手册", p.app.guide, "plain", "打开铁鸦手册  F1", true, 15)
	p.button(Rect2(256, 594, 70, 38), "等距" if p.flat else "俯视", p._toggle_flat, "active" if p.flat else "plain", "切换视角  V", true, 15)
	if p.flow.test:
		var n: int = p.flow.previous_turn()
		var note := "回退到第 %d 次行动，重新选择打法" % n if n > 0 else "已到开局或正在播放动作"
		p.button(Rect2(1136, 588, 143, 43), "回溯  Ctrl+Z", p._rewind, "plain", note, n > 0, 16)
		p.button(Rect2(1289, 588, 134, 43), "返回工坊", p._back, "active", "结束试战并回到原稿")


func _burst(p) -> void:
	var label := str(p._anim_hint)
	var w := 248
	p.box(Rect2(720-w/2, 117, w, 43), Color("101d26f1"), p.GOLD if p.motion.was_combo else p.EDGE)
	p.txt(label, 720-w/2, 126, 19, p.GOLD if p.motion.was_combo else p.CREAM, w, 1, true)


func _aim_panel(p) -> void:
	var s: Dictionary = p.db.skills[p.skill]
	var x := 18 if p.mouse.x > 1090 and p.mouse.y < 346 else 1137
	p.box(Rect2(x, 116, 285, 170), Color("0e222bf2"), p.OCHRE)
	p.skill_icon(s, Rect2(x+14, 129, 41, 41))
	p.txt(s.name, x+66, 133, 21, p.GOLD, 150, 0, true)
	p.txt(range_label(s), x+166, 138, 15, p.MUTED, 100, 2)
	p.para(s.desc, Rect2(x+18, 187, 250, 57), 16)
	p.txt("暂无目标" if p.targets.is_empty() else "%d 个目标   ·   Tab 切换" % p.targets.size(), x+18, 248, 15,
		p.RED if p.targets.is_empty() else p.TEAL)


func _forecast(p, units: Dictionary) -> void:
	var s: Dictionary = p.db.skills[p.skill]
	var center: Vector2 = p.board.point(p.cursor)
	var x := 18 if center.x > 1030 and center.y < 568 else 1124
	var h := 84 + 94 * mini(4, p.preview.size())
	p.box(Rect2(x, 116, 299, h), Color("0d2028fa"), p.OCHRE, true)
	p.txt("行动预演", x+18, 131, 19, p.GOLD, 160, 0, true)
	p.txt(s.name, x+144, 135, 16, p.CREAM, 137, 2)
	for i in mini(4, p.preview.size()):
		var e: Dictionary = p.preview[i]
		var u: Dictionary = units[e.id]
		var y := 170 + i * 94
		p.portrait(u.art, Rect2(x+18, y+3, 54, 55), u.side)
		p.txt(u.name, x+82, y, 17, p.CREAM, 100)
		var label := ("−" if s.kind == "damage" else "+") + str(e.amount)
		if s.kind == "guard":
			label = "盾 " + label
		var color: Color = p.RED if s.kind == "damage" else p.TEAL
		p.txt(label, x+179, y-3, 20, color, 101, 2, true)
		var hp_after: int = u.hp + (e.amount if s.kind == "heal" else (-e.amount if s.kind == "damage" else 0))
		var value := "生命 %d → %d" % [u.hp, hp_after]
		if s.kind == "guard":
			value = "护盾 %d → %d" % [u.shield, u.shield+e.amount]
		p.txt(value, x+82, y+26, 15, p.MUTED, 201)
		var parts := []
		if e.combo:
			parts.append("连招")
		if e.kill:
			parts.append("击倒")
		elif e.applied != "":
			parts.append(p.STATUS[e.applied])
		if e.delay > 0:
			parts.append("+%d 刻" % e.delay)
		if e.absorbed > 0:
			parts.append("格挡 %d" % e.absorbed)
		if e.from != e.to:
			parts.append("击退")
			var a: Vector2 = p.board.point(e.from)
			var b: Vector2 = p.board.point(e.to)
			p.draw_line(a, b, p.GOLD, 3.0, true)
			p.diamond(b, 5, p.GOLD)
		if e.blocked:
			parts.append("受阻")
		if parts.is_empty():
			parts.append("直接命中" if s.kind == "damage" else ("恢复生命" if s.kind == "heal" else "增加护盾"))
		p.txt(" · ".join(parts), x+82, y+52, 15, p.GOLD if e.combo else p.MUTED, 204)
	p.txt("另影响 %d 人" % (p.preview.size()-4) if p.preview.size() > 4 else "点击目标施放", x+18, 116+h-33, 14, p.TEAL, 263, 2)


func _brief(p, u: Dictionary) -> void:
	var x := 18 if p.mouse.x > 1110 and p.mouse.y < 315 else 1162
	p.box(Rect2(x, 118, 260, 108), Color("10212af4"), p.EDGE)
	p.portrait(u.art, Rect2(x+13, 132, 57, 59), u.side)
	p.txt(u.name, x+83, 128, 18, p.CREAM, 90, 0, true)
	p.txt("%d / %d" % [u.hp, u.max_hp], x+160, 131, 15, p.RED if u.side else p.TEAL, 85, 2)
	p.txt("攻 %d   防 %d   速 %d" % [p.sim.effective(u.id, "atk"),p.sim.effective(u.id, "def"),p.sim.effective(u.id, "spd")], x+83, 165, 15, p.MUTED)
	p.txt("点击查看能力与威胁范围" if u.side else "点击查看能力与状态", x+14, 197, 14, p.MUTED)


func inspect_box(u: Dictionary) -> Rect2:
	return Rect2(1116, 112, 307, 274 + u.skills.size() * 38)


func _details(p, u: Dictionary) -> void:
	var r := inspect_box(u)
	var x := r.position.x
	var y := r.position.y
	p.box(r, Color("10242cfa"), p.OCHRE, true)
	p.portrait(u.art, Rect2(x+16, y+17, 63, 65), u.side)
	p.txt(u.name, x+94, y+17, 21, p.CREAM, 137, 0, true)
	p.txt("%d 级  %s" % [u.level,p.db.jobs[u.job].name], x+94, y+54, 15, p.MUTED)
	p.button(Rect2(x+231,y+16,60,35), "关闭", p._clear, "quiet", "", true, 14)
	p.txt("生命 %d / %d" % [u.hp, u.max_hp], x+17, y+96, 16, p.TEAL if u.side == 0 else p.RED)
	p.txt("护盾 %d" % u.shield, x+144, y+96, 16, p.BLUE, 142, 2)
	p.rule(x+17,y+125,272)
	var stats := ["atk", "def", "spd", "mov"]
	for i in 4:
		var k: String = stats[i]
		p.txt(["攻击","防御","速度","移动"][i], x+19+i*69, y+138, 15, p.MUTED)
		p.roman(str(p.sim.effective(u.id,k)), x+20+i*69, y+161, 19, p.CREAM)
	var s := 0
	for effect in u.statuses:
		var sr := Rect2(x+14 + s*56, y+191, 55, 32)
		p.txt("%s%d" % [p.STATUS[effect],u.statuses[effect]], sr.position.x, sr.position.y+4, 14, p.GOLD)
		p.hit(sr, Callable(), STATE_HINTS.get(effect, ""))
		s += 1
	if s == 0:
		p.txt("无附加状态", x+18, y+196, 15, p.MUTED)
	p.rule(x+17,y+225,272)
	for i in u.skills.size():
		var unit_skill: Dictionary = p.db.skills[u.skills[i]]
		var iy: float = y+232+i*38
		p.skill_icon(unit_skill, Rect2(x+18, iy, 28, 28))
		p.txt(unit_skill.name,x+56,iy+2,16,p.CREAM,119)
		var cd := int(u.cooldowns.get(unit_skill.id,0))
		p.txt(range_label(unit_skill) if cd == 0 else "冷却 %d" % cd, x+173, iy+4, 14, p.MUTED, 112, 2)
		p.hit(Rect2(x+15, iy, 274, 35), Callable(), unit_skill.desc)
	p.txt("红格含移动后的射程与波及目标" if u.side else "已计入状态与地形增益", x+18, r.end.y-36, 14, p.RED if u.side else p.TEAL)
