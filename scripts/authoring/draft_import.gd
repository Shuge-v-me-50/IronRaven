@tool
extends RefCounted
## 工坊和项目使用不同的资源边界。仅读 JSON，校验通过后才构造 Godot Resource。
## 导入总是另建文件。不会写入原始草稿、同名关卡或战役目录。

const Maps = preload("res://scripts/maps/map_library.gd")
const Field = preload("res://scripts/maps/battlefield.gd")

var source := Maps.new()
var target_dir := "res://data/maps/"
var message := ""
var file_name := ""


func from_workshop(db, selection := "") -> Dictionary:
	file_name = ""
	if selection == "":
		var rejected := []
		var drafts := source.library(db, rejected)
		if drafts.is_empty():
			message = "当前没有已保存的草稿。请在工坊按 Ctrl+S 保存。"
			if not rejected.is_empty():
				message = "%s  ·  %s" % [rejected[0].file, rejected[0].error]
			return {}
		file_name = drafts[0].file
		message = ""
		return drafts[0].map
	var result := source.read_map(selection, db)
	if result.is_empty():
		message = source.last_error
	else:
		file_name = selection
		message = ""
	return result


func create_field(source_data: Dictionary, db, requested_id := "") -> String:
	var issues := Maps.validate(source_data, db)
	if not issues.is_empty():
		return _failed(issues[0])
	var id := requested_id.strip_edges()
	if id.is_empty():
		id = source_data.id
	if not id.is_valid_ascii_identifier() or id.length() > 64:
		return _failed("文件编号须使用英文字母、数字和下划线，首位不能是数字。")
	if id.to_upper() in ["AUX", "NUL", "CON", "PRN"] or (id.length()==4 and id.left(3).to_upper() in ["LPT","COM"] and id[-1] in "123456789"):
		return _failed("此编号是系统保留文件名，请换一个。")
	var path := target_dir.path_join(id + ".tres")
	if id in Maps.CONTRACTS or FileAccess.file_exists(path) or ResourceLoader.exists(path):
		return _failed("编号 %s 已被占用。更换编号即可另存。" % id)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target_dir)) != OK:
		return _failed("无法创建项目地图目录")
	var data := source_data.duplicate(true)
	data.id = id
	if source.export_resource(data, db, path) != OK:
		return _failed(source.last_error)
	var check = ResourceLoader.load(path,"",ResourceLoader.CACHE_MODE_IGNORE)
	if not check is Field or check.record() != data:
		return _failed("已写出文件，但回读内容不一致。请检查 " + path)
	message = "已创建 " + path
	return path


func _failed(reason: String) -> String:
	message = reason
	return ""
