@tool
extends Control
## 调校台的纯绘制层。2D 编辑器中只负责显示，运行场景时才注册点击区域。

const BG := Color("0b171e")
const PANEL := Color("12252cfa")
const INSET := Color("0a1c24")
const HIGHLIGHT := Color("243f45")
const LINE := Color("40555b")
const OCHRE := Color("967955")
const GOLD := Color("edc37d")
const CREAM := Color("f8efdb")
const MUTED := Color("afc2c0")
const GREEN := Color("75dec2")
const RED := Color("ff9b82")
const BLUE := Color("9fcfe2")
const BACKUP := preload("res://asset/font/unifont-15.1.04（默认版）.otf")

var _body: Font
var _title: Font
var _sprites: Dictionary = {}
var _buttons: Array = []
var _pointer := Vector2(-1, -1)
var _tooltip := ""


func _ready() -> void:
	_body = _font(["Noto Sans SC", "Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC"], 490)
	_title = _font(["Noto Serif SC", "STZhongsong", "Songti SC", "Microsoft YaHei"], 710)
	if not Engine.is_editor_hint() and not mouse_exited.is_connected(_leave):
		mouse_exited.connect(_leave)


func _font(names: PackedStringArray, weight: int) -> Font:
	var font := SystemFont.new()
	font.font_names = names
	font.font_weight = weight
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	font.hinting = TextServer.HINTING_LIGHT
	font.fallbacks = [BACKUP]
	return font


func _begin() -> void:
	_buttons.clear()
	_tooltip = ""
	draw_rect(Rect2(0, 0, 1440, 810), BG)
	_picture("iron/ui/home.jpg", Rect2(0, 0, 1440, 810), Color("ffffff20"), false)
	draw_rect(Rect2(0, 0, 1440, 76), Color("0c1d25"))
	_rule(0, 75, 1440, OCHRE)


func _end() -> void:
	if _tooltip.is_empty() or Engine.is_editor_hint():
		return
	var lines := _tooltip.split("\n")
	var w := 0.0
	for line in lines:
		w = maxf(w, _body.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x)
	w = minf(660, ceilf(w) + 32)
	var h := 17 + lines.size() * 24
	var point := Vector2(minf(_pointer.x + 15, 1420 - w), _pointer.y + 23)
	if point.y + h > 795:
		point.y = _pointer.y - h - 16
	_panel(Rect2(point, Vector2(w, h)), BG, OCHRE)
	for i in lines.size():
		_label(lines[i], point.x + 15, point.y + 9 + i * 24, 15, CREAM, w - 30)


func _panel(area: Rect2, fill := PANEL, edge := LINE, ornate := false) -> void:
	draw_rect(area, fill)
	draw_rect(area.grow(-0.7), edge, false, 1.35)
	if ornate:
		for direction in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var corner: Vector2 = area.get_center() + (area.size * 0.5 - Vector2.ONE) * direction
			draw_line(corner, corner - Vector2(15 * direction.x, 0), GOLD, 2.0)
			draw_line(corner, corner - Vector2(0, 15 * direction.y), GOLD, 2.0)


func _rule(x: float, y: float, w: float, c := LINE) -> void:
	draw_line(Vector2(x, y), Vector2(x + w, y), c, -1.0)


func _label(text: String, x: float, y: float, px := 17, color := CREAM,
		w := -1.0, align := 0, title := false) -> void:
	var font := _title if title else _body
	if not font:
		return
	if w > 0 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
		var first := 0
		var last := text.length()
		while first < last:
			var mid := ceili((first + last) * 0.5)
			var span := font.get_string_size(text.left(mid) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			if span <= w:
				first = mid
			else:
				last = mid - 1
		text = text.left(first) + "…"
	draw_string(font, Vector2(x, y + px).round(), text, align as HorizontalAlignment, w, px, color)


func _paragraph(text: String, area: Rect2, px := 16) -> void:
	if not _body:
		return
	draw_multiline_string(_body, area.position + Vector2(0, px), text,
		HORIZONTAL_ALIGNMENT_LEFT, area.size.x, px, floori(area.size.y / (px * 1.45)), CREAM,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_GRAPHEME_BOUND)


func _texture(id: String) -> Texture2D:
	if not _sprites.has(id):
		var path := "res://asset/" + id
		if path.get_extension().is_empty():
			path += ".png"
		_sprites[id] = load(path) if ResourceLoader.exists(path) else null
	return _sprites[id]


func _picture(id: String, area: Rect2, tint := Color.WHITE, fit := true) -> void:
	var art := _texture(id)
	if not art:
		return
	if fit:
		var extent := art.get_size()
		extent *= minf(area.size.x / extent.x, area.size.y / extent.y)
		area = Rect2((area.get_center() - extent * 0.5).round(), extent.round())
	draw_texture_rect(art, area, false, tint)


func _icon(id: String, area: Rect2, tint := Color.WHITE) -> void:
	_picture("grove/icons/" + id, area, tint)


func _button(area: Rect2, text: String, action: Callable, hint := "", enabled := true, primary := false) -> void:
	var active := false
	if not Engine.is_editor_hint() and enabled:
		_buttons.append([area, action])
		active = area.has_point(_pointer)
		if active:
			_tooltip = hint
	var fill := HIGHLIGHT if active else INSET
	var edge := GOLD if active else LINE
	var ink := CREAM if enabled else Color(MUTED, 0.38)
	if primary and enabled:
		fill = Color("ffe0a0") if active else GOLD
		edge = GOLD
		ink = BG
	_panel(area, fill, edge)
	_label(text, area.position.x + 2.0, area.get_center().y - 11, 17, ink, area.size.x - 4, 1, primary)


func _leave() -> void:
	_pointer = Vector2(-1, -1)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventMouseMotion:
		_pointer = event.position
		mouse_default_cursor_shape = CURSOR_ARROW
		for region in _buttons:
			if region[0].has_point(_pointer):
				mouse_default_cursor_shape = CURSOR_POINTING_HAND
				break
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for region in _buttons:
			if region[0].has_point(event.position):
				var action: Callable = region[1]
				accept_event()
				action.call()
				queue_redraw()
				break
