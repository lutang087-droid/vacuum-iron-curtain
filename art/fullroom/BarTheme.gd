extends RefCounted

const AMBER := Color("ffb34e")
const ICE := Color("a1daef")
const PAPER := Color("f0f4fa")
const INK := Color("091320")


static func panel(fill: Color, edge: Color, inset: int, height: int, border := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(border)
	box.content_margin_left = inset
	box.content_margin_right = inset
	box.content_margin_top = height
	box.content_margin_bottom = height
	return box


static func button_style(target: Button, kind: String) -> void:
	var action := kind == "action"
	var menu := kind == "menu"
	var default_fill := AMBER if action else Color("0c2035")
	var edge := Color("ffd689") if action else Color("375270")
	var normal := panel(default_fill, edge, 13, 4)
	if menu:
		normal = panel(Color("030b14f8"), Color("172533"), 14, 3, 0)
	var hover := panel(Color("ffca7e") if action else Color("173653"), ICE, 13, 4)
	var held := panel(Color("df9132") if action else Color("184060"), AMBER, 13, 4)
	var focus := panel(Color.TRANSPARENT, ICE, 0, 0)
	target.add_theme_stylebox_override("normal", normal)
	target.add_theme_stylebox_override("hover", hover)
	target.add_theme_stylebox_override("pressed", held)
	target.add_theme_stylebox_override("focus", focus)
	target.add_theme_stylebox_override("disabled", panel(Color("0a1625"), Color("213448"), 13, 4))
	for state in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		target.add_theme_color_override(state, INK if action else PAPER)
	target.add_theme_font_size_override("font_size", 17 if action else 15)
	target.focus_mode = Control.FOCUS_CLICK if menu else Control.FOCUS_ALL
	if action:
		target.custom_minimum_size = Vector2(120, 41)
	elif not menu:
		target.custom_minimum_size.y = maxf(target.custom_minimum_size.y, 37)


static func apply(main: Control) -> void:
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC"])
	face.font_weight = 500
	var skin := Theme.new()
	skin.default_font = face
	skin.default_font_size = 16
	skin.set_color("font_color", "Label", PAPER)
	skin.set_color("font_color", "Button", PAPER)
	skin.set_color("font_disabled_color", "Button", Color("728aa0"))
	skin.set_color("font_pressed_color", "Button", AMBER)
	skin.set_stylebox("panel", "PanelContainer", panel(Color("06111efc"), Color("507394"), 3, 4))
	skin.set_stylebox("normal", "Button", panel(Color("10243b"), Color("39597a"), 10, 6))
	skin.set_stylebox("hover", "Button", panel(Color("1c3f61"), ICE, 10, 6))
	skin.set_stylebox("pressed", "Button", panel(Color("182e48"), AMBER, 10, 6))
	skin.set_stylebox("focus", "Button", panel(Color.TRANSPARENT, ICE, 0, 0))
	skin.set_stylebox("disabled", "Button", panel(Color("081522"), Color("203349"), 10, 6))
	main.theme = skin
	var strong := face.duplicate() as SystemFont
	strong.font_weight = 700
	main.view.info.add_theme_font_override("normal_font", strong)
	for modal in [main.bar, main.upgrades, main.stash_panel]:
		modal.get_node("Dim").color = Color("000813b8")
		var title := modal.get_node("Center/Panel/Margin/VBox/Title") as Label
		title.add_theme_font_override("font", strong)
		title.add_theme_color_override("font_color", AMBER)
	var bar = main.bar
	button_style(bar.serve_button, "action")
	bar.order_label.add_theme_color_override("font_color", ICE)
	bar.order_label.add_theme_font_size_override("font_size", 18)
	bar.hint_box.add_theme_constant_override("separation", 9)
	var body: Control = bar.get_node("Center/Panel/Margin/VBox/Body")
	for path in ["Left/GridTitle", "Left/SelectedTitle", "Left/AdditiveTitle", "Right/HintTitle"]:
		body.get_node(path).add_theme_color_override("font_color", AMBER)
	body.get_node("Right/Scroll").horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bar.get_node("Center/Panel").custom_minimum_size = Vector2(1144, 580)

	var header := main.get_node("UI") as HBoxContainer
	header.offset_left = 22
	header.offset_right = -22
	header.offset_top = 16
	header.offset_bottom = 47
	header.add_theme_constant_override("separation", 4)
	header.draw.connect(func(): header.draw_rect(Rect2(Vector2.ZERO, header.size), Color("030b14")))
	for control in header.get_children():
		if control is Button:
			button_style(control, "menu")
			control.add_theme_font_override("font", strong)
			control.custom_minimum_size.y = 31

	var box: DialogueBox = main.dialogue
	var backdrop := panel(Color("020a15fd"), Color("b98547"), 0, 0, 0)
	backdrop.border_width_top = 1
	box.add_theme_stylebox_override("panel", backdrop)
	box.custom_minimum_size.y = 118
	var margins := box.get_node("Margin") as MarginContainer
	margins.add_theme_constant_override("margin_left", 50)
	margins.add_theme_constant_override("margin_right", 50)
	margins.add_theme_constant_override("margin_top", 15)
	margins.add_theme_constant_override("margin_bottom", 15)
	var lines := margins.get_node("Row/VBox") as VBoxContainer
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	box.speaker_label.add_theme_font_override("font", strong)
	box.speaker_label.add_theme_color_override("font_color", AMBER)
	box.speaker_label.add_theme_font_size_override("font_size", 23)
	box.emotion_label.add_theme_color_override("font_color", ICE)
	box.emotion_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.emotion_label.add_theme_font_size_override("font_size", 16)
	box.body_label.add_theme_color_override("font_color", PAPER)
	box.advance_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.advance_button.add_theme_font_override("font", strong)
	button_style(box.advance_button, "action")
	box.options_box.child_entered_tree.connect(func(child: Node):
		if child is Button:
			button_style(child, "option")
	)
