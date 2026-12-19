extends RefCounted
## Replace only visual children; source tree node, wood amount, cell and collision stay intact.
const FAMILIES := ["canopy_tree","split_tree","palm_tree","wind_pine"]
const Forms = preload("res://scripts/biome_forms.gd")
var counts := {}
var cinematic_enabled := false
var forms := {}

func _init(world: Node, use_cinematic: bool = false, biomes: RefCounted = null) -> void:
	cinematic_enabled = use_cinematic and "--original-environment" not in OS.get_cmdline_user_args()
	if "--original-environment" in OS.get_cmdline_user_args(): return
	var scenes := {}
	for family in FAMILIES: scenes[family] = load("res://assets/models/%s.glb" % family)
	if cinematic_enabled: scenes["cinematic_tree"] = load("res://assets/cinematic/gameplay/rainforest_tree.glb")
	for cell in world.trees:
		var tree: Node3D = world.trees[cell].node
		var region: String = world.Regions.at(tree.position)
		var value: int = posmod(cell.x*1973+cell.y*9277+cell.x*cell.y*17,101)
		var family := ""
		if region == "ice": continue
		# The approved v3 island has a deliberately small mountain polygon. Keep
		# the upland evergreen readable across the large rainforest footprint too,
		# otherwise its authored asset is never represented in the playable map.
		# Hashing the placement keeps the distribution deterministic across saves.
		if region != "swamp" and value >= 92: family = "wind_pine"
		elif region == "mountain": family = "wind_pine" if value < 48 else ""
		elif region == "swamp": family = "palm_tree" if value < 30 else ("split_tree" if value < 62 else "")
		else: family = "canopy_tree" if value < 34 else ("split_tree" if value < 64 else ("palm_tree" if value < 77 else ""))
		if cinematic_enabled and region != "mountain" and family != "palm_tree": family = "cinematic_tree"
		if biomes:
			var local_kind: String = biomes.tree_kind(cell, region, posmod(31 * value + cell.y * 17, 101))
			if not local_kind.is_empty(): family = local_kind
		if family.is_empty(): continue
		var holders: Array = [tree] if tree.has_node("Model") else tree.get_children()
		for holder in holders:
			var old: Node = holder.get_node_or_null("Model")
			if not old: continue
			old.free()
			var model: Node3D = scenes[family].instantiate() if scenes.has(family) else create_tree(family)
			model.name = "Model"
			var tall := 0.88+float(value%17)*0.012
			if family == "tree_fern": tall = .90 + float(value % 13) * .032
			model.scale = Vector3(0.90+float(value%7)*.022,tall,0.93+float(value%9)*.015)
			model.rotation.y = float(value+holder.get_index()*13)*2.399
			holder.add_child(model)
			world.vision.shade(model)
			tree.set_meta("visual_family",family)
			counts[family] = counts.get(family,0)+1

func create_tree(kind: String) -> Node3D:
	if not forms.has(kind):
		var mesh := Forms.make(kind)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(0, mat)
		forms[kind] = [mesh, Forms.make(kind, 0, true)]
	var model := Node3D.new()
	var part := MeshInstance3D.new()
	part.name = "Foliage"
	part.mesh = forms[kind][0]
	part.set_meta("low_mesh", forms[kind][1])
	model.add_child(part)
	return model
