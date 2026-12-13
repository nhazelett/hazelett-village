extends RefCounted
## Local presentation for either a controlled or interpolated settler. Contacts
## follow the displayed gait so body scale and the animation lab keep working.
const Surface = preload("res://world/foot_surface.gd")
const Feel = preload("res://world/feel.gd")
const Movement = preload("res://world/movement.gd")
const SURFACES := ["grass","dirt","pine","wood","stone","water"]
const TAKES := 6
const BYTES := 9600 * 2
# Normalized left, right plants measured on the default rig's Foot/Toes bones.
# Jog and Walk begin already in contact. The alternate Sprint is in the F7 lab.
const PLANTS := {
	&"move/Walk":Vector2(.48,0),
	&"move/Jog":Vector2(0,.49),
	&"move/SprintB":Vector2(.085,.60),
	&"move/Sprint":Vector2(.24,.81)
}
static var _clips: Array[AudioStreamWAV] = []
var _rng := RandomNumberGenerator.new()
var _bags := {}
var _last := {}
var _players: Array[AudioStreamPlayer3D] = []
var _bones := PackedInt32Array()
var _rig: Skeleton3D
var _probe := PhysicsRayQueryParameters3D.new()
var _previous := Vector3.INF
var _clip := &""
var _phase := 0.0
var _cooldown := 0.0
var _gain := 0.0

# The player scene carries the finished mix. Slice it just once for the
# whole viewport, and only ever play one animation contact at a time per foot.
static func prepare(bank: AudioStreamWAV) -> void:
	if not _clips.is_empty():
		return
	var data := bank.data
	assert(bank.format == AudioStreamWAV.FORMAT_16_BITS and not bank.stereo)
	assert(bank.mix_rate == 24000 and data.size() == BYTES*TAKES*SURFACES.size())
	for i in SURFACES.size()*TAKES:
		var cut := AudioStreamWAV.new()
		cut.format = bank.format
		cut.mix_rate = bank.mix_rate
		cut.data = data.slice(i*BYTES,(i+1)*BYTES)
		_clips.append(cut)

func setup(body: CharacterBody3D, slot: int) -> void:
	_rng.seed = 739823 + slot*47
	_rig = body.get_node("Settler/Model/Rig/GeneralSkeleton")
	_bones = PackedInt32Array([_rig.find_bone("LeftFoot"),_rig.find_bone("RightFoot")])
	_probe.collision_mask = 1 # world surfaces, never another player
	_previous = body.global_position
	# Two voices let the previous sole finish scuffing as the next one lands.
	var left: AudioStreamPlayer3D = body.get_node("Footstep")
	prepare(left.stream as AudioStreamWAV)
	left.stream = null
	var right := left.duplicate() as AudioStreamPlayer3D
	right.name = "RightFootstep"
	body.add_child(right)
	_players = [left,right]
	_gain = left.volume_db - 3.0

func next_take(surface: String) -> int:
	var bag: Array = _bags.get(surface,[])
	if bag.is_empty():
		bag = range(TAKES)
		for i in range(TAKES-1,0,-1):
			var j := _rng.randi_range(0,i)
			var swap: int = bag[i]
			bag[i] = bag[j]
			bag[j] = swap
		if bag.back() == _last.get(surface,-1):
			bag.push_front(bag.pop_back())
		_bags[surface] = bag
	var take: int = bag.pop_back()
	_last[surface] = take
	return take

## Return one boot at a phase crossing. Never replay a backlog on a slow frame.
func contact(clip: StringName, phase: float, moving: bool, delta: float) -> int:
	_cooldown = maxf(0,_cooldown-delta)
	if not moving or clip == &"":
		_clip = &""
		return -1
	if clip != _clip:
		_clip = clip
		_phase = -.001 if phase < .18 else phase
	var prev := _phase
	_phase = phase
	if _cooldown > 0 or prev == phase:
		return -1
	var plants: Vector2 = PLANTS.get(clip,Vector2(0,.5))
	for side in 2:
		var t := plants[side]
		var crossed := prev < t and t <= phase
		if phase < prev: # animation looped through zero
			crossed = prev < t or t <= phase
		if crossed:
			_cooldown = .115
			return side
	return -1

func tick(body: CharacterBody3D, motion: Vector3, grounded: bool, delta: float) -> void:
	var advance := body.global_position - _previous
	_previous = body.global_position
	var speed := Vector2(motion.x,motion.z).length()
	var visual = body.get_node("Settler")
	var animation: AnimationPlayer = visual.animation
	var clip := animation.current_animation
	var moving: bool = grounded and visual.action == &"" and speed > .22 and advance.length_squared() < 2.25
	if moving:
		moving = clip == Feel.clip(visual.locomotion_slot(speed)) and animation.is_playing()
	var phase := animation.current_animation_position / maxf(.001,animation.current_animation_length) if moving else .0
	var side := contact(clip,phase,moving,delta)
	if side < 0:
		return
	var cam := body.get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_squared_to(body.global_position)>18.0*18.0:
		return
	var foot := body.global_position - Vector3.UP*Movement.HALF_HEIGHT
	if _bones[side] >= 0:
		var ankle := _rig.to_global(_rig.get_bone_global_pose(_bones[side]).origin)
		foot.x = ankle.x
		foot.z = ankle.z
	_probe.from = foot + Vector3.UP*.32
	_probe.to = foot - Vector3.UP*.38
	var hit := body.get_world_3d().direct_space_state.intersect_ray(_probe)
	if hit.is_empty():
		return
	foot = hit.position
	var marks = null
	for candidate in body.get_tree().get_nodes_in_group(&"step_marks"):
		if candidate.get_viewport() == body.get_viewport():
			marks = candidate
			break
	var surface := Surface.at(foot,hit.collider,marks.roots if marks else null)
	var voice := _players[side]
	voice.global_position = foot + Vector3.UP*.09
	voice.stream = _clips[SURFACES.find(surface)*TAKES+next_take(surface)]
	voice.pitch_scale = _rng.randf_range(.969,1.026) + (.009 if side else -.009)
	voice.volume_db = _gain + lerpf(-2.4,1.0,smoothstep(1.0,6.6,speed)) + _rng.randf_range(-.8,.6)
	voice.play()
	if marks:
		marks.step(foot,motion,surface,speed)
