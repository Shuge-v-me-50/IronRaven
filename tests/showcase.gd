extends SceneTree
## Godot 命令行验证，使用内存进度，并将截图写到 .godot/showcase。
## --script res://tests/showcase.gd -- home contracts camp workshop battle

const Root := preload("res://scenes/main.tscn")
const Maps = preload("res://scripts/maps/map_library.gd")
var game


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot/showcase"))
	game = Root.instantiate()
	game.memory_only = true
	root.add_child(game)
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = ["home", "contracts", "camp", "workshop", "battle"]
	for screen in args:
		match screen:
			"battle", "watch", "keep":
				var i := maxi(0, Maps.CONTRACTS.find(screen))
				var d := Maps.builtin(Maps.CONTRACTS[i])
				game.go("battle", {"map": d, "index": i, "test": true})
			"map_ranked", "auto_report", "unit_list", "map_topdown":
				game.go("workshop", {"map":Maps.builtin("watch")})
				await process_frame
				await process_frame
				var editor = game.current
				editor.inspect(Vector2i(2,3))
				editor.apply_edit(editor.doc.set_gear_rank(editor.selected,"twin_knives",2))
				if screen == "auto_report":
					editor.simulate()
					for tick in 240:
						await process_frame
						if editor.sheet.simulation.status!="running":
							break
				elif screen == "unit_list":
					editor.show_roster()
				elif screen == "map_topdown":
					editor.flat = true
				else:
					editor.show_range("@move")
			"settings": game.settings()
			"guide": game.guide()
			"attack":
				if game.current.has_method("_choose_skill"):
					game.current._choose_skill(1)
			_: game.go(screen)
		await process_frame
		await process_frame
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var path := "res://.godot/showcase/" + screen + ".png"
			image.save_png(path)
			print("Screenshot ", screen, " ", image.get_size())
		if screen in ["settings", "guide"]:
			game.overlay.close()
	game.sound.music("off")
	game.sound.set_levels(0, 0)
	await create_timer(0.25).timeout
	game.queue_free()
	await process_frame
	await process_frame
	quit()
