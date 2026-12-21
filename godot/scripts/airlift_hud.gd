extends RefCounted
## UI only. Approach and pursuit timers follow the simulation, including early rescue.
const Plan = preload("res://scripts/airlift_plan.gd")
const Run = preload("res://scripts/island_run.gd")
var hud: CanvasLayer
var w: Node
var alarm: Button
var warning: Label

func _init(owner: CanvasLayer, column: VBoxContainer) -> void:
	hud = owner
	w = hud.world
	warning = hud.label("", 12, Color("f1c489"))
	column.add_child(warning)
	warning.hide()
	alarm = hud.button("")
	hud.compact_button(alarm)
	alarm.pressed.connect(func(): Plan.trigger(w))
	column.add_child(alarm)
	alarm.hide()

func refresh() -> void:
	var s = w.session
	var enabled: bool = Plan.resolved(s) and s.phase in ["playing", "evacuate"]
	warning.visible = enabled
	alarm.visible = enabled and (Plan.window(s) or Plan.active(s))
	if not enabled: return
	var a: Dictionary = s.island_run.airlift
	var feedback = w.extraction_feedback
	feedback.preview_route()
	var blocked: bool = feedback.route_preview.is_empty() and not feedback.inside()
	var arriving: bool = w.order == "move" and w.order_target == w.extraction
	var go: Button = hud.extraction_button
	go.visible = not feedback.inside()
	go.disabled = w.paused or blocked
	go.text = "出口被堵 · 开门或拆除障碍" if blocked else ("%s  ·  %d 米" % ["前往 H 途中" if arriving else "前往 H 撤离点", feedback.route_meters])
	go.tooltip_text = "按实际可通行路线行走，镜头跟随角色。可以中途改道。"
	if s.phase == "playing":
		if feedback.inside(): hud.objective.text += "   /   等待救援机"
		elif arriving: hud.objective.text += "   /   正在突围"
		elif blocked: hud.objective.text += "   /   检查营地出口"
	var running := Plan.active(s)
	var source := Plan.generator(s)
	var left: float = s.duration - s.elapsed
	var due: float = left - Plan.SCOUT_LEAD
	var target := "迅猛龙"
	if a.scout or s.phase == "evacuate":
		due = (Run.LANDING_GRACE if s.finale_wave == 0 else s.finale_wave * 60.0) - s.evacuation_elapsed
		if s.phase == "playing": due += left
		target = "增援"
	if s.phase == "playing" and left > Plan.ALERT_LEAD:
		warning.text = "守住发电站 · 最后 %d 秒可诱敌" % Plan.ALERT_LEAD
	elif s.finale_wave >= 3:
		warning.text = "最后一波已出发 · 留意附近恐龙"
	else:
		var redirects: bool = running and a.until > s.game_time() + due
		warning.text = "%d 秒后%s出发  →  %s" % [maxi(0, ceili(due - .00001)), target, "发电站" if redirects else "H 点"]
	if not alarm.visible: return
	alarm.disabled = w.paused or a.generator > 0 or source.is_empty()
	alarm.tooltip_text = "每局一次。把新出发的追兵引向发电站，已出发的不会掉头。电力不足或发电站损毁会中止警报。雷击只会暂停诱敌，倒计时继续。"
	if running:
		alarm.text = "正在诱敌  ·  %d 秒   /   已引开 %d 波" % [ceili(a.until - s.game_time() - .00001), a.diverted]
	elif a.until > s.game_time() and s.power_outage() > 0.0:
		alarm.text = "雷击暂停诱敌  ·  警报剩余 %d 秒" % ceili(a.until - s.game_time())
	elif a.generator > 0:
		alarm.text = "警报已结束  ·  引开 %d 波" % a.diverted
	elif s.power_outage() > 0.0 and s.has_completed("generator"):
		alarm.text = "雷击跳闸 · 等待复电"
	elif source.is_empty():
		alarm.text = "营地警报不可用 · 需要发电站供电"
	elif due >= Plan.duration(a):
		alarm.text = "拉响警报  ·  建议再等 %d 秒" % (floori(due - Plan.duration(a)) + 1)
		alarm.tooltip_text = "现在拉响，警报会在下一批追兵出发前结束。\n" + alarm.tooltip_text
	else:
		alarm.text = "拉响警报  ·  诱敌 %d 秒  /  仅一次" % Plan.duration(a)
	alarm.add_theme_color_override("font_disabled_color", Color("97e1cc") if running else Color("b8bbb2"))
	alarm.add_theme_color_override("font_color", Color("ffdc93"))
