extends SceneTree
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func expect(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(reason)
func run() -> void:
	var w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.sound.set_process(false)
	w.start_session(1500,"standard",361)
	var f = w.airlift_visual
	var s = w.session
	f.update(.03)
	expect(not f.aircraft, "No resource allocation while the aircraft is off-site")
	s.elapsed = s.duration - 4
	w.director.update()
	w.vision.update()
	f.update(.03)
	expect(not f.aircraft, "No rescue craft visible through fog")
	w.hero.position = w.extraction
	w.vision.update()
	var seed_state: int = w.rng.state
	var revision: int = w.board.revision
	f.update(.03)
	expect(f.aircraft and f.aircraft.visible and not f.cable.visible, "Approach initially keeps winch stowed")
	var distant: float = f.aircraft.position.distance_to(w.extraction)
	s.elapsed = s.duration
	s.phase = "evacuate"
	s.evacuation_elapsed = 8.0
	f.update(.03)
	expect(f.aircraft.position.distance_to(w.extraction) < distant and f.cable.visible and f.hook.visible, "Aircraft lowers its winch at H")
	var at_h: Transform3D = f.aircraft.transform
	var rotor_at_h: Transform3D = f.main_rotor.transform
	w.paused = true
	f.update(5)
	expect(at_h.is_equal_approx(f.aircraft.transform) and rotor_at_h.is_equal_approx(f.main_rotor.transform), "Pause holds the flight pose")
	w.paused = false
	s.evacuation_elapsed += .25
	f.update(.03)
	expect(not rotor_at_h.is_equal_approx(f.main_rotor.transform), "The rotor turns")
	s.evacuation_elapsed = 8.0
	f.update(.03)
	expect(at_h.is_equal_approx(f.aircraft.transform) and rotor_at_h.is_equal_approx(f.main_rotor.transform), "Replay and load restore frame from the same saved time")
	s.phase = "won"
	f.update(1.4)
	expect(f.aircraft.position.y > at_h.origin.y and not f.cable.visible, "Winning retracts the winch and starts ascent")
	f.update(3.0)
	expect(not f.aircraft.visible, "Aircraft clears after departure")
	s.phase = "evacuate"
	s.island_run = {}
	f.update(.03)
	expect(not f.aircraft.visible, "Legacy sessions retain original visuals")
	expect(w.board.revision == revision and seed_state == w.rng.state, "Flight never alters board navigation or RNG")
	w.free()
	print("AIRLIFT VISUAL: ",checks," checks, ",failures," failures")
	quit(0 if failures == 0 else 1)
