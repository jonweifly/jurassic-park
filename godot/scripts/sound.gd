extends Node
## Audio uses the camera's ground focus, avoiding isometric-camera height falloff.
const FILES = ["click", "ready", "deposit", "complete", "warning", "rescue", "won", "lost", "chop", "hammer", "mine", "step", "shot", "bow", "electric", "gate", "hit", "roar", "collapse", "surf", "brook", "fire", "generator"]
const VARIANT_FILES = [
	"click_soft", "click_confirm", "ready_2", "deposit_2", "complete_2", "warning_2", "rescue_2", "won_2", "lost_2",
	"chop_2", "hammer_2", "mine_2", "step_2", "step_3", "shot_2", "bow_2", "electric_2", "gate_2", "hit_2", "roar_2", "collapse_2"
]
const ENVIRONMENT_FILES = ["small_raptor_call_1","small_raptor_call_2","raptor_call_1","raptor_call_2","young_trex_call_1","young_trex_call_2","trex_call_1","trex_call_2","wind_breeze","wind_gale","rain","thunder_1","thunder_2","thunder_crack","thunder_roll","jungle_day","jungle_night"]
const FOLEY = [
	"step_grass", "step_grass_2", "step_grass_3", "step_water", "step_water_2", "step_water_3",
	"rex_stomp", "rex_stomp_2", "rex_breath", "rex_breath_2",
	"raptor_step", "raptor_step_2", "raptor_hiss", "raptor_hiss_2"
]
const LOOP_FILES = ["surf","brook","fire","generator","wind_breeze","wind_gale","rain","jungle_day","jungle_night"]
const VARIANT_GROUPS := {
	"click": ["click", "click_soft", "click_confirm"],
	"ready": ["ready", "ready_2"],
	"deposit": ["deposit", "deposit_2"],
	"complete": ["complete", "complete_2"],
	"warning": ["warning", "warning_2"],
	"rescue": ["rescue", "rescue_2"],
	"won": ["won", "won_2"],
	"lost": ["lost", "lost_2"],
	"chop": ["chop", "chop_2"],
	"hammer": ["hammer", "hammer_2"],
	"mine": ["mine", "mine_2"],
	"step": ["step", "step_2", "step_3"],
	"step_grass": ["step_grass", "step_grass_2", "step_grass_3"],
	"step_water": ["step_water", "step_water_2", "step_water_3"],
	"rex_stomp": ["rex_stomp", "rex_stomp_2"],
	"rex_breath": ["rex_breath", "rex_breath_2"],
	"raptor_step": ["raptor_step", "raptor_step_2"],
	"raptor_hiss": ["raptor_hiss", "raptor_hiss_2"],
	"shot": ["shot", "shot_2"],
	"bow": ["bow", "bow_2"],
	"electric": ["electric", "electric_2"],
	"gate": ["gate", "gate_2"],
	"hit": ["hit", "hit_2"],
	"roar": ["roar", "roar_2"],
	"collapse": ["collapse", "collapse_2"]
}
const ALL_FILES = FILES + VARIANT_FILES + ENVIRONMENT_FILES + FOLEY
const DinosaurAudio = preload("res://scripts/dinosaur_audio.gd")
const AirliftAudio = preload("res://scripts/airlift_audio.gd")
var dinosaur_audio: RefCounted
var airlift_audio: AirliftAudio
var panners: Array[AudioEffectPanner] = []
const SETTINGS = "user://audio.cfg"
var world: Node
var streams: Dictionary = {}
var voices: Array[AudioStreamPlayer] = []
var loops: Dictionary = {}
var cooldowns: Dictionary = {}
var variant_cursors: Dictionary = {}
var levels := {"Master": 0.8, "Ambience": 0.7, "Effects": 0.85}
var muted := false
var previous_phase := "playing"
var previous_hp := 150.0
var footsteps := preload("res://scripts/footstep_audio.gd").new()
var tracking := {}
var duck := 1.0
var settings_path := SETTINGS
var output_enabled := true

func _ready() -> void:
	# Dummy audio never mixes in headless gameplay tests. Validate sound with audio_test.gd.
	output_enabled = DisplayServer.get_name() != "headless"
	var has_limiter := false
	for i in range(AudioServer.get_bus_effect_count(0)):
		if AudioServer.get_bus_effect(0, i).resource_name == "GamePeakLimiter": has_limiter = true
	if not has_limiter:
		var limiter := AudioEffectLimiter.new()
		limiter.resource_name = "GamePeakLimiter"
		limiter.ceiling_db = -1.0
		AudioServer.add_bus_effect(0, limiter)
	for bus_name in ["Ambience", "Effects", "Interface"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	dinosaur_audio = DinosaurAudio.new(self)
	for key in ALL_FILES:
		var stream: AudioStreamWAV = load("res://assets/audio/%s.wav" % key).duplicate()
		if key in LOOP_FILES:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		streams[key] = stream
	for i in range(16):
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)
		var bus_name := "Position_%02d" % i
		var index := AudioServer.get_bus_index(bus_name)
		if index < 0:
			AudioServer.add_bus()
			index = AudioServer.bus_count-1
			AudioServer.set_bus_name(index,bus_name)
			AudioServer.set_bus_send(index,"Effects")
			AudioServer.add_bus_effect(index,AudioEffectPanner.new())
		panners.append(AudioServer.get_bus_effect(index,0))
	for key in LOOP_FILES:
		var player := AudioStreamPlayer.new()
		player.stream = streams[key]
		player.bus = "Ambience"
		player.volume_db = -60
		add_child(player)
		loops[key] = player
		if output_enabled: player.play()
	var config := ConfigFile.new()
	if config.load(settings_path) == OK:
		for key in levels: levels[key] = clampf(float(config.get_value("volume", key, levels[key])), 0, 1)
		muted = bool(config.get_value("volume", "muted", false))
	apply_levels()
	# Audible feedback also exists before the start-duration dialog is dismissed.
	play_ui("ready")

func apply_levels() -> void:
	for key in levels:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(key), linear_to_db(maxf(0.0001, levels[key])))
	AudioServer.set_bus_mute(0, muted or levels.Master <= 0)

func save_settings() -> void:
	var config := ConfigFile.new()
	for key in levels: config.set_value("volume", key, levels[key])
	config.set_value("volume", "muted", muted)
	config.save(settings_path)

func set_level(key: String, value: float) -> void:
	levels[key] = clampf(value, 0, 1)
	apply_levels()
	save_settings()

func set_muted(value: bool) -> void:
	muted = value
	apply_levels()
	save_settings()

func play_ui(key: String) -> void:
	var level := -13.0 if key in ["click", "ready", "complete"] else -9.0
	play_voice(next_variant(key), "Interface", level, false, 0.0, key)

func next_variant(key: String) -> String:
	var group: Array = VARIANT_GROUPS.get(key, [])
	if group.is_empty(): return key
	var cursor := int(variant_cursors.get(key, 0))
	variant_cursors[key] = (cursor + 1) % group.size()
	return group[cursor]

func audible(position: Vector3) -> bool:
	if not is_instance_valid(world): return false
	var distance := Vector2(position.x - world.camera_focus.x, position.z - world.camera_focus.z).length()
	if distance >= 32: return false
	# Hidden actions do not leak enemy positions through sound.
	return not world.vision or world.vision.is_visible(world.board.cell_at(position))

func play_at(key: String, position: Vector3, gain_db: float = 0.0, priority: bool = false) -> void:
	if world.coop: world.coop.effect("sound", [key, position, gain_db, priority])
	play_local(key, position, gain_db, priority)

func placement(at: Vector3) -> Vector2:
	var offset: Vector3 = at - world.camera_focus
	var distance := Vector2(offset.x, offset.z).length()
	return Vector2(clampf(offset.dot(world.camera.global_basis.x) / 16.0, -.8, .8),
			linear_to_db(maxf(.001, 1.0 - distance / 32.0)))

func play_local(key: String, at: Vector3, gain_db: float, priority: bool = false, pitch: float = 1.0, throttle: String = "", follow: Node3D = null) -> void:
	if not audible(at): return
	var mix := placement(at)
	var voice := play_voice(next_variant(key), "Effects", -5.0 + gain_db + mix.y, priority,
			mix.x, key if throttle.is_empty() else throttle, pitch)
	if voice and follow:
		tracking[voice] = {"actor": weakref(follow), "gain": -5.0 + gain_db, "pan": panners[voices.find(voice)]}

func update_sources(dt: float) -> void:
	# A sustained roar can cross the entire screen. Stop following in fog.
	for voice in tracking.keys():
		var record: Dictionary = tracking[voice]
		var actor: Node3D = record.actor.get_ref()
		if not voice.playing or not actor or actor.health <= 0 or not actor.visible or not audible(actor.position):
			voice.stop()
			tracking.erase(voice)
			continue
		var mix := placement(actor.position)
		var blend := 1.0 - exp(-18.0 * dt)
		record.pan.pan = lerpf(record.pan.pan, mix.x, blend)
		voice.volume_db = lerpf(voice.volume_db, record.gain + mix.y, blend)

func play_dinosaur(d: Node3D, attack: bool = false) -> void:
	if world.coop: world.coop.effect("dinosaur",[d.get_meta("save_id",-1),attack])
	dinosaur_audio.cue(d,attack)

func play_decoy(position: Vector3) -> void:
	if not output_enabled or not world.started or world.paused or not world.session.island_run.has("airlift"): return
	if not streams.has("decoy"): streams.decoy = AirliftAudio.decoy()
	# Confirm the remote command even when the camp is beyond line of sight.
	var offset: Vector3 = position - world.camera_focus
	var pan := clampf(offset.dot(world.camera.global_basis.x) / 22.0, -0.48, 0.48)
	play_voice("decoy", "Effects", -12.0, true, pan)

func play_voice(key: String, bus_name: String, gain_db: float, priority: bool = false, pan: float = 0.0, cooldown_key: String = "", pitch: float = 1.0) -> AudioStreamPlayer:
	var throttle_key := cooldown_key if not cooldown_key.is_empty() else key
	if not output_enabled or not streams.has(key) or cooldowns.get(throttle_key, 0.0) > 0: return null
	var slot := -1
	for i in voices.size():
		var candidate := voices[i]
		if not candidate.playing:
			slot = i
			break
		if priority and slot < 0 and not candidate.get_meta("priority", false) and candidate.bus != "Interface": slot = i
	if slot < 0: return null
	var voice := voices[slot]
	tracking.erase(voice)
	voice.stream = streams[key]
	voice.set_meta("priority", priority)
	voice.set_meta("gameplay", bus_name == "Effects" or key.begins_with("thunder_"))
	panners[slot].pan = pan
	voice.bus = "Position_%02d" % slot if bus_name == "Effects" else bus_name
	voice.volume_db = gain_db
	voice.pitch_scale = pitch
	voice.play()
	cooldowns[throttle_key] = .07
	return voice

func _process(dt: float) -> void:
	for key in cooldowns: cooldowns[key] = maxf(0, cooldowns[key] - dt)
	if not is_instance_valid(world) or not is_instance_valid(world.hero): return
	var active: bool = world.started and not world.presentation_paused() and world.session.phase in ["playing", "evacuate"]
	if active:
		update_sources(dt)
		dinosaur_audio.update(dt)
		if output_enabled: footsteps.update(self)
	var ambience_gain := 1.0 if active or not world.started else 0.3
	var rain: float = world.weather.rain if world.weather else 0.0
	var wind: float = world.weather.wind if world.weather else 0.16
	var priority := voices.any(func(v): return v.playing and v.get_meta("priority", false))
	var pressure: float = dinosaur_audio.pressure if active else 0.0
	var crowd: float = world.encounter.tension if world.encounter and active else 0.0
	var target := (.58 if priority else 1.0) * (1.0 - .28 * maxf(pressure, crowd))
	duck = lerpf(duck, target, 1.0 - exp(-dt * (15.0 if target < duck else 1.8)))
	if output_enabled and world.started and world.session.island_run.has("airlift"):
		if not airlift_audio:
			airlift_audio = AirliftAudio.new()
			add_child(airlift_audio)
		airlift_audio.update(world, dt, duck)
	elif airlift_audio:
		airlift_audio.stop()
	# Wildlife recedes before a close predator. Keep weather and water as spatial anchors.
	var bed := ambience_gain * duck
	var wildlife := bed * (.91 - .60 * pressure) * (1.0 - .68 * rain)
	set_loop("jungle_day", wildlife if not world.night else 0.0, dt)
	set_loop("jungle_night", wildlife if world.night else 0.0, dt)
	set_loop("wind_breeze", bed * (.18 + wind * .12), dt)
	set_loop("wind_gale", bed * maxf(0, wind - .3) * .75, dt)
	set_loop("rain", bed * rain * .79, dt)
	var coast := 0.0
	var stream := 0.0
	var biomes: RefCounted = world.scenery.biomes if world.scenery else null
	var cell: Vector2i = world.board.cell_at(world.camera_focus)
	if biomes and world.board.inside(cell):
		var i := cell.y * 128 + cell.x
		coast = 1.0 - smoothstep(1.0, 23.0, biomes.coast[i])
		stream = 1.0 - smoothstep(.0, 13.0, biomes.stream[i])
	set_loop("surf", bed * coast * .72, dt)
	set_loop("brook", bed * stream * .64, dt)
	var fire_gain := 0.0
	var generator_gain := 0.0
	if active:
		for b in world.session.buildings:
			if b.hp <= 0 or b.remaining > 0 or b.kind not in ["fire", "generator"]: continue
			var p: Vector3 = world.board.point(b.cell)
			var distance := Vector2(p.x - world.camera_focus.x, p.z - world.camera_focus.z).length()
			var gain := maxf(0, 1.0 - distance / 17.0)
			if b.kind == "fire": fire_gain = maxf(fire_gain, gain)
			else: generator_gain = maxf(generator_gain, gain * 0.45)
	set_loop("fire", fire_gain * bed * .64, dt)
	set_loop("generator", generator_gain * bed * .52, dt)
	if previous_phase != world.session.phase:
		previous_phase = world.session.phase
		if previous_phase in ["won", "lost"]: play_ui(previous_phase)
		elif previous_phase == "evacuate": play_ui("rescue")
	if world.hero.health < previous_hp: play_at("hit", world.hero.position)
	previous_hp = world.hero.health
	for voice in voices:
		if voice.get_meta("gameplay",false): voice.stream_paused = not active

func set_loop(key: String, gain: float, dt: float) -> void:
	var player: AudioStreamPlayer = loops[key]
	# Interpolate amplitude, so a crossfade never dips through the dB floor.
	var blend := 1.0 - exp(-dt * (6.0 if gain < db_to_linear(player.volume_db) else 3.0))
	var level := lerpf(db_to_linear(player.volume_db), gain, blend)
	player.volume_db = linear_to_db(maxf(.00001, level))

func _exit_tree() -> void:
	for player in voices + loops.values():
		player.stop()
		player.stream = null
	streams.clear()
