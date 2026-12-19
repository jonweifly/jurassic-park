extends RefCounted
## Cosmetic shoreline and undergrowth. Harvestable cells stay with ForestRenderer.
const Forms = preload("res://scripts/biome_forms.gd")
const CHUNK := 32
const TYPES := {"palm":0, "reeds":1, "fern":2}
var batches: Array[MultiMeshInstance3D] = []
var counts := {}

func _init(world: Node, parent: Node3D, biomes: RefCounted, material: ShaderMaterial, fog: ShaderMaterial) -> void:
	var layout = world.board.layout
	var groups := {}
	var occupied := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 82419
	for y in range(1, 127):
		for x in range(1, 127):
			var i := y * 128 + x
			var cell := Vector2i(x, y)
			if world.trees.has(cell): continue
			var p: Vector3 = world.board.point(cell)
			var level: float = layout.water_level_at(p.x, p.z)
			var dh := p.y - level
			if dh < -.22 or dh > 3.0: continue
			var shore: float = biomes.coast[i]
			var river: float = biomes.stream[i]
			var roll := rng.randf()
			var kind := ""
			var size := rng.randf_range(.72, 1.1)
			if shore <= 6.0 and dh > .22 and dh < 1.30 and not layout.walk[i] and not layout.build[i] and roll < .32:
				if not spaced(cell, occupied): continue
				occupied[cell] = true
				kind = "palm"
			elif river <= 4.0 and dh > -.16 and dh < .32 and not layout.build[i] and roll < .68:
				kind = "reeds"
				if layout.walk[i]: size *= .67
			elif dh > .12 and roll < .52 and near_trees(world.trees, cell):
				kind = "fern"
				if layout.walk[i]: size *= .72
			elif dh > .34 and roll < .22 and p.distance_to(world.hero.position) > 5.0 and p.distance_to(world.hero.position) < 14.0:
				kind = "fern"
				size *= .66
			if kind.is_empty() or world.Regions.at(p) == "ice": continue
			var cluster := 1 if kind == "palm" else rng.randi_range(2, 4)
			for n in cluster:
				var at := p + Vector3(rng.randf_range(-.66,.66),0,rng.randf_range(-.66,.66)) * (1.0 if kind != "palm" else .5)
				at.y = layout.height_at(at.x, at.z)
				var delta: float = at.y - layout.water_level_at(at.x, at.z)
				if kind == "reeds":
					if delta < -.20 or delta > .41: continue
				elif delta < .08: continue
				if absf(at.y - p.y) > .30: continue
				var key := Vector3i(x * 2 / CHUNK, y * 2 / CHUNK, TYPES[kind])
				if not groups.has(key): groups[key] = []
				var scale := size * rng.randf_range(.82,1.14)
				var basis := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * scale)
				groups[key].append(Transform3D(basis, at))
				counts[kind] = counts.get(kind, 0) + 1
	var meshes := [Forms.make("palm", 2), Forms.make("reeds", 1), Forms.make("fern", 3)]
	for key in groups:
		var batch := MultiMeshInstance3D.new()
		batch.position = Vector3((key.x + .5) * CHUNK - 128, 0, (key.y + .5) * CHUNK - 128)
		batch.name = ["CoastalPalms", "RiverReeds", "Understory"][key.z] + str(batches.size())
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = meshes[key.z]
		multi.instance_count = groups[key].size()
		for n in multi.instance_count:
			var at: Transform3D = groups[key][n]
			at.origin -= batch.position
			multi.set_instance_transform(n, at)
		batch.multimesh = multi
		batch.material_override = material
		batch.material_overlay = fog
		if key.z > 0: batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(batch)
		batches.append(batch)

func update_lod(focus: Vector3, zoom: float) -> void:
	var reach_sq := (zoom * 1.2 + 30.0) * (zoom * 1.2 + 30.0)
	for batch in batches:
		var tall := batch.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visible = (tall or zoom < 52) and batch.position.distance_squared_to(focus) < reach_sq

static func spaced(cell: Vector2i, occupied: Dictionary) -> bool:
	for dx in range(-1, 2):
		for dy in range(-1, 1):
			if occupied.has(cell + Vector2i(dx, dy)): return false
	return true

static func near_trees(trees: Dictionary, cell: Vector2i) -> bool:
	for offset in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		if trees.has(cell + offset): return true
	return false
