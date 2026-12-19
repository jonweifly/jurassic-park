extends AudioStreamPlayer
## Original mono cues. Synthesise once, then let the mixer loop the PCM buffer.
const RATE := 12000
var pan_effect: AudioEffectPanner

func _ready() -> void:
	# Keep a sustained engine out of the interruptible combat voice pool.
	var index := AudioServer.get_bus_index("RescueRotor")
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, "RescueRotor")
		AudioServer.set_bus_send(index, "Effects")
		AudioServer.add_bus_effect(index, AudioEffectPanner.new())
	bus = "RescueRotor"
	pan_effect = AudioServer.get_bus_effect(index, 0)
	stream = rotor()
	volume_db = -80.0

func update(world: Node, dt: float, duck: float) -> void:
	var s = world.session
	var flight = world.airlift_visual
	var lead: float = s.duration - s.elapsed if s.phase == "playing" else 0.0
	if s.phase == "lost" or lead > flight.APPROACH or flight.departing >= 4.0:
		if playing: stop()
		return
	if world.presentation_paused():
		if playing: stream_paused = true
		return
	# The announced rescue site is audible from the jungle, even in fog.
	var aircraft: Node3D = flight.aircraft
	var source: Vector3 = aircraft.position if aircraft and aircraft.visible else world.extraction
	var offset: Vector3 = source - world.camera_focus
	var side := clampf(offset.dot(world.camera.global_basis.x) / 18.0, -0.66, 0.66)
	var incoming := smoothstep(0.0, flight.APPROACH, lead)
	var away := smoothstep(0.0, 4.0, flight.departing)
	var gain := 0.21 * (1.0 - incoming) * (1.0 - away) * duck
	gain /= 1.0 + offset.length_squared() / (25.0 * 25.0)
	var blend := 1.0 - exp(-dt * 9.0)
	pan_effect.pan = lerpf(pan_effect.pan, side, blend) if playing else side
	volume_db = lerpf(volume_db, linear_to_db(maxf(0.0001, gain)), blend)
	pitch_scale = 1.0 + 0.044 * incoming + 0.055 * sin(PI * away) - 0.07 * away
	if not playing: play()
	stream_paused = false

static func pcm(samples: PackedByteArray, loop: bool) -> AudioStreamWAV:
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = samples
	if loop:
		wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wave.loop_end = samples.size() / 2
	return wave

static func rotor() -> AudioStreamWAV:
	var noise := RandomNumberGenerator.new()
	noise.seed = 7325
	var bytes := PackedByteArray()
	var frames := RATE * 3
	bytes.resize(frames * 2)
	var low := 0.0
	var mid := 0.0
	var high := 0.0
	for i in frames:
		# Four blade passes per turn at 200 RPM. All partials
		# close on whole cycles, with a short taper on non-periodic downwash.
		var t := TAU * i / frames
		var beat := t * 40 + 0.11 * sin(t * 3) + 0.035 * sin(t * 9)
		var pulse := pow(0.5 + 0.5 * cos(beat), 4) * (0.89 + 0.11 * cos(beat * 0.5))
		var blades := sin(beat * 6) + 0.4 * sin(beat * 11) + 0.23 * sin(beat * 16)
		var turbine := 0.026 * sin(t * 2394 + 0.75 * sin(t * 5))
		var wind := noise.randf_range(-1.0, 1.0)
		low += (wind - low) * 0.024
		mid += (wind - mid) * 0.14
		high += (wind - high) * 0.62
		var wash := (mid - low) * (0.26 + 0.43 * pulse) + (high - mid) * (0.04 + 0.2 * pulse)
		var edge := minf(1, mini(i, frames - 1 - i) / 128.0)
		var sample := (0.08 + 0.47 * pulse) * blades + turbine + wash * edge
		bytes.encode_s16(i * 2, roundi(clampf(sample, -1.0, 1.0) * 31000))
	return pcm(bytes, true)

static func decoy() -> AudioStreamWAV:
	# Two rising horn bursts with soft edges, distinct from the rescue chime.
	var bytes := PackedByteArray()
	var burst := int(RATE * 0.36)
	bytes.resize(2 * burst * 2)
	for i in 2 * burst:
		var t := float(i % burst) / RATE
		var hz := 494.0 if i < burst else 659.0
		var phase := TAU * (hz + 95.0 * t) * t
		var gain := smoothstep(0.0, 0.013, t) * (1 - smoothstep(0.18, 0.31, t))
		var horn := sin(phase) + 0.21 * sin(phase * 2.0) + 0.14 * sin(phase * 3.0)
		bytes.encode_s16(i * 2, roundi(horn * gain * 13500))
	return pcm(bytes, false)
