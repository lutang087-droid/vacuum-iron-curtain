extends Node2D

const BarTheme = preload("res://art/fullroom/BarTheme.gd")
const ROOM := preload("res://art/fullroom/empty.png")
const PLATES := {
	"ivan": preload("res://art/fullroom/ivan.png"),
	"mira": preload("res://art/fullroom/mira.png"),
	"kessler": preload("res://art/fullroom/kessler.png"),
}
const CREW := preload("res://art/fullroom/crew.png")
const OFFICIALS := preload("res://art/fullroom/officials.png")
const RETURNING := preload("res://art/fullroom/returning.png")
const SHIFT_CAST := ["mateo", "cole", "chen", "robot"]
const OFFICIAL_CAST := ["bell", "morozov", "hall", "zhou"]
const LATER_VISITS := {"k3": "kessler", "ivan3": "ivan_late", "cole3": "cole",
	"cole4": "cole", "chen3": "chen", "chen4": "chen"}
const DRINKS := {
	"cola_milk": Color("dba16d"), "syrup_milk": Color("ffcebd"),
	"lime_tonic": Color("bad775"), "gin_tonic": Color("abc8d5"),
	"cola_lime": Color("984721"), "gin_lime": Color("a6c473"),
	"vodka_milk": Color("efe1c6"), "vodka_cola": Color("a34931"),
	"whiskey_syrup": Color("dc662e"), "vodka_lime": Color("bcd87e"),
}
const GLASS_BOTTOM := Vector2(1004, 510)
const CANVAS := Rect2(0, 0, 1280, 720)

var guest := ""
var preview: Button
var relation_panel: PanelContainer
var relation_table: RichTextLabel
var info: RichTextLabel
var header: HBoxContainer
var liquid := Color.WHITE
var fill := 0.0
var pour_tween: Tween


func stage(id: String) -> void:
	var actor := id.get_slice("_", 0)
	if id.begins_with("mira_d2_") or id.begins_with("ivan_d2_"):
		actor += "_late"
	elif id in ["robot_open1", "robot_leave2", "robot_leave3", "robot_leave4"]:
		actor = ""
	else:
		actor = LATER_VISITS.get(actor, actor)
	if not (actor in PLATES or actor in SHIFT_CAST or actor in OFFICIAL_CAST or actor in ["ivan_late", "mira_late"]):
		actor = ""
	if actor != guest:
		reset_glass()
		guest = actor
		queue_redraw()


func _draw() -> void:
	draw_texture_rect(ROOM, CANVAS, false)
	# Keep the ceiling, booths and dispenser registered across all conversations.
	if guest in PLATES:
		var plate: Texture2D = PLATES[guest]
		var region := Rect2(456, 179, 722, 534)
		var ratio := CANVAS.size / plate.get_size()
		draw_texture_rect_region(plate, Rect2(region.position * ratio, region.size * ratio), region)
	elif guest in SHIFT_CAST:
		_draw_guest(CREW, SHIFT_CAST.find(guest))
	elif guest in OFFICIAL_CAST:
		_draw_guest(OFFICIALS, OFFICIAL_CAST.find(guest))
	elif guest in ["ivan_late", "mira_late"]:
		_draw_guest(RETURNING, 0 if guest == "ivan_late" else 1)
	if fill > 0.005:
		_draw_glass()


func _draw_guest(atlas: Texture2D, cell: int) -> void:
	var size := atlas.get_size() / Vector2(2, 2)
	var height := 365.0
	if atlas == RETURNING:
		size.y = atlas.get_height()
		height = 420.0
	var source := Rect2(Vector2(cell % 2, floori(cell / 2.0)) * size, size)
	var width := size.x * height / size.y
	var baseline := 540.0 if atlas == RETURNING else 522.0
	var destination := Rect2(640.0 - width * 0.5, baseline - height, width, height)
	# Feather the contact shadow into the existing counter reflections.
	var shadow_y := 486.0 if guest == "robot" else 493.0
	draw_set_transform(Vector2(640, shadow_y), 0, Vector2(1, 0.105))
	for i in 9:
		draw_circle(Vector2.ZERO, width * (0.51 - 0.019 * i), Color("09050620"), true, -1, true)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect_region(atlas, destination, source)


func reset_glass() -> void:
	if pour_tween and pour_tween.is_valid():
		pour_tween.kill()
	_set_fill(0.0)


func _set_fill(value: float) -> void:
	fill = value
	queue_redraw()


func preview_drink() -> void:
	var example := "cola_milk"
	if guest.begins_with("mira"):
		example = "lime_tonic"
	elif guest == "kessler":
		example = "gin_tonic"
	pour(example)


func pour(recipe: String) -> void:
	reset_glass()
	liquid = DRINKS.get(recipe, Color("cb763d"))
	pour_tween = create_tween()
	pour_tween.tween_method(_set_fill, 0.0, 1.0, 0.85).set_trans(Tween.TRANS_SINE)
	pour_tween.tween_interval(1.35)
	pour_tween.tween_method(_set_fill, 1.0, 0.0, 0.32)


func _draw_glass() -> void:
	var level := GLASS_BOTTOM.y - 65.0 * fill
	var radius := 22.5 + 5.0 * fill
	var edge := Vector2(radius, 0)
	var base := Vector2(22.5, 0)
	var surface := Vector2(GLASS_BOTTOM.x, level)
	var points := PackedVector2Array([GLASS_BOTTOM - base, surface - edge,
		surface + edge, GLASS_BOTTOM + base])
	var dark := Color(liquid.darkened(0.48), 0.84)
	var light := Color(liquid, 0.83)
	draw_polygon(points, PackedColorArray([dark, light, light, dark]))
	draw_set_transform(GLASS_BOTTOM, 0, Vector2(1, 0.16))
	draw_circle(Vector2.ZERO, 22.5, dark)
	draw_set_transform(surface, 0, Vector2(1, 0.16))
	draw_circle(Vector2.ZERO, radius, liquid.lightened(0.18))
	draw_set_transform(Vector2.ZERO)
	draw_line(surface - edge + Vector2(4, 1), GLASS_BOTTOM - base + Vector2(4, 0), Color("fff5dd66"), 2, true)


func dress(main: Control) -> void:
	header = main.get_node("UI")
	header.get_node("Status").hide()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(spacer)
	header.move_child(spacer, 1)
	var relations := Button.new()
	relations.name = "Relations"
	relations.text = "关系"
	relations.toggle_mode = true
	relations.toggled.connect(func(_on: bool): main._update_status())
	header.add_child(relations)
	header.move_child(relations, 2)
	preview = Button.new()
	preview.text = "预览 [F]"
	preview.tooltip_text = "F 预览出酒　Tab 隐藏界面　F11 全屏\nF1 / F2 / F3 从第一日指定顾客重新试读，未存档进度会重置。"
	preview.pressed.connect(preview_drink)
	header.add_child(preview)
	header.move_child(preview, 3)

	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.scroll_active = false
	info.mouse_filter = Control.MOUSE_FILTER_STOP
	info.scroll_active = true
	info.add_theme_font_size_override("normal_font_size", 15)
	info.add_theme_color_override("default_color", BarTheme.AMBER)
	info.position = Vector2(14, 4)
	spacer.add_child(info)
	spacer.resized.connect(_fit_info)
	spacer.draw.connect(func():
		spacer.draw_rect(Rect2(0, 0, spacer.size.x, maxf(info.size.y + 9, 31)), Color("020a13f8"))
	)
	relation_panel = PanelContainer.new()
	relation_panel.name = "RelationTable"
	relation_panel.position = Vector2(22, 112)
	relation_panel.size = Vector2(330, 315)
	relation_panel.visible = false
	main.add_child(relation_panel)
	main.move_child(relation_panel, main.dialogue.get_index())
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	relation_panel.add_child(margin)
	relation_table = RichTextLabel.new()
	relation_table.bbcode_enabled = true
	relation_table.custom_minimum_size = Vector2(300, 285)
	relation_table.scroll_active = true
	margin.add_child(relation_table)
	BarTheme.apply(main)


func _fit_info() -> void:
	var spacer := info.get_parent() as Control
	info.size.x = maxf(100, spacer.size.x - 28)
	info.size.y = clampf(info.get_content_height(), 22, 84)
	spacer.queue_redraw()


func fit_header(main: Control) -> void:
	var summary: String = main.status_label.text.get_slice("\n", 0)
	info.text = summary
	info.tooltip_text = main.status_label.tooltip_text
	_fit_info()
	relation_panel.visible = header.visible and header.get_node("Relations").button_pressed
	var table := "[color=#92cee9]来客关系[/color]\n[table=3][cell]人物[/cell][cell]好感[/cell][cell]信任[/cell]"
	for id in main.data.cast:
		table += "[cell]%s[/cell][cell]%+d[/cell][cell]%+d[/cell]" % [
			main.data.cast_name(id), main.story.get_affection(id), main.story.get_trust(id)]
	relation_table.text = table + "[/table]"


func layout_line(box: DialogueBox) -> void:
	var report := box.body_label.text.count("\n") >= 4
	var choices := box.options_box.get_child_count() > 0
	box.options_box.visible = choices
	var text_size := 15 if report else 19
	box.body_label.add_theme_font_size_override("font_size", text_size)
	box.get_node("Margin/Row/VBox").add_theme_constant_override("separation", 6 if choices else 7)
	box.offset_top = -118
	box.offset_bottom = 0
	box.queue_sort()
