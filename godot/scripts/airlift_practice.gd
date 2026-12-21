extends RefCounted
## A playable final minute, using the regular director, economy, movement and combat.
## Place a prepared camp in the authored western clearing. Never touch save slots.
const Plan = preload("res://scripts/airlift_plan.gd")
const CAMP := [
	["tent", Vector2i(-2, 0)], ["fire", Vector2i(1, 0)],
	["generator", Vector2i(-1, -2)], ["tower", Vector2i(2, -2)],
	["tower", Vector2i(-3, 2)], ["tower", Vector2i(2, 2)],
	["shelter", Vector2i(3, -1)], ["shelter", Vector2i(3, 0)]
]

static func begin(w: Node, seed_value: int) -> void:
	if w.started or w.coop.active or w.Features.peripheral_enabled: return
	w.airlift_practice = true
	w.start_session(1500.0, "standard", seed_value)
	var s = w.session
	s.rescue_warned = true
	s.island_run.wave = 12
	s.island_run.event = 3
	s.island_run.boss = true
	s.island_run.airlift.recovered = 1
	s.technologies.defense = true
	s.wood = 250
	s.gold = 250
	var entry: Vector2i = w.board.cell_at(w.hero.position)
	for piece in CAMP:
		var cell: Vector2i = entry + piece[1]
		if not w.board.can_build(cell): continue
		var b: Dictionary = s.build(piece[0], cell)
		if b.is_empty(): continue
		b.remaining = 0.0
		w.board.block_building(cell, b.id)
		w.create_building_visual(b)
	# Build the starting camp before advancing the clock. A surge at the entry
	# time should temporarily disable existing towers, never remove them.
	s.elapsed = s.duration - 60.0
	s.wood = 20
	s.gold = 16
	var gear: Dictionary = w.outfitting.actor()
	gear.kits = 2
	gear.rifle = 1
	gear.vest = 1
	w.outfitting.apply_equipment(w.hero)
	w.camera_size = 23
	w.update_camera(0)
	w.update_lighting()
	w.vision.update()
	w.narrative.reset(true)
	Plan.reveal(w)
	w.director.spawn_group(["trex", "raptor"])
	w.hud.toast("突围演练 · 先守住发电站。按 %s 使用急救包，点击左上角前往 H 点。" % w.preferences.key_name("kit"))
	w.hud.refresh(0)
