extends SceneTree
## Same cameras and time on both builds. Three art views, then two live-fog views.
const OUT := "res://captures/biomes"
var w: Node
var prefix := ""
var failed := false

func _initialize() -> void: call_deferred("run")

func frame(id: String, panorama: bool = false) -> void:
	w.update_lighting()
	w.update_camera(0)
	w.vision.update()
	if panorama:
		w.vision.image.fill(Color.WHITE)
		w.vision.texture.update(w.vision.image)
	w.hud.visible = not panorama
	for i in 10:
		w.hud.refresh(0)
		w.scenery.update_view(0)
		await process_frame
	RenderingServer.force_draw(false)
	var picture := root.get_texture().get_image()
	var err := picture.save_png(OUT.path_join(prefix + id + ".png"))
	failed = failed or err != OK
	print("FRAME ", id, " ", picture.get_size(), " focus=", w.camera_rig.focus, " calls=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " err=", err)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if "--baseline" in OS.get_cmdline_user_args(): prefix = "before-"
	preload("res://scripts/preferences.gd").file_path = "user://biome_capture/preferences.cfg"
	preload("res://scripts/save_store.gd").directory = "user://biome_capture"
	w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.sound.set_process(false)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	w.weather.preview_kind = 0
	w.start_session(1500, "standard", 361)
	print("TREES ", w.scenery.variation.counts)
	if "margin_plants" in w.scenery and w.scenery.margin_plants: print("MARGINS ", w.scenery.margin_plants.counts)
	w.session.elapsed = 64
	w.camera_size = 24
	await frame("arrival")
	w.camera_rig.following = false
	w.session.elapsed = 910
	w.hero.visible = false
	for view in [["coast",-103,-39,30],["forest",-64,-56,29],["river",-9,-31,30]]:
		w.camera_focus = w.board.point(w.board.cell_at(Vector3(view[1],0,view[2])))
		w.camera_size = view[3]
		await frame(view[0], true)
	w.hero.visible = true
	w.camera_size = 21
	w.hero.position = w.board.point(Vector2i(60, 48))
	w.camera_rig.center(true)
	await frame("crossing")
	w.prepare_demo()
	w.session.elapsed = 910
	w.session.island_run.wave = 8
	w.spawn_clocks[0].next = 928.0
	w.camera_size = 20
	w.camera_focus = w.board.point(Vector2i(64, 60))
	var rex: Node3D = w.spawn_dinosaur(w.board.point(Vector2i(62, 59)), "trex")
	rex.visual.model.rotation.y = 1.13
	w.vision.update()
	for b in w.session.buildings:
		w.scenery.update_building(w.visuals[b.id], b)
		b.cooldown = 0
	w.update_buildings(.033)
	w.update_effects(.09)
	await frame("attack")
	w.free()
	quit(1 if failed else 0)
