extends RefCounted
## Expedition gear in survivor.glb local rest coordinates. Each bone uses one
## vertex-coloured surface. Only the rendered skeleton drives these accessories.
const WEBBING := Color("483b2a")
const LEATHER := Color("744c2d")
const CANVAS := Color("bc8541")
const BRASS := Color("e3b969")

static func attach(visual: Node, rig: Skeleton3D) -> Node3D:
	if not visual.work_equipment or rig.find_bone("head") < 0 or rig.find_bone("spine") < 0:
		return null
	var kit := Node3D.new()
	kit.name = "FieldKit"
	rig.add_child(kit)
	var fabric := StandardMaterial3D.new()
	fabric.vertex_color_use_as_albedo = true
	fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	fabric.roughness = .9
	for joint in ["head", "spine"]:
		var socket := BoneAttachment3D.new()
		socket.name = "Hatband" if joint == "head" else "TrailPack"
		kit.add_child(socket)
		socket.set_use_external_skeleton(true)
		socket.set_external_skeleton(socket.get_path_to(rig))
		socket.bone_name = joint
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		if joint == "head":
			_hat(surface)
		else:
			_neckerchief(surface)
			_pack(surface)
		surface.set_material(fabric)
		surface.generate_normals()
		var mesh := MeshInstance3D.new()
		mesh.mesh = surface.commit()
		mesh.transform = rig.get_bone_global_rest(rig.find_bone(joint)).affine_inverse()
		socket.add_child(mesh)
	return kit

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	st.set_color(color.srgb_to_linear())
	for point in [a,b,c,a,c,d]:
		st.add_vertex(point)

static func _ring(angle: float, radius: float, y: float) -> Vector3:
	return Vector3(sin(angle) * radius, y, cos(angle) * radius * .94 - .01)

static func _hat(st: SurfaceTool) -> void:
	# Leather cinch follows the tapered green crown above the wide brim.
	for i in 16:
		var a := i * TAU / 16
		var b := (i + 1) * TAU / 16
		_quad(st, _ring(a,.167,1.882), _ring(a,.152,1.926), _ring(b,.152,1.926), _ring(b,.167,1.882), LEATHER)
		_quad(st, _ring(a,.153,1.918), _ring(a,.151,1.929), _ring(b,.151,1.929), _ring(b,.153,1.918), CANVAS)
		if i == 2:
			_quad(st, _ring(a,.17,1.888), _ring(a,.157,1.924), _ring(b,.157,1.924), _ring(b,.17,1.888), BRASS)
	# Short hair shapes the nape without covering the earpiece or cheek.
	for i in range(4,12):
		var a := i * TAU / 16
		var b := (i + 1) * TAU / 16
		_quad(st, _ring(a,.145,1.869), _ring(b,.145,1.869), _ring(b,.143,1.767), _ring(a,.143,1.767), Color("3c3027"))
		var h := 1.698 + absf(i - 7.5) * .016
		_quad(st, _ring(a,.143,1.767), _ring(b,.143,1.767), _ring(b,.135,h+.008), _ring(a,.135,h-.01), Color("4e3827"))

static func _neckerchief(st: SurfaceTool) -> void:
	# An asymmetric bib in front of the existing collar, with a short folded edge.
	var previous: Array[Vector3] = []
	for i in 17:
		var a := i * TAU / 16
		var front := pow(maxf(cos(a),0),2.0)
		var edge := _ring(a,.191,1.511 - front * front * .092 + sin(a)*.014)
		edge.z += front * .094
		var fold := _ring(a,.171,1.541 - front * .022)
		fold.z += front * .111
		var points: Array[Vector3] = [
			_ring(a,.099,1.598 + sin(a)*.009),
			_ring(a,.155,1.568 + cos(a+.8)*.012),
			fold,
			edge.lerp(fold,.18) + Vector3(0,0,front*.004),
			edge
		]
		if i > 0:
			var colors := [Color("e18b48"), Color("bc5730"), Color("bc4724"), Color("ef9951")]
			for j in 4:
				_quad(st, previous[j], previous[j+1], points[j+1], points[j], colors[j])
		previous = points

static func _pack(st: SurfaceTool) -> void:
	# Shoulder webbing terminates above the armour sockets. The rolled canvas
	# stays inside the width of the old pack to leave room for the rifle.
	for side in [-1.0, 1.0]:
		var line := [
			Vector3(side*.177,1.381,.202),Vector3(side*.19,1.49,.184),
			Vector3(side*.192,1.536,.088),Vector3(side*.188,1.532,-.102),
			Vector3(side*.16,1.46,-.239)]
		for i in line.size()-1:
			var w := Vector3(.033,0,0)
			_quad(st, line[i]-w,line[i+1]-w,line[i+1]+w,line[i]+w,WEBBING)
		_quad(st,Vector3(side*.186-.036,1.413,.202),Vector3(side*.186-.036,1.449,.199),
			Vector3(side*.186+.036,1.449,.199),Vector3(side*.186+.036,1.413,.202),BRASS)
		var x: float = side * .108
		for i in 2:
			var y := 1.21 + i * .135
			var z := -.316 - i * .02
			_quad(st, Vector3(x-.018,y,z), Vector3(x+.018,y,z),
				Vector3(x+.018,y+.135,z-.02), Vector3(x-.018,y+.135,z-.02), WEBBING)
	var sections := [-.187,-.172,-.132,-.09,.09,.132,.172,.187]
	var radii := [.051,.074,.078,.078,.078,.078,.074,.051]
	for i in 10:
		var angle := i * TAU / 10
		var a := Vector3(0, sin(angle), cos(angle))
		var b := Vector3(0, sin(angle + TAU/10), cos(angle + TAU/10))
		for j in sections.size()-1:
			var start := Vector3(sections[j],1.492,-.262)
			var end := Vector3(sections[j+1],1.492,-.262)
			var tone := WEBBING if j == 2 or j == 4 else CANVAS
			_quad(st,start+a*radii[j],end+a*radii[j+1],end+b*radii[j+1],start+b*radii[j],tone)
			if j == 0 or j == sections.size()-2:
				var cap := start if j == 0 else end
				st.set_color(LEATHER.srgb_to_linear())
				for point in [cap,cap+.051*a,cap+.051*b]: st.add_vertex(point)
