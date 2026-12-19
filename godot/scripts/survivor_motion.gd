extends RefCounted
## Small additive poses over the imported clips. Simulation and work clocks stay in Pawn/Worker.
var contact: RefCounted
var gait_weight := 0.0
var bank := 0.0
var turn_velocity := 0.0
var elapsed := 0.0
var gait_phase := 0.0
var settle_weight := 0.0
var reaction := preload("res://scripts/survivor_reactions.gd").new()

func _init(surface_contact: RefCounted) -> void:
	contact = surface_contact

func rotate(name: String, angles: Vector3) -> void:
	var bone: Transform3D = contact.pose(name)
	bone.basis = Basis.from_euler(angles) * bone.basis
	contact.override_pose(name, bone)

func feet() -> Array[Transform3D]:
	return [contact.pose("footL"), contact.pose("footR")]

func plant(previous: Array[Transform3D]) -> void:
	# The pelvis carries the weight shift; ankles retain the authored support/swing arc.
	for i in range(2):
		var side := "L" if i == 0 else "R"
		contact.solve("thigh" + side, "shin" + side, "foot" + side, previous[i].origin, previous[i].basis)

var run_weight := 0.0
var drive := 0.0
var previous_speed := 0.0
var last_steps: Array[Transform3D] = []
var coast_time := 0.0
const SETTLE := .18

static func stride_length(speed: float, carrying: bool) -> float:
	# Distance for a complete left/right cycle. A load shortens the stride.
	return lerpf(1.36, 2.18 if carrying else 2.52, smoothstep(1.5, 5.7, speed))

func reset_stride() -> void:
	last_steps.clear()
	previous_speed = 0
	drive = 0
	bank = 0
	turn_velocity = 0
	run_weight = 0
	gait_weight = 0
	coast_time = 0

func locomotion(action: String, cycle: float, speed: float, dt: float) -> void:
	elapsed += dt
	var moving := action in ["walk", "carry"]
	var carrying := action in ["carry", "carry_idle"]
	var pace := speed if moving else 0.0
	var amount := smoothstep(.05, 2.25, pace)
	var acceleration := (pace - previous_speed) / maxf(dt,.001)
	drive = lerpf(drive,clampf(acceleration / 36.0,-1.0,1.0),1.0-exp(-16.0*dt))
	if not moving and previous_speed > 1.5:
		drive = -.85
		coast_time = SETTLE
	previous_speed = pace
	gait_weight = move_toward(gait_weight, amount, (10.0 if moving else 6.0) * dt)
	run_weight = lerpf(run_weight,smoothstep(1.5,5.7,pace),1.0-exp(-15.0*dt))
	settle_weight = move_toward(settle_weight, 0.0 if moving else 1.0, (10.0 if moving else 6.0) * dt)
	bank = lerpf(bank,clampf(-turn_velocity*.025,-.123,.123) if moving else 0.0,1.0-exp(-10.0*dt))
	turn_velocity = 0.0
	if action not in ["walk", "carry", "idle", "carry_idle"]:
		reset_stride()
		if action == "attack": aim_rifle()
		return
	if moving: gait_phase = cycle * TAU
	var breath := sin(reaction.breath_phase)
	var sprint := reaction.escape * (1.0 - reaction.injury * .55)
	var guarding := reaction.injury * (1.0 if not carrying else .32)
	var gasping := reaction.fatigue * (1.0 - .50 * gait_weight)
	var brace := reaction.alert * (1.0 - .67 * gait_weight)
	var flinch := reaction.hit
	var recoil := flinch * reaction.stagger_side
	var transfer := -sin(gait_phase) * gait_weight
	var drive_side := cos(gait_phase) * gait_weight
	var bob := sin(gait_phase) * sin(gait_phase)
	var run := run_weight * (.65 if carrying else 1.0)
	var planted := feet()
	if moving:
		for i in 2:
			var phase := fposmod(cycle + .5 * i, 1.0)
			var foot := planted[i]
			# Advance the ankle backwards by exactly the distance travelled over
			# mid-stance. Roll off the toe, fold the knee and reach with the heel.
			var stride := stride_length(pace,carrying)
			var travel := (0.25 - phase) * stride
			var reach := lerpf(.34,.414,run_weight)
			var offset := clampf(travel, -reach, reach)
			var lift := .0
			var pitch := .0
			var roll := smoothstep(reach-.09, reach+.095,absf(travel)) * run_weight
			if phase <= .5:
				lift = .029 * roll
				pitch = (.21 if phase > .25 else -.10) * roll
			else:
				var swing := (phase-.5)*2.0
				var arc := sin(PI*swing)
				offset = -reach*cos(PI*smoothstep(0.0,1.0,swing))
				lift = .029*run_weight + arc*(.14 + run*.105) * (1.0+.30*cos(PI*swing))
				lift += arc * (.086*sprint - .046*guarding*float(i))
				pitch = lerpf(.21,-.10,swing)*run_weight + .42*run*arc*cos(PI*swing)
			var anchor := Vector3(-.14 if i==0 else .14,.146,0)
			foot.origin = anchor + Vector3(0,lift,offset) * gait_weight
			foot.basis = Basis(Vector3.RIGHT,pitch*gait_weight) * foot.basis
			planted[i] = foot
		last_steps = planted.duplicate()
		coast_time = 0
	elif coast_time > 0 and last_steps.size() == 2:
		coast_time = maxf(0, coast_time-dt)
		var release := smoothstep(0.0,SETTLE,coast_time)
		for i in 2:
			planted[i] = planted[i].interpolate_with(last_steps[i],release)
	var root: Transform3D = contact.pose("root")
	var moving_y := .874 - .025*run_weight + bob*(.024+.027*run)
	root.origin.y = lerpf(root.origin.y,moving_y,gait_weight) - absf(drive)*.033
	root.origin.x += .037*transfer + .12*bank + .012*settle_weight*sin(elapsed*1.4)
	root.origin.z += .043*drive
	root.origin.y -= .072*flinch + .046*brace + .044*guarding + .013*gasping*(1.0-breath)
	root.origin.x += .039*recoil + .032*guarding
	root.origin.z -= .044*flinch
	root.basis = Basis.from_euler(Vector3(.055*gait_weight+.048*drive,.078*drive_side,-.045*transfer+bank)) * root.basis
	contact.override_pose("root", root)
	var lean := (.035 + (.062 if carrying else .09)*run)*gait_weight + .092*drive
	var fold := .17*sprint + .19*guarding + .14*gasping + .12*brace + .25*flinch
	var chest := (.016 + .075*gasping + .028*reaction.alert) * breath
	var yaw := (-.095 if carrying else -.185)*drive_side - bank*.63 + .24*reaction.glance - .24*recoil
	rotate("spine",Vector3(lean + fold + chest, yaw, .035*transfer - bank*.35 + .16*recoil + .085*guarding))
	rotate("neck",Vector3(-lean*.67 - fold*.63 - chest*.56, -bank*.9 + .052*settle_weight*sin(elapsed*1.15) + .32*reaction.glance, -bank*.24))
	rotate("head",Vector3(-.022*gait_weight-breath*.012 + .11*flinch - .14*reaction.startle, .072*drive_side + .40*reaction.glance, -.017*transfer + .09*recoil))
	if not carrying:
		for side in ["L","R"]:
			var sign_side := 1.0 if side == "L" else -1.0
			# The imported walk swings its arms a quarter cycle after the feet.
			# Aim the upper arm opposite the leading leg and let the hand trail.
			var swing := cos(gait_phase-.22) * sign_side
			var arm := (.38+.29*run+.18*sprint)*swing + .28*run
			aim_arm("upper_arm"+side,"forearm"+side,Vector3(-sign_side*.19,-cos(arm),-sin(arm)),gait_weight)
			var elbow := arm - .49 - run*.77 - .11*sign_side*sin(gait_phase)
			aim_arm("forearm"+side,"hand"+side,Vector3(sign_side*.18,-cos(elbow),-sin(elbow)),gait_weight)
			rotate("forearm"+side,Vector3(-.17*settle_weight,.0,.016*sign_side*breath))
			rotate("upper_arm"+side,Vector3(-.22*brace-.22*flinch,0,-sign_side*(.12*brace+.19*reaction.startle+.12*flinch)))
			rotate("forearm"+side,Vector3(-.54*brace-.28*flinch-.18*sprint,0,0))
		if guarding > .01:
			# The left hand protects the injured flank. Leave both hands free
			# whenever cargo, tools or the rifle own their sockets.
			var hand: Transform3D = contact.pose("handL")
			var target: Vector3 = contact.pose("spine").origin + Vector3(-.075,-.11,.30)
			contact.solve("upper_armL","forearmL","handL",hand.origin.lerp(target,guarding),hand.basis)
	plant(planted)

func aim_rifle() -> void:
	var visual: Node = contact.visual
	if not visual.rifle or not visual.rifle_grip: return
	var t: float = visual.player.current_animation_position
	var kick := smoothstep(0.0,.045,t) * (1.0-smoothstep(.045,.21,t))
	var planted := feet()
	var root: Transform3D = contact.pose("root")
	root.origin.y -= .047
	root.origin.z -= kick*.026
	contact.override_pose("root", root)
	rotate("spine", Vector3(.093 - kick*.055,.19,0))
	rotate("head", Vector3(-.05,-.17,-.085))
	planted[0].origin.z += .115
	planted[1].origin.z -= .10
	plant(planted)
	# Rifle +Z points along the barrel. Work tools use a different grip frame.
	# Solve both wrists from the same stock pose so recoil moves them together.
	var barrel := Basis(Vector3.RIGHT, -.025 - .10*kick)
	var grip: Transform3D = visual.rifle_grip.transform * visual.rifle_rest
	var wrist := Vector3(.123,1.385,.305 - kick*.058)
	contact.solve("upper_armR","forearmR","handR",wrist,barrel * grip.basis.inverse())
	var stock: Transform3D = contact.pose("handR") * grip
	var support := stock * Vector3(-.045,-.024,.152)
	contact.solve("upper_armL","forearmL","handL",support,contact.pose("handL").basis)

func aim_arm(upper: String, lower: String, target: Vector3, weight: float) -> void:
	if weight <= .001: return
	var bone: Transform3D = contact.pose(upper)
	var current: Vector3 = contact.pose(lower).origin - bone.origin
	var goal: Basis = contact.rotate_towards(bone.basis, current, target)
	bone.basis = bone.basis.slerp(goal,weight)
	contact.override_pose(upper,bone)

func work(action: String, phase: float) -> void:
	reset_stride()
	var impact := 0.65 if action == "build" else 1.1
	var windup := 0.48 if action == "build" else (0.72 if action == "mine" else 0.85)
	var end := 0.9 if action == "build" else 1.35
	var load := smoothstep(0.0, windup, phase)
	var strike := smoothstep(windup, impact, phase)
	var recover := smoothstep(impact + 0.025, end, phase)
	var anticipation := load * (1.0 - strike)
	var follow := strike * (1.0 - recover)
	var compact := 0.62 if action == "build" else 1.0
	var planted := feet()
	var step_in := smoothstep(0.0, 0.24, phase)
	var stance := step_in * (1.0 - recover)
	# A short lead-foot step opens a working stance; its lift ends before the strike.
	planted[0].origin += Vector3(-0.028 * stance, 0.038 * sin(step_in * PI) * (1.0 - recover), 0.095 * stance)
	var root: Transform3D = contact.pose("root")
	var drive := 0.75 if action == "build" else 1.0
	root.origin += Vector3((-0.025 * anticipation + 0.022 * follow) * compact, -0.025 * anticipation - 0.030 * follow, 0.018 * follow)
	root.basis = Basis.from_euler(Vector3(0.018 * follow * drive, (-0.075 * anticipation + 0.025 * follow) * compact, -0.022 * anticipation)) * root.basis
	contact.override_pose("root", root)
	# A visible shoulder windup transfers into the hips, then settles after contact.
	var torso_twist := 0.035 if action == "mine" else 0.13
	rotate("spine", Vector3((-0.085 * anticipation + 0.028 * follow) * compact, (-torso_twist * anticipation + 0.035 * follow) * compact, 0.025 * anticipation))
	rotate("neck", Vector3(0.03 * anticipation, 0.10 * anticipation * compact, 0.0))
	rotate("upper_armL", Vector3(-0.045 * anticipation, -0.065 * anticipation, -0.035 * follow))
	plant(planted)
