extends Control
class_name UpgradePanel

## 打烊后的成长线面板：只实现购买与扣钱。
## 破戒只显示条件，不可点（demo 只让玩家看见这条路存在）。

signal closed
signal changed

var data: BarData
var story: StoryManager

@onready var cash_label: Label = $Center/Panel/Margin/VBox/Cash
@onready var list_box: VBoxContainer = $Center/Panel/Margin/VBox/Scroll/List
@onready var close_button: Button = $Center/Panel/Margin/VBox/Close

func _ready() -> void:
	visible = false
	close_button.pressed.connect(_on_close)

func open_with(story: StoryManager) -> void:
	self.story = story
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
	var all_tracks := data.tracks()
	for track_id in ["polymer", "compute", "hybrid"]:
		if not all_tracks.has(track_id):
			continue
		var track: Dictionary = all_tracks[track_id]
		_add_header(str(track.get("name", track_id)))
		for tier in track.get("tiers", []):
			_add_tier(tier, track_id)
	if all_tracks.has("breakthrough"):
		_add_breakthrough(all_tracks["breakthrough"])

func _add_header(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	list_box.add_child(label)

func _add_tier(tier: Dictionary, track_id: String) -> void:
	var tier_id := str(tier.get("id", ""))
	var cost := int(tier.get("cost", {}).get("cash", 0))
	var check := story.can_buy(tier_id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var button := Button.new()
	button.text = "%s · %d %s" % [str(tier.get("name", tier_id)), cost, story.currency]
	button.custom_minimum_size = Vector2(200, 0)
	button.disabled = not check["ok"]
	button.set_meta("tier_id", tier_id)
	button.pressed.connect(_on_buy.bind(tier_id))
	var note := Label.new()
	note.text = _grant_text(tier) + ("　" + str(check["reason"]) if not check["ok"] else "")
	if track_id == "polymer" and check["ok"]:
		note.text += "　基础维护费 %d → %d 元/日" % [
			data.maintenance_fee(story.flags), data.maintenance_fee(_flags_with(tier))
		]
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(0, 0)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	row.add_child(button)
	row.add_child(note)
	list_box.add_child(row)

## 买下这一档之后的旗标（只用于预览维护费变化）。
func _flags_with(tier: Dictionary) -> Dictionary:
	var result: Dictionary = story.flags.duplicate()
	var grants: Dictionary = tier.get("grants", {})
	if grants.has("ability"):
		var granted = grants["ability"]
		if typeof(granted) == TYPE_ARRAY:
			for raw in granted:
				result[str(raw)] = true
		else:
			result[str(granted)] = true
	return result

func _grant_text(tier: Dictionary) -> String:
	var grants: Dictionary = tier.get("grants", {})
	var parts: Array = []
	if grants.has("ability"):
		var granted = grants["ability"]
		var ids: Array = []
		if typeof(granted) == TYPE_ARRAY:
			for raw in granted:
				ids.append(str(raw))
		else:
			ids.append(str(granted))
		for ability in ids:
			parts.append("获得能力「%s」：%s" % [data.ability_name(ability), data.ability_desc(ability)])
	for raw_key in grants:
		var key := str(raw_key)
		if key != "ability":
			parts.append("%s → %d" % [data.stat_name(key), int(grants[key])])
	return "；".join(parts)

func _add_breakthrough(track: Dictionary) -> void:
	var requires: Dictionary = track.get("requires", {})
	_add_header(str(track.get("name", "破戒")))
	var condition := Label.new()
	condition.text = "需要 " + story.requires_text(requires) + "　（入口未开放）"
	condition.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	condition.custom_minimum_size = Vector2(620, 0)
	condition.add_theme_font_size_override("font_size", 13)
	condition.add_theme_color_override("font_color", Color(0.95, 0.75, 0.35))
	list_box.add_child(condition)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for option in track.get("options", []):
		var button := Button.new()
		button.text = str(option.get("name", ""))
		button.disabled = true
		button.tooltip_text = _grant_text(option)
		row.add_child(button)
	list_box.add_child(row)

func _on_buy(tier_id: String) -> void:
	if story.buy_upgrade(tier_id)["ok"]:
		refresh()
		changed.emit()
