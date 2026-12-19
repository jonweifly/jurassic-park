extends RefCounted
## Local-space silhouettes for instancing. Vertex colours are linear, Y is up.
## Constructing a variant never uses the world's gameplay random stream.

const UP := Vector3.UP

static func make(kind: String, variant: int = 0, low: bool = false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31271 + variant * 293
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"palm": _palm(st, rng, low)
		"tree_fern": _tree_fern(st, rng, low)
		"fern":
			_stem(st, UP * -0.20, UP * 0.08, 0.072, 0.0, Color("4d7438"), 5)
			_fern_crown(st, rng, UP * 0.025, 0.86, 7, Color("75b247"))
		"reeds": _reeds(st, rng)
		_: return ArrayMesh.new()
	return st.commit()

static func _ray(a: float) -> Vector3:
	return Vector3(cos(a), 0.0, sin(a))

static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	st.set_normal((c - a).cross(b - a).normalized())
	st.set_color(tint.srgb_to_linear())
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

# Horizontal rings line up across successive segments, even on a leaning stem.
static func _stem(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, tint: Color, sides: int) -> void:
	var u := Vector3.RIGHT
	for i in sides:
		var v := _ray(TAU * (i + 1) / sides)
		var tone := tint.darkened(0.07 * (i % 2))
		_face(st, a + u * r0, a + v * r0, b + v * r1, tone)
		if r1 > 0.0:
			_face(st, a + u * r0, b + v * r1, b + u * r1, tone)
		u = v

static func _palm(st: SurfaceTool, rng: RandomNumberGenerator, low: bool) -> void:
	var bend := _ray(rng.randf_range(0, TAU)) * rng.randf_range(0.58, 0.97)
	var crown := bend + UP * rng.randf_range(4.14, 4.55)
	var knee := bend * 0.20 + UP * 1.08
	var neck := bend * 0.95 + UP * 3.62
	_stem(st, UP * -0.24, knee, 0.30, 0.18, Color("73523b"), 6)
	_stem(st, knee, neck, 0.18, 0.135, Color("a0774e"), 6)
	_stem(st, neck, crown, 0.135, 0.235, Color("70512b"), 6)
	for i in 12:
		var inner := i >= 8
		var angle := TAU * ((i - 7.6) / 4.0 if inner else i / 8.0) + rng.randf_range(-0.13, 0.13)
		var reach := rng.randf_range(1.12, 1.51) if inner else rng.randf_range(1.95, 2.54)
		var lift := rng.randf_range(0.97, 1.32) if inner else rng.randf_range(0.41, 0.72)
		var drop := rng.randf_range(0.31, 0.60) if inner else rng.randf_range(1.13, 1.74)
		var tone := Color("a5c849") if inner else Color("409253").lerp(Color("8ab539"), rng.randf())
		if low:
			_fan(st, crown, _ray(angle), reach, lift, drop, tone)
		else:
			_palm_leaf(st, crown, _ray(angle), reach, lift, drop, tone)

static func _fan(st: SurfaceTool, base: Vector3, axis: Vector3, reach: float, lift: float, drop: float, tone: Color) -> void:
	var edge := axis.cross(UP) * reach * .19
	var mid := base + axis * reach * .54 + UP * lift
	_face(st, base, mid - edge, mid + edge, tone)
	_face(st, mid - edge, base + axis * reach + UP * (lift - drop), mid + edge, tone)

# Split margins leave visible slits between blades, with a continuous raised rib.
static func _palm_leaf(st: SurfaceTool, root: Vector3, axis: Vector3, length: float, lift: float, drop: float, tint: Color) -> void:
	var span := axis.cross(UP)
	var apex := root + axis * length * 0.44 + UP * lift
	var outer := root + axis * length * 0.78 + UP * (lift - drop * 0.29)
	var tip := root + axis * length + UP * (lift - drop)
	for sign_x in [-1.0, 1.0]:
		var side: Vector3 = span * sign_x
		var edge := apex + side * length * 0.19 - UP * 0.16
		var split := apex.lerp(outer, 0.36) + side * 0.08 - UP * 0.05
		var end := outer + side * length * 0.14 - UP * 0.21
		var tone := tint if sign_x > 0 else tint.darkened(0.13)
		if sign_x > 0:
			_face(st, root, apex, edge, tone)
			_face(st, apex, split, edge, tone)
			_face(st, apex, outer, split, tone)
			_face(st, split, outer, end, tone)
			_face(st, outer, tip, end, tone)
		else:
			_face(st, root, edge, apex, tone)
			_face(st, apex, edge, split, tone)
			_face(st, apex, split, outer, tone)
			_face(st, split, end, outer, tone)
			_face(st, outer, end, tip, tone)

static func _tree_fern(st: SurfaceTool, rng: RandomNumberGenerator, low_detail: bool) -> void:
	var axis := _ray(rng.randf_range(0.0, TAU))
	var fork := UP * 2.51 + axis * 0.19
	var top := UP * rng.randf_range(4.06, 4.37) - axis * 0.43
	var low := UP * 3.14 + axis * 1.16
	_stem(st, UP * -0.25, UP * 0.71, 0.46, 0.25, Color("46332a"), 6)
	_stem(st, UP * 0.71, fork, 0.25, 0.21, Color("5d432d"), 6)
	_stem(st, fork, top, 0.21, 0.17, Color("694c31"), 6)
	_stem(st, fork - UP * 0.15, low, 0.17, 0.12, Color("543e26"), 5)
	_fern_crown(st, rng, top, 2.12, 9, Color("589b43"), low_detail)
	_fern_crown(st, rng, low, 1.36, 6, Color("348156"), low_detail)

static func _fern_crown(st: SurfaceTool, rng: RandomNumberGenerator, root: Vector3, radius: float, count: int, tint: Color, low: bool = false) -> void:
	var offset := rng.randf_range(0, TAU)
	for i in count:
		var axis := _ray(offset + TAU * i / count + rng.randf_range(-0.12, 0.12))
		var reach := radius * rng.randf_range(0.81, 1.08)
		var tall := i % 3 == 1
		var lift := radius * (0.69 if tall else 0.42)
		var mid := root + axis * reach * 0.53 + UP * lift
		var tip := root + axis * reach + UP * (lift - radius * rng.randf_range(0.20, 0.51))
		var span := axis.cross(UP) * radius
		var tint_i := tint.lightened(0.13) if tall else tint.darkened(rng.randf_range(0, 0.18))
		if low:
			_fan(st, root, axis, reach, lift, mid.y - tip.y, tint_i)
			continue
		var a := mid - span * 0.048
		var b := mid + span * 0.048
		_face(st, root, a, b, tint_i)
		_face(st, a, tip, b, tint_i)
		for j in 4:
			var begin := root if j < 2 else mid
			var end := mid if j < 2 else tip
			var p := begin.lerp(end, 0.16 + 0.36 * (j % 2))
			var q := begin.lerp(end, 0.59 + 0.36 * (j % 2))
			var width := span * (0.13 if j == 3 else 0.21)
			var ridge := q + axis * radius * 0.035 - UP * radius * 0.085
			_face(st, p, q, ridge + width, tint_i)
			_face(st, p, ridge - width, q, tint_i.darkened(0.095))

static func _reeds(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	for i in 3:
		var center := _ray(TAU * i / 3.0) * 0.19
		var base := center - UP * 0.20
		var ear := center * 1.48 + UP * rng.randf_range(0.73, 1.08)
		var top := ear + UP * 0.19
		_stem(st, base, ear, 0.027, 0.016, Color("899442"), 3)
		_stem(st, ear, top, 0.055, 0.047, Color("a55427"), 4)
		_stem(st, top, top + UP * 0.07, 0.047, 0.0, Color("dd9846"), 4)
		for j in 5:
			var axis := _ray(j * TAU / 5.0 + rng.randf_range(-0.27, 0.27))
			var rib := axis.cross(UP) * 0.051
			var joint := center + axis * 0.15 + UP * rng.randf_range(0.30, 0.54)
			var tip := joint + axis * rng.randf_range(0.13, 0.36) + UP * rng.randf_range(0.11, 0.37)
			var tint := Color("597d38").lerp(Color("b8bd52"), rng.randf())
			_face(st, base, joint - rib, joint + rib, tint.darkened(0.12))
			_face(st, joint - rib, tip, joint + rib, tint)
