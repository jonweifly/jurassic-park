extends SceneTree
const Plan = preload("res://scripts/airlift_plan.gd")
const Run = preload("res://scripts/island_run.gd")
const Practice = preload("res://scripts/airlift_practice.gd")
const Save = preload("res://scripts/save_store.gd")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(reason)

func island() -> Node:
	var w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.sound.set_process(false)
	return w

func set_up() -> Node:
	var w := island()
	w.start_session(1500, "standard", 2)
	var s = w.session
	s.island_run.event = 3
	s.island_run.boss = true
	s.wood = 100
	s.gold = 100
	for spec in [["tent", Vector2i.RIGHT], ["generator", Vector2i.UP]]:
		var b: Dictionary = s.build(spec[0], w.board.cell_at(w.hero.position) + spec[1])
		b.remaining = 0.0
		w.board.block_building(b.cell, b.id)
		w.create_building_visual(b)
	return w

func selection() -> void:
	var w := set_up()
	var s = w.session
	s.elapsed = 1304.0
	w.director.update()
	w.hud.refresh(0)
	check(not w.extraction_marker.visible and not w.extraction_feedback.mark.visible and not w.hud.extraction_button.visible, "No false H before the reveal")
	check(not Plan.resolved(s) and Plan.generator(s).id == 2, "Ready generator does not reveal the pad")
	s.elapsed += 1.0
	w.director.update()
	w.hud.refresh(0)
	var h: Vector3 = w.extraction
	check(Plan.resolved(s) and h == w.board.point(Plan.Sites.SITES[1].cell), "A different landing site is selected at the deadline")
	check(w.extraction_feedback.mark.visible and w.extraction_feedback.caption.position == h + Vector3.UP * 2.8, "Terrain glyph and arc follow the announced clearing")
	check(w.hud.extraction_button.visible and w.extraction_feedback.route_meters > 60, "Route is available ahead of the boss")
	var barrier: Vector2i = w.board.cell_at(h)
	var exit_cell := Vector2i(-1, -1)
	for point in w.extraction_feedback.route_preview:
		var delta: Vector2i = w.board.cell_at(point) - barrier
		if maxi(absi(delta.x), absi(delta.y)) == 4: exit_cell = w.board.cell_at(point)
	for x in range(-4,5):
		for edge in [-4,4]:
			w.board.block_building(barrier + Vector2i(edge,x), 99)
			w.board.block_building(barrier + Vector2i(x,edge), 99)
	w.director.update()
	w.hud.refresh(0)
	check(w.extraction == h and w.hud.extraction_button.disabled, "Blocked announced route stays put and reports blockage")
	# Restore the original approach. A diagonal crossing requires both sides open.
	for edge in range(-4,5):
		for side in [-4,4]:
			for cell in [barrier + Vector2i(edge, side), barrier + Vector2i(side, edge)]:
				if cell.distance_to(exit_cell) <= 2.0: w.board.remove_building(cell)
	w.hud.refresh(0)
	check(not w.hud.extraction_button.disabled and not w.extraction_feedback.route_preview.is_empty(), "Opening the exit restores the route")
	w.spawn_dinosaur(h, "raptor")
	w.go_to_extraction()
	check(w.order == "move" and w.order_target == h and w.hero.route[-1] == h, "Travel is a move command even if occupied")
	w.free()
	w = set_up()
	s = w.session
	s.duration = 1200.0
	s.elapsed = 1005.0
	w.director.update()
	check(Plan.resolved(s), "Early radio advances the reveal")
	var snap := Save.snapshot(w)
	check(Save.validate(snap) == "", "Selection snapshot is valid")
	for field in ["site", "recovered", "scout", "generator", "until", "diverted"]:
		var bad := snap.duplicate(true)
		bad.session.island_run.airlift[field] = 99
		check(Save.validate(bad) != "", "Reject invalid " + field)
	snap.session.island_run.erase("airlift")
	w.free()
	w = island()
	Save.apply(w, snap)
	w.paused = false
	w.session.elapsed = 1190.0
	w.director.update()
	check(w.extraction_marker.visible and not Plan.resolved(w.session) and w.dinosaurs.is_empty(), "Legacy short-wave save keeps fixed H and no vanguard")
	w.free()

func decoy() -> void:
	var w := set_up()
	var s = w.session
	s.elapsed = 1463.0
	w.director.update()
	Plan.trigger(w)
	check(s.island_run.airlift.generator == -1, "Alarm cannot start early")
	s.elapsed = 1484.0
	w.paused = true
	Plan.trigger(w)
	check(not Plan.active(s), "Pause blocks remote commands")
	w.paused = false
	s.island_run.airlift.recovered = 1
	w.hud.refresh(0)
	w.hud.airlift_display.alarm.pressed.emit()
	check(Plan.active(s) and s.island_run.airlift.until == 1529.0, "Successful delivery gives a 45s diversion")
	var goal: Vector3 = w.board.point(s.building(2).cell)
	s.elapsed = 1488.0
	w.director.update()
	w.director.update()
	check(w.dinosaurs.size() == 1 and w.dinosaurs[0].get_meta("ai_patrol_destination") == goal, "Exactly one actual scout approaches the generator")
	check(Save.write(w) == "", "Mid-alarm state saves")
	var state := Save.read_slot("manual")
	check(state.has("data"), "Saved state is readable")
	var h: Vector3 = w.extraction
	w.free()
	w = island()
	Save.apply(w, state.data)
	s = w.session
	check(w.paused and w.extraction == h and Plan.active(s) and s.island_run.airlift.scout, "Load retains pad, remaining alarm and scout phase")
	w.paused = false
	w.director.update()
	check(w.dinosaurs.size() == 1, "Load never duplicates the pre-arrival group")
	Plan.trigger(w)
	check(s.island_run.airlift.until == 1529.0, "An active alarm cannot be extended by repeated clicks")
	s.elapsed = s.duration
	s.phase = "evacuate"
	s.evacuation_elapsed = 24.0
	w.director.update()
	check(s.island_run.airlift.diverted == 2 and w.dinosaurs.size() == 3, "Timed alarm also intercepts the first reinforcement")
	for d in w.dinosaurs: check(d.get_meta("ai_patrol_destination") == goal, "Actual patrol destination follows the alarm")
	s.evacuation_elapsed = 60.0
	w.director.update()
	check(not Plan.active(s) and w.dinosaurs[-1].get_meta("ai_patrol_destination") == h, "Later reinforcements return to H after expiry")
	Plan.trigger(w)
	check(not Plan.active(s), "Spent alarm stays spent")
	w.free()
	w = set_up()
	s = w.session
	s.elapsed = 1484.0
	w.director.update()
	Plan.trigger(w)
	check(s.island_run.airlift.until == 1514.0, "Unmodified alarm lasts 30s")
	s.building(2).hp = 0.0
	s.elapsed = 1488.0
	w.director.update()
	check(s.island_run.airlift.until == 0 and w.dinosaurs[0].get_meta("ai_patrol_destination") == w.extraction, "Destruction cancels even at the exact dispatch tick")
	s.buildings[1].hp = 100.0
	Plan.trigger(w)
	check(not Plan.active(s), "Restoring power cannot recharge a spent alarm")
	w.free()

func lightning() -> void:
	var w := set_up()
	var s = w.session
	s.weather_seed = 0
	s.duration = 1360.0
	s.elapsed = 1340.0
	Plan.reveal(w)
	Plan.trigger(w)
	check(Plan.active(s), "A powered alarm starts before a surge")
	var until: float = s.island_run.airlift.until
	s.elapsed = 1350.0
	Plan.tick(w)
	w.hud.refresh(0)
	check(not Plan.active(s) and "雷击暂停" in w.hud.airlift_display.alarm.text, "A surge stops diversion even with no other power demand")
	s.elapsed += s.power_outage() + 0.01
	Plan.tick(w)
	check(Plan.active(s) and s.island_run.airlift.until == until, "Power returns without extending the alarm")
	w.free()

func full_island() -> void:
	var w := set_up()
	var s = w.session
	s.elapsed = 1484.0
	w.director.update()
	Plan.trigger(w)
	for i in range(36 + w.director.Hard.EVACUATION_RESERVE):
		var d: Node3D = w.spawn_dinosaur(w.hero.position, "raptor")
		d.set_meta("ai_state", "patrol")
	s.elapsed = 1488.0
	w.director.update()
	check(s.island_run.airlift.scout and s.island_run.airlift.diverted == 0, "Busy patrols at the population cap do not count as a diversion")
	var idle: Node3D = w.dinosaurs[0]
	idle.set_meta("ai_state", "idle")
	var goal: Vector3 = w.board.point(s.building(2).cell)
	idle.position = w.board.point(w.board.cell_at(w.hero.position) + Vector2i.DOWN * 3)
	check(w.director.spawn_group(["raptor", "raptor"], true) and s.island_run.airlift.diverted == 1 and idle.get_meta("ai_patrol_destination", Vector3.INF) == goal, "One available idle patrol counts as one diverted wave")
	w.free()

func practice() -> void:
	var storm := island()
	Practice.begin(storm, 52)
	check(storm.session.power_outage() > 0 and storm.session.buildings.size() == Practice.CAMP.size(), "Starting practice mid-surge preserves all prebuilt defenses")
	storm.free()
	for seed_value in [1, 2, 4]:
		var w := island()
		Practice.begin(w, seed_value)
		check(w.airlift_practice and w.session.elapsed == 1440.0 and w.session.buildings.size() == Practice.CAMP.size(), "Practice starts at the defended camp")
		check(w.hud.save_button.disabled and Save.write(w, true) != "", "Practice cannot overwrite a real save")
		var alarm := false
		for step in 2700:
			if step == 1190:
				Plan.trigger(w)
				alarm = Plan.active(w.session)
				w.go_to_extraction()
			w._physics_process(1.0 / 30)
			if w.session.phase in ["won","lost"]: break
		print("PRACTICE ", seed_value, " ", Plan.site_name(w.session), " alarm=", alarm, " hp=", w.hero.health, " ", w.session.phase, " time=", w.session.evacuation_elapsed)
		check(alarm and w.session.phase == "won", "A well-timed alarm and actual withdrawal can win on every practice route")
		w.free()

func run() -> void:
	Save.directory = "user://airlift_test_%s" % Time.get_ticks_usec()
	selection()
	decoy()
	lightning()
	full_island()
	practice()
	print("AIRLIFT: ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
