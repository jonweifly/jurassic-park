extends SceneTree
const STEP := 1.0 / 60
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	preload("res://scripts/preferences.gd").file_path = "user://reactions_test/preferences.cfg"
	preload("res://scripts/save_store.gd").directory = "user://reactions_test"
	var w: Node = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.sound.set_process(false)
	w.start_session(1500, "standard", 361)
	var hero: Node3D = w.hero
	var c: RefCounted = hero.visual.contact
	var detail: Node3D = hero.visual.survivor_detail
	expect(detail != null and detail.hands.size() == 2, "Hand meshes attach to both animated wrists")
	if not detail:
		w.free()
		quit(1)
		return
	var relaxed: Mesh = detail.hands[0].mesh
	var reaction: RefCounted = hero.visual.motion.reaction
	var start := hero.position
	var d: Node3D = w.spawn_dinosaur(start + Vector3(-3, 0, 3), "raptor")
	w.vision.update()
	var seed_before: int = w.rng.state
	var revision: int = w.board.revision
	d.hide()
	for frame in 30: hero.advance(STEP)
	var rest: Basis = c.pose("head").basis
	expect(reaction.alert == 0 and reaction.glance == 0, "Hidden threats cannot be detected through the pose")
	d.show()
	for frame in 30: hero.advance(STEP)
	expect(reaction.alert > .8 and reaction.glance < -.4, "Visible raptor attracts attention to the correct side")
	expect(rest.get_rotation_quaternion().angle_to(c.pose("head").basis.get_rotation_quaternion()) > .3, "Head bone turns toward visible danger")
	expect(hero.position == start and hero.visual.model.rotation.y == 0, "Looking leaves gameplay coordinates and aim alone")
	d.hide()
	hero.health = 39
	for frame in 5: hero.advance(STEP)
	expect(reaction.hit > .9, "Impact starts quickly")
	for frame in 60: hero.advance(STEP)
	expect(reaction.hit == 0 and reaction.injury > .8 and reaction.alert < .05, "Guard persists after impact while threat disappears")
	var injured: Vector3 = c.pose("handL").origin
	hero.health = hero.max_health
	for frame in 60: hero.advance(STEP)
	expect(reaction.hit == 0 and reaction.injury < .01 and injured.distance_to(c.pose("handL").origin) > .17, "Healing releases the protective hand without faking a new hit")
	var base_speed: float = hero.speed
	hero.carrying = true
	hero.cargo_kind = "wood"
	for i in 4:
		hero.route = PackedVector3Array([start + Vector3.BACK * (5 if i % 2 == 0 else 0)])
		for frame in 60: hero.advance(STEP)
	expect(reaction.fatigue > .85 and hero.visual.bundle.visible, "Hauling produces visible exertion with cargo still attached")
	expect(detail.hands[0].mesh != relaxed, "Carrying switches to a closed grip")
	hero.carrying = false
	hero.route.clear()
	for frame in 300: hero.advance(STEP)
	expect(reaction.fatigue < .01 and hero.speed == base_speed, "Rest clears visual exertion without a speed penalty")
	expect(detail.hands[0].mesh == relaxed, "Put-down releases the grip")
	w.session.elapsed = w.session.duration
	w.session.phase = "evacuate"
	w.director.update()
	w.go_to_extraction()
	for frame in 30: hero.advance(STEP)
	expect(reaction.escape > .85 and not hero.route.is_empty(), "Real H command triggers the evacuation run")
	hero.route.clear()
	for frame in 60: hero.advance(STEP)
	expect(reaction.escape < .01 and hero.speed == base_speed, "Stopping releases the evacuation lean")
	expect(w.board.revision == revision and w.rng.state == seed_before, "No extra path edits or simulation RNG draws")
	hero.health = 0
	hero.advance(STEP)
	expect(hero.animation_state == "death" and reaction.hit == 0 and reaction.injury == 0, "Death takes priority over reactions")
	w.free()
	print("SURVIVOR REACTIONS: ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
