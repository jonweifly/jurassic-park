extends RefCounted
## Simulation for new short solo runs. Save the chosen pad, never recompute on load.
const Sites = preload("res://scripts/airlift_sites.gd")
const REVEAL_LEAD := 195.0
const ALERT_LEAD := 36.0
const SCOUT_LEAD := 12.0
const BASE_SECONDS := 30
const RECOVERY_SECONDS := 15

static func initial() -> Dictionary:
	return {"site":-1, "recovered":0, "scout":false, "generator":-1, "until":0.0, "diverted":0}

static func valid(a: Variant, events: int) -> bool:
	if not a is Dictionary or not a.get("site") is int or a.site < -1 or a.site >= Sites.SITES.size(): return false
	if not a.get("recovered") is int or a.recovered < 0 or a.recovered > events: return false
	if not a.get("scout") is bool or not a.get("generator") is int or a.generator < -1 or a.generator == 0: return false
	if not a.get("until") is float or not is_finite(a.until) or a.until < 0 or a.until > 1875: return false
	if not a.get("diverted") is int or a.diverted < 0 or a.diverted > 4: return false
	if a.site < 0 and (a.scout or a.generator != -1): return false
	return a.generator > 0 or (a.until == 0 and a.diverted == 0)

static func resolved(s: RefCounted) -> bool:
	return s.island_run.has("airlift") and s.island_run.airlift.site >= 0

static func site_name(s: RefCounted) -> String:
	return Sites.SITES[s.island_run.airlift.site].name if resolved(s) else "停机坪"

static func sync_marker(w: Node) -> void:
	var s = w.session
	if resolved(s):
		w.extraction = w.board.point(Sites.SITES[s.island_run.airlift.site].cell)
	w.extraction_feedback.sync_site()

static func reveal(w: Node) -> void:
	var s = w.session
	if not s.island_run.has("airlift") or resolved(s): return
	if s.phase != "evacuate" and (s.phase != "playing" or s.duration - s.elapsed > REVEAL_LEAD): return
	s.island_run.airlift.site = Sites.choose(w, s.island_run.seed)
	sync_marker(w)
	w.encounter.show_event("撤离点确认  ·  " + site_name(s), "守住发电站，突围时拉响警报引开追兵。小地图金线通往撤离点。", Color("96e6ca"))
	w.sound.play_ui("ready")

static func duration(a: Dictionary) -> int:
	return BASE_SECONDS + a.recovered * RECOVERY_SECONDS

static func generator(s: RefCounted) -> Dictionary:
	return {} if s.power_outage() > 0.0 else connected_generator(s)

static func connected_generator(s: RefCounted) -> Dictionary:
	if s.power_capacity() < s.demand(): return {}
	# Commit to one specific source. Losing it cannot teleport the alarm.
	var id: int = s.island_run.airlift.generator
	if id > 0:
		var b: Dictionary = s.building(id)
		return b if b.get("kind") == "generator" and b.remaining <= 0 else {}
	for b in s.buildings:
		if b.kind == "generator" and b.hp > 0 and b.remaining <= 0: return b
	return {}

static func active(s: RefCounted) -> bool:
	return resolved(s) and s.island_run.airlift.until > s.game_time() and not generator(s).is_empty()

static func window(s: RefCounted) -> bool:
	return resolved(s) and ((s.phase == "playing" and s.duration - s.elapsed <= ALERT_LEAD) or (s.phase == "evacuate" and s.finale_wave < 3))

static func trigger(w: Node) -> void:
	var s = w.session
	if w.paused or w.coop.active or not w.started or w.hero.health <= 0 or not window(s): return
	var a: Dictionary = s.island_run.airlift
	if a.generator != -1: return
	var source := generator(s)
	if source.is_empty(): return
	a.generator = source.id
	a.until = s.game_time() + duration(a)
	var at: Vector3 = w.board.point(source.cell)
	w.dino_ai.emit_noise(at, 26.0, "building", source.id, 1.0)
	w.sound.play_decoy(at)
	w.encounter.show_event("营地警报已拉响", "接下来 %d 秒，新追兵将扑向发电站。已经出发的恐龙仍在活动。" % duration(a), Color("ffd38a"))
	w.hud.toast("诱敌中 · 雷击会暂停警报，发电站被毁会中止警报")

static func tick(w: Node) -> void:
	var s = w.session
	if not s.island_run.has("airlift") or s.phase not in ["playing", "evacuate"]: return
	reveal(w)
	var a: Dictionary = s.island_run.airlift
	# A surge mutes the alarm without consuming a second activation. Its original
	# expiry still applies, and a destroyed generator cannot be replaced in place.
	if a.until > s.game_time() and connected_generator(s).is_empty():
		a.until = 0.0
		w.hud.toast("营地警报中断 · 供电失效，后续追兵会前往 H 点")
		w.sound.play_ui("warning")
	if s.phase != "playing" or a.scout or w.spawn_clocks.is_empty(): return
	if s.duration - s.elapsed <= SCOUT_LEAD:
		a.scout = true
		if not w.director.spawn_group(["raptor"], true): return
		w.hud.toast("警报引走了迅猛龙，准备登机！" if active(s) else "迅猛龙正在靠近 H 点！左键射击，留在圈内登机。")
		w.sound.play_ui("warning")
