extends Control
## Render the actual island as a survey chart once, without revealing resources or creatures.
const LAND := Color("285149")
const RIDGE := Color("afad76")
const SEA := Color("0b2329")
const SHALLOW := Color("24565a")
const INK := Color("0a1d20")
const GOLD := Color("f4cc84")
const JADE := Color("87ebce")
var chart: Texture2D
var origin: Vector2
var landing: Vector2
var terrain: RefCounted
var variable_landing := false
var alternatives := PackedVector2Array()

func _init(world: Node) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(364, 364)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	terrain = world.board.layout
	origin = project(world.hero.position)
	landing = project(world.extraction)
	for site in preload("res://scripts/airlift_sites.gd").SITES:
		alternatives.append(project(world.board.point(site.cell)))

func project(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z) / 256.0 + Vector2(0.5, 0.5)

func make_chart() -> Texture2D:
	var heights: PackedFloat32Array = terrain.surface_heights
	var shore: PackedFloat32Array = terrain.shore_field
	var image := Image.create(257, 257, false, Image.FORMAT_RGB8)
	for y in 257:
		for x in 257:
			var i := y * 257 + x
			var altitude := heights[i]
			var dist := shore[i]
			var ink: Color
			if dist > 0:
				ink = SEA.lerp(SHALLOW, exp(-dist * .32))
			else:
				var relief := heights[maxi(0, i - 257)] - heights[mini(i + 257, heights.size() - 1)]
				ink = LAND.lerp(RIDGE, smoothstep(1.1, 5.5, altitude))
				ink = ink.lightened(clampf(relief * .45, 0, .4)).darkened(clampf(-relief * .6, 0, .5))
				if y > 0 and floori(altitude * 2) != floori(heights[i - 257] * 2):
					ink = ink.lerp(INK, .35)
			if absf(dist) < .39: ink = ink.lerp(GOLD, .56)
			image.set_pixel(x, y, ink)
	return ImageTexture.create_from_image(image)

func _draw() -> void:
	if not chart: chart = make_chart()
	var frame := Rect2(Vector2.ZERO, size)
	draw_texture_rect(chart, frame, false)
	for n in range(1, 8):
		var corner := size * (float(n) / 8.0)
		draw_line(Vector2(corner.x, 0), Vector2(corner.x, size.y), Color("95d8bd28"))
		draw_line(Vector2(0, corner.y), Vector2(size.x, corner.y), Color("95d8bd28"))
	draw_rect(frame, Color("67a091"), false, 1.0)
	for p in [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]:
		var sign_in: Vector2 = (size * .5 - p).sign()
		draw_line(p, p + Vector2(12 * sign_in.x, 0), GOLD, 2)
		draw_line(p, p + Vector2(0, 12 * sign_in.y), GOLD, 2)
	var north := Vector2(size.x - 24, 35)
	draw_colored_polygon(PackedVector2Array([north + Vector2(0, -15), north + Vector2(6, 5), north, north + Vector2(-6, 5)]), GOLD)
	draw_string(ThemeDB.fallback_font, north + Vector2(-5, 19), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GOLD)
	var start := origin * size
	var end := landing * size
	draw_circle(start, 7, INK)
	draw_circle(start, 4, JADE)
	draw_circle(start, 10, JADE, false, 1.4, true)
	if variable_landing:
		for point in alternatives:
			var center := point * size
			draw_circle(center, 11, INK)
			draw_arc(center, 11, 0, TAU, 36, GOLD, 1.5, true)
			draw_string(ThemeDB.fallback_font, center + Vector2(-4, 5), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, GOLD)
		return
	draw_circle(end, 10, INK)
	draw_circle(end, 11, GOLD, false, 1.5, true)
	draw_string(ThemeDB.fallback_font, end + Vector2(-5, 5), "H", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD)
