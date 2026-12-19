extends SceneTree
## Reuse the demo's foundation, upgrade and crafting path with no user saves.
const OUT := "res://captures/workshop"
var w: Node
var shop: Dictionary
var bot: Dictionary
var prefix := ""
var failed := false

func _initialize() -> void: call_deferred("run")

func shot(id: String, at: Vector3, size: float, yaw: float, pitch: float) -> void:
	w.camera_focus = at
	w.camera_size = size
	w.camera_rig.target_yaw = deg_to_rad(yaw)
	w.camera_rig.target_pitch = deg_to_rad(pitch)
	w.update_camera(0)
	if size < 18:
		w.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		w.camera.size = size
		var center := at + Vector3.UP * (.88 if id == "bot" else 1.12)
		w.camera.position = center + (w.camera.global_basis.z * 14.0)
		w.camera.look_at(center)
		w.scenery.update_view(0)
	w.update_lighting()
	w.vision.update()
	for b in w.session.buildings:
		w.scenery.update_building(w.visuals[b.id], b)
	w.robots.sync_visuals()
	for i in 7: await process_frame
	RenderingServer.force_draw(false)
	var path := OUT.path_join(prefix + id + ".png")
	var err := root.get_texture().get_image().save_png(path)
	failed = failed or err != OK
	print("FRAME ", path, " ", err)

func report_tip(target: Dictionary) -> void:
	var drone: Node3D = w.robots.visuals[0]
	var tip: Vector3 = drone.torch.global_position
	var center: Vector3 = w.board.point(target.cell)
	var half: Vector2 = w.robots.footprints.get(int(target.id), Vector2.ZERO)
	print("TIP ", target.kind, " spark=", drone.spark.visible, " offset=", tip - center, " half=", half)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if "--baseline" in OS.get_cmdline_user_args(): prefix = "before-"
	preload("res://scripts/preferences.gd").file_path = "user://workshop_capture/preferences.cfg"
	preload("res://scripts/save_store.gd").directory = "user://workshop_capture"
	w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.sound.set_process(false)
	w.hud.hide()
	DisplayServer.window_set_size(Vector2i(1080, 700))
	w.start_session(1500, "standard", 361)
	w.spawn_clocks.clear()
	w.prepare_demo()
	w.weather.preview_kind = 0
	for b in w.session.buildings:
		if b.kind == "lab": shop = b
	w.selected_id = shop.id
	w.research("workshop")
	w.session.tick(15)
	w.session.wood = 250
	w.session.gold = 250
	w.session.technologies.mechanical = true
	w.outfit_action("craft", shop.id, "repair_bot")
	w.outfitting.update(35)
	if w.outfitting.data().robots.is_empty():
		push_error("Failed to deploy robot")
		quit(1)
		return
	bot = w.outfitting.data().robots[0]
	var origin: Vector3 = w.board.point(shop.cell)
	bot.position = w.board.point(shop.cell + Vector2i.RIGHT)
	w.hero.position = w.board.point(shop.cell + Vector2i(2,1))
	w.vision.update()
	w.outfit_action("craft", shop.id, "boots")
	w.outfitting.update(3.6)
	w.scenery.clock = 4.2
	w.session.elapsed = 12
	await shot("camp", origin + Vector3(1,0,-.7), 18, 45, 44)
	await shot("make", origin + Vector3(.66,0,.04), 3.38, 26, 31)
	await shot("bot", bot.position, 1.58, 23, 26)
	w.session.elapsed = 86
	await shot("night", origin + Vector3(.66,0,.04), 3.52, 33, 36)
	w.session.elapsed = 12
	shop.hp -= 55
	for i in 72:
		w.scenery.clock += 1.0 / 60
		w.robots.update(1.0 / 60)
		if bot.clock >= .68: break
	await shot("repair", origin + Vector3(.98,0,0), 2.83, 16, 26)
	await shot("repair-side", origin + Vector3(1.1,0,0), 2.2, -12, 14)
	report_tip(shop)
	# The torch must also meet small shells such as the campfire ring.
	var fire: Dictionary = {}
	for b in w.session.buildings:
		if b.kind == "fire": fire = b
	if not fire.is_empty():
		shop.hp = w.Catalog.max_health(shop)
		w.robots.targets.clear()
		w.robots.routes.clear()
		fire.hp = w.Catalog.max_health(fire) * .4
		bot.position = w.board.point(fire.cell + Vector2i.RIGHT)
		w.vision.update()
		for i in 90:
			w.scenery.clock += 1.0 / 60
			w.robots.update(1.0 / 60)
		await shot("repair-fire", w.board.point(fire.cell) + Vector3(1,0,0), 2.4, -12, 18)
		report_tip(fire)
	w.free()
	quit(1 if failed else 0)
