extends SceneTree
## Run with a native audio driver to include the master-bus stereo samples.
const AirliftAudio = preload("res://scripts/airlift_audio.gd")
var checks := 0
var failures := 0
var capture := AudioEffectCapture.new()

func _initialize() -> void: call_deferred("run")

func expect(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func listen() -> Vector2:
	await create_timer(0.12).timeout
	capture.clear_buffer()
	await create_timer(0.28).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	var rms := Vector2.ZERO
	for frame in frames: rms += frame * frame
	rms /= maxi(1, frames.size())
	return Vector2(sqrt(rms.x), sqrt(rms.y))

func run() -> void:
	var loop := AirliftAudio.rotor()
	var alarm := AirliftAudio.decoy()
	expect(loop.loop_mode == AudioStreamWAV.LOOP_FORWARD and loop.loop_end == loop.data.size() / 2, "PCM loop covers the full waveform")
	expect(loop.get_length() >= 2.0 and loop.data == AirliftAudio.rotor().data, "Rotor is deterministic")
	expect(alarm.get_length() > 0.5 and alarm.get_length() < 1.0 and alarm.loop_mode == AudioStreamWAV.LOOP_DISABLED, "Alarm is a short one-shot")
	if DisplayServer.get_name() == "headless":
		print("AIRLIFT AUDIO PCM: ", checks, " checks, ", failures, " failures. Run natively for mixer tests.")
		quit(1 if failures else 0)
		return
	var w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	var sound = w.sound
	sound.set_process(false)
	var original_levels: Dictionary = sound.levels.duplicate()
	var original_mute: bool = sound.muted
	sound.muted = false
	sound.levels = {"Master":0.8, "Effects":0.85, "Ambience":0.7}
	sound.apply_levels()
	w.start_session(1500, "standard", 361)
	var s = w.session
	var rng: int = w.rng.state
	for player in sound.loops.values() + sound.voices: player.stop()
	var index := AudioServer.get_bus_effect_count(0)
	capture.buffer_length = 1.0
	AudioServer.add_bus_effect(0, capture)
	sound._process(0.2)
	var rotor = sound.airlift_audio
	expect(not rotor.playing, "Opening is quiet")
	# Initial shader compilation can outlast the short alarm in the audio thread.
	await create_timer(0.5).timeout
	var right: Vector3 = w.camera.global_basis.x
	sound.play_decoy(w.camera_focus + right * 128.0)
	expect(sound.voices.any(func(v): return v.playing and v.stream == sound.streams.decoy), "Remote camp alarm is audible")
	var horn := await listen()
	expect(horn.y > 0.01 and horn.y > horn.x * 1.3, "Camp horn reaches right channel")
	print("REMOTE DECOY RMS ", horn)
	for voice in sound.voices: voice.stop()
	s.elapsed = s.duration - 3.0
	s.island_run.airlift.site = 0
	w.camera_focus = w.extraction
	sound._process(1.0)
	var incoming: float = rotor.volume_db
	expect(rotor.playing and rotor.pitch_scale > 1.0, "Approach is audible through fog")
	w.hero.position = w.extraction
	w.vision.update()
	w.airlift_visual.update(0.0)
	sound._process(1.0)
	expect(rotor.pan_effect.pan < -0.20, "Visible aircraft drives pan before reaching H")
	s.phase = "evacuate"
	w.airlift_visual.update(0.0)
	sound.previous_phase = s.phase # Isolate rotor from the existing arrival chime.
	sound._process(1.0)
	var near: float = rotor.volume_db
	expect(near > incoming + 4.0 and rotor.pitch_scale == 1.0, "Rotor settles at H")
	w.camera_focus = w.extraction + right * 80.0
	sound._process(1.0)
	expect(rotor.volume_db < near - 12.0, "Distance attenuates the rotor")
	w.camera_focus = w.extraction + right * 15.0
	sound._process(1.0)
	expect(rotor.pan_effect.pan < -0.5, "Landing position determines pan")
	var hover := await listen()
	expect(hover.x > 0.005 and hover.x > hover.y * 1.8, "Hover reaches left channel")
	print("HOVER RMS ", hover)
	sound.levels.Effects = 0.0
	sound.apply_levels()
	var muted := await listen()
	expect(muted.length() < 0.0001, "Effects slider suppresses the engine")
	w.paused = true
	sound._process(0.1)
	expect(rotor.stream_paused, "Paused session freezes the rotor")
	w.paused = false
	sound._process(0.1)
	expect(not rotor.stream_paused, "Resume releases the rotor")
	s.phase = "won"
	w.airlift_visual.update(2.0)
	sound._process(1.0)
	expect(rotor.playing and rotor.pitch_scale > 1.0, "Aircraft lifts off during victory")
	w.airlift_visual.update(3.0)
	sound._process(1.0)
	expect(not rotor.playing, "Victory fade does not loop forever")
	s.phase = "evacuate"
	w.airlift_visual.update(0)
	w.paused = true
	sound._process(0.1)
	expect(not rotor.playing, "Paused evacuation restore is quiet")
	w.paused = false
	sound._process(0.2)
	expect(rotor.playing, "Mid-evacuation resume starts the rotor without an approach")
	s.phase = "lost"
	sound._process(0.2)
	expect(not rotor.playing, "Defeat stops the rotor")
	s.phase = "evacuate"
	s.island_run.erase("airlift")
	sound._process(0.2)
	expect(not rotor.playing, "Legacy save retains original soundscape")
	expect(w.rng.state == rng, "Sound never consumes combat RNG")
	sound.levels = original_levels
	sound.muted = original_mute
	sound.apply_levels()
	AudioServer.remove_bus_effect(0, index)
	w.free()
	await create_timer(0.15).timeout
	print("AIRLIFT AUDIO: ", checks, " checks, ", failures, " failures, device: ", AudioServer.output_device)
	quit(1 if failures else 0)
