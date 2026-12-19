extends RefCounted
## Visual-only rescue flight. Sample the saved clock so loading, pausing and
## returning to a revealed landing zone never restart the approach.
const Parts = preload("res://scripts/camp_detail.gd")
const PAINT := Color("f46529")
const IVORY := Color("fff0ce")
const FRAME := Color("243239")
const GLASS := Color("184052")
const STRIPE := Color("ffbd3d")
const APPROACH := 6.0
const HOIST := Vector3(.2, .35, 1.21)
const ROTOR := Vector3(-.08, 1.32, 0)
const TAIL := Vector3(-4.71, .68, .13)
var departing := 0.0
var world: Node
var aircraft: MeshInstance3D
var main_rotor: MeshInstance3D
var tail_rotor: MeshInstance3D
var lamp: SpotLight3D
var beacon: MeshInstance3D
var cable: MeshInstance3D
var hook: MeshInstance3D
var wash: MultiMeshInstance3D
var model_origin := Vector3.ZERO
var hoisting := false

func _init(owner: Node) -> void:
	world = owner

func update(dt: float = 0.0) -> void:
	var s = world.session
	if s.phase == "won" and s.island_run.has("airlift"):
		if not world.presentation_paused(): departing += dt
		# A long frame can skip straight past the winch animation.
		if departing >= 1.29: world.hero.hide()
	else:
		departing = 0.0
		if hoisting:
			world.hero.visual.model.position = model_origin
			world.hero.show()
			world.update_shelter_visuals()
			hoisting = false
	var time: float = s.elapsed - s.duration if s.phase == "playing" else s.evacuation_elapsed + departing
	if not world.started or not s.island_run.has("airlift") or s.phase not in ["playing", "evacuate", "won"] \
			or time < -APPROACH or departing >= 4.0 or not world.vision.is_visible(world.board.cell_at(world.extraction)):
		if aircraft: aircraft.hide()
		if wash: wash.hide()
		return
	if not aircraft: build()
	aircraft.show()
	var incoming := pow(clampf(-time / APPROACH, 0.0, 1.0), 2)
	var away := smoothstep(1.15, 4.0, departing)
	var sway := Vector3(.11 * sin(time * .81), .10 * cos(time * 1.7), .08 * sin(time * 1.2))
	aircraft.position = world.extraction + Vector3(-2.3, 5.7, -.85) + sway + Vector3(-21, 7, 8) * incoming + Vector3(20, 12, -9) * away
	aircraft.rotation = Vector3(.016 * sin(time * 1.8), .36 + .025 * sin(time * .7), .018 * cos(time * 1.2) - .13 * incoming - .20 * sin(PI * away))
	main_rotor.rotation.y = time * 21.6
	tail_rotor.basis = (Basis(Vector3.BACK, time * -39.5) * Basis(Vector3.RIGHT, PI * .5)).scaled(Vector3.ONE * .162)
	beacon.visible = fposmod(time, 1.28) < .18
	var target: Vector3 = world.extraction + Vector3(.36 * sin(time * 1.3), .25, .31 * cos(time * 1.75))
	lamp.look_at(target, Vector3.RIGHT)
	lamp.light_energy = (3.2 if world.night else 1.85) * (1.0 - incoming) * (1.0 - away)
	# Keep the winch line on the far edge of the circle, clear of the survivor.
	var cable_length: float = (aircraft.position.y + HOIST.y - world.extraction.y - .85) * smoothstep(-1.85, .45, time) * (1.0 - smoothstep(.38, 1.37, departing))
	cable.visible = cable_length > .01
	hook.visible = cable.visible
	if cable.visible:
		cable.scale.y = cable_length
		cable.rotation.z = .034 * sin(time * 2.5)
		hook.position = cable.transform * Vector3.DOWN
	if s.phase == "won": lift_survivor()
	update_wash(time, (1.0 - smoothstep(.0, .22, incoming)) * (1.0 - smoothstep(.0, .35, away)))

func lift_survivor() -> void:
	# The simulation has ended. Move only the rendered model to the hook.
	var model: Node3D = world.hero.visual.model
	if not hoisting:
		hoisting = true
		model_origin = model.position
		world.hero.health_label.hide()
		world.hero.selection.hide()
		world.camera_rig.center(true)
	if departing >= 1.29: return
	var harness: Vector3 = world.hero.to_local(hook.global_position) - Vector3.UP * .85
	model.position = model_origin + Vector3.ZERO.lerp(harness, smoothstep(0.0, .42, departing))

func update_wash(time: float, strength: float) -> void:
	if world.preferences.values.quality == 0 or strength <= 0:
		if wash: wash.hide()
		return
	if not wash:
		wash = MultiMeshInstance3D.new()
		wash.name = "RotorWash"
		wash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var leaf := SphereMesh.new()
		leaf.radial_segments = 5
		leaf.rings = 2
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		leaf.material = material
		mm.mesh = leaf
		mm.instance_count = 42
		wash.multimesh = mm
		world.add_child(wash)
		for i in mm.instance_count:
			mm.set_instance_color(i, Color("8a9944").lerp(Color("ffc868"), fmod(i * .413, 1.0)))
	wash.show()
	wash.position = world.extraction
	# Light leaves move out from the rotor in spirals, driven only by the saved clock.
	for i in wash.multimesh.instance_count:
		var t := fposmod(time * (.64 + (i % 4) * .09) + i * .348, 1.0)
		var a := i * 2.4 + t * .68
		var r := 1.7 + t * (3.8 + i % 3)
		var p := Vector3(cos(a) * r - 1.0, 0, sin(a) * r)
		p.y = world.board.layout.height_at(p.x + wash.position.x, p.z + wash.position.z) - wash.position.y + .18 + sin(t * PI) * (.25 + .3 * (i % 4))
		var basis := Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, time * 8.0 + i)
		basis = basis * Basis.from_scale(Vector3(.28, .025, .12) * sin(PI * t) * strength)
		wash.multimesh.set_instance_transform(i, Transform3D(basis, p))

func build() -> void:
	aircraft = Parts.attach(world, "RescueHelicopter", hull())
	main_rotor = Parts.attach(aircraft, "MainRotor", blades())
	main_rotor.position = ROTOR
	main_rotor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sweep := Parts.attach(main_rotor, "BladeSweep", rotor_blur())
	sweep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail_rotor = Parts.attach(aircraft, "TailRotor", main_rotor.mesh)
	tail_rotor.position = TAIL
	tail_rotor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var line := Parts.begin_mesh()
	Parts.tube(line, Vector3.ZERO, Vector3.DOWN, .024, STRIPE)
	cable = Parts.attach(aircraft, "WinchCable", Parts.finish_mesh(line))
	cable.position = HOIST
	var clasp := Parts.begin_mesh()
	Parts.tube(clasp, Vector3.ZERO, Vector3.DOWN * .21, .066, FRAME)
	Parts.tube(clasp, Vector3.DOWN * .06, Vector3.DOWN * .16, .073, STRIPE)
	for i in 7:
		var a := i * PI / 5
		var b := (i + 1) * PI / 5
		var center := Vector3(0, -.32, 0)
		Parts.tube(clasp, center + Vector3(-sin(a), cos(a), 0) * .12, center + Vector3(-sin(b), cos(b), 0) * .12, .027, IVORY)
	hook = Parts.attach(aircraft, "WinchHook", Parts.finish_mesh(clasp))
	var lights := Parts.begin_mesh()
	Parts.box(lights, Vector3(.16, .13, .14), Vector3(-4.88, 1.23, 0), Color("ff471f"))
	Parts.box(lights, Vector3(.11, .12, .15), Vector3(1.14, .04, .87), Color("68ffc6"))
	Parts.box(lights, Vector3(.11, .12, .15), Vector3(1.14, .04, -.87), Color("ff471f"))
	beacon = Parts.attach(aircraft, "PositionLights", Parts.finish_mesh(lights))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon.material_override = material
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp = SpotLight3D.new()
	lamp.name = "Searchlight"
	lamp.position = Vector3(1.48, -.64, 0)
	lamp.light_color = Color("ffedc1")
	lamp.spot_range = 10.0
	lamp.spot_angle = 32
	lamp.spot_angle_attenuation = .82
	lamp.shadow_enabled = false
	aircraft.add_child(lamp)

# The cabin has a sloping split windshield, a high roof and a tapered tail.
# Each cross section describes a ring in the YZ plane along the aircraft's X axis.
static func section(x: float, y: float, h: float, w: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for uv in [Vector2(.66, 1), Vector2(1, .53), Vector2(1, -.46), Vector2(.66, -1),
			Vector2(-.66, -1), Vector2(-1, -.46), Vector2(-1, .53), Vector2(-.66, 1)]:
		points.append(Vector3(x, y + uv.y * h, uv.x * w))
	return points

static func skin(g: SurfaceTool, a: PackedVector3Array, b: PackedVector3Array, paint: Color, canopy := false) -> void:
	for i in range(8):
		var j := (i + 1) % 8
		var quad := PackedVector3Array([a[i], a[j], b[j], b[i]])
		var normal := (a[j] - a[i]).cross(b[j] - a[j]).normalized()
		var tint := paint
		if canopy and i in [0, 1, 5, 6, 7]: tint = GLASS.lightened(.12) if i == 7 else GLASS
		elif i == 3: tint = FRAME
		elif i in [2, 4]: tint = paint.darkened(.18)
		Parts.facet(g, quad, normal, Transform3D.IDENTITY, tint)

static func hull() -> ArrayMesh:
	var g := Parts.begin_mesh()
	var tip := section(-4.88, .39, .09, .075)
	var band := section(-3.96, .35, .13, .12)
	var marking := section(-3.6, .33, .15, .14)
	var root := section(-1.69, .22, .34, .35)
	var rear := section(-1.02, .03, .69, .72)
	var door := section(.61, 0, .75, .86)
	var pilot := section(1.34, -.04, .71, .80)
	var nose := section(2.06, -.28, .38, .51)
	var end := section(2.24, -.35, .20, .31)
	Parts.facet(g, tip, Vector3.LEFT, Transform3D.IDENTITY, PAINT)
	skin(g, tip, band, PAINT)
	skin(g, band, marking, IVORY)
	skin(g, marking, root, PAINT)
	skin(g, root, rear, IVORY)
	skin(g, rear, door, PAINT)
	skin(g, door, pilot, IVORY, true)
	skin(g, pilot, nose, IVORY, true)
	skin(g, nose, end, PAINT)
	Parts.facet(g, end, Vector3.RIGHT, Transform3D.IDENTITY, PAINT)
	for ring in [door, pilot, nose]:
		for i in [5, 6, 7, 0, 1]:
			Parts.beam(g, ring[i], ring[(i + 1) % 8], .064, FRAME)
	Parts.beam(g, pilot[0].lerp(pilot[7], .5), nose[0].lerp(nose[7], .5), .065, FRAME)
	Parts.box(g, Vector3(.54, 1.2, .12), Vector3(-4.67, .62, 0), PAINT, Basis(Vector3.BACK, .36))
	Parts.box(g, Vector3(.56, .16, .14), Vector3(-4.81, .99, 0), STRIPE, Basis(Vector3.BACK, .36))
	Parts.box(g, Vector3(.42, .065, 1.82), Vector3(-4.18, .45, 0), IVORY)
	Parts.tube(g, TAIL, TAIL + Vector3.BACK * .14, .114, FRAME)
	Parts.tube(g, ROTOR, Vector3(-.08, .65, 0), .095, FRAME)
	Parts.tube(g, ROTOR - Vector3.UP * .06, ROTOR + Vector3.UP * .08, .21, IVORY)
	for side in [-1.0, 1.0]:
		# Door panel, contrasting sill, engine cowling, intake and exhaust.
		var hinge := Basis(Vector3.UP, -.085 * side)
		Parts.box(g, Vector3(1.13, 1.05, .04), Vector3(-.1, -.05, .818 * side), FRAME, hinge)
		Parts.box(g, Vector3(1.05, .78, .05), Vector3(-.1, 0, .846 * side), Color("0e2029"), hinge)
		Parts.box(g, Vector3(1.28, .075, .16), Vector3(-.1, -.54, .828 * side), STRIPE, hinge)
		Parts.tube(g, Vector3(-1.11, .75, .35 * side), Vector3(.55, .75, .35 * side), .25, IVORY)
		Parts.tube(g, Vector3(.55, .75, .35 * side), Vector3(.60, .75, .35 * side), .187, FRAME)
		Parts.tube(g, Vector3(-1.33, .76, .35 * side), Vector3(-1.1, .75, .35 * side), .16, FRAME)
		for x in [-.76, -.6, -.44]:
			Parts.box(g, Vector3(.065, .025, .27), Vector3(x, .994, .35 * side), FRAME)
		# Twin landing skids and turned-up tips.
		for x in [-.77, .9]:
			Parts.tube(g, Vector3(x, -.48, .50 * side), Vector3(x, -.98, .9 * side), .046, FRAME)
		Parts.tube(g, Vector3(-1.23, -.98, .90 * side), Vector3(1.47, -.98, .90 * side), .057, FRAME)
		Parts.tube(g, Vector3(1.47, -.98, .90 * side), Vector3(1.76, -.85, .90 * side), .06, STRIPE)
	Parts.beam(g, Vector3(.2, .48, .65), HOIST, .13, FRAME)
	Parts.tube(g, HOIST - Vector3.RIGHT * .14, HOIST + Vector3.RIGHT * .14, .13, STRIPE)
	Parts.tube(g, Vector3(1.48, -.6, 0), Vector3(1.48, -.77, 0), .17, IVORY)
	return Parts.finish_mesh(g)

static func blades() -> ArrayMesh:
	var g := Parts.begin_mesh()
	for i in range(4):
		var spin := Basis(Vector3.UP, i * PI * .5)
		for strip in [[.1, .59, IVORY], [.59, 3.66, FRAME], [3.66, 3.98, STRIPE]]:
			var size := Vector3(strip[1] - strip[0], .045, .146)
			Parts.box(g, size, spin * Vector3((strip[0] + strip[1]) * .5, 0, 0), strip[2], spin)
	return Parts.finish_mesh(g)

# A translucent swept sector behind each blade reduces strobing at 30 Hz.
static func rotor_blur() -> ArrayMesh:
	var g := Parts.begin_mesh()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	g.set_material(mat)
	for blade in 4:
		for step in 10:
			for band in [[.46, 3.67, FRAME], [3.67, 3.95, STRIPE]]:
				for uv in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
					var phase: float = (step + uv.y) / 10.0
					var angle: float = blade * PI * .5 - phase * 1.16
					var width: float = band[uv.x]
					g.set_color(Color(band[2], (1.0 - phase) * .20))
					g.add_vertex(Vector3(cos(angle) * width, -.006, -sin(angle) * width))
	g.index()
	return g.commit()
