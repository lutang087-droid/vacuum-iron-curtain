extends Control
class_name BarCounter

## 最简调酒面板：选料（最多 3 种，可撤销）→ 上酒 → 返回 recipe id。

signal served(recipe_id: String, additive_id: String)
signal booth_served(ingredients: Array, additive_id: String, plant_bug: bool)
signal closed

const MAX_SELECTED := 3

var data: BarData
var recommend: Array = []
var recommend_on := false
var currency := "元"
var selected: Array = []
var ingredient_buttons: Dictionary = {}
var additive := "none"
var additive_buttons: Dictionary = {}
var additives_unlocked := true
var flags: Dictionary = {}
var booth_mode := false

@onready var title_label: Label = $Center/Panel/Margin/VBox/Title
@onready var order_label: Label = $Center/Panel/Margin/VBox/Order
@onready var intel_label: Label = $Center/Panel/Margin/VBox/Intel
@onready var base_row: HFlowContainer = $Center/Panel/Margin/VBox/Body/Left/BaseRow
@onready var mixer_row: HFlowContainer = $Center/Panel/Margin/VBox/Body/Left/MixerRow
@onready var selected_box: HBoxContainer = $Center/Panel/Margin/VBox/Body/Left/Selected
@onready var additive_box: HFlowContainer = $Center/Panel/Margin/VBox/Body/Left/Additives
@onready var additive_hint: Label = $Center/Panel/Margin/VBox/Body/Left/AdditiveHint
@onready var message_label: Label = $Center/Panel/Margin/VBox/Body/Left/Message
@onready var serve_button: Button = $Center/Panel/Margin/VBox/Body/Left/Actions/Serve
@onready var clear_button: Button = $Center/Panel/Margin/VBox/Body/Left/Actions/Clear
@onready var back_button: Button = $Center/Panel/Margin/VBox/Body/Left/Actions/Back
@onready var bug_check: CheckBox = $Center/Panel/Margin/VBox/Body/Left/Actions/BugCheck
@onready var hint_box: VBoxContainer = $Center/Panel/Margin/VBox/Body/Right/Scroll/Hint

func _ready() -> void:
	visible = false
	serve_button.pressed.connect(_on_serve)
	clear_button.pressed.connect(_on_clear)
	back_button.pressed.connect(_on_back)

## order：service 节点。recommend_on：empathy 是否开启（决定 ★ 与置顶）。
## intel_text：间谍能力看到的情报，空串则不显示。
## additive_tip：聚合物线给的加料推荐 {id, text}，空字典则不给提示。
## additives_unlocked：Day 01 锁定加料时传 false，除「不加料」外全部置灰。
## story_flags：用于逐条判断加料的 requires_flag（缺省表示无锁）。
## booth_mode：卡座自由特调，允许 1–3 种原料、不要求命中酒谱；booth_note 是规则提示。
## bug_available：卡座是否显示「顺手粘上拾音片」（接了科尔活 + 节点 allow_bug_plant）。
func open_for(order: Dictionary, recommend_on: bool, intel_text: String, currency: String, additive_tip: Dictionary = {}, additives_unlocked: bool = true, story_flags: Dictionary = {}, booth_mode: bool = false, booth_note: String = "", bug_available: bool = false) -> void:
	selected.clear()
	additive = "none"
	recommend = order.get("recommend", [])
	self.recommend_on = recommend_on
	self.currency = currency
	self.additives_unlocked = additives_unlocked
	self.flags = story_flags
	self.booth_mode = booth_mode
	bug_check.visible = booth_mode and bug_available
	bug_check.button_pressed = false
	if booth_mode:
		title_label.text = "调酒台 · %s" % str(order.get("booth_title", data.cast_name(str(order.get("customer", "")))))
		order_label.text = "「%s」" % str(order.get("order_text", ""))
		if booth_note != "":
			order_label.text += "\n（%s）" % booth_note
	else:
		title_label.text = "调酒台 · %s" % data.cast_name(str(order.get("customer", "")))
		order_label.text = "「%s」" % str(order.get("order_text", ""))
	intel_label.text = "情报：" + intel_text
	intel_label.visible = intel_text != ""
	message_label.text = ""
	_rebuild_grid()
	_rebuild_additives(additive_tip)
	_refresh()
	visible = true

## 食材面板上的 ★：recommend 里的酒谱用到的每一种食材（只算当前开放的酒谱）。
func _star_ingredients() -> Array:
	var result: Array = []
	if not recommend_on:
		return result
	for recipe_id in recommend:
		if not data.recipe_available(str(recipe_id), flags):
			continue
		var recipe: Dictionary = data.recipe(str(recipe_id))
		for id in recipe.get("mix", []):
			if not result.has(str(id)):
				result.append(str(id))
	return result

## 食材分两排：基酒（category=base）与辅料（category=mixer），各 5 个按钮。
func _rebuild_grid() -> void:
	for row in [base_row, mixer_row]:
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()
	ingredient_buttons = {}
	var stars := _star_ingredients()
	var ingredients: Dictionary = data.drinks.get("ingredients", {})
	for id in data.available_ingredients(flags):
		var item: Dictionary = ingredients[id]
		var button := Button.new()
		button.text = data.ingredient_name(str(id)) + (" ★" if stars.has(str(id)) else "")
		if stars.has(str(id)):
			button.add_theme_color_override("font_color", Color("ffbf69"))
		button.tooltip_text = data.ingredient_desc(str(id))
		button.custom_minimum_size = Vector2(106, 40)
		button.pressed.connect(_toggle.bind(str(id)))
		var row: Container = mixer_row if str(item.get("category", "mixer")) == "mixer" else base_row
		row.add_child(button)
		ingredient_buttons[str(id)] = button

func _toggle(id: String) -> void:
	if not data.ingredient_available(id, flags):
		return
	if selected.has(id):
		selected.erase(id)
		message_label.text = ""
	elif selected.size() >= MAX_SELECTED:
		message_label.text = "最多 %d 种，先点掉一个再换。" % MAX_SELECTED
	else:
		selected.append(id)
		message_label.text = ""
	_refresh()

func _refresh() -> void:
	for id in ingredient_buttons:
		ingredient_buttons[id].toggle_mode = true
		ingredient_buttons[id].set_pressed_no_signal(selected.has(id))
		ingredient_buttons[id].disabled = false
	for child in selected_box.get_children():
		selected_box.remove_child(child)
		child.queue_free()
	if selected.is_empty():
		var empty := Label.new()
		empty.text = "（还没放东西）"
		selected_box.add_child(empty)
	for id in selected:
		var chip := Button.new()
		chip.text = data.ingredient_name(str(id)) + " ✕"
		chip.pressed.connect(_toggle.bind(str(id)))
		selected_box.add_child(chip)
	_rebuild_hint()

## 酒谱提示区：empathy 开启时 recommend 的酒谱置顶并带 ★。
func _rebuild_hint() -> void:
	for child in hint_box.get_children():
		hint_box.remove_child(child)
		child.queue_free()
	if booth_mode:
		var hint := Label.new()
		hint.text = "卡座自由特调：按客人要求选 1–3 种原料，无需命中固定酒谱。"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint_box.add_child(hint)
		return
	var current := data.recipe_for(selected)
	var pinned: Array = []
	var rest: Array = []
	for item in data.available_recipes(flags):
		var id := str(item.get("id", ""))
		if recommend_on and recommend.has(id):
			pinned.append(item)
		else:
			rest.append(item)
	for item in pinned + rest:
		var id := str(item.get("id", ""))
		var label := Label.new()
		label.text = ("★ " if pinned.has(item) else "　") + data.recipe_text(item, currency)
		if id == current:
			label.text += "　✓"
			label.add_theme_color_override("font_color", Color("8be6c1"))
		elif pinned.has(item):
			label.add_theme_color_override("font_color", Color("ffbf69"))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 15)
		hint_box.add_child(label)

## 加料槽：单选，默认「不加料」。逐条按 requires_flag 判断是否可用；
## 全部非 none 都不可用时显示整体锁定提示。
func _rebuild_additives(additive_tip: Dictionary) -> void:
	for child in additive_box.get_children():
		additive_box.remove_child(child)
		child.queue_free()
	additive_buttons = {}
	var tip_id := str(additive_tip.get("id", ""))
	var any_available := false
	var locked_names: Array = []
	for raw_id in data.additives():
		var id := str(raw_id)
		var available := _additive_available(id)
		if id != "none":
			if available:
				any_available = true
			else:
				locked_names.append(data.additive_short(id))
		var button := Button.new()
		button.toggle_mode = true
		var cost := data.additive_cost(id)
		var label := data.additive_short(id)
		if cost > 0:
			label += " -%d" % cost
		button.text = label + (" ★" if available and id == tip_id else "")
		button.tooltip_text = data.additive_desc(id) + ("（成本 %d 元）" % cost if cost > 0 else "")
		if not available:
			button.tooltip_text += "（权限不足 / 暂不可用）"
		button.disabled = not available
		button.pressed.connect(_select_additive.bind(id))
		additive_box.add_child(button)
		additive_buttons[id] = button
	if not any_available:
		additive_hint.text = "加料槽锁定（待后续开放）"
		additive_hint.visible = true
	elif tip_id != "" and _additive_available(tip_id):
		additive_hint.text = "加料推荐：%s（%s）" % [data.additive_name(tip_id), str(additive_tip.get("text", ""))]
		additive_hint.visible = true
	elif not locked_names.is_empty():
		additive_hint.text = "权限不足：" + "、".join(locked_names)
		additive_hint.visible = true
	else:
		additive_hint.visible = false
	_refresh_additive_buttons()

## 单条加料是否可用：requires_flag 缺省表示无锁；否则对应旗标必须为 true。
## Day 01 的整体锁（additives_unlocked）优先，任何非 none 加料在未解锁时一律不可用。
func _additive_available(id: String) -> bool:
	if id == "none":
		return true
	if not additives_unlocked:
		return false
	var need := data.additive_requires(id)
	if need == "":
		return true
	return flags.get(need, false) == true

func _select_additive(id: String) -> void:
	if not _additive_available(id):
		return
	additive = id
	_refresh_additive_buttons()

func _refresh_additive_buttons() -> void:
	for id in additive_buttons:
		additive_buttons[id].set_pressed_no_signal(str(id) == additive)

func _on_serve() -> void:
	if not visible:
		return
	if booth_mode:
		if selected.is_empty():
			message_label.text = "先放至少一种原料。"
			return
		visible = false
		booth_served.emit(selected.duplicate(), additive, bug_check.visible and bug_check.button_pressed)
		return
	var recipe_id := data.recipe_for(selected)
	if recipe_id == "" or not data.recipe_available(recipe_id, flags):
		message_label.text = "这杯不在酒谱上，换个搭配再上。"
		return
	visible = false
	served.emit(recipe_id, additive)

func _on_clear() -> void:
	selected.clear()
	additive = "none"
	bug_check.button_pressed = false
	_refresh_additive_buttons()
	message_label.text = ""
	_refresh()

func _on_back() -> void:
	visible = false
	closed.emit()
