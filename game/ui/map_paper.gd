extends RefCounted
## Paints the parchment base of the valley map from the real world data: ground
## heights (hill shading and contour lines), the river and fords and the
## Whisperwood. Runs off the main thread. Icons, the trail,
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

## Trees are left off on purpose (Nick 2026-12-12): the map is for finding places.
static func paint() -> Image:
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
	_ponds(img)
	return img

static func _ponds(img: Image) -> void:
	var mpp := metres_per_pixel()
	for pond: Vector4 in Valley.ponds():
		var reach := (pond.z + 1.0) / mpp
		var middle := Vector2((pond.x + HALF) / mpp, (pond.y + HALF) / mpp)
		for py in range(maxi(int(middle.y - reach) - 1, 0), mini(int(middle.y + reach) + 2, SIZE)):
			for px in range(maxi(int(middle.x - reach) - 1, 0), mini(int(middle.x + reach) + 2, SIZE)):
				var d := Vector2(px + .5, py + .5).distance_to(middle)
				if d < reach:
					img.set_pixel(px, py, WATER_EDGE if d > reach - 1.6 else WATER)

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
