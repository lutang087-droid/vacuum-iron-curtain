extends SceneTree

# Exercise the story graph, the actual closing menu, and persistence together.
var main
var s: StoryManager
var failures := 0
const D4 := "res://story/day04.json"


func check(ok: bool, label: String) -> void:
	if not ok:
		print("FAIL ", label, " at ", s.current_node_id)
		failures += 1


func show_node(id: String) -> void:
	s.current_node_id = id
	main._render_node()


func check_coda(expected: String) -> void:
	show_node("d04_coda")
	check(s.current_node_id == "d04_coda_" + expected, "coda " + expected)
	main._on_advance()
	check(s.current_node_id == "d04_camp" and not main.dialogue.advance_button.visible, "terminal")


func sale_timing(late: bool) -> void:
	s.load_story("res://story/day01.json")
	show_node("mira_l3")
	main._on_option(s.get_story_node().options[1])
	main._on_advance()
	main._on_advance()
	check(s.current_node_id == "mira_b_slip" and s.has_flag("mira_box_noticed"), "slip noticed")
	s.load_day("res://story/day02.json")
	show_node("cole_l3")
	var before := s.cash
	main._on_option(s.get_story_node().options[0 if late else 1])
	s.load_day("res://story/day03.json")
	show_node("cole3_second_branch")
	if late:
		check(s.current_node_id == "cole3_second", "second chance")
		main._on_option(s.get_story_node().options[0])
	else:
		check(s.current_node_id != "cole3_second", "no repeated sale")
	check(s.cash == before + (20 if late else 25), "one payment")
	s.load_day(D4)
	show_node("hall_open")
	main._on_advance()
	var intro: String = main.dialogue.body_label.text
	check(intro.contains("国防情报局") and intro.contains("科尔") and intro.contains("中情局"), "departments named")
	main._on_advance()
	main._on_advance()
	check(s.current_node_id == "hall_sold1", "Hall knows of sale")
	main._on_advance()
	check(s.current_node_id == ("hall_sold_late" if late else "hall_sold2"), "Hall respects timing")
	show_node("cole4_branch")
	check(s.current_node_id == "cole4_sold", "one-off informant")


func refusal(partner: bool, mention_hall: bool, correct_drink: bool) -> void:
	s.load_story(D4)
	s.flags.merge({"cole_partner": partner, "cole_fake_cert": partner, "empathy": true}, true)
	s.affection.cole = 40
	s.trust.cole = 60
	show_node("cole4_choice")
	if mention_hall:
		main._on_option(s.get_story_node().options[1])
	var option: Dictionary = s.get_story_node().options.back()
	var delta := -20 if partner else -10
	check(s.preview_of(option).contains(str(delta)), "refusal preview")
	main._on_option(option)
	main._render_node()
	main._on_save()
	main._on_load()
	check(s.get_affection("cole") == 40 + delta and s.get_trust("cole") == (40 if partner else 60), "penalty exactly once")
	main._on_advance()
	main._on_served("whiskey_tonic" if correct_drink else "cola_milk", "none")
	main._on_advance()
	check(s.current_node_id == "cole4_walk" and not s.has_flag("cole_bugs"), "no promise after refusal")
	check(not s.can_plant_bug(s.get_story_node("b1_4_order")), "no devices")
	check(s.resolve_d4_call_kgb_hotline().ok and not s.has_flag("kgb_hotline_evidence"), "report without evidence")
	check_coda("call")


func closing_balance(report: bool, gap: int) -> void:
	s.load_story("res://story/day03.json")
	s.cash = 48 - gap
	s.flags.merge({"cole_partner":true, "knows_mateo_valve":true, "item_valve":true, "unlock_additives":true}, true)
	show_node("d03_day_end")
	check(s.cash == -gap and s.has_flag("in_debt"), "initial shortfall")
	var income := 45 if report else 18
	if report:
		check(s.report_stash_intel("item_valve").ok, "report supplier")
	else:
		check(s.sell_stash_item("item_valve").ok, "sell valve")
	main._render_node()
	check(s.cash == income - gap and s.has_flag("in_debt") == (income < gap), "balance before save")
	main._on_save()
	main._on_load()
	check(s.cash == income - gap and s.has_flag("in_debt") == (income < gap), "balance after reload")
	show_node("d03_camp")
	main._on_advance()
	show_node("morozov_debt_branch")
	check(s.current_node_id == ("morozov_debt1" if income < gap else "morozov_solvent"), "next-day audit")
	main._on_advance()
	check(s.has_flag("soviet_monitored") == (income < gap), "monitor only outstanding debt")


func booths(mask: int) -> void:
	# One trit per booth: skip, record or expose. Cover all 81 possible combinations.
	s.load_story(D4)
	s.flags.merge({"cole_bugs":true, "d4_hall_card":true, "soviet_monitored":true}, true)
	var good := 0
	var lost := 0
	var polar := false
	var actions := mask
	for i in range(1, 5):
		s.current_node_id = "b%d_4_order" % i
		var action := actions % 3
		actions = floori(actions / 3.0)
		var mix: Array = s.get_story_node().booth_rules.required_ingredients
		var result := s.resolve_booth(["milk"] if action == 2 else mix, "none", action > 0)
		if action == 1:
			good += 1
			if i == 3:
				polar = true
		elif action == 2:
			lost += 1
			check(result.pay == 0 and s.current_node_id.ends_with("_exposed"), "rejected device")
		s.mark_visited(s.current_node_id)
	check(s.has_flag("d4_bugged_polar") == polar, "polar recording")
	show_node("d04_day_end")
	main._on_save()
	main._on_load()
	check(s.d4_bugs_planted == good and s.d4_exposed_count() == lost and s.d4_unused_bugs() == 4 - good - lost, "device inventory %d" % mask)
	var menu: Array = main._d4_camp_options()
	if good == 0:
		var left := 4 - lost
		check(menu.size() == 1 and menu[0].action == "d4_kgb", "hotline only")
		check(menu[0].text.contains(("%d 枚" % left) if left else "无物证"), "accurate evidence label")
		main._on_option(menu[0])
		check(s.stats.kgb_evidence_count == left and s.has_flag("kgb_hotline_evidence") == (left > 0), "evidence registration")
		check(not s.resolve_d4_call_kgb_hotline().ok, "no double reporting")
		check_coda("evidence" if left else "call")
	else:
		check(menu.size() == 2 and menu[0].text.contains("预警") and menu[1].action == "d4_dia", "both offers visible")
		check(not s.resolve_d4_call_kgb_hotline().ok, "recordings exclude hotline")
		var before := s.cash
		main._on_option(menu[0])
		check(s.cash == before + [0,40,85,130,170][good] and s.has_flag("soviet_audit_alert"), "immediate payout and alert")
		check(s.flags.d4_receipt.contains("今晚到账") and s.flags.d4_receipt.contains("异常"), "receipt matches warning")
		check(not s.resolve_d4_submit_cia().ok and main._d4_camp_options().is_empty(), "no double payment")
		check_coda("cole")
		main._on_load()
		main._on_option(menu[1])
		check(s.cash == maxi(0, before) and s.smuggling_owner == "dia" and not s.has_flag("soviet_monitored"), "Hall alternative")
		check(s.smuggling_daily_cut == [0,12,16,20,24][good], "daily cut")
		check_coda("hall")


func no_delivery() -> void:
	for ending in ["quiet", "keep", "empty"]:
		s.load_story(D4)
		main.d4_leave_warned = false
		s.flags["cole_bugs"] = ending != "quiet"
		s.flags["used_polymer_job"] = true
		s.d4_bugs_planted = 1 if ending == "keep" else 0
		show_node("d04_day_end")
		main._on_advance()
		if ending != "quiet":
			check(s.current_node_id == "d04_day_end" and main.d4_leave_warned, "confirm non-delivery")
			main._on_advance()
		check(s.current_node_id == "d04_coda_" + ending, "radio skip keeps coda " + ending)
		check(s.has_flag("cole_flaked_d4") == (ending == "empty"), "only empty promise incurs penalty")


func legacy_save() -> void:
	s.load_story(D4)
	s.current_node_id = "d04_day_end"
	s.flags = {"cole_bugs": true, "d4_bug_exposed": true, "sold_mira_to_cole": true}
	s.visited = {"b1_4_exposed":true, "b4_4_exposed":true, "cole3_second":true, "cole3_reveal3":true}
	main._on_save()
	main._on_load()
	check(s.d4_unused_bugs() == 2 and s.has_flag("mira_sold_late") and s.has_flag("cole_cert_offered"), "legacy visit history")


func _initialize() -> void:
	main = load("res://scenes/day1_art.tscn").instantiate()
	root.add_child(main)
	await process_frame
	s = main.story
	SaveManager.save_path = "user://cole_regression_only.json"
	for value in [false, true]:
		sale_timing(value)
		for mention in [false, true]:
			for correct in [false, true]:
				refusal(value, mention, correct)
	for gap in [20, 45, 46]:
		closing_balance(true, gap)
	for gap in [10, 18, 19]:
		closing_balance(false, gap)
	for mask in 81:
		booths(mask)
		await process_frame
	no_delivery()
	legacy_save()
	print("RESULT ", failures, " failures / 81 booth combinations, 8 refusals, 6 balances, both sales and legacy save")
	quit(1 if failures else 0)
