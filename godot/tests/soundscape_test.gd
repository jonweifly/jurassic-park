extends SceneTree
## Native integration. Drive actor animation, listener, fog and mixer together.
const Footsteps = preload("res://scripts/footstep_audio.gd")
var checks := 0
var failures := 0
var w: Node
var sound: Node
var capture := AudioEffectCapture.new()

func _initialize() -> void: call_deferred("run")

func expect(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func advance(seconds: float) -> void:
	for i in roundi(seconds * 60):
		w.session.elapsed += 1.0 / 60
		sound._process(1.0 / 60)

func listen() -> Vector2:
	await create_timer(.075).timeout
	capture.clear_buffer()
	await create_timer(.21).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	var energy := Vector2.ZERO
	for frame in frames: energy += frame * frame
	energy /= maxi(1, frames.size())
	return Vector2(sqrt(energy.x), sqrt(energy.y))

func run() -> void:
	w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.encounter.set_process(false)
	w.start_session(1500, "standard", 361)
	sound = w.sound
	sound.set_process(false)
	var levels: Dictionary = sound.levels.duplicate()
	var mute: bool = sound.muted
	sound.muted = false
	sound.levels = {"Master":.8, "Ambience":.7, "Effects":.85}
	sound.apply_levels()
	for v in sound.voices: v.stop()
	var fx = sound.dinosaur_audio
	var foot = sound.footsteps
	var hero = w.hero
	var start: Vector3 = hero.position
	var seed_state: int = w.rng.state
	w.camera_focus = start
	for d in w.dinosaurs: d.hide()
	w.vision.update()
	w.night = false
	advance(1)
	var sites := {}
	for i in 128 * 128:
		var c := Vector2i(i % 128, i / 128)
		if not w.board.is_open(c): continue
		var p: Vector3 = w.board.point(c)
		var key := Footsteps.surface(w, p)
		if key == "step_grass" and w.scenery.biomes.coast[i] > 25: sites.grass = p
		if w.board.layout.wading_at(p.x, p.z): sites.water = p
		if w.scenery.biomes.coast[i] <= 4.0 and key == "step": sites.beach = p
		if sites.size() == 3: break
	expect(sites.size() == 3, "Find three walkable surfaces on the live island")
	if sites.size() != 3:
		quit(1)
		return
	for key in ["grass", "beach", "water"]:
		hero.position = sites[key]
		w.camera_focus = hero.position
		w.vision.update()
		advance(.5)
		if key == "beach": expect(sound.loops.surf.volume_db > -10, "Surf rises at the shore")
		if key == "grass": expect(sound.loops.surf.volume_db < -20, "Surf recedes inland")
		hero.play_animation("walk", 0.0)
		var player: AnimationPlayer = hero.visual.player
		var initial: int = foot.serial
		var sample := {"grass":"step_grass", "beach":"step", "water":"step_water"}[key] as String
		for phase in [.02, .09, .21, .49, .56, .81, .99]:
			player.seek(phase * player.current_animation_length, true)
			advance(.09)
			if phase == .09:
				expect(sound.voices.any(func(v): return v.playing and v.stream == sound.streams[sample]), "First heel contact on " + key)
		expect(foot.serial == initial + 2, "One event per foot in a full " + key + " cycle")
		advance(.65)
		expect(foot.serial == initial + 2, "A held pose emits no ticking sound")
		hero.play_animation("idle", .05)
		advance(.2)
		for v in sound.voices: v.stop()
	hero.position = start
	w.camera_focus = start
	w.vision.update()
	hero.route = PackedVector3Array([start + Vector3(0,0,6)])
	var prior: int = foot.serial
	for i in 100:
		hero.advance(1.0 / 60)
		advance(1.0 / 60)
	expect(foot.serial - prior in range(4, 7), "Six-metre run follows animated steps")
	var still: int = foot.serial
	advance(1)
	expect(foot.serial == still and hero.route.is_empty(), "Stopping silences footsteps")
	hero.position = start
	w.vision.update()
	for v in sound.voices: v.stop()
	expect(w.rng.state == seed_state, "Footsteps and camera never perturb gameplay RNG")
	# AI registration samples its wander clock once at spawn.
	var rex: Node3D = w.spawn_dinosaur(start, "alpha_trex")
	seed_state = w.rng.state
	rex.set_meta("ai_target_kind", "hero")
	rex.show()
	var right: Vector3 = w.camera.global_basis.x
	rex.position = start - right * 12
	w.vision.visible_cells[w.board.cell_at(rex.position)] = true
	advance(.15)
	rex.position += right
	w.vision.visible_cells[w.board.cell_at(rex.position)] = true
	advance(.2)
	expect(fx.contacts == 1 and fx.cue_count == 0, "The first step precedes the alpha call")
	var initial_bed: float = sound.loops.jungle_day.volume_db
	advance(1.3)
	expect(fx.cue_count == 1 and sound.tracking.size() == 1, "Delayed roar owns one tracking voice")
	expect(fx.gap > sound.streams[fx.last_key].get_length(), "Lower pitch accounts for a longer call")
	expect(fx.contacts == 1, "No footsteps while standing")
	var index := AudioServer.get_bus_effect_count(0)
	capture.buffer_length = 1.0
	AudioServer.add_bus_effect(0, capture)
	var left := await listen()
	rex.position = start + right * 10
	w.vision.visible_cells[w.board.cell_at(rex.position)] = true
	advance(.4)
	var crossed := await listen()
	print("MOVING REX RMS ", left, " -> ", crossed)
	expect(left.x > left.y * 1.8 and crossed.y > crossed.x * 1.8, "Ongoing roar moves through the stereo field")
	rex.position = start + right * 3
	w.vision.visible_cells[w.board.cell_at(rex.position)] = true
	advance(.6)
	expect(sound.loops.jungle_day.volume_db < initial_bed - 4, "Near predator creates a lull in wildlife")
	var remaining: float = fx.gap
	w.paused = true
	sound._process(.5)
	expect(fx.gap == remaining and sound.tracking.keys().all(func(v): return v.stream_paused), "Pausing holds threat timing and voices")
	w.paused = false
	advance(.1)
	w.vision.visible_cells.clear()
	advance(.1)
	expect(sound.tracking.is_empty(), "Fog stops tracked spatial detail")
	advance(7)
	expect(fx.cue_count == 1 and fx.pressure < .01 and fx.contacts == 1, "No pressure or repeated calls from fog")
	expect(sound.loops.jungle_day.volume_db > initial_bed, "Forest recovers after danger")
	w.vision.visible_cells[w.board.cell_at(rex.position)] = true
	advance(.2)
	expect(sound.voices.any(func(v): return v.playing and v.stream == sound.streams.rex_breath), "Close exhale fits the gap between calls")
	expect(w.rng.state == seed_state, "Predator mixing never perturbs gameplay RNG")
	sound.levels = levels
	sound.muted = mute
	sound.apply_levels()
	AudioServer.remove_bus_effect(0, index)
	w.free()
	await create_timer(.1).timeout
	print("SOUNDSCAPE: ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
