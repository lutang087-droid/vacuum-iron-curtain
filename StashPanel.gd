extends Control
class_name StashPanel

## 打烊后的「吧台暗格」：列出旗标为 true 的存货，提供两条出路——
##   自动出货（按 auto_sell_price 换成现金，需 auto_sell_requires_flag）
##   自行改装（聚合物自用，需 poly_requires_upgrade，装后永久改维护费）
## 不做格子背包：持有状态完全由 flags 承担。

signal closed
signal changed

var data: BarData
var story: StoryManager

@onready var cash_label: Label = $Center/Panel/Margin/VBox/Cash
@onready var list_box: VBoxContainer = $Center/Panel/Margin/VBox/Scroll/List
@onready var feedback_label: Label = $Center/Panel/Margin/VBox/Feedback
@onready var close_button: Button = $Center/Panel/Margin/VBox/Close

func _ready() -> void:
	visible = false
	close_button.pressed.connect(_on_close)

func open_with(story: StoryManager) -> void:
	self.story = story
	feedback_label.text = ""
	refresh()
	visible = true

func _on_close() -> void:
	visible = false
	closed.emit()

func refresh() -> void:
	cash_label.text = "现金 %d %s" % [story.cash, story.currency]
	for child in list_box.get_children():
		list_box.remove_child(child)
		child.queue_free()
	var items := story.accessible_stash_items()
	if items.is_empty():
		var empty := Label.new()
		empty.text = "（暗格是空的）"
		list_box.add_child(empty)
		return
	for item in items:
		_add_item(item)

func _add_item(item: Dictionary) -> void:
	var id := str(item.get("id", ""))
	var title := Label.new()
	title.text = "%s%s" % [str(item.get("name", id)), "（仅情报）" if not story.has_flag(id) else ""]
	title.add_theme_font_size_override("font_size", 18)
	list_box.add_child(title)

	var desc := Label.new()
	desc.text = str(item.get("desc", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(560, 0)
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	list_box.add_child(desc)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var sell := Button.new()
	sell.text = "自动出货（%d %s）" % [int(item.get("auto_sell_price", 0)), story.currency]
	var sell_block := story.stash_sell_blocker(id)
	sell.disabled = sell_block != ""
	sell.set_meta("stash_action", "sell")
	sell.set_meta("stash_id", id)
	sell.pressed.connect(_on_sell.bind(id))
	row.add_child(sell)

	var poly := Button.new()
	poly.text = str(item.get("poly_btn_label", "自行改装"))
	var poly_block := story.stash_poly_blocker(id)
	poly.disabled = poly_block != ""
	poly.tooltip_text = str(item.get("poly_desc", ""))
	poly.set_meta("stash_action", "poly")
	poly.set_meta("stash_id", id)
	poly.pressed.connect(_on_poly.bind(id))
	row.add_child(poly)

	var intel_block := ""
	if item.has("intel_report_price"):
		var intel := Button.new()
		intel.text = str(item.get("intel_report_btn_label", "上报情报"))
		intel_block = story.stash_intel_blocker(id)
		intel.disabled = intel_block != ""
		intel.set_meta("stash_action", "intel")
		intel.set_meta("stash_id", id)
		intel.pressed.connect(_on_intel.bind(id))
		row.add_child(intel)
	list_box.add_child(row)

	var note_parts: Array = []
	if sell_block != "":
		note_parts.append("出货：" + sell_block)
	if poly_block != "":
		note_parts.append("改装：" + poly_block)
	if intel_block != "":
		note_parts.append("上报：" + intel_block)
	if note_parts.is_empty():
		note_parts.append("出货 +%d %s，或改装为每日维护费 %+d %s" % [
			int(item.get("auto_sell_price", 0)), story.currency,
			int(item.get("poly_maintenance_delta", 0)), story.currency,
		])
	var note := Label.new()
	note.text = "　".join(note_parts)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(560, 0)
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(0.95, 0.75, 0.35))
	list_box.add_child(note)
	list_box.add_child(HSeparator.new())

func _on_sell(id: String) -> void:
	var res := story.sell_stash_item(id)
	feedback_label.text = "出货成功 +%d %s" % [res.get("cash", 0), story.currency] if res.ok else str(res.reason)
	refresh()
	changed.emit()

func _on_poly(id: String) -> void:
	var res := story.apply_polymer_item(id)
	feedback_label.text = str(res.get("feedback", "")) if res.ok else str(res.get("reason", ""))
	refresh()
	changed.emit()

func _on_intel(id: String) -> void:
	var res := story.report_stash_intel(id)
	refresh()
	feedback_label.text = str(res.get("feedback", res.get("reason", "")))
	changed.emit()
