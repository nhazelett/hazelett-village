extends RefCounted
## Local input smoothing. Preview and click both send the same point through
## the usual host resolver. Raw ray hits stay available for F and fence lines.
const Rules = preload("res://world/build_rules.gd")
const MARGIN := 0.12 # metres on a two-metre tile
const DOOR_SOCKET := 1 << 4
var _target := ""
var _piece := ""
var _side := Vector3.ZERO

func reset() -> void:
	_target = ""
	_piece = ""
	_side = Vector3.ZERO

func placement(piece: String, hit: Vector3, id: String, anchor: Dictionary) -> Vector3:
	var parent: String = anchor.get("piece", "")
	var edge := parent == "floor" and (piece in Rules.WALLS or piece in ["stairs", "floor", "pillar"])
	if not edge and not (parent == "flat_roof" and piece == "flat_roof"):
		reset()
		return hit
	if id != _target or piece != _piece:
		reset()
		_target = id
		_piece = piece
	var center := Rules.point(anchor)
	var d := hit - center
	var side: Vector3
	if piece == "pillar":
		# Pick the quadrant, then invert snap's edge + clockwise neighbour.
		var x := _side.x if _side.x != 0 and absf(d.x) < MARGIN * .5 else (1.0 if d.x >= 0 else -1.0)
		var z := _side.z if _side.z != 0 and absf(d.z) < MARGIN * .5 else (1.0 if d.z >= 0 else -1.0)
		_side = Vector3(x, 0, z)
		side = Vector3(x - z, 0, x + z) * .5
	else:
		var best := Vector3(signf(d.x), 0, 0) if absf(d.x) > absf(d.z) else Vector3(0, 0, signf(d.z))
		if best == Vector3.ZERO:
			best = Vector3.BACK
		if _side == Vector3.ZERO or d.dot(best - _side) > MARGIN:
			_side = best
		if best == _side:
			return hit
		side = _side
	return center + Vector3.UP * d.y + side * maxf(.01, maxf(absf(d.x), absf(d.z)))

# An Area is invisible to movement, camera sweeps, pickup and other pieces.
# Only a door placement ray opts into this layer. Solid walls still occlude it.
static func add_opening(frame: StaticBody3D) -> void:
	var socket := Area3D.new()
	socket.collision_layer = DOOR_SOCKET
	socket.collision_mask = 0
	socket.monitoring = false
	socket.monitorable = false
	var box := BoxShape3D.new()
	var lintel: Array = Rules.boxes("doorway")[2]
	box.size = Vector3(lintel[1].x, lintel[0].y - lintel[1].y * .5, .04)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = box.size.y * .5
	socket.add_child(shape)
	frame.add_child(socket)

static func face_label(plan: Dictionary, camera: Vector3) -> String:
	return "Outside" if (camera - Rules.point(plan)).dot(Rules.direction(plan.yaw)) >= 0 else "Inside"
