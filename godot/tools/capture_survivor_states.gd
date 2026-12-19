extends SceneTree
## Original and updated assets use the same camera, times, events and movement orders.
const OUT := "res://captures/survivor-states"
const STEP := 1.0 / 60.0
var w: Node
var prefix := ""
var failed := false
var samples := []

func _initialize() -> void: call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if "--baseline" in OS.get_cmdline_user_args(): prefix = "before-"
	preload("res://scripts/preferences.gd").file_path = "user://survivor_states/preferences.cfg"
	preload("res://scripts/save_store.gd").directory = "user://survivor_states"
	w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.sound.set_process(false)
	DisplayServer.window_set_size(Vector2i(720,540))
	w.start_session(1500,"standard",361)
	w.weather.preview_kind = 0
	w.session.elapsed = 910
	w.update_lighting()
	w.hud.hide()
	var hero: Node3D = w.hero
	var start: Vector3 = hero.position
	hero.selection.hide()
	hero.health_label.hide()
	w.vision.update()
	for n in 10: await process_frame
	var enemy: Node3D
	for tick in 480:
		match tick:
			60:
				enemy = w.spawn_dinosaur(start + Vector3(-3,0,3),"raptor")
				if not enemy:
					push_error("No raptor on this route")
					quit(1)
					return
				enemy.visual.face(start - enemy.position,1.0)
				w.vision.update()
			120: hero.health = 48
			180:
				enemy.health = 0
				enemy.hide()
				hero.route = PackedVector3Array([start + Vector3(0,0,6)])
			240:
				hero.health = hero.max_health
				hero.carrying = true
				hero.cargo_kind = "wood"
				hero.route = PackedVector3Array([start])
			300:
				hero.carrying = false
				hero.route.clear()
				hero.visual.face(Vector3.BACK,1)
			360:
				w.session.phase = "evacuate"
				w.session.elapsed = w.session.duration
				w.order = "move"
				w.order_target = w.extraction
				hero.route = PackedVector3Array([start + Vector3(0,0,10)])
			444:
				hero.route.clear()
				w.order = "idle"
				hero.swing = 1.0
			465: hero.swing = 1.0
		hero.advance(STEP)
		if tick % 4 != 0: continue
		var close := tick < 60
		var focus: Vector3 = hero.position + Vector3.UP * (1.49 if close else 1.04)
		w.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		w.camera.size = 1.54 if close else 3.09
		w.camera.position = focus + (Vector3(2.9,.9,5.7) if close else Vector3(4.7,1.7,4.9))
		w.camera.look_at(focus)
		w.scenery.update_view(0)
		await process_frame
		RenderingServer.force_draw(false)
		var image := root.get_texture().get_image()
		var err := image.save_jpg(OUT.path_join(prefix+"%03d.jpg" % (tick/4)),.93)
		failed = failed or err != OK
		samples.append([tick,hero.position.x,hero.position.z,hero.health,hero.animation_state])
		if tick % 60 == 0: print("SHOT ",tick/4," ",hero.animation_state," ",hero.position," ",image.get_size())
	FileAccess.open(OUT.path_join(prefix+"trace.json"),FileAccess.WRITE).store_string(JSON.stringify(samples))
	w.free()
	quit(1 if failed else 0)
