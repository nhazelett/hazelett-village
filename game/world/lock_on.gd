extends RefCounted
## C4b lock-on (Nick 2026-12-10/11): Ctrl locks onto the foe or critter you're
## looking at, Ctrl again lets go, Tab switches. A Whisperwood foe coming for
## you locks on by itself. Sprinting away, the target dying or getting far
## away breaks it. While locked: you face it when you swing, the camera
## leans toward it, and tapping Shift dodges.

const RANGE := 18.0 # pick targets this close
const BREAK := 26.0 # let go beyond this
const AUTO := 9.0 # a hostile this close locks on by itself
const AWAY_SECONDS := 0.5 # sprinting away this long lets go
const CALM_SECONDS := 6.0 # after Ctrl lets go, no auto lock for a while

var target: Node3D
var marker: Label3D
var _away := 0.0
var _calm_until := -INF


static func alive(node: Node3D) -> bool:
	return is_instance_valid(node) and node.is_inside_tree() and node.visible \
		and float(node.get("health")) > 0.0 and str(node.get("state")) != "dead"


## Best target: close and near the middle of the view. `skip` is passed
## over (Tab finds the next one).
static func pick(candidates: Array, from: Vector3, view_yaw: float, skip: Node3D = null) -> Node3D:
	var best: Node3D = null
	var score := INF
	var forward := Vector3.FORWARD.rotated(Vector3.UP, view_yaw)
	for node: Node3D in candidates:
		if node == skip or not alive(node):
			continue
		var away := node.global_position - from
		away.y = 0.0
		var distance := away.length()
		if distance > RANGE:
			continue
		var angle := forward.angle_to(away.normalized()) if distance > 0.01 else 0.0
		if angle > deg_to_rad(80.0) and distance > 3.0:
			continue
		var s := distance + angle * 6.0
		if s < score:
			score = s
			best = node
	return best


func locked() -> bool:
	return is_instance_valid(target) and alive(target)


func toggle(tree: SceneTree, from: Vector3, view_yaw: float, now: float) -> void:
	if locked():
		release()
		_calm_until = now + CALM_SECONDS
	else:
		set_target(pick(tree.get_nodes_in_group("critter"), from, view_yaw))


func switch(tree: SceneTree, from: Vector3, view_yaw: float) -> void:
	if not locked():
		return
	var next := pick(tree.get_nodes_in_group("critter"), from, view_yaw, target)
	if next:
		set_target(next)


func set_target(node: Node3D) -> void:
	release()
	target = node
	if not node:
		return
	marker = Label3D.new()
	marker.name = "LockMarker"
	marker.text = "◆"
	marker.font_size = 64
	marker.modulate = Color(1.0, 0.84, 0.35)
	marker.outline_size = 10
	marker.outline_modulate = Color(0.2, 0.12, 0.02, 0.85)
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.fixed_size = true
	marker.pixel_size = 0.0007
	marker.position = Vector3.UP * 1.0
	node.add_child(marker)


func release() -> void:
	if is_instance_valid(marker):
		marker.queue_free()
	marker = null
	target = null
	_away = 0.0


## Per frame. Lets go when the target is gone, far, or you sprint away;
## locks on by itself when a hostile comes close.
func update(tree: SceneTree, from: Vector3, view_yaw: float, sprinting_away: bool, delta: float, now: float, auto := true) -> void:
	if target and not locked():
		release()
	if locked():
		if from.distance_to(target.global_position) > BREAK:
			release()
			return
		_away = _away + delta if sprinting_away else 0.0
		if _away >= AWAY_SECONDS:
			release()
			_calm_until = now + CALM_SECONDS
		return
	if not auto or now < _calm_until:
		return
	var close := []
	for node: Node3D in tree.get_nodes_in_group("hostile"):
		if alive(node) and from.distance_to(node.global_position) <= AUTO:
			close.append(node)
	var next := pick(close, from, view_yaw)
	if next:
		set_target(next)


## Yaw that faces the target from `from` (same convention as the body).
func facing_yaw(from: Vector3) -> float:
	var away := target.global_position - from
	return atan2(-away.x, -away.z)


## Limit only the inward component so a counter cannot carry the player
## through the Stump. Preserve sidesteps, retreat and vertical motion.
static func clear_trunk(speed: Vector3, toward: Vector3, delta: float) -> Vector3:
	toward.y = 0.0
	var axis := toward.normalized()
	var allowed := maxf(0.0,toward.length()-1.82)/maxf(delta,.0001)
	return speed-axis*maxf(0.0,speed.dot(axis)-allowed)
