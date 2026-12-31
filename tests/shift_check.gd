extends SceneTree

# Smoke-test one continuous run, including day changes and booth service.
var main
var seen := {}
var orders := 0
var errors := 0
var folder := ""


func check(condition: bool, context: String) -> void:
	if not condition:
		print("FAIL ", main.story.current_node_id, " ", context)
		errors += 1


func settle() -> void:
	for i in 3:
		await process_frame


func shot(tag: String) -> void:
	if folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(tag + ".png"))


func serve(node: Dictionary) -> void:
	main.dialogue.options_box.get_child(0).pressed.emit()
	await settle()
	check(main.bar.visible, "order panel")
	var ingredients: Array
	if main.story.is_booth_node(node):
		ingredients = node.booth_rules.required_ingredients
	else:
		var recipe := str(node.recommend.front()) if not node.recommend.is_empty() else "cola_milk"
		ingredients = main.data.recipe(recipe).mix
	for id in ingredients:
		var button: Button = main.bar.ingredient_buttons[id]
		check(not button.disabled, "unavailable " + str(id))
		button.pressed.emit()
	await settle()
	var panel: Control = main.bar.get_node("Center/Panel")
	check(panel.position.y >= 0 and panel.get_rect().end.y <= 720, "panel outside canvas")
	if main.story.current_node_id in ["mateo_order", "b1_4_order"]:
		await shot(main.story.current_node_id)
	main.bar.serve_button.pressed.emit()
	check(not main.bar.visible, "order did not finish")
	orders += 1


func _initialize() -> void:
	if OS.get_cmdline_user_args().size():
		folder = OS.get_cmdline_user_args()[0]
	main = load("res://scenes/day1_art.tscn").instantiate()
	root.add_child(main)
	await settle()
	SaveManager.save_path = "user://shift_check_only.json"
	var story: StoryManager = main.story
	for step in 400:
		await settle()
		var node := story.get_story_node()
		var id := story.current_node_id
		var guest: String = main.view.guest
		if not seen.has(guest):
			seen[guest] = id
			await shot("visit_" + guest)
		var box: Rect2 = main.dialogue.get_rect()
		check(box.position.y >= 47 and box.end.y <= 720 and box.end.x <= 1280, str(box))
		check(main.view.info.size.y <= 130, "oversized header")
		if id == "d04_camp":
			break
		if id == "mateo_l3":
			var before := story.cash
			main._on_save()
			main._on_restart()
			main._on_load()
			check(story.current_node_id == id and story.cash == before, "restore day two")
		if node.get("type") == "service":
			await serve(node)
		elif node.get("type") == "day_end":
			print("Day ", story.day, "   Cash ", story.cash, "   Orders ", orders)
			await shot("close_" + str(story.day))
			main._on_advance()
		elif node.has("options"):
			var button := main.dialogue.options_box.get_child(0) as Button
			check(button != null and not button.disabled, "first choice")
			if not button:
				break
			button.pressed.emit()
		else:
			main.dialogue.advance_button.pressed.emit()
		if story.current_node_id == id and id == "d04_day_end" and main.d4_leave_warned:
			main._on_advance()
			await settle()
		if story.current_node_id == id:
			print("STUCK ", id)
			break
	check(story.current_node_id == "d04_camp", "incomplete run")
	print("Visits ", seen)
	check(seen.size() == 14, "unexpected visitor coverage")
	print("RESULT ", errors, " failures, ", orders, " orders")
	quit(1 if errors else 0)
