extends SceneTree

func _initialize() -> void:
	var main = load("res://scenes/day1_art.tscn").instantiate()
	root.add_child(main)
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--node="):
			main.story.current_node_id = arg.trim_prefix("--node=")
			main._render_node()
		if arg == "--clean":
			main.get_node("UI").hide()
			main.dialogue.hide()
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	print("viewport ", frame.get_size(), " dialogue ", main.dialogue.get_rect())
	var err := frame.save_png(OS.get_cmdline_user_args()[-1])
	quit(err)

