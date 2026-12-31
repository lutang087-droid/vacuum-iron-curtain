extends Node
class_name SaveManager

## 测试脚本会把它换成自己的路径，免得往玩家的存档位里写垃圾。
static var save_path := "user://bar_demo_save.json"

func save_progress(story: StoryManager) -> bool:
	var data := {
		"story_path": story.story_path,
		"current_node_id": story.current_node_id,
		"flags": story.flags,
		"affection": story.affection,
		"trust": story.trust,
		"stats": story.stats,
		"visited": story.visited,
		"cash": story.cash,
		"day": story.day,
		"day_revenue": story.day_revenue,
		"day_served": story.day_served,
		"day_ok": story.day_ok,
		"day_fees": story.day_fees,
		"d4_bugs_planted": story.d4_bugs_planted,
		"smuggling_owner": story.smuggling_owner,
		"smuggling_daily_cut": story.smuggling_daily_cut,
	}
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true

func load_progress(story: StoryManager) -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if typeof(data) != TYPE_DICTIONARY:
		return false
	# 跨天存档：先切回存档里的那一天的剧情文件，再覆盖状态。
	var saved_path := str(data.get("story_path", story.story_path))
	if not saved_path.begins_with("res://story/day") or not FileAccess.file_exists(saved_path):
		return false
	var saved_story = JSON.parse_string(FileAccess.get_file_as_string(saved_path))
	if typeof(saved_story) != TYPE_DICTIONARY or not saved_story.get("nodes", {}).has(str(data.get("current_node_id", ""))):
		return false
	for key in ["flags", "affection", "trust", "stats", "visited", "day_fees"]:
		if typeof(data.get(key, {})) != TYPE_DICTIONARY:
			return false
	if saved_path != story.story_path:
		if not story.load_day(saved_path):
			return false
	story.current_node_id = str(data.get("current_node_id", story.start_node_id))
	story.flags = _clean(data.get("flags", {}))
	story.affection = _ints(data.get("affection", {}))
	story.trust = _ints(data.get("trust", {}))
	story.stats = _ints(data.get("stats", {}))
	story.visited = data.get("visited", {})
	story.day = int(data.get("day", story.day))
	story.cash = int(data.get("cash", story.cash))
	story.day_revenue = int(data.get("day_revenue", 0))
	story.day_served = int(data.get("day_served", 0))
	story.day_ok = int(data.get("day_ok", 0))
	story.day_fees = _ints(data.get("day_fees", {}))
	story.d4_bugs_planted = int(data.get("d4_bugs_planted", 0))
	story.smuggling_owner = str(data.get("smuggling_owner", "none"))
	story.smuggling_daily_cut = int(data.get("smuggling_daily_cut", 0))
	_restore_story_context(story)
	return true

## 旧存档只有是否暴露、是否卖过消息。借已走过的对白还原，不补扣旧存档的关系值。
func _restore_story_context(story: StoryManager) -> void:
	if story.has_flag("sold_mira_to_cole") and story.visited.has("cole3_second"):
		story.flags["mira_sold_late"] = true
	if story.visited.has("cole3_reveal3"):
		story.flags["cole_cert_offered"] = true
	if story.has_flag("d4_bug_exposed") and not story.stats.has("d4_exposed"):
		var exposed := 0
		for i in range(1, StoryManager.D4_BUG_COUNT + 1):
			if story.visited.has("b%d_4_exposed" % i):
				exposed += 1
		story.stats["d4_exposed"] = maxi(1, exposed)
	# 刚跨进第四夜的旧档也可能带着补款前的标记。已发生的审定不追溯改写。
	if story.day == 4 and not story.visited.has("morozov_debt1") and not story.visited.has("morozov_solvent"):
		story.flags["in_debt"] = story.cash < 0

## JSON 读回来整数是浮点，还原成整数，免得旗标比较时 1.0 != 1。
func _clean(source: Dictionary) -> Dictionary:
	var result := {}
	for key in source:
		var value = source[key]
		if typeof(value) == TYPE_FLOAT and is_equal_approx(value, round(value)):
			value = int(round(value))
		result[str(key)] = value
	return result

func _ints(source: Dictionary) -> Dictionary:
	var result := {}
	for key in source:
		result[str(key)] = int(source[key])
	return result
