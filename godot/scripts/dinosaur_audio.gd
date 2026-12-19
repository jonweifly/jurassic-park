extends RefCounted
## Only visible animals contribute. No simulation RNG or extra network events.
const Dinosaurs = preload("res://scripts/dinosaur_catalog.gd")
var sound: Node
var heard := {}
var last_seen := {}
var first_seen := {}
var serial := 0
var gap := 0.0
var last_key := ""
var cue_count := 0
var pressure := 0.0
var lead_id := -1
var previous := Vector3.ZERO
var distance_left := 0.0
var step_gap := 0.0
var breath_gap := 0.0
var contacts := 0

func _init(owner_sound: Node) -> void: sound = owner_sound

func cue(d: Node3D, attack: bool = false) -> bool:
	if not d.visible or not sound.audible(d.position) or d.health <= 0 or gap > 0: return false
	var id := d.get_instance_id()
	var now: float = sound.world.session.game_time()
	var kind: String = d.get_meta("species", "raptor")
	var recovery := 7.0 if kind in ["trex", "alpha_trex"] else 4.0
	if now - heard.get(id, -100.0) < (recovery if attack else 8.0): return false
	var species: String = Dinosaurs.spec(kind).audio
	last_key = "%s_call_%d" % [species, 1 + serial % 2]
	serial += 1
	cue_count += 1
	heard[id] = now
	var pitch := .895 if kind == "alpha_trex" else (.935 if kind == "elite_raptor" else 1.0)
	gap = maxf(2.2, sound.streams[last_key].get_length() / pitch + .25)
	var gain := -1.1 if species == "trex" else (-1.8 if species == "young_trex" else -2.5)
	sound.play_local(last_key, d.position, gain, true, pitch, "call", d)
	return true

func update(dt: float) -> void:
	gap = maxf(0, gap - dt)
	step_gap = maxf(0, step_gap - dt)
	breath_gap = maxf(0, breath_gap - dt)
	var world: Node = sound.world
	var now: float = world.session.game_time()
	var caller: Node3D
	var lead: Node3D
	var score := -INF
	var danger := 0.0
	var live := {}
	for d in world.dinosaurs:
		var id: int = d.get_instance_id()
		live[id] = true
		if d.health <= 0 or not d.visible or not sound.audible(d.position): continue
		if not last_seen.has(id) or now - last_seen[id] > 12.0 or now < last_seen[id]:
			first_seen[id] = now
			if last_seen.has(id): heard.erase(id)
		last_seen[id] = now
		var kind: String = d.get_meta("species", "raptor")
		var large := kind in ["trex", "alpha_trex", "young_trex"]
		var distance: float = d.position.distance_to(world.camera_focus)
		var hunting: bool = d.get_meta("ai_target_kind", "") in ["hero", "building"]
		var proximity := 1.0 - smoothstep(2.0, 26.0 if large else 16.0, distance)
		var weight := 1.0 if large else .64
		var urgency := proximity * weight * (1.0 if hunting else .74)
		if urgency > danger:
			lead = d
			danger = urgency
		if now - heard.get(id, -100.0) < (15.0 if large else 11.0): continue
		# Give an approaching giant a couple of footfalls before it bellows.
		if large and distance > 6.0 and now - first_seen[id] < 1.45: continue
		var value := (20.0 if large else 8.0) - distance * .3 + (6.0 if hunting else 0.0)
		if kind == "alpha_trex": value += 5.0
		if value > score:
			caller = d
			score = value
	pressure = lerpf(pressure, danger, 1.0 - exp(-dt * (5.0 if danger > pressure else 1.4)))
	if caller: cue(caller)
	if lead: close_foley(lead)
	else: lead_id = -1
	for id in last_seen.keys():
		if not live.has(id):
			last_seen.erase(id)
			first_seen.erase(id)
	for id in heard.keys():
		if not live.has(id): heard.erase(id)

func close_foley(d: Node3D) -> void:
	# One lead animal owns nearby ground detail. A pack cannot create a drum roll.
	var kind: String = d.get_meta("species", "raptor")
	var large := kind in ["trex", "alpha_trex", "young_trex"]
	var pitch := 1.0
	if kind == "alpha_trex": pitch = .89
	elif kind in ["young_trex", "small_raptor"]: pitch = 1.16
	var stride := (2.36 if large else 1.53) / pitch
	var moved := Vector2(d.position.x - previous.x, d.position.z - previous.z).length()
	previous = d.position
	if lead_id != d.get_instance_id() or moved > 3.0:
		lead_id = d.get_instance_id()
		distance_left = stride * .21
		return
	distance_left -= moved
	if distance_left <= 0:
		distance_left += stride
		if step_gap <= 0:
			var gain := (.9 if large else -5.0) + (1.0 if contacts % 2 else -.5)
			sound.play_local("rex_stomp" if large else "raptor_step", d.position, gain, false,
					pitch * (1.0 + .046 * sin(contacts * 2.34)))
			contacts += 1
			step_gap = .38 if large else .21
	if gap > 0 or breath_gap > 0: return
	var distance: float = d.position.distance_to(sound.world.camera_focus)
	if distance > (8.0 if large else 5.5): return
	sound.play_local("rex_breath" if large else "raptor_hiss", d.position,
			-.6 if large else -2.0, false, pitch, "breath", d)
	breath_gap = 4.6 if large else 3.2
	gap = (1.53 if large else .74) / pitch
