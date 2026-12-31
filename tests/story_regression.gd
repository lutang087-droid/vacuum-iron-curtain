extends SceneTree
var failures := 0
func check(ok: bool, label: String):
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
func _initialize():
	var d := BarData.new()
	d.load_all()
	var s := StoryManager.new()
	s.data = d
	s.load_story("res://story/day01.json")
	s.flags["unlock_full_menu"] = false
	s.load_day("res://story/day02.json")
	check(not s.has_flag("unlock_full_menu"), "new day defaults do not overwrite explicit flags")
	s.flags["unlock_full_menu"] = true
	s.load_day("res://story/day03.json")
	check(s.has_flag("unlock_full_menu"), "unlocked menu persists")
	s.flags["cole_partner"] = true
	check(s.stash_intel_blocker("item_valve") != "", "unknown supplier cannot report")
	s.flags["knows_mateo_valve"] = true
	check(s.stash_intel_blocker("item_valve") == "", "known supplier can report without inventory")
	s.load_day("res://story/day04.json")
	s.flags["cole_bugs"] = true
	s.d4_bugs_planted = 1
	check(not s.resolve_d4_submit_dia().ok, "DIA contact gate")
	s.flags["d4_hall_card"] = true
	check(s.resolve_d4_submit_dia().ok and s.smuggling_owner == "dia", "DIA resolved once")
	check(not s.resolve_d4_submit_dia().ok, "repeat submission refused")
	s.reset()
	s.flags["cole_bugs"] = true
	var before := s.get_trust("cole")
	s.on_leave_day()
	s.on_leave_day()
	check(s.get_trust("cole") == before - 20 and s.has_flag("cole_flaked_d4"), "no-action penalty once")
	for i in range(2,5):
		s.load_day("res://story/day%02d.json" % i)
		var node_id = "d%02d_day_end" % i
		check(not s.get_story_node(node_id).get("skip_next","").is_empty(), "radio skip day %d" % i)
	s.load_day("res://story/day04.json")
	check(s.get_story_node("d04_camp").type == "demo_end", "terminal explicit")
	d.free()
	s.free()
	print("RESULT ", failures, " failures")
	quit(1 if failures else 0)
