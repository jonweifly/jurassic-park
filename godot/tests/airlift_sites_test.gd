extends SceneTree
const Sites = preload("res://scripts/airlift_sites.gd")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func expect(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func check_terrain(w: Node, site: Dictionary, start: Vector3) -> void:
	var p: Vector3 = w.board.point(site.cell)
	var low := p.y
	var high := p.y
	var dry := true
	for dx in range(-5, 6):
		for dz in range(-5, 6):
			var h: float = w.board.layout.height_at(p.x + dx, p.z + dz)
			low = minf(low, h)
			high = maxf(high, h)
			if w.board.layout.submerged_at(p.x + dx, p.z + dz): dry = false
	expect(dry and high - low <= 1.2, site.name + " must remain level and dry")
	expect(Sites.clear_and_reachable(w, site.cell), site.name + " keeps its full clearing")
	w.command(p, true)
	var distance: float = w.worker.route_length(w.hero.route)
	expect(distance >= 45 and distance <= 110, site.name + " has a fair route from the west shore")
	for frame in range(1200):
		if w.hero.route.is_empty(): break
		w.hero.advance(0.1)
	expect(w.hero.position.distance_to(p) < 0.1, site.name + " reached using survivor movement")
	print(site.name, "  ", snappedf(distance, 0.1), " m")
	w.hero.position = start
	w.stop_order()

func run() -> void:
	var w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.sound.set_process(false)
	w.start_session(1500.0, "standard", 1)
	var start: Vector3 = w.hero.position
	expect(w.board.cell_at(w.extraction) == Sites.SITES[0].cell, "Index zero is the authored landing")
	for site in Sites.SITES: check_terrain(w, site, start)
	var tent: Dictionary = w.session.build("tent", w.board.cell_at(start) + Vector2i.RIGHT)
	tent.remaining = 0.0
	w.board.block_building(tent.cell, tent.id)
	w.create_building_visual(tent)
	w.enter_shelter(w.hero, tent)
	var revision: int = w.board.revision
	var trees: int = w.trees.size()
	var state: int = w.rng.state
	var seeds := [4, 2, 1]
	expect(Sites.choose(w, 0) == 0, "Reference seed prefers the original valley")
	for i in seeds.size():
		expect(Sites.choose(w, seeds[i]) == i, "West shore tent seed %d selects %s" % [seeds[i], Sites.SITES[i].name])
	expect(w.hero.is_sheltered() and w.hero.position == start, "Choosing does not move the survivor")
	w.hero.position = w.board.point(tent.cell)
	expect(Sites.choose(w, seeds[2]) == 2 and not w.board.is_open(tent.cell), "Restored shelter occupant can depart without unblocking the tent")
	w.hero.position = start
	expect(state == w.rng.state and revision == w.board.revision and trees == w.trees.size(), "Choosing never clears trees, opens gates or consumes simulation RNG")
	var north: Vector2i = Sites.SITES[1].cell
	var west: Vector2i = Sites.SITES[2].cell
	w.session.buildings.append({"kind":"gate", "hp":10, "cell":north + Vector2i.RIGHT, "open":true})
	expect(not Sites.clear_and_reachable(w, north), "An open gate still occupies the pad")
	w.session.buildings.pop_back()
	w.board.block_building(north, 1001)
	expect(Sites.choose(w, seeds[1]) != 1, "A building at a candidate excludes it")
	w.board.remove_building(north)
	var valley: Vector2i = Sites.SITES[0].cell
	w.session.buildings.append({"kind":"tower", "hp":10, "cell":valley + Vector2i(5, 0)})
	expect(Sites.choose(w, 0) != 0, "Even the reference seed avoids a living camp")
	w.session.buildings.pop_back()
	for offset in range(-4, 5):
		for signum in [-4, 4]:
			w.board.block_building(west + Vector2i(signum, offset), 1002)
			w.board.block_building(west + Vector2i(offset, signum), 1002)
	expect(Sites.choose(w, seeds[2]) != 2, "An empty but completely enclosed pad is not reachable")
	w.board.block_building(north, 1003)
	expect(Sites.choose(w, seeds[1]) == 0, "Original pad is the fallback when alternates are unusable")
	w.board.block_building(valley, 1004)
	expect(Sites.choose(w, seeds[2]) == 0 and not w.board.is_open(valley), "No route leaves the reserved fallback and obstacles intact")
	w.free()
	print("AIRLIFT SITES: ", checks, " checks, ", failures, " failures")
	quit(0 if failures == 0 else 1)
