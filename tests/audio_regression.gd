extends SceneTree

var failures := 0
const LOCALE := {"bar":"zh", "narrator":"zh", "chen":"zh", "radio":"zh", "ivan":"ru",
	"mira":"en", "cole":"en", "kessler":"en", "robot":"en", "mateo":"en"}
const IDS := {"我":"bar","旁白":"narrator","电台":"radio","短波电台":"radio","陌生机器人":"robot","stranger_robot":"robot"}

func check(value: bool, msg: String) -> void:
	if not value:
		failures += 1
		print("FAIL audio ",msg)

func _initialize() -> void:
	var screen := SubViewport.new()
	screen.size = Vector2i(1280,720)
	root.add_child(screen)
	var main = load("res://scenes/day1_art.tscn").instantiate()
	screen.add_child(main)
	await process_frame
	var desk = main.audio_desk
	check(not desk.can_fetch, "run this suite headless")
	check(desk.control.get_global_rect().end.x <= 1280, "header width")
	var count := 0
	var clips := {}
	for day in [1, 2]:
		main.story.load_story("res://story/day%02d.json" % day)
		for id in main.story.story_data.nodes:
			var node: Dictionary = main.story.story_data.nodes[id]
			if node.has("branch"):
				continue
			var key := "%02d_%s" % [day,id]
			count += 1
			check(desk.lines.has(key), key + " missing")
			if not desk.lines.has(key):
				continue
			var line: Dictionary = desk.lines[key]
			var speaker := str(node.get("customer",node.get("speaker","旁白")))
			var expected := str(IDS.get(speaker,speaker))
			check(line.who == expected, key + " speaker " + speaker + " assigned " + line.who)
			check(LOCALE.has(line.who) and LOCALE[line.who] == desk.speakers[line.who].lang, key + " language")
			check(desk.valid_path(line.file) and not clips.has(line.file), key + " file")
			clips[line.file] = true
			check(not str(line.text).strip_edges().is_empty(), key + " empty")
			main.story.current_node_id = id
			main._render_node()
			check(desk.active == key, key + " routing")
			check(desk.jobs.is_empty(), "offline request")
			desk.control.button_pressed = true
			await process_frame
			await process_frame
			var bottom: Vector2 = desk.panel.get_global_rect().end
			check(bottom.x <= 1280 and bottom.y <= 720, key + " panel " + str(bottom))
			desk.control.button_pressed = false
	check(count == 160 and desk.lines.size() == count,"coverage %d / %d" % [count,desk.lines.size()])
	check(not desk.valid_path("2027-01-01/../../evil") and not desk.valid_path("https://other/file.mp3"), "host restriction")
	check(not desk._install("01_ivan_l1", PackedByteArray([0,0,1])), "short file")
	desk.present(1,"ivan_l1",true)
	desk.stop_line()
	desk.present(1,"ivan_l1")
	check(not desk.waiting and not desk.speech.playing, "repeat render")
	desk.narrator = false
	desk.present(1,"pro_1")
	check(not desk.waiting and not desk.speech.playing, "narration switch")
	desk.play_current()
	check(desk.waiting or desk.speech.playing, "explicit replay")
	desk.toggle_music()
	check(desk.score.gain == 0,"mute")
	desk.toggle_music()
	check(desk.score.gain > 0,"unmute")
	for event in ["door","sealed","bypass","terminal","tune","glass","relay"]:
		var audio: AudioStreamWAV = desk.score.signal_sound(event,2)
		check(audio.get_length() > 0.1 and audio.data.count(0) < audio.data.size(),event)
	desk.present(2,"kessler_d2_quota1")
	check(desk.score.selected == "sealed", "last slot")
	desk.present(2,"robot_open2")
	check(desk.score.selected == "", "door stays silent")
	desk.present(2,"radio_1")
	check(desk.score.day == 2 and desk.active == "02_radio_1","day key")
	for day in [3,4]:
		desk.present(day,"radio_1")
		check(desk.score.day == 0 and not desk.speech.playing and not desk.waiting,"later days")
	# Optional local fixture in an isolated user directory. No test files in a normal save.
	var fixture := OS.get_environment("VACUUM_TEST_MP3")
	if fixture != "":
		var music_path := "user://music/night01.wav"
		if not FileAccess.file_exists(music_path):
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://music"))
			var sample: AudioStreamWAV = desk.score.signal_sound("glass",1)
			check(sample.save_to_wav(music_path) == OK,"isolated WAV sample")
			desk.present(1,"ivan_l1")
			check(desk.score.bed.playing and desk.score.bed.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "external WAV loop")
			desk.score.talking = false
			desk.score._process(2.0)
			var level: float = desk.score.level
			desk.score.talking = true
			desk.score._process(0.25)
			check(level > 0.0 and desk.score.level < level * 0.5,"duck under speech")
			desk.present(3,"radio_1")
			check(not desk.score.bed.playing, "stop music")
			DirAccess.remove_absolute(ProjectSettings.globalize_path(music_path))
		var bytes := FileAccess.get_file_as_bytes(fixture)
		var key := "01_ivan_l1"
		if not FileAccess.file_exists(desk._cache_path(key)) and not ResourceLoader.exists(desk._packed(key)):
			desk.present(1,"ivan_l1")
			var request := HTTPRequest.new()
			desk.add_child(request)
			desk.jobs[key] = request
			desk.present(1,"mira_l1")
			desk._complete(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),bytes,key,request)
			check(desk.disk.has(key) and not desk.speech.playing,"late HTTP completion writes cache only")
			check(not desk._play_local(key),"late result")
			desk.present(1,"ivan_l1")
			check(desk.speech.playing,"cache playback")
			var track: AudioStream = desk.speech.stream
			desk.present(1,"ivan_l1")
			check(track == desk.speech.stream,"refresh keeps playing")
			var press := InputEventKey.new()
			press.keycode = KEY_V
			press.pressed = true
			main._input(press)
			check(desk.speech.playing,"replay")
			desk.present(3,"ivan_l1")
			check(not desk.speech.playing,"stop across days")
			DirAccess.remove_absolute(ProjectSettings.globalize_path(desk._cache_path(key)))
			print("Cache / stale completion / replay fixture passed")
	screen.queue_free()
	# Audio playback retires on the next mixer tick.
	await create_timer(0.35).timeout
	print("RESULT ",failures," failures / ",count," audio nodes")
	quit(1 if failures else 0)
