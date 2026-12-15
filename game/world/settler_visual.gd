extends Node3D
## C1: the player's body animation. Locomotion picks Walk, Jog or Sprint from
## speed and scales each clip to the ground it covers; one-shot actions
## (sidestep, roll, later swings) play over it and hand back when done.
## Clips: the settler's own Idle/Jump/Fall plus the "move" library built by
## tools/build_player_clips.py from Meshy's animation library.

const Movement = preload("res://world/movement.gd")
const Feel = preload("res://world/feel.gd")
const MOVE = preload("res://characters/player_clips.res")
const TwoHandSwing = preload("res://world/two_hand_swing.gd")
const SwordHand = preload("res://world/sword_hand.gd")
const ComboPose = preload("res://world/combo_pose.gd")
const TWO_HAND := &"two_hand" # feel.json clips.chop/mine value for the hand-built swings
const SWORD := &"sword" # C4b: a sword move (combo_pose.gd) is playing
## Ground speed (m/s) each clip shows at speed_scale 1, measured from the
## source clips' root motion. Tuned in the practice yard.
## Keyed by slot: a clip picked in the feel lab borrows its slot's number, and
## feel.json anim_rate.<slot> speeds or slows the legs to match.
const NATIVE := {"walk": 1.45, "jog": 3.6, "sprint": 6.4}
const WALK_TOP := 2.4 # below this: Walk (feel.json move.walk_below)
const SPRINT_FROM := (Movement.WALK + Movement.RUN) * 0.5 # above this: Sprint
const BLEND := 0.18

@onready var animation: AnimationPlayer = $Model/AnimationPlayer
@onready var mesh: MeshInstance3D = $Model/Rig/GeneralSkeleton/SettlerMesh
var action: StringName = &"" # the one-shot playing now, if any
var _action_left := 0.0
var _turn_left := 0.0
var _last_yaw := 0.0
var _downed := false
var _hitstop_left := 0.0
var _resume_scale := 1.0
var _tool: Node3D
var _tool_kind := ""
var _tool_left := 0.0
var _armed_weapon := "" # weapon to put back in hand after a two-handed swing
var _armed_left := 0.0
var _fall := &""
var _shield: Node3D
const Body = preload("res://characters/settler_body.gd")
var physique := Body.new()
var shape := {}
var appearance := {}
var painted := false
var porch: MeshInstance3D
@onready var original_mesh: ArrayMesh = mesh.mesh
var adapt: SkeletonModifier3D
var swing: TwoHandSwing
var sword_hand: SwordHand
var _flinch: ArmedFlinch
var combo: ComboPose # C4 Combo Studio poses (and, later, real combos)
@onready var _standing_transform: Transform3D = $Model.transform


func _ready() -> void:
	animation.add_animation_library(&"move", MOVE)
	animation.play(&"Idle")
	var skeleton := $Model/Rig/GeneralSkeleton as Skeleton3D
	if skeleton.find_bone("LeftHand") >= 0:
		adapt = preload("res://characters/settler_fit.gd").new()
		adapt.visual = self
		skeleton.add_child(adapt)
		swing = TwoHandSwing.new()
		swing.name = "TwoHandSwing"
		swing.settler = self
		swing.active = false
		skeleton.add_child(swing)
		combo = ComboPose.new()
		combo.name = "ComboPose"
		combo.model = $Model
		combo.base = _standing_transform
		combo.active = false
		skeleton.add_child(combo)
		_flinch = ArmedFlinch.new()
		_flinch.active = false
		skeleton.add_child(_flinch)
		# Fit the fingers after the body and combat layers finish moving the wrist.
		sword_hand = SwordHand.new()
		sword_hand.name = "SwordHand"
		sword_hand.active = false
		skeleton.add_child(sword_hand)
		sword_hand.setup(skeleton)
		set_shape(Body.LINEUP.default)
	_last_yaw = global_rotation.y


func set_shape(value: Dictionary) -> void:
	var clean := Body.clean(value)
	var style := preload("res://characters/appearance.gd").clean(value)
	var paint := value.has("skin") or value.has("face")
	if shape == clean and style==appearance and painted==paint:
		return
	var rebuild: bool = shape!=clean or appearance.get("face",-1)!=style.face or appearance.get("brows",-1)!=style.brows
	var dressed := style.has("outfit")
	rebuild = rebuild or dressed != appearance.has("outfit")
	appearance = style
	painted = paint
	if dressed:
		if not porch:
			porch = preload("res://characters/porch.gd").new()
			porch.bind(mesh)
		porch.palette(style)
		var socket := mesh.get_parent().get_node_or_null("Headwear")
		if socket:
			socket.free()
	if porch:
		porch.visible = dressed
		mesh.visible = not dressed
	if paint and not dressed:
		preload("res://characters/appearance.gd").apply(mesh,appearance)
	if not rebuild:
		return
	shape = clean
	physique.fit(mesh,original_mesh,shape,style.face,style.brows)
	if dressed:
		physique.size = shape.height / 181.0
	_standing_transform.basis = Basis.from_scale(Vector3.ONE * physique.size)
	$Model.transform = _standing_transform
	combo.base = _standing_transform


func tint_clothing(color: Color) -> void:
	for surface in mesh.mesh.get_surface_count():
		var shared := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if shared.resource_name == "Tunic":
			var cloth := shared.duplicate() as StandardMaterial3D
			cloth.albedo_color = color
			mesh.set_surface_override_material(surface, cloth)
			return


## Play a one-shot (move/Sidestep, move/Roll...) squeezed or stretched to
## last `seconds`. Locomotion resumes when it ends, unless `hold` is true:
## then the last frame stays (lying down after move/Down1) until
## release_action() or the next play_action (move/GetUp).
func play_action(clip: StringName, seconds: float, blend := 0.08, hold := false, from := 0.0) -> void:
	if not animation.has_animation(clip):
		return
	# Keep the configured action time. The stock full-body clips reset the
	# hips and feet in the middle of a swing. Custom F7 clips still play.
	if _flinch and _tool_kind == "sword" and not _downed and clip in [&"move/HitLight", &"move/HitHeavy"]:
		action = clip
		_action_left = seconds
		if _hitstop_left > 0.0:
			animation.speed_scale = _resume_scale
			_hitstop_left = 0.0
		_flinch.start(seconds, clip == &"move/HitHeavy")
		return
	var length := animation.get_animation(clip).length
	from = clampf(from, 0.0, length * 0.9)
	action = clip
	_action_left = INF if hold else seconds
	animation.play(clip, blend)
	animation.seek(from, true)
	animation.speed_scale = (length - from) / maxf(seconds, 0.05)
	_hitstop_left = 0.0


## C2: freeze the pose for a moment at the hit (hit-stop), then carry on.
func hit_stop(seconds: float) -> void:
	if swing and action == TWO_HAND:
		swing.freeze(seconds)
	if combo and action == SWORD:
		combo.pause_left = maxf(combo.pause_left, seconds)
	if seconds <= 0.0 or action == &"":
		return
	_resume_scale = animation.speed_scale if _hitstop_left <= 0.0 else _resume_scale
	_hitstop_left = seconds
	animation.speed_scale = 0.02


## C2 round 2: swing `tool` with both hands (two_hand_swing.gd), standing in
## the idle stance. Returns the seconds until it lands (0 if it can't).
func play_two_hand(tool: String, seconds: float, hold: float) -> float:
	if not swing or not has_clip(&"Idle"):
		return 0.0
	hold_tool("")
	var contact := swing.start(tool, seconds, hold)
	if contact <= 0.0:
		return 0.0
	play_action(&"Idle", seconds, 0.12)
	action = TWO_HAND
	return contact


## C4b: play a sword move (a combo from combos.json) over the idle stance.
## The model jumps and spins; the player walks the travel (combo.travel).
func play_move(item: Dictionary) -> void:
	if not combo or item.is_empty():
		return
	if _flinch:
		_flinch.active = false
	if swing:
		swing.stop()
	var duration := ComboPose.length_of(item) + 0.05
	if ComboPose.LightMotion.supports(item):
		# Do not restart or accelerate the underlying idle on each click.
		if animation.assigned_animation != &"Idle":
			animation.play(&"Idle", 0.09)
		animation.speed_scale = 1.0
		_action_left = duration
		_hitstop_left = 0.0
	else:
		play_action(&"Idle", duration, 0.1)
	action = SWORD
	combo.body_travel = true
	combo.pause_left = 0.0
	combo.play(item)


## C4b: hold one beat of a move over whatever the legs are doing (the shield
## up while RMB is down: you can still walk, the feet follow the walk).
func hold_move(item: Dictionary, at: float) -> void:
	if not combo or item.is_empty():
		return
	if _flinch:
		_flinch.active = false
	if action == SWORD:
		action = &""
		_action_left = 0.0
	combo.body_travel = true
	combo.hold(item, at)


func end_move() -> void:
	if combo and (combo.playing or combo.frozen):
		combo.stop()
	if action == SWORD:
		action = &""
		_action_left = 0.0
	if swing and swing.kind.begins_with("hammer"):
		swing.stop()
		if action == TWO_HAND:
			action = &""
			_action_left = 0.0


## A two-handed weapon move (the hammer): the swing shows its own tool.
## `hold` > 0 keeps the last key (the brace while RMB is down).
func play_weapon_swing(swing_name: String, seconds: float, hold := 0.0) -> void:
	if combo and (combo.playing or combo.frozen):
		combo.stop()
	if hold > 0.0 and swing and swing.kind == swing_name and swing.hold_left > 0.0:
		swing.hold_left = hold
		return
	play_two_hand(swing_name, seconds, hold)


## C4b: sword in the right hand and shield on the left arm for `seconds`
## (refreshed by every move); 0 puts them away.
## The hammer is two-handed: no shield, and while a hammer swing plays the
## swing shows its own tool (two_hand_swing.gd), so the hand stays empty.
func arm(seconds: float, weapon := "sword") -> void:
	var swinging := weapon != "sword" and action == TWO_HAND
	_armed_weapon = weapon
	_armed_left = seconds
	hold_tool(weapon if seconds > 0.0 and not swinging else "", seconds)
	_show_shield(seconds > 0.0 and weapon == "sword")


func armed() -> bool:
	return _tool_kind in ["sword", "hammer"] or (action == TWO_HAND and swing != null and swing.kind.begins_with("hammer"))


func _show_shield(on: bool) -> void:
	if not on:
		if _shield:
			_shield.queue_free()
			_shield = null
		return
	if _shield:
		return
	var spec: Variant = Feel.get_value("tools", "shield")
	var skeleton := $Model/Rig/GeneralSkeleton as Skeleton3D
	if not (spec is Dictionary) or not ResourceLoader.exists(str(spec.model)) or skeleton.find_bone(str(spec.bone)) < 0:
		return
	var arm_bone := BoneAttachment3D.new()
	arm_bone.name = "ShieldArm"
	arm_bone.bone_name = str(spec.bone)
	skeleton.add_child(arm_bone)
	var model: Node3D = load(str(spec.model)).instantiate()
	var box := AABB()
	var first := true
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var piece: AABB = part.transform * part.get_aabb()
		box = piece if first else box.merge(piece)
		first = false
	var s := float(spec.size) / maxf(maxf(box.size.x, box.size.y), 0.001)
	var holder := Node3D.new()
	holder.name = "Shield"
	var turn: Array = spec.get("turn", [0, 0, 0])
	var offset: Array = spec.get("offset", [0, 0, 0])
	holder.rotation_degrees = Vector3(turn[0], turn[1], turn[2])
	holder.position = Vector3(offset[0], offset[1], offset[2])
	holder.add_child(model)
	model.scale = Vector3.ONE * s
	model.position = -box.get_center() * s
	arm_bone.add_child(holder)
	_shield = arm_bone


## C2: a tool (feel.json tools.<kind>) in the right hand while swinging.
## kind "" puts it away.
## Forge bench (F12): which sword this settler holds. {} = feel.json's sword;
## {"whole": tier} = that tier's Meshy sword; {"blade","guard","grip","pommel"}
## = a forged mix (sword_forge.gd).
var sword_pick := {}


func set_sword(pick: Dictionary) -> void:
	sword_pick = pick.duplicate()
	if _tool_kind == "sword":
		var left := _tool_left
		_tool_kind = ""
		hold_tool("sword", left)


## A tool_mesh spec for a forge bench pick (see sword_pick).
static func sword_spec(pick: Dictionary) -> Dictionary:
	var Forge := preload("res://world/sword_forge.gd")
	if pick.has("whole"):
		var row: Dictionary = Forge.tiers().get(int(pick.whole), {})
		return row
	var sword := Forge.forge(pick)
	var spec := Forge.hold_spec(sword)
	spec.node = sword
	return spec


func hold_tool(kind: String, seconds := 0.0) -> void:
	_tool_left = seconds
	if kind == _tool_kind:
		return
	_tool_kind = kind
	if sword_hand:
		sword_hand.release()
	if _tool:
		_tool.name = "OldToolHand" # frees next frame; keep the name free for the new one
		_tool.queue_free()
		_tool = null
	var spec: Variant = Feel.get_value("tools", kind)
	if kind == "sword" and not sword_pick.is_empty():
		spec = sword_spec(sword_pick)
	if kind == "" or not (spec is Dictionary) or not (spec.get("node") is Node3D or ResourceLoader.exists(str(spec.model))):
		return
	var skeleton := $Model/Rig/GeneralSkeleton as Skeleton3D
	if skeleton.find_bone("RightHand") < 0:
		return
	var hand := BoneAttachment3D.new()
	hand.name = "ToolHand"
	hand.bone_name = "RightHand"
	skeleton.add_child(hand)
	_tool = hand
	hand.add_child(tool_mesh(spec, sword_hand if kind == "sword" else null))


## The tool model laid along the hand: grip at the hand, head along +Y
## before feel.json's "turn" (degrees) fits it to the hand bone.
static func tool_mesh(spec: Dictionary, fist: SwordHand = null) -> Node3D:
	# A forged sword (sword_forge.gd) comes in as a built node under "node".
	var model: Node3D = spec.node if spec.get("node") is Node3D else load(str(spec.model)).instantiate()
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var part: AABB = (_local_to(model, mesh) if spec.get("node") is Node3D else mesh.transform) * mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	# The tool's long axis: x (the C2 tools) or y (upright weapons like the sword).
	var axis := 1 if str(spec.get("axis", "x")) == "y" else 0
	var s := float(spec.length) / maxf(box.size[axis], 0.001)
	var head := 1.0 if float(spec.head) >= 0.0 else -1.0
	var butt := box.get_center()[axis] - head * box.size[axis] * 0.5
	var grip := box.get_center()
	grip[axis] = butt + head * box.size[axis] * float(spec.grip)
	if model.has_meta("grip_y"):
		# Forge pieces are already in metres. Their meshes keep unused vertices
		# from the source tiers, so a merged AABB can misplace the handle.
		s = 1.0
		grip = Vector3(0, float(model.get_meta("grip_y")), 0)
	elif fist and axis == 1:
		# Meshy swords are centred on Y. Off-centre decorations on a guard
		# should not shift the grip. Whole tiers have authored grip boundaries.
		grip.x = 0.0
		grip.z = 0.0
		if spec.has("cuts") and spec.cuts.size() >= 4:
			grip.y = (float(spec.cuts[2]) + float(spec.cuts[3])) * 0.5
	var holder := Node3D.new()
	holder.name = "Tool"
	var turn: Array = spec.get("turn", [0, 0, 0])
	holder.rotation_degrees = Vector3(turn[0], turn[1], turn[2])
	var align := Node3D.new()
	if axis == 0:
		align.rotation.z = PI * 0.5 * head
	elif head < 0.0:
		align.rotation.z = PI
	holder.add_child(align)
	align.add_child(model)
	model.scale = Vector3.ONE * s
	model.position = -grip * s
	if fist:
		# Follow the equipped mesh, including assembled blades whose bounding
		# boxes contain unused vertices from their source tiers.
		var tip: float = box.end[axis] if head > 0 else box.position[axis]
		fist.blade_span = absf(float(model.get_meta("tip_y", tip)) - grip[axis]) * s
		fist.equip(holder, model, grip)
	return holder


## A descendant's transform relative to `root` (works outside the tree).
static func _local_to(root: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = node
	while at and at != root:
		if at is Node3D:
			t = (at as Node3D).transform * t
		at = at.get_parent()
	return t


func has_clip(clip: StringName) -> bool:
	return animation.has_animation(clip)


## Let go of a held action; locomotion takes over on the next update.
func release_action() -> void:
	if action == SWORD and combo:
		combo.stop()
	action = &""
	if swing:
		swing.stop()
	_action_left = 0.0


func set_downed(value: bool, fall: String, settled := false) -> void:
	if value==_downed and (not value or _fall==StringName(fall)):
		return
	if _flinch:
		_flinch.active = false
	_downed = value
	_fall = StringName(fall)
	release_action()
	$Model.transform = _standing_transform
	if not value:
		return
	if has_clip(_fall):
		play_action(_fall,float(Feel.get_value("health","down_seconds")),-1.0,true)
		if settled:
			animation.seek(animation.get_animation(_fall).length,true)
	else:
		# Older movement libraries can still show a quiet ground pose.
		animation.play(&"Idle")
		animation.seek(0.0,true)
		animation.pause()
		$Model.rotate_x(-PI/2)

func locomotion_clip(speed: float, grounded: bool, rising: bool) -> StringName:
	if not grounded:
		return &"Jump" if rising else &"Fall"
	var slot := locomotion_slot(speed)
	return Feel.clip(slot) if has_clip(Feel.clip(slot)) else &"Idle"


func locomotion_slot(speed: float) -> String:
	if speed > (Movement.jog_speed() + Movement.sprint_speed()) * 0.5:
		return "sprint"
	if speed > Feel.number("move", "walk_below", WALK_TOP):
		return "jog"
	if speed > 0.18:
		return "walk"
	return "idle"


func update_motion(motion: Vector3, grounded: bool, delta := 1.0 / 60.0) -> void:
	var yaw := global_rotation.y
	var turn_rate := angle_difference(_last_yaw, yaw) / maxf(delta, 0.001)
	_last_yaw = yaw
	if _hitstop_left > 0.0:
		_hitstop_left -= delta
		if _hitstop_left <= 0.0:
			animation.speed_scale = _resume_scale
		return
	if _armed_left > 0.0:
		_armed_left -= delta
		var swing_shown := swing != null and swing.weight > 0.35
		if _tool_kind == "" and action != TWO_HAND and not swing_shown and _armed_left > 0.0:
			hold_tool(_armed_weapon, _armed_left)
	if _tool_kind != "":
		_tool_left -= delta
		if _tool_left <= 0.0:
			hold_tool("")
			_show_shield(false)
	if action != &"":
		_action_left -= delta
		if _action_left > 0.0:
			return
		action = &""
	if _downed:
		return
	var speed := Vector2(motion.x, motion.z).length()
	if swing and speed > 0.4 and swing.swinging() and action != TWO_HAND:
		swing.stop() # walking off puts the tool away
	var next := locomotion_clip(speed, grounded, motion.y > 0.25)
	# Turning on the spot: a small step turn instead of sliding round.
	_turn_left -= delta
	var resting := has_clip(Feel.clip("idle")) and next == Feel.clip("idle") or next == &"Idle"
	if resting and absf(turn_rate) > 3.0 and _turn_left <= 0.0:
		next = &"move/TurnLeft" if turn_rate > 0.0 else &"move/TurnRight"
		_turn_left = 0.45
	elif resting and _turn_left > 0.0:
		next = animation.assigned_animation
	if animation.assigned_animation != next:
		animation.play(next, BLEND)
	var slot := locomotion_slot(speed)
	if NATIVE.has(slot) and next == Feel.clip(slot):
		animation.speed_scale = clampf(speed / (NATIVE[slot] * physique.size), 0.7, 1.6) * Feel.number("anim_rate", slot, 1.0)
	elif next == &"Jump":
		animation.speed_scale = 2.0
	else:
		animation.speed_scale = 1.0


## React on top of the current pose without replacing its grounded legs.
## Run after the combo and before the sword-hand contact probe.
class ArmedFlinch extends SkeletonModifier3D:
	var elapsed := 0.0
	var duration := 0.0
	var start_angle := 0.0
	var peak_angle := 0.0
	var angle := 0.0

	func start(seconds: float, heavy: bool) -> void:
		elapsed = 0.0
		duration = seconds
		start_angle = angle if active else 0.0
		peak_angle = 24.0 if heavy else 15.0
		active = true

	func _process_modification_with_delta(delta: float) -> void:
		elapsed += delta
		if elapsed >= duration:
			active = false
			return
		var rise := minf(0.09, duration * 0.27)
		angle = lerpf(start_angle, peak_angle, smoothstep(0.0, rise, elapsed))
		angle *= 1.0 - smoothstep(rise, duration, elapsed)
		var sk := get_skeleton()
		# The shoulders roll back with the chest. Keep the chin tucked.
		for joint in [["Spine", 0.55], ["Chest", 0.45], ["Neck", -0.55]]:
			var bone := sk.find_bone(joint[0])
			if bone < 0:
				continue
			var pose := sk.get_bone_global_pose(bone)
			var amount := deg_to_rad(angle * float(joint[1]))
			pose.basis = Basis(Vector3.UP, -amount * 0.35) * Basis(Vector3.RIGHT, -amount) * pose.basis
			sk.set_bone_global_pose(bone, pose)
