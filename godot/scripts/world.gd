extends Node3D
const Preferences = preload("res://scripts/preferences.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Features = preload("res://scripts/feature_policy.gd")
const SaveStore = preload("res://scripts/save_store.gd")
const SaveMigration = preload("res://scripts/save_migration.gd")
const MapCatalog = preload("res://scripts/map_catalog.gd")
const Expedition = preload("res://scripts/expedition.gd")
const Director = preload("res://scripts/session_director.gd")
const Session = preload("res://scripts/session.gd")
const Board = preload("res://scripts/board.gd")
const Regions = preload("res://scripts/regions.gd")
const Worker = preload("res://scripts/worker.gd")
const Vision = preload("res://scripts/vision.gd")
const DinosaurAI = preload("res://scripts/dinosaur_ai.gd")
const Pawn = preload("res://scripts/pawn.gd")
const HUD = preload("res://scripts/hud.gd")
const Sound = preload("res://scripts/sound.gd")
const PointerFeedback = preload("res://scripts/pointer_feedback.gd")
const CameraRig = preload("res://scripts/camera_rig.gd")
const Scenery = preload("res://scripts/scenery.gd")
const Weather = preload("res://scripts/weather.gd")
const Airlift = preload("res://scripts/airlift_plan.gd")
const ExtractionFeedback = preload("res://scripts/extraction_feedback.gd")
const BuildAccess = preload("res://scripts/build_access.gd")
const DefenseFeedback = preload("res://scripts/defense_feedback.gd")
const ShotEffect = preload("res://scripts/shot_effect.gd")
const DefenseCombat = preload("res://scripts/defense_combat.gd")
const EncounterPresentation = preload("res://scripts/encounter_presentation.gd")
const DinosaurSigns = preload("res://scripts/dinosaur_signs.gd")
const SurvivorNarrative = preload("res://scripts/survivor_narrative.gd")
const SurvivorScene = preload("res://scenes/models/survivor.tscn")
const Dinosaurs = preload("res://scripts/dinosaur_catalog.gd")
const TreeScene = preload("res://scenes/models/tree.tscn")
const RockScene = preload("res://scenes/models/rock.tscn")
const Coop = preload("res://scripts/coop_session.gd")
const FossilScene = preload("res://scenes/models/fossil.tscn")
const ConstructionRules = preload("res://scripts/construction_rules.gd")
const EventBus = preload("res://scripts/game_event_bus.gd")

var preferences = Preferences.new()
var session = Session.new()
var board = Board.new()
var crowd = preload("res://scripts/crowd.gd").new()
var worker: RefCounted
var build_access: RefCounted
var vision: RefCounted
var dino_ai: RefCounted
var defense: RefCounted
var hero: Node3D
var camera: Camera3D
var interaction_targets: RefCounted
var pointer_feedback: Control
var camera_rig: RefCounted
var scenery: RefCounted
var weather: RefCounted
var camera_focus := Vector3(0, 0, 0)
var camera_size := 36.0
var hud: CanvasLayer
var sound: Node
var sun: DirectionalLight3D
var environment: Environment
var sky_material: ProceduralSkyMaterial
var rng := RandomNumberGenerator.new()
var trees: Dictionary = {}
var fossils: Array[Vector3] = []
var dinosaurs: Array[Node3D] = []
var visuals: Dictionary = {}
var model_cache: Dictionary = {}
var ghost: MeshInstance3D
var destination: MeshInstance3D
var hover_cell := Vector2i.ZERO
var build_mode := ""
var build_rotation := 0.0
var barrier_preview: Node3D
var barrier_preview_kind := ""
var selected_id := -1
var paused := false
var night := false
var order := "idle"
var order_target := Vector3.ZERO
var hero_route_revision := -1
var spawn_clocks: Array[Dictionary] = []
var extraction := Vector3(1, 0, -31)
var extraction_marker: MeshInstance3D
var extraction_feedback: RefCounted
var airlift_visual: RefCounted
var effects: Array[Dictionary] = []
var frame_count := 0
var capture_path := ""
var demo_mode := false
var airlift_practice := false
## Opt-in visual pass. Gameplay data, navigation and the original assets remain
## the default so captures and saves can be compared or rolled back directly.
var cinematic_art_enabled := false
var started := false
var director: RefCounted
var adventure: RefCounted
var outfitting: RefCounted
var autosave_clock := 0.0
var persistence_enabled := not ("--script" in OS.get_cmdline_args())
var save_status := "尚未存档"
var low_health_warned := false
var outage_warned := false
var defense_notice_after := 0.0
var shelter_warned: Dictionary = {}
var coop: Node
var robots: RefCounted
var encounter: Control
var dinosaur_signs: RefCounted
var map_id: String = MapCatalog.selected_id
var narrative: RefCounted
var events: RefCounted = EventBus.new()
func _ready() -> void:
	get_tree().auto_accept_quit = false
	cinematic_art_enabled = "--cinematic-art" in OS.get_cmdline_user_args() or (OS.has_feature("template") and "--original-environment" not in OS.get_cmdline_user_args())
	if persistence_enabled:
		SaveMigration.copy_legacy_data()
		preferences.load_file()
	rng.seed = 65065
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="): capture_path = arg.trim_prefix("--capture=")
		if arg.begins_with("--map=") and MapCatalog.is_valid(arg.trim_prefix("--map=")): MapCatalog.selected_id = arg.trim_prefix("--map=")
		if arg == "--demo": demo_mode = true
		if arg == "--quick-session": session.duration = 480.0
	map_id = MapCatalog.selected_id
	board.load_layout(map_id)
	if not board.layout.free_fossil_placement:
		for zone in board.layout.gold_zones: session.deposit_reserves[str(zone.id)] = int(zone.reserve_gold)
	var start_cell := choose_survival_spawn()
	extraction = board.point(Vector2i(64, 48))
	make_environment()
	if has_node("Island"):
		configure_island_map()
		register_terrain()
	else: make_terrain()
	if not board.layout.free_fossil_placement and not board.layout.gold_zones.is_empty(): make_gold_markers()
	extraction = preload("res://scripts/landing_site.gd").choose(self, board.point(start_cell))
	if "--bake-map" in OS.get_cmdline_user_args():
		bake_terrain()
		set_process(false)
		set_physics_process(false)
		get_tree().quit()
		return
	var raptor_interval := rng.randf_range(70, 90)
	spawn_clocks = [
		{"period": raptor_interval, "next": raptor_interval, "species": ["raptor", "raptor", "small_raptor"]},
		{"period": 160.0, "next": 160.0, "species": ["trex", "trex", "young_trex"]},
	]
	_spawn_survivor(start_cell)

func choose_survival_spawn() -> Vector2i:
	var candidates: Array[Vector2i] = []
	for cell in board.layout.build.size():
		var plot := Vector2i(cell % Board.SIDE, cell / Board.SIDE)
		if not board.inside(plot) or not board.can_build(plot): continue
		var point := board.point(plot)
		var nearby_wood := 0
		for tree_cell in trees:
			if board.point(tree_cell).distance_to(point) <= 24.0: nearby_wood += 1
		if nearby_wood < 8: continue
		var open_plots := 0
		for y in range(plot.y - 4, plot.y + 5):
			for x in range(plot.x - 4, plot.x + 5):
				var nearby := Vector2i(x, y)
				if board.inside(nearby) and board.can_build(nearby): open_plots += 1
		if open_plots < 20: continue
		if board.route(board.point(Vector2i(64, 64)), point).is_empty() and not board.layout.spawn_points.is_empty(): continue
		candidates.append(plot)
	if candidates.is_empty() and not board.layout.spawn_points.is_empty():
		var spawn: Array = board.layout.spawn_points[0].world
		return board.cell_at(Vector3(float(spawn[0]), 0, float(spawn[1])))
	return candidates[rng.randi_range(0, candidates.size() - 1)] if not candidates.is_empty() else Vector2i(64, 64)

func _spawn_survivor(start_cell: Vector2i) -> void:
	hero = SurvivorScene.instantiate()
	hero.name = "Survivor"
	hero.position = board.point(start_cell)
	hero.navigation = board
	add_child(hero)
	camera_focus = hero.position
	director = Director.new(self)
	defense = DefenseCombat.new(self)
	worker = Worker.new(self)
	build_access = BuildAccess.new(self)
	vision = Vision.new(self)
	scenery = Scenery.new(self)
	dino_ai = DinosaurAI.new(self)
	dinosaur_signs = DinosaurSigns.new(self)
	adventure = Expedition.new(self)
	outfitting = preload("res://scripts/outfitting.gd").new(self)
	robots = preload("res://scripts/repair_robots.gd").new(self)
	ghost = mesh_box(Vector3(1.96, 0.06, 1.96), Color(0.45, 0.8, 0.58, 0.55))
	ghost.visible = false
	destination = movement_marker()
	destination.visible = false
	extraction_marker = ring(2.7, Color("c9b575"))
	extraction_marker.position = extraction + Vector3(0, 0.08, 0)
	extraction_feedback = ExtractionFeedback.new(self)
	airlift_visual = preload("res://scripts/airlift_visual.gd").new(self)
	sound = Sound.new()
	sound.world = self
	add_child(sound)
	weather = Weather.new(self)
	coop = Coop.new()
	coop.name = "Coop"
	add_child(coop)
	hud = HUD.new()
	hud.world = self
	add_child(hud)
	narrative = SurvivorNarrative.new(self)
	var defense_feedback := DefenseFeedback.new()
	defense_feedback.world = self
	hud.root.add_child(defense_feedback)
	encounter = EncounterPresentation.new()
	encounter.world = self
	hud.root.add_child(encounter)
	interaction_targets = preload("res://scripts/interaction_targets.gd").new(self)
	pointer_feedback = PointerFeedback.new()
	pointer_feedback.world = self
	hud.root.add_child(pointer_feedback)
	if demo_mode:
		prepare_demo()
		started = true
	else: paused = true
	if not SaveStore.pending.is_empty():
		var data: Dictionary = SaveStore.pending
		SaveStore.pending = {}
		SaveStore.apply(self, data)
		save_status = SaveStore.pending_message
		hud.toast(save_status + "；已暂停，准备好后继续。")
	preferences.apply(self, persistence_enabled)
	update_camera(0)
	vision.update()
	hud.refresh(0)
	if not MapCatalog.pending_start.is_empty():
		var pending := MapCatalog.pending_start
		MapCatalog.pending_start = {}
		call_deferred("_start_pending_session", pending)
	if not capture_path.is_empty() and "--audio-panel" in OS.get_cmdline_user_args():
		hud.preferences_panel.open()
		hud.preferences_panel.tabs.current_tab = 3

func make_environment() -> void:
	environment = Environment.new()
	# A real sky gradient keeps the distant canopy from reading as a flat grey
	# card.  The material is kept on the world so weather can tint it without
	# touching gameplay state or the imported island scene.
	var sky := Sky.new()
	sky_material = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("39545e")
	sky_material.sky_horizon_color = Color("9aada2")
	sky_material.ground_bottom_color = Color("1d2a24")
	sky_material.ground_horizon_color = Color("6c8078")
	sky.sky_material = sky_material
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("9bc3cb")
	environment.ambient_light_energy = 0.40
	# Contact occlusion gives the procedural terrain and imported assets a more
	# convincing sense of weight, especially at the close zoom levels.
	# SSAO is available only under Forward+; GL Compatibility uses the explicit
	# building contact shadows created by Scenery instead.
	environment.ssao_enabled = RenderingServer.get_current_rendering_method() == "forward_plus"
	environment.ssao_radius = 2.2
	environment.ssao_intensity = 1.35
	environment.ssao_power = 1.15
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# A small contrast lift separates worn canvas, timber and foliage under the
	# compatibility renderer, where SSAO is unavailable.
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.06
	environment.adjustment_saturation = 1.04
	environment.fog_enabled = true
	environment.fog_light_color = Color("819794")
	environment.fog_density = 0.0014
	environment.fog_sky_affect = 0.22
	environment.fog_height = 2.5
	environment.fog_height_density = 0.018
	var env := WorldEnvironment.new()
	env.environment = environment
	add_child(env)
	sun = DirectionalLight3D.new()
	# Cast shadows across the default diagonal view, leaving paths readable.
	sun.rotation_degrees = Vector3(-36, -49, 0)
	sun.light_color = Color("ffdfac")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 115
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_bias = 0.25
	sun.shadow_normal_bias = 0.65
	add_child(sun)
	# Cool fill light keeps camera-facing sides readable while the warm key light
	# continues to provide directional shadows and contact.
	var fill := DirectionalLight3D.new()
	fill.name = "JungleFillLight"
	fill.rotation_degrees = Vector3(-24, 116, 0)
	fill.light_color = Color("80bfd3")
	fill.light_energy = 0.19
	fill.shadow_enabled = false
	add_child(fill)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 36.0
	camera.near = 0.2
	camera.size = camera_size
	camera.far = 650
	add_child(camera)
	camera.current = true
	camera_rig = CameraRig.new(self)

func material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.93
	if color.a < 1: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func mesh_box(dimensions: Vector3, color: Color, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = dimensions
	m.mesh = box
	m.material_override = material(color)
	m.position = pos
	add_child(m)
	return m

func movement_marker() -> MeshInstance3D:
	var marker := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.2, 2.2)
	marker.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/movement_marker.gdshader")
	mat.render_priority = 1
	marker.material_override = mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	return marker

func ring(radius: float, color: Color) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius
	torus.outer_radius = radius + 0.08
	torus.rings = 40
	torus.ring_segments = 6
	n.mesh = torus
	n.material_override = material(color)
	add_child(n)
	return n

func make_terrain() -> void:
	var before := get_children()
	mesh_box(Vector3(100, 1, 100), Color("354e35"), Vector3(0, -0.56, 0))
	# Geometry is an original blockout, not yet a reconstruction of war3map.w3e.
	var palettes := [Color("465c39"), Color("475d3a"), Color("495f3d"), Color("445b38"), Color("4b613e")]
	var terrain_root := Node3D.new()
	terrain_root.name = "Forest"
	add_child(terrain_root)
	var cells_by_color: Array = [[], [], [], [], []]
	for x in range(Board.SIDE):
		for y in range(Board.SIDE):
			var cell := Vector2i(x, y)
			var p: Vector3 = board.point(cell)
			var index := rng.randi_range(0, 4)
			cells_by_color[index].append(p)
			var river := p.x > 29.0 + sin(p.z * 0.09) * 3 and p.x < 35.0 + sin(p.z * 0.09) * 3
			if river:
				board.block_terrain(cell)
				var water_marker := Marker3D.new()
				water_marker.position = p
				water_marker.set_meta("navigation_blocker", true)
				terrain_root.add_child(water_marker)
				continue
			var radius := Vector2(p.x, p.z).length()
			var clearing := radius < 8.0 or absf(p.x - sin(p.z * 0.08) * 3) < 3.4 or absf(p.z - 5) < 2.6
			var landing := p.distance_to(extraction) < 5
			if clearing or landing: continue
			if rng.randf() < (0.58 if radius < 19 else 0.27):
				var tree := TreeScene.instantiate()
				tree.position = p
				tree.rotation.y = rng.randf() * TAU
				var size_factor := rng.randf_range(0.82, 1.3)
				tree.scale = Vector3.ONE * size_factor
				terrain_root.add_child(tree)
				tree.set_meta("harvest_tree", true)
				trees[cell] = {"node": tree, "wood": 20}
				board.block_terrain(cell)
			elif radius > 20 and rng.randf() < 0.08:
				var rock := RockScene.instantiate()
				rock.position = p
				rock.scale = Vector3.ONE * rng.randf_range(0.8, 1.9)
				terrain_root.add_child(rock)
				rock.set_meta("navigation_blocker", true)
				board.block_terrain(cell)
	for i in range(5):
		var ground := MultiMeshInstance3D.new()
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		var tile := PlaneMesh.new()
		tile.size = Vector2(2.01, 2.01)
		tile.material = material(palettes[i])
		multi.mesh = tile
		multi.instance_count = cells_by_color[i].size()
		for j in range(cells_by_color[i].size()): multi.set_instance_transform(j, Transform3D(Basis.IDENTITY, cells_by_color[i][j]))
		ground.multimesh = multi
		add_child(ground)
	# A broad winding footpath joins the camp and the landing zone.
	for z in range(-42, 44, 2):
		var p := Vector3(sin(z * 0.08) * 3, 0.015, z)
		mesh_box(Vector3(3.8, 0.035, 2.1), Color("676346"), p)
		mesh_box(Vector3(5.4, 0.03, 2.05), Color("497d79"), Vector3(32 + sin(z * 0.09) * 3, 0.04, z))
	for p in [Vector3(-5, 0, 3), Vector3(13, 0, -17), Vector3(-15, 0, 21)]:
		var cell: Vector2i = board.cell_at(p)
		clear_tree(cell)
		var f := FossilScene.instantiate()
		f.position = board.point(cell)
		fossils.append(f.position)
		f.set_meta("fossil", true)
		board.block_terrain(cell)
		add_child(f)
	for i in range(16):
		var mountain := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0
		cone.bottom_radius = rng.randf_range(4, 8)
		cone.height = rng.randf_range(7, 15)
		cone.radial_segments = 5
		mountain.mesh = cone
		mountain.material_override = material(Color("717f69"))
		mountain.position = Vector3(-46 + i * 6, cone.height / 2 - 1, -49)
		add_child(mountain)
	var island := Node3D.new()
	island.name = "Island"
	add_child(island)
	for child in get_children():
		if child != island and child not in before: child.reparent(island)

func register_terrain() -> void:
	# The opening lake replaces part of the base ground. Remove submerged
	# resource clusters before registering them with navigation or forest batches.
	var tree_root: Node = $Island.get_node_or_null("IslandTrees")
	if not tree_root: tree_root = $Island.get_node_or_null("TreesFromMap")
	if tree_root:
		for cluster in tree_root.get_children():
			if not cluster.has_meta("harvest_tree"): continue
			var submerged := false
			for part in cluster.get_children():
				if part is Node3D and board.layout.submerged_at(part.global_position.x,part.global_position.z): submerged = true
			if submerged: cluster.free()
	for n in $Island.find_children("*", "Node3D", true, false):
		var cell: Vector2i = board.cell_at(n.global_position)
		if n.has_meta("harvest_tree"):
			trees[cell] = {"node": n, "wood": int(n.get_meta("wood_stock", 20))}
			board.block_terrain(cell)
		if n.has_meta("navigation_blocker"): board.block_terrain(cell)
		if n.has_meta("fossil"):
			# Legacy preview deposits are replaced by player-built excavation fields.
			n.hide()

func make_gold_markers() -> void:
	for zone in board.layout.gold_zones:
		var coords: Array = zone.world
		var marker := FossilScene.instantiate()
		marker.name = "Deposit_" + str(zone.id)
		marker.position = board.point(board.cell_at(Vector3(float(coords[0]), 0, float(coords[1]))))
		marker.scale = Vector3.ONE * 0.72
		$Island.add_child(marker)

func configure_island_map() -> void:
	# Historical maps keep their original grouped trees and exact stone layout.
	var scene_path := str(MapCatalog.definition(map_id).get("scene", ""))
	if not scene_path.is_empty():
		var restored: Node3D = load(scene_path).instantiate()
		$Island.free()
		restored.name = "Island"
		add_child(restored)
		return
	# Keep the authored island materials while regenerating placements from data.
	var root: Node3D = $Island.get_node_or_null("IslandTrees")
	if not root: root = $Island.get_node_or_null("TreesFromMap")
	if not root: return
	for child in root.get_children(): child.free()
	var snow_tree_scene := preload("res://scenes/models/snow_tree.tscn")
	for index in range(board.layout.placements.size()):
		var entry: Array = board.layout.placements[index]
		var kind := str(entry[0])
		var item: Node3D = RockScene.instantiate() if kind == "rock" else (snow_tree_scene.instantiate() if kind == "snow_tree" else TreeScene.instantiate())
		item.name = "%s_%d" % [kind, index]
		item.position = Vector3(float(entry[1]), 0, float(entry[2]))
		item.rotation.y = float(entry[3])
		item.scale = Vector3(float(entry[4]), 1.0, float(entry[5]))
		if kind == "broadleaf" or kind == "snow_tree":
			item.set_meta("harvest_tree", true)
			if entry.size() > 6: item.set_meta("wood_stock", int(entry[6]))
		else: item.set_meta("navigation_blocker", true)
		root.add_child(item)

func bake_terrain() -> void:
	var island: Node3D = $Island
	assign_scene_owner(island, island)
	var scene := PackedScene.new()
	var error := scene.pack(island)
	if error == OK: error = ResourceSaver.save(scene, "res://scenes/island.tscn")
	print("BAKE MAP result=", error)

func assign_scene_owner(node: Node, scene_root: Node) -> void:
	for child in node.get_children():
		if child.is_queued_for_deletion():
			child.free()
			continue
		if String(child.name).begins_with("@"):
			child.name = ("Tree" if child.has_meta("harvest_tree") else "Part") + "_%d" % child.get_index()
		child.owner = scene_root
		# Preserve ownership inside packed model instances, so the editor can link them.
		if child.scene_file_path.is_empty(): assign_scene_owner(child, scene_root)

func clear_tree(cell: Vector2i) -> void:
	if trees.has(cell):
		if scenery and scenery.forest: scenery.forest.remove_cell(cell)
		trees[cell].node.queue_free()
		trees.erase(cell)
		board.release_terrain(cell)
		if scenery: scenery.refresh_buildable_cell(cell)

func update_camera(dt: float) -> void:
	camera_rig.update(dt)
	if scenery: scenery.update_view(dt)

func ground_at(screen: Vector2) -> Vector3:
	var ray := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	var query := PhysicsRayQueryParameters3D.create(ray, ray + direction * 600, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	# A ray exactly on a shared triangle edge can miss both faces at wide zoom
	# because of floating point precision. Retry a subpixel neighborhood using
	# the same terrain collider; a real off-island miss must remain a miss.
	if hit.is_empty():
		for offset in [Vector2(0.01, 0), Vector2(-0.01, 0), Vector2(0, 0.01), Vector2(0, -0.01)]:
			query.from = camera.project_ray_origin(screen + offset)
			query.to = query.from + camera.project_ray_normal(screen + offset) * 600
			hit = get_world_3d().direct_space_state.intersect_ray(query)
			if not hit.is_empty(): break
	return hit.position if not hit.is_empty() else Vector3(10000, 0, 10000)

func _process(dt: float) -> void:
	if weather: weather.update()
	update_camera(dt)
	hover_cell = board.cell_at(ground_at(get_viewport().get_mouse_position()))
	update_build_preview()
	hud.refresh(dt)
	if narrative: narrative.update(dt)
	pointer_feedback.refresh(dt)
	extraction_feedback.update()
	airlift_visual.update(dt)
	frame_count += 1
	if frame_count == 30 and not capture_path.is_empty(): capture.call_deferred()

func update_build_preview() -> void:
	# Keep the world preview alive while the cursor is over a UI panel; the
	# panel consumes the click itself, and synthetic/native input can lag the
	# OS cursor position by one frame.
	ghost.visible = not build_mode.is_empty() and not paused
	if ghost.visible:
		ghost.position = board.point(hover_cell) + Vector3(0, 0.08, 0)
		var error := placement_error(hover_cell)
		ghost.material_override.albedo_color = Color(0.43, 0.9, 0.58, 0.6) if error.is_empty() else Color(0.9, 0.32, 0.23, 0.6)
		if error.is_empty() and not placement_warning(hover_cell).is_empty():
			ghost.material_override.albedo_color = Color(0.95, 0.68, 0.23, 0.65)
	var show_barrier := ghost.visible and build_mode in ["shelter", "gate"] and board.inside(hover_cell)
	if show_barrier:
		if barrier_preview_kind != build_mode:
			if is_instance_valid(barrier_preview): barrier_preview.free()
			barrier_preview = load(model_scene_path(build_mode)).instantiate()
			barrier_preview_kind = build_mode
			add_child(barrier_preview)
			for part in barrier_preview.find_children("*", "MeshInstance3D", true, false):
				var preview_mat := StandardMaterial3D.new()
				preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				part.material_override = preview_mat
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		barrier_preview.position = board.point(hover_cell)
		barrier_preview.rotation.y = build_rotation
		for part in barrier_preview.find_children("*", "MeshInstance3D", true, false):
			part.material_override.albedo_color = ghost.material_override.albedo_color
	if is_instance_valid(barrier_preview): barrier_preview.visible = show_barrier

func _physics_process(dt: float) -> void:
	if coop.active and (not coop.hosting or coop.room_paused()): return
	if paused: return
	if session.phase in ["won", "lost"]:
		if hero.health <= 0 and hero.death_clock > 0:
			hero.advance(dt)
			hero.death_clock -= dt
		return
	session.tick(dt)
	if session.survival_damage > 0.0:
		if Features.peripheral_enabled: hero.health = maxf(0.0, hero.health - session.survival_damage)
		session.survival_damage = 0.0
	scenery.clock += dt
	crowd.rebuild(survivors() + dinosaurs)
	hero.navigation = board
	advance_survivor(dt)
	vision.tick(dt)
	if hero.health > 0:
		update_order(dt)
		worker.update(dt)
	outfitting.tick_actor(dt)
	outfitting.update(dt)
	robots.update(dt)
	if coop.active: coop.tick_partner(dt)
	# Exploration, hunger, fatigue and cooking remain readable in old saves but
	# are dormant while the core dinosaur/building loop is being polished.
	if Features.peripheral_enabled:
		if order == "idle" and near_completed_tent(): session.rest(dt)
		adventure.update(dt)
	if paused: return
	update_buildings(dt)
	update_dinosaurs(dt)
	if dinosaur_signs: dinosaur_signs.update(dt)
	update_effects(dt)
	update_lighting()
	director.update()
	if hero.health < hero.max_health * 0.3 and not low_health_warned:
		low_health_warned = true
		hud.toast("生命危急！撤回帐篷，按 %s 花费黄金治疗。" % preferences.key_name("heal"))
		sound.play_ui("warning")
	if hero.health > hero.max_health * 0.5: low_health_warned = false
	var outage: bool = session.supply() < session.demand()
	if outage and not outage_warned:
		if session.power_outage() > 0.0 and session.has_completed("generator"): hud.toast("雷击跳闸，约 %d 秒后电网自动重启。" % ceili(session.power_outage()))
		else: hud.toast("营地断电：防御与研究停止，请修复或补建发电站。")
		sound.play_ui("warning")
	outage_warned = outage
	if (coop.all_down() if coop.active else hero.health <= 0):
		session.phase = "lost"
		hud.toast("幸存者阵亡。调整基地选址与防线，再试一次。")
	if session.phase == "evacuate":
		if (coop.all_inside() if coop.active else extraction_feedback.inside()):
			if session.mode == "classic": session.phase = "won"
			else:
				session.boarding_progress += dt
				if session.boarding_progress >= Catalog.BOARDING_SECONDS: session.phase = "won"
		else: session.boarding_progress = maxf(0, session.boarding_progress - dt * 0.5)
	if persistence_enabled and not airlift_practice and started and session.phase in ["playing", "evacuate"]:
		autosave_clock += dt
		if autosave_clock >= 120:
			autosave_clock = 0
			save_game(true)

func _input(event: InputEvent) -> void:
	if hud and hud.preferences_panel and hud.preferences_panel.handle(event): get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if coop.ui and coop.ui.panel.visible: return
	if hud.confirmation.visible or hud.preferences_panel.panel.visible: return
	if hud.outfit_panel.panel.visible:
		if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or preferences.matches(event, "journal")): hud.outfit_panel.close()
		return
	if hud.kill_stats.panel.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE: hud.kill_stats.close()
		return
	if hud.guide_panel.panel.visible:
		if event is InputEventKey and event.pressed and (event.keycode == KEY_ESCAPE or preferences.matches(event, "guide")): hud.guide_panel.close()
		return
	if preferences.matches(event, "settings"):
		hud.preferences_panel.open()
		return
	if preferences.matches(event, "guide"):
		hud.guide_panel.open()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if preferences.matches(event, "save"):
			save_game()
			return
		if preferences.matches(event, "load"):
			hud.request_load()
			return
	if hud.expedition_panel.panel.visible:
		if event is InputEventKey and event.pressed and (event.keycode == KEY_ESCAPE or preferences.matches(event, "journal")): hud.expedition_panel.close()
		return
	if hud.load_panel.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE: hud.close_load()
		return
	if hud.tech_panel.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE: hud.close_tech()
		return
	if not paused and started and session.phase in ["playing", "evacuate"] and camera_rig.handle(event): return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if defense.marking: defense.marking = false
			elif not build_mode.is_empty(): build_mode = ""
			else: toggle_pause()
			return
		if not Features.peripheral_enabled and preferences.matches(event, "journal") and started:
			hud.outfit_panel.open()
			return
		if Features.peripheral_enabled and preferences.matches(event, "journal") and started:
			hud.expedition_panel.open()
			return
		if paused or session.phase in ["won", "lost"]: return
		if build_mode in ["shelter", "gate"] and preferences.matches(event, "upgrade"):
			rotate_building_preview()
			return
		for i in range(Catalog.ORDER.size()):
			if preferences.matches(event, "build_%d" % i): select_build(Catalog.ORDER[i])
		if preferences.matches(event, "upgrade"): research()
		if preferences.matches(event, "tech"): hud.open_tech()
		if preferences.matches(event, "heal"): heal()
		if preferences.matches(event, "kit"): use_medkit()
		if preferences.matches(event, "stop"): stop_order()
	if not event is InputEventMouseButton or not event.pressed: return
	if paused or session.phase in ["won", "lost"]: return
	var p := ground_at(event.position)
	if defense.marking:
		if event.button_index == MOUSE_BUTTON_LEFT: defense.mark_at(p)
		elif event.button_index == MOUSE_BUTTON_RIGHT: defense.marking = false
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if not build_mode.is_empty(): place_building(board.cell_at(p),false,event.shift_pressed)
		else:
			# Resolve the same visible object used by hover feedback.
			command(action_point(event.position, p), false)
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if not build_mode.is_empty():
			build_mode = ""
			return
		# Right-clicking a damaged, completed building is the explicit repair
		# gesture.  Keep ordinary right-click movement everywhere else.
		var target := action_point(event.position, p)
		var building := building_at(board.cell_at(target))
		if not building.is_empty() and building.remaining <= 0 and building.hp < Catalog.max_health(building):
			selected_id = building.id
			repair_selected()
			if pointer_feedback: pointer_feedback.confirm({"kind":"repair", "position":board.point(building.cell), "id":building.id})
			return
		command(p, true)

func action_point(screen: Vector2, ground: Vector3) -> Vector3:
	return interaction_targets.action_point(screen, ground)

func select_build(kind: String) -> void:
	if paused or session.phase != "playing": return
	defense.marking = false
	build_mode = kind
	build_rotation = 0.0
	hud.notification_time = 0

func rotate_building_preview() -> void:
	if paused or not started or session.phase != "playing" or build_mode not in ["shelter", "gate"]: return
	build_rotation = fposmod(build_rotation + PI * 0.5, TAU)
	update_build_preview()
	hud.notification_time = 0

func placement_error(cell: Vector2i) -> String:
	return ConstructionRules.placement_error(self, cell, build_mode)

func placement_warning(cell: Vector2i) -> String:
	return ConstructionRules.placement_warning(self, cell, build_mode)

func place_building(cell: Vector2i, accepted_risk: bool = false, continuous: bool = false) -> void:
	if paused or not started: return
	# The caller passes the event's modifier state. Avoid consulting global
	# physical-key state here: it can remain stale across unrelated input and
	# accidentally keep a one-shot placement mode active.
	var keep_building := continuous
	if coop.active and hero.health <= 0: return
	var error := placement_error(cell)
	if not error.is_empty():
		hud.toast(error)
		sound.play_ui("warning")
		if pointer_feedback: pointer_feedback.confirm({"kind": "blocked", "position": board.point(cell)}, false)
		return
	var warning := placement_warning(cell)
	if not warning.is_empty() and not accepted_risk:
		# Native regression fixtures have no modal consumer. Preserve the same
		# topology check but acknowledge the risk directly in headless runs so a
		# barrier can still be exercised end to end.
		if DisplayServer.get_name() == "headless":
			accepted_risk = true
		else:
			var kind := build_mode
			var facing := build_rotation
			hud.confirm_discard(warning + "。\n建议换个位置或预留电门。仍要在此建造%s吗？\n确认前不扣资源；建成后也可拆除。" % Catalog.BUILDINGS[kind].name, func():
				paused = hud.confirmation_was_paused
				build_mode = kind
				build_rotation = facing
				place_building(cell,true,keep_building))
			return
	if coop.route("place",[build_mode,cell,build_rotation,accepted_risk]):
		if pointer_feedback: pointer_feedback.confirm({"kind":"build","position":board.point(cell)})
		if not keep_building: build_mode=""
		return
	var b: Dictionary = session.build(build_mode, cell, build_rotation)
	if b.is_empty(): return
	if b.kind == "fossil" and not board.layout.free_fossil_placement and not board.layout.gold_zones.is_empty():
		b.deposit_id = str(board.layout.gold_zone_at(board.point(cell)).id)
	b.remaining = Regions.construction_remaining(b.kind, board.point(cell), b.remaining)
	board.block_building(cell, b.id)
	create_building_visual(b)
	selected_id = b.id
	worker.assign("build", board.point(cell), b.id)
	if pointer_feedback: pointer_feedback.confirm({"kind": "build", "position": board.point(cell)})
	sound.play_ui("click")
	hud.toast("开始建造：" + Catalog.BUILDINGS[build_mode].name)
	events.emit("building_created", {"building": b.duplicate(true), "actor_id": survivor_id(hero)})
	if not keep_building: build_mode = ""

func create_building_visual(b: Dictionary) -> void:
	if not model_cache.has(b.kind): model_cache[b.kind] = load(model_scene_path(b.kind))
	var n: Node3D = model_cache[b.kind].instantiate()
	n.position = board.point(b.cell)
	n.rotation.y = float(b.get("rotation", 0.0)) if b.kind in ["shelter", "gate"] else 0.0
	add_child(n)
	if vision: vision.shade(n)
	scenery.prepare_building(n, b.kind)
	scenery.update_building(n, b)
	visuals[b.id] = n
	if scenery: scenery.refresh_buildable_cell(b.cell)

func model_scene_path(kind: String) -> String:
	var family := "lab" if kind == "laboratory" else kind
	if cinematic_art_enabled and family in ["generator", "lab", "gate", "shelter"]:
		return "res://scenes/models/cinematic_%s.tscn" % family
	return "res://scenes/models/%s.tscn" % family

func building_at(cell: Vector2i) -> Dictionary:
	for b in session.buildings:
		if b.cell == cell and b.hp > 0: return b
	return {}

func selected_building() -> Dictionary:
	for b in session.buildings:
		if b.id == selected_id and b.hp > 0: return b
	return {}

func demolish_building(id: int) -> void:
	if coop.route("demolish",[id]): return
	if not started or paused or hero.health <= 0: return
	var b: Dictionary = session.building(id)
	var refund: Dictionary = session.demolish(id)
	if refund.is_empty(): return
	if board.structures.get(b.cell, -1) == id: board.remove_building(b.cell)
	if scenery: scenery.refresh_buildable_cell(b.cell)
	if visuals.has(id):
		visuals[id].hide()
		visuals[id].queue_free()
		visuals.erase(id)
	var returning: bool = order == "return" and worker.target_id == id
	var using_target: bool = worker.target_id == id and order in ["build", "repair", "heal"]
	var mining_target: bool = order == "gold" and board.cell_at(worker.resource_target) == b.cell
	if using_target or mining_target or returning:
		stop_order()
		worker.target_id = -1
		if worker.cargo > 0: worker.begin_return()
	if selected_id == id: selected_id = -1
	build_mode = ""
	weather.update_roofs()
	vision.update()
	sound.play_at("hammer", board.point(b.cell), -4)
	work_impact(board.point(b.cell), Color("bfa47a"))
	hud.toast("已拆除%s，返还 %d 木材 / %d 黄金。" % [Catalog.BUILDINGS[b.kind].name, refund.wood, refund.gold])
	events.emit("building_demolished", {"building_id": id, "kind": b.kind, "refund": refund.duplicate(true), "actor_id": survivor_id(hero)})
	hud.refresh(0)

func go_to_extraction() -> void:
	if paused or not extraction_feedback.available(): return
	Airlift.reveal(self)
	if Airlift.resolved(session):
		extraction_feedback.preview_route()
		if extraction_feedback.route_preview.is_empty() and not extraction_feedback.inside():
			hud.toast("撤离路线中断 · 先打开电门或拆除堵路的建筑")
			return
		camera_rig.center(true)
	build_mode = ""
	command(extraction, Airlift.resolved(session))

func context_at(p: Vector3) -> Dictionary:
	# Cursor and commands resolve the same target, without revealing hidden objects.
	var cell := board.cell_at(p)
	if not board.inside(cell): return {"kind": "blocked", "position": p}
	for d in dinosaurs:
		if d.health > 0 and d.visible and d.position.distance_to(p) < 1.8:
			return {"kind": "attack", "position": d.position, "id": d.get_instance_id()}
	var field_site: String = outfitting.at_point(p)
	if not field_site.is_empty(): return {"kind":"field_site", "position":board.point(outfitting.data().sites[field_site].cell), "site":field_site}
	var site: String = adventure.at_point(p) if Features.peripheral_enabled else ""
	if not site.is_empty(): return {"kind": "inspect", "position": board.point(adventure.data().sites[site].cell), "site": site}
	var b := building_at(cell)
	var target := board.point(cell)
	if not b.is_empty():
		if b.remaining > 0 and not b.get("upgrading", false): return {"kind": "build", "position": target, "id": b.id}
		if b.remaining <= 0:
			# Damaged buildings remain selectable. Repair is an explicit right-click
			# action so a left-click can still expose upgrade controls.
			if b.hp < Catalog.max_health(b): return {"kind": "repair", "position": target, "id": b.id, "repairable": true}
			if b.kind == "gate": return {"kind": "gate", "position": target, "id": b.id}
			if b.kind == "fossil":
				if b.has("deposit_id") and int(session.deposit_reserves.get(str(b.deposit_id), 0)) <= 0: return {"kind": "select", "position": target, "id": b.id}
				return {"kind": "gold", "position": target, "id": b.id}
			if b.kind == "tent" and worker.cargo > 0: return {"kind": "return", "position": target, "id": b.id}
		return {"kind": "select", "position": target, "id": b.id}
	if trees.has(cell) and vision.explored.has(cell): return {"kind": "wood", "position": target}
	return {"kind": "move", "position": target}

func command(p: Vector3, move_only: bool = false) -> void:
	if coop.active and hero.health <= 0: return
	# Resolve visibility from the actor's current position before interpreting a
	# click.  This keeps direct/controller commands consistent after a scene
	# restore or a camera/actor reposition that happened between vision ticks.
	vision.update()
	if coop.route("command",[p, move_only]):
		if pointer_feedback: pointer_feedback.confirm({"kind": "move", "position": p})
		return
	var target := {"kind": "move", "position": p} if move_only else context_at(p)
	var kind: String = target.kind
	selected_id = int(target.get("id", -1)) if target.has("id") else -1
	if kind == "repair" and target.get("repairable", false):
		# Left click selects the damaged building; repair is a right-click action.
		if pointer_feedback: pointer_feedback.confirm({"kind":"select", "position":target.position, "id":selected_id})
		return
	if kind == "select":
		if pointer_feedback: pointer_feedback.confirm(target)
		return
	if kind == "blocked":
		if pointer_feedback: pointer_feedback.confirm(target, false)
		return
	if kind == "field_site":
		outfit_action("explore", -1, target.site)
		return
	if kind == "inspect":
		hud.expedition_panel.open(target.site)
		return
	if kind == "gate":
		toggle_gate(session.building(target.id))
		if pointer_feedback: pointer_feedback.confirm(target)
		return
	adventure.cancel_job()
	outfitting.cancel()
	leave_shelter(hero)
	worker.recovery = 0
	destination.visible = false
	order_target = target.position
	match kind:
		"build", "repair": worker.assign(kind, target.position, target.id)
		"wood", "gold": worker.assign(kind, target.position)
		"return":
			worker.resource_kind = ""
			worker.begin_return()
		_:
			order = kind
			if kind == "attack": hero.target_id = target.id
			hero.route = board.route(hero.position, order_target, true) if kind == "attack" else worker.work_route("move", order_target)
			hero_route_revision = board.revision
			if hero.route.is_empty() and hero.position.distance_to(order_target) > 3:
				hud.toast("无法到达目标。清理树木或更换路线。")
				order = "idle"
			else:
				destination.position = (hero.route[-1] if not hero.route.is_empty() else order_target) + Vector3.UP * 0.12
				var direction := destination.position - hero.position
				destination.rotation.y = atan2(direction.x, direction.z)
				destination.visible = kind == "move"
	if pointer_feedback: pointer_feedback.confirm(target, order != "idle")

func order_description() -> String:
	return {"field": outfitting.brief(), "idle": "等待命令", "move": "正在移动", "wood": "正在采集木材", "gold": "正在挖掘化石", "attack": "正在攻击恐龙", "build": "正在施工（左键工地可继续）", "repair": "正在修理", "return": "正在返送资源", "waiting_dropoff": "等待可用帐篷", "heal": "返回帐篷治疗（每秒 1 金，%s / %s）" % [preferences.key_name("heal"), preferences.key_name("stop")], "expedition": "前往设施调查（%s 可中断）" % preferences.key_name("stop")}.get(order, "等待命令")

func update_order(dt: float) -> void:
	var route_changed := false
	if hero_route_revision != board.revision and order not in ["idle", "waiting_dropoff"]:
		hero.route = worker.work_route(order, order_target)
		hero_route_revision = board.revision
		route_changed = true
	if order == "move" and hero.route.is_empty():
		if hero.movement_blocked:
			hero.route = worker.work_route("move",order_target)
			if not hero.route.is_empty() and hero.segment_open(hero.position,hero.route[0]): return
			hero.route.clear()
			hud.toast("通路受阻，移动已停止；可开门、拆除建筑或另选路线。")
		elif route_changed and hero.position.distance_to(order_target) > 3:
			hud.toast("路线已被阻断；可开门、拆除建筑或另选路线。")
		order = "idle"
		destination.visible = false
	if order == "attack":
		var target = instance_from_id(hero.target_id)
		if not is_instance_valid(target) or target.health <= 0 or not target.visible:
			stop_order()
			return
		order_target = target.position
		if hero.position.distance_to(order_target) > 9:
			if hero.path_cooldown <= 0:
				hero.route = board.route(hero.position, order_target, true)
				hero.path_cooldown = 0.7
		else:
			hero.route.clear()
			if hero.attack_cooldown <= 0:
				target.health -= session.survivor_damage() * outfitting.damage_multiplier(hero)
				dino_ai.provoke(target, "hero", survivor_id(hero), hero.position)
				dino_ai.emit_noise(hero.position, 22.0, "hero", survivor_id(hero))
				hero.attack_cooldown = 0.7
				hero.swing = 1
				hero.visual.face(target.position - hero.position, 1)
				hero.play_animation("attack", 0)
				sound.play_at("shot", hero.position)
				var hit_point: Vector3 = target.position + Vector3.UP * target.scale.y * 1.25
				var shoulder := hero.position + Vector3.UP * 1.5
				tracer(shoulder.move_toward(hit_point, minf(0.72, shoulder.distance_to(hit_point) * 0.4)), hit_point, Color("e6cd8e") if outfitting.actor().rifle == 0 else Color("fff0bc"))

func update_buildings(dt: float) -> void:
	refresh_shelters()
	for b in session.buildings:
		if b.hp <= 0:
			if visuals.has(b.id):
				sound.play_at("collapse", board.point(b.cell))
				dino_ai.emit_noise(board.point(b.cell), 11.0)
				visuals[b.id].queue_free()
				visuals.erase(b.id)
				board.remove_building(b.cell)
				if scenery: scenery.refresh_buildable_cell(b.cell)
				hud.toast(Catalog.BUILDINGS[b.kind].name + "被摧毁了！")
			continue
		var n: Node3D = visuals[b.id]
		scenery.update_building(n, b)
		if b.remaining > 0: continue
		if b.kind == "gate":
			update_gate(b, dt)
			if b.get("open", false): continue
		if b.kind not in ["tower", "shelter", "gate"] or session.supply() < session.demand(): continue
		b.cooldown -= dt
		var nearest: Node3D = defense.choose(b, n.position)
		if nearest:
			var direction := nearest.position - n.position
			if b.kind == "tower": n.get_node("Model/Gun").rotation.y = atan2(direction.x, direction.z)
			if b.cooldown <= 0:
				b.cooldown = Catalog.attack_interval(b)
				sound.play_at("bow" if b.kind == "tower" else "electric", n.position)
				var multiplier := session.defense_multiplier() * (1.5 if Regions.at(n.position) == "mountain" else 1.0)
				nearest.health -= DefenseCombat.hit_damage(b, str(nearest.get_meta("species", "raptor")), multiplier)
				if b.kind == "shelter": DefenseCombat.apply_slow(nearest)
				dino_ai.provoke(nearest, "building", b.id, n.position)
				dino_ai.emit_noise(n.position, 14.0 if b.kind == "tower" else 8.0, "building", b.id)
				var hit_point: Vector3 = nearest.position + Vector3.UP * nearest.scale.y * 1.25
				if b.kind == "tower":
					var shot_origin: Vector3 = scenery.TowerVisuals.fire(n, scenery.clock)
					coop.effect("tower",[b.id])
					tracer(shot_origin, hit_point, ShotEffect.BOLT)
				else:
					var post_x := 0.78 if n.to_local(hit_point).x >= 0 else -0.78
					tracer(n.to_global(Vector3(post_x, 1.18, 0.02)), hit_point, ShotEffect.ELECTRIC)

func spawn_dinosaur(at: Vector3 = Vector3(10000, 0, 0), species: String = "raptor", avoid_units: bool = false) -> Node3D:
	var p := at
	# Explicit placements retain exact save/replication coordinates. Live spawners
	# reject occupied footprints instead of creating a new stack to correct later.
	if p.x > 1000 or avoid_units: crowd.rebuild(survivors() + dinosaurs)
	if p.x > 1000:
		var found := false
		for attempt in range(50):
			p = board.point(Vector2i(rng.randi_range(2, Board.SIDE - 3), rng.randi_range(2, Board.SIDE - 3)))
			if dino_ai.safe_spawn(p) and board.body_open(p, Board.species_radius(species)) and crowd.space_open(p, Board.species_radius(species)):
				found = true
				break
		if not found: return null
	if not board.is_open(board.cell_at(p)): return null
	if avoid_units and not crowd.space_open(p, Board.species_radius(species)): return null
	var spec: Dictionary = Dinosaurs.spec(species)
	var model_key: String = "dinosaur_" + spec.model
	if not model_cache.has(model_key): model_cache[model_key] = load("res://scenes/models/%s.tscn" % spec.model)
	var d: Node3D = model_cache[model_key].instantiate()
	d.is_dinosaur = true
	d.body_radius = Board.species_radius(species)
	d.set_meta("save_id", session.next_dinosaur_id)
	session.next_dinosaur_id += 1
	d.health = spec.hp
	d.max_health = d.health
	d.speed = spec.speed
	d.scale *= spec.scale
	d.attack_damage = spec.damage
	d.attack_interval = spec.interval
	d.set_meta("base_speed", d.speed)
	d.set_meta("base_interval", d.attack_interval)
	d.set_meta("species", species)
	d.position = p
	d.navigation = board
	add_child(d)
	dinosaurs.append(d)
	crowd.register(d)
	dino_ai.register(d, species)
	d.visible = vision.is_visible(board.cell_at(d.position))
	return d

func advance_survivor(dt: float) -> void:
	# Both players advance on the host. Use saved travel distance, independent of
	# animation, mute settings and frame rate, to emit one quiet noise per stride.
	var before := floori(hero.travelled / 1.6)
	hero.advance(dt)
	hero.position.y = board.layout.height_at(hero.position.x, hero.position.z)
	if floori(hero.travelled / 1.6) > before and hero.health > 0 and not hero.is_sheltered():
		dino_ai.emit_noise(hero.position, 5.0 if hero.carrying else 4.5, "hero", survivor_id(hero), 0.4)

func update_dinosaurs(dt: float) -> void:
	# Also supports direct simulation/test calls, and incorporates newly spawned units.
	crowd.rebuild(survivors() + dinosaurs)
	crowd.separate(dt)
	dino_ai.update(dt)

func damage_building(b: Dictionary, damage: float) -> void:
	var previous: float = b.hp
	b.hp = maxf(0.0, b.hp - damage)
	if previous > b.hp: outfitting.building_hit(b)
	if encounter and previous > b.hp: encounter.building_hit(b, previous - b.hp)
	var now: float = session.game_time()
	# Deliberately ahead of the defence-notice throttle below: a 10s global cooldown
	# could swallow exactly the warning that tells someone their shelter is failing.
	if b.kind == "tent" and b.hp > 0 and b.hp <= Catalog.max_health(b) * 0.4 and not shelter_warned.has(b.id):
		if survivors().any(func(s): return s.sheltered_id == b.id and s.health > 0):
			shelter_warned[b.id] = true
			hud.toast("帐篷快撑不住了，快出来或者修好它！")
			sound.play_ui("warning")
	if now < defense_notice_after: return
	var critical: bool = b.hp <= Catalog.max_health(b) * 0.35
	if critical or previous >= Catalog.max_health(b):
		defense_notice_after = now + 10.0
		hud.toast(Catalog.BUILDINGS[b.kind].name + ("濒临失守！选中后修理，保留撤退通道。" if critical else "正在遭受攻击。"))
		sound.play_ui("warning")

func refit_selected(option: String) -> void:
	if coop.route("refit",[selected_id,option]): return
	if paused or selected_id < 0: return
	var error := session.refit(selected_id, option)
	if error.is_empty():
		var b := selected_building()
		scenery.update_building(visuals[selected_id], b)
		hud.toast("开始改造：" + Catalog.REFITS[option].name + "。施工完成前防御暂停。")
	else:
		hud.toast(error)

func reinforce_selected() -> void:
	if coop.route("reinforce", [selected_id]): return
	if paused or selected_id < 0: return
	var error := session.reinforce(selected_id)
	if error.is_empty():
		scenery.update_building(visuals[selected_id], selected_building())
		hud.toast("开始加固箭塔：耐久上限 +120，施工完成前停火。")
	else:
		hud.toast(error)

func repair_selected() -> void:
	var b := selected_building()
	if paused or b.is_empty() or b.remaining > 0 or b.hp >= Catalog.max_health(b): return
	if session.phase not in ["playing", "evacuate"]: return
	if coop.route("repair",[selected_id]): return
	build_mode = ""
	worker.assign("repair", board.point(b.cell), b.id)

func tracer(a: Vector3, b: Vector3, color: Color) -> void:
	if coop: coop.effect("tracer",[a,b,color])
	if a.distance_squared_to(b) < 0.000001 or effects.size() >= 72: return
	var shot := ShotEffect.new()
	shot.configure(a, b, color, preferences.values.quality == 0)
	add_child(shot)
	effects.append({"node": shot, "remaining": shot.lifetime})

func update_effects(dt: float) -> void:
	for fx in effects.duplicate():
		fx.remaining -= dt
		if fx.node is ShotEffect: fx.node.animate(fx.remaining)
		if fx.has("follow"):
			if is_instance_valid(fx.follow) and fx.follow.health > 0:
				fx.node.position = fx.follow.position + Vector3.UP * 0.12
				fx.node.visible = fx.follow.visible
			else: fx.remaining = 0
		if fx.has("flight_duration"):
			var fraction := clampf(1.0 - float(fx.remaining) / float(fx.flight_duration), 0.0, 1.0)
			fx.node.position = fx.flight_from.lerp(fx.flight_to, fraction) + Vector3.UP * sin(fraction * PI) * 1.4
		if fx.has("velocity"):
			fx.velocity.y -= dt * 4
			fx.node.position += fx.velocity * dt
			fx.node.rotate_x(dt * 3)
			fx.node.scale = Vector3.ONE * clampf(fx.remaining / 0.25, 0, 1)
		if fx.remaining <= 0:
			fx.node.queue_free()
			effects.erase(fx)

func work_impact(at: Vector3, color: Color, action: String = "") -> void:
	var contact: Vector3 = hero.visual.work_tip() if hero.animation_state in ["chop", "mine", "build"] else hero.position.move_toward(at, 0.85) + Vector3.UP * 0.85
	var count := 7 if action == "mine" else (4 if action == "build" else 5)
	var lift := 0.72 if action == "mine" else (0.42 if action == "chop" else 0.30)
	for i in range(count):
		var angle: float = i * TAU / float(count) + hero.age
		var chip := mesh_box(Vector3(0.06,0.045,0.09),color,contact)
		effects.append({"node":chip,"remaining":0.45,"velocity":Vector3(cos(angle)*(.85 if action == "mine" else .7),lift+i*0.10,sin(angle)*(.85 if action == "mine" else .7))})

func research(destination_kind: String = "laboratory") -> void:
	if coop.route("upgrade_base",[selected_id, destination_kind]): return
	if paused: return
	var result: String = session.research(selected_id, destination_kind)
	if result.is_empty():
		visuals[selected_id].queue_free()
		var b := selected_building()
		if Regions.at(board.point(b.cell)) == "swamp": b.remaining *= 0.3
		create_building_visual(b)
	hud.toast("开始升级%s。" % Catalog.BUILDINGS[destination_kind].name if result.is_empty() else result)

func presentation_paused() -> bool:
	return paused or (coop != null and coop.active and coop.room_paused())

func toggle_pause() -> void:
	if not started: return
	if session.phase in ["won", "lost"]: return
	paused = not paused

func start_session(duration: float, mode: String = "classic", content_seed: int = 0, profession: String = "") -> void:
	if not session.island_run.is_empty():
		if Airlift.resolved(session): extraction = board.point(Airlift.Sites.SITES[0].cell)
		session.island_run = {}
		session.technologies.erase("pack_1")
		session.harvest_level = 0
		session.wood = 0
	session.mode = mode
	session.duration = duration
	# The run seed also draws the weather, so a replayed seed replays its storms.
	session.weather_seed = maxi(content_seed, 0)
	if Features.peripheral_enabled and Session.PROFESSIONS.has(profession): session.profession = profession
	hero.speed = session.survivor_speed()
	hero.max_health = session.survivor_max_health()
	hero.health = hero.max_health
	if mode == "standard":
		director.configure()
		if duration == 1500.0 and not coop.active and not Features.peripheral_enabled:
			preload("res://scripts/island_run.gd").begin(session, content_seed)
	elif mode == "hard": director.configure_hard()
	Airlift.sync_marker(self)
	started = true
	paused = false
	camera_rig.center(true)
	adventure.initialize(content_seed)
	outfitting.initialize()
	sound.play_ui("ready")
	narrative.reset()

func _start_pending_session(config: Dictionary) -> void:
	start_session(float(config.get("duration", 1500.0)), str(config.get("mode", "standard")), int(config.get("seed", 0)), str(config.get("profession", "explorer")))

func prepare_demo() -> void:
	session.wood = 300
	session.gold = 250
	for entry in [["tent", Vector2i(63, 62)], ["fire", Vector2i(66, 63)], ["generator", Vector2i(67, 62)], ["shelter", Vector2i(63, 60)], ["tower", Vector2i(64, 61)], ["lab", Vector2i(62, 63)], ["fossil", Vector2i(63, 65)], ["gate", Vector2i(65, 60)]]:
		clear_tree(entry[1])
		var b: Dictionary = session.build(entry[0], entry[1])
		if b.is_empty(): continue
		b.remaining = 0.0
		board.block_building(b.cell, b.id)
		create_building_visual(b)
	var d := spawn_dinosaur(board.point(Vector2i(64, 58)))
	if d: d.visual.model.rotation.y = 0
	session.wood = 84
	session.gold = 52
	# Demo fixtures live at the center of the camp. Frame that camp after
	# populating it so captures and scripted pointer checks operate on the same
	# visible objects that a player sees when demo mode opens.
	# Keep the survivor in the authored central clearing as well.  Input tests
	# and the first interactive frame should share the same reachable context;
	# leaving the survivor at the normal west landing made nearby build plots
	# appear unavailable even though the demo camera showed the camp.
	hero.position = board.point(Vector2i(68, 66))
	hero.position.y = board.layout.height_at(hero.position.x, hero.position.z)
	hero.route.clear()
	worker.recovery = 0
	worker.clock = 0
	order = "idle"
	camera_focus = board.point(Vector2i(64, 62))
	camera_rig.following = false
	update_camera(0)

func capture() -> void:
	await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	var absolute := ProjectSettings.globalize_path(capture_path)
	DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	var error := picture.save_png(absolute)
	print("CAPTURE ", absolute, " result=", error)
	get_tree().quit(0 if error == OK else 1)

func toggle_gate(b: Dictionary) -> void:
	if b.get("gate_timer", 0.0) > 0: return
	b.gate_timer = 5.0
	dino_ai.emit_noise(board.point(b.cell), 6.0, "building", b.id)
	sound.play_at("gate", board.point(b.cell))
	hud.toast("电门将在 5 秒后" + ("关闭。" if b.get("open", false) else "打开。"))

func update_gate(b: Dictionary, dt: float) -> void:
	if b.get("gate_timer", 0.0) <= 0: return
	b.gate_timer = maxf(0, b.gate_timer - dt)
	if b.gate_timer > 0: return
	if b.get("open", false):
		for survivor in survivors():
			if board.cell_at(survivor.position) == b.cell:
				hud.toast("门口有人，无法关闭电门。")
				return
		for d in dinosaurs:
			if d.health > 0 and board.cell_at(d.position) == b.cell:
				hud.toast("门口有恐龙，无法关闭电门。")
				return
		b.open = false
		board.block_building(b.cell, b.id)
	else:
		b.open = true
		board.remove_building(b.cell)
		if scenery: scenery.refresh_buildable_cell(b.cell)
	visuals[b.id].get_node("Model/Leaf").rotation.y = -PI * 0.48 if b.open else 0.0

func stop_order() -> void:
	if coop.route("stop"): return
	if pointer_feedback: pointer_feedback.pulse_left = 0
	if adventure: adventure.cancel_job()
	if outfitting: outfitting.cancel()
	leave_shelter(hero)
	order = "idle"
	hero.route.clear()
	hero.current_speed = 0
	hero.target_id = -1
	worker.recovery = 0
	worker.clock = 0
	worker.pose_clock = 0
	destination.visible = false

func heal() -> void:
	if coop.route("heal"): return
	if paused or session.phase not in ["playing", "evacuate"]: return
	if hero.health >= hero.max_health:
		hud.toast("生命已满，无需治疗。")
		return
	if session.gold < 1:
		hud.toast("治疗需要黄金：每秒 1 金，恢复 %d 生命。" % (25 if session.technologies.has("medicine") else 10))
		return
	var nearest: Dictionary = {}
	var best := INF
	for b in session.buildings:
		if b.hp <= 0 or b.kind != "tent" or b.remaining > 0: continue
		var p: Vector3 = board.point(b.cell)
		var route: PackedVector3Array = board.route(hero.position, p, true)
		if route.is_empty() and hero.position.distance_to(p) > worker.work_distance("heal"): continue
		if route.size() < best:
			best = route.size()
			nearest = b
	if nearest.is_empty():
		hud.toast("需要一座可到达、已完成的帐篷。")
		return
	worker.assign("heal", board.point(nearest.cell), nearest.id)
	hud.toast("返回帐篷治疗，每秒消耗 1 黄金。按 X 可中断。")

func enter_shelter(survivor: Node3D, tent: Dictionary) -> void:
	if survivor.sheltered_id == tent.id: return
	survivor.sheltered_id = tent.id
	shelter_warned.erase(tent.id)
	update_shelter_visuals()

func leave_shelter(survivor: Node3D) -> void:
	if survivor.sheltered_id < 0: return
	survivor.sheltered_id = -1
	update_shelter_visuals()

func refresh_shelters() -> void:
	# A tent that collapses, gets demolished or is rebuilt evicts whoever is inside.
	for survivor in survivors():
		if survivor.sheltered_id < 0: continue
		var tent: Dictionary = session.building(survivor.sheltered_id)
		var usable: bool = not tent.is_empty() and tent.kind == "tent" and tent.hp > 0 and tent.remaining <= 0
		if usable and survivor.health > 0: continue
		leave_shelter(survivor)
		# Only worth saying out loud when the tent failed; dying speaks for itself.
		if not usable and survivor == hero: hud.toast("帐篷没了，你暴露在外面！")

func update_shelter_visuals() -> void:
	for survivor in survivors():
		var hidden: bool = survivor.is_sheltered() and survivor.health > 0
		survivor.visual.model.visible = not hidden
		# The dead already hide their own label and ring; don't resurrect either.
		var alive: bool = survivor.health > 0
		survivor.health_label.visible = not hidden and alive
		if survivor.selection: survivor.selection.visible = not hidden and alive and not survivor.is_dinosaur
	for b in session.buildings:
		if b.kind != "tent" or not visuals.has(b.id): continue
		var occupied: bool = survivors().any(func(s): return s.sheltered_id == b.id and s.health > 0)
		visuals[b.id].set_meta("occupied", occupied)
		scenery.show_tent_occupant(visuals[b.id], occupied)

func near_completed_tent() -> bool:
	for b in session.buildings:
		if b.hp > 0 and b.kind == "tent" and b.remaining <= 0 and hero.position.distance_to(board.point(b.cell)) <= 2.8:
			return true
	return false

func eat_food() -> void:
	if not Features.peripheral_enabled:
		hud.toast("生存属性系统暂缓，当前专注营地与恐龙防线。")
		return
	if paused or session.phase not in ["playing", "evacuate"]: return
	if session.eat_food():
		hud.toast("补充食物，饱腹度恢复。")
		sound.play_ui("ready")
	else:
		hud.toast("没有可食用的食物；可在营火烤制肉类。")

func cook_food() -> void:
	if not Features.peripheral_enabled:
		hud.toast("烹饪系统暂缓，当前专注营地与恐龙防线。")
		return
	if paused or session.phase not in ["playing", "evacuate"]: return
	if session.cook_food():
		hud.toast("营火烤制完成，获得熟肉。")
		sound.play_ui("complete")
	else:
		hud.toast("需要生肉和已建成的营火。")

func begin_technology(tech: String) -> void:
	if coop.route("tech",[tech]): return
	var error: String = session.begin_research(tech)
	hud.toast("开始研究：" + Catalog.TECH[tech].name if error.is_empty() else error)
	hud.refresh_tech()

func save_game(automatic: bool = false) -> void:
	if demo_mode: return
	if airlift_practice:
		if not automatic: hud.toast("突围演练不写入生存存档")
		return
	if coop.active:
		var result: String = coop.save_game()
		save_status = "合作局已保存" if result.is_empty() else result
		if not automatic: hud.toast(save_status)
		return
	var error: String = SaveStore.write(self, automatic)
	if error.is_empty():
		save_status = ("自动存档" if automatic else "手动存档") + " · " + Time.get_time_string_from_system()
		if not automatic: hud.toast("已保存。")
	else:
		save_status = error
		hud.toast("保存失败：" + error)
	hud.refresh_save_info()

func load_game(slot: String = "") -> void:
	if coop.active:
		hud.toast("合作局请返回菜单，选择继续合作存档。")
		return
	var result: Dictionary = SaveStore.latest() if slot.is_empty() else SaveStore.read_slot(slot)
	if result.has("error"):
		hud.toast(result.error)
		return
	var saved_map := str(result.data.get("map", MapCatalog.selected_id))
	if not MapCatalog.is_valid(saved_map):
		hud.toast("存档地图版本不兼容")
		return
	MapCatalog.selected_id = saved_map
	SaveStore.pending = result.data
	SaveStore.pending_message = "检测到损坏记录，已载入最近的完好存档" if result.get("recovered", false) else "已载入存档"
	var error := get_tree().reload_current_scene()
	if error != OK:
		SaveStore.pending = {}
		hud.toast("载入失败，当前游戏仍保留。")

func exit_game() -> void:
	if coop.active:
		if coop.hosting and session.phase in ["playing","evacuate"]:
			var error: String = coop.save_game()
			if not error.is_empty():
				hud.confirm_discard(error+"\n仍然退出？未保存的合作进度将丢失。",func():
					coop.close_transport()
					get_tree().quit())
				return
		coop.close_transport()
		get_tree().quit()
		return
	if started and not airlift_practice and session.phase in ["playing", "evacuate"]:
		var error: String = SaveStore.write(self, true)
		if not error.is_empty():
			hud.toast("退出前保存失败：" + error + "。可选择直接退出。")
			hud.confirm_discard("保存失败，仍然退出？", func(): get_tree().quit())
			return
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(hud): exit_game()
	if persistence_enabled and what == NOTIFICATION_APPLICATION_FOCUS_OUT and started and session.phase in ["playing", "evacuate"] and not (coop and coop.active):
		paused = true

func survivors() -> Array:
	return coop.pawns.values() if coop and coop.active else [hero]

func survivor_id(pawn: Node3D) -> int:
	return int(pawn.get_meta("coop_slot",-1)) if coop and coop.active else -1

func survivor_by_id(id: int) -> Node3D:
	if coop and coop.active: return coop.pawns.get(1 if id==-1 else id)
	return hero if id==-1 else null

func set_tower_priority(id: int, index: int) -> void:
	if coop.route("priority",[id,index]): return
	var b: Dictionary = session.building(id)
	if not paused and not b.is_empty() and b.kind=="tower" and index in range(3): b.priority=DefenseCombat.PRIORITIES[index]

func clear_focus() -> void:
	if coop.route("clear_focus"): return
	defense.focus_uid=-1

func update_lighting() -> void:
	var daylight := (cos(((session.elapsed + session.evacuation_elapsed) / Catalog.DAY_SECONDS) * TAU - 0.5) + 1.0) / 2.0
	night = daylight < 0.3
	# Warm shoulders on both sides of noon. The moon remains directional
	# through the night so the silhouettes don't flatten into ambient light.
	var day := smoothstep(0.17, 0.92, daylight)
	var twilight := smoothstep(0.14, 0.47, daylight) * (1.0 - smoothstep(0.47, 0.92, daylight))
	sun.light_energy = lerpf(0.37, 1.16, day) + 0.12 * twilight
	sun.light_color = Color("91c4ff").lerp(Color("ffe2b6"), day).lerp(Color("ffae70"), twilight)
	environment.ambient_light_energy = lerpf(0.34, 0.40, day)
	environment.ambient_light_color = Color("749bce").lerp(Color("9bc3cb"), day)
	environment.fog_light_color = Color("254260").lerp(Color("93b4af"), day).lerp(Color("c69b89"), twilight * 0.44)
	if weather:
		weather.update()
		weather.apply_lighting()
	update_sky(daylight)

func update_sky(daylight: float) -> void:
	if not sky_material: return
	# ProceduralSkyMaterial's color properties are stable across the supported
	# Godot 4.4 renderer. Keep the sky readable at night without relying on
	# version-specific sun/energy properties that can fail scene startup.
	var night_amount := 1.0 - clampf(daylight, 0.0, 1.0)
	var cloud_amount: float = float(weather.cloud) if weather else 0.0
	var rain_amount: float = float(weather.rain) if weather else 0.0
	var storm_amount := clampf(cloud_amount * 0.72 + rain_amount * 0.28, 0.0, 1.0)
	# Blend the clear/storm palettes before day/night. This keeps a stormy night
	# darker than a stormy day and makes repeated updates free of color drift.
	var top_day := Color("39545e").lerp(Color("263b45"), storm_amount)
	var top_night := Color("111e2a").lerp(Color("172936"), storm_amount)
	var horizon_day := Color("9aada2").lerp(Color("6d8587"), storm_amount)
	var horizon_night := Color("536a78").lerp(Color("3f5968"), storm_amount)
	var bottom_day := Color("1d2a24").lerp(Color("14252a"), storm_amount)
	var bottom_night := Color("090f16").lerp(Color("0d1b22"), storm_amount)
	var ground_horizon_day := Color("6c8078").lerp(Color("536b6c"), storm_amount)
	var ground_horizon_night := Color("2d4147").lerp(Color("243a42"), storm_amount)
	sky_material.sky_top_color = top_day.lerp(top_night, night_amount)
	sky_material.sky_horizon_color = horizon_day.lerp(horizon_night, night_amount)
	sky_material.ground_bottom_color = bottom_day.lerp(bottom_night, night_amount)
	sky_material.ground_horizon_color = ground_horizon_day.lerp(ground_horizon_night, night_amount)

func outfit_action(action: String, id: int = -1, item: String = "") -> void:
	if coop.route("outfit", [action, id, item]): return
	if paused or not started or hero.health <= 0 or session.phase not in ["playing", "evacuate"]: return
	var result := ""
	match action:
		"craft": result = outfitting.craft(id, item)
		"collect": result = outfitting.collect(id)
		"explore": result = outfitting.explore(item)
		"return": result = outfitting.return_home()
		"kit": result = outfitting.use_kit()
		"saw": result = outfitting.toggle_saw()
	if not result.is_empty(): hud.toast(result)

func use_medkit() -> void:
	if Features.peripheral_enabled:
		var error: String = adventure.use_kit()
		hud.toast("已使用急救包，恢复 50 生命。" if error.is_empty() else error)
	else: outfit_action("kit")
