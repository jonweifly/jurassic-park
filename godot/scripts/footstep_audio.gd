extends RefCounted
## Contact is a local presentation event. Replicas already receive clip and phase.
## Never broadcast a second sound event, or spend simulation RNG on variation.
const Regions = preload("res://scripts/regions.gd")
var planted := {}
var serial := 0

static func surface(world: Node, at: Vector3) -> String:
	var layout: RefCounted = world.board.layout
	if layout.wading_at(at.x, at.z): return "step_water"
	var cell: Vector2i = world.board.cell_at(at)
	var biomes: RefCounted = world.scenery.biomes if world.scenery else null
	if biomes and world.board.inside(cell):
		var i := cell.y * 128 + cell.x
		if biomes.coast[i] <= 6.0 or biomes.stream[i] <= 3.0: return "step"
	if world.board.released_terrain.has(cell) or Regions.at(at) in ["mountain", "ice", "center"]:
		return "step"
	return "step_grass"

func update(sound: Node) -> void:
	var world: Node = sound.world
	var actors: Array = world.survivors()
	for actor in planted.keys():
		if not is_instance_valid(actor) or actor not in actors: planted.erase(actor)
	for actor in actors:
		if actor.health <= 0 or actor.is_sheltered() or actor.animation_state not in ["walk", "carry"]:
			planted.erase(actor)
			continue
		var player: AnimationPlayer = actor.visual.player
		if not player.is_playing(): continue
		# Heel contact at the start of each support half-cycle, after toe roll.
		var phase := player.current_animation_position / maxf(.01, player.current_animation_length)
		var foot := floori(fposmod(phase - .05, 1.0) * 2)
		var previous: int = planted.get(actor, 1 if phase < .05 else -1)
		planted[actor] = foot
		if previous == foot or not sound.audible(actor.position): continue
		var key := surface(world, actor.position)
		var pace := clampf(actor.current_speed / 5.0, 0.0, 1.0)
		if world.coop.active and not world.coop.hosting: pace = .86
		var gain := lerpf(-6.7, -3.0, pace) + (.9 if actor.carrying else 0.0)
		var pitch := .98 + .045 * sin(2.39 * serial) + .035 * pace - (.055 if actor.carrying else 0.0)
		sound.play_local(key, actor.position, gain, false, pitch, "foot_%s" % world.survivor_id(actor))
		serial += 1
