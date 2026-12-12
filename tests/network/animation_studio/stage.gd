extends Node3D
## A common neutral stage. Actor rotation keeps both halves of a comparison visible.
var camera := Camera3D.new()
var lights: Array[DirectionalLight3D] = []
var backdrop := ShaderMaterial.new()
var env := Environment.new()
var stands: Array[Node3D] = []
var spacing := 1.67
var count := 1
var extent := 3.4
var focus := .93
var pitch := .11
var zoom := 1.0
var pan_x := 0.0
var offset := 0.0


func _ready() -> void:
	var background := CanvasLayer.new()
	background.layer = -2
	add_child(background)
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.shader = preload("backdrop.gdshader")
	rect.material = backdrop
	var world := WorldEnvironment.new()
	world.environment = env
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = -2
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	add_child(world)
	for angle in [Vector3(-42, -36, 0), Vector3(-20, 52, 0), Vector3(-25, 146, 0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = angle
		add_child(sun)
		lights.append(sun)
	lights[0].shadow_enabled = true
	lights[0].directional_shadow_max_distance = 16
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(camera)
	camera.make_current()
	light(0)
	for i in 8:
		var stand := Node3D.new()
		add_child(stand)
		stands.append(stand)
		_disc(stand, .769, -.061, .075, "192e32")
		_disc(stand, .762, -.027, .009, "bc9458")
		_disc(stand, .753, -.013, .024, "36494b")
		var lines := ImmediateMesh.new()
		var ink := StandardMaterial3D.new()
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.albedo_color = Color("#ae9f7f")
		lines.surface_begin(Mesh.PRIMITIVE_LINES, ink)
		for j in 144:
			var dir := Vector3(sin(j * TAU / 144), .002, cos(j * TAU / 144))
			lines.surface_add_vertex(dir * (.63 if j % 12 == 0 else .68))
			lines.surface_add_vertex(dir * .704)
			lines.surface_add_vertex(dir * .72)
			lines.surface_add_vertex(dir.rotated(Vector3.UP, TAU / 144) * .72)
		lines.surface_end()
		var ticks := MeshInstance3D.new()
		ticks.mesh = lines
		stand.add_child(ticks)


func _disc(parent: Node3D, radius: float, y: float, depth: float, tint: String) -> void:
	var piece := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.height = depth
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.radial_segments = 96
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.roughness = .86
	cyl.material = mat
	piece.mesh = cyl
	piece.position.y = y
	parent.add_child(piece)


func light(index: int) -> void:
	var spec: Array = [
		["577573","102125","ffeeda","c9e7ff","ffe0a4",.34,.47,.17,.64],
		["a36f50","281f26","ffc185","f8cbca","ffde87",.27,.54,.19,.76],
		["425681","101628","d4e5ff","9dbeff","c7e3ff",.22,.42,.18,.73]
	][index]
	backdrop.set_shader_parameter("glow", Color(spec[0]))
	backdrop.set_shader_parameter("edge", Color(spec[1]))
	env.ambient_light_color = Color(spec[3])
	env.ambient_light_energy = spec[5]
	for i in 3:
		lights[i].light_color = Color(spec[i + 2])
		lights[i].light_energy = spec[i + 6]


func arrange(n: int, seated: bool) -> void:
	count = n
	spacing = 1.57 if n > 2 else 1.95
	focus = .64 if seated else .88
	extent = 1.98 if seated else 2.52
	for j in stands.size():
		stands[j].visible = j < n
		stands[j].position.x = (j - (n-1) * .5) * spacing


func frame(size: Vector2, panel: float, bottom: float, top: float) -> void:
	var width := size.x - panel
	var height := size.y - bottom - top
	var unit := maxf(extent / height, (spacing * (count - 1) + 1.77) / width) / zoom
	camera.size = size.y * unit
	var aim := Vector3(pan_x-panel * unit * .5, focus + offset - (bottom-top)*.5*unit, 0)
	camera.position = aim + Vector3(0, sin(pitch), cos(pitch)) * 9
	camera.look_at(aim)
	backdrop.set_shader_parameter("center", .5 + panel / size.x * .5)
