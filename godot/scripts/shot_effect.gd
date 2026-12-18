extends MeshInstance3D
## One surface per shot, including the contact burst. The mesh is shared,
## simulation time drives the effect, and tracers never own a damage event.
const ShotShader = preload("res://shaders/shot.gdshader")
const ELECTRIC := Color("70dfff")
const BOLT := Color("f5d087")
static var meshes := {}
var lifetime := 0.0

func configure(start: Vector3, end: Vector3, tint: Color, simple: bool) -> void:
	# Tint is also present on the existing co-op tracer message.
	var electric := tint.is_equal_approx(ELECTRIC)
	var bow := tint.is_equal_approx(BOLT)
	lifetime = 0.24 if electric else (0.23 if bow else 0.16)
	var key := int(electric) * 2 + int(simple)
	if not meshes.has(key): meshes[key] = build_mesh(electric, simple)
	mesh = meshes[key]
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var axis := end - start
	var up := Vector3.RIGHT if absf(axis.normalized().dot(Vector3.UP)) > 0.99 else Vector3.UP
	transform = Transform3D(Basis.looking_at(axis, up), start)
	var length := axis.length()
	custom_aabb = AABB(Vector3(-1.5, -1.5, -length - 1.0), Vector3(3.0, 3.0, length + 2.0))
	var mat := ShaderMaterial.new()
	mat.shader = ShotShader
	mat.set_shader_parameter("span", length)
	mat.set_shader_parameter("electric", electric)
	mat.set_shader_parameter("bow", bow)
	mat.set_shader_parameter("tint", tint)
	material_override = mat

func animate(remaining: float) -> void:
	material_override.set_shader_parameter("progress", 1.0 - remaining / lifetime)

static func build_mesh(electric: bool, simple: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Two crossed ribbons retain their thickness at glancing camera angles.
	var steps := 9 if electric else 1
	var last := Vector3.ZERO
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var point := Vector3(0, 0, -t)
		if electric and i < steps:
			point.x = sin(i * 2.4) * 0.13
			point.y = cos(i * 2.9) * 0.11
		for right in [Vector3.RIGHT, Vector3.UP]:
			strip(surface, last, point, right * 0.026, 0.0)
			if not simple: strip(surface, last, point, right * 0.105, 1.0)
		last = point
	# Tapered hot fragments open from the hit point in a shallow cone.
	if not simple:
		for i in range(9):
			var angle := TAU * i / 9.0 + 0.3
			var ray := Vector3(cos(angle), sin(angle), sin(i * 1.8) * 0.45)
			var side := Vector3(-ray.y, ray.x, 0) * 0.035
			var distance := 0.46 + 0.18 * (i % 3)
			strip(surface, ray * distance * 0.34, ray * distance, side, 2.0)
		for right in [Vector3.RIGHT, Vector3.UP]:
			strip(surface, -right * 0.34, right * 0.34, Vector3(0, 0, 0.07), 3.0)
	surface.index()
	return surface.commit()

static func strip(surface: SurfaceTool, a: Vector3, b: Vector3, width: Vector3, layer: float) -> void:
	for uv in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
		var p := a.lerp(b, uv.x)
		surface.set_uv(Vector2(layer, uv.y))
		surface.set_uv2(uv)
		surface.add_vertex(p + width * (uv.y * 2.0 - 1.0))
