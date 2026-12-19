extends RefCounted
## Visual signals only. No stamina cost, additional visibility, or changes to orders.
var last_health := -1.0
var impact_time := 1.0
var hit := 0.0
var injury := 0.0
var fatigue := 0.0
var exertion := 0.0
var alert := 0.0
var glance := 0.0
var escape := 0.0
var breath_phase := 0.0
var startle := 0.0
var scan_in := 0.0
var threat := Vector3.INF
var calm_time := 2.0
var stagger_side := 1.0

func reset() -> void:
	last_health = -1.0
	impact_time = 1.0
	hit = 0
	injury = 0
	fatigue = 0
	exertion = 0
	alert = 0
	glance = 0
	escape = 0
	startle = 0
	scan_in = 0
	threat = Vector3.INF
	calm_time = 2.0

func scan(w: Node, pawn: Node3D) -> Vector3:
	var nearest := 10.0 * 10.0
	var point := Vector3.INF
	for d in w.dinosaurs:
		if not is_instance_valid(d) or d.health <= 0 or not d.is_visible_in_tree(): continue
		var distance: float = d.position.distance_squared_to(pawn.position)
		if distance >= nearest or not w.vision.is_visible(w.board.cell_at(d.position)): continue
		nearest = distance
		point = d.position
	return point

func update(pawn: Node3D, speed: float, dt: float) -> void:
	if pawn.health <= 0 or pawn.is_sheltered():
		reset()
		return
	var w := pawn.get_parent()
	var live: bool = w != null and w.has_method("survivors") and w.started
	scan_in -= dt
	if live and scan_in <= 0:
		scan_in = .10
		threat = scan(w, pawn)
	elif not live:
		threat = Vector3.INF
	var danger := 0.0
	var look := 0.0
	if threat.is_finite():
		var local: Vector3 = pawn.visual.model.global_basis.inverse() * (threat - pawn.position)
		danger = 1.0 - smoothstep(4.0,10.0,local.length())
		look = clampf(atan2(local.x,local.z),-.93,.93) * danger
	if danger > .18:
		if calm_time > 1.0: startle = 1.0
		calm_time = 0
	else: calm_time += dt
	startle = move_toward(startle,0.0,dt * 2.2)
	alert = lerpf(alert,danger,1.0-exp(-dt*(9.0 if danger > alert else 4.0)))
	glance = lerpf(glance,look,1.0-exp(-dt*9.5))
	if last_health > pawn.health + .01:
		impact_time = 0.0
		stagger_side = (1.0 if look >= 0 else -1.0) if danger > .1 else -stagger_side
	last_health = pawn.health
	impact_time += dt
	hit = smoothstep(0.0,.065,impact_time) * (1.0-smoothstep(.065,.43,impact_time))
	var hurt := 1.0 - smoothstep(.18,.56,pawn.health / maxf(1,pawn.max_health))
	injury = lerpf(injury,hurt,1.0-exp(-dt*6.0))
	# Exertion is accumulated only while actually travelling. Let it fade on rest.
	var effort := smoothstep(1.2,4.6,speed)
	var rate := (.36 if pawn.carrying else .185) * effort - .235 * (1.0 - effort)
	exertion = clampf(exertion + dt*rate,0,1)
	fatigue = smoothstep(.12,.92,exertion)
	breath_phase = fmod(breath_phase + dt*(2.7 + 3.3*fatigue + 2.3*alert), TAU)
	var fleeing: bool = live and w.order == "move" and w.order_target == w.extraction and w.extraction_feedback.available()
	escape = lerpf(escape,effort if fleeing and not pawn.carrying else 0.0,1.0-exp(-dt*8.0))
