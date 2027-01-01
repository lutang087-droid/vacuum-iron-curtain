extends "res://Main.gd"

const INTERVIEWS := ["ivan_l1", "mira_l1", "kessler_l1"]
var visitor := 0
var confirm_reset: ConfirmationDialog
var pending_preview := -2


func _ready() -> void:
	super._ready()
	SaveManager.save_path = "user://bar_remaster.json"
	confirm_reset = ConfirmationDialog.new()
	confirm_reset.title = "确认重置进度"
	confirm_reset.dialog_text = "未保存的进度将丢失。继续吗？"
	confirm_reset.ok_button_text = "确认"
	confirm_reset.cancel_button_text = "取消"
	add_child(confirm_reset)
	confirm_reset.confirmed.connect(func():
		if pending_preview == -1:
			_on_restart()
		elif pending_preview >= 0:
			switch_to(pending_preview)
	)
	$UI/Restart.pressed.disconnect(_on_restart)
	$UI/Restart.pressed.connect(func(): _confirm_reset(-1))


func _render_node() -> void:
	super._render_node()
	view.layout_line(dialogue)
	for i in INTERVIEWS.size():
		if story.current_node_id.begins_with(INTERVIEWS[i].trim_suffix("_l1") + "_"):
			visitor = i


func _update_status() -> void:
	super._update_status()
	view.fit_header(self)


func _confirm_reset(which: int) -> void:
	pending_preview = which
	confirm_reset.popup_centered()

func switch_to(which: int) -> void:
	if bar.visible or upgrades.visible or stash_panel.visible:
		return
	story.load_story("res://story/day01.json")
	story.current_node_id = INTERVIEWS[which]
	audio_desk.active = ""
	notice = ""
	d4_leave_warned = false
	view.reset_glass()
	$UI/Relations.set_pressed_no_signal(false)
	_render_node()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F11:
		var win := get_window()
		win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		get_viewport().set_input_as_handled()
		return
	if not confirm_reset.visible and $UI.visible:
		if event.keycode == KEY_ESCAPE and audio_desk.panel.visible:
			audio_desk.control.button_pressed = false
			get_viewport().set_input_as_handled()
			return
		if event.keycode in [KEY_V, KEY_M] and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
			if event.keycode == KEY_V:
				audio_desk.play_current()
			else:
				audio_desk.toggle_music()
			get_viewport().set_input_as_handled()
			return
	if bar.visible or upgrades.visible or stash_panel.visible:
		if event.keycode == KEY_ESCAPE:
			_close_panels()
			_render_node()
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_TAB or (event.keycode == KEY_ESCAPE and not $UI.visible):
		$UI.visible = not $UI.visible
		dialogue.visible = $UI.visible
		view.fit_header(self)
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if bar.visible or upgrades.visible or stash_panel.visible or not $UI.visible or confirm_reset.visible or audio_desk.panel.visible:
		return
	match event.keycode:
		KEY_F:
			if event.shift_pressed:
				_confirm_reset((visitor + 1) % 3)
			else:
				view.preview_drink()
		KEY_F1, KEY_F2, KEY_F3:
			_confirm_reset(event.keycode - KEY_F1)
		KEY_SPACE, KEY_ENTER:
			if not dialogue.advance_button.is_visible_in_tree():
				return
			_on_advance()
		_:
			return
	get_viewport().set_input_as_handled()
