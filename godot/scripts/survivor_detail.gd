extends Node3D
## Local tailoring for the expedition rig. Build one shared mesh without
## touching the imported GLB, bone hierarchy, work sockets or original atlas.
const SKIN := Color("cd9067")
const GLOVE := Color("594330")
const TRIM := Color("966638")
const FATIGUES := Color("425f4f")
const RUBBER := Color("323c33")
const LINEN := Color("b9a581")
static var tailored: ArrayMesh
static var palms: Array[ArrayMesh] = []
var hands: Array[MeshInstance3D] = []
var grip := false
var supporting := false
var palm_rest := Transform3D.IDENTITY

static func attach(visual: Node, rig: Skeleton3D) -> Node3D:
	var actor := rig.get_node_or_null("Survivor_Surface") as MeshInstance3D
	if not visual.work_equipment or not actor or not actor.skin or not actor.mesh: return null
	if rig.has_node("SurvivorDetail"): return rig.get_node("SurvivorDetail")
	if not tailored:
		var ids := {}
		for i in actor.skin.get_bind_count(): ids[str(actor.skin.get_bind_name(i))] = i
		for bone in ["head","upper_armL","upper_armR","forearmL","forearmR","handL","handR","thighL","thighR","shinL","shinR"]:
			if not ids.has(bone): return null
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = .88
		mat.metallic_specular = .22
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		tailored = _tailor(actor.mesh, ids, mat)
		for closed in [false,true]:
			for side in [-1,1]:
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				st.set_material(mat)
				_hand(st, side, closed)
				st.generate_normals()
				palms.append(st.commit())
	actor.mesh = tailored
	var detail := new()
	detail.name = "SurvivorDetail"
	rig.add_child(detail)
	for bone in ["handL","handR"]:
		var socket := BoneAttachment3D.new()
		socket.name = bone + "_glove"
		detail.add_child(socket)
		socket.set_use_external_skeleton(true)
		socket.set_external_skeleton(socket.get_path_to(rig))
		socket.bone_name = bone
		var hand := MeshInstance3D.new()
		hand.mesh = palms[detail.hands.size()]
		hand.transform = rig.get_bone_global_rest(rig.find_bone(bone)).affine_inverse()
		if bone == "handL": detail.palm_rest = hand.transform
		socket.add_child(hand)
		detail.hands.append(hand)
	return detail

func set_action(action: String) -> void:
	if supporting != (action == "attack"):
		supporting = action == "attack"
		# Roll the support palm under the stock instead of through the barrel.
		hands[0].transform = Transform3D(Basis(Vector3.RIGHT,.80),Vector3.ZERO) * palm_rest if supporting else palm_rest
	var holding := action in ["build","chop","mine","attack","carry","carry_idle"]
	if grip == holding: return
	grip = holding
	for i in hands.size(): hands[i].mesh = palms[i + (2 if holding else 0)]

static func _tailor(source: Mesh, ids: Dictionary, mat: Material) -> ArrayMesh:
	# Identify the original features by atlas swatch and skin group, never by
	# triangle ordering. Keep ears, headset, hat, animated limbs, soles and gear.
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	var replaced := PackedByteArray()
	replaced.resize(points.size())
	for i in points.size():
		var p := points[i]
		var bone := bones[i * 4]
		var swatch := floori(uv[i].x * 4) + 4 * floori(uv[i].y * 4)
		if bone == ids.handL or bone == ids.handR:
			replaced[i] = 1
		elif bone == ids.head:
			# Match the ear ellipsoid while excluding the temple ring at z=0.
			var ear := absf(p.x) > .105 and absf(p.z) < .026 and p.y > 1.69 and p.y < 1.81 and absf(p.y-1.73) > .001
			if swatch in [1,15] or (swatch == 7 and p.y > 1.76) or (swatch == 14 and not ear):
				replaced[i] = 1
		elif bone in [ids.shinL,ids.shinR,ids.thighL,ids.thighR] and swatch == 13:
			# Fuller trouser legs and calves taper into the boot collars.
			var center := Vector3(.14 * signf(p.x),p.y,0)
			points[i] = center + (p-center) * (1.0 + .105 * smoothstep(.0,.18,p.y) * (1.0 - smoothstep(.62,.94,p.y)))
		elif bone in [ids.upper_armL,ids.upper_armR] and swatch == 12:
			replaced[i] = 1
		elif bone in [ids.forearmL, ids.forearmR] and swatch == 14:
			var center := Vector3(signf(p.x) * (.40 - (p.y-.94)*.13),p.y,.05 - (p.y-.94)*.15)
			points[i] = center + (p-center)*1.09
	for k in range(0, indices.size(), 3):
		if replaced[indices[k]] and replaced[indices[k+1]] and replaced[indices[k+2]]: continue
		for n in 3: keep.append(indices[k+n])
	arrays[Mesh.ARRAY_INDEX] = keep
	arrays[Mesh.ARRAY_VERTEX] = points
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0,source.surface_get_material(0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	_bind(st,ids.head)
	_face(st)
	for side in [-1,1]: _clothes(st,side,ids)
	st.generate_normals()
	st.commit(result)
	return result

static func _bind(st: SurfaceTool, first: int, second: int = 0, weight: float = 0) -> void:
	st.set_bones(PackedInt32Array([first,second,0,0]))
	st.set_weights(PackedFloat32Array([1.0-weight,weight,0,0]))

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	# Compatibility renderer converts StandardMaterial3D vertex colours at draw time.
	st.set_color(tint)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

# Rings run from bottom to top. Optional skew introduces oblique cloth folds.
static func _loft(st: SurfaceTool, rows: Array, tint: Color, count: int = 10, skew: float = 0) -> void:
	var prev := PackedVector3Array()
	for k in rows.size():
		var row: Array = rows[k]
		var ring := PackedVector3Array()
		for i in count:
			var a := i * TAU / count
			var p := Vector3(row[0]+sin(a)*row[3],row[1]+sin(a+.62*k)*skew,row[2]+cos(a)*row[4])
			ring.append(p)
		if k == 0 or k == rows.size()-1:
			for i in range(1,count-1):
				if k == 0: _tri(st,ring[0],ring[i],ring[i+1],tint)
				else: _tri(st,ring[0],ring[i+1],ring[i],tint)
		if k > 0:
			var shade: Color = row[5] if row.size() > 5 else tint
			for i in count:
				var j := (i+1) % count
				_tri(st,prev[i],ring[i],ring[j],shade)
				_tri(st,prev[i],ring[j],prev[j],shade)
		prev = ring

static func _oval(st: SurfaceTool, p: Vector3, r: Vector3, tint: Color, count: int = 8) -> void:
	var rows := []
	for j in 5:
		var a := -1.37 + .685 * j
		rows.append([p.x,p.y + r.y*sin(a),p.z,r.x*cos(a),r.z*cos(a)])
	_loft(st, rows, tint, count)

static func _face(st: SurfaceTool) -> void:
	# Broad cheek bones, inset brow, a tapered jaw and sun-darkened stubble.
	_loft(st, [[0,1.601,.049,.065,.075],
		[0,1.628,.03,.094,.111,Color("91614a")],
		[0,1.655,.02,.107,.121,Color("ad7656")],
		[0,1.690,.016,.124,.127,Color("c28058")],
		[0,1.735,.013,.139,.138],
		[0,1.758,.009,.138,.131],
		[0,1.79,.003,.135,.13],
		[0,1.813,.005,.132,.137],
		[0,1.866,-.006,.129,.126],
		[0,1.886,-.016,.101,.106]],SKIN,16)
	_loft(st, [[0,1.709,.146,.023,.014],[0,1.726,.154,.029,.028],
		[0,1.747,.154,.019,.021],[0,1.797,.125,.016,.015]],Color("ca865f"),8)
	for side in [-1,1]:
		var x: float = side * .061
		_oval(st, Vector3(x,1.77,.119),Vector3(.031,.012,.015), Color("dbc69e"))
		_oval(st, Vector3(x,1.772,.130),Vector3(.012,.012,.008),Color("2d2721"))
		_oval(st, Vector3(x-.004,1.776,.138),Vector3(.003,.003,.002),Color("fff6d4"),5)
		_loft(st, [[x,1.788,.121,.027,.008],[x,1.795,.12,.041,.014],[x,1.801,.116,.029,.010]],Color("513424"),8,.004*side)
		_oval(st,Vector3(.019*side,1.718,.166),Vector3(.009,.004,.005),Color("8a4a34"),6)
	_oval(st,Vector3(0,1.681,.14),Vector3(.040,.004,.006),Color("66392d"))
	_oval(st,Vector3(0,1.674,.14),Vector3(.029,.005,.005),Color("c17a57"))

static func _clothes(st: SurfaceTool, s: int, ids: Dictionary) -> void:
	var side := "L" if s < 0 else "R"
	_bind(st,ids["upper_arm"+side])
	_loft(st, [[s*.355,1.261,.01,.086,.089],[s*.349,1.29,.006,.102,.101],
		[s*.348,1.301,.008,.093,.094,Color("a28f6e")],
		[s*.344,1.321,.006,.102,.108],[s*.319,1.385,0,.107,.11],
		[s*.295,1.438,0,.111,.113],[s*.282,1.475,0,.094,.101],
		[s*.27,1.492,0,.063,.068]],LINEN,12,s*.012)
	_bind(st,ids["forearm"+side])
	_loft(st, [[s*.399,.938,.049,.05,.051],[s*.396,.958,.047,.059,.059,TRIM],
		[s*.39,1.00,.041,.067,.067],[s*.39,1.008,.041,.064,.065,TRIM]],GLOVE,10,.005*s)
	_bind(st,ids["thigh"+side],ids["shin"+side],.14)
	var x := .14*s
	_loft(st, [[x,.61,.008,.1,.11],[x,.643,.012,.117,.116],
		[x,.657,.01,.107,.114,Color("324439")],[x,.684,.01,.115,.119]],FATIGUES,12,.013*s)
	_bind(st,ids["thigh"+side],ids["shin"+side],.5)
	_loft(st,[[x,.487,.093,.054,.022],[x,.519,.103,.084,.032],[x,.586,.101,.084,.033],
		[x,.615,.092,.068,.022]],RUBBER,8)
	_bind(st,ids["shin"+side])
	_loft(st, [[x,.151,0,.088,.089],[x,.225,0,.089,.089],[x,.238,0,.093,.094,TRIM],
		[x,.261,0,.093,.094],[x,.267,0,.089,.088,TRIM]],GLOVE)
	_loft(st, [[x,.26,0,.080,.085],[x,.283,0,.096,.097],[x,.30,0,.089,.088],
		[x,.317,0,.093,.093],[x,.35,0,.09,.092]],FATIGUES,12,.009*s)

static func _hand(st: SurfaceTool, side: int, closed: bool) -> void:
	var x := .40*side
	_loft(st, [[x,.851,.059,.030,.053],[x,.872,.059,.042,.06],
		[x,.913,.051,.043,.055],[x,.96,.048,.042,.043]],GLOVE,9)
	# Separate, unequal finger lengths and a thumb folded towards the index.
	for i in 4:
		var z := .017 + .028*i
		var length: float = [.047,.062,.072,.066][i]
		var curl := .057 if closed else .024
		var y := .86 - length*(.40 if closed else 1.0)
		_loft(st, [[x-curl*side,y,z,.011,.01],[x-.58*curl*side,y+.014,z,.016,.013],
			[x-.006*side,.85,z,.016,.013],[x,.872,z,.016,.013]],SKIN,6)
	_loft(st, [[x-.048*side,.857,.070,.016,.016],[x-.04*side,.877,.098,.019,.021],
		[x-.018*side,.914,.083,.022,.02]],SKIN,7)
