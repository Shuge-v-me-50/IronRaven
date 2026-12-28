@tool
extends Control
## 只在这里组装数据、音频、页面和模态框。页面不持有下一页的引用。
## 进度、关卡草稿、设置各自独立，试战不触碰战役进度。

const Catalog = preload("res://scripts/content/catalog.gd")
const Progress = preload("res://scripts/content/progress.gd")
const Audio = preload("res://scripts/audio/soundscape.gd")
const Overlay = preload("res://scripts/ui/overlay.gd")
const PREFS := "user://options.cfg"
const PAGES := ["home", "contracts", "camp", "workshop", "battle"]
@export_group("开发工具")
@export_tool_button("打开关卡调校台", "TileMapLayer") var 关卡调校 := _edit_field
@export_tool_button("打开角色调校台", "CharacterBody2D") var 角色调校 := _edit_unit
@export_tool_button("编辑战役目录", "Resource") var 战役目录 := _edit_book
@export_tool_button("切换预览关卡", "Forward") var 切换地图 := _preview_next
@export_tool_button("刷新并检查配置", "Reload") var 配置检查 := _check_content
var _desk: Control
var db
var progress
var sound
var current
var page_id := ""
var overlay
var muted := false
var music_volume := 0.48
var sfx_volume := 0.78
var speed := 1.0
var show_grid := true
var reduced_motion := false
var auto_focus := true
var memory_only := false
var starting_page := "home"
var starting_args := {}
var _switching := false
var _previous_close_mode := true


func _ready() -> void:
	if Engine.is_editor_hint():
		# 无 owner 的预览节点在离开编辑器时释放，不写入游戏场景或玩家存档。
		_desk = load("res://scripts/authoring/desk.gd").new()
		add_child(_desk, false, Node.INTERNAL_MODE_BACK)
		set_process_input(false)
		return
	_previous_close_mode = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = false
	get_window().min_size = Vector2i(960, 540)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	db = Catalog.new()
	progress = Progress.new(db, "" if memory_only else Progress.DEFAULT_SAVE)
	sound = Audio.new()
	sound.name = "Soundscape"
	add_child(sound)
	_load_settings()
	overlay = Overlay.new()
	overlay.name = "Overlay"
	add_child(overlay)
	overlay.setup(self)
	_present(starting_page if starting_page in PAGES else "home", starting_args)
	var errors: Array[String] = db.validate()
	if not errors.is_empty():
		push_warning("\n".join(errors))
		toast("配置异常  ·  " + errors[0], true)
	elif not progress.last_error.is_empty():
		toast(progress.last_error, true)


func _edit_field() -> void:
	_open_authoring("field_lab")


func _edit_unit() -> void:
	_open_authoring("unit_lab")


func _open_authoring(id: String) -> void:
	if Engine.is_editor_hint():
		var editor := Engine.get_singleton("EditorInterface")
		editor.call("open_scene_from_path", "res://scenes/authoring/" + id + ".tscn")
		editor.call("set_main_screen_editor", "2D")


func _edit_book() -> void:
	if Engine.is_editor_hint():
		Engine.get_singleton("EditorInterface").call("edit_resource", Catalog.CAMPAIGN)


func _check_content() -> void:
	if is_instance_valid(_desk):
		_desk.refresh()
		update_configuration_warnings()


func _preview_next() -> void:
	if is_instance_valid(_desk):
		_desk.next_map()
		update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	if is_instance_valid(_desk):
		return PackedStringArray(_desk.issues)
	return PackedStringArray()


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		get_tree().auto_accept_quit = _previous_close_mode


func go(id: String, info: Dictionary = {}) -> void:
	if id not in PAGES or _switching:
		return
	_switching = true
	if current:
		current.blocked = true
	_present.call_deferred(id, info)


func _present(id: String, info: Dictionary) -> void:
	var script = load("res://scripts/ui/%s.gd" % id)
	if script == null or not script.can_instantiate():
		_switching = false
		if current:
			current.blocked = false
		toast("无法打开场景  ·  " + id, true)
		return
	if current:
		remove_child(current)
		current.queue_free()
	overlay.close()
	overlay.clear_notice()
	current = script.new()
	current.name = id.capitalize()
	page_id = id
	add_child(current)
	move_child(overlay, get_child_count() - 1)
	current.setup(self, info)
	sound.music("battle" if id == "battle" else "camp")
	_switching = false


func ask(title: String, body: String, confirm_label: String, action: Callable) -> void:
	overlay.show_dialog("ask", {"title": title, "message": body, "label": confirm_label, "confirm": action})


func settings() -> void:
	overlay.show_dialog("settings")


func guide(section := 0) -> void:
	overlay.show_dialog("guide", {"tab": section})


func toast(s: String, bad := false) -> void:
	overlay.notify(s, bad)


func dismiss_toast() -> void:
	overlay.clear_notice()


func toggle_mute() -> void:
	muted = not muted
	apply_settings()


func cycle_speed() -> void:
	speed = 1.5 if speed == 1.0 else (2.0 if speed == 1.5 else 1.0)
	apply_settings()


func is_full() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


func toggle_full() -> void:
	get_window().mode = Window.MODE_WINDOWED if is_full() else Window.MODE_FULLSCREEN
	apply_settings()


func _load_settings() -> void:
	if not memory_only:
		var cfg := ConfigFile.new()
		if cfg.load(PREFS) == OK:
			for k in ["muted", "reduced_motion", "show_grid", "auto_focus"]:
				if cfg.get_value("game", k) is bool:
					set(k, cfg.get_value("game", k))
			for k in ["music_volume", "sfx_volume"]:
				var n = cfg.get_value("game", k)
				if n is float or n is int:
					set(k, clampf(float(n), 0, 1))
			var rate = cfg.get_value("game", "speed", 1.0)
			if (rate is float or rate is int) and float(rate) in [1.0, 1.5, 2.0]:
				speed = rate
			var full = cfg.get_value("game", "fullscreen", false)
			if full is bool and full:
				get_window().mode = Window.MODE_FULLSCREEN
	apply_settings(false)


func apply_settings(save := true) -> void:
	var silent := muted or DisplayServer.get_name() == "headless"
	sound.set_levels(0 if silent else music_volume, 0 if silent else sfx_volume)
	if save and not memory_only:
		var cfg := ConfigFile.new()
		for k in ["muted", "reduced_motion", "speed", "music_volume", "sfx_volume", "show_grid", "auto_focus"]:
			cfg.set_value("game", k, get(k))
		cfg.set_value("game", "fullscreen", is_full())
		if cfg.save(PREFS) != OK:
			toast("无法保存设置", true)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F11:
				toggle_full()
				get_viewport().set_input_as_handled()
			KEY_F1:
				if page_id == "workshop" and overlay.mode.is_empty():
					return
				if overlay.mode.is_empty():
					guide()
				elif overlay.mode == "guide":
					overlay.close()
				get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and not Engine.is_editor_hint():
		if current and current.request_close():
			return
		quit_game()


func quit_game() -> void:
	if current:
		current.blocked = true
	sound.music("off")
	sound.set_levels(0, 0)
	await get_tree().create_timer(0.18).timeout
	get_tree().quit()
