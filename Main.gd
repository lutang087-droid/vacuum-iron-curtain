extends Control

## 单节点渲染循环：认 line / choice / branch（沿用原工程），加认 service 与 day_end。

@onready var data: BarData = $Data
@onready var story: StoryManager = $StoryManager
@onready var saves: SaveManager = $SaveManager
@onready var dialogue: DialogueBox = $DialogueBox
@onready var bar: BarCounter = $BarPanel
@onready var upgrades: UpgradePanel = $UpgradePanel
@onready var stash_panel: StashPanel = $StashPanel
@onready var status_label: Label = $UI/Status

@onready var view := $Background/BarView
@export var ivan_preview := false

var notice := ""
var d4_leave_warned := false
var audio_desk := preload("res://AudioDesk.gd").new()

func _ready() -> void:
	ivan_preview = ivan_preview or "--ivan-preview" in OS.get_cmdline_user_args()
	view.dress(self)
	add_child(audio_desk)
	audio_desk.setup(self)
	if ivan_preview:
		SaveManager.save_path = "user://bar_scene_preview.json"
	data.load_all()
	story.data = data
	bar.data = data
	upgrades.data = data
	stash_panel.data = data
	story.load_story(_story_path())
	dialogue.advance_requested.connect(_on_advance)
	dialogue.option_selected.connect(_on_option)
	bar.served.connect(_on_served)
	bar.booth_served.connect(_on_booth_served)
	upgrades.changed.connect(_update_status)
	stash_panel.changed.connect(_update_status)
	upgrades.closed.connect(_render_node)
	stash_panel.closed.connect(_render_node)
	$UI/Save.pressed.connect(_on_save)
	$UI/Load.pressed.connect(_on_load)
	$UI/Restart.pressed.connect(_on_restart)
	if ivan_preview and story.day == 1:
		story.current_node_id = "ivan_l1"
	_render_node()

## 默认读 day01；命令行可覆盖：godot -- ... --story=res://story/day02.json
func _story_path() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--story="):
			return arg.trim_prefix("--story=")
	return "res://story/day01.json"

func _render_node() -> void:
	var node := story.get_story_node()
	if node.is_empty():
		return
	var hops := 0
	while node.has("branch") and hops < 8:
		story.current_node_id = story.resolve_branch(node)
		node = story.get_story_node()
		if node.is_empty():
			return
		hops += 1
	view.stage(story.current_node_id)
	# Restoring a save or refreshing a panel must not apply a fine twice.
	if not story.visited.has(story.current_node_id):
		story.enter_node(node)
		story.mark_visited(story.current_node_id)

	var node_type := str(node.get("type", "line"))
	var speaker := data.cast_name(str(node.get("speaker", "旁白")))
	var text := str(node.get("text", ""))
	var emotion := ""
	var options: Array = []
	if node.has("place"):
		text = "【%s】\n%s" % [str(node["place"]), text]
	match node_type:
		"demo_end":
			options = []
		"service":
			speaker = str(node.get("booth_title", data.cast_name(str(node.get("customer", "")))))
			text = str(node.get("order_text", ""))
			emotion = str(node.get("mood", ""))
			options = [{"text": "开始调酒", "action": "open_bar"}]
		"day_end":
			story.settle_day()
			text += "\n\n" + _day_summary()
			var upgrades_unlocked := story.has_flag("unlock_upgrades")
			var stash_count := story.accessible_stash_items().size()
			options = []
			if stash_count > 0:
				options.append({"text": "暗格 / 情报（%d）" % stash_count, "action": "open_stash"})
			if story.day == 4:
				text += "\n\n" + _d4_camp_text()
				options.append_array(_d4_camp_options())
			options.append({
				"text": "成长线", "action": "open_upgrades",
				"disabled": not upgrades_unlocked,
				"note": "" if upgrades_unlocked else "修改权限锁定（需要外部介入授权）",
			})
			options.append({"text": "继续" if node.has("next") else "重新开始", "action": "advance"})
		_:
			emotion = str(node.get("emotion", ""))
			options = _with_preview(story.allowed_options(node.get("options", [])))

	# 情绪标签：empathy 没开就看不到；empathy_plus 再多一层心事。
	if emotion != "" and not story.has_ability("empathy"):
		emotion = ""
	if emotion != "" and story.has_ability("empathy_plus"):
		var deep := str(node.get("mood_deep", node.get("emotion_deep", "")))
		if deep != "":
			emotion += " · " + deep

	var advance_text := "继续" if node.has("next") or node.has("next_story") else "重新开始"
	dialogue.show_line(speaker, text, options, emotion, advance_text)
	audio_desk.present(story.day, story.current_node_id)
	if node_type == "demo_end":
		dialogue.advance_button.visible = false
	_update_status()

func _with_preview(options: Array) -> Array:
	var result: Array = []
	for option in options:
		var item: Dictionary = option.duplicate()
		item["preview"] = story.preview_of(option)
		result.append(item)
	return result

func _on_advance() -> void:
	notice = ""
	var node := story.get_story_node()
	# 试玩结束保持在末节点，避免无提示重开。
	if node.get("type") == "demo_end":
		return
	if story.day == 4 and node.get("type") == "day_end":
		if not story.has_flag("d4_night_resolved") and story.has_flag("cole_bugs") and not d4_leave_warned:
			d4_leave_warned = true
			notice = "再点继续会扣下录音，今晚不分账。" if story.d4_bugs_planted > 0 else "还没录到内容。再点继续会对科尔失约。"
			_render_node()
			return
		story.on_leave_day()
	# 跨天：节点写了 next_story 就加载下一天，保留跨天状态。
	if node.has("next_story"):
		# Day 4 未处置就跨天：先轻提示一次，再按「按兵不动」处理。
		if story.day == 4 and not story.has_flag("d4_night_resolved") and (story.has_flag("cole_bugs") or story.d4_bugs_planted >= 1):
			if not d4_leave_warned:
				d4_leave_warned = true
				notice = "今晚的录音还没处置：再点一次「继续」= 按兵不动。"
				_render_node()
				return
		story.on_leave_day()
		d4_leave_warned = false
		var path := str(node["next_story"])
		if story.load_day(path):
			notice = ""
			_close_panels()
			_render_node()
			return
	if not node.has("next"):
		_on_restart()
		return
	var next_id := str(node["next"])
	# 过载检修的代价：今晚跳过短波电台，直接去 skip_next（没写就照常播）。
	if str(node.get("type", "")) == "day_end" and story.consume_radio_skip():
		next_id = str(node.get("skip_next", next_id))
	story.current_node_id = next_id
	_render_node()

func _on_option(option: Dictionary) -> void:
	match str(option.get("action", "")):
		"open_bar":
			_open_bar()
		"open_upgrades":
			upgrades.open_with(story)
		"open_stash":
			stash_panel.open_with(story)
		"d4_cia":
			var r := story.resolve_d4_submit_cia()
			notice = str(r.get("receipt", r.get("reason", "")))
			_render_node()
		"d4_dia":
			var r2 := story.resolve_d4_submit_dia()
			notice = str(r2.get("receipt", r2.get("reason", "")))
			_render_node()
		"d4_kgb":
			var r3 := story.resolve_d4_call_kgb_hotline()
			notice = str(r3.get("receipt", r3.get("reason", "")))
			_render_node()
		"advance":
			_on_advance()
		_:
			notice = ""
			story.choose(option)
			_render_node()

func _open_bar() -> void:
	var node := story.get_story_node()
	# 卡座要等第 3 日凯斯勒交接（unlock_booths）之后才能开。
	if story.is_booth_node(node) and not story.has_flag("unlock_booths"):
		notice = "卡座还没交接，呼叫板是黑的。"
		_render_node()
		return
	var customer := str(node.get("customer", ""))
	var intel := ""
	if story.has_ability("intel"):
		intel = "%s｜阵营：%s｜信任 %d" % [
			data.cast_intel(customer), data.cast_faction(customer), story.get_trust(customer)
		]
	var tip := {}
	var additives_unlocked := story.has_flag("unlock_additives")
	if additives_unlocked and story.has_ability("poly_lv1"):
		tip = story.additive_tip()
	var booth := story.is_booth_node(node)
	var booth_note := ""
	if booth:
		var rules: Dictionary = node.get("booth_rules", {})
		var bits: Array = []
		var req: Array = rules.get("required_ingredients", [])
		if not req.is_empty():
			bits.append("需含 " + "/".join(req.map(func(x): return data.ingredient_name(str(x)))))
		var forbid: Array = rules.get("forbidden_ingredients", [])
		if not forbid.is_empty():
			bits.append("禁用 " + "/".join(forbid.map(func(x): return data.ingredient_name(str(x)))))
		var forbid_add: Array = rules.get("forbidden_additives", [])
		if not forbid_add.is_empty():
			bits.append("加料禁用 " + "/".join(forbid_add.map(func(x): return data.additive_short(str(x)))))
		var pref_add: Array = rules.get("preferred_additives", [])
		if not pref_add.is_empty():
			bits.append("加料推荐 " + "/".join(pref_add.map(func(x): return data.additive_short(str(x)))))
		booth_note = "　".join(bits)
	var bug_available := booth and story.can_plant_bug(node)
	bar.open_for(node, story.has_ability("empathy"), intel, story.currency, tip, additives_unlocked, story.flags, booth, booth_note, bug_available)

func _on_served(recipe_id: String, additive_id: String) -> void:
	if story.get_story_node().get("type") != "service" or story.is_booth_node():
		return
	var result := story.resolve_service(recipe_id, additive_id)
	var extra := ""
	if str(result["additive"]) != "none":
		extra = " + " + data.additive_short(str(result["additive"]))
	if result["upsold"]:
		extra += "（强行推销）"
	notice = "上酒：%s%s %s　收入 %+d %s" % [
		data.recipe_name(recipe_id),
		extra,
		"✓" if result["ok"] else "✗",
		int(result["pay"]),
		story.currency,
	]
	if int(result["cost"]) > 0:
		notice += "　加料成本 -%d %s" % [int(result["cost"]), story.currency]
	_render_node()

	view.pour(recipe_id)

func _on_booth_served(ingredients: Array, additive_id: String, plant_bug: bool) -> void:
	if story.get_story_node().get("type") != "service" or not story.is_booth_node():
		return
	var result := story.resolve_booth(ingredients, additive_id, plant_bug)
	var labels := {"full": "满单", "safe": "安全过关", "refuse": "被拒"}
	notice = "卡座：%s　收入 %+d %s" % [
		labels.get(str(result["outcome"]), str(result["outcome"])),
		int(result["pay"]),
		story.currency,
	]
	if int(result["cost"]) > 0:
		notice += "　加料成本 -%d %s" % [int(result["cost"]), story.currency]
	if str(result.get("bug_result", "")) == "planted":
		notice += "　拾音片已粘上"
	elif str(result.get("bug_result", "")) == "exposed":
		notice += "　拾音片被客人扣下"
	_render_node()

func _on_save() -> void:
	notice = "存档成功" if saves.save_progress(story) else "存档失败"
	_update_status()

func _on_load() -> void:
	if not saves.load_progress(story):
		notice = "没有可读取的存档"
		_update_status()
		return
	view.reset_glass()
	d4_leave_warned = false
	notice = "读档成功"
	audio_desk.active = ""
	_close_panels()
	_render_node()

func _on_restart() -> void:
	audio_desk.active = ""
	view.reset_glass()
	story.load_story(_story_path())
	if ivan_preview and story.day == 1:
		story.current_node_id = "ivan_l1"
	notice = ""
	d4_leave_warned = false
	_close_panels()
	_render_node()

func _close_panels() -> void:
	audio_desk.control.button_pressed = false
	bar.visible = false
	upgrades.visible = false
	stash_panel.visible = false

func _d4_camp_text() -> String:
	if story.has_flag("d4_night_resolved"):
		return "【今晚情报与通道处置】" + str(story.flags.get("d4_receipt", "今晚的处置已完成。"))
	if not story.has_flag("cole_bugs"):
		return "【科尔的委托】已拒绝，未收拾音片。可向一局举报，也可直接收店。"
	var tally := "【拾音片】录成 %d 桌，客人扣下 %d 枚，未用 %d 枚。" % [
		story.d4_bugs_planted, story.d4_exposed_count(), story.d4_unused_bugs()]
	return tally + ("直接继续将扣下录音。" if story.d4_bugs_planted > 0 else "不举报就收店，算对科尔失约。")

func _d4_camp_options() -> Array:
	if story.has_flag("d4_night_resolved"):
		return []
	var bugs := clampi(story.d4_bugs_planted, 0, StoryManager.D4_BUG_COUNT)
	var list: Array = []
	if story.d4_can_submit():
		var payout: int = StoryManager.CIA_BUG_ONETIME_PAYOUTS[bugs]
		var cut: int = StoryManager.SMUGGLING_DAILY_CUTS[bugs]
		var risk := " · 触发一局预警" if story.has_flag("soviet_monitored") else ""
		list.append({
			"text": "将录音交回科尔（今晚 +%d 元 · 明日起 +%d 元/天%s）" % [payout, cut, risk],
			"action": "d4_cia",
		})
		var dia_text := ""
		if story.has_flag("soviet_monitored") or story.has_flag("in_debt"):
			dia_text = "将录音转交霍尔（纳入军口 · 平账摘监控 · 分账 +%d 元/天 · 与科尔决裂）" % cut
		else:
			dia_text = "将录音转交霍尔（纳入军口 · 保住分账 +%d 元/天 · 与科尔决裂）" % cut
		if story.has_flag("d4_hall_card"):
			list.append({"text": dia_text, "action": "d4_dia"})
	elif bugs == 0:
		var hot := "拨打保卫局一局热线（口头举报科尔 · 无物证）"
		if story.d4_unused_bugs() > 0:
			hot = "拨打保卫局一局热线（举报科尔并上交 %d 枚未用拾音片）" % story.d4_unused_bugs()
		list.append({"text": hot, "action": "d4_kgb"})
	return list

func _day_summary() -> String:
	var lines: Array = []
	lines.append("第 %d 日结束" % story.day)
	lines.append("点单 %d 单　成单 %d 杯　营业额 %d %s" % [
		story.day_served, story.day_ok, story.day_revenue, story.currency
	])
	var fees := story.day_fees
	if not fees.is_empty():
		var parts: Array = ["维护费 -%d" % int(fees.get("maintenance", 0))]
		if int(fees.get("overload", 0)) > 0:
			parts.append("过载检修费 -%d" % int(fees["overload"]))
		if int(fees.get("bill", 0)) > 0:
			parts.append("账单 -%d" % int(fees["bill"]))
		lines.append("　".join(parts))
	if int(fees.get("smuggling", 0)) > 0:
		var label := "走私通道分账（中情局暗账）" if story.smuggling_owner == "cia" else "防务外包物流补贴（军口实名）"
		lines.append("%s +%d %s" % [label, int(fees["smuggling"]), story.currency])
	lines.append("现金 %d %s" % [story.cash, story.currency])
	lines.append("完整来客数值可点顶部「关系」。")
	if story.has_flag("radio_skipped"):
		lines.append("机体过载，连夜检修中，错过今晚电台播报")
	if story.has_flag("in_debt"):
		lines.append("仍有欠款，打烊前可用暗格收入补足。")
	return "\n".join(lines)

func _update_status() -> void:
	var line1 := "第 %d 日　现金 %d %s" % [story.day, story.cash, story.currency]
	if story.has_flag("checkpoint_debuff"):
		line1 += "　｜　街口盘查（好感获取 -5）"
	if story.has_flag("soviet_monitored"):
		line1 += "　｜　保卫局流水监控中"
	var abilities: Array = data.owned_abilities(story.flags)
	if not abilities.is_empty():
		line1 += "　｜　能力：" + "、".join(abilities)
	if int(story.stats.get("intel_score", 0)) > 0:
		line1 += "　｜　情报分：%d" % int(story.stats.get("intel_score", 0))
	if notice != "":
		line1 += "　｜　" + notice
	var rel: Array = []
	for id in data.cast:
		var a := int(story.get_affection(str(id)))
		var t := int(story.get_trust(str(id)))
		rel.append("%s%s/%s" % [
			data.cast_name(str(id)),
			("%+d" % a) if a != 0 else "0",
			("%+d" % t) if t != 0 else "0",
		])
	var line2 := "关系：" + "　".join(rel)
	status_label.tooltip_text = line1 + "\n" + line2
	status_label.text = status_label.tooltip_text if $UI/Relations.button_pressed else line1
