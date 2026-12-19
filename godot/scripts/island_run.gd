extends RefCounted
## Short solo game. Everything affecting a replay lives in the optional save payload.
const Airlift = preload("res://scripts/airlift_plan.gd")
const Sites = preload("res://scripts/outfitting_catalog.gd")
const TIMES := [175.0, 485.0, 850.0]
const WINDOW := 165.0
const FINAL_LEAD := 150.0
const LANDING_GRACE := 24.0
const OFFERS := [
	{"name":"断桨的货艇", "safe":"拆木板  +10 木", "wood":10, "gold":0, "bonus":"回收绞盘", "extra_wood":24, "extra_gold":10},
	{"name":"遗失的工具箱", "safe":"回收零件  +8 金", "wood":0, "gold":8, "bonus":"回收工具", "extra_wood":12, "extra_gold":20},
	{"name":"救援队的信号", "safe":"接收空投  +5 木 / 5 金", "wood":5, "gold":5, "bonus":"定位物资", "extra_wood":18, "extra_gold":16}
]

static func begin(s: RefCounted, seed_value: int) -> void:
	s.wood += 5
	s.harvest_level = 1
	s.technologies.pack_1 = true
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var order := [0, 1, 2]
	for i in [2, 1]:
		var j := random.randi_range(0, i)
		var temp: int = order[i]
		order[i] = order[j]
		order[j] = temp
	s.island_run = {"seed":seed_value, "cards":order, "event":0, "site":"", "accepted":false,
		"wave":0, "boss":false, "airlift":Airlift.initial()}

static func valid(run: Variant) -> bool:
	if not run is Dictionary: return false
	if run.is_empty(): return true
	if not run.get("seed") is int or run.seed < 0 or run.seed > 999999999 or not run.get("wave") is int or run.wave < 0: return false
	if not run.get("cards") is Array or run.cards.size() != 3: return false
	for i in range(3):
		if not run.cards[i] is int or not run.cards.has(i): return false
	if not run.get("boss") is bool or not run.get("accepted") is bool: return false
	if not run.get("event") is int or run.event < 0 or run.event > TIMES.size(): return false
	if run.has("airlift") and not Airlift.valid(run.airlift, run.event): return false
	if run.get("site") == "": return not run.accepted
	return run.event < TIMES.size() and Sites.SITES.has(run.get("site"))

static func offer(s: RefCounted) -> Dictionary:
	var r: Dictionary = s.island_run
	if r.is_empty() or r.site == "" or s.phase != "playing" or s.elapsed >= TIMES[r.event] + WINDOW: return {}
	return OFFERS[r.cards[r.event]]

static func remaining(s: RefCounted) -> int:
	return ceili(TIMES[s.island_run.event] + WINDOW - s.elapsed)

static func end_offer(r: Dictionary) -> void:
	r.event += 1
	r.site = ""
	r.accepted = false

static func update(w: Node) -> void:
	var s = w.session
	var r: Dictionary = s.island_run
	if r.is_empty() or s.phase != "playing" or r.event >= TIMES.size(): return
	if s.elapsed < TIMES[r.event]: return
	if s.elapsed >= TIMES[r.event] + WINDOW:
		if r.site != "": w.hud.toast("信号消失，已找到的普通物资仍可带回帐篷。")
		end_offer(r)
		return
	if r.site != "": return
	var options := []
	for id in Sites.SITES:
		if s.outfitting.sites.get(id, {}).get("status") == "known": options.append(id)
	if options.is_empty():
		end_offer(r)
		return
	# Start with a nearby destination. The second signal can divert to the mountains.
	var index: int = 0
	if r.event > 0:
		var first := 1 if options.size() == 3 else 0
		index = first + (int(r.seed) + int(r.event)) % (options.size() - first)
	r.site = options[index]
	w.hud.toast("收到短波信号 · %s　按 %s 决定是否外出" % [offer(s).name, w.preferences.key_name("journal")])
	w.sound.play_ui("ready")

static func choose(w: Node, venture: bool) -> String:
	var s = w.session
	var r: Dictionary = s.island_run
	var card := offer(s)
	if card.is_empty() or r.accepted or w.hero.health <= 0 or w.coop.active: return "这条信号已结束"
	if venture:
		if not s.has_completed("tent"): return "先建好帐篷，再出发回收物资。"
		var error: String = w.outfitting.explore(r.site)
		if not error.is_empty(): return error
	else:
		s.wood += card.wood
		s.gold += card.gold
		end_offer(r)
		w.hud.toast(card.safe)
	return ""

static func deposit(w: Node, id: String) -> String:
	var s = w.session
	var r: Dictionary = s.island_run
	var card := offer(s)
	if card.is_empty() or r.site != id or not r.accepted: return ""
	end_offer(r)
	s.wood += card.extra_wood
	s.gold += card.extra_gold
	if r.has("airlift"):
		r.airlift.recovered += 1
		return " · %s · 诱敌时长 +%d 秒" % [bonus(card), Airlift.RECOVERY_SECONDS]
	return " · " + bonus(card)

static func bonus(card: Dictionary) -> String:
	return "%s  +%d 木 / %d 金" % [card.bonus, card.extra_wood, card.extra_gold]

static func stage(s: RefCounted) -> String:
	if s.island_run.boss: return "突围"
	if s.duration - s.elapsed <= FINAL_LEAD + 45.0: return "暴君逼近"
	if s.elapsed >= 960: return "围猎"
	if s.elapsed >= 720: return "破阵"
	if s.elapsed >= 360: return "扩张"
	return "扎营"

static func next_wave(s: RefCounted, at: float) -> Dictionary:
	var n: int = s.island_run.wave
	if s.duration - at <= FINAL_LEAD:
		return {"pack":["alpha_trex"], "note":"棘背暴君 · 电击无视护甲，躲开重击", "period":200.0}
	if at >= 960:
		if n % 2 == 0:
			return {"pack":["elite_raptor","raptor","small_raptor"], "note":"镰爪突袭 · 收拢防线", "period":83.0}
		return {"pack":["trex","spitter","raptor"], "note":"巨兽掩护 · 优先打掉喷毒龙", "period":105.0}
	if at >= 720:
		return {"pack":["trex","raptor","young_trex"], "note":"霸王龙破阵 · 保护发电站", "period":105.0}
	if at >= 360:
		if n % 2 == 0 and at >= 480:
			return {"pack":["spitter","small_raptor"], "note":"喷毒龙 · 远射塔优先反制", "period":95.0}
		return {"pack":["young_trex","raptor","small_raptor"], "note":"幼龙冲锋 · 补好围栏", "period":112.0}
	if n == 0:
		return {"pack":["small_raptor"], "note":"幼龙探路 · 架塔或用步枪击退", "period":110.0}
	return {"pack":["raptor","small_raptor"], "note":"迅猛龙 · 关门防绕后", "period":98.0}
