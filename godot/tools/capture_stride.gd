extends SceneTree
## Fixed-step capture of the live survivor and animation adapter. No user saves.
const OUT := "res://captures/stride"
var prefix := ""
var w: Node
var pawn: Node3D
var failed := false
var slides: Array[float] = []
var samples: Array = []

func _initialize() -> void: call_deferred("run")

func run() -> void:
	if "--baseline" in OS.get_cmdline_user_args(): prefix = "before-"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	preload("res://scripts/preferences.gd").file_path = "user://stride_check/preferences.cfg"
	preload("res://scripts/save_store.gd").directory = "user://stride_check"
	w = load("res://scenes/main.tscn").instantiate()
	w.persistence_enabled = false
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.sound.set_process(false)
	w.hud.hide()
	DisplayServer.window_set_size(Vector2i(640,480))
	w.start_session(1500, "standard", 361)
	w.weather.preview_kind = 0
	w.session.elapsed = 910
	w.update_lighting()
	w.hud.hide()
	pawn = w.hero
	var spawn := pawn.position
	var c: RefCounted = pawn.visual.contact
	print("SPEED ", pawn.speed, " RIG ", c.skeleton.global_transform)
	# Warm up the same clips on both builds before recording.
	for action in ["idle","walk","carry","attack"]:
		pawn.visual.play(action,.2)
		pawn.visual.player.seek(0,true)
		c.skeleton.force_update_all_bone_transforms()
	pawn.visual.play("idle",.4)
	pawn.selection.hide()
	for frame in 12: await process_frame
	var previous := {}
	var old_y := {}
	var forward := Vector3(0,0,1)
	for frame in 360:
		if frame == 24: pawn.route = PackedVector3Array([spawn + forward*7])
		if frame == 102: pawn.route = PackedVector3Array([pawn.position + Vector3(6,0,0)])
		if frame == 158: pawn.route.clear()
		if frame == 198:
			pawn.carrying = true
			pawn.cargo_kind = "wood"
			pawn.route = PackedVector3Array([spawn])
		if frame == 276: pawn.route.clear()
		if frame == 308: pawn.carrying = false
		if frame == 322 or frame == 347:
			pawn.swing = 1
			pawn.visual.face(Vector3(.55,0,1),.75)
		pawn.advance(1.0 / 60)
		for side in ["L","R"]:
			var at: Vector3 = c.skeleton.to_global(c.pose("foot"+side).origin)
			var height: float = at.y - pawn.position.y
			if frame >= 45 and frame < 96 and height < .171 and old_y[side] < .171:
				slides.append(Vector2(at.x-previous[side].x,at.z-previous[side].z).length())
			previous[side] = at
			old_y[side] = height
		if frame % 3 != 0: continue
		var focus := pawn.position + Vector3.UP * 1.07
		w.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		w.camera.size = 3.65
		w.camera.position = focus + Vector3(5,2.1,3.6)
		w.camera.look_at(focus)
		w.scenery.update_view(0)
		await process_frame
		RenderingServer.force_draw(false)
		var frame_image := root.get_texture().get_image()
		var path := OUT.path_join(prefix + "%03d.jpg" % (frame / 3))
		if frame_image.save_jpg(path,.92) != OK: failed = true
		samples.append([frame,pawn.position.x,pawn.position.z,pawn.animation_state])
		if frame % 90 == 0: print("FRAME ",frame," ",pawn.animation_state," ",pawn.position, " size=",frame_image.get_size())
	var drift := 0.0
	for value in slides: drift += value
	var result := {"frames":samples,"support_samples":slides.size(),"mean_cm_per_frame":drift * 100 / maxi(1,slides.size())}
	print("STRIDE samples=",slides.size()," mean_cm_per_frame=",result.mean_cm_per_frame)
	FileAccess.open(OUT.path_join(prefix+"metrics.json"),FileAccess.WRITE).store_string(JSON.stringify(result))
	w.free()
	quit(1 if failed else 0)
