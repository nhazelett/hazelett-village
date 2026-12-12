extends GutTest
## Show-style story scenes: closeups on the speaker, letterbox, subtitles.
const Shots = preload("res://world/evening/scene_shots.gd")

func test_closeup_faces_the_speaker_from_where_they_look() -> void:
	var face := Vector3(2,1.6,3)
	var toward := Vector3(2,1.6,8) # looking along +Z
	var s := Shots.closeup(face,toward,1.0)
	assert_gt(s.eye.z,face.z+1.5,"camera sits in front of the face")
	assert_between(s.eye.distance_to(face),1.8,2.4)
	var other := Shots.closeup(face,toward,-1.0)
	assert_lt((s.eye.x-face.x)*(other.eye.x-face.x),0.0,"the two sides mirror")
	# The face sits above frame centre (chest-up framing).
	assert_lt(s.aim.y,face.y)

func test_over_shoulder_keeps_the_listener_between_camera_and_speaker() -> void:
	var face := Vector3(0,1.6,0)
	var listener := Vector3(0,1.6,3)
	var s := Shots.over_shoulder(face,listener,1.0)
	assert_gt(s.eye.z,listener.z,"camera behind the listener")
	assert_eq(s.kind,"over_shoulder")

func test_line_shows_name_and_narrator_has_none() -> void:
	var cine := Shots.new()
	add_child_autofree(cine)
	cine.scene(true,false)
	cine.line("clem","Bramble! You old stump!")
	assert_eq(cine.speaker.text,"Clem Dooley")
	assert_true(cine.card.visible)
	assert_string_contains(cine.hint.text,"Space")
	cine.line("hint","Each musician plays their own part.")
	assert_false(cine.speaker.visible)
	cine.scene(true,true)
	assert_string_contains(cine.hint.text,"X")
	cine.scene(false)
	assert_false(cine.card.visible)

func test_face_of_falls_back_to_height() -> void:
	var n := Node3D.new()
	add_child_autofree(n)
	n.position = Vector3(1,0,1)
	assert_eq(Shots.face_of(n,1.5),Vector3(1,1.5,1))
