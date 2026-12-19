extends RefCounted
## A visual distance field shared by ground, canopy and shoreline decoration.
## The simulation's terrain, water levels and gameplay regions remain authoritative.
const SIZE := 128
const SEA := 0.55
const FAR := 256.0
const DIAGONAL := 2.828427
var coast := PackedFloat32Array()
var stream := PackedFloat32Array()
var mask: ImageTexture

func _init(layout: RefCounted) -> void:
	coast.resize(SIZE * SIZE)
	stream.resize(SIZE * SIZE)
	coast.fill(FAR)
	stream.fill(FAR)
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			var level: float = layout.water_cells[i]
			if level <= layout.surface_heights[(y * 2 + 1) * 257 + x * 2 + 1]: continue
			if level < SEA + .08: coast[i] = 0.0
			else: stream[i] = 0.0
	_propagate(coast)
	_propagate(stream)
	var pixels := Image.create(SIZE, SIZE, false, Image.FORMAT_RG8)
	for i in coast.size():
		pixels.set_pixel(i % SIZE, i / SIZE, Color(minf(1, coast[i] / 20.0), minf(1, stream[i] / 20.0), 0))
	mask = ImageTexture.create_from_image(pixels)

# Two passes on the existing two-metre grid. Classification happens once at load.
static func _propagate(field: PackedFloat32Array) -> void:
	for step in [1, -1]:
		var direction: int = step
		var first := 0 if direction == 1 else SIZE - 1
		var end := SIZE if direction == 1 else -1
		for y in range(first, end, direction):
			for x in range(first, end, direction):
				var i := y * SIZE + x
				if field[i] == 0: continue
				if x != first: field[i] = minf(field[i], field[i - direction] + 2.0)
				if y == first: continue
				var k := i - direction * SIZE
				field[i] = minf(field[i], field[k] + 2.0)
				if x > 0: field[i] = minf(field[i], field[k - 1] + DIAGONAL)
				if x + 1 < SIZE: field[i] = minf(field[i], field[k + 1] + DIAGONAL)

func tree_kind(cell: Vector2i, region: String, value: int) -> String:
	if region in ["ice", "mountain"]: return ""
	var i := cell.y * SIZE + cell.x
	if coast[i] <= 9 and coast[i] < stream[i] and value < 64: return "palm"
	# Keep groups of the older broad-leaf canopy visible below emergent fronds.
	var lush := sin(cell.x * .63 + cell.y * .27) + cos(cell.y * .59 - cell.x * .38)
	if value < (24 if stream[i] < 8 else 14) + int(7 * lush): return "tree_fern"
	return ""
