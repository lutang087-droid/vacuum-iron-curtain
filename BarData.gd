extends Node
class_name BarData

## 三个可手改数据文件的读取口（剧情在 story/，由 StoryManager 读）。
## drinks.json   食材 + 酒谱 + 加料表（名字 / 短名 / 成本 / 说明）
## cast.json     顾客：id / 名字 / 阵营 / 初始好感信任 / 情报
## upgrades.json 能力说明 + 经济参数 + 信任门槛 + 成长线

const DATA_DIR := "res://data/"

var drinks: Dictionary = {}
var cast: Dictionary = {}
var upgrades: Dictionary = {}
var stash: Dictionary = {}

func load_all() -> bool:
	var ok := true
	ok = _load("drinks.json", "drinks") and ok
	ok = _load("cast.json", "cast") and ok
	ok = _load("upgrades.json", "upgrades") and ok
	ok = _load("stash.json", "stash") and ok
	return ok

func _load(file_name: String, slot: String) -> bool:
	var path := DATA_DIR + file_name
	if not FileAccess.file_exists(path):
		push_error("数据文件不存在：" + path)
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("数据文件格式无效：" + path)
		return false
	match slot:
		"drinks":
			drinks = parsed
		"cast":
			cast = parsed
		"upgrades":
			upgrades = parsed
		"stash":
			stash = parsed
	return true

# ---------- 酒 ----------

func ingredient_name(id: String) -> String:
	return str(drinks.get("ingredients", {}).get(id, {}).get("name", id))

func ingredient_desc(id: String) -> String:
	return str(drinks.get("ingredients", {}).get(id, {}).get("desc", ""))

func ingredient_category(id: String) -> String:
	return str(drinks.get("ingredients", {}).get(id, {}).get("category", "mixer"))

## 原料 / 酒谱的解锁条件：缺省表示 Day 01 就能用；否则需要对应旗标为 true。
func ingredient_requires(id: String) -> String:
	return str(drinks.get("ingredients", {}).get(id, {}).get("requires_flag", ""))

func recipe_requires(id: String) -> String:
	return str(recipe(id).get("requires_flag", ""))

func ingredient_available(id: String, flags: Dictionary) -> bool:
	var need := ingredient_requires(id)
	return need == "" or flags.get(need, false) == true

func recipe_available(id: String, flags: Dictionary) -> bool:
	var need := recipe_requires(id)
	return need == "" or flags.get(need, false) == true

## 调酒台只渲染当前可用的原料与酒谱（Day 01 只开旧 6 原料 / 旧 7 酒谱）。
func available_ingredients(flags: Dictionary) -> Array:
	var result: Array = []
	for id in drinks.get("ingredients", {}):
		if ingredient_available(str(id), flags):
			result.append(str(id))
	return result

func available_recipes(flags: Dictionary) -> Array:
	var result: Array = []
	for item in drinks.get("recipes", []):
		if recipe_available(str(item.get("id", "")), flags):
			result.append(item)
	return result

func recipe(recipe_id: String) -> Dictionary:
	for item in drinks.get("recipes", []):
		if str(item.get("id", "")) == recipe_id:
			return item
	return {}

func recipe_name(recipe_id: String) -> String:
	return str(recipe(recipe_id).get("name", recipe_id))

func recipe_price(recipe_id: String) -> int:
	return int(recipe(recipe_id).get("price", 0))

## 判定一句话：已选食材排序后与某条酒谱的 mix 完全相等 → 返回酒谱 id；否则 ""。
func recipe_for(mix: Array) -> String:
	var want: Array = mix.duplicate()
	want.sort()
	for item in drinks.get("recipes", []):
		var have: Array = item.get("mix", []).duplicate()
		have.sort()
		if have == want:
			return str(item.get("id", ""))
	return ""

func recipe_text(item: Dictionary, currency: String) -> String:
	var names: Array = []
	for id in item.get("mix", []):
		names.append(ingredient_name(str(id)))
	return "%s = %s · %d %s" % [
		str(item.get("name", "")), " + ".join(names), int(item.get("price", 0)), currency
	]

# ---------- 顾客 ----------

func cast_name(id: String) -> String:
	if cast.has(id):
		return str(cast[id].get("name", id))
	return id

func cast_faction(id: String) -> String:
	return str(cast.get(id, {}).get("faction", ""))

func cast_intel(id: String) -> String:
	return str(cast.get(id, {}).get("intel", ""))

# ---------- 能力与成长线 ----------

func ability_name(id: String) -> String:
	return str(upgrades.get("abilities", {}).get(id, {}).get("name", id))

func ability_desc(id: String) -> String:
	return str(upgrades.get("abilities", {}).get(id, {}).get("desc", ""))

func owned_abilities(flags: Dictionary) -> Array:
	var result: Array = []
	for id in upgrades.get("abilities", {}):
		if flags.get(id, false) == true:
			result.append(ability_name(str(id)))
	return result

## 能力带来的数值加成：把已拥有能力在 upgrades.json 里写的同名字段相加。
## tip_bonus / bad_pay_ratio / bad_penalty_cut_ratio / additive_penalty_cut_ratio 都走这里。
func ability_bonus(flags: Dictionary, key: String) -> float:
	var total := 0.0
	var abilities: Dictionary = upgrades.get("abilities", {})
	for id in abilities:
		if flags.get(id, false) == true and abilities[id].has(key):
			total += float(abilities[id][key])
	return total

func tip_bonus(flags: Dictionary) -> int:
	return int(ability_bonus(flags, "tip_bonus"))

func economy() -> Dictionary:
	return upgrades.get("economy", {})

## 信任门槛常量（熟人 30 / 托底 60 / 死党 90），写卡时对照用。
func trust_gates() -> Dictionary:
	return upgrades.get("trust_gates", {})

## 每日基础维护费：默认 maintenance_base；poly_lv1 → 12；poly_lv2 → 18。
## 暗格里已改装的货品（poly_effect_flag 为 true）再叠加 poly_maintenance_delta，最低 0。
func maintenance_fee(flags: Dictionary) -> int:
	var eco := economy()
	var fee := int(eco.get("maintenance_base", 0))
	if flags.get("poly_lv2", false) == true:
		fee = int(eco.get("maintenance_poly_lv2", fee))
	elif flags.get("poly_lv1", false) == true:
		fee = int(eco.get("maintenance_poly_lv1", fee))
	for item in stash_items():
		var effect_flag := str(item.get("poly_effect_flag", ""))
		if effect_flag != "" and flags.get(effect_flag, false) == true:
			fee += int(item.get("poly_maintenance_delta", 0))
	return maxi(0, fee)

# ---------- 加料 ----------

func additives() -> Dictionary:
	return drinks.get("additives", {})

func additive_name(id: String) -> String:
	return str(additives().get(id, {}).get("name", id))

func additive_short(id: String) -> String:
	return str(additives().get(id, {}).get("short", additive_name(id)))

func additive_desc(id: String) -> String:
	return str(additives().get(id, {}).get("desc", ""))

## 加料成本：none 为 0，其余按 drinks.json 的 cost（1–3 元，原型液 18 元）。
func additive_cost(id: String) -> int:
	return int(additives().get(id, {}).get("cost", 0))

## 加料的解锁条件：缺省表示无锁；否则是必须为 true 的旗标名。
func additive_requires(id: String) -> String:
	return str(additives().get(id, {}).get("requires_flag", ""))

func stat_name(key: String) -> String:
	return str(upgrades.get("stat_names", {}).get(key, key))

func tracks() -> Dictionary:
	return upgrades.get("tracks", {})

# ---------- 暗格 ----------

func stash_items() -> Array:
	return stash.get("items", [])

func stash_item(id: String) -> Dictionary:
	for item in stash_items():
		if str(item.get("id", "")) == id:
			return item
	return {}
