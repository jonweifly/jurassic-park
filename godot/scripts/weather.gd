extends RefCounted
## Weather sampled from saved game time and the run's weather seed. The schedule,
## lightning and every gameplay effect are pure functions of (time, seed), so
## reloads and co-op peers agree without replicating any weather state.
const NAMES := ["微风", "大风", "阵雨", "雷雨", "阴天", "毛毛雨", "浓雾", "暴风雨", "雨后放晴"]
# Per kind: wind, rain, cloud, fog.
const PRESETS := [Vector4(0.16,0,0.03,0), Vector4(0.72,0,0.40,0), Vector4(0.42,0.62,0.68,0.05), Vector4(0.95,1,0.93,0.10),
	Vector4(0.30,0,0.72,0.08), Vector4(0.22,0.28,0.62,0.30), Vector4(0.05,0,0.48,1.0), Vector4(1.0,1.0,1.0,0.16), Vector4(0.12,0,0.14,0.14)]
const STORMY := [3, 7]
const RAINY := [2, 3, 5, 7]
# Seed 0 is the reference run used by tests and scripted sessions. Live runs draw
# their own sequence from the run seed.
const REFERENCE := [[0,155.0],[1,90.0],[2,145.0],[3,100.0],[2,100.0],[8,110.0],[4,120.0],[6,140.0],[0,100.0],[5,110.0],[2,110.0],[7,90.0],[3,85.0],[2,95.0],[8,100.0]]
# Plausible successions with weights. Rain never stops dead: it eases off through
# drizzle, clears up, or settles into fog.
const NEXT := {
	0: [[1,2.0],[4,3.0],[6,1.2],[5,1.0]],
	1: [[4,1.6],[2,2.2],[0,1.0],[7,0.7]],
	2: [[3,2.4],[5,1.0],[8,2.2]],
	3: [[2,2.0],[8,1.6],[7,0.9]],
	4: [[5,2.0],[2,2.0],[0,1.0],[6,0.8]],
	5: [[2,1.6],[8,2.0],[6,0.8],[4,0.8]],
	6: [[0,2.0],[4,1.6],[5,1.0]],
	7: [[3,2.0],[2,1.0]],
	8: [[0,3.0],[1,1.0],[4,1.0]],
}
# Duration range per kind. Every span is at least 70 s so storm build-up and
# fade-out windows never overlap a neighbouring change.
const SPANS := [Vector2(110,190),Vector2(75,110),Vector2(100,150),Vector2(85,120),Vector2(100,160),Vector2(90,140),Vector2(100,150),Vector2(70,95),Vector2(80,110)]
const HORIZON := 14400.0
const BLEND := 22.0
static var schedules := {}
# Lightning is a pure function of game time as well. Each slot holds at most one
# strike, placed so consecutive strikes are at least STRIKE_GAP apart.
const STRIKE_SLOT := 6.0
const STRIKE_GAP := 2.4
const STRIKE_SPAN := 0.9
const STRIKE_CHANCE := 0.55
# While a storm approaches or recedes it only flickers beyond the treeline.
const DISTANT_STORM := 0.35
# Near, mid-field and horizon strikes: distance range in metres and flash strength.
const REACH := [Vector3(6.0,16.0,1.0),Vector3(18.0,40.0,0.7),Vector3(70.0,160.0,0.4)]
const THUNDER_GAIN := [-4.0,-8.0,-11.0]
const THUNDER_DELAY_MAX := 4.7
# Gameplay: a close strike can trip the camp grid for a few seconds.
const SURGE_CHANCE := 0.35
const OUTAGE_SECONDS := 6.0
var world: Node
var wind := 0.16
var rain := 0.0
var cloud := 0.03
var fog := 0.0
var wetness := 0.0
var storm := 0.0
var clearing := 0.0
var fury := 0.0
var rainbow := 0.0
var drip := 0.0
var daylight := 1.0
var direction := Vector2(0.9,0.35)
var clock := 0.0
var kind := 0
var flash := 0.0 # Screen overlay strength.
var flash_light := 0.0 # Lighting pulse of the active strike, 0..1.
var strike: Dictionary = {}
var strike_point := Vector3.ZERO
var heard_clock := -1.0
var last_kind := -1
var preview_kind := -1 # Capture fixtures only; never persisted or exposed as a cheat UI.
var drops: CPUParticles3D
var splashes: CPUParticles3D
var rain_material: ShaderMaterial
var splash_material: ShaderMaterial
var roof_texture: ImageTexture
var roof_revision := -1
var roof_bucket := Vector2i(-999,-999)
var roof_count := -1
var screen_layer: CanvasLayer
var rain_overlay: ColorRect
var rain_screen: ShaderMaterial
var light_overlay: ColorRect
var light_material: ShaderMaterial
var flash_overlay: ColorRect
var flash_material: ShaderMaterial
var bolt: MeshInstance3D
var bolt_mesh: ImmediateMesh
var bolt_material: ShaderMaterial
var bolt_strands: Array = []
var bolt_slot := -1
var strike_glow: OmniLight3D
var lightning_light: DirectionalLight3D
var mist: MeshInstance3D
var mist_material: ShaderMaterial
var drips: MultiMeshInstance3D
var drip_material: ShaderMaterial
const DRIP_LIMITS := [48, 112, 192]
const MIST_SIZE := 180.0

func _init(owner_world: Node) -> void:
	world = owner_world
	if DisplayServer.get_name() != "headless":
		create_rain()
		create_storm()
		create_mist()
		create_drips()

static func pick(options: Array, roll: float) -> int:
	var total := 0.0
	for option in options: total += float(option[1])
	roll *= total
	for option in options:
		roll -= float(option[1])
		if roll < 0.0: return int(option[0])
	return int(options.back()[0])

## The run's weather sequence: segment kinds, start times and the wetness each
## segment inherits from the one before it. Cached per seed.
static func schedule(seed_value: int) -> Dictionary:
	if schedules.has(seed_value): return schedules[seed_value]
	var kinds: Array = []
	var starts: Array = []
	var t := 0.0
	if seed_value == 0:
		for entry in REFERENCE:
			kinds.append(entry[0])
			starts.append(t)
			t += float(entry[1])
	else:
		# A calm opening, then a weighted walk. Salt the hash with the seed so
		# runs differ while every peer derives the same sequence.
		var current := 0
		var index := 0
		var salt := 1000 + (seed_value % 1000003)
		var calm_since := 0.0
		while t < HORIZON:
			var span: Vector2 = SPANS[current] if index > 0 else Vector2(120,170)
			kinds.append(current)
			starts.append(t)
			t += roundf(lerpf(span.x, span.y, hash01(index, salt)))
			if current in STORMY: calm_since = t
			var roll := hash01(index, salt + 1)
			# Long dry or drizzly spells build toward a storm, so most runs see one.
			if current == 2 and t - calm_since > 650.0: current = 7 if roll < 0.25 else 3
			elif current in [1, 4] and t - calm_since > 850.0: current = 2
			else: current = pick(NEXT[current], roll)
			index += 1
	var plan := {"kinds": kinds, "starts": starts, "length": t, "wet_in": [], "rainbows": [], "strikes": {}}
	# Wetness carried into each segment, then once more around the loop.
	var carried := 0.0
	for lap in 2:
		var wet_in: Array = []
		for i in kinds.size():
			wet_in.append(carried)
			var span := (float(starts[i+1]) if i+1 < kinds.size() else t) - float(starts[i])
			carried = maxf(float(PRESETS[kinds[i]].y), dry(carried, span))
		plan.wet_in = wet_in
	for i in kinds.size(): plan.rainbows.append(1.0 if hash01(i, 77 + seed_value % 1000003) < 0.5 else 0.0)
	if schedules.size() >= 16: schedules.erase(schedules.keys().front())
	schedules[seed_value] = plan
	return plan

## Ground left wet by rain dries over one to two minutes; heavier soaks take longer.
static func dry(wet: float, since: float) -> float:
	return wet * (1.0 - smoothstep(0.0, 40.0 + 90.0 * wet, since))

static func sample(time: float, seed_value := 0) -> Dictionary:
	var plan := schedule(seed_value)
	var length: float = plan.length
	var looped := time >= length
	var t := fposmod(time, length)
	var kinds: Array = plan.kinds
	var starts: Array = plan.starts
	var n := kinds.size()
	var index := clampi(starts.bsearch(t, false) - 1, 0, n - 1)
	var cycle := t - float(starts[index])
	var duration := (float(starts[index+1]) if index+1 < n else length) - float(starts[index])
	var has_prior := index > 0 or looped
	var current: int = kinds[index]
	var prior: int = kinds[(index + n - 1) % n] if has_prior else current
	var following: int = kinds[(index + 1) % n]
	var blend := smoothstep(0.0, BLEND, cycle)
	var state: Vector4 = PRESETS[prior].lerp(PRESETS[current], blend)
	var carried: float = plan.wet_in[index] if has_prior else 0.0
	var wet := maxf(state.y, dry(carried, cycle))
	# Lightning activity: the storm itself, plus a minute of distant flickers
	# while it approaches and after it passes.
	var storm_level := 0.0
	if current in STORMY: storm_level = 1.0 if has_prior and prior in STORMY else lerpf(DISTANT_STORM,1.0,blend)
	else:
		if has_prior and prior in STORMY: storm_level = lerpf(1.0,DISTANT_STORM*(1.0-smoothstep(BLEND,70.0,cycle)),blend)
		if following in STORMY: storm_level = maxf(storm_level, DISTANT_STORM*smoothstep(duration-60.0,duration,cycle))
	var clear_level := (blend if current == 8 else 0.0) + ((1.0 - blend) if has_prior and prior == 8 else 0.0)
	var fury_level := (blend if current == 7 else 0.0) + ((1.0 - blend) if has_prior and prior == 7 else 0.0)
	var bow_index := index if current == 8 else (index + n - 1) % n
	return {"kind":current,"wind":state.x,"rain":state.y,"cloud":state.z,"fog":state.w,"wetness":wet,"storm":storm_level,
		"clearing":clear_level,"fury":fury_level,"rainbow":clear_level * float(plan.rainbows[bow_index]),"segment":index}

## A fixture's steady weather, used by captures and previews only.
static func preset(kind_value: int) -> Dictionary:
	var p: Vector4 = PRESETS[kind_value]
	return {"kind":kind_value,"wind":p.x,"rain":p.y,"cloud":p.z,"fog":p.w,"wetness":0.6 if kind_value == 8 else p.y,"storm":1.0 if kind_value in STORMY else 0.0,
		"clearing":1.0 if kind_value == 8 else 0.0,"fury":1.0 if kind_value == 7 else 0.0,"rainbow":1.0 if kind_value == 8 else 0.0,"segment":0}

## Gameplay: how far survivors see in fog, relative to clear weather.
static func sight_factor(state: Dictionary) -> float:
	return 1.0 - 0.4 * smoothstep(0.3, 1.0, float(state.get("fog", 0.0)))

## Gameplay: how far dinosaurs hear noises. Rain and gales mask footsteps and work.
static func hearing_factor(state: Dictionary) -> float:
	return 1.0 - 0.4 * smoothstep(0.05, 1.0, float(state.get("rain", 0.0))) - 0.12 * smoothstep(0.6, 1.0, float(state.get("wind", 0.0)))

## Gameplay: seconds of grid outage left after a close strike, 0 when powered.
static func outage_at(time: float, seed_value := 0) -> float:
	# A second surge restarts the countdown from the latest hit.
	for k in range(floori(time / STRIKE_SLOT), floori((time - OUTAGE_SECONDS) / STRIKE_SLOT) - 1, -1):
		var s := strike_at(k, -1, seed_value)
		if not s.is_empty() and s.surge and time >= s.time and time < s.time + OUTAGE_SECONDS:
			return s.time + OUTAGE_SECONDS - time
	return 0.0

static func hash01(slot: int, salt: int) -> float:
	# 32-bit integer avalanche hash: identical on every platform and peer.
	var x := (slot * 0x27d4eb2d + salt * 0x165667b1 + 0x5bd1e995) & 0xffffffff
	x = ((x ^ (x >> 15)) * 0x2c1b3c6d) & 0xffffffff
	x = ((x ^ (x >> 12)) * 0x297a2d39) & 0xffffffff
	x ^= x >> 15
	return float(x & 0xffffff) / 16777216.0

## The strike scheduled in a slot, or {} when the slot is quiet.
static func strike_at(slot: int, preview := -1, seed_value := 0) -> Dictionary:
	if slot < 0: return {}
	if preview >= 0: return roll_strike(slot, preview, 0)
	# Audio, visuals and power all query the same two slots every tick. Cache
	# quiet slots too, retaining only a short window for each seed.
	var recent: Dictionary = schedule(seed_value).strikes
	if not recent.has(slot):
		if recent.size() >= 8: recent.erase(recent.keys().front())
		recent[slot] = roll_strike(slot, -1, seed_value)
	return recent[slot]

static func roll_strike(slot: int, preview: int, seed_value: int) -> Dictionary:
	# Seed 0 keeps the reference strike pattern; other runs salt every roll.
	var mix := (seed_value % 1000003) * 16
	var time := slot * STRIKE_SLOT + hash01(slot,1+mix) * (STRIKE_SLOT - STRIKE_GAP)
	var state := sample(time, seed_value) if preview < 0 else preset(preview)
	var level: float = state.storm
	var wild: float = state.fury
	# Even the first minute of an approaching storm rumbles now and then; a
	# tempest strikes more often and closer.
	if level <= 0.0 or hash01(slot,mix) >= STRIKE_CHANCE * minf(1.0, 0.3 + level * 1.5) * (1.0 + 0.45 * wild): return {}
	var roll := hash01(slot,2+mix)
	var reach := 2
	if level >= 0.6: reach = 0 if roll < 0.2 + 0.12 * wild else (1 if roll < 0.55 else 2)
	var span: Vector3 = REACH[reach]
	var distance := lerpf(span.x, span.y, hash01(slot,3+mix))
	return {
		"slot": slot, "time": time, "reach": reach, "distance": distance,
		"bearing": hash01(slot,4+mix) * TAU, "strength": span.z,
		# Stylised sound travel on a compressed island: the gap tells the distance.
		"delay": 0.12 + distance / 36.0,
		"restrike": hash01(slot,5+mix) < 0.55,
		"pitch": lerpf(0.9, 1.06, hash01(slot,6+mix)),
		"seed": int(hash01(slot,7+mix) * 16777216.0),
		# Only real weather trips the grid; previews never touch gameplay.
		"surge": preview < 0 and reach == 0 and hash01(slot,8+mix) < SURGE_CHANCE,
	}

## Full-screen flash: one pulse and at most one re-strike. With strikes at least
## STRIKE_GAP apart this stays within three flashes per second (photosensitivity).
static func flash_envelope(age: float, restrike: bool) -> float:
	if age < 0.0 or age >= STRIKE_SPAN: return 0.0
	var value := smoothstep(0.0,0.03,age) * exp(-age * 9.0)
	if restrike and age >= 0.22: value = maxf(value, 0.75 * smoothstep(0.22,0.25,age) * exp(-(age-0.22) * 8.0))
	return value

static func jagged(head: Vector3, tail: Vector3, depth: int, spread: float, rng: RandomNumberGenerator) -> PackedVector3Array:
	var points := PackedVector3Array([head, tail])
	for level in depth:
		var next := PackedVector3Array()
		for i in points.size() - 1:
			next.append(points[i])
			next.append((points[i] + points[i+1]) * 0.5 + Vector3(rng.randf_range(-1.0,1.0), rng.randf_range(-0.25,0.25), rng.randf_range(-1.0,1.0)) * spread)
		next.append(points[points.size() - 1])
		points = next
		spread *= 0.55
	return points

static func grey(color: Color, tint: Vector3) -> Color:
	var level := color.get_luminance()
	return Color(level * tint.x, level * tint.y, level * tint.z)

func update() -> void:
	clock = world.session.game_time()
	var state: Dictionary = world.session.weather() if preview_kind < 0 else preset(preview_kind)
	kind = state.kind
	wind = state.wind
	rain = state.rain
	cloud = state.cloud
	fog = state.fog
	wetness = state.wetness
	storm = state.storm
	clearing = state.clearing
	fury = state.fury
	rainbow = state.rainbow
	# Eaves and canopies keep dripping for a while after the rain stops.
	drip = clampf(maxf(rain * 0.7, (wetness - 0.12) * 1.25), 0.0, 1.0)
	if last_kind >= 0 and last_kind != kind and world.started and world.encounter:
		world.encounter.weather_event(kind, last_kind)
	last_kind = kind
	direction = Vector2(cos(clock*0.005+0.4),sin(clock*0.005+0.4))
	var quality := clampi(int(world.preferences.values.get("quality",2)),0,2)
	update_strike(quality)
	var live := live_view()
	if drops:
		drops.emitting = rain > 0.05 and live
		var amount: int = [320,600,900][quality]
		if drops.amount != amount: drops.amount = amount
		drops.speed_scale = 0.0 if world.presentation_paused() else 1.0
		drops.position = world.camera_rig.focus + Vector3.UP*16
		drops.direction = Vector3(direction.x*wind*.35,-1,direction.y*wind*.35).normalized()
		rain_material.set_shader_parameter("rain_gain",rain)
		rain_material.set_shader_parameter("rain_drift",direction*wind*.35)
		if rain > 0.05 or drip > 0.05: update_roofs()
		update_splashes()
	update_drips(quality, live)
	update_mist(live)
	update_screen(quality)

func update_strike(quality: int) -> void:
	strike = {}
	var slot := floori(clock / STRIKE_SLOT)
	for k in [slot, slot - 1]:
		var candidate := strike_at(k, preview_kind, int(world.session.weather_seed))
		if not candidate.is_empty() and clock >= candidate.time and clock - candidate.time < STRIKE_SPAN:
			strike = candidate
			break
	var age: float = clock - float(strike.time) if not strike.is_empty() else -1.0
	var pulse := 0.0 if strike.is_empty() or world.presentation_paused() else flash_envelope(age, strike.restrike)
	flash_light = pulse * float(strike.get("strength", 0.0))
	flash = flash_light * (0.24 if quality > 0 else 0.2)
	if not strike.is_empty() and strike.slot != bolt_slot:
		# Anchor each strike where it first appears; the camera may pan during the flash.
		bolt_slot = strike.slot
		strike_point = world.camera_rig.focus + Vector3(cos(strike.bearing), 0.0, sin(strike.bearing)) * strike.distance
		strike_point.y = world.board.layout.height_at(strike_point.x, strike_point.z)
		if bolt: shape_bolt(strike)
	play_thunder()
	update_bolt(pulse)

func play_thunder() -> void:
	# Each strike is heard once, after a delay that grows with its distance.
	# Loading a save or any large clock jump marks earlier strikes as heard.
	if heard_clock < 0.0 or clock < heard_clock or clock - heard_clock > 3.0:
		heard_clock = clock
		return
	if clock <= heard_clock: return
	for k in range(floori((heard_clock - THUNDER_DELAY_MAX) / STRIKE_SLOT), floori(clock / STRIKE_SLOT) + 1):
		var s := strike_at(k, preview_kind, int(world.session.weather_seed))
		if s.is_empty(): continue
		var heard: float = s.time + s.delay
		if heard > heard_clock and heard <= clock: thunder(s)
	heard_clock = clock

func thunder(s: Dictionary) -> void:
	var key := "thunder_roll"
	if s.reach == 0: key = "thunder_crack"
	elif s.reach == 1: key = "thunder_%d" % (1 + s.slot % 2)
	world.sound.play_voice(key, "Ambience", THUNDER_GAIN[s.reach], false, 0.0, "strike_%d" % s.slot, s.pitch)
	if s.reach == 0 and s.slot == bolt_slot: world.camera_rig.impact(strike_point, 0.1)

func shape_bolt(s: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = s.seed
	var top := strike_point + Vector3(rng.randf_range(-7.0,7.0), 44.0, rng.randf_range(-7.0,7.0))
	var trunk := jagged(top, strike_point + Vector3.UP * 0.05, 5, 6.0, rng)
	bolt_strands = [{"points":trunk,"width":1.3,"taper":0.7,"alpha":1.0}]
	for i in rng.randi_range(2,4):
		var start: Vector3 = trunk[rng.randi_range(3, trunk.size() / 2)]
		var end := start + Vector3(rng.randf_range(-9.0,9.0), -rng.randf_range(6.0,15.0), rng.randf_range(-9.0,9.0))
		bolt_strands.append({"points":jagged(start,end,3,2.4,rng),"width":0.7,"taper":0.15,"alpha":0.55})

func update_bolt(pulse: float) -> void:
	if not bolt: return
	var nearby: bool = not strike.is_empty() and strike.reach < 2
	draw_bolt(minf(1.0, pulse * 1.7) if nearby else 0.0)
	var cell: Vector2i = world.board.cell_at(strike_point)
	strike_glow.visible = nearby and pulse > 0.01 and world.board.inside(cell) and world.vision.is_visible(cell)
	if strike_glow.visible:
		strike_glow.position = strike_point + Vector3.UP * 3.5
		strike_glow.light_energy = pulse * float(strike.strength) * 6.0
	lightning_light.light_energy = flash_light * 1.15
	if flash_light > 0.0:
		lightning_light.look_at_from_position(strike_point + Vector3.UP * 40.0, world.camera_rig.focus, Vector3.UP)

func draw_bolt(glow: float) -> void:
	bolt_mesh.clear_surfaces()
	bolt.visible = glow > 0.01
	if not bolt.visible: return
	# Camera-facing ribbons: UV.x spans the bolt, vertex alpha thins the branches.
	var eye: Vector3 = world.camera.global_position
	bolt_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in bolt_strands:
		var points: PackedVector3Array = strand.points
		var last := points.size() - 1
		var tint := Color(1, 1, 1, strand.alpha)
		var previous := PackedVector3Array()
		for i in points.size():
			var along := points[mini(i+1,last)] - points[maxi(i-1,0)]
			var side := along.cross(eye - points[i]).normalized() * float(strand.width) * 0.5 * lerpf(1.0, strand.taper, float(i) / last)
			var pair := PackedVector3Array([points[i] - side, points[i] + side])
			if i > 0:
				for corner in [[previous[0],0.0],[previous[1],1.0],[pair[1],1.0],[previous[0],0.0],[pair[1],1.0],[pair[0],0.0]]:
					bolt_mesh.surface_set_color(tint)
					bolt_mesh.surface_set_uv(Vector2(corner[1], 0.0))
					bolt_mesh.surface_add_vertex(corner[0])
			previous = pair
	bolt_mesh.surface_end()
	bolt_material.set_shader_parameter("intensity", glow)

func update_screen(quality: int) -> void:
	if not rain_overlay: return
	var active: bool = rain > 0.05 and live_view()
	rain_overlay.visible = active
	if active:
		# Wind across the view slants the streaks; the camera may face any way.
		var right: Vector3 = world.camera.global_basis.x
		var drift := Vector2(right.x, right.z).normalized().dot(direction) * wind
		rain_screen.set_shader_parameter("rain_gain", smoothstep(0.05, 1.0, rain) * (1.0 + 0.3 * fury))
		rain_screen.set_shader_parameter("clock", fposmod(clock, 300.0))
		rain_screen.set_shader_parameter("slant", clampf(drift * 0.3, -0.3, 0.3))
		rain_screen.set_shader_parameter("near_layer", 1.0 if quality > 0 else 0.0)
	# After rain: warm shafts from the sun's side and, some days, a faint rainbow.
	var beams := clearing * daylight
	var bow := rainbow * daylight
	light_overlay.visible = live_view() and (beams > 0.01 or bow > 0.01)
	if light_overlay.visible:
		light_material.set_shader_parameter("beams", beams)
		light_material.set_shader_parameter("rainbow", bow)
		light_material.set_shader_parameter("clock", fposmod(clock, 600.0))
		light_material.set_shader_parameter("sun_side", sun_side())
	flash_overlay.visible = flash > 0.001
	if flash_overlay.visible:
		flash_material.set_shader_parameter("strength", flash * 1.25)
		flash_material.set_shader_parameter("source", flash_source())

func live_view() -> bool:
	return world.started and world.session.phase in ["playing","evacuate"]

func sun_side() -> Vector2:
	# Screen direction (UV, y down) toward the sun; a DirectionalLight shines along -Z.
	var toward: Vector3 = world.sun.global_basis.z
	var flat := Vector2(toward.x, toward.z)
	if flat.length() < 0.01: return Vector2(0.0, -1.0)
	flat = flat.normalized()
	var view: Camera3D = world.camera
	var right := Vector2(view.global_basis.x.x, view.global_basis.x.z).normalized()
	var ahead := Vector2(-view.global_basis.z.x, -view.global_basis.z.z).normalized()
	return Vector2(right.dot(flat), -ahead.dot(flat)).normalized()

func flash_source() -> Vector2:
	# Screen position of the bolt's upper half; horizon strikes sit past the edge.
	var view: Camera3D = world.camera
	if strike.reach < 2:
		var sky := strike_point + Vector3.UP * 16.0
		if not view.is_position_behind(sky):
			return view.unproject_position(sky) / world.get_viewport().get_visible_rect().size
	var focus: Vector3 = world.camera_rig.focus
	var offset := strike_point - focus
	var flat := Vector2(offset.x, offset.z).normalized()
	var right := Vector2(view.global_basis.x.x, view.global_basis.x.z).normalized()
	var ahead := Vector2(-view.global_basis.z.x, -view.global_basis.z.z).normalized()
	return Vector2(0.5 + right.dot(flat) * 0.9, 0.5 - ahead.dot(flat) * 0.9)

func apply_lighting() -> void:
	# Daylight before weather, for effects that only exist under the sun.
	var key: float = world.sun.light_energy
	daylight = smoothstep(0.55, 1.0, key)
	# Overcast daylight: a weak, soft key and a brighter, greyer skylight. Shadows
	# fade rather than vanish, so units and buildings still sit on the ground.
	var overcast := clampf(cloud * 0.75 + rain * 0.45 + fog * 0.35, 0.0, 1.0)
	world.sun.light_energy = key * lerpf(1.0, 0.40, overcast)
	world.sun.shadow_opacity = lerpf(1.0, 0.30, overcast)
	world.sun.light_color = world.sun.light_color.lerp(grey(world.sun.light_color, Vector3(0.94,1.0,1.06)), overcast * 0.62)
	# Part of the lost key returns as diffuse skylight; the moon loses more than it gives back.
	world.environment.ambient_light_energy += (key - world.sun.light_energy) * 0.24
	world.environment.ambient_light_color = world.environment.ambient_light_color.lerp(grey(world.environment.ambient_light_color, Vector3(0.96,1.0,1.04)), overcast * 0.45)
	world.environment.fog_light_color = world.environment.fog_light_color.lerp(grey(world.environment.fog_light_color, Vector3(0.95,1.0,1.05)), maxf(rain * 0.55, fog * 0.7))
	world.environment.adjustment_saturation = lerpf(1.04, 0.80, overcast)
	world.environment.adjustment_contrast = lerpf(1.06, 1.0, overcast)
	# Rain just passed: rinsed, warmer sunlight and slightly richer colour.
	var rinse := clearing * daylight
	world.sun.light_energy += rinse * 0.10
	world.sun.light_color = world.sun.light_color.lerp(Color("ffe0b0"), rinse * 0.30)
	world.environment.adjustment_saturation += rinse * 0.08
	# A strike: a moment of hard shadows and cold light.
	world.sun.shadow_opacity = lerpf(world.sun.shadow_opacity, 1.0, flash_light)
	world.sun.light_energy += flash_light * 0.35
	world.environment.ambient_light_energy += flash_light * 0.24
	world.environment.ambient_light_color = world.environment.ambient_light_color.lerp(Color("d9efff"), flash_light * 0.72)
	# Keep the playable camp crisp while rain gathers a low, distant mist layer.
	# Height fog is especially useful on the sloped island: banks recede softly
	# without washing out the survivor, buildings, or nearby dinosaurs. Fog days
	# thicken it; the draped mist sheet does the rest beyond the survivor's sight.
	var bank := smoothstep(0.3, 1.0, fog)
	# Foliage outside sight is not darkened by the fog-of-war pass, so keep the
	# height fog modest and leave the bank itself to the mist sheet.
	world.environment.fog_density = lerpf(0.0009,0.0025,rain) + bank * 0.0012
	world.environment.fog_height = lerpf(3.5,1.0,rain)
	world.environment.fog_height_density = lerpf(0.010,0.042,rain) + bank * 0.008
	world.environment.fog_sky_affect = lerpf(0.18,0.38,maxf(cloud, bank))
	if mist_material:
		# Mist takes the scene's own fog light so it darkens at night and greys in rain.
		var tone: Color = world.environment.fog_light_color.lerp(Color("e4ebe9"), 0.75 * daylight)
		mist_material.set_shader_parameter("mist_color", tone.lerp(world.environment.fog_light_color, 0.5 * (1.0 - daylight)))

func create_rain() -> void:
	var height_image: Image = world.board.layout.height_image()
	rain_material = ShaderMaterial.new()
	rain_material.shader = load("res://shaders/rain.gdshader")
	rain_material.set_shader_parameter("ground_heights",ImageTexture.create_from_image(height_image))
	var roof_image := Image.create(128,128,false,Image.FORMAT_RF)
	roof_image.fill(Color(-100,0,0))
	roof_texture = ImageTexture.create_from_image(roof_image)
	rain_material.set_shader_parameter("roof_heights",roof_texture)
	drops = CPUParticles3D.new()
	drops.name = "WeatherRain"
	drops.emitting = false
	drops.amount = 900
	drops.lifetime = 1.1
	drops.preprocess = 1.1
	drops.local_coords = false
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drops.emission_box_extents = Vector3(22,3,22)
	drops.spread = 4
	drops.gravity = Vector3.ZERO
	# Faster, longer streaks read as driving rain instead of a light drizzle.
	drops.initial_velocity_min = 26
	drops.initial_velocity_max = 36
	drops.scale_amount_min = 0.55
	drops.scale_amount_max = 1.55
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.026,0.34)
	mesh.material = rain_material
	drops.mesh = mesh
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(drops)
	# A small camera-local sample of impact rings provides readable wet-ground
	# feedback without collision queries for every falling drop.
	splash_material = ShaderMaterial.new()
	splash_material.shader = load("res://shaders/rain_splash.gdshader")
	splash_material.set_shader_parameter("rain_gain",0.0)
	splashes = CPUParticles3D.new()
	splashes.name = "WeatherRainSplashes"
	splashes.emitting = false
	splashes.amount = 11
	splashes.lifetime = 0.72
	splashes.preprocess = 0.72
	splashes.local_coords = false
	splashes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	splashes.emission_box_extents = Vector3(13,0.015,13)
	splashes.direction = Vector3.UP
	splashes.spread = 180.0
	splashes.gravity = Vector3.ZERO
	splashes.initial_velocity_min = 0.0
	splashes.initial_velocity_max = 0.0
	splashes.randomness = 0.65
	splashes.rotation_degrees.x = -90.0
	var splash_mesh := QuadMesh.new()
	splash_mesh.size = Vector2(0.78,0.78)
	splash_mesh.material = splash_material
	splashes.mesh = splash_mesh
	splashes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(splashes)

func create_storm() -> void:
	# Screen rain and the flash have their own layer beneath the HUD, so hiding
	# the HUD for menus or screenshots never hides the weather.
	screen_layer = CanvasLayer.new()
	screen_layer.name = "WeatherScreen"
	screen_layer.layer = 0
	world.add_child(screen_layer)
	rain_screen = ShaderMaterial.new()
	rain_screen.shader = load("res://shaders/rain_screen.gdshader")
	rain_overlay = screen_rect("WeatherRainScreen", rain_screen)
	light_material = ShaderMaterial.new()
	light_material.shader = load("res://shaders/weather_light.gdshader")
	light_overlay = screen_rect("WeatherSunlight", light_material)
	flash_material = ShaderMaterial.new()
	flash_material.shader = load("res://shaders/lightning_flash.gdshader")
	flash_overlay = screen_rect("WeatherLightningFlash", flash_material)
	bolt_mesh = ImmediateMesh.new()
	bolt_material = ShaderMaterial.new()
	bolt_material.shader = load("res://shaders/lightning.gdshader")
	bolt = MeshInstance3D.new()
	bolt.name = "WeatherLightningBolt"
	bolt.mesh = bolt_mesh
	bolt.material_override = bolt_material
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.visible = false
	world.add_child(bolt)
	strike_glow = OmniLight3D.new()
	strike_glow.name = "WeatherStrikeGlow"
	strike_glow.light_color = Color("c8ddff")
	strike_glow.omni_range = 15.0
	strike_glow.shadow_enabled = false
	strike_glow.visible = false
	world.add_child(strike_glow)
	# Cold, shadowless light from the strike's side. The sun supplies the brief hard shadows.
	lightning_light = DirectionalLight3D.new()
	lightning_light.name = "WeatherLightningLight"
	lightning_light.light_color = Color("cfe2ff")
	lightning_light.light_energy = 0.0
	lightning_light.shadow_enabled = false
	lightning_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	world.add_child(lightning_light)

func create_mist() -> void:
	# One sheet follows the terrain around the camera. It stays thin
	# where survivors can see and banks up beyond, so fog reads as a pale wall at
	# the edge of sight. The same sheet carries drizzle haze and post-rain vapour.
	var plane := PlaneMesh.new()
	plane.size = Vector2(MIST_SIZE, MIST_SIZE)
	plane.subdivide_width = int(MIST_SIZE / 2.0) - 1
	plane.subdivide_depth = int(MIST_SIZE / 2.0) - 1
	mist_material = ShaderMaterial.new()
	mist_material.shader = load("res://shaders/mist.gdshader")
	# Draw after the fog-of-war multiply pass, which would otherwise darken the
	# sheet over the ground but not over foliage drawn earlier.
	mist_material.render_priority = 100
	mist_material.set_shader_parameter("ground_heights", ImageTexture.create_from_image(world.board.layout.height_image()))
	mist_material.set_shader_parameter("visibility_map", world.vision.texture)
	mist_material.set_shader_parameter("extent", float(world.board.SIDE * world.board.CELL))
	mist_material.set_shader_parameter("reach", MIST_SIZE * 0.5)
	mist = MeshInstance3D.new()
	mist.name = "WeatherMist"
	mist.mesh = plane
	mist.material_override = mist_material
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The sheet's vertices move in the shader; never let the flat AABB cull it.
	mist.extra_cull_margin = 40.0
	mist.visible = false
	world.add_child(mist)

func update_mist(live: bool) -> void:
	if not mist: return
	var bank := smoothstep(0.3, 1.0, fog)
	var haze := clampf(fog * 0.55 + rain * 0.12, 0.0, 1.0)
	var vapour := clearing * wetness
	mist.visible = live and (bank > 0.01 or haze > 0.02 or vapour > 0.02)
	if not mist.visible: return
	var focus: Vector3 = world.camera_rig.focus
	# Snap to the 2 m vertex grid so the draped sheet never swims as the camera pans.
	mist.position = Vector3(snappedf(focus.x, 2.0), 0.0, snappedf(focus.z, 2.0))
	mist_material.set_shader_parameter("mist", bank)
	mist_material.set_shader_parameter("haze", haze)
	mist_material.set_shader_parameter("steam", vapour)
	mist_material.set_shader_parameter("clock", clock)
	# Integrate the rotating wind. Multiplying heading by elapsed time would
	# make the mist race across the map late in a run.
	mist_material.set_shader_parameter("drift", Vector2(direction.y, -direction.x) * 100.0)
	mist_material.set_shader_parameter("focus", focus)

func create_drips() -> void:
	drip_material = ShaderMaterial.new()
	drip_material.shader = load("res://shaders/runoff.gdshader")
	drip_material.set_shader_parameter("visibility_map", world.vision.texture)
	drips = MultiMeshInstance3D.new()
	drips.name = "WeatherDrips"
	drips.multimesh = MultiMesh.new()
	drips.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	drips.multimesh.mesh = QuadMesh.new()
	drips.material_override = drip_material
	drips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drips.extra_cull_margin = 4.0
	drips.visible = false
	world.add_child(drips)

func update_drips(quality: int, live: bool) -> void:
	if not drips: return
	var batch := drips.multimesh
	drips.visible = live and drip > 0.05 and batch.instance_count > 0
	if not drips.visible: return
	batch.visible_instance_count = mini(DRIP_LIMITS[quality], batch.instance_count)
	drip_material.set_shader_parameter("gain", smoothstep(0.05, 0.7, drip))
	drip_material.set_shader_parameter("clock", clock)

# Offsets follow the model edges, excluding foundations, antennae and scaffolds.
func roof_points(b: Dictionary, points: PackedVector3Array) -> void:
	var center: Vector3 = world.board.point(b.cell)
	match b.kind:
		"tent":
			for side in [-1, 1]:
				for i in 4: points.append(center + Vector3(0.92 * side, 0.49, i * 0.45 - 0.675))
		"workshop":
			for i in 8: points.append(center + Vector3(i * 0.25 - 0.875, 1.79, 0.81))
		"lab", "laboratory", "tower", "generator":
			var edge := Vector3(0.98, 1.79, 0.98)
			if b.kind == "tower": edge = Vector3(0.82, 1.76, 0.79)
			if b.kind == "generator":
				edge = Vector3(1.02, 1.15, 0.89) if world.cinematic_art_enabled else Vector3(0.7, 1.05, 0.6)
			for side in [-1, 1]:
				for f in [-0.72, 0.0, 0.72]:
					points.append(center + Vector3(side, 1, f) * edge)
					points.append(center + Vector3(f, 1, side) * edge)

func update_eaves(focus: Vector3) -> void:
	var points := PackedVector3Array()
	for b in world.session.buildings:
		if b.hp <= 0 or b.remaining > 0 or world.board.point(b.cell).distance_to(focus) > 26.0: continue
		roof_points(b, points)
	# Sample only neighbouring tree cells. Use the offset trunk, not the cell centre.
	var origin: Vector2i = world.board.cell_at(focus)
	for z in range(-10, 11):
		for x in range(-10, 11):
			var cell := origin + Vector2i(x, z)
			if not world.trees.has(cell): continue
			var tree: Node3D = world.trees[cell].node
			var base := tree.global_position
			if base.distance_to(focus) > 18.0: continue
			var h := absi(hash(cell))
			for i in 3:
				var angle := deg_to_rad(float((h >> (i * 5)) % 360))
				var r := 0.6 + 0.9 * float((h >> (i * 3 + 2)) % 100) / 100.0
				points.append(base + Vector3(cos(angle) * r, 2.7, sin(angle) * r) * tree.scale)
	# Fill the budget in order of distance, so a dense forest cannot starve the camp.
	var nearest := Array(points)
	nearest.sort_custom(func(a: Vector3, b: Vector3): return a.distance_squared_to(focus) < b.distance_squared_to(focus))
	var batch := drips.multimesh
	batch.visible_instance_count = -1
	batch.instance_count = mini(nearest.size(), DRIP_LIMITS.back())
	var layout = world.board.layout
	for i in batch.instance_count:
		var top: Vector3 = nearest[i]
		var floor_y := maxf(layout.height_at(top.x, top.z), layout.water_level_at(top.x, top.z)) + 0.045
		var height := maxf(0.1, top.y - floor_y)
		var basis := Basis.from_scale(Vector3(1.0, height, 1.0))
		batch.set_instance_transform(i, Transform3D(basis, Vector3(top.x, floor_y, top.z)))

func screen_rect(title: String, material: ShaderMaterial) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = title
	rect.material = material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.visible = false
	screen_layer.add_child(rect)
	return rect

func update_splashes() -> void:
	if not splashes: return
	var quality := clampi(int(world.preferences.values.get("quality",2)),0,2)
	var amount: int = [3,7,11][quality]
	var active: bool = rain > 0.05 and live_view() and not world.presentation_paused()
	splashes.amount = amount
	splashes.emitting = active
	splashes.speed_scale = 0.0 if world.presentation_paused() else 1.0
	var focus: Vector3 = world.camera_rig.focus
	splashes.position = Vector3(focus.x,world.board.layout.height_at(focus.x,focus.z)+0.045,focus.z)
	splash_material.set_shader_parameter("rain_gain",rain)
	splash_material.set_shader_parameter("weather_clock",clock)

func update_roofs() -> void:
	if not roof_texture: return
	var bucket := Vector2i(floori(world.camera_rig.focus.x/12),floori(world.camera_rig.focus.z/12))
	if roof_revision == world.board.revision and roof_bucket == bucket and roof_count == world.session.buildings.size(): return
	roof_revision = world.board.revision
	roof_bucket = bucket
	roof_count = world.session.buildings.size()
	var image := Image.create(128,128,false,Image.FORMAT_RF)
	image.fill(Color(-100,0,0))
	for cell in world.trees:
		var p: Vector3 = world.board.point(cell)
		if p.distance_to(world.camera_rig.focus) < 36: image.set_pixel(cell.x,cell.y,Color(p.y+3.3,0,0))
	for b in world.session.buildings:
		if b.hp > 0 and b.remaining <= 0 and b.kind not in ["fossil","fire","gate"]:
			var p: Vector3 = world.board.point(b.cell)
			image.set_pixel(b.cell.x,b.cell.y,Color(p.y+1.9,0,0))
	roof_texture.update(image)
	update_eaves(world.camera_rig.focus)
