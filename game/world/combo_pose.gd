extends SkeletonModifier3D
## C4 Combo Studio (Nick's idea, 2026-12-11). A combo is a list of beats: the
## moments a hit lands, timed from Nick's own clicks. Each beat holds a body
## pose made with sliders (waist, arms, crouch, feet tucked) plus whole-body
## travel, jump height and spins on any axis. This modifier blends the beats
## on the settler's skeleton, so the same data drives the studio preview and,
## later, the real attacks on LMB / RMB / the spell button.
##
## Combo data: res://world/data/combos.json (the game's), overridden by name
## from user://combos.json (what Nick saved in the studio; Claude copies it in).
##
## Space: the settler's own (+Z forward, +X their left, +Y up).

const LightMotion = preload("res://world/light_motion.gd")
var _light_feet := preload("res://world/light_footwork.gd").new()
const DATA := "res://world/data/combos.json"
# F6 used to write every bundled pose into the user file, even untouched ones.
# Fingerprint the old preset poses only. Never replace timing or edited poses.
const OLD_POSES := {
	"Sword light 1": 92518952,
	"Sword light 2": 979428444,
	"Sword light 3": 2147277164,
	"Sword light 4": 708344352,
	"Sword pause thrust": 1137287928,
	"Sword heavy": 1617811996,
	"Sword dash cut": 1805481384,
	"Sword spinning leap": 472840852,
	"Sword riposte": 1372927384,
	"Sword dodge counter": 1772855104,
	"Spell burst": 1494866592,
	"Spell finisher": 296410512,
	"Spell then dash": 205324992,
	"Shield block": 1007909928,
	"Shield parry": 1937802016,
	"Combo 19": 0
}
var focus_y := INF # world height of the visible foe, when locked
var _guard_anchor := {}
var _lowering := false
var _lower_after_sweep := false
var _impact_age := 0.0
var _ready_age := INF
var _ready_only := false
var _handoff := 0.0
var _brace_feet := {}
var _raise_time := 0.0
var _block_age := INF

static var user_path := "user://combos.json"
const TYPES := ["swing", "heavy", "spell", "dodge"]
## [key, label, min, max, step]. Angles in degrees, distances in metres,
## spins in whole turns (3 = three full spins by that beat).
const PARAMS := [
	["Body", [
		["twist", "Waist twist (left +)", -120.0, 120.0, 1.0],
		["bend", "Bend forward", -45.0, 80.0, 1.0],
		["lean", "Lean sideways (left +)", -45.0, 45.0, 1.0],
		["crouch", "Crouch (m)", 0.0, 0.6, 0.01],
		["tuck", "Pull feet up (m, in the air)", 0.0, 0.6, 0.01],
		["head", "Head turn (left +)", -70.0, 70.0, 1.0],
	]],
	["Right arm (weapon)", [
		["r_lift", "Lift out to the side", -20.0, 180.0, 1.0],
		["r_reach", "Swing forward (180 = overhead)", -60.0, 200.0, 1.0],
		["r_elbow", "Elbow bend", 0.0, 150.0, 1.0],
	]],
	["Left arm", [
		["l_lift", "Lift out to the side", -20.0, 180.0, 1.0],
		["l_reach", "Swing forward (180 = overhead)", -60.0, 200.0, 1.0],
		["l_elbow", "Elbow bend", 0.0, 150.0, 1.0],
	]],
	["Whole body", [
		["height", "Jump height (m)", 0.0, 3.0, 0.05],
		["forward", "Travel forward (m)", -4.0, 8.0, 0.05],
		["side", "Travel sideways (m, left +)", -6.0, 6.0, 0.05],
		["spin_y", "Spin round (turns)", -5.0, 5.0, 0.05],
		["spin_x", "Flip forward (turns)", -3.0, 3.0, 0.05],
		["spin_z", "Cartwheel (turns)", -3.0, 3.0, 0.05],
	]],
]
const SPINS := ["spin_y", "spin_x", "spin_z"]
const KEEP := ["forward", "side"] # travel stays where the combo ended
const SPINE := [["Hips", 0.25], ["Spine", 0.25], ["Chest", 0.25], ["UpperChest", 0.25]]
const PIVOT := Vector3(0, 1.0, 0) # spins turn round the middle of the body

var model: Node3D # the node to move for travel, height and spins
var base := Transform3D() # model's standing transform
var combo: Dictionary = {}
var time := 0.0
var speed := 1.0
var playing := false
var frozen := false # studio: hold the pose at `time`
## In the game (C4b) the body itself walks the travel: the model only jumps and
## spins, and `travel` (settler space, metres) is read by the player each frame.
var body_travel := false
var travel := Vector3.ZERO
var pause_left := 0.0 # hit-stop: hold the pose this many seconds
# Only the local player arms this marker. The render tick can get ahead of
# physics. Hold the contact pose until due_hits reports a hit or a miss.
var pending_contact := INF
# Last live light sample, shared with the trail after all bone modifiers run.
var light_frame := -1.0


static func keys() -> Array:
	var out := []
	for group in PARAMS:
		for spec in group[1]:
			out.append(spec[0])
	return out


static func neutral() -> Dictionary:
	var pose := {}
	for key in keys():
		pose[key] = 0.0
	return pose


static func new_beat(at: float) -> Dictionary:
	return {"at": at, "type": "swing", "hit": true, "pose": neutral()}


## Every combo the game knows: the shipped file, then Nick's saved ones on top.
static func load_all() -> Array:
	var by_name := {}
	var order := []
	for path in [DATA, user_path]:
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (parsed is Dictionary):
			continue
		for item: Dictionary in parsed.get("combos", []):
			var name := str(item.get("name", "Combo"))
			if not by_name.has(name):
				order.append(name)
			var loaded := tidy(item)
			if path == DATA:
				LightMotion.register(loaded)
			if path == user_path and by_name.has(name) and OLD_POSES.has(name):
				_upgrade_poses(loaded, by_name[name])
			by_name[name] = loaded
	var out := []
	for name in order:
		out.append(by_name[name])
	return out


static func _upgrade_poses(saved: Dictionary, bundled: Dictionary) -> void:
	if saved.beats.size() != bundled.beats.size():
		return
	var fields := keys()
	fields.sort()
	var stamp := 0
	for beat: Dictionary in saved.beats:
		for field in fields:
			stamp = (stamp * 31 + roundi(float(beat.pose[field]) * 10000.0)) & 0x7fffffff
	if stamp == OLD_POSES[saved.name]:
		for i in saved.beats.size():
			saved.beats[i].pose = bundled.beats[i].pose.duplicate()


## Fill missing fields so older or hand-written combos always work.
static func tidy(item: Dictionary) -> Dictionary:
	var out := item.duplicate(true)
	out["name"] = str(out.get("name", "Combo"))
	out["recover"] = float(out.get("recover", 0.45))
	var beats := []
	for beat: Dictionary in out.get("beats", []):
		var b := new_beat(float(beat.get("at", 0.0)))
		b.type = str(beat.get("type", "swing")) if str(beat.get("type", "swing")) in TYPES else "swing"
		b.hit = bool(beat.get("hit", true))
		var pose: Dictionary = beat.get("pose", {})
		for key in keys():
			b.pose[key] = float(pose.get(key, 0.0))
		beats.append(b)
	beats.sort_custom(func(a, b): return float(a.at) < float(b.at))
	out["beats"] = beats
	return out


## Save Nick's combos (and a dated copy next to it, like the feel lab).
static func save_all(combos: Array) -> String:
	var text := JSON.stringify({"combos": combos}, "\t")
	var file := FileAccess.open(user_path, FileAccess.WRITE)
	if not file:
		return ""
	file.store_string(text)
	file.close()
	var folder := user_path.get_base_dir().path_join("combos")
	DirAccess.make_dir_recursive_absolute(folder)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var copy := FileAccess.open(folder.path_join("combos_%s.json" % stamp), FileAccess.WRITE)
	if copy:
		copy.store_string(text)
	return ProjectSettings.globalize_path(user_path)


static func length_of(item: Dictionary) -> float:
	var beats: Array = item.get("beats", [])
	if beats.is_empty():
		return 0.0
	return float(beats[-1].at) + float(item.get("recover", 0.45))


## The body's pose at time t (seconds from the start of the combo). Starts and
## ends standing; jumps land; spins end on whole turns; travel is kept.
static func sample(item: Dictionary, t: float) -> Dictionary:
	var beats: Array = item.get("beats", [])
	if beats.is_empty():
		return neutral()
	var frames := []
	if float(beats[0].at) > 0.001:
		frames.append({"at": 0.0, "pose": item.get("_from", neutral())})
	for beat in beats:
		frames.append(beat)
	var last: Dictionary = beats[-1].pose
	var rest: Dictionary = item.get("_return", neutral()).duplicate()
	for key in KEEP:
		rest[key] = last[key]
	for key in SPINS:
		rest[key] = round(float(last[key]))
	frames.append({"at": float(beats[-1].at) + float(item.get("recover", 0.45)), "pose": rest})
	var a: Dictionary = frames[0]
	var b: Dictionary = a
	for i in range(1, frames.size()):
		b = frames[i]
		if t <= float(b.at):
			break
		a = b
	var span := float(b.at) - float(a.at)
	var f := 1.0 if span <= 0.0 else clampf((t - float(a.at)) / span, 0.0, 1.0)
	var smooth := f * f * (3.0 - 2.0 * f)
	var pose := {}
	for key in keys():
		var from := float(a.pose.get(key, 0.0))
		var to := float(b.pose.get(key, 0.0))
		# Spins and travel keep an even speed through a beat; the body eases.
		var g := f if key in SPINS or key in KEEP else smooth
		if key == "height":
			# A jump arcs: up fast, hang, come down.
			g = sin(f * PI * 0.5) if to > from else 1.0 - cos(f * PI * 0.5)
		pose[key] = lerpf(from, to, g)
	if LightMotion.supports(item):
		LightMotion.sample(item, t, pose)
		return pose
	# Footwork is visual only. Movement and hit times still use the original tracks.
	var move_name := str(item.get("name",""))
	var plant := clampf(float(pose.crouch)/.26,0.,1.)
	match move_name:
		"Sword heavy":
			pose.spread = .22*plant
		"Sword pause thrust", "Sword dash cut":
			pose.stride = .47*plant*clampf(t/float(beats[1].at),0.,1.) if beats.size()>1 else 0.
		"Sword light 3":
			pose.stride = .16*plant
		"Sword light 1", "Sword light 2":
			pose.hip_lead = (float(b.pose.twist)-float(a.pose.twist))*.17*sin(PI*f)
		"Shield block", "Shield parry":
			pose.cover = clampf(float(pose.crouch)/.17,0.,1.)
			pose.press = pose.cover if move_name=="Shield parry" else 0.
			if item.has("_return"):
				var peak := float(beats[0].at)
				# The elbow follows the hips out. The arm keeps falling as the
				# torso unwinds, then scoops back up through a different arc.
				var finish := length_of(item)
				var back := clampf((t - peak) / (finish - peak), 0.0, 1.0)
				var sweep := smoothstep(0.0, peak, t) * (1.0 - smoothstep(0.055, 0.94, back))
				var turn := smoothstep(0.0, peak * 0.80, t) * (1.0 - smoothstep(0.0, 0.86, back))
				pose.return_phase = back
				pose.load_ratio = 1.0 - smoothstep(0.0, peak * 0.62, t)
				pose.dip = sin(PI * back) * sin(PI * back)
				pose.lift = smoothstep(0.62, 0.85, back) * (1.0 - smoothstep(0.85, 1.0, back))
				pose.press = sweep
				pose.sweep = sweep
				pose.twist += 38.0 * turn
				pose.head -= 30.0 * turn
				pose.hip_lead = 7.0 * sin(PI * clampf(t / peak, 0.0, 1.0))
				pose.sway = 0.066 * turn
				pose.lean -= 6.0 * turn + 3.0 * float(pose.dip)
				pose.r_reach -= 18.0 * turn
	return pose


## The enemy can recoil during our pause. Keep the contact pose still,
## then catch up to the visible surface without snapping the arm to it.
func track_focus(world_y: float, delta: float) -> void:
	if pause_left > 0.0 or time >= pending_contact:
		return
	if not is_finite(focus_y) or not is_finite(world_y):
		focus_y = world_y
	else:
		focus_y = move_toward(focus_y, world_y, 2.8 * delta)


func play(item: Dictionary, play_speed := 1.0) -> void:
	_handoff = ready_weight(_ready_age) if item.get("name") == "Sword riposte" else 0.0
	_ready_only = false
	_ready_age = 0.0 if body_travel and item.get("name") == "Shield parry" and item.has("_return") else INF
	_impact_age = 0.0
	_brace_feet.clear()
	_lower_after_sweep = false
	light_frame = -1.0
	pending_contact = INF
	_lowering = false
	_guard_anchor.clear()
	if body_travel and playing and str(combo.get("name", "")).begins_with("Sword light") and str(item.get("name", "")).begins_with("Sword light"):
		var previous := sample(combo, display_time())
		for key in KEEP + SPINS:
			previous[key] = 0.0
		item = item.duplicate()
		item["_from"] = previous
	else:
		focus_y = INF
	combo = item
	travel = Vector3.ZERO
	time = 0.0
	speed = play_speed
	playing = true
	frozen = false
	active = true


func hold(item: Dictionary, at: float) -> void:
	if not (playing and combo.has("_return") and item.get("name") == "Shield block"):
		_ready_age = INF
	_ready_only = false
	_handoff = 0.0
	_lower_after_sweep = false
	_block_age = INF
	pending_contact = INF
	focus_y = INF
	var returning := combo.has("_return") and playing
	_lowering = false
	_guard_anchor.clear()
	combo = item
	time = at
	if body_travel and item.get("name") == "Shield block":
		_raise_time = minf(at, 0.1)
		time = at if returning or item.has("_raised") else 0.0
	playing = false
	frozen = true
	active = true


func absorb_block() -> void:
	if frozen and combo.get("name") == "Shield block":
		_block_age = 0.0


## A quick give and a slower return, sampled from the held pose each frame.
static func block_weight(age: float) -> float:
	return smoothstep(0.0, 0.055, age) * (1.0 - smoothstep(0.055, 0.24, age))


## Let a successful tap finish its arc even after protection ends.
## A counter, dodge or new guard still replaces this pose immediately.
func finish_sweep() -> bool:
	if not playing or not combo.has("_return") or combo.get("name") != "Shield parry":
		return false
	_lower_after_sweep = true
	return true


func lower_guard() -> void:
	if not frozen or combo.get("name") != "Shield block":
		stop()
		return
	_lowering = true
	frozen = false
	playing = true
	pause_left = 0.0
	speed = 1.0


func stop() -> void:
	_ready_only = false
	_ready_age = INF
	_handoff = 0.0
	light_frame = -1.0
	pending_contact = INF
	_light_feet.reset()
	_guard_anchor.clear()
	_lowering = false
	if get_skeleton():
		_reset_guard(get_skeleton())
	playing = false
	frozen = false
	active = false
	if is_instance_valid(model):
		model.transform = base


func display_time() -> float:
	return minf(time, pending_contact)


func _process_modification_with_delta(delta: float) -> void:
	_ready_age += delta
	if _ready_only:
		if ready_weight(_ready_age) <= 0.0:
			stop()
		else:
			_ready_arm(get_skeleton(), ready_weight(_ready_age))
		return
	if combo.is_empty() or not (playing or frozen):
		return
	if frozen and body_travel and combo.get("name") == "Shield block":
		_block_age += delta
		time = minf(float(combo.beats[0].at), time + delta * float(combo.beats[0].at) / maxf(_raise_time, 0.001))
	if _lowering:
		time -= delta * maxf(float(combo.beats[0].at), 0.001) / 0.1
		if time <= 0.0:
			var elapsed := _ready_age
			stop()
			# Let locomotion resume while only the right arm finishes its cue.
			if ready_weight(elapsed) > 0.0:
				_ready_age = elapsed
				_ready_only = true
				active = true
				_ready_arm(get_skeleton(), ready_weight(elapsed))
			return
	elif playing and pause_left > 0.0:
		_impact_age += minf(delta, pause_left)
		pause_left -= delta
	elif playing:
		time += delta * speed
		if time >= length_of(combo):
			if combo.has("_return"):
				var lower := _lower_after_sweep
				var final_pose: Dictionary = combo["_return"]
				hold({"name": "Shield block", "_raised": true, "beats": [{"at": 0.08, "pose": final_pose}]}, 0.08)
				apply(sample(combo, time))
				if lower:
					lower_guard()
				return
			apply(sample(combo, length_of(combo)))
			stop()
			return
	var pose := sample(combo, display_time())
	if pose.has("sweep"):
		absorb_parry(pose, _impact_age)
	apply(pose)


## Keep the contact frame, then let the arm compress while the strike is
## paused. The planted legs carry a little of that load into the counter.
static func absorb_parry(pose: Dictionary, age: float) -> void:
	var give := smoothstep(0.018, 0.105, age) * float(pose.load_ratio)
	var dip := float(pose.dip)
	pose.give = give
	# Catch the weight on the rear boot, drive across to the lead knee,
	# then gather the rear boot under the hip as the shield comes up.
	var back := float(pose.return_phase)
	var spread := smoothstep(0.012, 0.116, age)
	var gather := smoothstep(0.24, 0.94, back)
	var planted := spread * (1.0 - gather)
	var drive := float(pose.sweep)
	pose.brace = planted
	pose.step_up = 0.082 * sin(PI * spread) + 0.062 * sin(PI * gather)
	pose.heel = 0.36 * drive * (1.0 - gather)
	pose.crouch += 0.125 * give + 0.066 * dip - 0.036 * drive
	pose.sway += 0.067 * drive - 0.088 * give
	pose.drive = -0.084 * give + 0.045 * drive
	pose.hip_lead += 9.0 * drive - 5.0 * give
	pose.bend -= 5.5 * give
	pose.twist -= 5.0 * give
	pose.l_elbow += 14.0 * give
	pose.l_reach -= 18.0 * give + 10.0 * dip
	pose.r_reach += 9.0 * give - 7.0 * dip


## Put the skeleton (and the model, for travel/jumps/spins) into `pose`.
func apply(pose: Dictionary) -> void:
	var sk := get_skeleton()
	if not sk:
		return
	# The settler's own space is the model's parent (the model itself may be
	# turned round to face forward).
	var space: Node3D = model.get_parent() if is_instance_valid(model) else sk
	# Character space -> skeleton space (rotation only).
	var rig := space.global_transform.affine_inverse() * sk.global_transform
	var light := pose.has("light_index")
	light_frame = float(pose.motion_frame) if light and float(pose.phase) < 1.6 else -1.0
	if light and is_instance_valid(model):
		# Solve in the unturned model frame. The previous spin must not
		# cancel this frame's rotation when we set model.transform below.
		rig = base * model.global_transform.affine_inverse() * sk.global_transform
	var to_skel := rig.basis.inverse().orthonormalized()
	# Feet stay planted while the hips crouch; tucked feet lift toward the hips.
	var feet := {}
	for side in ["Left", "Right"]:
		var foot := sk.find_bone(side + "Foot")
		if foot >= 0:
			feet[side] = sk.get_bone_global_pose(foot)
	# The idle clip keeps moving under the guard. Keep this short plant in
	# settler space so locomotion and network corrections still own the root.
	if pose.has("brace") and body_travel:
		if _brace_feet.is_empty():
			_brace_feet = feet.duplicate()
		var release := smoothstep(0.78, 1.0, float(pose.return_phase))
		for side in feet:
			var start: Transform3D = _brace_feet[side]
			feet[side] = start.interpolate_with(feet[side], release)
	var hips := sk.find_bone("Hips")
	if hips >= 0 and (light or float(pose.crouch) > 0.0):
		var g := sk.get_bone_global_pose(hips)
		var shift := Vector3(float(pose.get("sway", 0.0)), -float(pose.crouch), float(pose.get("drive", 0.0)))
		sk.set_bone_global_pose(hips, Transform3D(g.basis, g.origin + to_skel * shift))
	var turn := Basis(Vector3.UP, deg_to_rad(float(pose.twist))) * Basis(Vector3.RIGHT, deg_to_rad(float(pose.bend))) * Basis(Vector3.BACK, deg_to_rad(float(pose.lean)))
	var torso := Basis.IDENTITY
	for entry in SPINE:
		var bone := sk.find_bone(entry[0])
		if bone < 0:
			continue
		var share: float = entry[1]
		var lead := float(pose.get("hip_lead",0.)) * (1. if entry[0]=="Hips" else -1. if entry[0]=="Spine" else 0.)
		if light and entry[0] != "Hips":
			# Let the full spine absorb the difference between hip and chest yaw.
			lead = -float(pose.hip_lead) / 3.0
		var r := Basis(Vector3.UP, deg_to_rad(float(pose.twist) * share + lead)) * Basis(Vector3.RIGHT, deg_to_rad(float(pose.bend) * share)) * Basis(Vector3.BACK, deg_to_rad(float(pose.lean) * share))
		if light:
			torso = r * torso
		var g := sk.get_bone_global_pose(bone)
		sk.set_bone_global_pose(bone, Transform3D(to_skel * r * to_skel.inverse() * g.basis, g.origin))
	if not _light_feet.apply(self, sk, feet, pose):
		for side in feet:
			var target: Vector3 = feet[side].origin + to_skel * Vector3(0, float(pose.tuck), float(pose.tuck) * 0.3)
			var foot_sign := 1.0 if side=="Left" else -1.0
			target += to_skel * Vector3(foot_sign*float(pose.get("spread",0.)),0,(-1.18 if side=="Left" else .73)*float(pose.get("stride",0.)))
			var knee := to_skel * Vector3(0.2 if side == "Left" else -0.2, 0, 1)
			var sole: Basis = feet[side].basis
			if pose.has("brace"):
				var brace := float(pose.brace)
				if side == "Right":
					var yaw := Basis(Vector3.UP, -0.33 * brace)
					var roll := Basis(Vector3.RIGHT, float(pose.heel))
					var toe := Vector3(0, -0.09, 0.231)
					var step := Vector3(-0.205 * brace, float(pose.step_up), -0.095 * brace)
					target += to_skel * (step + yaw * (toe - roll * toe))
					sole = to_skel * yaw * roll * to_skel.inverse() * sole
					knee = to_skel * Vector3(-0.2 - 0.56 * brace + 0.29 * float(pose.sweep), 0, 1)
				else:
					knee = to_skel * Vector3(0.2 + 0.39 * float(pose.sweep), 0, 1)
			_two_bone(sk, side + "UpperLeg", side + "LowerLeg", side + "Foot", target, knee)
			var ankle := sk.find_bone(side+"Foot")
			sk.set_bone_global_pose(ankle,Transform3D(sole,sk.get_bone_global_pose(ankle).origin))
	if light:
		LightMotion.arms(self, sk, to_skel, pose, space, torso)
	else:
		# Arms: aim the upper arm, then bend the elbow. Angles are in the body's
		# space, so they ride along with the waist twist.
		for side in ["Right", "Left"]:
			var p := "r_" if side == "Right" else "l_"
			var out_sign := -1.0 if side == "Right" else 1.0
			var upper := turn * (Basis(Vector3.RIGHT, -deg_to_rad(float(pose[p + "reach"]))) * Basis(Vector3.BACK, out_sign * deg_to_rad(float(pose[p + "lift"]))) * Vector3.DOWN)
			# The elbow folds the forearm toward the front of the chest.
			var toward := turn * Vector3(-out_sign * 0.6, 0.4, 1.0)
			var perp := toward - upper * upper.dot(toward)
			if perp.length_squared() < 0.0001:
				perp = turn * Vector3.UP
			perp = perp.normalized()
			var bend := deg_to_rad(float(pose[p + "elbow"]))
			var fore := upper * cos(bend) + perp * sin(bend)
			_aim(sk, side + "UpperArm", side + "LowerArm", to_skel * upper)
			_aim(sk, side + "LowerArm", side + "Hand", to_skel * fore)
	if space.get("physique"):
		space.physique.guard.apply()
	# Keep the upper body in settler space while the walk drives both legs.
	if frozen and body_travel and combo.get("name") == "Shield block" and time >= float(combo.beats[0].at):
		for bone_name in ["Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "RightShoulder", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand"]:
			var index := sk.find_bone(bone_name)
			if index >= 0:
				if not _guard_anchor.has(index):
					_guard_anchor[index] = sk.get_bone_global_pose(index)
				sk.set_bone_global_pose(index, _guard_anchor[index])
	_guard_pose(sk,to_skel,pose)
	var carry := _handoff * (1.0 - smoothstep(0.0, 0.10, time))
	_ready_arm(sk, maxf(ready_weight(_ready_age), carry))
	var head := sk.find_bone("Head")
	if head >= 0:
		var r := Basis(Vector3.UP, deg_to_rad(float(pose.head)))
		if light:
			# Cancel the compounded spine rotation before adding the authored
			# gaze. Retain a small nod and bank, and share the turn with the neck.
			var gaze := Basis(Vector3.UP, deg_to_rad(pose.twist + pose.head))
			gaze *= Basis(Vector3.RIGHT, deg_to_rad(pose.bend * 0.28))
			gaze *= Basis(Vector3.BACK, deg_to_rad(pose.lean * 0.22))
			r = gaze * torso.transposed()
			var neck := sk.find_bone("Neck")
			if neck >= 0:
				var share := Basis.IDENTITY.slerp(r, 0.44)
				var n := sk.get_bone_global_pose(neck)
				n.basis = to_skel * share * to_skel.inverse() * n.basis
				sk.set_bone_global_pose(neck, n)
				r = r * share.transposed()
		var g := sk.get_bone_global_pose(head)
		sk.set_bone_global_pose(head, Transform3D(to_skel * r * to_skel.inverse() * g.basis, g.origin))
	if is_instance_valid(model):
		var spin := Basis(Vector3.UP, float(pose.spin_y) * TAU) * Basis(Vector3.RIGHT, float(pose.spin_x) * TAU) * Basis(Vector3.BACK, float(pose.spin_z) * TAU)
		var move := Vector3(float(pose.side), float(pose.height), float(pose.forward))
		var pivot := base.basis * sk.get_bone_global_rest(hips).origin if hips >= 0 else PIVOT
		if light and hips >= 0:
			# Keep the authored transfer in actor space throughout the turn.
			pivot = (rig * sk.get_bone_global_pose(hips).origin) - base.origin
		if body_travel:
			travel = Vector3(move.x, 0.0, move.z)
			move = Vector3(0.0, move.y, 0.0)
		var origin := base.origin + move + pivot - spin * pivot
		model.transform = Transform3D(spin * base.basis, origin)


func _aim(sk: Skeleton3D, bone_name: String, child_name: String, direction: Vector3) -> void:
	var bone := sk.find_bone(bone_name)
	var child := sk.find_bone(child_name)
	if bone < 0 or child < 0 or direction.length_squared() < 0.0001:
		return
	var g := sk.get_bone_global_pose(bone)
	var now := (sk.get_bone_global_pose(child).origin - g.origin).normalized()
	var q := Quaternion(now, direction.normalized())
	sk.set_bone_global_pose(bone, Transform3D(Basis(q) * g.basis, g.origin))


func _two_bone(sk: Skeleton3D, upper_name: String, lower_name: String, end_name: String, target: Vector3, pole: Vector3) -> void:
	var upper := sk.find_bone(upper_name)
	var lower := sk.find_bone(lower_name)
	var end := sk.find_bone(end_name)
	if upper < 0 or lower < 0 or end < 0:
		return
	var gu := sk.get_bone_global_pose(upper)
	var gl := sk.get_bone_global_pose(lower)
	var ge := sk.get_bone_global_pose(end)
	var s := gu.origin
	var a := s.distance_to(gl.origin)
	var b := gl.origin.distance_to(ge.origin)
	var to := target - s
	var d := clampf(to.length(), absf(a - b) + 0.01, a + b - 0.002)
	var u := to.normalized()
	var v := pole - u * pole.dot(u)
	if v.length_squared() < 0.0001:
		v = u.cross(Vector3.RIGHT)
	v = v.normalized()
	var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var middle := s + (u * cos_a + v * sqrt(1.0 - cos_a * cos_a)) * a
	var tip := s + u * d
	var q1 := Quaternion((gl.origin - s).normalized(), (middle - s).normalized())
	sk.set_bone_global_pose(upper, Transform3D(Basis(q1) * gu.basis, s))
	gl = sk.get_bone_global_pose(lower)
	ge = sk.get_bone_global_pose(end)
	var q2 := Quaternion((ge.origin - gl.origin).normalized(), (tip - gl.origin).normalized())
	sk.set_bone_global_pose(lower, Transform3D(Basis(q2) * gl.basis, gl.origin))
	sk.set_bone_global_pose(end, Transform3D(ge.basis, sk.get_bone_global_pose(end).origin))


func _reset_guard(sk: Skeleton3D) -> void:
	var plate := sk.get_node_or_null("ShieldArm/Shield") as Node3D
	if plate and plate.has_meta("carry"):
		plate.transform = plate.get_meta("carry")
		plate.remove_meta("carry")

func _guard_pose(sk: Skeleton3D, axes: Basis, pose: Dictionary) -> void:
	var weight := float(pose.get("cover",0.))
	if weight<=0.:
		_reset_guard(sk)
		return
	var plate := sk.get_node_or_null("ShieldArm/Shield") as Node3D
	if not plate:
		return
	if not plate.has_meta("carry"):
		plate.set_meta("carry",plate.transform)
	var rest: Transform3D = plate.get_meta("carry")
	# Clear the outside of the hip even on the wider builds. Apply this to
	# the anchored pose each frame so a held block never accumulates roll.
	var shoulder := sk.find_bone("RightUpperArm")
	var arm := sk.get_bone_global_pose(shoulder)
	arm.basis = Basis(axes.z, -0.06 * weight) * arm.basis
	sk.set_bone_global_pose(shoulder, arm)
	var hand := sk.find_bone("RightHand")
	var wrist := sk.get_bone_global_pose(hand)
	wrist.basis = Basis(axes.y, -0.54 * weight) * wrist.basis
	sk.set_bone_global_pose(hand, wrist)
	var recoil := block_weight(_block_age) if frozen and _block_age < 0.24 else 0.0
	if recoil > 0.0:
		var spine := sk.find_bone("Spine")
		var back := sk.get_bone_global_pose(spine)
		back.basis = Basis(axes.x, -0.085 * recoil) * back.basis
		sk.set_bone_global_pose(spine, back)
		var left := sk.find_bone("LeftUpperArm")
		var upper := sk.get_bone_global_pose(left)
		upper.basis = Basis(axes.x, 0.12 * recoil) * upper.basis
		sk.set_bone_global_pose(left, upper)
	var chest := sk.get_bone_global_pose(sk.find_bone("Chest")).origin
	var punch := float(pose.get("press",0.))
	var center := chest + axes * Vector3(.025+.07*punch,.113,.51+.15*punch)
	center -= axes * Vector3(0.0, 0.018, 0.064) * recoil
	var facing := axes * Basis(Vector3.UP,-.15*punch) * Basis(Vector3.RIGHT,-.16*recoil)
	if pose.has("sweep"):
		var sweep := float(pose.sweep)
		var give := float(pose.get("give", 0.0))
		var dip := float(pose.dip)
		# +X is left. The elbow folds in under load and trails the rim
		# through the low part of the recovery. The last lift settles high.
		var arc := 1.42 * sweep
		var offset := Vector3(
			0.025 + 0.67 * sin(arc) + 0.044 * give + 0.036 * dip,
			0.113 + 0.064 * sweep + 0.055 * sin(PI * sweep) - 0.051 * give - 0.214 * dip + 0.043 * float(pose.lift),
			0.51 - 0.42 * (1.0 - cos(arc)) - 0.025 * give - 0.082 * dip)
		center = chest + axes * offset
		facing = axes * Basis(Vector3.UP, arc * 0.90 + 0.14 * give)
		facing *= Basis(Vector3.RIGHT, -0.23 * give - 0.17 * sweep + 0.29 * dip)
		facing *= Basis(Vector3.BACK, -0.25 * give - 0.36 * dip + 0.22 * sweep)
		var palm := sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin
		var grip := center + facing * Vector3(-0.105, 0.065, -0.097)
		var pole := axes * Vector3(0.9, -0.85, 0.52 - 0.8 * sweep)
		var reach := maxf(smoothstep(0.0, 0.60, sweep), maxf(give, dip))
		if reach > 0.0:
			var elbow := sk.get_bone_global_pose(sk.find_bone("LeftLowerArm")).origin
			var upper := sk.get_bone_global_pose(sk.find_bone("LeftUpperArm")).origin
			_two_bone(sk, "LeftUpperArm", "LeftLowerArm", "LeftHand",
					palm.lerp(grip, reach), (elbow - upper).normalized().lerp(pole, reach))
	var forearm := sk.get_bone_global_pose(sk.find_bone("LeftLowerArm"))
	plate.transform = rest.interpolate_with(forearm.affine_inverse()*Transform3D(facing,center),weight)


## Raise after contact, keep the cue through the default counter window,
## then relax. The input controller alone decides whether a counter starts.
static func ready_weight(age: float) -> float:
	return smoothstep(0.215, 0.465, age) * (1.0 - smoothstep(0.8, 1.02, age))


func _ready_arm(sk: Skeleton3D, amount: float) -> void:
	if amount <= 0.0 or not sk or not is_instance_valid(model):
		return
	var tool := sk.get_node_or_null("ToolHand/Tool") as Node3D
	var fist := sk.get_node_or_null("SwordHand") as SkeletonModifier3D
	if not tool or not fist or not fist.active:
		return
	var space := model.get_parent() as Node3D
	var axes := (sk.global_basis.inverse() * space.global_basis).orthonormalized()
	var upper := sk.get_bone_global_pose(sk.find_bone("RightUpperArm")).origin
	var elbow := sk.get_bone_global_pose(sk.find_bone("RightLowerArm")).origin
	var hand := sk.find_bone("RightHand")
	var wrist := sk.get_bone_global_pose(hand)
	var length_m := upper.distance_to(elbow) + elbow.distance_to(wrist.origin)
	var target := upper + axes * Vector3(-0.19, -0.20, 0.50) * length_m
	var pole := axes * Vector3(-0.66, -0.82, -0.40)
	var start := wrist.basis
	_two_bone(sk, "RightUpperArm", "RightLowerArm", "RightHand",
			wrist.origin.lerp(target, amount), (elbow - upper).normalized().lerp(pole, amount))
	wrist = sk.get_bone_global_pose(hand)
	# Local +Y on the equipped model includes its authored socket rotation.
	var facing := Basis(Vector3.UP, 0.19) * Basis(Vector3.RIGHT, 1.44)
	var goal := axes * facing * tool.basis.orthonormalized().inverse()
	wrist.basis = start.orthonormalized().slerp(goal, amount)
	sk.set_bone_global_pose(hand, wrist)
