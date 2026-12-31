extends SceneTree
var main
var fails := 0
func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: fails += 1
func settle():
	for i in 4: await process_frame
func _initialize():
	main = load("res://scenes/day1_art.tscn").instantiate()
	root.add_child(main)
	await settle()
	SaveManager.save_path = "user://ui_regression_only.json"
	check(main.story.current_node_id == "pro_1", "normal launch includes prologue")
	var rel: Button = main.get_node("UI/Relations")
	rel.button_pressed = true
	await settle()
	check(main.view.relation_panel.visible and main.view.relation_table.text.contains("信任"), "relationship opens separate table")
	check(main.view.relation_panel.get_rect().end.x < 456, "relationship table left of portrait")
	check(main.view.info.size.x <= main.view.info.get_parent().size.x, "HUD within reserved width")
	var key := InputEventKey.new()
	key.keycode = KEY_TAB
	key.pressed = true
	main._input(key)
	check(not main.dialogue.visible and not main.view.relation_panel.visible, "Tab hides all overlays")
	main._input(key)
	check(main.dialogue.visible and main.view.relation_panel.visible, "Tab restores overlays")
	rel.button_pressed = false
	main.story.current_node_id = "ivan_order"
	main._render_node()
	await settle()
	main.dialogue.options_box.get_child(0).pressed.emit()
	await settle()
	var b: Button = main.bar.ingredient_buttons["cola"]
	b.pressed.emit()
	b.pressed.emit()
	check(main.bar.selected.is_empty() and not b.disabled, "same ingredient can deselect")
	b.pressed.emit()
	main.bar.clear_button.pressed.emit()
	check(main.bar.selected.is_empty() and main.bar.additive == "none", "clear resets all mixing")
	main.bar.serve_button.pressed.emit()
	check(main.bar.visible, "invalid drink does not advance")
	for id in ["cola","milk"]:main.bar.ingredient_buttons[id].pressed.emit()
	main.bar.serve_button.pressed.emit()
	await settle()
	check(not main.bar.visible and main.story.current_node_id == "ivan_ok", "valid drink advances exactly once")
	var cash: int = main.story.cash
	main.bar.serve_button.pressed.emit()
	check(main.story.cash == cash, "hidden serve ignores duplicate")
	main._on_save()
	main._on_restart()
	main._on_load()
	check(main.story.current_node_id == "ivan_ok" and main.story.cash == cash, "save/load restore exact node and cash")
	main.story.load_day("res://story/day03.json")
	main.story.current_node_id = "d03_day_end"
	main.story.flags["unlock_upgrades"] = true
	main.story.flags["unlock_additives"] = true
	main.story.flags["cole_partner"] = true
	main.story.flags["knows_mateo_valve"] = true
	main.story.cash = 500
	main._render_node()
	await settle()
	main._on_option({"action":"open_stash"})
	await settle()
	check(main.stash_panel.visible and main.stash_panel.list_box.get_child_count()>1, "known intel visible without held item")
	main.stash_panel.close_button.pressed.emit()
	await settle()
	check(not main.stash_panel.visible, "stash close restores report")
	main._on_option({"action":"open_upgrades"})
	await settle()
	check(main.upgrades.visible and main.upgrades.list_box.get_child_count()>1, "upgrade panel opens")
	main.upgrades.close_button.pressed.emit()
	main.get_node("UI/Restart").pressed.emit()
	await settle()
	check(main.confirm_reset.visible and main.story.current_node_id == "d03_day_end", "restart asks before discarding")
	main.confirm_reset.hide()
	print("RESULT ",fails," failures")
	quit(1 if fails else 0)
