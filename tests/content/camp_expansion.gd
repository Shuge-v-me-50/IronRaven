extends "res://tests/content/camp_test.gd"
## 复用营地的内存宿主与输入事件，目录、角色和装备调整仅存在于本次测试。

const Book := preload("res://scripts/content/campaign.gd")


func _snapshot(label: String) -> void:
	page.tick(1.0)
	page.mouse = Vector2(-1, -1)
	await _frame("expanded_%s_%dx%d" % [label, root.size.x, root.size.y])


func _run() -> void:
	capture = capture and DisplayServer.get_name() != "headless"
	var original := Catalog.CAMPAIGN.roster_for(Catalog.CAMPAIGN.maps.size())
	var book := Catalog.CAMPAIGN.duplicate(true) as Book
	book.initial_roster = ["ranger", "captain", "cleric"]
	book.recruits = {"duelist": "ford", "bowman": "watch", "hexer": "keep", "baron": "keep"}
	var db := host.db
	# 第五人复用猎手职业，带一件有负移动属性、能强化两项数值的护甲。
	var mail: Dictionary = db.gear.iron_mail.duplicate(true)
	mail.id = "test_mail"
	mail.name = "哨兵重甲"
	mail.desc = "哨兵驻守城门时穿的重甲，防御 +2，移动 −8。"
	mail.stats.mov = -8
	mail.forge.mov = 1
	db.gear[mail.id] = mail
	db.units.bowman.gear = [mail.id]
	db.units.bowman.job = "ranger"
	db.units.bowman.art = "ranger"
	db.units.baron.gear = ["iron_mail"]
	var p := Progress.new(db, "", book)
	host.progress = p
	root.add_child(page)
	page.setup(host)
	await _snapshot("first")
	_check(page._hero == "ranger" and page._ledger.members == book.roster_for(book.maps.size()), "目录顺序或首位角色错误")
	_check(page._ledger.members.size() == 7 and page._roster_page == 0, "扩展名册人数或起始页错误")
	_check("落枫哨所" in page._ledger.source(mail.id) and "弓手" in page._ledger.source(mail.id), "携带装备未提示解锁关卡和成员")
	_check(page._ledger.source("iron_mail") == "首通「落枫哨所」", "较晚入队的成员覆盖了更早的关卡奖励")
	_check(mail.id in page._ledger.choices("captain", "armor"), "未获得的入队装备不可预览")
	_click(249, 589)
	await _snapshot("locked")
	_check(page._roster_page == 1 and page._hero == "ranger", "查看全未入队页时选中了锁定成员")
	_click(137, 220)
	_key(KEY_1)
	await _frame()
	_check(page._hero == "ranger" and "落枫哨所" in page._tip, "锁定行可被选中或没有来源提示")
	_key(KEY_PAGEUP)
	_check(page._roster_page == 0 and page._hero == "ranger", "Page Up 未返回首页")
	_key(KEY_PAGEDOWN)
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = Vector2(135, 288)
	_check(page._roster_page == 1 and page.on_event(wheel) and page._roster_page == 0, "按键或名册滚轮翻页失效")
	_key(KEY_2)
	await _frame()
	_click(1111, 260)
	page._choose(page._items.find(mail.id))
	await _snapshot("source")
	_key(KEY_ENTER)
	_check(page._dialog == "gear" and mail.id not in p.inventory, "预览未解锁的装备时意外获得了物品")
	_key(KEY_ESCAPE)
	p.finish_contract(0, true, 3)
	await _frame()
	_check(p.roster.back() == "duelist" and p.owner_of("twin_knives") == "duelist", "首关入队或装备丢失")
	_click(1100, 330)
	await _frame()
	_click(1095, 316)
	_check(host.confirmation.is_valid() and "速度 +2 → +3" in host.prompt, "首关奖励没有锻造预览")
	if host.confirmation.is_valid():
		host.confirmation.call()
	_key(KEY_ENTER)
	_check(p.medals == 1 and p.owner_of("wind_charm") == "captain" and p.ranks.wind_charm == 1, "确认锻造、穿戴或扣费错误")
	_check("风羽坠 +1" in host.notice, "穿戴提示未包含品阶")
	_check("装备基础 +2  ·  锻造 +1  ·  合计 14" in page._ledger.stat_detail(p.resolve_unit({"unit": "captain"}), "spd"),
		"风羽坠的基础和锻造明细错误")

	p.levels.ranger = Progress.MAX_LEVEL
	p.xp.ranger = 0
	p.finish_contract(1, true, 0)
	_key(KEY_4)
	_key(KEY_TAB)
	await _snapshot("recruit")
	_check(page._hero == "bowman" and page._roster_page == 1, "方向切换没有跟随到下一页")
	_check(p.owner_of(mail.id) == "bowman" and p.levels.bowman == Progress.MAX_LEVEL, "入队护甲或继承等级不符")
	var state := p.resolve_unit({"unit": "bowman"})
	_check(state.art == "ranger" and state.job == "ranger" and state.hp == 82, "复用美术或高等级成长错误")
	_check(p.forge(mail.id) and p.forge(mail.id) and p.ranks[mail.id] == 2, "自定义装备无法升至二阶")
	state = p.resolve_unit({"unit": "bowman"})
	_check(state.hp == 86 and state.mov == 1, "高等级锻造或属性下限错误")
	page.mouse = Vector2(451, 720)
	await _frame("expanded_detail_%dx%d" % [root.size.x, root.size.y])
	_check("装备基础 -8  ·  锻造 +2  ·  合计 1（已取下限）" in page._tip, "属性下限被误记成装备收益")
	_key(KEY_LEFT)
	_check(page._hero == "duelist" and page._roster_page == 0, "上一角色没有跟随到前一页")
	_key(KEY_2)
	await _frame()
	_click(1066, 650)
	await _frame()
	_check(page._ability == "cleave" and page._ledger.partners(db.skills.cleave, "captain").size() == 3, "第三位连招搭档丢失")
	_click(1047, 462)
	await _snapshot("partners")
	_check(page._partner_page == 1 and page._roster_page == 0, "连招翻页改变了名册页")
	_key(KEY_PAGEUP)
	_check(page._partner_page == 0 and page._hero == "captain", "连招详情的 Page Up 未独立生效")
	_key(KEY_PAGEDOWN)
	await _frame()
	_click(517, 507)
	_check(page._hero == "bowman" and page._ability == "sight" and page._roster_page == 1, "跨页跳转未定位到新成员")
	_key(KEY_ESCAPE)
	p.finish_contract(2, true, 1)
	_key(KEY_3)
	_check(page._hero == p.roster.back(), "数字键未按当前页选人")
	_key(KEY_4)
	_check(page._hero == p.roster.back(), "末页空位改变选择")
	_key(KEY_RIGHT)
	_check(page._hero == "ranger" and page._roster_page == 0, "末位未循环至首位")
	page.enter({"unit": "bowman"})
	await _snapshot("max")
	_check(page._hero == "bowman" and page._roster_page == 1, "带角色参数进入营地时未定位")
	_check(Catalog.CAMPAIGN.roster_for(Catalog.CAMPAIGN.maps.size()) == original and
		not Catalog.new().gear.has(mail.id), "测试影响了原始目录或物品")
	print("CAMP_EXPANSION checks=%d failures=%d" % [checks, failures.size()])
	for why in failures:
		push_error(why)
	page.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
