extends SceneTree
const Run = preload("res://scripts/island_run.gd")
const Save = preload("res://scripts/save_store.gd")
const Scene = preload("res://scenes/main.tscn")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func island() -> Node:
	var w := Scene.instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.sound.set_process(false)
	return w

func run() -> void:
	Save.directory = "user://island_test"
	var w := island()
	w.start_session(1500, "standard", 361)
	var s = w.session
	check(s.wood == 5 and w.worker.capacity() == 2 and s.technologies.has("pack_1"), "Starter kit and next upgrade")
	var cell: Vector2i = w.board.cell_at(w.hero.position)
	var tent: Dictionary = s.build("tent", cell + Vector2i.RIGHT)
	tent.remaining = 0.0
	w.board.block_building(tent.cell, tent.id)
	w.create_building_visual(tent)
	s.elapsed = 175.0
	w.spawn_clocks[0].next = 400.0
	w.director.update()
	w.hud.refresh(0)
	var offer := Run.offer(s)
	check(not offer.is_empty() and w.hud.signal_button.visible, "First dispatch reaches HUD")
	w.hud.signal_button.pressed.emit()
	var panel = w.hud.outfit_panel
	check(panel.panel.visible and panel.tabs.current_tab == 1 and w.paused, "Signal opens paused field tab")
	panel.venture.pressed.emit()
	check(not w.paused and s.island_run.accepted and w.order == "field", "Choice starts a real field route")
	check(not Run.choose(w, false).is_empty(), "No double dipping")
	var snap := Save.snapshot(w)
	check(Save.validate(snap).is_empty(), "Active expedition can save")
	var bad := snap.duplicate(true)
	bad.session.island_run.cards = [1,1,2]
	check(not Save.validate(bad).is_empty(), "Malformed deck rejected")
	bad = snap.duplicate(true)
	bad.session.erase("island_run")
	check(Save.validate(bad).is_empty(), "Existing saves without dispatch state load")
	w.free()
	w = island()
	Save.apply(w, snap)
	w.paused = false
	s = w.session
	check(s.island_run.accepted and Run.offer(s) == offer, "Load preserves choice, seed and reward")
	for i in range(4800):
		w._physics_process(1.0 / 30)
		if s.island_run.event > 0: break
	check(s.outfitting.sites.supplies.status == "completed", "Actual route and automatic return complete")
	var wood: int = 5 + Run.Sites.SITES.supplies.wood + offer.extra_wood
	var gold: int = 10 + Run.Sites.SITES.supplies.gold + offer.extra_gold
	check(s.wood == wood and s.gold == gold, "Full expedition payout once")
	w.outfitting.tick_actor(0.1)
	check(s.wood == wood and s.gold == gold and Run.offer(s).is_empty(), "No duplicate settlement")
	s.elapsed = 485.0
	Run.update(w)
	var second := Run.offer(s)
	check(second != offer and s.island_run.site != "supplies", "New target and non-repeating card")
	check(Run.choose(w,false).is_empty() and s.wood == wood + second.wood and s.gold == gold + second.gold, "Safe choice grants listed resources")
	check(not Run.choose(w,false).is_empty(), "Repeated safe claim blocked")
	check(s.island_run.airlift.recovered == 1, "Only the timed return extends the camp alarm, once")
	s.elapsed = 850.0
	Run.update(w)
	var stock := Vector2i(s.wood,s.gold)
	s.elapsed += Run.WINDOW
	Run.update(w)
	check(Run.offer(s).is_empty() and not Run.choose(w,false).is_empty() and Vector2i(s.wood,s.gold) == stock, "Timeout has no charge or reward")
	s.duration = 1200.0
	s.elapsed = 1040.0
	w.spawn_clocks[0].next = 1120.0
	w.director.update()
	check(w.spawn_clocks[0].warned and w.dinosaurs.is_empty(), "Early radio reschedules the warning")
	s.elapsed = 1050.0
	w.director.update()
	w.director.update()
	check(s.island_run.boss and w.dinosaurs.size() == 1 and w.dinosaurs[0].get_meta("species") == "alpha_trex", "Only one pre-rescue boss")
	check(Save.validate(Save.snapshot(w)).is_empty(), "Post-boss state serializes")
	w.free()
	w = island()
	w.start_session(2700, "standard", 361)
	check(w.session.island_run.is_empty() and w.worker.capacity() == 1 and w.session.wood == 0, "Long game rules retained")
	w.free()
	print("ISLAND RUN: ", checks," checks, ",failures," failures")
	quit(1 if failures else 0)
