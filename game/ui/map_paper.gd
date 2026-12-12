extends RefCounted
## Paints the parchment base of the valley map from the real world data: ground
## heights (hill shading and contour lines), the river and fords, the Whisperwood
## and every pine in the registry. Runs off the main thread. Icons, the trail,
## labels and people are drawn live on top by valley_map.gd.
const Ground = preload("res://world/ground.gd")
const Valley = preload("res://world/valley.gd")
const Areas = preload("res://world/world_areas.gd")

const SIZE := 1024              # final pixels across
const SAMPLE := 384             # height samples across (1.7 m each)
const HALF := Valley.HALF_SIZE  # 320 m
const PAPER := Color("#ecdcb8")
const INK := Color("#4a321e")
const WATER := Color("#6e96aa")
const WATER_EDGE := Color("#34526a")
const WOODS := Color("#3a544e")

static func metres_per_pixel() -> float:
	return 2.0 * HALF / SIZE

## World (x, z) to base-image pixel.
static func to_pixel(p: Vector2) -> Vector2:
	return (p + Vector2.ONE * HALF) / metres_per_pixel()

## `pines` is a flat PackedVector2Array of tree spots copied on the main thread.
static func paint(pines: PackedVector2Array) -> Image:
	var step := 2.0 * HALF / SAMPLE
	var heights := PackedFloat32Array()
	heights.resize(SAMPLE * SAMPLE)
	for iz in SAMPLE:
		var z := -HALF + (iz + .5) * step
		for ix in SAMPLE:
			heights[iz * SAMPLE + ix] = Ground.height_at(-HALF + (ix + .5) * step, z)
	var grain := FastNoiseLite.new()
	grain.seed = 20261212
	grain.frequency = .035
	var img := Image.create(SAMPLE, SAMPLE, false, Image.FORMAT_RGB8)
	var woods := Areas.bounds.grow(-4.0)
	for iz in SAMPLE:
		var z := -HALF + (iz + .5) * step
		for ix in SAMPLE:
			var x := -HALF + (ix + .5) * step
			var h := heights[iz * SAMPLE + ix]
			var hx := heights[iz * SAMPLE + mini(ix + 1, SAMPLE - 1)] - heights[iz * SAMPLE + maxi(ix - 1, 0)]
			var hz := heights[mini(iz + 1, SAMPLE - 1) * SAMPLE + ix] - heights[maxi(iz - 1, 0) * SAMPLE + ix]
			var light := clampf(.5 + (-hx * .9 - hz * .6) * .45, 0.0, 1.0)
			var c := PAPER * (.93 + .1 * (grain.get_noise_2d(ix, iz) * .5 + .5))
			c = c * (.9 + .12 * light)
			var high := clampf((h - 6.0) / 24.0, 0.0, 1.0)
			c = c.lerp(Color("#aa8c64"), .18 * high)
			# Contour every 3 m of height on the hills (not the flat village).
			if h > 2.5 and ix > 0 and iz > 0:
				var band := floorf(h / 4.0)
				if band != floorf(heights[iz * SAMPLE + ix - 1] / 4.0) or band != floorf(heights[(iz - 1) * SAMPLE + ix] / 4.0):
					c = c.lerp(INK, .22)
			# Whisperwood wash with a soft edge.
			var edge := (Vector2(x, z) - woods.get_center()).abs() - woods.size * .5
			var ragged := grain.get_noise_2d(ix * 2.0, iz * 2.0) * 9.0
			var inside := 1.0 - smoothstep(-22.0, 8.0, maxf(edge.x, edge.y) + ragged)
			if inside > 0.0:
				c = c.lerp(WOODS, .62 * inside)
			# Edge vignette.
			var r := Vector2(x, z).length() / HALF
			c = c * (1.0 - .28 * smoothstep(.85, 1.42, r))
			img.set_pixel(ix, iz, c)
	img.resize(SIZE, SIZE, Image.INTERPOLATE_CUBIC)
	_river(img)
	for p in pines:
		_pine(img, to_pixel(p), Areas.bounds.has_point(p))
	return img

static func _river(img: Image) -> void:
	var mpp := metres_per_pixel()
	for row in SIZE:
		var z := -HALF + (row + .5) * mpp
		var c := Valley.channel(z)
		var w := Valley.width(z) + 1.0
		var a := int((c - w + HALF) / mpp)
		var b := int((c + w + HALF) / mpp)
		var ford := Valley.ford(z) > .6
		for px in range(maxi(a, 0), mini(b + 1, SIZE)):
			var col := WATER if not (ford and row % 4 == 0) else WATER.lerp(INK, .45)
			if px <= a + 1 or px >= b - 1:
				col = WATER_EDGE
			img.set_pixel(px, row, col)

static func _pine(img: Image, at: Vector2, dark: bool) -> void:
	var ink := Color("#1c2e28") if dark else INK.lerp(PAPER, .35)
	var x := int(at.x)
	var y := int(at.y)
	# A tiny inked tree: 5 rows of widening needles plus a trunk.
	for row in 5:
		var half := row / 2
		for dx in range(-half, half + 1):
			_ink(img, x + dx, y - 4 + row, ink)
	_ink(img, x, y + 1, ink)

static func _ink(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < SIZE and y < SIZE:
		img.set_pixel(x, y, c)
