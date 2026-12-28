extends "res://scripts/ui/page.gd"
## 主菜单。横幅随鼠标或键盘焦点移动。

var selected := 0
var _last_mouse := DEAD
var _choices := ["战役委托", "佣兵营地", "关卡工坊", "铁鸦手册"]
const EXPLAIN := ["选择委托，率领铁鸦佣兵团出征", "查看战技与成长，为队员配置装备",
	"绘制地图、配置角色，按 F6 自动推演", "熟悉时间线、技能连招与编辑操作"]


func enter(_info: Dictionary) -> void:
	if progress.cleared.size() > 0:
		_choices[0] = "继续战役"


func paint() -> void:
	picture("iron/ui/home.jpg", FULL, Color.WHITE, false)
	if not app.reduced_motion:
		_embers()
	var pos := Vector2(88, 150)
	picture("iron/ui/raven", Rect2(257, 58, 78, 78))
	rule(106, 101, 134, Color("cba463a5"))
	rule(352, 101, 134, Color("cba463a5"))
	diamond(Vector2(242, 101), 3.5, GOLD)
	diamond(Vector2(350, 101), 3.5, GOLD)
	picture("iron/ui/logotype", Rect2(pos + Vector2(3, 6), Vector2(416, 98)), Color("010a0cc5"))
	picture("iron/ui/logotype", Rect2(pos, Vector2(416, 98)))
	roman("I R O N    R A V E N", 90, 263, 23, Color("ecc68a"), 412, 1)
	rule(96, 278, 58, Color("ddaf61b0"))
	rule(446, 278, 58, Color("ddaf61b0"))
	var area := Rect2(106, 339, 380, 59)
	if mouse != _last_mouse and mouse != DEAD:
		for i in 4:
			if Rect2(area.position + Vector2(0, i * 69), area.size).has_point(mouse):
				selected = i
		_last_mouse = mouse
	for i in 4:
		var r := Rect2(area.position + Vector2(0, i * 69), area.size)
		hit(r, _go.bind(i))
		var on := selected == i
		_menu_entry(r, i, on)
	txt(EXPLAIN[selected], 71, 635, 16, Color("c9d5ce"), 450, 1)
	var controls := Rect2(101, 728, 100, 43)
	button(controls, "游戏设置", app.settings, "quiet")
	rect(Rect2(222, 740, 1, 20), Color("887958"))
	button(Rect2(242, 728, 100, 43), "恢复声音" if app.muted else "静音", app.toggle_mute, "quiet")
	rect(Rect2(360, 740, 1, 20), Color("887958"))
	button(Rect2(382, 728, 108, 43), "退出游戏", _exit, "quiet")
	if progress.cleared.size() > 0:
		txt("战役进度   %d / %d" % [progress.cleared.size(), progress.CONTRACTS.size()], 1185, 749, 15, CREAM, 203, 2)


func _menu_entry(r: Rect2, idx: int, active: bool) -> void:
	var y := r.get_center().y
	var x := r.position.x
	if active:
		var p := PackedVector2Array([Vector2(x-10, y), Vector2(x+7, r.position.y), Vector2(r.end.x-6, r.position.y),
			Vector2(r.end.x+10, y), Vector2(r.end.x-6, r.end.y), Vector2(x+7, r.end.y), Vector2(x-10, y)])
		draw_colored_polygon(p.slice(0, 6), Color("edc887"))
		draw_polyline(p, Color("ffeca9"), 1.2, true)
		rule(x+12, r.position.y+4, r.size.x-24, Color("95693393"))
		rule(x+12, r.end.y-5, r.size.x-24, Color("95693393"))
		for j in [0, 1]:
			var spot := Vector2(x+26+j*328, y)
			diamond(spot, 7, Color("866037"))
			diamond(spot, 3, GOLD)
	else:
		rect(r, Color("0a1b2290"))
		rule(x+12, r.end.y-1, r.size.x-24, Color("82978a6a"))
	var label: String = "  ".join(_choices[idx].split(""))
	txt(label, x, y - 16.5, 24, Color("1f2a29") if active else CREAM, r.size.x, 1, true)


func _embers() -> void:
	for i in 42:
		var t := elapsed * (0.22 + (i % 5) * 0.04)
		var x := fposmod(i * 357.97 + sin(t + 2*i) * 24 - t * 125, 890) + 525
		var y := fposmod(i * 85.5 + t * 111 + sin(t * 3 + i) * 8, 810)
		var a := 0.23 + 0.17 * sin(t * 5 + i)
		var w := float(i % 4 + 1)
		rect(Rect2(x, y, w, w), Color(1, 0.77, 0.32, a))
		if i % 6 == 1:
			draw_line(Vector2(x-4, y+3), Vector2(x+7, y-2), Color(1, 0.45, 0.06, a + 0.2), 2.5)


func _exit() -> void:
	app.ask("离开铁鸦战记", "战役进度和装备已自动保存，确定退出游戏吗？", "退出游戏", app.quit_game)


func _go(index: int) -> void:
	match index:
		0: app.go("contracts", {"index": progress.unlocked})
		1: app.go("camp")
		2: app.go("workshop")
		3: app.guide()


func on_event(event: InputEvent) -> bool:
	if event is InputEventKey:
		match event.keycode:
			KEY_W, KEY_UP, KEY_S, KEY_DOWN:
				selected = posmod(selected + (-1 if event.keycode in [KEY_W, KEY_UP] else 1), 4)
				app.sound.play_sfx("hover")
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: _go(selected)
			KEY_ESCAPE: _exit()
			KEY_E: _go(2)
			_: return false
		return true
	return false
