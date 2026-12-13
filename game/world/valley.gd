extends RefCounted
## Shared geographic profile. Rendered triangles, physics, harvesting and movement
## sample the same river bed. Coordinates are metres from the Hearth.
const HALF_SIZE := 320.0
const WATER_Y := -2.0
const FORDS := [-58.0, 113.0]

const LAND_PATH := "res://world/data/land.json"
## Ponds from land.json: Vector4(x, z, radius, water level). The level sits a
## little under the lowest ground around the bank so the water never spills.
static var _ponds: Array[Vector4] = []
static var _ponds_ready := false

static func ponds() -> Array[Vector4]:
	if not _ponds_ready:
		_ponds_ready = true
		var land: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAND_PATH))
		for zone: Dictionary in land.get("zones", []):
			if zone.get("kind") != "pond":
				continue
			var x := float(zone.circle[0])
			var z := float(zone.circle[1])
			var r := float(zone.circle[2])
			var low := INF
			for i in 24:
				var rim := Vector2(x, z) + Vector2.RIGHT.rotated(TAU * i / 24.0) * (r + POND_BANK)
				low = minf(low, _shape(rim.x, rim.y, 0.0))
			_ponds.append(Vector4(x, z, r, low - .45))
	return _ponds

const POND_BANK := 9.0

## Index of the pond at (x, z) within `margin` metres of its edge, else -1.
static func pond_at(x: float, z: float, margin := 0.0) -> int:
	var list := ponds()
	for i in list.size():
		if Vector2(x - list[i].x, z - list[i].y).length() < list[i].z + margin:
			return i
	return -1

static func channel(z: float) -> float:
	return 198.0 + 28.0 * sin(z * .014 - .65) + 10.0 * sin(z * .033)

static func ford(z: float) -> float:
	return 1.0 - smoothstep(4.0, 15.0, minf(absf(z-FORDS[0]), absf(z-FORDS[1])))

static func width(z: float) -> float:
	return 6.8 + 1.3 * sin(z * .044) - 2.0 * ford(z)

static func elevation(x: float, z: float, old: float) -> float:
	var height := _shape(x, z, old)
	for pond: Vector4 in ponds():
		var d := Vector2(x - pond.x, z - pond.y).length()
		if d < pond.z:
			return pond.w - .3 - 1.2 * smoothstep(0.0, pond.z * .7, pond.z - d)
		if d < pond.z + POND_BANK:
			return lerpf(pond.w - .3, height, smoothstep(pond.z, pond.z + POND_BANK, d))
	return height

static func _shape(x: float, z: float, old: float) -> float:
	var radius := Vector2(x,z).length()
	if radius < 68.0:
		return old
	var hills := 4.0*sin(.031*x+.014*z) + 3.6*cos(.018*z-.022*x) + 2.2*sin(.047*z+.011*x)
	var ridge := 1.0 - smoothstep(0, 46, absf(x+.32*z+168.0+18.0*sin(z*.023)))
	var crest := ridge * (14.0 + 9.0*cos(z*.021))
	var north := 1.0-smoothstep(0,38,absf(z+189.0-.17*x-15.0*sin(x*.025)))
	var east := 1.0-smoothstep(0,33,absf(x-258.0-14.0*sin(z*.026)))
	crest += north*(13.0+7.5*cos(x*.019))
	crest += east*18.0*(1.0-smoothstep(40,150,absf(z-77)))
	var rim := smoothstep(282,320,maxf(absf(x),absf(z)))
	var land := lerpf(old, 4.8 + hills + crest, smoothstep(80,135,radius)) + rim*15.0
	var bank := absf(x-channel(z))-width(z)
	if bank >= 22.0:
		return land
	if bank < 0:
		var depth := lerpf(.95,.22,ford(z))
		return WATER_Y - depth*smoothstep(0,2.8,-bank)
	var shore := WATER_Y + minf(bank*.28, 3.2)
	return lerpf(shore, land, smoothstep(2,22,bank))

static func water_scale(at: Vector3, floor_y: float) -> float:
	var pond := pond_at(at.x, at.z, 1.5)
	if pond >= 0 and floor_y < ponds()[pond].w - .035 and at.y < ponds()[pond].w + 1.4:
		return .5
	if absf(at.x-channel(at.z)) < width(at.z)+2 and floor_y < WATER_Y-.035 and at.y < WATER_Y+1.4:
		return .5
	return 1.0

