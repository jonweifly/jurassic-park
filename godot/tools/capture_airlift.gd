extends SceneTree
## Capture the same river clearing in both revisions, with no save or preference changes.
const OUT := "res://captures/airlift"
var w: Node
var failed := false
var baseline := false

func _initialize() -> void: call_deferred("run")

func shot(id: String) -> void:
	w.update_lighting()
	w.update_camera(0)
	w.vision.update()
	for i in 12:
		w.hud.refresh(0)
		w.extraction_feedback.update()
		await process_frame
	RenderingServer.force_draw(false)
	var path := OUT.path_join(("before-" if baseline else "") + id + ".png")
	var err := root.get_texture().get_image().save_png(path)
	failed = failed or err != OK
	print("FRAME ", path, " ", err)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	preload("res://scripts/preferences.gd").file_path = "user://airlift_capture/preferences.cfg"
	preload("res://scripts/save_store.gd").directory = "user://airlift_capture"
	w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_physics_process(false)
	w.sound.set_process(false)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	w.weather.preview_kind = 0
	baseline = "--baseline" in OS.get_cmdline_user_args()
	await shot("menu")
	w.start_session(1500, "standard", 0)
	w.session.elapsed = 1390.0
	w.session.island_run.wave = 13
	w.session.island_run.event = 3
	w.session.island_run.boss = true
	w.director.update()
	w.camera_size = 25
	w.hud.clear_subtitle()
	w.narrative = null
	w.hud.notification_time = 0
	await shot("route")
	w.hero.position = w.extraction
	w.session.elapsed = 1500.0
	w.session.phase = "evacuate"
	w.session.evacuation_elapsed = 8.0
	w.session.boarding_progress = 6.0
	w.camera_rig.center(true)
	w.camera_size = 20
	w.encounter.previous_phase = "evacuate"
	w.encounter.event_clock = 0
	await shot("boarding")
	w.free()
	quit(1 if failed else 0)
