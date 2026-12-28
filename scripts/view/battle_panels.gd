extends RefCounted
## 暂停、回顾和结算。所有奖励均由 Encounter 结算一次，绘制和翻页没有副作用。

const LINES := 7


func paint(p) -> void:
	match p.modal:
		"pause": _pause(p)
		"log": _log(p)
		"result": _result(p)


func handle(p, event: InputEvent) -> bool:
	if event is InputEventKey:
		if event.keycode == KEY_ESCAPE and p.modal != "result":
			p._dismiss()
		elif p.modal == "log":
			if event.keycode in [KEY_UP, KEY_PAGEUP]:
				_scroll(p, 1)
			elif event.keycode in [KEY_DOWN, KEY_PAGEDOWN]:
				_scroll(p, -1)
		elif event.keycode == KEY_L and p.modal == "pause":
			p._log()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT and p.modal != "result":
			p._dismiss()
		elif p.modal == "log" and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_scroll(p, 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
	return true


func _pause(p) -> void:
	p.box(Rect2(493, 106, 454, 598), p.PANEL, p.OCHRE, true)
	p.picture("iron/ui/raven", Rect2(687, 141, 66, 66))
	p.txt("战斗暂停", 521, 226, 30, p.CREAM, 398, 1, true)
	p.txt(p.flow.data.name, 548, 278, 17, p.MUTED, 344, 1)
	var labels := ["继续战斗", "铁鸦手册", "游戏设置", "重新开始", "返回工坊" if p.flow.test else "撤离战场"]
	var actions := [p._dismiss, p.app.guide, p.app.settings, p._ask_restart, p._request_back]
	for i in labels.size():
		p.button(Rect2(555, 341 + i * 63, 330, 49), labels[i], actions[i],
			"gold" if i == 0 else ("danger" if i == 4 and not p.flow.test else "plain"), "", true, 18)


func _log(p) -> void:
	p.box(Rect2(266, 68, 908, 674), p.PANEL, p.OCHRE, true)
	p.txt("战斗记录", 307, 97, 29, p.GOLD, 239, 0, true)
	p.txt("点击我方行动可回溯，最多保留 32 次" if p.flow.test else "最近的行动在上方", 464, 111, 15, p.MUTED)
	p.button(Rect2(1036, 95, 96, 44), "关闭", p._dismiss)
	p.rule(307, 155, 826)
	var records: Array = p.flow.journal
	for i in LINES:
		var index: int = records.size() - 1 - p.scroll - i
		if index < 0:
			break
		var row: Dictionary = records[index]
		var y := 170 + i * 68
		var color: Color = p.TEAL if row.side == 0 else p.RED
		p.roman("%02d" % row.index, 305, y + 16, 18, p.MUTED, 41, 1)
		p.portrait(row.art, Rect2(365, y+4, 47, 48), row.side)
		p.txt(row.name, 431, y+14, 17, color, 89)
		p.txt(row.skill, 532, y+14, 17, p.GOLD if row.combo else p.CREAM, 99, 0, true)
		var can_return: bool = p.flow.can_rewind(row.index)
		p.txt(row.description, 648, y+15, 16, p.CREAM, 367 if can_return else 470)
		var detail := "第 %d 刻    ·    %s    %s\n%s" % [row.stamp, row.name, row.skill, row.description]
		if can_return:
			p.hit(Rect2(304,y,710,62), p._rewind.bind(row.index), detail)
			p.button(Rect2(1024,y+9,104,38), "回溯至此", p._rewind.bind(row.index),
				"plain","回到这一步的起点，替换后续行动",true,15)
		else:
			p.hit(Rect2(304,y,822,62), Callable(), detail)
		p.rule(311, y+61, 814, Color(p.EDGE, 0.4))
	if records.is_empty():
		p.txt("尚未执行行动", 307, 370, 20, p.MUTED, 826, 1)
	p.txt("记录  %d    ·    我方连招  %d" % [records.size(), p.flow.combo_count], 307, 676, 16, p.MUTED)
	p.button(Rect2(848, 665, 132, 44), "较早记录", _scroll.bind(p, LINES), "plain", "", p.scroll + LINES < records.size())
	p.button(Rect2(993, 665, 137, 44), "较新记录", _scroll.bind(p, -LINES), "plain", "", p.scroll > 0)


func _scroll(p, amount: int) -> void:
	p.scroll = clampi(p.scroll + amount, 0, maxi(0, p.flow.journal.size() - LINES))


func _result(p) -> void:
	var f = p.flow
	var victory: bool = f.sim.result == "win"
	var outcome: Dictionary = f.outcome
	var final_win: bool = victory and f.index == p.Maps.CONTRACTS.size()-1 and not f.test
	var col: Color = p.GOLD if victory else p.RED
	p.box(Rect2(364, 98, 712, 614), p.PANEL, col, true)
	p.picture("iron/ui/raven", Rect2(683,125,74,74), Color.WHITE if victory else Color("c18782"))
	p.button(Rect2(922,128,122,41),"查看战报",p._log,"quiet","查看行动记录")
	if f.test:
		p.button(Rect2(395,128,152,41),"回溯  Ctrl+Z",p._rewind,"quiet",
			"回到最后一次我方行动",f.previous_turn()>0,16)
	p.txt("战役凯旋" if final_win else ("战斗胜利" if victory else "战斗失利"), 398, 211, 36, col, 644, 1, true)
	p.txt("%s    ·    %s" % [f.data.name, f.sim.reason], 394, 274, 18, p.CREAM, 652, 1)
	p.rule(423, 322, 594)
	for i in 4:
		var x := 426 + i*148
		p.txt(["行动次数", "击倒敌军", "连招次数", "我方倒下"][i], x, 346, 16, p.MUTED, 144, 1)
		p.roman(str([f.round_no, f.kills, f.combo_count, f.ally_loss][i]), x, 377, 29, p.CREAM, 144, 1)
	p.rule(423, 429, 594)
	if f.test:
		p.txt("工坊试战", 421, 462, 23, p.GOLD, 598, 1, true)
		p.txt("原稿和撤销记录已保留，战役进度不受影响。", 421, 516, 17, p.MUTED, 598, 1)
	else:
		var reward: String = outcome.get("reward", "")
		p.txt("参战经验   +%d" % outcome.get("xp", 0), 421, 451, 20, p.TEAL, 179, 0, true)
		if outcome.get("medals", 0) > 0:
			p.diamond(Vector2(609,465),8,p.GOLD)
			p.diamond(Vector2(609,465),4,p.INK)
			p.txt("铁徽 +%d" % outcome.medals, 626, 453, 18, p.GOLD, 116, 0, true)
			p.hit(Rect2(597,445,143,39), Callable(), "铁徽可在佣兵营地用于锻造装备")
		if reward != "" and p.db.gear.has(reward):
			var g = p.db.gear[reward]
			p.icon(g.slot, Rect2(761, 445, 40, 40))
			p.txt("获得 " + g.name, 815, 452, 19, p.GOLD, 205)
		elif victory:
			p.txt("委托已完成", 774, 454, 17, p.GOLD, 243, 2)
		var names := []
		for id in outcome.get("leveled", []):
			names.append("%s %d级" % [p.db.units[id].name, p.progress.levels[id]])
		var promotion := "升级    " + "  ·  ".join(names) if not names.is_empty() else "经验已分配给参战佣兵"
		p.txt(promotion, 422, 498, 16, p.CREAM, 592)
		var hint := "可前往营地调整装备，重新挑战。" if not victory else "打开佣兵营地，为队员配上战利品。"
		if not outcome.get("joined", []).is_empty():
			var names_joined := []
			for id in outcome.joined:
				names_joined.append(p.db.units[id].name)
			hint = "、".join(names_joined) + "已入队。可前往营地查看装备与战技。"
		if final_win:
			hint = p.Maps.BOOK.epilogue
		if not outcome.saved:
			hint = "进度未写盘  ·  " + p.progress.last_error
		p.txt(hint, 421, 539, 16, p.MUTED if outcome.saved else p.RED, 599)
	if f.test:
		p.button(Rect2(421, 606, 281, 60), "重新试战", p._restart)
		p.button(Rect2(726, 606, 293, 60), "返回工坊", p._back, "gold")
	else:
		p.button(Rect2(420, 606, 160, 60), "委托一览", p._back)
		p.button(Rect2(595, 606, 165, 60), "佣兵营地", _camp.bind(p))
		if victory:
			p.button(Rect2(775, 606, 246, 60), "返回主菜单" if final_win else "下一份委托",
				_home.bind(p) if final_win else p._next, "gold")
		else:
			p.button(Rect2(775, 606, 246, 60), "重新挑战", p._restart, "gold")


func _camp(p) -> void:
	p.app.go("camp", {"from":"contracts", "index":mini(p.progress.unlocked, p.flow.index + 1)})


func _home(p) -> void:
	p.app.go("home")
