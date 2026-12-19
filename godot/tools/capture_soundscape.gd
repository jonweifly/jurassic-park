extends SceneTree
## Monitor the game mixer itself. A fixed route and clock keep both takes comparable.
const RATE := 60
const LENGTH := 26
var w: Node
var start: Vector3
var water: Vector3
var bank: Vector3
var raptor: Node3D
var rex: Node3D
var played := {}

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var out := "res://captures/soundscape/after.wav"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	preload("res://scripts/preferences.gd").file_path = "user://soundscape/preferences.cfg"
	preload("res://scripts/save_store.gd").directory = "user://soundscape"
	w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.sound.set_process(false)
	w.encounter.set_process(false)
	w.start_session(1500, "standard", 361)
	w.hud.hide()
	start = w.hero.position
	var best := INF
	for i in 128 * 128:
		var cell := Vector2i(i % 128, i / 128)
		var p: Vector3 = w.board.point(cell)
		if not w.board.is_open(cell): continue
		if w.board.layout.wading_at(p.x, p.z) and p.distance_to(start) < best:
			best = p.distance_to(start)
			water = p
		elif w.scenery.biomes and w.scenery.biomes.coast[i] <= 4: bank = p
	if best == INF or bank == Vector3.ZERO:
		push_error("The organic island route needs a shore and a ford")
		quit(1)
		return
	for d in w.dinosaurs: d.hide()
	raptor = w.spawn_dinosaur(start, "raptor")
	rex = w.spawn_dinosaur(start, "alpha_trex")
	for d in [raptor, rex]:
		d.hide()
		d.set_meta("ai_target_kind", "hero")
		d.set_meta("ai_state", "alert")
	w.sound.levels = {"Master":0.8, "Effects":0.85, "Ambience":0.7}
	w.sound.muted = false
	w.sound.apply_levels()
	for voice in w.sound.voices: voice.stop()
	for layer in w.sound.loops.values(): layer.play()
	for i in RATE: w.sound._process(1.0 / RATE)
	await create_timer(.45).timeout
	var capture := AudioEffectCapture.new()
	capture.buffer_length = LENGTH + 2
	var index := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, capture)
	var hz := int(AudioServer.get_mix_rate())
	var tick := 0
	var deadline := Time.get_ticks_msec() + 40000
	while capture.get_frames_available() < hz * LENGTH:
		if Time.get_ticks_msec() > deadline:
			push_error("No active audio driver or mixer overrun")
			quit(1)
			return
		while tick * hz <= capture.get_frames_available() * RATE and tick < LENGTH * RATE:
			scene(tick)
			tick += 1
		await process_frame
	print("Played variants ", w.sound.variant_cursors)
	var frames := capture.get_buffer(hz * LENGTH)
	AudioServer.remove_bus_effect(0, index)
	w.free()
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.stereo = true
	wave.mix_rate = hz
	var pcm := PackedByteArray()
	pcm.resize(4 * frames.size())
	var peak := 0.0
	for i in frames.size():
		var pair := frames[i]
		peak = maxf(peak, maxf(absf(pair.x), absf(pair.y)))
		pcm.encode_s16(4 * i, roundi(clampf(pair.x, -1, 1) * 32767))
		pcm.encode_s16(4 * i + 2, roundi(clampf(pair.y, -1, 1) * 32767))
	wave.data = pcm
	print("Events ", played)
	var error := wave.save_to_wav(out)
	print("MIX ", out, " samples=", frames.size(), " peak=", peak, " dropped=", capture.get_discarded_frames(), " result=", error)
	quit(0 if error == OK and peak > .02 and peak < 1 and capture.get_discarded_frames() == 0 else 1)

func move_actor(actor: Node3D, at: Vector3, speed: float) -> void:
	# Short lanes in the centre of actual grass, bank and ford cells.
	actor.position = at
	actor.current_speed = speed
	actor.travelled += speed / RATE
	actor.route = PackedVector3Array([at + Vector3.BACK]) if speed > 0 else PackedVector3Array()
	var state := "walk" if speed > 0 else "idle"
	var rate: float = speed / actor.visual.locomotion_reference_speed(state, speed) if speed > 0 else 1.0
	actor.play_animation(state, rate / RATE)
	actor.visual.locomotion(speed, 1.0 / RATE)
	w.vision.visible_cells[w.board.cell_at(at)] = true

func scene(tick: int) -> void:
	var t := float(tick) / RATE
	w.session.elapsed = 100 + t
	w.night = t >= 9.8
	w.weather.rain = smoothstep(13, 17, t) * (1.0 - smoothstep(22, 25, t))
	w.weather.wind = .16 + .68 * w.weather.rain
	var origin := water if t >= 4.5 and t < 6.5 else (bank if t >= 2.8 and t < 4.5 else start)
	var speed := (3.4 if t >= 4.5 else 5.0) if t >= .4 and t < 6.5 else 0.0
	var lane := fposmod((t - .4) * speed, 1.0) - .5 if speed > 0 else 0.0
	w.camera_focus = origin
	move_actor(w.hero, origin + Vector3.BACK * lane, speed)
	var side: Vector3 = w.camera.global_basis.x
	if t >= 10 and t < 14.2:
		raptor.show()
		var range_m := maxf(2.0, 13.0 - (t - 10.0) * 5.0)
		move_actor(raptor, start + side * range_m, 5.0 if range_m > 2.0 else 0.0)
	elif t >= 14.2: raptor.hide()
	if t >= 15 and t < 25:
		rex.show()
		var range_m := maxf(2.4, 19.0 - (t - 15.0) * 3.6)
		move_actor(rex, start - side * range_m, 3.6 if range_m > 2.4 else 0.0)
	elif t >= 25: rex.hide()
	match tick:
		408, 451: w.sound.play_at("chop", start)
		493: w.sound.play_at("deposit", start)
		535: w.sound.play_at("hammer", start)
		566: w.sound.play_at("mine", start)
		735:
			raptor.swing = 1.0
			w.sound.play_at("hit", start)
		741: raptor.swing = 0.0
		792: w.sound.play_at("shot", start)
		1206: w.sound.play_dinosaur(rex, true)
		1245: w.sound.play_at("hit", start)
	w.encounter._process(1.0 / RATE)
	w.sound._process(1.0 / RATE)
	for key in w.sound.cooldowns:
		if is_equal_approx(w.sound.cooldowns[key], .07):
			played[key] = played.get(key, 0) + 1
