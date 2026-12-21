extends SceneTree
const Weather = preload("res://scripts/weather.gd")
const Save = preload("res://scripts/save_store.gd")
const Preferences = preload("res://scripts/preferences.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func color_brightness(color: Color) -> float:
	return color.r + color.g + color.b

func color_close(a: Color, b: Color, epsilon: float = 0.0001) -> bool:
	return absf(a.r-b.r) < epsilon and absf(a.g-b.g) < epsilon and absf(a.b-b.b) < epsilon
func fixture() -> Node:
	Save.directory = "user://environment_fixture"
	Preferences.file_path = "user://environment_fixture/preferences.cfg"
	var world = load("res://scenes/main.tscn").instantiate()
	world.persistence_enabled = false
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.sound.set_process(false)
	world.start_session(1500,"standard")
	world.spawn_clocks.clear()
	return world
func run() -> void:
	for time in [0,154.99,155.0,244.99,245.0,389.99,390.0,489.99,490.0,589.99,590.0,699.99,700.0,819.99,820.0,959.99,960.0,1279.99,1280.0,1649.99,1650.0,1745.0]:
		var a := Weather.sample(time)
		var b := Weather.sample(time+0.01)
		for key in ["wind","rain","cloud","fog","wetness","storm","clearing","fury","rainbow"]:
			expect(a[key]>=0 and a[key]<=1 and absf(a[key]-b[key])<0.002,"Weather boundary continuous: %s at %s" % [key,time])
	expect(Weather.sample(50).rain == 0 and Weather.sample(200).wind > .6,"Breeze and gale are distinct dry conditions")
	expect(Weather.sample(300).rain > .5 and Weather.sample(440).rain > .9,"Rain and thunderstorm reach distinct intensities")
	expect(Weather.sample(620).wetness > .3 and Weather.sample(720).wetness == 0,"Wet ground dries gradually after rain ends")
	expect(Weather.sample(640).kind == 8 and Weather.sample(640).clearing > .9 and Weather.sample(640).rain == 0,"Rain gives way to a clearing spell")
	expect(Weather.sample(760).kind == 4 and Weather.sample(760).cloud > .6 and Weather.sample(760).rain == 0,"Overcast is grey but dry")
	expect(Weather.sample(900).kind == 6 and Weather.sample(900).fog > .9,"Fog rolls in on the reference run")
	expect(Weather.sample(1120).kind == 5 and Weather.sample(1120).rain > .2 and Weather.sample(1120).rain < .4,"Drizzle is light rain")
	expect(Weather.sample(1330).kind == 7 and Weather.sample(1330).fury > .9 and Weather.sample(1330).wind > Weather.sample(440).wind,"A tempest outblows a thunderstorm")
	# Live runs draw their own sequence from the run seed; every peer derives the same one.
	var seen := {}
	var opening_calm := true
	var soft_landings := true
	var storm_runs := 0
	for seed_value in range(1, 121):
		var plan := Weather.schedule(seed_value)
		opening_calm = opening_calm and plan.kinds[0] == 0 and plan.starts[1] >= 120.0
		var stormy := false
		for i in plan.kinds.size():
			seen[plan.kinds[i]] = true
			if i + 1 < plan.kinds.size() and plan.kinds[i] in Weather.RAINY and plan.kinds[i+1] in [0, 1]: soft_landings = false
			if plan.kinds[i] in Weather.STORMY and plan.starts[i] < 1500.0: stormy = true
		storm_runs += int(stormy)
	expect(seen.size() == Weather.NAMES.size(),"Seeded runs reach every weather kind: %s" % str(seen.keys()))
	expect(opening_calm,"Every run opens with a calm spell")
	expect(soft_landings,"Rain never stops dead into clear or windy weather")
	expect(storm_runs >= 100,"Most 25-minute runs see a thunderstorm: %d/120" % storm_runs)
	expect(Weather.schedule(7).kinds != Weather.schedule(8).kinds and Weather.schedule(7).kinds != Weather.schedule(0).kinds,"Different run seeds draw different weather")
	Weather.schedules.clear()
	var replay: Array = Weather.schedule(7).kinds.duplicate()
	Weather.schedules.clear()
	expect(Weather.schedule(7).kinds == replay,"A run seed always redraws the same weather")
	var seeded_plan := Weather.schedule(7)
	for i in range(1, 8):
		var edge: float = seeded_plan.starts[i]
		var a := Weather.sample(edge - 0.005, 7)
		var b := Weather.sample(edge + 0.005, 7)
		for key in ["wind","rain","cloud","fog","wetness","storm","clearing","fury","rainbow"]:
			expect(absf(a[key]-b[key])<0.002,"Seeded weather boundary continuous: %s at %s" % [key,edge])
	# Lightning is a pure function of the saved clock: spaced, storm-bound strikes.
	var strikes := []
	for k in range(0, ceili(1650.0 / Weather.STRIKE_SLOT)):
		var s := Weather.strike_at(k)
		if not s.is_empty(): strikes.append(s)
	var again := []
	for k in range(0, ceili(1650.0 / Weather.STRIKE_SLOT)):
		var s := Weather.strike_at(k)
		if not s.is_empty(): again.append(s)
	expect(strikes == again,"Lightning schedule is deterministic for reloads and co-op peers")
	var spaced := true
	for i in range(1, strikes.size()): spaced = spaced and strikes[i].time - strikes[i-1].time >= Weather.STRIKE_GAP - 0.001
	expect(spaced,"Consecutive strikes stay at least %.1f s apart" % Weather.STRIKE_GAP)
	var first_storm := strikes.filter(func(s): return s.time >= 390.0 and s.time < 490.0)
	expect(first_storm.size() >= 5 and first_storm.size() <= 14,"A storm brings several strikes: %d" % first_storm.size())
	var tempest := strikes.filter(func(s): return s.time >= 1280.0 and s.time < 1370.0)
	expect(tempest.size() * 100.0 / 90.0 > first_storm.size(),"A tempest strikes more often than a thunderstorm: %d" % tempest.size())
	expect(strikes.all(func(s): return Weather.sample(s.time).storm > 0.0 and Weather.sample(s.time).kind in [1,2,3,7]),"Lightning only accompanies storms")
	expect(strikes.all(func(s): return s.reach == 2 or Weather.sample(s.time).storm >= 0.6),"An approaching or passing storm only flickers beyond the treeline")
	for storm_start in [390.0,1280.0]:
		expect(strikes.any(func(s): return s.time > storm_start-60.0 and s.time < storm_start),"Distant flickers announce the storm at %d s" % storm_start)
	expect(strikes.any(func(s): return s.reach == 0) and strikes.any(func(s): return s.reach == 1),"Storms include nearby and mid-field strikes")
	expect(strikes.all(func(s): return not s.surge or s.reach == 0),"Only close strikes trip the grid")
	var surges := strikes.filter(func(s): return s.surge)
	expect(surges.size() >= 1 and surges.size() < strikes.filter(func(s): return s.reach == 0).size() + 1,"Some, not all, close strikes trip the grid: %d" % surges.size())
	if not surges.is_empty():
		var surge: Dictionary = surges[0]
		expect(Weather.outage_at(surge.time - 0.05) == 0.0 and Weather.outage_at(surge.time + 0.05) > Weather.OUTAGE_SECONDS - 0.1 and Weather.outage_at(surge.time + Weather.OUTAGE_SECONDS + 0.05) == 0.0 or strikes.any(func(s): return s.surge and s.slot != surge.slot and absf(s.time - surge.time) < Weather.OUTAGE_SECONDS + 1.0),"A surge darkens the grid for a few seconds, then it recovers")
	expect(Weather.strike_at(surges[0].slot if not surges.is_empty() else 0, 3).surge == false,"Preview fixtures never trip the grid")
	# Fog narrows sight; rain and gales dull hearing. Clear weather changes neither.
	expect(is_equal_approx(Weather.sight_factor(Weather.sample(50)),1.0) and Weather.sight_factor(Weather.sample(900)) < 0.65,"Fog narrows sight")
	expect(is_equal_approx(Weather.sight_factor(Weather.sample(1120)),1.0) and is_equal_approx(Weather.sight_factor(Weather.sample(640)),1.0),"Drizzle haze and post-rain vapour leave sight alone")
	expect(is_equal_approx(Weather.hearing_factor(Weather.sample(50)),1.0) and Weather.hearing_factor(Weather.sample(300)) < 0.85 and Weather.hearing_factor(Weather.sample(440)) < Weather.hearing_factor(Weather.sample(300)),"Rain masks noise, heavier rain more")
	expect(strikes.all(func(s): return s.delay > 0.1 and s.delay < Weather.THUNDER_DELAY_MAX),"Thunder delay grows with distance and stays bounded")
	expect(strikes.filter(func(s): return s.reach == 0).all(func(s): return s.delay < strikes.filter(func(f): return f.reach == 2).map(func(f): return f.delay).min()),"Nearby thunder always arrives sooner than horizon thunder")
	# Photosensitivity: one pulse plus at most one re-strike, never above three flashes a second.
	for restrike in [false,true]:
		var peaks := 0
		var prior := 0.0
		var rising := false
		for i in range(1000):
			var value := Weather.flash_envelope(i * 0.001, restrike)
			if value > prior: rising = true
			elif value < prior and rising:
				peaks += 1
				rising = false
			prior = value
		expect(peaks == (2 if restrike else 1),"Lightning flash pulses stay bounded: %d" % peaks)
	expect(Weather.STRIKE_GAP > 1.0 and Weather.STRIKE_SPAN < Weather.STRIKE_GAP,"Strike spacing keeps flashes to at most two per second")
	var world := fixture()
	var rng_state: int = world.rng.state
	var revision: int = world.board.revision
	var sight: Dictionary = world.vision.visible_cells.duplicate()
	var stocks: Dictionary = Save.snapshot(world).trees
	var families: Dictionary = world.scenery.variation.counts
	# Sky presentation is derived from the saved day phase and weather preset.
	# Clear and storm palettes must both become darker at night, and repeated
	# lighting updates must recompute from constants instead of accumulating.
	world.weather.preview_kind = 0
	world.session.elapsed = 0.0
	world.update_lighting()
	var clear_day_top: Color = world.sky_material.sky_top_color
	var clear_day_horizon: Color = world.sky_material.sky_horizon_color
	var clear_day_sun: float = world.sun.light_energy
	world.update_lighting()
	expect(color_close(clear_day_top,world.sky_material.sky_top_color) and color_close(clear_day_horizon,world.sky_material.sky_horizon_color) and is_equal_approx(clear_day_sun,world.sun.light_energy),"Repeated clear daylight updates do not accumulate sky or light changes")
	world.session.elapsed = world.Catalog.DAY_SECONDS * 0.5
	world.update_lighting()
	var clear_night_top: Color = world.sky_material.sky_top_color
	expect(color_brightness(clear_night_top) < color_brightness(clear_day_top),"Clear night sky is darker than clear daylight")
	world.weather.preview_kind = 3
	world.session.elapsed = 0.0
	world.update_lighting()
	var storm_day_top: Color = world.sky_material.sky_top_color
	var storm_day_horizon: Color = world.sky_material.sky_horizon_color
	var storm_day_fog: float = world.environment.fog_density
	var storm_day_height_density: float = world.environment.fog_height_density
	world.update_lighting()
	expect(color_close(storm_day_top,world.sky_material.sky_top_color) and color_close(storm_day_horizon,world.sky_material.sky_horizon_color) and is_equal_approx(storm_day_fog,world.environment.fog_density),"Repeated storm updates do not accumulate sky or fog changes")
	world.session.elapsed = world.Catalog.DAY_SECONDS * 0.5
	world.update_lighting()
	var storm_night_top: Color = world.sky_material.sky_top_color
	expect(color_brightness(storm_night_top) < color_brightness(storm_day_top),"Storm night sky is darker than storm daylight")
	var fog_epsilon := 0.00001
	var fog_ok: bool = world.environment.fog_density >= 0.0007-fog_epsilon and world.environment.fog_density <= 0.0027+fog_epsilon
	fog_ok = fog_ok and world.environment.fog_height >= 1.0-fog_epsilon and world.environment.fog_height <= 3.5+fog_epsilon
	fog_ok = fog_ok and world.environment.fog_height_density >= 0.010-fog_epsilon and world.environment.fog_height_density <= 0.042+fog_epsilon
	fog_ok = fog_ok and world.environment.fog_sky_affect >= 0.18-fog_epsilon and world.environment.fog_sky_affect <= 0.38+fog_epsilon
	expect(fog_ok,"Rain fog values stay within the intended readable range: density=%f height=%f height_density=%f sky_affect=%f" % [world.environment.fog_density,world.environment.fog_height,world.environment.fog_height_density,world.environment.fog_sky_affect])
	expect(storm_day_height_density > 0.010,"Storm weather raises low height haze above clear weather")
	# Overcast daylight: soft key, faint shadows, greyer palette and more skylight.
	world.weather.preview_kind = 0
	world.session.elapsed = 0.0
	world.update_lighting()
	var clear_light := Vector4(world.sun.light_energy,world.sun.shadow_opacity,world.environment.adjustment_saturation,world.environment.ambient_light_energy)
	world.weather.preview_kind = 3
	world.update_lighting()
	expect(is_zero_approx(world.weather.flash_light),"Overcast fixture frame has no active strike")
	var storm_light := Vector4(world.sun.light_energy,world.sun.shadow_opacity,world.environment.adjustment_saturation,world.environment.ambient_light_energy)
	expect(storm_light.x < clear_light.x*.6 and storm_light.y < .5 and storm_light.z < clear_light.z-.1 and storm_light.w > clear_light.w,"Storm daylight is overcast: %s vs clear %s" % [storm_light,clear_light])
	world.update_lighting()
	expect(is_equal_approx(storm_light.y,world.sun.shadow_opacity) and is_equal_approx(storm_light.z,world.environment.adjustment_saturation),"Repeated overcast updates do not accumulate")
	var near := {}
	for k in range(1,400):
		near = Weather.strike_at(k,3)
		if not near.is_empty() and near.reach == 0: break
	world.session.elapsed = near.time - 1.0
	world.update_lighting()
	var calm := Vector2(world.sun.shadow_opacity,world.environment.ambient_light_energy)
	world.session.elapsed = near.time + 0.03
	world.update_lighting()
	expect(world.weather.flash_light > .5 and world.sun.shadow_opacity > calm.x+.3 and world.environment.ambient_light_energy > calm.y+.1,"A nearby strike briefly restores hard shadows and cold light")
	world.paused = true
	world.weather.update()
	expect(world.weather.flash_light == 0.0 and world.weather.flash == 0.0,"Pause holds lightning dark")
	world.paused = false
	world.weather.preview_kind = -1
	for family in world.scenery.variation.FAMILIES:
		expect(families.get(family,0)>10,"Independent tree family is present in playable map: "+family)
		var high: Node3D = load("res://assets/models/%s.glb" % family).instantiate()
		var low: Node3D = load("res://assets/models/%s_lod.glb" % family).instantiate()
		var high_vertices := 0
		var low_vertices := 0
		for mesh in high.find_children("*","MeshInstance3D",true,false): high_vertices += mesh.mesh.surface_get_array_len(0)
		for mesh in low.find_children("*","MeshInstance3D",true,false): low_vertices += mesh.mesh.surface_get_array_len(0)
		expect(high_vertices > 500 and low_vertices < high_vertices*.85,"Tree has independent detailed geometry and reduced LOD: "+family)
		high.free()
		low.free()
	var family_cells := []
	for cell in world.trees:
		var tree: Node3D = world.trees[cell].node
		if tree.has_meta("visual_family"): family_cells.append(cell)
		if world.Regions.at(tree.position) == "ice": expect(not tree.has_meta("visual_family"),"Snow trees stay in their original biome")
	for time in [0,200,300,440,620,1100]:
		world.session.elapsed = time
		world.weather.update()
		world.update_lighting()
		world.update_camera(0)
		expect(world.scenery.wind_materials.all(func(m):return is_equal_approx(m.get_shader_parameter("weather_clock"),float(time))),"Foliage and fog overlays use the same saved simulation clock")
		if world.weather.rain > .5:
			expect(world.scenery.foliage_cache.values().all(func(m):return is_equal_approx(float(m.get_shader_parameter("wetness")),world.weather.wetness)),"Rain drives wet canopy material response")
		expect(world.rng.state == rng_state and world.board.revision == revision,"Weather never consumes combat RNG or changes navigation")
		expect(world.vision.visible_cells == sight and Save.snapshot(world).trees == stocks,"Weather preserves enemy visibility and resource stocks")
	world.paused = true
	var time: float = world.weather.clock
	world._physics_process(2.0)
	world.weather.update()
	expect(world.weather.clock == time,"Pause freezes wind and weather schedule")
	var saved := Save.snapshot(world)
	var restored := fixture()
	Save.apply(restored,saved)
	expect(restored.weather.kind == world.weather.kind and is_equal_approx(restored.weather.rain,world.weather.rain),"Save/load restores weather from saved game time")
	expect(restored.scenery.variation.counts == families,"Tree variety stays deterministic after reload")
	expect(restored.rng.state == world.rng.state,"Loading visual variety retains combat randomness")
	restored.free()
	weather_gameplay()
	# Harvesting a replaced cluster removes exactly its own instances and cell.
	var cell: Vector2i = family_cells[0]
	var parts: int = world.scenery.forest.cells[cell].size()
	var live: int = world.scenery.forest.live_parts()
	world.clear_tree(cell)
	expect(not world.trees.has(cell) and not world.scenery.forest.cells.has(cell),"Harvest clears the new tree's original resource and render cells")
	expect(world.scenery.forest.live_parts() == live-parts,"Harvest preserves neighboring tree batches")
	# Per-species calls never reveal hidden dinosaurs and repeated view updates do not chorus.
	world.session.elapsed = 100
	world.paused = false
	world.camera_focus = world.hero.position
	world.vision.update()
	var audio = world.sound.dinosaur_audio
	for species in ["small_raptor","raptor","young_trex","trex"]:
		var d: Node3D = world.spawn_dinosaur(world.hero.position,species)
		d.visible = true
		audio.gap = 0
		expect(audio.cue(d) and audio.last_key.begins_with(species+"_call_"),"Encounter selects distinct species call: "+species)
		expect(not audio.cue(d,true),"Attack cannot repeat the same actor's call immediately")
		world.dinosaurs.erase(d)
		d.free()
	var d: Node3D = world.spawn_dinosaur(world.hero.position,"trex")
	world.vision.visible_cells.clear()
	audio.gap = 0
	expect(not audio.cue(d),"No dinosaur audio leaks through unexplored/hidden cells")
	world.vision.update()
	d.visible = true
	audio.heard.clear()
	audio.update(.1)
	var count: int = audio.cue_count
	audio.update(.1)
	expect(audio.cue_count == count,"Continuous visibility does not retrigger encounter calls each frame")
	var second: Node3D = world.spawn_dinosaur(world.hero.position,"trex")
	second.visible = true
	expect(not audio.cue(second,true),"Another heavy attack cannot overlap an ongoing long roar")
	world.free()
	print("ENVIRONMENT: ",checks," checks, ",failures," failures; tree_variants=",families)
	quit(0 if failures == 0 else 1)

func sight_cells(camp: Node, time: float) -> int:
	camp.session.elapsed = time
	camp.vision.update()
	return camp.vision.visible_cells.size()

func weather_gameplay() -> void:
	var camp := fixture()
	camp.prepare_demo()
	camp.hero.position = camp.board.point(Vector2i(40, 40))
	# Fog at 900 s on the reference run; 50 s is clear. Both are daylight-equivalent
	# for the check because the night radius scales by the same factor.
	var clear_cells := sight_cells(camp, 50.0)
	var fog_cells := sight_cells(camp, 900.0)
	expect(fog_cells < clear_cells * 0.8,"Fog shrinks what the camp and survivor can see: %d vs %d" % [fog_cells, clear_cells])
	expect(sight_cells(camp, 1120.0) >= sight_cells(camp, 1100.0) - 1 and camp.session.weather().kind == 5,"Drizzle does not shrink sight")
	# Dinosaurs: shorter sight in fog, duller hearing in rain.
	var d: Node3D = camp.dinosaurs[0]
	camp.session.elapsed = 50.0
	var ai = camp.dino_ai
	ai.noises.clear()
	ai.emit_noise(d.position + Vector3(8.0 * float(ai.senses_for(d).hearing), 0, 0), 9.0, "hero", 1)
	var heard_clear: bool = not ai.audible_noise(d).is_empty()
	camp.session.elapsed = 440.0
	d.set_meta("ai_last_noise", 0)
	var heard_storm: bool = not ai.audible_noise(d).is_empty()
	expect(heard_clear and not heard_storm,"A noise heard in clear weather is lost in a thunderstorm")
	# A close strike trips the grid for a few seconds, then power returns.
	var surge := {}
	for k in range(0, ceili(1650.0 / Weather.STRIKE_SLOT)):
		var s := Weather.strike_at(k)
		if not s.is_empty() and s.surge:
			surge = s
			break
	camp.session.elapsed = surge.time - 0.5
	var powered: int = camp.session.supply()
	expect(powered >= camp.session.demand() and camp.session.demand() > 0,"Camp is powered just before the strike")
	camp.session.elapsed = surge.time + 1.0
	expect(camp.session.supply() == 0 and is_equal_approx(camp.session.power_outage(), Weather.OUTAGE_SECONDS - 1.0),"A close strike trips the camp grid")
	camp.hud.refresh(0)
	expect("雷击跳闸" in camp.hud.status_label.text and "秒" in camp.hud.status_label.text, "A lightning outage shows a recovery countdown")
	var during := Save.snapshot(camp)
	var resumed := fixture()
	Save.apply(resumed, during)
	expect(resumed.session.supply() == 0 and is_equal_approx(resumed.session.power_outage(), camp.session.power_outage()), "Reloading during an outage keeps the remaining downtime")
	resumed.free()
	camp.session.elapsed = surge.time + Weather.OUTAGE_SECONDS + 0.5
	expect(camp.session.supply() == powered and camp.session.power_outage() == 0.0,"The grid recovers on its own")
	# The run seed travels with saves, so a reload keeps the same weather ahead.
	camp.session.elapsed = 900.0
	camp.session.weather()
	camp.session.weather_seed = 4242
	expect(camp.session.weather() == Weather.sample(900.0,4242), "A seed change invalidates cached weather even with a frozen clock")
	var saved := Save.snapshot(camp)
	var reloaded := fixture()
	Save.apply(reloaded, saved)
	expect(reloaded.session.weather_seed == 4242,"Saves keep the run's weather seed")
	var legacy := saved.duplicate(true)
	legacy.session.erase("weather_seed")
	expect(Save.validate(legacy).is_empty() and Save.validate(saved).is_empty(),"Saves with and without a weather seed load: %s" % Save.validate(legacy))
	legacy.session.weather_seed = -1
	expect(not Save.validate(legacy).is_empty(), "Invalid weather seeds are rejected")
	reloaded.free()
	camp.free()
