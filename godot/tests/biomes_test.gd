extends SceneTree
const Fields = preload("res://scripts/island_biomes.gd")
const Forms = preload("res://scripts/biome_forms.gd")
const Save = preload("res://scripts/save_store.gd")
var failures := 0
var checks := 0

func expect(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	Save.directory = "user://biome_fixture"
	preload("res://scripts/preferences.gd").file_path = "user://biome_fixture/preferences.cfg"
	var w: Node = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.start_session(1500, "standard", 361)
	var layout = w.board.layout
	var biome = w.scenery.biomes
	var plants = w.scenery.margin_plants
	var initial: int = w.rng.state
	var revision: int = w.board.revision
	var stocks: Dictionary = Save.snapshot(w).trees
	var visibility: Dictionary = w.vision.visible_cells.duplicate()
	var coast := 44 * 128 + 12
	var river := 48 * 128 + 58
	expect(biome.coast[coast] < 5 and biome.stream[coast] > 20, "West beach follows the ocean")
	expect(biome.stream[river] < 3 and biome.coast[river] > 20, "River water stays distinct from ocean")
	var again := Fields.new(layout)
	expect(again.stream == biome.stream and again.coast == biome.coast, "Loading the same map recreates both shore profiles")
	var ring = w.get_node("Island/OffshoreWater")
	var outside := true
	var vertices: PackedVector3Array = ring.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in range(0, vertices.size(), 3):
		var c := (vertices[i] + vertices[i+1] + vertices[i+2]) / 3
		outside = outside and maxf(absf(c.x), absf(c.z)) > 128
	expect(outside and ring.get_child_count() == 0 and ring.material_override == w.scenery.water, "Offshore horizon is visual only, uses live water lighting and fog")
	for kind in ["palm","tree_fern"]:
		var hi := Forms.make(kind)
		var lo := Forms.make(kind, 0, true)
		expect(hi.surface_get_array_len(0) > lo.surface_get_array_len(0) * 1.5, kind + " has a cheaper distant silhouette")
		expect(w.scenery.variation.counts.get(kind, 0) > 20, kind + " is present on live wood cells")
	expect(plants.counts.get("palm", 0) > 20 and plants.counts.get("fern", 0) > 100 and plants.counts.get("reeds", 0) > 100, "All three bands have local cover")
	expect(plants.batches.size() < 160, "Undergrowth is batched spatially")
	for quality in [0,2]:
		w.preferences.values.quality = quality
		w.preferences.apply(w,false)
		w.update_camera(0)
		expect(plants.batches.any(func(b): return b.is_visible_in_tree()) == (quality > 0), "The quality toggle controls optional foliage")
	w.vision.update()
	expect(w.board.revision == revision and w.rng.state == initial and stocks == Save.snapshot(w).trees and visibility == w.vision.visible_cells, "Rendering does not affect navigation, RNG, visibility or timber")
	var harvested := {}
	for cell in w.trees.keys():
		var family: String = w.trees[cell].node.get_meta("visual_family", "")
		if family not in ["palm","tree_fern"] or harvested.has(family): continue
		harvested[family] = true
		var forest = w.scenery.forest
		var prior: int = forest.live_parts()
		var owned: int = forest.cells[cell].size()
		w.clear_tree(cell)
		forest.update_lod(w.board.point(cell), 68)
		forest.update_lod(w.board.point(cell), 20)
		expect(not forest.cells.has(cell) and forest.live_parts() == prior - owned and w.board.is_open(cell), family + " frees its cell and all visuals after LOD changes")
		if harvested.size() == 2: break
	expect(harvested.size() == 2, "Both new canopies can be harvested")
	w.free()
	print("BIOMES: ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
