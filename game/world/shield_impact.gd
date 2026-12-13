extends Node3D
## A single world-space contact on the raised shield. Fragments keep their
## paths when the defender moves or puts the shield away.

const WAVE := preload("res://world/shield_wave.gdshader")
const GOLD := Color("#ffc335")
const AMBER := Color("#ff791e")
const HOT := Color("#fffadb")
const TURN := 2.39996323

var _parry := false
var _local := false
var _age := 0.0
var _born := 0
var _forward: Vector3
var _right: Vector3
var _up: Vector3
var _eye: Vector3
var _mesh := ImmediateMesh.new()
var _wave: MeshInstance3D
var _paint: ShaderMaterial
var _flash: OmniLight3D


func start(plate: Transform3D, camera: Camera3D, parry: bool, local_player: bool) -> void:
	_parry = parry
	_local = local_player
	_born = Engine.get_process_frames()
	_forward = plate.basis.z.normalized()
	_right = plate.basis.x.normalized()
	_up = plate.basis.y.normalized()
	global_position = plate.origin + 0.055 * _forward
	_eye = global_position.direction_to(camera.global_position)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.render_priority = 3
	var sparks := MeshInstance3D.new()
	sparks.mesh = _mesh
	sparks.material_override = paint
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sparks)
	if parry:
		_paint = ShaderMaterial.new()
		_paint.shader = WAVE
		_paint.render_priority = 1
		_paint.set_shader_parameter("strength", 1.0 if _local else 0.58)
		var plane := QuadMesh.new()
		plane.size = Vector2.ONE * (2.15 if _local else 1.62)
		_wave = MeshInstance3D.new()
		_wave.mesh = plane
		_wave.material_override = _paint
		_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Keep some width in profile while preserving the plane of the shield.
		var normal := _forward if _forward.dot(_eye) > 0.0 else -_forward
		_wave.basis = Basis.looking_at(-normal.lerp(_eye, 0.38).normalized(), _up)
		add_child(_wave)
	if _local:
		_flash = OmniLight3D.new()
		_flash.light_color = Color("#ffdb80") if parry else Color("#ff9b4a")
		_flash.omni_range = 1.8 if parry else 1.02
		add_child(_flash)
	_redraw()


func _process(delta: float) -> void:
	if Engine.get_process_frames() == _born:
		return
	_age += delta
	if _age >= (0.35 if _parry else 0.28):
		queue_free()
		return
	_redraw()


func _redraw() -> void:
	var t := _age / (0.35 if _parry else 0.28)
	var kick := 1.0 - smoothstep(0.0, 0.125 if _parry else 0.07, _age)
	var size := 1.0 if _local else 0.76
	if _wave:
		_wave.position = _forward * 0.27 * (1.0 - pow(1.0-t, 2.0)) + _eye * 0.085
		_paint.set_shader_parameter("progress", t)
	if _flash:
		_flash.light_energy = (4.1 if _parry else 1.2) * kick * kick
	_mesh.clear_surfaces()
	# All the parry sparks can fade before the wave expires. A variable
	# frame step may land inside that gap. Never submit an empty surface.
	var started := not _parry
	if started:
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_dust(t, size)
	var count := (32 if _parry else 24) if _local else (16 if _parry else 13)
	var warm := GOLD if _parry else AMBER
	for i in count:
		var a := TURN * i
		var ray := _right * cos(a) + _up * sin(a)
		var seed := 0.5 + 0.5 * sin(8.17 * i + 0.6)
		var life := minf(1.0, t / (0.63 + 0.37 * seed))
		var fade := 1.0 - smoothstep(0.45, 1.0, life)
		if fade <= 0.0:
			continue
		if not started:
			_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			started = true
		var speed := size * (0.35 + 0.65 * seed) * (1.16 if _parry else 0.86)
		var away := (0.61 if _parry else -0.13) + 0.56*cos(3.11*i)
		var path := (ray + _forward * away) * speed
		# Sparks glance off the rim. From behind, the plate would hide the
		# entire first half of a shower starting at the centre.
		var rim := 0.12 if _parry else 0.265
		var tip := ray * rim + path * (1.0 - 0.92*pow(1.0-life, 2.2))
		tip += Vector3.DOWN * 4.9 * _age * _age
		var axis := (path + Vector3.DOWN * _age * _age * 7.0).normalized()
		var length := speed * (0.055 + 0.34 * (1.0 - life)) * fade
		var width := axis.cross(_eye).normalized() * size * (0.014 + 0.018 * seed) * fade
		if not _parry:
			_spark(tip, axis*length*1.14, width*1.32, Color("#b64a1b"), fade*0.87, false)
		_spark(tip, axis * length, width, warm, fade)
		if i % 2 == 0:
			_spark(tip + axis * 0.048, axis * 0.044 * fade, width * 0.57, HOT, fade)
	if not started:
		return
	if kick > 0.0:
		var front := _eye * 0.21
		var x := _eye.cross(Vector3.UP).normalized()
		var y := x.cross(_eye)
		for j in 12:
			var angle := TAU*j/12 + 0.17 + 0.12*sin(j*1.7)
			var axis := x*cos(angle) + y*sin(angle)
			var reach := size * kick * (0.61 if _parry else 0.31) * (1.0 if j%3 == 0 else 0.36 + 0.27*sin(3.57*j))
			_spark(front + axis*reach, axis*reach, axis.cross(_eye)*reach*0.082, warm, kick)
		if _parry:
			# Hot centre falls off faster than the gold fringe.
			for j in 16:
				_mesh.surface_set_color(Color(1.0, 1.0, 0.98, kick))
				_mesh.surface_add_vertex(front)
				_mesh.surface_set_color(Color(1.0, 0.92, 0.43, 0.0))
				for k in range(j, j+2):
					var a := TAU*k/16
					_mesh.surface_add_vertex(front + (x*cos(a) + y*sin(a))*size*0.34*kick)
	_mesh.surface_end()


func _spark(tip: Vector3, span: Vector3, width: Vector3, color: Color, fade: float, bright := true) -> void:
	var mid := tip - span*0.37
	var opacity := fade * (1.0 if _local else 0.72)
	_mesh.surface_set_color(Color(color, opacity))
	_mesh.surface_add_vertex(tip-span)
	_mesh.surface_add_vertex(mid-width)
	_mesh.surface_add_vertex(tip)
	_mesh.surface_set_color(Color(HOT if bright else color, opacity))
	_mesh.surface_add_vertex(tip)
	_mesh.surface_add_vertex(mid+width*0.68)
	_mesh.surface_add_vertex(tip-span)


func _dust(t: float, size: float) -> void:
	var x := _eye.cross(Vector3.UP).normalized()
	var y := x.cross(_eye)
	for i in 7:
		var a := TURN * i
		var centre := (x*cos(a) + y*sin(a)) * size * (0.14+t*0.29) + Vector3.UP*t*0.20
		var radius := size * (0.115 + 0.26*t)
		for j in 9:
			_mesh.surface_set_color(Color(0.85, 0.70, 0.48, 0.57*(1.0-t)))
			_mesh.surface_add_vertex(centre)
			_mesh.surface_set_color(Color(0.64, 0.48, 0.33, 0.0))
			for k in range(j, j+2):
				var b := TAU*k/9
				_mesh.surface_add_vertex(centre + (x*cos(b) + y*sin(b))*radius)
