extends Node3D
## Light-attack paint follows the final hand pose, after the skeleton's
## modifiers. The history lives in world space, even during the fourth turn.
signal burst_emitted(light: int)

const Burst = preload("res://world/light_burst.gd")
const Hand = preload("res://world/sword_hand.gd")
const Combo = preload("res://world/combo_pose.gd")
const SWEEP := preload("res://world/light_sweep.gdshader")
# Windows in the baked action's frame coordinates, independent of F6 timing.
const STROKES := [Vector2(7.8, 22.6), Vector2(23, 38), Vector2(41, 54), Vector2(54.5, 84)]
const MAX_POINTS := 32
const REMOTE_RANGE := 28.0


class Sample:
	var time: float
	var palm: Vector3
	var edge: Vector3
	var stroke: int
	var distance: float
	var power: float
	var life: float


var _actor: Node3D
var _peer: int
var _local: bool
var _rig: Skeleton3D
var _hand: Hand
var _joint: int
var _combo: Combo
var _ribbon := ImmediateMesh.new()
var _material := ShaderMaterial.new()
var _burst: Burst
var _points: Array[Sample] = []
var _time := 0.0
var _last_tick := -1
var _previous := -1
var _velocity := Vector3.RIGHT


func bind(visual, peer: int, local_player: bool) -> void:
	_actor = get_parent()
	_peer = peer
	_local = local_player
	_combo = visual.combo
	_hand = visual.sword_hand
	_rig = _hand.get_skeleton()
	_joint = _rig.find_bone("RightHand")
	top_level = true
	global_transform = Transform3D.IDENTITY
	set_process(false)
	_material.shader = SWEEP
	_material.set_shader_parameter("opacity", 1.0 if _local else 0.54)
	_material.render_priority = 4
	var display := MeshInstance3D.new()
	display.mesh = _ribbon
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(display)
	_burst = Burst.new()
	add_child(_burst)
	_burst.setup(_local)
	if _joint >= 0:
		_rig.skeleton_updated.connect(_sample)


func _nearby(camera: Camera3D) -> bool:
	return camera != null and (_local or camera.global_position.distance_squared_to(
			_rig.global_position) < REMOTE_RANGE * REMOTE_RANGE)


## Comes from the same reliable update as the health change. A delayed
## confirmation still belongs on the creature, even after the next click.
func on_contact(peer: int, target: Node3D, light: int) -> void:
	if peer != _peer or not is_visible_in_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if not _nearby(camera):
		return
	var at := target.global_position
	var toward := (_actor.global_position - at).slide(Vector3.UP)
	# Contact on the near face of the model. Keep the marks in front of
	# the moving silhouette while retaining depth tests against scenery.
	var inset := 1.17 if target.get("species") == "mossback" else 0.24
	at += toward.normalized() * minf(inset, toward.length() * 0.6)
	at.y = float(target.call("contact_y")) + 0.10
	at += at.direction_to(camera.global_position) * (0.66 if light == 4 else 0.54)
	_burst.impact(at, _velocity, camera, light)
	burst_emitted.emit(light)


static func stroke_at(frame: float) -> int:
	for i in STROKES.size():
		if frame >= STROKES[i].x and frame < STROKES[i].y:
			return i
	return -1


func _process(delta: float) -> void:
	_time += delta
	# Age the tail even if the rig stops sending updates on a cancel.
	while not _points.is_empty() and _time - _points[0].time > _points[0].life + 0.04:
		_points.pop_front()
	if _points.is_empty():
		_ribbon.clear_surfaces()
		_previous = -1
		set_process(false)
	elif _last_tick < Engine.get_process_frames() - 1:
		_paint()


func _sample() -> void:
	var stroke := -1
	if _combo.playing and _hand.active and _combo.light_frame >= 0.0 and is_visible_in_tree():
		if _nearby(get_viewport().get_camera_3d()):
			stroke = stroke_at(_combo.light_frame)
	if stroke < 0 and _points.is_empty():
		return
	var tick := Engine.get_process_frames()
	if tick == _last_tick:
		return
	_last_tick = tick
	if stroke >= 0:
		var grip := _rig.global_transform * _rig.get_bone_global_pose(_joint) * _hand.socket
		_append(stroke, grip.origin, grip.basis.y * _hand.blade_span)
	_previous = stroke
	_paint()


func _append(stroke: int, palm: Vector3, edge: Vector3) -> void:
	var point := Sample.new()
	point.time = _time
	point.palm = palm
	point.edge = edge
	point.stroke = stroke
	point.distance = (stroke + 1) * 4.7
	point.life = 0.177 if stroke == 3 else 0.148
	point.power = 0.025
	if _previous == stroke and not _points.is_empty():
		var last: Sample = _points.back()
		var step := (palm + edge) - (last.palm + last.edge)
		var travel := step.length()
		if travel <= 0.018:
			return # No new strip during hit-stop.
		# A long blade can cover several metres in one 30 fps turn.
		# Test the hand for a teleport, independently of the tip's arc.
		if palm.distance_squared_to(last.palm) > 1.0:
			_points.clear()
		else:
			_velocity = step.normalized()
			point.distance = last.distance + travel
			var speed := travel / maxf(0.001, _time - last.time)
			point.power = 0.29 + 0.77 * smoothstep(1.25, 13.0, speed)
			if stroke == 3:
				point.power *= 1.18
	elif not _points.is_empty() and _points.back().stroke == stroke:
		_points.clear()
	if _points.size() >= MAX_POINTS:
		_points.pop_front()
	_points.append(point)
	set_process(true)


func _paint() -> void:
	_ribbon.clear_surfaces()
	for i in range(1, _points.size()):
		var a := _points[i - 1]
		var b := _points[i]
		if a.stroke != b.stroke:
			continue
		var first := i == 1 or _points[i - 2].stroke != a.stroke
		var last := i + 1 == _points.size() or _points[i + 1].stroke != b.stroke
		var prev := a if first else _points[i - 2]
		var following := b if last else _points[i + 1]
		if first:
			_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _material)
		var span := a.edge.length()
		var next_span := b.edge.length()
		var wide_turn := a.edge.dot(b.edge) < 0.0
		var splits := clampi(ceili((b.distance - a.distance) * 10.0), 2, 12)
		for j in range(splits + (1 if last else 0)):
			var t := float(j) / float(splits)
			var palm := a.palm.cubic_interpolate(b.palm, prev.palm, following.palm, t)
			var edge: Vector3
			if wide_turn:
				edge = a.edge.slerp(b.edge, t)
			else:
				edge = a.edge.cubic_interpolate(b.edge, prev.edge, following.edge, t)
				edge = edge.normalized() * lerpf(span, next_span, t)
			var strength := lerpf(a.power, b.power, t)
			var age := (_time - lerpf(a.time, b.time, t)) / b.life
			var uv2 := Vector2(lerpf(a.distance, b.distance, t), strength)
			# The shader's white stripe at v=0.70 passes through the blade tip.
			var inner := edge * 0.20
			_ribbon.surface_set_uv(Vector2(age, 0.0))
			_ribbon.surface_set_uv2(uv2)
			_ribbon.surface_add_vertex(palm + inner)
			_ribbon.surface_set_uv(Vector2(age, 1.0))
			_ribbon.surface_set_uv2(uv2)
			_ribbon.surface_add_vertex(palm + inner + (edge - inner) / 0.70)
		if last:
			_ribbon.surface_end()
