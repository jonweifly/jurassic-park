extends RefCounted
## Authored standard-mode pacing; local dinosaur perception remains authoritative.
const Run = preload("res://scripts/island_run.gd")
const Hard = preload("res://scripts/hard_difficulty.gd")
var world: Node

func _init(owner_world: Node) -> void:
	world = owner_world

func configure() -> void:
	world.spawn_clocks.assign([{ "period": 95.0, "next": 100.0, "species": ["small_raptor"] }])

func configure_hard() -> void:
	world.spawn_clocks.assign([{"period": 100.0, "next": 100.0, "species": ["small_raptor"], "pressure": 0.0, "health_multiplier": 1.0, "wave": 0}])

func update_hard() -> void:
	var s = world.session
	var now: float = s.game_time()
	for clock in world.spawn_clocks:
		if not clock.get("warned", false) and clock.next - now <= 12.0:
			clock.warned = true
			world.hud.toast("恐龙群正在接近。检查供电、修复防线，关闭电门。")
			world.sound.play_ui("warning")
		if now < clock.next: continue
		# Recalculate only at wave boundaries. Building one tower cannot instantly
		# pull a wave forward, and loading never causes a burst of missed waves.
		clock.pressure = move_toward(float(clock.get("pressure", 0.0)), Hard.target_pressure(s), Hard.MAX_PRESSURE_STEP)
		clock.period = Hard.profile(clock.pressure).interval
		clock.next = now + clock.period
		clock.warned = false
		var species := Hard.group(now, clock.pressure, int(clock.get("wave", 0)))
		# Only one living boss; support waves continue while it is being fought.
		if world.dinosaurs.any(func(d): return d.health > 0 and d.get_meta("species") == "alpha_trex"):
			for i in range(species.size()):
				if species[i] == "alpha_trex": species[i] = "elite_raptor"
		clock.health_multiplier = move_toward(float(clock.get("health_multiplier", Hard.profile(clock.pressure).health)), Hard.health_target(s, species, clock.pressure), 0.22)
		clock.wave = int(clock.get("wave", 0)) + 1
		spawn_group(species, s.phase == "evacuate", clock.pressure, clock.health_multiplier)
		if species.has("alpha_trex"):
			world.hud.toast("棘背暴君现身！分散防线，躲开重击预警；电栅栏可绕过厚甲。")
			world.sound.play_ui("warning")
			continue
		world.hud.toast("恐龙群来袭！" + ("守住撤离路线。" if s.phase == "evacuate" else "守住防线，优先击退大型恐龙。"))

func group() -> Array:
	var time: float = world.session.elapsed
	if time < 360: return ["small_raptor", "raptor"]
	if time < 720: return ["young_trex", "raptor", "small_raptor"]
	return ["trex", "raptor", "young_trex"]

func living_count() -> int:
	var count := 0
	for d in world.dinosaurs:
		if d.health > 0: count += 1
	return count

func camp_in_combat() -> bool:
	for d in world.dinosaurs:
		if d.health <= 0 or world.dino_ai.state(d) != "alert": continue
		for survivor in world.survivors():
			if survivor.health>0 and d.position.distance_to(survivor.position)<12: return true
		for b in world.session.buildings:
			if b.hp > 0 and d.position.distance_to(world.board.point(b.cell)) < 10: return true
	return false

# A full island may have no eligible idle patrols. Report actual dispatches only.
func spawn_group(species: Array, finale: bool = false, pressure: float = 0.0, health_multiplier: float = -1.0) -> bool:
	species = species.duplicate()
	# The opening remains calm. Two survivors add support animals, not unlimited stats.
	if world.coop.active and world.coop.pawns.size()==2 and world.session.game_time()>=180:
		for i in range(mini(4,ceili(species.size()*.5))): species.append("raptor" if i%2==0 else "small_raptor")
	var limit := 36 if world.session.mode == "standard" else 72
	var hard: bool = world.session.mode == "hard"
	if hard: limit = Hard.LIVING_LIMIT
	# Keep a small reserve for authored evacuation encounters, without removing live foes.
	if finale: limit += Hard.EVACUATION_RESERVE
	elif not hard and not world.session.island_run.is_empty() and species.has("alpha_trex"): limit += 1
	var destination: Vector3 = world.extraction if finale else world.hero.position
	var divert: bool = finale and Run.Airlift.active(world.session)
	if divert:
		destination = world.board.point(Run.Airlift.generator(world.session).cell)
	var dispatched := false
	var available := maxi(0, limit - living_count())
	for i in range(mini(available, species.size())):
		var member: Node3D
		if hard:
			# Every hard-wave member approaches a location snapshot; perception,
			# pursuit limits, obstacles and combat telegraphs still apply normally.
			member = world.dino_ai.spawn_patrol(species[i], world.extraction if finale else null)
			Hard.strengthen(member, pressure, health_multiplier)
		elif finale: member = world.dino_ai.spawn_patrol(species[i], destination)
		elif i == 0 or (not world.session.island_run.is_empty() and species[i] == "spitter"): member = world.dino_ai.spawn_patrol(species[i])
		else: member = world.spawn_dinosaur(Vector3(10000, 0, 0), species[i])
		if is_instance_valid(member) and (not finale or member.get_meta("ai_patrol_destination", Vector3.INF) == destination):
			dispatched = true
	if available < species.size():
		# A population cap must not leave the camp quiet forever while old
		# patrols idle elsewhere. Reuse nearby animals without healing/scaling them.
		var needed: int = species.size() - available
		if not finale:
			for b in world.session.buildings:
				if b.kind == "tent" and b.hp > 0 and b.remaining <= 0:
					destination = world.board.point(b.cell)
					break
		for d in world.dinosaurs:
			if needed <= 0: break
			if d.position.distance_to(destination) > 60.0: continue
			if world.dino_ai.redirect_patrol(d, destination):
				needed -= 1
				dispatched = true
	if divert and dispatched: world.session.island_run.airlift.diverted += 1
	return dispatched

func wave_time(clock: Dictionary) -> float:
	var s = world.session
	var finale: float = s.duration - Run.FINAL_LEAD
	# Leave recovery time before the last attack even after a radio completion.
	return finale if clock.next > finale - 62.0 else float(clock.next)

func short_wave(clock: Dictionary) -> void:
	var s = world.session
	if s.island_run.boss: return
	var due := wave_time(clock)
	if due - s.elapsed > 18.0: return
	var wave := Run.next_wave(s, maxf(due, s.elapsed))
	if not clock.get("warned", false):
		clock.warned = true
		world.hud.toast("林中异动 · " + wave.note)
		world.sound.play_ui("warning")
	if s.elapsed < due: return
	clock.period = wave.period
	clock.next = s.elapsed + clock.period
	clock.recovery_used = false
	clock.warned = false
	spawn_group(wave.pack)
	s.island_run.wave += 1
	s.island_run.boss = wave.pack.has("alpha_trex")
	world.hud.toast("第 %d 波 · %s" % [s.island_run.wave, wave.note])

func update() -> void:
	var s = world.session
	if not s.completed_notice.is_empty():
		world.hud.toast("研究完成：" + world.Catalog.TECH[s.completed_notice].name)
		world.sound.play_ui("complete")
		s.completed_notice = ""
	Run.Airlift.tick(world)
	if s.phase == "playing":
		Run.update(world)
		if s.duration - s.elapsed <= 120 and not s.rescue_warned:
			s.rescue_warned = true
			world.hud.toast("救援将在 2 分钟内抵达！治疗伤势，查看地图上的 H 撤离路线。")
			world.sound.play_ui("warning")
		for clock in world.spawn_clocks:
			if s.mode == "hard": continue
			if s.mode == "standard":
				var combat := camp_in_combat()
				if clock.get("contact", false) and not combat and not clock.get("recovery_used", false):
					# At most one short extension per wave; existing animals keep acting.
					clock.next = maxf(clock.next, minf(s.elapsed + 45.0, clock.next + 45.0))
					clock.recovery_used = true
				clock.contact = combat
				if not s.island_run.is_empty():
					short_wave(clock)
					continue
				if not clock.get("warned", false) and clock.next - s.elapsed <= 12.0:
					clock.warned = true
					world.hud.toast("林间活动加剧。检查供电、修复防线，关闭电门。")
					world.sound.play_ui("warning")
			if s.elapsed >= clock.next:
				clock.next = s.elapsed + clock.period
				clock.recovery_used = false
				clock.warned = false
				spawn_group(group() if s.mode == "standard" else clock.species)
				world.hud.toast("林间传来咆哮……岛上出现了新的恐龙。")
	elif s.phase == "evacuate" and s.finale_wave < 3:
		# The radio call stays immediate. The first pursuit gets a short delay on the
		# solo island, leaving existing threats active during the run to H.
		var short_run: bool = not s.island_run.is_empty()
		if short_run and s.finale_wave == 0 and s.evacuation_elapsed == 0.0:
			world.hud.toast("救援已抵达！前往 H 点，增援将在 24 秒后出发。")
			world.sound.play_ui("rescue")
		var grace := Run.LANDING_GRACE if short_run and s.finale_wave == 0 else 0.0
		if s.evacuation_elapsed >= s.finale_wave * 60.0 + grace:
			var dispatched: bool = s.mode == "standard" and spawn_group(["raptor", "small_raptor"] if s.finale_wave < 2 else ["young_trex"], true)
			if dispatched and Run.Airlift.active(s):
				world.hud.toast("追兵已被警报引向发电站 · H 点仍可能有巡游恐龙")
			elif s.finale_wave == 0 and short_run:
				world.hud.toast("追兵正在赶往 H 点，留意林间动静。" if dispatched else "暂未发现新追兵，留意附近的恐龙。")
			elif s.finale_wave == 0:
				world.hud.toast("救援已抵达！5 分钟内前往地图上的 H；生存模式需要守住停机坪 12 秒。")
				world.sound.play_ui("warning")
			s.finale_wave += 1
	if s.mode == "hard" and s.phase in ["playing", "evacuate"]:
		update_hard()

func objective() -> String:
	var s = world.session
	if Run.Airlift.resolved(s): return "H  ·  " + Run.Airlift.site_name(s)
	if s.phase == "evacuate": return "前往地图上的 H 停机坪撤离"
	if not s.has_completed("tent"): return "① 落脚：建造免费帐篷"
	for b in s.buildings:
		if b.hp > 0 and b.remaining <= 0 and b.hp < world.Catalog.max_health(b) * 0.6:
			return "修复营地：" + world.Catalog.BUILDINGS[b.kind].name + "受损"
	if not s.has_completed("fire") and not s.island_run.is_empty() and s.wood >= 5: return "② 用现有 5 木建造营火"
	if not s.has_completed("fire"): return "② 左键树木，返送 5 木建营火"
	if not s.has_completed("fossil"): return "③ 采集 10 木，建化石挖掘场"
	if not s.has_completed("generator"): return "④ 左键挖掘场采金，建立电力"
	if not s.has_completed("tower"): return "⑤ 建立弓箭塔与围栏防线"
	if s.duration - s.elapsed <= 180: return "救援准备：治疗并检查前往 H 的路线"
	if not s.has_completed("laboratory"): return "⑥ 建基础建筑，选中后升级实验室"
	if s.technologies.size() <= (1 if not s.island_run.is_empty() else 0): return "⑦ 研究防御或工具，准备下一轮来袭"
	if not s.has_completed("workshop"): return "⑧ 另建基础建筑升级工坊，准备野外装备"
	return "守住营地，准备装备并探索岛上设施"

func field_window() -> String:
	if world.session.phase != "playing": return "救援已到 · 装备仍可使用，请及时撤离"
	if not world.outfitting.actor().cargo.is_empty(): return world.outfitting.brief()
	if world.session.mode != "standard": return "外出前检查防线 · 岛上巡游恐龙始终存在"
	if world.spawn_clocks.is_empty(): return "外出前检查防线与补给"
	var remaining := maxf(0, world.spawn_clocks[0].next - world.session.elapsed)
	if not world.session.island_run.is_empty():
		if world.session.island_run.boss: return "暴君已出没 · 看准重击范围，准备突围"
		remaining = maxf(0, wave_time(world.spawn_clocks[0]) - world.session.elapsed)
	if camp_in_combat(): return "附近正在交战 · 先处理威胁再出发"
	return "下次增援约 %.0f 秒 · 现有恐龙仍会巡游" % remaining
