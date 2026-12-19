extends Node3D
## Field-service drone. The root follows the authoritative route; only its rig hovers.
const M = preload("res://scripts/field_machinery.gd")
const G = M.G
var body: MeshInstance3D
var fans: Array[MeshInstance3D] = []
var eyes: MeshInstance3D
var arm: MeshInstance3D
var torch: MeshInstance3D
var spark: MeshInstance3D
var last_time := -1.0
var heading := 0.0

func _ready() -> void:
	body = M.part(self, "Hull", drone_hull)
	eyes = M.indicator(body, "Optics", drone_lenses, M.AQUA)
	for x in [-.49,.49]:
		var fan := M.part(body,"Impeller", drone_rotor)
		fan.position = Vector3(x,.092,0)
		fans.append(fan)
	arm = M.part(body, "Slide", drone_arm)
	torch = M.part(body, "Torch", drone_torch)
	spark = M.indicator(torch, "Arc", M.arc, Color("adffff"))
	spark.hide()

func pose(at: Vector3, powered: bool, target: Vector3, clock: float, index: int, detail: bool, half := Vector2(.91, .91)) -> void:
	var dt := clampf(clock - last_time, 0, .25) if last_time >= 0 else 0.0
	var travel := at - position
	last_time = clock
	position = at
	var welding := powered and target.is_finite()
	var aim := target - at if welding else travel
	var moving := dt > 0 and travel.length_squared() > .000001 and travel.length_squared() < 1.5
	if welding or moving: heading = atan2(aim.x, aim.z)
	rotation.y = lerp_angle(rotation.y, heading, 1.0 - exp(-dt * 14.0))
	var phase := clock * 3.8 + index * 2.1
	var hover := .95 + .044 * sin(phase) if powered else .53
	body.position.y = lerpf(body.position.y,hover,1.0 - exp(-dt * 9.0)) if dt > 0 else hover
	body.rotation.x = lerpf(body.rotation.x,.138 if moving else 0.0,1.0 - exp(-dt * 10.0))
	if powered:
		fans[0].rotation.y += dt * 22
		fans[1].rotation.y -= dt * 22
	eyes.visible = powered
	var aligned := welding and absf(angle_difference(rotation.y, heading)) < .22
	eyes.material_override.albedo_color = Color("ffbd50") if aligned else M.AQUA
	# Telescoping tool ends on the near wall of the target's footprint, even diagonally.
	var reach := .425
	if aligned:
		var distance := Vector2(aim.x, aim.z).length()
		var edge := distance * minf(half.x / maxf(.001, absf(aim.x)), half.y / maxf(.001, absf(aim.z)))
		reach = clampf(distance - edge + .03, .425, 2.0)
	var pivot := Vector3(0,-.346,.145)
	var end := Vector3(0,-.265 + .055 * sin(phase*2) if aligned else -.356, reach)
	var pitch := -atan2(end.y - pivot.y, end.z - pivot.z)
	arm.position = pivot
	arm.rotation.x = pitch
	arm.scale.z = pivot.distance_to(end) - .152
	torch.position = end
	torch.rotation.x = pitch
	spark.visible = aligned and detail
	spark.rotation.z = phase * 4
	spark.scale = Vector3.ONE * (.7 + .25 * sin(phase * 6.0))

static func drone_hull(g: SurfaceTool) -> void:
	# Sloped shell, wraparound dark face plate and top-mounted service stripe.
	G.chamfered_box(g,Vector3(.59,.394,.69),Vector3(0,.016,0),M.INK,Basis.IDENTITY,.091)
	G.chamfered_box(g,Vector3(.641,.32,.566),Vector3(0,.09,-.052),M.GOLD,Basis.IDENTITY,.074)
	G.chamfered_box(g,Vector3(.562,.21,.187),Vector3(0,.059,.286),M.STEEL,Basis.IDENTITY,.046)
	G.chamfered_box(g,Vector3(.504,.174,.122),Vector3(0,.061,.335),Color("0a1922"),Basis.IDENTITY,.042)
	G.chamfered_box(g,Vector3(.57,.116,.337),Vector3(0,.189,.09),M.CREAM,Basis.IDENTITY,.045)
	G.box(g,Vector3(.132,.018,.346),Vector3(0,.249,.094),M.RED)
	for i in 5:
		G.box(g,Vector3(.042,.02,.113),Vector3((i-2)*.071,.25,-.187),M.STEEL)
	# Armoured rotor ducts and swept landing skids.
	for side in [-1,1]:
		var axis := Vector3(side*.49,.09,0)
		G.box(g,Vector3(.246,.105,.14),Vector3(side*.316,.03,0),M.STEEL)
		M.ring(g,axis,.237,.17,.123,M.INK)
		M.ring(g,axis+Vector3.UP*.04,.243,.175,.085,M.GOLD)
		M.ring(g,axis+Vector3.UP*.09,.225,.179,.021,M.CREAM)
		for z in [-.115,.115]:
			G.beam(g,Vector3(side*.292,.11,z),Vector3(side*.448,.11,z*1.75),.039,M.STEEL)
			G.beam(g,Vector3(side*.168,-.117,z),Vector3(side*.246,-.345,z*1.41),.047,M.STEEL)
		G.box(g,Vector3(.067,.054,.48),Vector3(side*.246,-.35,0),M.INK)
		G.box(g,Vector3(.07,.06,.10),Vector3(side*.246,-.335,.25),M.GOLD,Basis(Vector3.RIGHT,-.32))
		G.box(g,Vector3(.123,.095,.061),Vector3(side*.164,.04,-.344),M.RED)
		G.tube(g,Vector3(side*.052,-.193,.025),Vector3(side*.112,-.193,.025),.078,M.GOLD)
	G.beam(g,Vector3(0,-.145,0),Vector3(0,-.346,.145),.106,M.STEEL)
	G.tube(g,Vector3(-.092,-.346,.145),Vector3(.092,-.346,.145),.074,M.GOLD)
	G.tube(g,Vector3(.196,.205,-.218),Vector3(.212,.42,-.24),.016,M.INK)
	G.tube(g,Vector3(.212,.39,-.24),Vector3(.212,.457,-.24),.03,M.RED)

static func drone_lenses(g: SurfaceTool) -> void:
	for x in [-.106,.106]:
		G.chamfered_box(g,Vector3(.067,.10,.023),Vector3(x,.063,.40),Color.WHITE,Basis.IDENTITY,.011)
	G.box(g,Vector3(.151,.025,.024),Vector3(0,.007,-.347),Color.WHITE)

static func drone_rotor(g: SurfaceTool) -> void:
	for i in 5:
		var angle := Basis(Vector3.UP,i*TAU/5)
		G.box(g,Vector3(.136,.018,.055),angle.x*.102,M.TRIM,angle * Basis(Vector3.RIGHT,.24))
	G.tube(g,Vector3.DOWN*.045,Vector3.UP*.044,.056,M.STEEL)
	G.tube(g,Vector3.UP*.044,Vector3.UP*.067,.031,M.GOLD)

static func drone_arm(g: SurfaceTool) -> void:
	for x in [-.034,.034]:
		G.tube(g,Vector3(x,0,0),Vector3(x,0,1),.024,M.TRIM)

static func drone_torch(g: SurfaceTool) -> void:
	G.tube(g,Vector3.FORWARD*.185,Vector3.FORWARD*.096,.064,M.INK)
	G.tube(g,Vector3.FORWARD*.149,Vector3.FORWARD*.064,.054,M.RED)
	G.tube(g,Vector3.FORWARD*.07,Vector3.ZERO,.029,G.END_GRAIN)
