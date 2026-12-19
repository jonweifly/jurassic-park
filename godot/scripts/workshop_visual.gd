extends Node3D
## Open-front fabrication bay. All moving parts live inside the two-metre plot.
const M = preload("res://scripts/field_machinery.gd")
const G = M.G
# Weathered roof paint: reads at camp zoom without outshining the tents.
const ROOF_EDGE := Color("8a4317")
const ROOF_FASCIA := Color("6e2c17")
const ROOF_MARK := Color("6f6a52")
var head: MeshInstance3D
var beacon: MeshInstance3D
var welding: MeshInstance3D
var parcel: MeshInstance3D
var lamp: OmniLight3D

func _ready() -> void:
	var model: Node3D = $Model
	M.part(model, "Frame", shop_frame)
	M.part(model, "Canopy", shop_roof)
	M.part(model, "Tooling", shop_bench)
	head = M.part(model, "Carriage", shop_carriage)
	beacon = M.indicator(model, "Status", shop_lenses, M.AQUA)
	welding = M.indicator(head, "Filings", M.arc, Color("fff1a3"))
	parcel = M.part(model, "Pickup", shop_case)
	lamp = OmniLight3D.new()
	lamp.position = Vector3(0,1.38,.46)
	lamp.light_color = Color("ffd294")
	lamp.omni_range = 1.84
	lamp.shadow_enabled = false
	add_child(lamp)
	welding.hide()
	parcel.hide()
	lamp.hide()

func refresh(world: Node, data: Dictionary) -> void:
	var job: Dictionary = world.session.outfitting.get("jobs", {}).get(str(data.id), {})
	var online: bool = data.remaining <= 0 and world.session.supply() >= world.session.demand()
	var ready_to_collect: bool = not job.is_empty() and job.remaining <= 0
	var working := online and not job.is_empty() and not ready_to_collect
	# Use the actual job timer, including power stalls, saves and replicated jobs.
	var phase := float(job.get("remaining", 0.0)) * TAU / 2.4
	var travel := sin(phase)
	var lift := smoothstep(.72, 1.0, absf(travel))
	head.position = Vector3(.43 * travel, 1.33 + .11 * lift, .61) if working else Vector3(-.48,1.46,.61)
	parcel.visible = data.remaining <= 0 and ready_to_collect
	beacon.visible = online
	beacon.material_override.albedo_color = M.AQUA if ready_to_collect else (Color("ffb634") if working else Color("ffedbc"))
	var detailed: bool = world.preferences.values.quality > 0 and world.vision.is_visible(data.cell)
	lamp.visible = online and detailed
	lamp.light_energy = (.68 if world.night else .33) + (.18 if working else .0)
	welding.visible = detailed and working and lift < .15
	welding.position = Vector3(0, -.346, 0)
	welding.rotation.y = phase * 3
	welding.scale = Vector3.ONE * (.71 + .27 * cos(phase * 9))

static func shop_frame(g: SurfaceTool) -> void:
	G.box(g, Vector3(1.94,.17,1.91), Vector3(0,.08,0), M.INK)
	for i in 9:
		G.box(g, Vector3(1.88,.07,.194), Vector3(0,.193,-.82 + i*.204), G.END_GRAIN if i%2 else G.WOOD)
	for x in [-.83,.83]:
		for z in [-.77,.26]:
			G.box(g, Vector3(.145,1.6,.15), Vector3(x,.98,z), M.STEEL)
			G.box(g, Vector3(.19,.32,.19), Vector3(x,.34,z), M.INK)
			G.box(g, Vector3(.17,.09,.18), Vector3(x,1.57,z), M.GOLD)
		G.box(g, Vector3(.12,1.25,1.06), Vector3(x,.87,-.25), M.TEAL)
		# External radiator and armoured inspection hatch on each side.
		var side := signf(x)
		G.box(g, Vector3(.06,.5,.77), Vector3(side*.90,1.19,-.26), M.INK)
		for i in 5:
			G.box(g, Vector3(.056,.043,.69), Vector3(side*.945,1.02+.085*i,-.26), M.TRIM, Basis(Vector3.BACK,side*.23))
		G.box(g, Vector3(.10,.49,.77), Vector3(side*.906,.598,-.26), M.JADE)
		G.box(g, Vector3(.032,.07,.53), Vector3(side*.971,.63,-.26), M.CREAM)
		for z in [-.53,.02]:
			G.rivet(g, Vector3(side*.957,.44,z), Vector3.RIGHT * side)
		G.beam(g, Vector3(x,1.29,.25), Vector3(x,1.70,.62), .082, G.END_GRAIN)
	G.box(g, Vector3(1.63,1.53,.12), Vector3(0,.98,-.77), M.TEAL)
	for y in [.41, .95, 1.53]:
		G.box(g, Vector3(1.69,.075,.095), Vector3(0,y,-.86), M.STEEL)
	G.box(g, Vector3(1.65,1.31,.24), Vector3(0,.87,-.01), M.INK)
	for i in 13:
		G.box(g, Vector3(.105,1.06,.03), Vector3((i-6)*.121,1.03,.118), G.WOOD if i%3 else Color("916339"))

static func shop_roof(g: SurfaceTool) -> void:
	# Single pitched sheet with raised seams, a painted gear and a guarded flue.
	var roof := Basis(Vector3.RIGHT,.18)
	var hub := Vector3(0,1.95,-.11)
	G.box(g, Vector3(1.98,.16,1.71), hub, M.INK, roof)
	G.box(g, Vector3(1.94,.077,1.68), hub + roof.y*.10, M.TEAL, roof)
	for side in [-1,1]:
		G.box(g, Vector3(.105,.14,1.71),hub + roof * Vector3(.94*side,.103,0),ROOF_EDGE,roof)
		for x in [.55,.78]:
			G.box(g,Vector3(.033,.039,1.62),hub + roof * Vector3(x*side,.147,0),M.JADE,roof)
	G.box(g, Vector3(1.88,.15,.13), hub + roof * Vector3(0,.027,.833), ROOF_FASCIA, roof)
	G.box(g, Vector3(1.22,.065,.14), Vector3(0,1.673,.68), M.STEEL)
	var mark := hub + roof * Vector3(.022,.154,.09)
	M.ring(g,mark,.335,.158,.026,ROOF_MARK,24,roof)
	for i in 8:
		var spoke := roof * Basis(Vector3.UP,TAU*i/8)
		G.box(g,Vector3(.14,.024,.144),mark+spoke.x*.358,ROOF_MARK,spoke)
	var base := Vector3(-.665,1.99,-.51)
	for pitch in [[.0,.24,.184,M.INK],[.24,.53,.119,M.STEEL],[.31,.36,.134,M.GOLD],[.53,.58,.172,M.INK],[.58,.68,.086,M.TRIM],[.68,.74,.184,M.STEEL]]:
		G.tube(g, base + Vector3.UP*pitch[0], base + Vector3.UP*pitch[1], pitch[2], pitch[3])
	for x in [.43,.7]:
		G.tube(g, Vector3(x,1.74,-.61), Vector3(x,2.045,-.61), .064, M.TRIM)
	G.tube(g, Vector3(.43,2.045,-.61), Vector3(.7,2.045,-.61), .064, M.TRIM)

static func shop_bench(g: SurfaceTool) -> void:
	# Drawers, machine bed, a horizontal rail and hanging spanners.
	G.box(g, Vector3(1.74,.64,.68), Vector3(0,.54,.52), M.STEEL)
	for side in [-1,1]:
		for i in 3:
			var at := Vector3(side*.415,.35+i*.193,.87)
			G.box(g, Vector3(.775,.169,.08), at, M.TEAL if i < 2 else M.JADE)
			G.box(g, Vector3(.26,.035,.051), at+Vector3(0,.03,.053), M.CREAM)
	G.box(g, Vector3(1.87,.09,.83),Vector3(0,.864,.548),G.END_GRAIN)
	G.box(g, Vector3(1.29,.072,.38),Vector3(0,.932,.63),M.TRIM)
	for i in 9:
		G.box(g,Vector3(.054,.016,.33),Vector3((i-4)*.132,.975,.63), M.STEEL)
	for i in 4:
		var x := i * .255 - .4
		G.tube(g,Vector3(x,1.1,.17),Vector3(x,1.41,.17),.031,M.TRIM)
		M.ring(g,Vector3(x,1.41,.17),.075,.034,.05,M.CREAM,8,Basis(Vector3.RIGHT,PI*.5))
		G.box(g,Vector3(.108,.067,.064),Vector3(x,1.087,.17),M.TRIM)
	for x in [-.748,.748]:
		G.box(g,Vector3(.134,.66,.22),Vector3(x,1.231,.57),M.STEEL)
		G.box(g,Vector3(.105,.32,.06),Vector3(x,1.212,.684),M.GOLD)
		G.box(g,Vector3(.197,.092,.32),Vector3(x,.952,.581),M.INK)
	for y in [1.405,1.528]:
		G.tube(g,Vector3(-.744,y,.58),Vector3(.744,y,.58),.035,M.TRIM)

static func shop_carriage(g: SurfaceTool) -> void:
	G.box(g,Vector3(.29,.286,.24),Vector3(0,.045,0),M.INK)
	G.box(g,Vector3(.286,.205,.184),Vector3(0,-.023,.094),M.GOLD)
	G.box(g,Vector3(.175,.05,.044),Vector3(0,-.012,.19),M.STEEL)
	G.tube(g,Vector3(0,-.112,0),Vector3(0,-.25,0),.083,M.STEEL)
	G.tube(g,Vector3(0,-.23,0),Vector3(0,-.30,0),.058,G.END_GRAIN)
	G.tube(g,Vector3(0,-.30,0),Vector3(0,-.343,0),.026,M.INK)

static func shop_lenses(g: SurfaceTool) -> void:
	G.box(g,Vector3(1.12,.048,.074),Vector3(0,1.669,.723),Color.WHITE)
	for x in [-.748,.748]:
		G.box(g,Vector3(.068,.076,.022),Vector3(x,1.206,.72),Color.WHITE)

static func shop_case(g: SurfaceTool) -> void:
	G.box(g,Vector3(.70,.29,.38),Vector3(.19,1.13,.615),M.TEAL)
	G.box(g,Vector3(.73,.09,.42),Vector3(.19,1.285,.615),M.GOLD)
	for x in [-.038,.42]:
		G.box(g,Vector3(.066,.36,.438),Vector3(x,1.158,.615),M.INK)
		G.box(g,Vector3(.075,.088,.028),Vector3(x,1.252,.839),M.CREAM)
