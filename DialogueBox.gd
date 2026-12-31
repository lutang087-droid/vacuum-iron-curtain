extends Control
class_name DialogueBox

signal advance_requested
signal option_selected(option: Dictionary)

@onready var speaker_label: Label = $Margin/Row/VBox/SpeakerRow/Speaker
@onready var emotion_label: Label = $Margin/Row/VBox/SpeakerRow/EmotionTag
@onready var body_label: Label = $Margin/Row/VBox/Body
@onready var options_box: GridContainer = $Margin/Row/VBox/Options
@onready var advance_button: Button = $Margin/Row/Advance

func _ready() -> void:
	advance_button.pressed.connect(func(): advance_requested.emit())

## emotion 为空就不显示情绪标签（empathy 没开时 Main 会传空串）。
func show_line(speaker: String, text: String, options: Array, emotion: String = "", advance_text: String = "继续") -> void:
	speaker_label.text = speaker
	emotion_label.text = "〔%s〕" % emotion if emotion != "" else ""
	emotion_label.visible = emotion != ""
	body_label.text = text
	# Leave room for end-of-shift reports and their actions.
	body_label.add_theme_font_size_override("font_size", 16 if text.count("\n") >= 4 else 20)
	for child in options_box.get_children():
		options_box.remove_child(child)
		child.queue_free()
	advance_button.text = advance_text
	advance_button.visible = options.is_empty()
	# Keep short choices side by side without hiding the sleeve clue.
	var compact := options.size() in [2, 3]
	for entry in options:
		var length := maxi(str(entry.get("text","")).length() + str(entry.get("note","")).length(), str(entry.get("preview","")).length())
		if (length * 16 + 30) * options.size() > 1150:
			compact = false
	options_box.columns = options.size() if compact else 1
	for item in options:
		options_box.add_child(_make_option_button(item))

## 选项文案由 Main 算好：item.text 是主文案，item.preview 是收益小字（可为空）。
## item.disabled = true → 按钮置灰不可点；item.note → 追加在文案后的括注（如锁定原因）。
func _make_option_button(item: Dictionary) -> Button:
	var main_text := str(item.get("text", "继续"))
	var preview := str(item.get("preview", ""))
	var note := str(item.get("note", ""))
	var disabled := bool(item.get("disabled", false))
	var display := main_text + ("　" + note if note != "" else "")
	var button := Button.new()
	button.set_meta("option_text", main_text)
	button.set_meta("preview", preview)
	button.tooltip_text = display + ("\n" + preview if preview != "" else "")
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.disabled = disabled
	button.pressed.connect(func(): option_selected.emit(item))
	if preview == "":
		button.text = display
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		return button
	button.custom_minimum_size = Vector2(0, 58)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 0)
	var main_label := Label.new()
	main_label.text = display
	main_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	main_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var preview_label := Label.new()
	preview_label.text = preview
	preview_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	preview_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_label.add_theme_font_size_override("font_size", 13)
	preview_label.add_theme_color_override("font_color", Color(0.62, 0.86, 0.62))
	vbox.add_child(main_label)
	vbox.add_child(preview_label)
	margin.add_child(vbox)
	button.add_child(margin)
	return button
