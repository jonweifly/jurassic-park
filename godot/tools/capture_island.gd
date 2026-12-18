extends SceneTree
## Run this same fixture on both revisions with -- --cinematic-art. No player data.
const OUT := "res://captures/island"
var w: Node
var failed := false

func _initialize() -> void: call_deferred("run")

func shot(id: String) -> void:
	w.update_lighting()
	for b in w.session.buildings:
		w.scenery.update_building(w.visuals[b.id], b)
	w.update_camera(0)
	w.vision.update()
	for i in range(14):
		w.hud.refresh(0)
		await process_frame
	RenderingServer.force_draw(false)
	var frame := root.get_texture().get_image()
	var err := frame.save_png(OUT.path_join(id + ".png"))
	failed = failed or err != OK
	print("FRAME ", id, "  ", frame.get_size(), "  ", err)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	preload("res://scripts/preferences.gd").file_path = "user://island_capture/preferences.cfg"
	preload("res://scripts/save_store.gd").directory = "user://island_capture"
	w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.sound.set_process(false)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	w.weather.preview_kind = 0
	await shot("menu")
	w.start_session(1500, "standard", 361)
	await shot("arrival")
	w.prepare_demo()
	print("Landing site ", w.extraction)
	w.spawn_clocks[0].next = 370.0
	w.camera_size = 20
	w.session.elapsed = 312
	if "--signal" in OS.get_cmdline_user_args(): w.session.island_run.wave = 3
	w.vision.update()
	w.update_buildings(0.033)
	await shot("camp")
	w.session.elapsed = 385
	w.spawn_clocks[0].next = 430.0
	w.weather.preview_kind = 2
	w.update_lighting()
	w.weather.drops.restart()
	await shot("night")
	w.session.elapsed = 910
	if "--signal" in OS.get_cmdline_user_args(): w.session.island_run.wave = 8
	w.spawn_clocks[0].next = 928.0
	w.weather.preview_kind = 0
	w.camera_size = 18
	w.camera_focus = w.board.point(Vector2i(64, 60))
	var rex: Node3D = w.spawn_dinosaur(w.board.point(Vector2i(62, 59)), "trex")
	rex.visual.model.rotation.y = 1.13
	w.vision.update()
	for b in w.session.buildings: b.cooldown = 0
	w.update_buildings(0.033)
	w.update_effects(0.09)
	await shot("attack")
	if "--signal" in OS.get_cmdline_user_args():
		w.session.elapsed = 182
		w.session.island_run.wave = 1
		w.spawn_clocks[0].next = 220.0
		w.director.update()
		w.hud.outfit_panel.open(1)
		await shot("signal")
	w.free()
	quit(1 if failed else 0)
