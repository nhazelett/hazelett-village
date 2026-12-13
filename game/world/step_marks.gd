extends Node3D
## One per Forest. Only recent, nearby boot contacts touch the scenery.
## No gameplay objects, colliders, timers, RPCs or permanent tracks.
const Movement = preload("res://world/movement.gd")
const Valley = preload("res://world/valley.gd")
const MAX_MARKS := 8 # matches boot_marks in short_grass.gdshader
const QUADS_PER_MARK := 7 # two wave fronts and five drops
const RECOVERY := .86
const FLAT := Basis(Vector3.RIGHT,-PI*.5)

class Mark:
	var foot: Vector3
	var forward: Vector3
	var surface: String
	var age := 0.0
	var spin: float
	var force: float

var roots: Image
var _marks: Array[Mark] = []
var _material: ShaderMaterial
var _prints := PackedVector4Array()
var _batch := MultiMesh.new()
var _used := 0
var _sequence := 0

func _ready() -> void:
	add_to_group(&"step_marks")
	set_process(false)
	_prints.resize(MAX_MARKS)
	var quad := QuadMesh.new()
	var shader := ShaderMaterial.new()
	shader.shader = preload("res://world/sky/step_flecks.gdshader")
	shader.render_priority = 1 # over the translucent river, still occluded by the bank
	quad.material = shader
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.use_custom_data = true
	_batch.mesh = quad
	_batch.instance_count = MAX_MARKS*QUADS_PER_MARK
	_batch.visible_instance_count = 0
	var view := MultiMeshInstance3D.new()
	view.multimesh = _batch
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)

func bind_grass(material: ShaderMaterial) -> void:
	_material = material

func _exit_tree() -> void:
	if _material:
		_material.set_shader_parameter("boot_count",0)
	_batch.visible_instance_count = 0
	_marks.clear()

func step(foot: Vector3, direction: Vector3, surface: String, speed: float) -> void:
	if speed < .25 or surface not in ["grass","pine","dirt","water"]:
		return
	if surface == "dirt" and speed <= Movement.jog_speed()+.15:
		return
	var camera := get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_squared_to(foot)>17.0*17.0:
		return
	var mark := Mark.new()
	mark.foot = foot
	if surface == "water":
		mark.foot.y = Valley.WATER_Y+.012
	mark.surface = surface
	mark.forward = Vector3(direction.x,0,direction.z).normalized()
	if mark.forward.is_zero_approx():
		mark.forward = Vector3.FORWARD
	_sequence += 1
	mark.spin = fmod(_sequence*2.39996,TAU)
	mark.force = clampf(speed/maxf(.1,Movement.top_speed()),.35,1.0)
	if _marks.size() == MAX_MARKS:
		_marks.pop_front()
	_marks.append(mark)
	set_process(true)

func _process(delta: float) -> void:
	_used = 0
	var count := 0
	var camera := get_viewport().get_camera_3d()
	var view := camera.global_basis if camera else Basis.IDENTITY
	for i in range(_marks.size()-1,-1,-1):
		var mark := _marks[i]
		mark.age += delta
		if mark.age >= RECOVERY:
			_marks.remove_at(i)
			continue
		if mark.surface in ["grass","pine"]:
			var press := (1.0-smoothstep(.10,RECOVERY,mark.age))*(.78+.22*mark.force)
			_prints[count] = Vector4(mark.foot.x,mark.foot.z,mark.forward.x*press,mark.forward.z*press)
			count += 1
		match mark.surface:
			"dirt": _dust(mark,view)
			"water": _water(mark,view)
			"pine": _scatter(mark,view,false)
	_batch.visible_instance_count = _used
	if _material:
		if count:
			_material.set_shader_parameter("boot_marks",_prints)
		_material.set_shader_parameter("boot_count",count)
	set_process(not _marks.is_empty())

func _quad(at: Vector3, frame: Basis, w: float, h: float, kind: float, opacity: float) -> void:
	var pose := Transform3D(Basis(frame.x*w,frame.y*h,frame.z),at)
	_batch.set_instance_transform(_used,pose)
	_batch.set_instance_custom_data(_used,Color(kind,opacity,0,1))
	_used += 1

func _dust(mark: Mark, view: Basis) -> void:
	var u := mark.age/.58
	if u >= 1.0:
		return
	for i in 3:
		var side := Vector3.RIGHT.rotated(Vector3.UP,mark.spin+i*2.1)
		var at := mark.foot + side*(.05+.22*u) - mark.forward*(.10+.29*u)
		at.y += .052 + u*(.19+.055*i)
		var size := .26 + .49*u + .053*i
		_quad(at,view,size,size*.80,0.0,.52*mark.force*(1.0-u)*(1.0-u))

func _water(mark: Mark, view: Basis) -> void:
	for i in 2:
		var u := (mark.age-.14*i)/.72
		if u < 0 or u >= 1:
			continue
		var size := .18 + (1.5+.45*mark.force)*u*(1.35-.55*u)
		_quad(mark.foot,FLAT,size,size,.66,(.69-.24*i)*(1.0-u))
	_scatter(mark,view,true)

func _scatter(mark: Mark, view: Basis, water: bool) -> void:
	# Ballistic droplets and dry leaves thrown sideways by the toe.
	var t := mark.age
	for i in (5 if water else 3):
		var angle := mark.spin+i*2.4
		var dir := Vector3.RIGHT.rotated(Vector3.UP,angle)
		var lift := (1.1+.32*cos(angle*1.7)+.6*mark.force) * (1.0 if water else .76)
		var u := t*4.905/lift
		if u >= 1.0:
			continue
		var at := mark.foot + dir*(.09+t*(.65+.23*sin(angle))) + mark.forward*t*.35
		at.y += .018 + t*(lift-4.905*t)
		var fade := 1.0-smoothstep(.66,1.0,u)
		if water:
			_quad(at,view,.032,.046,1.0,.9*fade)
		else:
			_quad(at,view*Basis(Vector3.BACK,angle+6.2*t),.10,.038,.33,fade)
