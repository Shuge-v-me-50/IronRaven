extends RefCounted
## 战斗回放器仅消费每次指令的事件，不写入模拟器。战斗阶段由 battle.gd 统一调度。
## 采用固定的出招、命中与收招窗口，播放速度和暂停只作用于视图时间。

const STRIDE := 0.128
const IMPACT := 0.29
const END := 1.0
const STRIKE := {
	"sword":"slash", "dagger":"slash", "axe":"crush", "shield":"crush",
	"mark":"pierce", "arrow":"pierce", "sun":"flare", "star":"flare",
	"bolt":"hex", "skull":"hex", "fire":"flame", "heal":"heal",
}
var flat := false
var kind := ""
var t := 0.0
var duration := 0.0
var who := ""
var skill := {}
var events := []
var path := []
var target := Vector2i.ZERO
var snapshot := {}
var facing := {}
var offsets := {}
var flash := {}
var shake := Vector2.ZERO
var was_combo := false
var _sound
var _impact_done := false
var _step := -1
var _ranged := false
var _arcane := false
var _melee := false
var _show := {}


func moving(id: String, route: Array, sound) -> void:
	_reset()
	_sound = sound
	who = id
	kind = "move"
	path = route.duplicate()
	duration = (path.size() - 1) * STRIDE


func action(id: String, action_info: Dictionary, aim: Vector2i, before: Dictionary, reports: Array, sound) -> void:
	_reset()
	_sound = sound
	who = id
	kind = "action"
	events = reports.duplicate(true)
	skill = action_info
	target = aim
	snapshot = before
	duration = END
	if skill.is_empty():
		duration = 0.49
		sound.play_sfx("shield")
		return
	var diff: Vector2i = aim - snapshot[id].pos
	_face(id, diff)
	_ranged = skill.icon in ["arrow", "mark"] or snapshot[id].job in ["ranger", "bowman"]
	_arcane = skill.icon in ["bolt", "skull", "sun", "star", "heal", "fire"] or skill.kind != "damage"
	_melee = not _ranged and not _arcane
	for entry in events:
		was_combo = was_combo or entry.get("combo", false)
	if was_combo:
		duration += 0.15
	if _ranged:
		sound.play_sfx("arrow")
	elif skill.kind == "heal":
		sound.play_sfx("heal")
	elif skill.kind == "guard":
		sound.play_sfx("shield")
	elif _arcane:
		sound.play_sfx("magic")
	else:
		sound.play_sfx("sword")


func _reset() -> void:
	kind = ""
	t = 0.0
	duration = 0.0
	who = ""
	_step = -1
	_impact_done = false
	_melee = false
	_arcane = false
	_ranged = false
	was_combo = false
	snapshot = {}
	events = []
	skill = {}
	path = []
	_show = {}
	offsets = {}
	flash = {}
	shake = Vector2.ZERO


func _face(id: String, diff: Vector2i) -> void:
	if diff.x != diff.y:
		facing[id] = diff.x < diff.y


func visible_units(after: Dictionary) -> Dictionary:
	if kind != "action":
		return after
	if t < IMPACT:
		return snapshot
	if t > IMPACT + 0.32:
		return after
	if _show.is_empty():
		_show = after.duplicate()
		for s in events:
			if s.type == "death":
				_show[s.id] = snapshot[s.id].duplicate(true)
				_show[s.id].hp = 1
	return _show


func advance(delta: float, no_shake: bool) -> bool:
	if kind.is_empty():
		return false
	t += delta
	if t >= duration:
		_reset()
		return true
	offsets.clear()
	flash.clear()
	shake = Vector2.ZERO
	if kind == "move":
		_walk()
	else:
		_swing(no_shake)
	return false


func _project(p: Vector2i) -> Vector2:
	if flat:
		return Vector2(p) * 37.0
	return Vector2((p.x - p.y) * 24.0, (p.x + p.y) * 12.0)


func _walk() -> void:
	var ratio := t / STRIDE
	var step := mini(floori(ratio), path.size() - 2)
	var phase := ratio - step
	if _step != step:
		_sound.play_sfx("step")
		_step = step
		_face(who, path[step + 1] - path[step])
	var a := _project(path[step] - path.back())
	var b := _project(path[step + 1] - path.back())
	offsets[who] = a.lerp(b, smoothstep(0, 1, phase) * 0.36 + phase * 0.64) + Vector2.UP * sin(phase * PI) * 3.0


func _swing(no_shake: bool) -> void:
	var elapsed := t - IMPACT
	if not skill.is_empty():
		var diff := _project(target - snapshot[who].pos).normalized()
		var thrust := smoothstep(0.07, IMPACT, t) - smoothstep(IMPACT, IMPACT + 0.24, t)
		var windup := sin(clampf(t / 0.21, 0, 1) * PI)
		if _melee:
			offsets[who] = diff * (thrust * 11 - windup * 3) + Vector2.UP * thrust * 1.6
		elif _ranged:
			offsets[who] = -diff * (windup * 2.8 - thrust * 2)
		else:
			offsets[who] = Vector2.UP * thrust * 2.5
	if elapsed < 0:
		return
	if not _impact_done:
		_impact_done = true
		if was_combo:
			_sound.play_sfx("combo")
		elif not skill.is_empty() and skill.kind == "damage":
			_sound.play_sfx("hit")
		for evt in events:
			if evt.type == "death":
				_sound.play_sfx("death")
				break
	var recoil := 1 - smoothstep(0, 0.21, elapsed)
	if not no_shake and not skill.is_empty() and skill.kind == "damage":
		shake = Vector2(sin(elapsed * 97), cos(elapsed * 111)) * (5.0 if was_combo else 2.3) * recoil
	for event in events:
		match event.type:
			"damage":
				flash[event.id] = Color.WHITE.lerp(Color(2.4, 0.85, 0.74), recoil)
				if event.id != who and not no_shake:
					offsets[event.id] = Vector2(sin(elapsed * 62) * recoil * 3.5, -recoil * 1.5)
			"heal", "guard":
				flash[event.id] = Color.WHITE.lerp(Color(1.1, 2.1, 1.8), recoil)
			"death":
				flash[event.id] = Color(1.6, 0.7, 0.46, 1 - smoothstep(0.05, 0.32, elapsed))
				offsets[event.id] = Vector2.UP * elapsed * 16
			"push":
				var displacement := _project(event.from - event.to)
				offsets[event.id] = displacement * (1 - ease(clampf(elapsed / 0.25, 0, 1), 0.4))


func apply(opts: Dictionary) -> void:
	opts.facing = facing
	opts.offsets = offsets
	opts.flash = flash
	opts.pan = opts.get("pan", Vector2.ZERO) + shake


func paint(page, board) -> void:
	if kind != "action":
		return
	var size: float = board.scale
	var rise_px := (2.0 if flat else 17.0) * size
	var origin: Vector2 = board.point(snapshot[who].pos) - Vector2.DOWN * rise_px
	var aim: Vector2 = board.point(target) - Vector2.DOWN * rise_px
	if _ranged and t < IMPACT and t > 0.07:
		var progress := (t - 0.07) / (IMPACT - 0.07)
		var a := origin.lerp(aim, progress)
		var arc := minf(origin.distance_to(aim) * 0.14, 43)
		a.y -= sin(progress * PI) * arc
		var velocity := aim - origin - Vector2(0, PI * arc * cos(progress * PI))
		page.draw_set_transform(a, velocity.angle(), Vector2.ONE * size)
		page.draw_line(Vector2(-24, 0), Vector2(4, 0), Color("ffdc7588"), 1.3)
		page.picture("grove/fx/arrow", Rect2(-14, -4.5, 28, 9))
		page.draw_set_transform(Vector2.ZERO)
	var age := t - IMPACT
	var num := 0
	for e in events:
		if e.type not in ["damage", "heal", "guard", "wait"]:
			continue
		var fx := str(STRIKE.get(skill.get("icon", ""), "slash"))
		if e.type == "heal":
			fx = "heal"
		elif e.type in ["guard", "wait"]:
			fx = "ward"
		elif e.get("combo", false):
			fx = "combo"
		elif e.get("source", "") == "burn":
			fx = "flame"
		var cell: Vector2i = e.get("from", snapshot[e.id].pos)
		var center: Vector2 = board.point(cell) - Vector2.DOWN * rise_px
		var length := 0.55 if fx in ["heal","hex","combo","flame","ward","flare"] else 0.40
		var frame := floori((age / length + 0.25) * 8.0)
		if frame >= 0 and frame < 8:
			var tex: Texture2D = page.texture("grove/fx/" + fx)
			if tex:
				var shape := Vector2.ONE * 80 * size
				page.draw_texture_rect_region(tex, Rect2(center - shape * 0.5, shape), Rect2(frame * 80, 0, 80, 80))
		if age >= 0:
			var end: Vector2 = board.point(e.get("to", cell)) - Vector2.DOWN * rise_px
			var rise := 20 + 51 * ease(clampf(age / 0.8, 0, 1), 0.5)
			var at := center.lerp(end, smoothstep(0, 0.25, age)) - Vector2(0, rise + num % 2 * 18)
			var opacity := 1 - smoothstep(duration - 0.20, duration, t)
			var label := _float_text(e)
			var color: Color = page.CREAM
			if e.type == "heal":
				color = page.TEAL
			elif e.type in ["guard","wait"]:
				color = page.BLUE
			elif e.combo:
				color = page.GOLD
			elif e.get("source", "") == "burn":
				color = page.RED
			var font_size := 28 if e.get("combo", false) else 24
			for shift in [Vector2(1, 2), Vector2(-1, -1), Vector2(0, -2), Vector2(2, 0), Vector2(-2, 1)]:
				page.txt(label, (at+shift).x-118, (at+shift).y-16, font_size, Color(page.INK, opacity), 236, 1, true)
			page.txt(label, at.x-118, at.y-16, font_size, Color(color, opacity), 236, 1, true)
			num += 1


func _float_text(e: Dictionary) -> String:
	match e.type:
		"wait": return "守备"
		"heal": return "+%d" % e.amount
		"guard": return "护盾 +%d" % e.amount
	if e.get("source", "") == "burn":
		return "灼烧  −%d" % e.amount
	if e.combo:
		return "连招  −%d" % e.amount
	if e.absorbed > 0 and e.amount == 0:
		return "格挡 %d" % e.absorbed
	return "−%d" % e.amount
