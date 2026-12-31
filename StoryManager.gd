extends Node
class_name StoryManager

## 节点图引擎：line / choice / branch / requires / allowed_options 沿用原工程写法。
## 去掉：trade 交易块、_resolve_offer、inventory。
## 新增：service（点单调酒）、day_end（打烊结算）、affection / trust / stats、升级购买。
## 数值刻度：好感 / 信任为 100 分制，最小步长 5。

var data: BarData
var story_data: Dictionary = {}
var story_path := ""
var current_node_id := ""
var start_node_id := ""
var flags: Dictionary = {}
var affection: Dictionary = {}
var trust: Dictionary = {}
var visited: Dictionary = {}
var stats: Dictionary = {}
var cash: int = 0:
	set(value):
		cash = value
		# 收店后仍可出货或上报。按最终余额判定欠款，不能重收当日费用。
		# 营业期间保留昨夜的结论，已接入的监控由独立的剧情事件解除。
		if int(flags.get("settled_day", 0)) == day:
			flags["in_debt"] = cash < 0
var initial_cash: int = 0
var currency := "元"
var day: int = 1
var day_revenue: int = 0
var day_served: int = 0
var day_ok: int = 0
var day_fees: Dictionary = {}
## Day 4 起：卡座拾音片 / 走私通道归属与每日分账（存档持久字段）。
const SMUGGLING_DAILY_CUTS: Array[int] = [0, 12, 16, 20, 24]
const CIA_BUG_ONETIME_PAYOUTS: Array[int] = [0, 40, 85, 130, 170]
const D4_BUG_COUNT := 4
var d4_bugs_planted: int = 0
var smuggling_owner: String = "none"
var smuggling_daily_cut: int = 0

func load_story(path: String) -> bool:
	if not FileAccess.file_exists(path):
		push_error("剧情文件不存在：" + path)
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("剧情 JSON 格式无效")
		return false
	story_data = parsed
	story_path = path
	start_node_id = str(story_data.get("start", ""))
	current_node_id = start_node_id
	initial_cash = int(story_data.get("cash", 0))
	currency = str(story_data.get("currency", "元"))
	reset()
	return true

func reset() -> void:
	current_node_id = start_node_id
	flags = story_data.get("flags", {}).duplicate(true)
	visited = {}
	affection = {}
	trust = {}
	var cast := _cast()
	for id in cast:
		affection[id] = int(cast[id].get("affection", 0))
		trust[id] = int(cast[id].get("trust", 0))
	stats = {}
	var defaults: Dictionary = story_data.get("stats", {})
	for key in defaults:
		stats[str(key)] = int(defaults[key])
	cash = initial_cash
	d4_bugs_planted = 0
	smuggling_owner = "none"
	smuggling_daily_cut = 0
	begin_day(int(story_data.get("day", 1)))

## 跨天：换剧情文件但保留跨天状态（旗标 / 好感 / 信任 / 现金 / stats），
## 只重置当日计数；新文件头部写在 flags 里的初始旗标会合并进现有旗标。
## 现金不重置——Day 02 的现金来自 Day 01 的结余。
func load_day(path: String) -> bool:
	if not FileAccess.file_exists(path):
		push_error("剧情文件不存在：" + path)
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("剧情 JSON 格式无效：" + path)
		return false
	story_data = parsed
	story_path = path
	start_node_id = str(story_data.get("start", ""))
	current_node_id = start_node_id
	currency = str(story_data.get("currency", currency))
	var day_flags: Dictionary = story_data.get("flags", {})
	for key in day_flags:
		if not flags.has(str(key)):
			flags[str(key)] = day_flags[key]
	begin_day(int(story_data.get("day", day + 1)))
	return true

## 进入新的一天：当日临时旗标归位、当日统计清零。
## used_polymer_job 重置为 false（不是删除），这样 requires 写 false 也能判定。
func begin_day(new_day: int) -> void:
	day = new_day
	flags["used_polymer_job"] = false
	flags.erase("radio_skipped")
	flags.erase("settled_day")
	day_revenue = 0
	day_served = 0
	day_ok = 0
	day_fees = {}

func _cast() -> Dictionary:
	return data.cast if data != null else {}

func _name(id: String) -> String:
	return data.cast_name(id) if data != null else id

func get_story_node(node_id: String = "") -> Dictionary:
	var key := node_id if node_id != "" else current_node_id
	return story_data.get("nodes", {}).get(key, {})

func mark_visited(node_id: String) -> void:
	visited[node_id] = true

## Main 在首次进入节点时调用，重绘与读档不重复扣款或改变关系。
func enter_node(node: Dictionary) -> void:
	apply_effects(node)

# ---------- 条件 ----------

## 条件写法：
##   "某旗标": true           旗标必须等于该值（原工程写法）
##   "trust_ivan": 30         信任 ≥ 30
##   "affection_ivan": 20     好感 ≥ 20
##   "cash": 40               现金 ≥ 40
##   "any_trust": 90          任意一位顾客信任 ≥ 90
##   "any_flag": ["a", "b"]   持有其中任意一个旗标
func meets_requires(requires: Dictionary) -> bool:
	for raw_key in requires:
		var key := str(raw_key)
		var want = requires[key]
		if key == "cash":
			if cash < int(want):
				return false
		elif key == "any_trust":
			if _max_trust() < int(want):
				return false
		elif key == "any_flag":
			if not _any_flag(want):
				return false
		elif key.begins_with("trust_"):
			if get_trust(key.trim_prefix("trust_")) < int(want):
				return false
		elif key.begins_with("affection_"):
			if get_affection(key.trim_prefix("affection_")) < int(want):
				return false
		else:
			# 缺省视为 false：requires 里写 false 时，未持有该旗标也算满足。
			if not _same_value(flags.get(key, false), want):
				return false
	return true

func _max_trust() -> int:
	var best := 0
	for id in trust:
		best = maxi(best, int(trust[id]))
	return best

func _any_flag(want) -> bool:
	if typeof(want) != TYPE_ARRAY:
		return has_flag(str(want))
	for raw in want:
		if has_flag(str(raw)):
			return true
	return false

## JSON 存取会把整数变成浮点，比较前统一一下类型。
func _same_value(a, b) -> bool:
	if typeof(a) == TYPE_BOOL or typeof(b) == TYPE_BOOL:
		return typeof(a) == typeof(b) and a == b
	var a_num := typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT
	var b_num := typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT
	if a_num and b_num:
		return is_equal_approx(float(a), float(b))
	return str(a) == str(b)

func has_flag(key: String) -> bool:
	return flags.has(key) and _same_value(flags[key], true)

## 能力 = 一个旗标，不另起系统。
func has_ability(id: String) -> bool:
	return has_flag(id)

func option_allowed(option: Dictionary) -> bool:
	return meets_requires(option.get("requires", {}))

func allowed_options(options: Array) -> Array:
	var result: Array = []
	for option in options:
		if typeof(option) == TYPE_DICTIONARY and option_allowed(option):
			result.append(option)
	return result

## 条件跳转节点：按顺序取第一个 requires 全部满足的分支。
func resolve_branch(node: Dictionary) -> String:
	for entry in node.get("branch", []):
		if option_allowed(entry):
			return str(entry.get("next", current_node_id))
	return str(node.get("next", current_node_id))

func requires_text(requires: Dictionary) -> String:
	var parts: Array = []
	for raw_key in requires:
		var key := str(raw_key)
		var want = requires[key]
		if key == "cash":
			parts.append("现金 ≥ %d（当前 %d）" % [int(want), cash])
		elif key == "any_trust":
			parts.append("任意角色信任 ≥ %d（当前最高 %d）" % [int(want), _max_trust()])
		elif key == "any_flag":
			var names: Array = []
			if typeof(want) == TYPE_ARRAY:
				for raw in want:
					names.append(str(raw))
			else:
				names.append(str(want))
			parts.append("持有其一：" + " / ".join(names))
		elif key.begins_with("trust_"):
			var id := key.trim_prefix("trust_")
			parts.append("%s信任 ≥ %d（当前 %d）" % [_name(id), int(want), get_trust(id)])
		elif key.begins_with("affection_"):
			var id2 := key.trim_prefix("affection_")
			parts.append("%s好感 ≥ %d（当前 %d）" % [_name(id2), int(want), get_affection(id2)])
		else:
			parts.append("%s = %s" % [key, str(requires[key])])
	return "、".join(parts)

# ---------- 选项 ----------

func choose(option: Dictionary) -> void:
	apply_effects(option)
	current_node_id = str(option.get("next", current_node_id))

func apply_effects(option: Dictionary) -> void:
	var set_flags: Dictionary = option.get("set_flags", {})
	_apply_set_flags(set_flags)
	var rel: Dictionary = option.get("relationship", {})
	for raw_id in rel:
		add_affection(str(raw_id), int(rel[raw_id]))
	var tru: Dictionary = option.get("trust", {})
	for raw_id in tru:
		add_trust(str(raw_id), int(tru[raw_id]))
	if option.has("cash"):
		cash += int(option["cash"])

## empathy 能力：把选项的好感/信任/现金增量拼成一行小字。没能力就返回空串。
func preview_of(option: Dictionary) -> String:
	if not has_ability("empathy"):
		return ""
	# 拒绝委托时，关系变化取决于下一处分支选中的对白。
	if option.get("preview_branch", false):
		var fork := get_story_node(str(option["next"]))
		option = get_story_node(resolve_branch(fork))
	var rel: Dictionary = option.get("relationship", {})
	var tru: Dictionary = option.get("trust", {})
	var ids: Array = []
	for raw_id in rel:
		if not ids.has(raw_id):
			ids.append(raw_id)
	for raw_id in tru:
		if not ids.has(raw_id):
			ids.append(raw_id)
	var with_name := ids.size() > 1
	var parts: Array = []
	for raw_id in ids:
		var prefix := "%s " % _name(str(raw_id)) if with_name else ""
		if rel.has(raw_id):
			var shown := int(rel[raw_id])
			if shown > 0 and has_flag("checkpoint_debuff"):
				shown = maxi(0, shown - 5)
			parts.append("%s好感 %+d" % [prefix, shown])
		if tru.has(raw_id):
			parts.append("%s信任 %+d" % [prefix, int(tru[raw_id])])
	if option.has("cash"):
		parts.append("现金 %+d" % int(option["cash"]))
	return "　".join(parts)

# ---------- 数值 ----------

func add_affection(id: String, amount: int) -> void:
	var actual := amount
	# 跨天全局减益：街口盘查期间，正向好感获取先 -5（最低 0）；负向与信任不受影响。
	if actual > 0 and has_flag("checkpoint_debuff"):
		actual = maxi(0, actual - 5)
	affection[id] = get_affection(id) + actual

func add_trust(id: String, amount: int) -> void:
	trust[id] = get_trust(id) + amount

func get_affection(id: String) -> int:
	return int(affection.get(id, 0))

func get_trust(id: String) -> int:
	return int(trust.get(id, 0))

# ---------- 调酒 ----------

## 上酒判定：recipe_id 在 accept 白名单里就算对。
## 收入：对 → 酒价 + on_ok.tip + 能力小费；错 → 0（comp_lv1 的 bad_pay_ratio 会照收全额酒价）。
## on_ok / on_bad 都没写 affection 与 trust 时套默认值：
##   调对推荐酒 好感 +15 / 信任 +15，调对其他可接受酒 +10 / +10，调错 好感 -15。
## 加料：选了非 none 就先扣成本，再叠加 service 节点的 additive_effects——调错也照常生效。
## 强行推销：service 节点的 upsell 写了某个酒谱 id 时，端那杯额外结算一份效果。
func resolve_service(recipe_id: String, additive_id: String = "none") -> Dictionary:
	var node := get_story_node()
	# Day 01 锁定加料：未解锁时一律按「不加料」结算，不扣钱也不触发效果。
	if not has_flag("unlock_additives"):
		additive_id = "none"
	# 逐条加料的 requires_flag 校验（如原型聚合物需要 unlock_proto_polymer）。
	if additive_id != "" and additive_id != "none" and data != null:
		var need := data.additive_requires(additive_id)
		if need != "" and not has_flag(need):
			additive_id = "none"
	var customer := str(node.get("customer", ""))
	var recipe: Dictionary = data.recipe(recipe_id) if data != null else {}
	var accept: Array = node.get("accept", [])
	var recommend: Array = node.get("recommend", [])
	var ok := accept.has(recipe_id)
	var result: Dictionary = node.get("on_ok" if ok else "on_bad", {})
	var price := int(recipe.get("price", 0))
	var pay := 0
	if ok:
		pay = int(result.get("pay", price)) + int(result.get("tip", 0))
		if data != null:
			pay += data.tip_bonus(flags)
	else:
		var ratio := data.ability_bonus(flags, "bad_pay_ratio") if data != null else 0.0
		pay = int(result.get("pay", int(round(price * ratio))))
	var used_additive := "none"
	var cost := 0
	var effects: Dictionary = node.get("additive_effects", {})
	if additive_id != "" and additive_id != "none":
		cost = data.additive_cost(additive_id) if data != null else 0
		if effects.has(additive_id):
			used_additive = additive_id
	cash += pay - cost
	day_revenue += pay
	day_served += 1
	if ok:
		day_ok += 1
	# on_ok / on_bad 里的数值记在当前顾客头上；两个都没写才套默认。
	var written := result.has("affection") or result.has("trust")
	var base := 15 if recommend.has(recipe_id) else 10
	if result.has("affection"):
		_apply_affection(customer, int(result["affection"]), "bad_penalty_cut_ratio")
	elif not written:
		_apply_affection(customer, base if ok else -15, "bad_penalty_cut_ratio")
	if result.has("trust"):
		add_trust(customer, int(result["trust"]))
	elif not written and ok:
		add_trust(customer, base)
	_apply_set_flags(result.get("set_flags", {}))
	var upsold := false
	var upsell: Dictionary = node.get("upsell", {})
	if upsell.has(recipe_id):
		upsold = true
		if customer != "":
			flags["upsold_" + customer] = true
		_apply_delta(customer, upsell[recipe_id], "bad_penalty_cut_ratio")
	if used_additive != "none":
		if customer != "":
			flags["additive_" + customer] = additive_id
		_apply_delta(customer, effects[additive_id], "additive_penalty_cut_ratio")
	if customer != "":
		flags["served_" + customer] = true
		flags[customer + "_ok"] = ok
		flags[customer + "_bad"] = not ok
	current_node_id = str(result.get("next", current_node_id))
	return {
		"ok": ok, "pay": pay, "cost": cost, "recipe_id": recipe_id,
		"additive": used_additive, "upsold": upsold, "next": current_node_id,
	}

## 一份好感结算：负数按指定的能力字段减免，减免额按 5 取整。
## 例：comp_lv1 的 0.6 让 -15 → -5；comp_lv2 的 0.5 让 -10 → -5、-5 → 0。
func _apply_affection(customer: String, amount: int, cut_key: String) -> void:
	if amount < 0 and data != null:
		var ratio := data.ability_bonus(flags, cut_key)
		if ratio > 0.0:
			var cut := int(round(absf(float(amount)) * ratio / 5.0)) * 5
			amount = mini(0, amount + cut)
	add_affection(customer, amount)

## 一份效果（加料反应 / 强行推销）结算到当前顾客身上；掉好感的部分可被指定的能力字段减免。
func _apply_delta(customer: String, effect: Dictionary, cut_key: String) -> void:
	if effect.has("affection"):
		_apply_affection(customer, int(effect["affection"]), cut_key)
	if effect.has("trust"):
		add_trust(customer, int(effect["trust"]))
	if effect.has("cash"):
		cash += int(effect["cash"])
	_apply_set_flags(effect.get("set_flags", {}))

func _apply_set_flags(source: Dictionary) -> void:
	for key in source:
		flags[str(key)] = source[key]
	# Day 4 起：剧情节点/选项新收进一件暗格黑货（set_flags 把某件货的持有旗标置 true）。
	if day >= 4 and data != null:
		for key in source:
			if source[key] == true and not data.stash_item(str(key)).is_empty():
				flags["d4_plus_black_trade"] = true

## 调酒台的加料推荐：只有 service 节点写了 recommend_additive 才有。
## Main 只在玩家拥有 poly_lv1 时取用。
func additive_tip() -> Dictionary:
	var node := get_story_node()
	var id := str(node.get("recommend_additive", ""))
	if id == "":
		return {}
	var effects: Dictionary = node.get("additive_effects", {})
	return {"id": id, "text": _effect_text(effects.get(id, {}))}

func _effect_text(effect: Dictionary) -> String:
	var parts: Array = []
	if effect.has("trust"):
		parts.append("信任 %+d" % int(effect["trust"]))
	if effect.has("affection"):
		parts.append("好感 %+d" % int(effect["affection"]))
	if effect.has("cash"):
		parts.append("现金 %+d" % int(effect["cash"]))
	return "　".join(parts)

# ---------- 打烊结算 ----------

## 打烊扣三笔：基础维护费（poly_lv1 12 / poly_lv2 18，否则 8）、过载检修费（当日用过聚合物工程能力）、
## 周期账单（每 bill_every_days 天）。现金可以跌到 0 以下，透支写 in_debt。同一天只结一次。
func settle_day() -> Dictionary:
	if int(flags.get("settled_day", 0)) == day:
		return day_fees
	var eco: Dictionary = data.economy() if data != null else {}
	var fees := {
		"maintenance": data.maintenance_fee(flags) if data != null else 0,
		"overload": 0,
		"bill": 0,
	}
	if has_flag("used_polymer_job"):
		fees["overload"] = int(eco.get("overload_fee", 0))
		flags["radio_skipped"] = true
	var every := int(eco.get("bill_every_days", 0))
	if every > 0 and day % every == 0:
		fees["bill"] = int(eco.get("bill_amount", 0))
	# Day 5 起：走私通道每日分账（中情局暗账会触发监控预警）。
	if day >= 5 and smuggling_owner != "none" and smuggling_daily_cut > 0:
		cash += smuggling_daily_cut
		fees["smuggling"] = smuggling_daily_cut
		if smuggling_owner == "cia":
			_check_soviet_monitor_trigger("cia_daily_cut")
	fees["total"] = int(fees["maintenance"]) + int(fees["overload"]) + int(fees["bill"])
	cash -= int(fees["total"])
	flags["in_debt"] = cash < 0
	day_fees = fees
	flags["settled_day"] = day
	return fees

## 今晚是否跳过短波电台（过载检修的代价）。读一次就清掉，免得带到第二天。
func consume_radio_skip() -> bool:
	if not has_flag("radio_skipped"):
		return false
	flags.erase("radio_skipped")
	return true

# ---------- 吧台暗格（只存旗标，不做格子背包） ----------

## 当前持有的暗格货品：货品 id 就是持有旗标名。
func held_stash_items() -> Array:
	var result: Array = []
	if data == null:
		return result
	for item in data.stash_items():
		if has_flag(str(item.get("id", ""))):
			result.append(item)
	return result

## 自动出货的阻塞原因；空串表示可以出货。
func accessible_stash_items() -> Array:
	var result := held_stash_items()
	if data == null:
		return result
	for item in data.stash_items():
		var id := str(item.get("id", ""))
		if item.has("intel_report_price") and not result.has(item) and stash_intel_blocker(id) == "":
			result.append(item)
	return result

func stash_sell_blocker(id: String) -> String:
	var item: Dictionary = data.stash_item(id) if data != null else {}
	if item.is_empty():
		return "没有这件货"
	if not has_flag(id):
		return "暗格里没有这件货"
	var need := str(item.get("auto_sell_requires_flag", ""))
	if need != "" and not has_flag(need):
		return "配货渠道未开放（需要 %s）" % need
	return ""

## 出货：现金 + auto_sell_price，清掉持有旗标，记 shipped_<id>。
func sell_stash_item(id: String) -> Dictionary:
	var blocker := stash_sell_blocker(id)
	if blocker != "":
		return {"ok": false, "reason": blocker, "cash": 0}
	var item: Dictionary = data.stash_item(id)
	var price := int(item.get("auto_sell_price", 0))
	cash += price
	flags.erase(id)
	flags["shipped_" + id] = true
	note_black_trade()
	_check_soviet_monitor_trigger("stash_sell")
	return {"ok": true, "reason": "", "cash": price}

## 聚合物改装的阻塞原因；空串表示可以装。
func stash_poly_blocker(id: String) -> String:
	var item: Dictionary = data.stash_item(id) if data != null else {}
	if item.is_empty():
		return "没有这件货"
	if not has_flag(id):
		return "暗格里没有这件货"
	var effect_flag := str(item.get("poly_effect_flag", ""))
	if effect_flag != "" and has_flag(effect_flag):
		return "已经改装过"
	var need := str(item.get("poly_requires_upgrade", ""))
	if need != "" and not has_flag(need):
		return "需要先拥有聚合物改造"
	return ""

## 改装：清持有旗标，点亮 poly_effect_flag；维护费由 BarData.maintenance_fee 叠加。
func apply_polymer_item(id: String) -> Dictionary:
	var blocker := stash_poly_blocker(id)
	if blocker != "":
		return {"ok": false, "reason": blocker, "feedback": ""}
	var item: Dictionary = data.stash_item(id)
	flags.erase(id)
	flags[str(item.get("poly_effect_flag", ""))] = true
	return {"ok": true, "reason": "", "feedback": str(item.get("poly_feedback", ""))}

## 情报上报：把供货人卖给情报渠道，现金 + intel_report_price，累计 intel_score。
## 只要求渠道旗标、且未上报过；不要求货品还在暗格（信息已经知道）。
func stash_intel_blocker(id: String) -> String:
	var item: Dictionary = data.stash_item(id) if data != null else {}
	if item.is_empty():
		return "没有这件货的情报"
	if id == "item_valve" and not (has_flag("knows_mateo_valve") or has_flag(id) or has_flag("shipped_" + id) or has_flag("bar_valve_installed")):
		return "尚未掌握供货人信息"
	var need := str(item.get("intel_requires_flag", ""))
	if need != "" and not has_flag(need):
		return "还没搭上情报渠道"
	var rep := str(item.get("intel_report_flag", ""))
	if rep != "" and has_flag(rep):
		return "已经上报过"
	return ""

func report_stash_intel(id: String) -> Dictionary:
	var blocker := stash_intel_blocker(id)
	if blocker != "":
		return {"ok": false, "reason": blocker, "cash": 0, "feedback": ""}
	var item: Dictionary = data.stash_item(id)
	var price := int(item.get("intel_report_price", 0))
	var score := int(item.get("intel_report_score", 0))
	cash += price
	if score != 0:
		stats["intel_score"] = int(stats.get("intel_score", 0)) + score
	var rep := str(item.get("intel_report_flag", ""))
	if rep != "":
		flags[rep] = true
	# 保留既有存档名，表示已把技师的身份交给科尔。
	if rep == "reported_mateo" or id == "item_valve":
		flags["broke_vow"] = true
	note_black_trade()
	_check_soviet_monitor_trigger("intel_report")
	return {"ok": true, "reason": "", "cash": price, "feedback": str(item.get("intel_report_feedback", ""))}

# ---------- 卡座（mode: booth，自由特调） ----------

## 当前节点是否是卡座单。卡座允许 1–3 种原料自由调配，不受 17 条酒谱限制。
func is_booth_node(node: Dictionary = {}) -> bool:
	var n: Dictionary = node if not node.is_empty() else get_story_node()
	return str(n.get("mode", "")) == "booth"

func d4_exposed_count() -> int:
	return int(stats.get("d4_exposed", 0))

func d4_unused_bugs() -> int:
	if not has_flag("cole_bugs"):
		return 0
	return maxi(0, D4_BUG_COUNT - d4_bugs_planted - d4_exposed_count())

func can_plant_bug(node: Dictionary) -> bool:
	return bool(node.get("allow_bug_plant", false)) and d4_unused_bugs() > 0

## 卡座判定的纯函数：只认「必含 / 禁忌」，不管 mix 是否命中固定酒谱，也不限制料数。
## 拒付只有四种：空杯、缺必含、含禁忌原料、含禁忌加料。
## full = 2 料及以上，或命中 preferred_additives；否则 safe。
## plant_bug 只影响返回的 bug_result（planted / exposed），不动状态；计数与旗标在 resolve_booth 落。
func evaluate_booth_drink(mix: Array, additive: String, node: Dictionary, plant_bug: bool = false) -> Dictionary:
	var rules: Dictionary = node.get("booth_rules", {})
	var required_ing: Array = rules.get("required_ingredients", [])
	var forbidden_ing: Array = rules.get("forbidden_ingredients", [])
	var forbidden_add: Array = rules.get("forbidden_additives", [])
	var preferred_add: Array = rules.get("preferred_additives", [])
	var used_add := additive if additive != "" and additive != "none" else "none"
	var reason := ""
	if mix.is_empty():
		reason = "empty"
	for need_id in required_ing:
		if reason != "":
			break
		if not mix.has(str(need_id)):
			reason = "missing " + str(need_id)
	for ing in mix:
		if reason != "":
			break
		if forbidden_ing.has(str(ing)):
			reason = "forbidden ingredient " + str(ing)
	if reason == "" and used_add != "none" and forbidden_add.has(used_add):
		reason = "forbidden additive " + used_add
	var outcome := "refuse"
	if reason == "":
		if mix.size() >= 2 or (used_add != "none" and preferred_add.has(used_add)):
			outcome = "full"
		else:
			outcome = "safe"
	var bug_result := "none"
	if plant_bug and bool(node.get("allow_bug_plant", false)):
		bug_result = "exposed" if outcome == "refuse" else "planted"
	return {"outcome": outcome, "reason": reason, "mix_size": mix.size(), "additive": used_add, "bug_result": bug_result}

## 卡座结算：调酒台允许 1–3 种原料自由调配，不要求命中 17 条酒谱。
## 通过校验必得 drink_price + booth_fee；full 再加 full_tip。
## 加料解锁门槛与常规调酒一致（unlock_additives / requires_flag）。
func resolve_booth(ingredients: Array, additive_id: String = "none", plant_bug: bool = false) -> Dictionary:
	var node := get_story_node()
	var customer := str(node.get("customer", ""))
	if not has_flag("unlock_additives"):
		additive_id = "none"
	if additive_id != "" and additive_id != "none" and data != null:
		var need := data.additive_requires(additive_id)
		if need != "" and not has_flag(need):
			additive_id = "none"
	var cost := 0
	if additive_id != "" and additive_id != "none" and data != null:
		cost = data.additive_cost(additive_id)
	var judge := evaluate_booth_drink(ingredients, additive_id, node, plant_bug)
	var outcome := str(judge["outcome"])
	var rules: Dictionary = node.get("booth_rules", {})
	var fee := int(node.get("booth_fee", 0))
	var drink_price := int(node.get("drink_price", 0))
	var pay := 0
	if outcome != "refuse":
		pay = drink_price + fee + (int(rules.get("full_tip", 0)) if outcome == "full" else 0)
	else:
		cost = 0  # 被拒绝就不消耗加料
	cash += pay - cost
	day_revenue += pay
	day_served += 1
	if outcome != "refuse":
		day_ok += 1
	# 拾音片：只有接了活（cole_bugs）且节点允许时才生效
	var bug_result := "none"
	if plant_bug and can_plant_bug(node):
		if outcome == "refuse":
			flags["d4_bug_exposed"] = true
			stats["d4_exposed"] = d4_exposed_count() + 1
			bug_result = "exposed"
		else:
			d4_bugs_planted += 1
			var target_flag := str(node.get("bug_target_flag", ""))
			if target_flag != "":
				flags[target_flag] = true
			bug_result = "planted"
	var key := "on_full" if outcome == "full" else ("on_safe" if outcome == "safe" else "on_refuse")
	if bug_result == "exposed" and node.has("on_refuse_bug_exposed"):
		key = "on_refuse_bug_exposed"
	current_node_id = str(node.get(key, current_node_id))
	if customer != "":
		flags["served_" + customer] = true
		flags["booth_" + customer + "_" + outcome] = true
	return {
		"outcome": outcome, "pay": pay, "cost": cost,
		"additive": judge["additive"], "next": current_node_id, "reason": judge["reason"],
		"bug_result": bug_result,
	}

# ---------- 保卫局监控 / Day 4 收口 / 走私分账 ----------

## 灰黑入账触发监控预警：只有处于保卫局流水监控时才置 alert。
func _check_soviet_monitor_trigger(_source: String) -> void:
	if has_flag("soviet_monitored"):
		flags["soviet_audit_alert"] = true

## Day 4 起记录暗格黑货行为（自动配货 / 情报上报；剧情节点可另行调用）。
func note_black_trade() -> void:
	if day >= 4:
		flags["d4_plus_black_trade"] = true

## 军口外包平账：摘掉监控与欠债，现金补到 0。
func clear_soviet_monitoring_by_dia() -> void:
	flags["soviet_monitored"] = false
	flags["in_debt"] = false
	if cash < 0:
		cash = 0

func d4_can_submit() -> bool:
	return has_flag("cole_bugs") and d4_bugs_planted >= 1 and not has_flag("d4_night_resolved")

func resolve_d4_submit_cia() -> Dictionary:
	if not d4_can_submit():
		return {"ok": false, "reason": "现在没有可交回的录音"}
	var bugs := clampi(d4_bugs_planted, 0, D4_BUG_COUNT)
	var payout := CIA_BUG_ONETIME_PAYOUTS[bugs]
	var cut := SMUGGLING_DAILY_CUTS[bugs]
	cash += payout
	smuggling_owner = "cia"
	smuggling_daily_cut = cut
	stats["west_intel_score"] = int(stats.get("west_intel_score", 0)) + 1
	flags["cole_bugs"] = false
	flags["d4_night_resolved"] = true
	_check_soviet_monitor_trigger("cia_d4_bugs")
	var receipt := "录音已交科尔，今晚到账 %d 元。明日起每天分账 %d 元。" % [payout, cut]
	if has_flag("soviet_monitored"):
		receipt += "一局已将这笔入账标为异常。"
	flags["d4_receipt"] = receipt
	return {"ok": true, "payout": payout, "cut": cut, "receipt": receipt}

func resolve_d4_submit_dia() -> Dictionary:
	if not d4_can_submit():
		return {"ok": false, "reason": "现在没有可转交的录音"}
	if not has_flag("d4_hall_card"):
		return {"ok": false, "reason": "尚未取得防务后勤联络渠道"}
	var bugs := clampi(d4_bugs_planted, 0, D4_BUG_COUNT)
	var cut := SMUGGLING_DAILY_CUTS[bugs]
	smuggling_owner = "dia"
	smuggling_daily_cut = cut
	flags["dia_affiliated"] = true
	flags["cole_betrayed"] = true
	flags["cole_partner"] = false
	flags["cole_fake_cert"] = false
	flags["cole_bugs"] = false
	add_affection("cole", -40)
	add_trust("cole", -40)
	if has_flag("soviet_monitored") or has_flag("in_debt"):
		clear_soviet_monitoring_by_dia()
	flags["d4_night_resolved"] = true
	var receipt := "录音已交霍尔，通道转归防务后勤。明日起每天分账 %d 元。与科尔决裂。" % cut
	flags["d4_receipt"] = receipt
	return {"ok": true, "cut": cut, "receipt": receipt}

func resolve_d4_call_kgb_hotline() -> Dictionary:
	if d4_bugs_planted != 0:
		return {"ok": false, "reason": "已有录音，无法走举报热线"}
	if has_flag("d4_night_resolved"):
		return {"ok": false, "reason": "今晚的处置已经完成"}
	var evidence := d4_unused_bugs()
	flags["kgb_hotline_called"] = true
	flags["kgb_hotline_evidence"] = evidence > 0
	stats["kgb_evidence_count"] = evidence
	flags["cole_bugs"] = false
	flags["d4_night_resolved"] = true
	var receipt := "一局已登记举报，未交物证。"
	if evidence > 0:
		receipt = "一局已登记举报及 %d 枚未用的拾音片。" % evidence
	receipt += "请照常营业，明天派人接洽。"
	flags["d4_receipt"] = receipt
	return {"ok": true, "receipt": receipt}

func is_polar_line_intact() -> bool:
	return not has_flag("d4_bugged_polar") and not has_flag("d4_plus_black_trade") and not has_flag("cole_fake_cert") and smuggling_owner != "cia"

## 离开 Day 4 仍按兵不动：接活放鸽子扣好感；已贴片未交付的保留计数，不给分账。
func on_leave_day() -> void:
	if day != 4 or has_flag("d4_night_resolved") or has_flag("d4_leave_processed"):
		return
	flags["d4_leave_processed"] = true
	if has_flag("cole_bugs") and d4_bugs_planted == 0:
		add_affection("cole", -15)
		add_trust("cole", -20)
		flags["cole_flaked_d4"] = true
		flags["cole_bugs"] = false

# ---------- 成长线 ----------

func find_tier(tier_id: String) -> Dictionary:
	if data == null:
		return {}
	var all_tracks := data.tracks()
	for track_id in all_tracks:
		var track: Dictionary = all_tracks[track_id]
		for tier in track.get("tiers", []):
			if str(tier.get("id", "")) == tier_id:
				return tier
	return {}

func can_buy(tier_id: String) -> Dictionary:
	if not has_flag("unlock_upgrades"):
		return {"ok": false, "reason": "成长线尚未授权"}
	var tier := find_tier(tier_id)
	if tier.is_empty():
		return {"ok": false, "reason": "没有这一项"}
	if has_flag("owned_" + tier_id):
		return {"ok": false, "reason": "已拥有"}
	var requires: Dictionary = tier.get("requires", {})
	if not meets_requires(requires):
		return {"ok": false, "reason": "需要 " + requires_text(requires)}
	var cost := int(tier.get("cost", {}).get("cash", 0))
	if cash < cost:
		return {"ok": false, "reason": "现金不足（%d / %d）" % [cash, cost]}
	return {"ok": true, "reason": ""}

## 升级只做「给能力 / 给上限」，不做数值曲线。grants.ability 可以是字符串或字符串数组。
func buy_upgrade(tier_id: String) -> Dictionary:
	var check := can_buy(tier_id)
	if not check["ok"]:
		return check
	var tier := find_tier(tier_id)
	cash -= int(tier.get("cost", {}).get("cash", 0))
	var grants: Dictionary = tier.get("grants", {})
	if grants.has("ability"):
		var granted = grants["ability"]
		if typeof(granted) == TYPE_ARRAY:
			for raw in granted:
				flags[str(raw)] = true
		else:
			flags[str(granted)] = true
	for raw_key in grants:
		var key := str(raw_key)
		if key != "ability":
			stats[key] = int(grants[key])
	flags["owned_" + tier_id] = true
	return {"ok": true, "reason": ""}
