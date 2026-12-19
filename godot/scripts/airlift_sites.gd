extends RefCounted
## Stable save indices on organic-island-v3. The original reserved pad is always 0.
const SITES := [
	{"name":"河谷空地", "cell":Vector2i(54, 64)},
	{"name":"北林凹地", "cell":Vector2i(40, 25)},
	{"name":"西岸岩谷", "cell":Vector2i(20, 69)},
]
const CAMP_DISTANCE := 30.0

static func choose(w: Node, seed_value: int) -> int:
	var options: Array[int] = []
	var fallback := 0
	var best_distance := -1.0
	for i in SITES.size():
		var cell: Vector2i = SITES[i].cell
		if not clear_and_reachable(w, cell): continue
		var nearest := INF
		for b in w.session.buildings:
			if b.hp <= 0: continue
			nearest = minf(nearest, cell.distance_to(b.cell) * w.board.CELL)
		if nearest >= CAMP_DISTANCE: options.append(i)
		# If every clearing is near a camp, still prefer a reachable pad.
		if nearest > best_distance:
			best_distance = nearest
			fallback = i
	if options.is_empty(): return fallback
	# Seed zero is the reference run for scripted sessions. Live games use positive seeds.
	if seed_value == 0: return options.front()
	# Do not consume simulation RNG or reuse the first shortwave card draw.
	var random := RandomNumberGenerator.new()
	random.seed = seed_value ^ 0x48454c49
	return options[random.randi_range(0, options.size() - 1)]

static func clear_and_reachable(w: Node, cell: Vector2i) -> bool:
	# The authored plateaus are tested for slope and water. Recheck the live
	# footprint, including open gates (unblocked) and reserved search sites.
	for dx in range(-3, 4):
		for dy in range(-3, 4):
			var tile := cell + Vector2i(dx, dy)
			if not w.board.is_open(tile) or w.trees.has(tile): return false
	for b in w.session.buildings:
		if b.hp > 0 and absi(b.cell.x - cell.x) <= 3 and absi(b.cell.y - cell.y) <= 3: return false
	# Sheltering hides the survivor but leaves them at the actual tent approach.
	var origin: Vector3 = w.hero.position
	if w.board.cell_at(origin) == cell: return true
	return not w.board.route(origin, w.board.point(cell), false, w.hero.body_radius).is_empty()
