extends GutTest
const Marks = preload("res://world/step_marks.gd")
const Valley = preload("res://world/valley.gd")
const Movement = preload("res://world/movement.gd")
var marks: Marks
var turf: ShaderMaterial

func before_each() -> void:
	marks = Marks.new()
	add_child_autofree(marks)
	turf = ShaderMaterial.new()
	turf.shader = preload("res://world/sky/short_grass.gdshader")
	marks.bind_grass(turf)

func test_contact_and_recovery_leave_no_permanent_trail() -> void:
	marks.step(Vector3(7,1,4),Vector3.RIGHT,"grass",3.0)
	marks._process(.05)
	var first := marks._prints[0]
	assert_eq(Vector2(first.x,first.y),Vector2(7,4))
	assert_gt(first.z,.7)
	assert_eq(turf.get_shader_parameter("boot_count"),1)
	marks._process(.42)
	assert_lt(marks._prints[0].z,first.z)
	marks._process(Marks.RECOVERY)
	assert_eq(turf.get_shader_parameter("boot_count"),0)
	assert_false(marks.is_processing())

func test_only_running_kicks_up_dust_and_hard_floors_stay_clear() -> void:
	for material in ["grass","dirt","water","pine"]:
		marks.step(Vector3.ZERO,Vector3.ZERO,material,0.0)
	for material in ["wood","stone"]:
		marks.step(Vector3.ZERO,Vector3.RIGHT,material,6.6)
	marks.step(Vector3.ZERO,Vector3.RIGHT,"dirt",Movement.jog_speed())
	assert_false(marks.is_processing())
	marks.step(Vector3.ZERO,Vector3.RIGHT,"dirt",Movement.jog_speed()+2.0)
	marks._process(.1)
	assert_gt(marks._batch.visible_instance_count,0)
	marks._process(1.0)
	assert_eq(marks._batch.visible_instance_count,0)

func test_rapid_contacts_are_bounded_and_ripples_sit_on_the_water() -> void:
	var ford := float(Valley.FORDS[0])
	var bed := Vector3(Valley.channel(ford),Valley.WATER_Y-.22,ford)
	for i in 32:
		marks.step(bed,Vector3.RIGHT,"water",2.4)
	marks._process(.16)
	assert_eq(marks._marks.size(),Marks.MAX_MARKS)
	assert_between(marks._batch.visible_instance_count,1,Marks.MAX_MARKS*Marks.QUADS_PER_MARK)
	var ripple := marks._marks[0].foot
	assert_between(ripple.y,Valley.WATER_Y,Valley.WATER_Y+.03)
	marks.step(Vector3.ZERO,Vector3.RIGHT,"pine",2.0)
	marks._process(.05)
	assert_eq(turf.get_shader_parameter("boot_count"),1)
	marks._process(1.0)
	assert_eq(marks._batch.visible_instance_count,0)
	assert_false(marks.is_processing())
