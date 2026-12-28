@tool
extends Control
## 统一界面绘制、命中测试与中文排版。各场景只处理自己的页面数据与动作。
## 交互热区每帧重建，后绘制的优先。veil() 令下层控件暂时不可点击。

const INK := Color("0b171e")
const PANEL := Color("12252cfa")
const SUB := Color("203941")
const EDGE := Color("546467")
const GOLD := Color("edc37d")
const CREAM := Color("f8efdb")
const MUTED := Color("abbcba")
const TEAL := Color("75dec2")
const RED := Color("ff8e78")
const BLUE := Color("87c9f1")
const OCHRE := Color("aa834e")
const SHADOW := Color("050f16a0")
const DEAD := Vector2(-10000, -10000)
const FULL := Rect2(0, 0, 1440, 810)
const FONT_BACKUP := preload("res://asset/font/unifont-15.1.04（默认版）.otf")
const STATUS := {"mark": "标记", "break": "破甲", "guard": "守备", "slow": "迟滞", "burn": "灼烧"}
static var _images := {}
static var _body: Font
static var _display: Font
static var _roman: Font

var app
var db
var progress
var mouse := DEAD
var elapsed := 0.0
var blocked := false
var _regions: Array = []
var _tip := ""
var _last_id := -1
var _motion_time := 0.0
var _press_area := Rect2()
var _press_at := 0.0
var _cursor_active := false
var _hover_id := -1
var _frame_active := false


func setup(root, args: Dictionary = {}) -> void:
	app = root
	db = root.db
	progress = root.progress
	_prepare()
	enter(args)
	_frame_active = true
	queue_redraw()


func _ready() -> void:
	_prepare()


func _prepare() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	focus_mode = FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _body == null:
		_body = _font(["Noto Sans SC", "Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC"], 480)
		_display = _font(["Noto Serif SC", "Songti SC", "STZhongsong", "Noto Serif CJK SC", "Microsoft YaHei"], 720)
		_roman = _font(["Georgia", "Book Antiqua", "Times New Roman", "Noto Serif SC"], 600)


static func _font(names: Array, weight: int) -> Font:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(names)
	sf.font_weight = weight
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	sf.hinting = TextServer.HINTING_LIGHT
	sf.fallbacks = [FONT_BACKUP]
	return sf


func enter(_info: Dictionary) -> void:
	pass


func tick(_delta: float) -> void:
	pass


func paint() -> void:
	pass


func on_event(_event: InputEvent) -> bool:
	return false


func request_close() -> bool:
	return false


func _process(delta: float) -> void:
	if not _frame_active:
		return
	elapsed += delta
	if not blocked:
		if mouse == DEAD:
			mouse = get_local_mouse_position()
		tick(delta)
	else:
		mouse = DEAD
	queue_redraw()


func _draw() -> void:
	if not _frame_active:
		return
	_regions.clear()
	_tip = ""
	_hover_id = -1
	paint()
	if blocked:
		return
	if _cursor_active != (_hover_id >= 0):
		_cursor_active = _hover_id >= 0
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if _cursor_active else Input.CURSOR_ARROW)
	if _hover_id != _last_id:
		if _hover_id >= 0 and elapsed - _motion_time > 0.08:
			_motion_time = elapsed
			if app and app.sound:
				app.sound.play_sfx("hover")
		_last_id = _hover_id
	if not _tip.is_empty():
		_tooltip(_tip)


func _exit_tree() -> void:
	if _cursor_active:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _unhandled_input(event: InputEvent) -> void:
	if not _frame_active or blocked or not is_visible_in_tree():
		return
	if event is InputEventMouse:
		mouse = event.position
	if event is InputEventKey and (not event.pressed or event.echo):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		for i in range(_regions.size() - 1, -1, -1):
			var entry: Array = _regions[i]
			if entry[0].has_point(event.position):
				get_viewport().set_input_as_handled()
				var action: Callable = entry[1]
				if entry[2] and action.is_valid():
					_press_area = entry[0]
					_press_at = elapsed
					if app and app.sound:
						app.sound.play_sfx("click")
					action.call()
					queue_redraw()
				return
	if on_event(event):
		get_viewport().set_input_as_handled()


func texture(path: String) -> Texture2D:
	if not _images.has(path):
		var file := path if path.begins_with("res://") else "res://asset/" + path
		if file.get_extension().is_empty():
			file += ".png"
		_images[path] = load(file) if ResourceLoader.exists(file) else null
	return _images[path]


func picture(path: String, r: Rect2, tint := Color.WHITE, fit := true, flip := false) -> void:
	var im := texture(path)
	if im == null:
		return
	if fit:
		var s := im.get_size()
		s *= minf(r.size.x / s.x, r.size.y / s.y)
		r = Rect2((r.get_center() - s * 0.5).round(), s.round())
	if flip:
		r.size.x = -r.size.x
	draw_texture_rect(im, r, false, tint)


func portrait(art: String, r: Rect2, side := 0, selected := false) -> void:
	var c := TEAL if side == 0 else RED
	rect(r, INK, GOLD if selected else c.darkened(0.47), 2 if selected else 1)
	picture("iron/faces/" + art, r.grow(-3), Color.WHITE, false)
	rect(Rect2(r.position.x, r.end.y - 3, r.size.x, 3), c)
	if selected:
		brackets(r, GOLD, 7)


func icon(id: String, r: Rect2, tint := Color.WHITE) -> void:
	picture("grove/icons/" + id, r, tint)


func skill_icon(skill_info: Dictionary, r: Rect2, tint := Color.WHITE) -> void:
	var path := "grove/skills/" + str(skill_info.id)
	if texture(path) != null:
		picture(path, r, tint)
	else:
		icon(skill_info.icon, r, tint)


func rect(r: Rect2, color: Color, stroke := Color.TRANSPARENT, line_width := 1.0) -> void:
	if color.a > 0.0:
		draw_rect(r, color)
	if stroke.a > 0.0:
		var boundary := maxf(line_width, 1.0 / maxf(0.5, get_viewport_transform().get_scale().x))
		draw_rect(r.grow(-boundary / 2.0), stroke, false, boundary)


func box(r: Rect2, fill := PANEL, edge := EDGE, ornate := false) -> void:
	rect(Rect2(r.position + Vector2(0, 4), r.size), Color("020b1344"))
	rect(r, fill, edge)
	if ornate:
		rect(r.grow(-5), Color.TRANSPARENT, Color(edge, 0.26))
		brackets(r, GOLD, 12)


func brackets(r: Rect2, c: Color, n: float) -> void:
	for p in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var at: Vector2 = r.get_center() + (r.size * 0.5 - Vector2.ONE) * p
		draw_line(at, at - Vector2(n * p.x, 0), c, 2)
		draw_line(at, at - Vector2(0, n * p.y), c, 2)


func rule(x: float, y: float, w: float, c := EDGE) -> void:
	draw_rect(Rect2(x, y, w, maxf(1.0, 1.0 / maxf(0.5, get_viewport_transform().get_scale().x))), c)


func diamond(center: Vector2, radius: float, c := GOLD) -> void:
	draw_colored_polygon(PackedVector2Array([center + Vector2.UP * radius, center + Vector2.RIGHT * radius,
		center + Vector2.DOWN * radius, center + Vector2.LEFT * radius]), c)


func meter(r: Rect2, ratio: float, c := TEAL) -> void:
	rect(r, Color("071218"))
	var w := roundf(r.size.x * clampf(ratio, 0, 1))
	if w > 0:
		rect(Rect2(r.position, Vector2(w, r.size.y)), c)
		rule(r.position.x, r.position.y, w, Color(1, 1, 1, 0.18))


func _fit_text(f: Font, value: String, size_px: int, w: float) -> String:
	if w < 0 or f.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x <= w + 0.5:
		return value
	var lo := 0
	var hi := value.length()
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if f.get_string_size(value.left(mid) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x <= w:
			lo = mid
		else:
			hi = mid - 1
	return value.left(lo) + "…"


func txt(s: String, x: float, y: float, size_px := 18, c := CREAM, width := -1.0, align := 0, serif := false) -> void:
	if s.is_empty():
		return
	var f: Font = _display if serif else _body
	var value := _fit_text(f, s, size_px, width)
	var pos := Vector2(x, y + size_px * 1.02).round()
	draw_string(f, pos, value, align as HorizontalAlignment, width, size_px, c)


func roman(s: String, x: float, y: float, size_px := 14, c := GOLD, width := -1.0, align := 0) -> void:
	draw_string(_roman, Vector2(x, y + size_px).round(), s, align as HorizontalAlignment, width, size_px, c)


func para(s: String, r: Rect2, size_px := 17, c := CREAM, spacing := 7) -> void:
	if s.is_empty():
		return
	var lines := PackedStringArray()
	var cur := ""
	for ch in s:
		if ch == "\n" or _body.get_string_size(cur + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > r.size.x:
			lines.append(cur)
			cur = ""
		if ch != "\n":
			cur += ch
	if not cur.is_empty():
		lines.append(cur)
	var max_lines := maxi(1, floori((r.size.y + spacing) / (size_px + spacing)))
	for i in mini(max_lines, lines.size()):
		var label := lines[i]
		if i == max_lines - 1 and i < lines.size() - 1:
			label = label.left(-1) + "…"
		txt(label, r.position.x, r.position.y + i * (size_px + spacing), size_px, c, r.size.x)


func hover(r: Rect2) -> bool:
	return not blocked and r.has_point(mouse)


func hit(r: Rect2, callback: Callable, tip := "", enabled := true) -> bool:
	var hot := hover(r)
	if hot:
		_tip = tip
		_hover_id = _regions.size() if enabled and callback.is_valid() else -1
	_regions.append([r, callback, enabled])
	return hot


func button(r: Rect2, label: String, callback: Callable, style := "plain", tip := "", enabled := true, font_size := 17) -> bool:
	var hot := hit(r, callback, tip, enabled) and enabled
	var down := _press_area == r and elapsed - _press_at < 0.10
	if down:
		r.position.y += 1
	var fill := SUB if hot else Color("142a32f0")
	var edge := GOLD if hot else EDGE
	var ink := CREAM
	match style:
		"gold":
			fill = Color("ffe1a0") if hot else GOLD
			edge = Color("ffeaba")
			ink = INK
		"active":
			fill = Color("30494b") if hot else Color("273f40")
			edge = GOLD
			ink = GOLD
		"danger":
			fill = Color("673634") if hot else Color("392728")
			edge = Color("a75949")
			ink = RED
		"quiet":
			fill = Color("213b4288") if hot else Color.TRANSPARENT
			edge = Color.TRANSPARENT
			ink = GOLD if hot else MUTED
	if not enabled:
		fill = Color("18292dd8")
		edge = Color("37494b")
		ink = Color("778483")
	rect(r, fill, edge)
	if style == "gold" and enabled:
		rect(r.grow(-4), Color.TRANSPARENT, Color("77512c79"))
	elif style == "active" and enabled:
		rect(Rect2(r.position, Vector2(3, r.size.y)), GOLD)
	txt(label, r.position.x + 4, r.get_center().y - font_size * 0.66, font_size, ink, r.size.x - 8, 1, style == "gold")
	return hot


func backdrop() -> void:
	picture("iron/ui/home.jpg", FULL, Color.WHITE, false)
	rect(FULL, Color("07151de5"))


func header(title: String, subtitle: String, back: Callable) -> void:
	rect(Rect2(0, 0, 1440, 76), Color("0c1d25fa"))
	rule(0, 75, 1440, Color("88714e"))
	button(Rect2(26, 17, 90, 42), "‹  返回", back)
	picture("iron/ui/raven", Rect2(139, 17, 43, 43))
	txt(title, 198, 19, 28, CREAM, -1, 0, true)
	var title_width := _display.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	if not subtitle.is_empty():
		txt(subtitle, 222 + title_width, 29, 15, MUTED, 930 - title_width)
	if app and app.has_method("toggle_mute"):
		button(Rect2(1192, 18, 110, 40), "恢复声音" if app.muted else "静音", app.toggle_mute, "quiet")
	if app and app.has_method("settings"):
		button(Rect2(1312, 17, 100, 42), "设置", app.settings)


func veil() -> void:
	_regions.clear()
	_hover_id = -1
	_tip = ""
	rect(FULL, Color("030e16c2"))


func _tooltip(message: String) -> void:
	var lines := message.split("\n")
	var w := 90.0
	for line in lines:
		w = maxf(w, _body.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
	w = minf(w + 34, 544)
	var h := 24.0 + lines.size() * 25
	var x := clampf(mouse.x + 18, 12.0, 1428.0 - w)
	var y := mouse.y + 24 if mouse.y + 24 + h < 800 else mouse.y - h - 18
	if mouse.y > 687:
		y = minf(y, 666 - h)
	y = maxf(8.0, y)
	box(Rect2(x, y, w, h), INK, OCHRE)
	for i in lines.size():
		txt(lines[i], x + 17, y + 12 + i * 25, 16, CREAM if i == 0 else MUTED, w - 29)


func style_input(node: Control, font_size := 18) -> void:
	node.add_theme_font_override("font", _body)
	node.add_theme_font_size_override("font_size", font_size)
	for k in ["font_color", "caret_color", "font_selected_color"]:
		node.add_theme_color_override(k, CREAM)
	node.add_theme_color_override("selection_color", Color("3c6769"))
	for k in ["normal", "focus", "read_only"]:
		var st := StyleBoxFlat.new()
		st.bg_color = INK
		st.set_content_margin_all(8.0)
		st.border_color = GOLD if k == "focus" else EDGE
		st.set_border_width_all(1)
		node.add_theme_stylebox_override(k, st)
