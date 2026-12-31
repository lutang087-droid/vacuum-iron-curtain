extends SceneTree
var main
var viewport: SubViewport
var out_dir: String
var failures:=0
func check(ok:bool,what:String):
	if not ok:
		print("FAIL ",what)
		failures+=1
	else:
		print("PASS ",what)
func settle():
	for i in 6: await process_frame
func click(b:Control):
	await settle()
	var where:=b.get_global_rect().get_center()
	await RenderingServer.frame_post_draw
	var move:=InputEventMouseMotion.new()
	move.position=where
	move.global_position=where
	move.window_id=root.get_window_id()
	viewport.push_input(move,true)
	await process_frame
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		e.pressed=down
		e.position=where
		e.global_position=where
		e.window_id=root.get_window_id()
		viewport.push_input(e,true)
		await process_frame
	await settle()
func shot(tag:String):
	if not out_dir.is_empty():
		await RenderingServer.frame_post_draw
		viewport.get_texture().get_image().save_png(out_dir.path_join(tag+".png"))
func _initialize():
	if not OS.get_cmdline_user_args().is_empty():
		out_dir=OS.get_cmdline_user_args()[0]
	main=load("res://scenes/day1_art.tscn").instantiate()
	main.ivan_preview = true
	viewport=SubViewport.new()
	viewport.size=Vector2i(1280,720)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	viewport.gui_disable_input=false
	root.add_child(viewport)
	viewport.notify_mouse_entered()
	viewport.add_child(main)
	await create_timer(0.65).timeout
	await settle()
	SaveManager.save_path="user://day1_review_test_slot.json"
	await shot("ivan")
	check(main.story.current_node_id=="ivan_l1","first visitor")
	await click(main.get_node("UI/Relations"))
	check(main.view.relation_panel.visible and main.view.relation_table.text.contains("信任"),"relationship panel")
	await shot("relations")
	await click(main.get_node("UI/Relations"))
	await click(main.view.preview)
	check(main.story.current_node_id=="ivan_l1" and main.view.fill>0, "preview preserves order")
	await create_timer(0.9).timeout
	await shot("preview")
	main.switch_to(1)
	await settle()
	await shot("mira")
	check(main.story.current_node_id=="mira_l1","switch to Mira")
	await click(main.get_node("UI/Save"))
	main.switch_to(2)
	await settle()
	await shot("kessler")
	check(main.story.current_node_id=="kessler_l1","switch to Kessler")
	await click(main.get_node("UI/Load"))
	check(main.story.current_node_id=="mira_l1","read saved visitor")
	await click(main.get_node("UI/Restart"))
	check(main.confirm_reset.visible,"restart confirmation")
	main.confirm_reset.confirmed.emit()
	main.confirm_reset.hide()
	await settle()
	check(main.story.current_node_id=="ivan_l1","restore first visitor")
	var next=main.dialogue.advance_button
	await click(next)
	check(main.story.current_node_id=="ivan_l2","advance by button")
	await click(next)
	check(main.story.current_node_id=="ivan_l3","read sleeve clue")
	await shot("choices")
	check(main.dialogue.position.y>=550,"choices fit lower part of screen")
	var opts=main.dialogue.options_box
	check(opts.get_child_count()==3,"three options visible")
	if opts.get_child_count()==3:
		await click(opts.get_child(2))
		check(main.story.current_node_id=="ivan_order","select order")
		await click(opts.get_child(0))
		check(main.bar.visible,"recipe panel")
		if main.bar.visible:
			await shot("counter")
			await click(main.bar.ingredient_buttons["cola"])
			await click(main.bar.ingredient_buttons["milk"])
			await click(main.bar.serve_button)
			check(main.story.cash==40 and main.story.current_node_id=="ivan_ok","one paid drink")
			check(main.view.fill>0,"glass responds to serving")
			await shot("receipt")
			await click(next)
			await click(next)
			check(main.story.current_node_id=="mira_open" and main.view.guest=="mira","automatic visitor transition")
	for i in range(3):
		var k:=InputEventKey.new()
		k.keycode=KEY_F1+i
		k.pressed=true
		viewport.push_input(k,true)
		await settle()
		check(main.story.current_node_id==["ivan_l1","mira_l1","kessler_l1"][i],"direct key "+str(i+1))
	main.story.current_node_id="mira_ivan_ok2"
	main._render_node()
	check(main.view.guest=="mira","Mira still present while discussing Ivan")
	main.story.current_node_id="day_end"
	main._render_node()
	await settle()
	await shot("report")
	check(main.dialogue.position.y>47 and main.dialogue.get_rect().end.y<=720,"day-end summary on screen")
	for n in 2:
		var toggle:=InputEventKey.new()
		toggle.keycode=KEY_TAB
		toggle.pressed=true
		viewport.push_input(toggle,true)
		await settle()
		check(main.dialogue.visible==(n==1),"toggle clean art")
	print("RESULT ",failures," failures")
	quit(1 if failures else 0)

