extends SceneTree
var failures := 0
func _initialize():
	var v := SubViewport.new()
	v.size = Vector2i(1280,720)
	root.add_child(v)
	var main = load("res://scenes/day1_art.tscn").instantiate()
	v.add_child(main)
	await process_frame
	var nodes_tested := 0
	for f in ["day01","day02","day03","day04"]:
		main.story.load_story("res://story/%s.json" % f)
		main.story.cash = 500
		for id in main.story.story_data.nodes:
			var n: Dictionary = main.story.story_data.nodes[id]
			if n.has("branch"): continue
			main.story.current_node_id = id
			main._render_node()
			await process_frame
			await process_frame
			nodes_tested += 1
			var r: Rect2 = main.dialogue.get_rect()
			if r.position.y < 40 or r.end.y > 721 or r.end.x > 1281:
				print("FAIL layout ", id, " ",r)
				failures += 1
	print("RESULT ",failures," failures / ",nodes_tested," direct node layouts (not reachability)")
	quit(1 if failures else 0)
