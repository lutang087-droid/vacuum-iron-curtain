extends Node

## Night one and two. Only public rendered files are fetched. No TTS call or key at runtime.
const ROOT := "https://platform.r2.fish.audio/tasks/"
const CATALOG := "res://data/voices.json"
const CACHE := "user://bar_voice/"
const PREFS := "user://night_audio.cfg"
const LIMIT := 2100000
const STATION := preload("res://NightScore.gd")

var speech := AudioStreamPlayer.new()
var score := STATION.new()
var lines: Dictionary = {}
var speakers: Dictionary = {}
var active := ""
var can_fetch := false
var network := true
var voice_gain := 0.90
var music_gain := 0.55
var narrator := true
var waiting := false
var message := ""
var queue: Array[String] = []
var jobs: Dictionary = {}
var disk := {}
var retries := 0
var bulk := false
var control := Button.new()
var panel := PanelContainer.new()
var status := Label.new()
var line_label := Label.new()
var prefetch_button := Button.new()
var repeat_button := Button.new()
var opts := ConfigFile.new()
var channel := ""

func setup(main: Control) -> void:
	var catalog = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	if catalog is Dictionary:
		lines = catalog.get("lines", {})
		speakers = catalog.get("speakers", {})
	can_fetch = DisplayServer.get_name() != "headless" and not "--offline-audio" in OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" and opts.load(PREFS) == OK:
		voice_gain = clampf(float(opts.get_value("bar", "voice", voice_gain)), 0.0, 1.0)
		music_gain = clampf(float(opts.get_value("bar", "music", music_gain)), 0.0, 1.0)
		network = bool(opts.get_value("bar", "network", true))
		narrator = bool(opts.get_value("bar", "narrator", true))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE))
	for key in lines:
		if ResourceLoader.exists(_packed(key)) or FileAccess.file_exists(_cache_path(key)) or _external(key) != "":
			disk[key] = true
	add_child(score)
	add_child(speech)
	_setup_bus()
	speech.finished.connect(_refresh)
	_make_panel(main)
	_levels()

func _setup_bus() -> void:
	channel = "BarVoice%d" % get_instance_id()
	var index := AudioServer.bus_count
	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index, channel)
	var hp := AudioEffectHighPassFilter.new()
	hp.cutoff_hz = 310.0
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 3500.0
	AudioServer.add_bus_effect(index, hp)
	AudioServer.add_bus_effect(index, lp)

func _exit_tree() -> void:
	var idx := AudioServer.get_bus_index(channel)
	if idx > 0:
		AudioServer.remove_bus(idx)

func _cache_path(key: String) -> String:
	return CACHE + str(lines[key].file).get_file()

func _packed(key: String) -> String:
	return "res://audio/speech/" + str(lines[key].file).get_file()

func _external(key: String) -> String:
	if not OS.has_feature("editor"):
		var path := OS.get_executable_path().get_base_dir().path_join("speech").path_join(str(lines[key].file).get_file())
		if FileAccess.file_exists(path):
			return path
	return ""

func _levels() -> void:
	speech.volume_db = linear_to_db(maxf(0.00001, voice_gain))
	score.gain = music_gain
	if voice_gain <= 0:
		stop_line()

func _save() -> void:
	_levels()
	if DisplayServer.get_name() != "headless":
		opts.set_value("bar", "voice", voice_gain)
		opts.set_value("bar", "music", music_gain)
		opts.set_value("bar", "network", network)
		opts.set_value("bar", "narrator", narrator)
		opts.save(PREFS)
	_refresh()

func present(day: int, id: String, force := false) -> void:
	var key := "%02d_%s" % [day, id]
	if not force and active == key:
		return
	stop_line()
	active = key
	message = ""
	score.set_cue(day, id)
	if not bulk:
		queue.clear()
	if panel.visible:
		control.button_pressed = false
	if lines.has(key):
		play_current(false)
		if _online() and voice_gain > 0.0 and not bulk:
			var order := lines.keys()
			var start := order.find(key)
			for i in range(start + 1, mini(start + 4, order.size())):
				var later: String = order[i]
				if later.begins_with("%02d_" % day):
					_enqueue(later)
	_refresh()

func stop_line() -> void:
	waiting = false
	speech.stop()
	speech.stream = null

func play_current(explicit := true) -> void:
	stop_line()
	if not lines.has(active) or voice_gain <= 0.0:
		_refresh()
		return
	if not explicit and not narrator and lines[active].who == "narrator":
		_refresh()
		return
	waiting = true
	message = ""
	if explicit:
		retries = 0
	if not _play_local(active):
		if _online():
			_enqueue(active, true)
		else:
			message = "本句尚未缓存。开启联网或装入本地语音包。"
	_refresh()

func _play_local(key: String) -> bool:
	if not waiting or key != active or not lines.has(key):
		return false
	var track: AudioStream
	if ResourceLoader.exists(_packed(key)):
		track = load(_packed(key))
	else:
		for path in [_cache_path(key),_external(key)]:
			if path != "" and FileAccess.file_exists(path):
				var clip := AudioStreamMP3.load_from_file(path)
				if clip and clip.get_length() > 0.0:
					track = clip
					break
	if not track:
		disk.erase(key)
		return false
	var who := str(lines[key].who)
	speech.stream = track
	speech.bus = channel if who in ["radio", "robot"] else &"Master"
	speech.play()
	message = ""
	waiting = false
	return true

func _online() -> bool:
	return network and can_fetch and retries < 4

func _enqueue(key: String, priority := false) -> void:
	if jobs.has(key) or disk.has(key):
		return
	if priority:
		queue.erase(key)
		queue.push_front(key)
	elif not queue.has(key):
		queue.append(key)
	_pump()

func _pump() -> void:
	while _online() and not queue.is_empty() and jobs.size() < 3:
		var key: String = queue.pop_front()
		if disk.has(key) or jobs.has(key):
			continue
		var tail := str(lines[key].file)
		if not valid_path(tail):
			message = "语音路径无效"
			continue
		var http := HTTPRequest.new()
		http.timeout = 12.0
		http.max_redirects = 0
		http.body_size_limit = LIMIT
		http.accept_gzip = false
		add_child(http)
		jobs[key] = http
		http.request_completed.connect(_complete.bind(key, http), CONNECT_ONE_SHOT)
		if http.request(ROOT + tail) != OK:
			jobs.erase(key)
			http.queue_free()
			retries += 1
	if not _online():
		queue.clear()
	if queue.is_empty() and jobs.is_empty():
		bulk = false
	_refresh()

static func valid_path(tail: String) -> bool:
	var parts := tail.split("/")
	if parts.size() != 2 or parts[0].length() != 10 or parts[0][4] != "-" or parts[0][7] != "-":
		return false
	for i in 10:
		if i not in [4, 7] and not parts[0][i] in "0123456789":
			return false
	var name_part := parts[1].trim_suffix(".mp3")
	return name_part.length() == 32 and not name_part.begins_with("-") and not name_part.begins_with("+") and name_part.is_valid_hex_number(false) and parts[1].ends_with(".mp3")

func _install(key: String, bytes: PackedByteArray) -> bool:
	if bytes.size() < 128 or bytes.size() > LIMIT:
		return false
	if bytes.slice(0, 3).get_string_from_ascii() != "ID3" and not (bytes[0] == 255 and bytes[1] & 224 == 224):
		return false
	var decoded := AudioStreamMP3.load_from_buffer(bytes)
	if not decoded or decoded.get_length() <= 0.05:
		return false
	var target := _cache_path(key)
	var out := FileAccess.open(target + ".tmp", FileAccess.WRITE)
	if not out:
		return false
	out.store_buffer(bytes)
	var ok := out.get_error() == OK and out.get_position() == bytes.size()
	out.close()
	if not ok or DirAccess.rename_absolute(ProjectSettings.globalize_path(target + ".tmp"), ProjectSettings.globalize_path(target)) != OK:
		return false
	disk[key] = true
	return true

func _complete(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray, key: String, http: HTTPRequest) -> void:
	if jobs.get(key) != http:
		return
	jobs.erase(key)
	http.queue_free()
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and _install(key, bytes):
		retries = 0
		_play_local(key)
	else:
		retries += 1
		if active == key or retries >= 4:
			message = "语音下载未完成，检查网络后点重听或继续缓存。"
	_pump()

func _process(_delta: float) -> void:
	score.talking = speech.playing
	if panel.visible and not control.is_visible_in_tree():
		control.button_pressed = false

func _make_panel(main: Control) -> void:
	control.name = "Sound"
	control.text = "声音"
	control.toggle_mode = true
	control.tooltip_text = "重听本句 [V]　音乐开关 [M]"
	control.focus_mode = Control.FOCUS_NONE
	main.get_node("UI").add_child(control)
	panel.name = "SoundPanel"
	panel.position = Vector2(804, 58)
	panel.custom_minimum_size = Vector2(447, 0)
	panel.z_index = 20
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("081a25fb")
	surface.border_color = Color("427573")
	surface.set_border_width_all(1)
	surface.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", surface)
	main.add_child(panel)
	panel.hide()
	control.toggled.connect(func(on: bool):
		panel.visible = on
		_refresh()
	)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 9)
	panel.add_child(col)
	var title := Label.new()
	title.text = "底舱酒吧    /    声音"
	title.add_theme_color_override("font_color", Color("a6e4cf"))
	title.add_theme_font_size_override("font_size", 21)
	col.add_child(title)
	_fader(col, "人物语音", voice_gain, func(v: float): voice_gain = v; _save())
	music_fader = _fader(col, "音乐音效", music_gain, func(v: float): music_gain = v; _save())
	var narration := CheckButton.new()
	narration.text = "自动播放旁白"
	narration.button_pressed = narrator
	narration.toggled.connect(func(on: bool):
		narrator = on
		if not on and lines.has(active) and lines[active].who == "narrator":
			stop_line()
		_save()
	)
	col.add_child(narration)
	var net := CheckButton.new()
	net.text = "联网获取已录好的语音"
	net.button_pressed = can_fetch and network
	net.disabled = not can_fetch
	net.toggled.connect(_network_changed)
	col.add_child(net)
	var row := HBoxContainer.new()
	col.add_child(row)
	repeat_button.text = "重听本句  V"
	repeat_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	repeat_button.pressed.connect(play_current)
	row.add_child(repeat_button)
	prefetch_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prefetch_button.pressed.connect(_cache_all)
	row.add_child(prefetch_button)
	col.add_child(HSeparator.new())
	for label in [status, line_label]:
		label.custom_minimum_size.x = 407
		label.size.x = 407
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 15)
		col.add_child(label)
	status.add_theme_color_override("font_color", Color("eac591"))
	var close := Button.new()
	close.text = "返回吧台   Esc"
	close.pressed.connect(func(): control.button_pressed = false)
	col.add_child(close)

var music_fader: HSlider
var previous_music := 0.55

func _fader(col: VBoxContainer, caption: String, level: float, callback: Callable) -> HSlider:
	var row := HBoxContainer.new()
	col.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 90
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 1
	slider.step = 0.01
	slider.value = level
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var pct := Label.new()
	pct.custom_minimum_size.x = 60
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct.text = "%d%%" % roundi(100 * level)
	row.add_child(pct)
	slider.value_changed.connect(func(v: float):
		pct.text = "%d%%" % roundi(100 * v)
		callback.call(v)
	)
	return slider

func toggle_music() -> void:
	if music_gain > 0:
		previous_music = music_gain
		music_fader.value = 0
	else:
		music_fader.value = previous_music

func _network_changed(on: bool) -> void:
	network = on
	retries = 0
	message = ""
	if not on:
		bulk = false
		queue.clear()
		for http in jobs.values():
			http.cancel_request()
			http.queue_free()
		jobs.clear()
	elif waiting:
		play_current(false)
	_save()

func _cache_all() -> void:
	if bulk:
		queue.clear()
		bulk = false
	else:
		retries = 0
		message = ""
		queue.clear()
		for key in lines:
			if key == active and waiting and not jobs.has(key):
				queue.push_front(key)
			elif not disk.has(key) and not jobs.has(key):
				queue.append(key)
		bulk = true
		_pump()
	_refresh()

func _refresh() -> void:
	if not panel.visible:
		return
	prefetch_button.text = "停止缓存" if bulk else "缓存两夜  %d/%d" % [disk.size(), lines.size()]
	prefetch_button.disabled = not can_fetch or not network or disk.size() == lines.size()
	repeat_button.disabled = not lines.has(active) or voice_gain == 0
	var info := score.description()
	if lines.has(active):
		var item: Dictionary = lines[active]
		var person: Dictionary = speakers[item.who]
		var state := "播放中" if speech.playing else ("下载中" if waiting and jobs.has(active) else "本句")
		info += "\n%s  ·  %s  ·  %s" % [person.label, person.language, state]
		line_label.text = item.text
	else:
		line_label.text = "本页无配音。"
	if not message.is_empty():
		info += "\n" + message
	status.text = info
	panel.reset_size()
