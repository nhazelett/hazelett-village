extends Node3D
## Sample the game's villagers against the studio clock. The studio owns audio.
const Musician = preload("res://world/evening/musician.gd")
const Band = preload("res://world/evening/camp_band.gd")
const Morning = preload("res://world/evening/morning_view.gd")
const Human = preload("res://characters/meshy_humanoid.gd")
const Props = preload("res://world/evening/evening_props.gd")
const SONGS := {"Two Old Friends": "two_old_friends", "First Embers": "first_embers"}

var skeleton: Skeleton3D
var guard: RefCounted
var _actor: Human
var _bench: MeshInstance3D
var _musician: StudioMusician
var _band: Band
var _seat_clock := PackedFloat64Array()
var _posture: SkeletonModifier3D
var face_delta := Vector3.INF


# Observe the final requested wrist position before reach limits and clearance.
# A second IK pass supersedes the first. Foot targets never count as grips.
class StudioMusician extends Musician:
	var targets := {}

	func _bend(arm: String, forearm: String, hand: String, goal: Vector3, guide: Vector3) -> void:
		if hand.ends_with("Hand"):
			targets[hand.trim_suffix("Hand")] = goal
		super._bend(arm, forearm, hand, goal, guide)


func setup(id: String) -> void:
	_bench = Props.kit(self, "bench", Vector3.ZERO)
	if id == "mayor":
		_actor = Human.new()
		add_child(_actor)
		_actor.setup("res://art/meshy/characters/mayor.glb", 1.8)
		# Early builds have no posture modifier. On newer builds sample it
		# manually so overlays and the skinned mesh see the same pose.
		var source: Script = Morning
		var posture_script: Script = source.get_script_constant_map().get("HalePosture")
		if posture_script:
			_posture = posture_script.new()
			_posture.set("actor", _actor)
			_posture.active = false
			_actor.skeleton.add_child(_posture)
	else:
		_musician = StudioMusician.new()
		add_child(_musician)
		_musician.bench = _bench
		_musician.setup(id)
		_musician.set_process(false)
		_actor = _musician.model
		_band = Band.new()
		add_child(_band)
		_band.setup({"bramble": Vector3.ZERO, "clem": Vector3.ZERO})
	_actor.set_process(false)
	if _actor.face:
		_actor.face.set_process(false)
	skeleton = _actor.skeleton
	guard = _actor.guard
	_face_check()
	_actor.animation.stop() # Discard setup's Idle-to-Sit crossfade.
	seek(clips()[0], 0.0)


func clips() -> Array[String]:
	if _musician:
		return ["Two Old Friends", "First Embers", "Idle", "Walk", "Sit"]
	return ["Idle", "Walk", "Sit", "Wave"]


func duration(clip: String) -> float:
	if _musician and SONGS.has(clip):
		return _band.length_of(SONGS[clip])
	return _actor.animation.get_animation(clip).length


func grip() -> Dictionary:
	var world := {}
	if face_delta.is_finite():
		world.Face = {"actual":face_delta,"target":Vector3.ZERO}
	if _musician:
		for side: String in _musician.targets:
			world[side] = _musician.to_global(_musician.targets[side])
	return world


func seek(clip: String, t: float) -> void:
	var song: String = SONGS.get(clip, "")
	var base := &"Sit" if song != "" else StringName(clip)
	_bench.visible = base == &"Sit"
	# Start from the same pose even for bones without animation tracks.
	skeleton.reset_bone_poses()
	_actor._life_written.clear()
	var player := _actor.animation
	if not player.is_playing() or player.assigned_animation != base:
		player.play(base, 0.0)
	var length := player.get_animation(base).length
	if song == "":
		player.seek(clampf(t, 0.0, length) if base == &"Wave" else fposmod(t, length), true)
	if _musician:
		_perform(song, base, t)
	else:
		_pose_mayor(base, t)
	if _actor.face:
		# Fix blink phase to the timeline, including while paused.
		_actor.face.set("_blink_next", 2.0)
		_actor.face.call("_process", 1.0) # Settle the smile on this frame, even after a rewind.
		_actor.face.set("_blink_left", maxf(0.0, .205 - fposmod(t - 2.0, 4.1)))
		_actor.face.call("_process", 0.0)


func _perform(song: String, base: StringName, t: float) -> void:
	# Supply the real stem assignment and score without starting playback.
	if _band.active != song:
		_band.active = song
		_seat_clock.clear()
		var mapped := song != "" and FileAccess.file_exists(Band.SongMap.ROOT + song + ".json")
		_band.score = Band.SongMap.new(song) if mapped else null
		var id := _musician.who
		_band.players[id].stream = _band._part(song, id)
	_band.song_time = t
	if song != "":
		var length := _actor.animation.get_animation(base).length
		_actor.animation.seek(fposmod(_seat_time(t), length), true)
	_musician.seated = base == &"Sit"
	_musician.walking = base == &"Walk"
	_musician.targets.clear()
	if "_has_live_frame" in _musician:
		_musician.set("_has_live_frame", false)
	_musician.follow_band(_band)
	_musician.set_pose(t)


# The live model pauses Sit while a scored hand rests, except when Clem
# lowers her fiddle. Cache the accumulated clip time at the game's 60 Hz
# pose ticks so seeking backwards does not require replaying the skeleton.
func _seat_time(t: float) -> float:
	if not _band.score:
		return t
	var part: String = Band.INSTRUMENT[_musician.who]
	var frame := clampf(t, 0.0, _band.length_of(_band.active)) * 60.0
	var index := floori(frame)
	while _seat_clock.size() <= index + 1:
		var at := _seat_clock.size() / 60.0
		var elapsed := 0.0 if _seat_clock.is_empty() else _seat_clock[-1]
		var hold := _band.score.motion(part, at) == 0.0
		if hold and _musician.bow and _band.score.has_method("fiddle_lift"):
			hold = _band.score.call("fiddle_lift", at) == 1.0
		_seat_clock.append(elapsed if hold else elapsed + 1.0 / 60.0)
	return lerpf(_seat_clock[index], _seat_clock[index+1], frame - index)


func _pose_mayor(base: StringName, t: float) -> void:
	var edge := _bench.mesh.get_aabb().end
	_actor.seat_y = _bench.to_global(edge).y if _bench.visible else NAN
	_actor.seat_depth = edge.z if _bench.visible else 0.0
	if not _bench.visible:
		_actor.clear_seat()
	_actor.play(base)
	var relaxed := base in [&"Idle", &"Sit"]
	if "unfocused" in _actor:
		_actor.set("unfocused", relaxed)
		_actor.set("_idle_mix", 1.0 if relaxed else 0.0)
	_actor.curl_hands()
	_actor.add_life(t)
	_actor.keep_arms_clear()
	if _posture:
		_posture.set("rest", 1.0 if base == &"Idle" else 0.0)
		_posture.call("_process_modification")

# Projected portrait UVs are baked once. Compare them against the source
# mesh's frontal portrait plane, independent of head rotation and playback.
func _face_check() -> void:
	var face = _actor.face
	if not face or not face.has_method("_setup"):
		return
	var cfg: Dictionary = face._setup()
	if not cfg.get("source_pose",false): return
	var data: Array = face.view.mesh.surface_get_arrays(0)
	if data[Mesh.ARRAY_TEX_UV2] == null: return
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var xf := _actor._pivot.global_transform.affine_inverse() * (face.view as MeshInstance3D).global_transform
	var scale_y: float = (xf * face.view.mesh.get_aabb()).size.y / cfg.height
	var width: float = cfg.size * scale_y
	var seen := 0
	var worst := 0.0
	for i in uv.size():
		if uv[i].y<.25 or uv[i].y>.8 or absf(uv[i].x-.5)>.24: continue
		var p := xf * vertices[i]
		var expected := Vector2(p.x,float(cfg.center_y)*scale_y-p.y)
		worst = maxf(worst,expected.distance_to((uv[i]-Vector2(.5,.5))*width))
		seen += 1
	if seen>10: face_delta = Vector3(worst,0,0)
