extends Node

## Bar intercom. The overnight mix and the diegetic door/terminal/glass
## responses have separate players. No music or sounds spill into day three.
const TITLES := ["", "门禁灯", "第七个名额"]
const ORIGINAL := ["", "music-84s-d68b3d3da107.wav", "music-84s-78724d8e82f1.wav"]
const RATE := 22050
var day := 0
var gain := 0.55
var talking := false
var level := 0.0
var scene_gain := 1.0
var bed := AudioStreamPlayer.new()
var fx := AudioStreamPlayer.new()
var files := {}
var event_id := ""
var cues := {}
var selected := ""

func _ready() -> void:
	add_child(bed)
	add_child(fx)
	fx.max_polyphony = 1
	bed.volume_db = -80.0
	set_process(true)

func _track(night: int) -> AudioStream:
	if files.has(night):
		return files[night]
	var slot := "night%02d.wav" % night
	var paths := ["user://music/" + slot, "user://music/" + ORIGINAL[night]]
	if not OS.has_feature("editor"):
		var folder := OS.get_executable_path().get_base_dir().path_join("music")
		paths.append(folder.path_join(slot))
		paths.append(folder.path_join(ORIGINAL[night]))
	for path in paths:
		if FileAccess.file_exists(path):
			var raw := AudioStreamWAV.load_from_file(path)
			if raw and raw.get_length() > 0.1:
				raw.loop_begin = 0
				raw.loop_end = roundi(raw.get_length() * raw.mix_rate)
				raw.loop_mode = AudioStreamWAV.LOOP_FORWARD
				files[night] = raw
				return raw
	for name_tag in [slot, ORIGINAL[night]]:
		var packed := "res://audio/music/" + str(name_tag)
		if ResourceLoader.exists(packed):
			var imported: AudioStreamWAV = load(packed)
			if imported:
				imported.loop_mode = AudioStreamWAV.LOOP_FORWARD
				imported.loop_begin = 0
				imported.loop_end = roundi(imported.get_length() * imported.mix_rate)
				files[night] = imported
				return imported
	return null

func description() -> String:
	if day == 0:
		return "此夜未配置音轨"
	var state := "循环" if bed.stream else "未装入乐曲"
	return "第 %d 夜   《%s》  ·  %s" % [day, TITLES[day], state]

func set_cue(night: int, id: String) -> void:
	if night not in [1, 2]:
		day = 0
		event_id = ""
		fx.stop()
		bed.stop()
		bed.stream = null
		level = 0.0
		return
	if night != day:
		fx.stop()
		bed.stop()
		level = 0.0
		day = night
		bed.stream = _track(day)
		bed.volume_db = -80.0
		if bed.stream:
			bed.play()
	event_id = id
	scene_gain = 1.0
	var event := ""
	if id in ["pro_1", "d02_open1", "pro_2"] or id.ends_with("_open"):
		event = "door"
	elif id == "kessler_d2_quota1":
		event = "sealed"
	elif id == "robot_activate_a":
		event = "bypass"
	elif id.begins_with("robot_"):
		scene_gain = 0.38
	elif id.begins_with("radio_"):
		scene_gain = 0.13
		if id == "radio_1":
			event = "tune"
	elif id.ends_with("camp") or id.ends_with("day_end"):
		scene_gain = 0.42
		event = "relay"
	elif id.ends_with("_ok") or id.ends_with("_bad"):
		event = "glass"
	elif id.begins_with("pro_t") or id.ends_with("_order"):
		event = "terminal"
	selected = event
	if event != "" and gain > 0.0 and DisplayServer.get_name() != "headless":
		var key := "%d%s" % [day,event]
		if not cues.has(key):
			cues[key] = signal_sound(event, day)
		fx.stream = cues[key]
		fx.volume_db = linear_to_db(gain * 0.6)
		fx.play()

func _process(delta: float) -> void:
	if day == 0:
		return
	var goal := gain * 0.48 * scene_gain * (0.32 if talking else 1.0)
	level = lerpf(level, goal, 1.0 - exp(-delta * (19.0 if goal < level else 2.2)))
	bed.volume_db = linear_to_db(maxf(0.00001,level))
	fx.volume_db = linear_to_db(maxf(0.00001,gain * 0.6))

# Real-time game feedback: different transducers for the two shifts.
# Each partial is a damped mechanical mode with its own onset and decay.
static func signal_sound(event: String, shift: int) -> AudioStreamWAV:
	var tones := []
	var noise := 0.0
	var seconds := 0.42
	match event:
		"door":
			tones = [[0,135,0.16,33],[0.058,shift_hz(shift),0.19,8],[0.058,1833,0.034,20],[0.14,212,0.08,35]]
			noise = 0.12
			seconds = 0.68
		"sealed":
			tones = [[0,180,0.23,15],[0,358,0.11,22],[0.18,180,0.22,13],[0.18,359,0.12,25]]
			noise = 0.09
			seconds = 0.61
		"bypass":
			tones = [[0.0,shift_hz(shift),0.125,27],[0.042,121,0.20,11],[0.1,67,0.18,9],[0.045,2912,0.03,34]]
			noise = 0.17
			seconds = 0.77
		"tune":
			tones = [[0.03,1478,0.046,13],[0.085,1560,0.045,16],[0.16,740,0.045,17]]
			noise = 0.38
			seconds = 0.62
		"glass":
			tones = [[0,139,0.32,40],[0.006,1317,0.13,10],[0.006,2224,0.055,8],[0.01,3457,0.05,21],[0.07,280,0.06,30]]
			noise = 0.15
			seconds = 0.65
		"terminal":
			tones = [[0,shift_hz(shift)*1.5,0.115,31],[0,2300,0.026,55]]
			seconds = 0.16
		_:
			tones = [[0,185,0.2,44],[0.064,133,0.23,35]]
			noise = 0.29
	var rng := RandomNumberGenerator.new()
	rng.seed = 1971 + shift
	var samples := PackedFloat32Array()
	samples.resize(roundi(seconds * RATE))
	for tone in tones:
		var start := roundi(float(tone[0]) * RATE)
		var freq := TAU * float(tone[1])
		var amp := float(tone[2])
		var decay := float(tone[3])
		for i in range(start, samples.size()):
			var t := float(i - start)/RATE
			samples[i] += sin(freq*t) * amp * exp(-decay*t)
	var pcm := PackedByteArray()
	pcm.resize(samples.size()*2)
	var old := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		var envelope := minf(1.0,minf(t*600.0,(seconds-t)*50.0))
		var white := rng.randf_range(-1.0,1.0)
		var hiss := (white-old)*noise*exp(-(10.0 if event == "tune" else 83.0)*t)
		old = 0.73*old+0.27*white
		pcm.encode_s16(i*2,roundi(clampf(samples[i]+hiss,-0.95,0.95)*envelope*32767.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = pcm
	return clip

static func shift_hz(shift: int) -> float:
	return 734.0 if shift == 1 else 587.0
