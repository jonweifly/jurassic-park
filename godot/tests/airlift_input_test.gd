extends SceneTree
## Native input through the main menu, live practice camp and departure.
const OUT := "res://captures/airlift"
var w: Node
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func settle() -> void:
	for i in 5:
		w.hud.refresh(0)
		w.update_camera(0)
		w.extraction_feedback.update()
		w.airlift_visual.update(0)
		await process_frame

func click(b: Button) -> void:
	var p := b.get_global_rect().get_center()
	check(b.is_visible_in_tree() and not b.disabled and root.get_visible_rect().has_point(p), b.text + " is clickable")
	var move := InputEventMouseMotion.new()
	move.position = p
	root.push_input(move, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = p
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
	await settle()

func shot(id: String) -> void:
	await settle()
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png(OUT.path_join(id + ".png")) == OK, "Save " + id)

func advance(seconds: int) -> void:
	for frame in 30 * seconds:
		w._physics_process(1.0 / 30)
		if frame % 30 == 0: await process_frame
	await settle()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	preload("res://scripts/preferences.gd").file_path = "user://airlift_input/preferences.cfg"
	preload("res://scripts/save_store.gd").directory = "user://airlift_input"
	w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	await settle()
	await click(w.hud.practice_button)
	check(w.airlift_practice and w.started and not w.paused and w.session.elapsed == 1440.0, "Practice uses real start button")
	# Keep the real random practice site. Seed 115 trips the grid at 1459.23 s,
	# just before the alarm becomes available, and power returns at 1465.23 s.
	w.session.weather_seed = 115
	w.update_lighting()
	await shot("practice")
	await advance(25)
	check(w.hud.airlift_display.alarm.visible and w.hud.extraction_button.visible, "Both tactical orders are available")
	check(w.session.power_outage() > 0 and w.hud.airlift_display.alarm.disabled and "雷击跳闸" in w.hud.airlift_display.alarm.text, "Surge locks the alarm and explains why")
	w.hud.notification_time = 0
	w.encounter.event_clock = 0
	await shot("warning")
	await advance(17)
	check(w.session.power_outage() == 0 and not w.hud.airlift_display.alarm.disabled, "Power returns and enables the alarm without reconstruction")
	await click(w.hud.airlift_display.alarm)
	check(w.Airlift.active(w.session), "Real click starts a powered alarm")
	await click(w.hud.extraction_button)
	check(w.order == "move" and w.order_target == w.extraction, "Clicking departure starts the route")
	w.hud.notification_time = 0
	await advance(6)
	await shot("escape")
	await advance(17)
	check(w.session.phase == "evacuate" and w.session.boarding_progress > 0, "Hero boards after walking from camp")
	w.camera_size = 21
	w.encounter.event_clock = 0
	w.hud.notification_time = 0
	await shot("rescue")
	await advance(14)
	check(w.session.phase == "won" and not w.hud.pause_panel.visible, "No overlay obscures the winch")
	w.airlift_visual.update(.9)
	await shot("hoist")
	check(w.hero.visual.model.position.y > 1.0 and w.hero.position.distance_to(w.extraction) <= 3.0, "Only the model rises with the winch")
	w.airlift_visual.update(3.2)
	await shot("result")
	check(w.hud.pause_panel.visible and w.hud.save_label.text.contains("诱敌") and not w.hero.visible, "Settlement shows actual alarm outcome")
	w.free()
	print("AIRLIFT INPUT: ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
