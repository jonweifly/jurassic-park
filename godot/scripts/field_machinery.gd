extends RefCounted
## Enamel housings, cast iron and brass details shared by the shop and its drones.
const G = preload("res://scripts/camp_detail.gd")
const INK := Color("15282e")
const STEEL := Color("3a5157")
const TRIM := Color("829896")
const CREAM := Color("d8c698")
const RED := Color("ad3714")
const GOLD := Color("d46b12")
const TEAL := Color("0a3537")
const JADE := Color("1c524c")
const AQUA := Color("61fce3")
static var meshes := {}

# One indexed surface per independently animated component.
static func part(parent: Node3D, title: String, build: Callable) -> MeshInstance3D:
	var key := str(build.get_method())
	if not meshes.has(key):
		var geo := G.begin_mesh()
		build.call(geo)
		meshes[key] = G.finish_mesh(geo)
	return G.attach(parent, title, meshes[key])

static func indicator(parent: Node3D, title: String, build: Callable, color: Color) -> MeshInstance3D:
	var lamp := part(parent, title, build)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	lamp.material_override = mat
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return lamp

static func ring(g: SurfaceTool, center: Vector3, outer: float, inner: float, height: float, tint: Color, segments := 20, basis := Basis.IDENTITY) -> void:
	var pose := Transform3D(basis, center)
	for i in segments:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / segments)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i+1) / segments)
		var n := (a+b).normalized()
		var up := Vector3.UP * height * .5
		for face in [up, -up]:
			G.facet(g, PackedVector3Array([a*outer+face, b*outer+face, b*inner+face, a*inner+face]), face.normalized(), pose, tint)
		for r in [outer, inner]:
			G.facet(g, PackedVector3Array([a*r+up, b*r+up, b*r-up, a*r-up]), n if r == outer else -n, pose, tint if r == outer else INK)

static func arc(g: SurfaceTool) -> void:
	# A tiny star of hot filings. Its origin is the actual tool tip.
	for i in 8:
		var a := (i * 2.39)
		var dir := Vector3(cos(a), .46 + .21 * (i % 4), sin(a)).normalized()
		G.beam(g, dir * .048, dir * (.10 + .046 * (i % 3)), .012, Color.WHITE)
	G.box(g, Vector3(.052,.05,.052), Vector3.ZERO, Color.WHITE)
