extends RefCounted
## One valley crossing, evaluated in world space. Forward is local +Z on
## both Meshy exports. All poses, even the fluke beats, can be scrubbed.
const DURATION := 90.0
const LENGTH := 28.0
const CALF_LENGTH := 9.6


static func _bell(u: float) -> float:
	return exp(-u * u)


static func place(seconds: float, young: bool) -> Vector3:
	# A long approach beyond the mountains, slowing into a shallow glide
	# above the clearing. The mother dips her near fin as the calf arrives.
	var t := seconds - 45.0
	var x := t * (3.2 + 0.0045 * t * t)
	# Start and finish beyond the daytime fog even at the edge of the map.
	x += signf(t) * 0.08 * pow(maxf(absf(t) - 29.0, 0.0), 3.0)
	var y := 36.0 + 64.0 * (1.0 - _bell(t / 26.0)) + 2.1 * sin(0.29 * t)
	var z := 18.0 - 14.0 * sin(0.069 * t) + 0.031 * t * t
	var pos := Vector3(x, y, z)
	if young:
		# Trail behind, come up from below, coast at her shoulder, then
		# peel up and tuck in behind her as they climb out of the valley.
		var catch_up := smoothstep(25.0, 44.0, seconds)
		var depart := smoothstep(54.0, 72.0, seconds)
		var behind := -19.0 + 24.0 * catch_up - 18.0 * depart
		var rise := -7.0 - 5.0 * _bell((seconds - 33.0) / 4.1)
		rise += 6.0 * catch_up + 8.0 * _bell((seconds - 55.5) / 4.7)
		rise += 1.35 * sin(t * 0.71)
		var side := 9.0 + 8.0 * _bell((seconds - 47.0) / 12.0)
		side += 2.5 * _bell((seconds - 38.0) / 4.0)
		# Swing wide on the climb to clear the mother's outstretched fin.
		side += 7.0 * _bell((seconds - 63.0) / 6.0)
		side += 1.5 * smoothstep(68.0, 78.0, seconds)
		pos += Vector3(behind, rise, side)
	return pos


static func pose(seconds: float, young: bool) -> Transform3D:
	var path := place(seconds + 0.08, young) - place(seconds - 0.08, young)
	var basis := Basis.looking_at(path.normalized(), Vector3.UP, true)
	var bank := 0.10 * sin(seconds * 0.34) + 0.21 * sin(seconds * 0.16)
	# The mother's long call starts at 40 s. She turns first. The little
	# one looks back on the higher reply, then banks into the climb.
	var turn := -0.18 * _bell((seconds - 42.7) / 2.65)
	if young:
		turn = 0.29 * _bell((seconds - 45.35) / 1.85)
		bank = 0.26 * sin(seconds * 0.83) - 0.45 * _bell((seconds - 50.0) / 2.6)
		bank -= 0.24 * _bell((seconds - 45.3) / 1.6)
	else:
		bank += 0.31 * _bell((seconds - 44.0) / 4.0)
	basis = Basis(Vector3.UP, turn) * basis
	return Transform3D(basis * Basis(Vector3.BACK, bank), place(seconds, young))
