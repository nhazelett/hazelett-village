extends Node3D
## One world-space mesh for the short-lived jade and ivory fragments.
## Only the local player also lights the ground and paints a puff of mist.

const INK := Color("#08765c")
const JADE := Color("#27df90")
const MINT := Color("#99ffc2")
const HOT := Color("#fffde2")
const GOLDEN_ANGLE := 2.39996323

const BLOOM := preload("res://world/light_bloom.gdshader")
const MAX_SPLASHES := 4


class Splash:
	var centre: Vector3
	var toward: Vector3
	var along: Vector3
	var across: Vector3
	var age := 0.0
	var fresh := true
	var duration: float
	var scale: float
	var phase: float
	var darts: int

var _live: Array[Splash] = []
var _mesh := ImmediateMesh.new()
var _local := false
var _mist: MeshInstance3D
var _paint: ShaderMaterial
var _flash: OmniLight3D
var _peak := 0.0


func setup(local_player: bool) -> void:
	_local = local_player
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.render_priority = 2
	var display := MeshInstance3D.new()
	display.mesh = _mesh
	display.material_override = paint
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(display)
	set_process(false)
	if not _local:
		return
	_paint = ShaderMaterial.new()
	_paint.shader = BLOOM
	_paint.render_priority = 1
	var plane := QuadMesh.new()
	plane.size = Vector2(0.77, 0.72)
	_mist = MeshInstance3D.new()
	_mist.mesh = plane
	_mist.material_override = _paint
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mist.hide()
	add_child(_mist)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(0.18, 1.0, 0.52)
	_flash.omni_range = 1.18
	_flash.shadow_enabled = false
	_flash.hide()
	add_child(_flash)


func impact(at: Vector3, direction: Vector3, camera: Camera3D, light: int) -> void:
	var finisher := light == 4
	var s := Splash.new()
	s.toward = at.direction_to(camera.global_position)
	s.centre = at + s.toward * 0.055
	s.along = direction.normalized().slide(s.toward)
	if s.along.length_squared() < 0.015:
		s.along = camera.global_basis.x.slide(s.toward)
	s.along = s.along.normalized()
	s.across = s.toward.cross(s.along)
	s.duration = 0.23 if finisher else 0.17
	s.scale = (1.60 if finisher else 1.19) * (1.0 if _local else 0.75)
	s.darts = (20 if finisher else 13) if _local else (10 if finisher else 7)
	s.phase = (light - 1) * GOLDEN_ANGLE
	if _local:
		# Reuse one cloud and one light. A new hit can refresh the accent
		# while the old fragments finish fading at their original position.
		_paint.set_shader_parameter("seed", s.phase)
		_paint.set_shader_parameter("age", 0.0)
		_mist.transform = Transform3D(Basis(s.along, s.across, s.toward).scaled(Vector3.ONE * s.scale), s.centre)
		_mist.show()
		_flash.position = at
		_peak = 2.35 if finisher else 1.55
		_flash.light_energy = _peak
		_flash.show()
	if _live.size() >= MAX_SPLASHES:
		_live.pop_front()
	_live.append(s)
	set_process(true)


func _process(delta: float) -> void:
	var newest: Splash = _live.back()
	for i in range(_live.size() - 1, -1, -1):
		var splash := _live[i]
		# Physics can confirm a hit just before this first render.
		if splash.fresh:
			splash.fresh = false
		else:
			splash.age += delta
		if splash.age >= splash.duration:
			_live.remove_at(i)
	if _local:
		var age := newest.age / newest.duration
		_mist.visible = age < 0.89
		_paint.set_shader_parameter("age", age)
		var pulse := maxf(0.0, 1.0 - newest.age / 0.13)
		_flash.visible = pulse > 0.0
		_flash.light_energy = _peak * pulse * pulse
	_redraw()
	set_process(not _live.is_empty())


func _redraw() -> void:
	_mesh.clear_surfaces()
	if _live.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in _live:
		_draw_splash(s)
	_mesh.surface_end()


func _draw_splash(s: Splash) -> void:
	var t := s.age / s.duration
	var travel := 1.0 - pow(1.0 - t, 2.4)
	var fade := 1.0 - smoothstep(0.52, 1.0, t)
	for i in s.darts:
		var seed := i * 8.73 + s.phase
		var a := GOLDEN_ANGLE * i + 0.37 * sin(seed)
		var side := s.along * -sin(a) + s.across * cos(a)
		var ray := s.along * (cos(a) + 0.21) + s.across * sin(a)
		ray += s.toward * (0.13 + 0.25 * sin(seed * 2.0))
		var reach := s.scale * (0.35 + 0.145 * cos(seed))
		var length := (0.21 + 0.79 * travel) * reach
		var tip := s.centre + ray * length + Vector3.DOWN * (s.age * s.age * 1.8)
		var tail := tip - ray * minf(length, reach * (0.58 - 0.53 * t))
		var width := side * s.scale * (0.013 + 0.008 * sin(seed)) * (1.0 - t * 0.85)
		var edge := tail.lerp(tip, 0.37) + width * 0.42
		# A dark edge survives sunlit terrain. A torn ivory edge reads in shade.
		_kite(tail, tip, edge, width, Color(INK, fade * 0.92))
		_kite(tail.lerp(tip, 0.06), tip, edge + width * 0.26, width * 0.74,
				Color(MINT if i % 3 == 0 else JADE, fade))
		if i % 2 == 0:
			_kite(tail, tip.lerp(edge, 0.24), edge - width * 0.17, width * 0.32, Color(HOT, fade))
		# Stagger the loose chips beyond the long marks.
		var chip := tip + ray * (0.04 + travel * 0.065) * s.scale + side * (0.024 * sin(seed))
		var size := s.scale * (0.023 - 0.013 * t)
		_kite(chip - ray * size, chip + ray * size, chip, side * size * 0.37,
				Color(HOT if i % 2 == 0 else MINT, fade))
	# Ragged green flakes curl off in the plane of the visible impact.
	for j in range(7 if _local else 3):
		var angle := s.phase + j * GOLDEN_ANGLE + sin(j * 13.2)
		var ray := s.along * cos(angle) + s.across * sin(angle)
		var side := s.toward.cross(ray)
		var p := s.centre + s.toward * 0.013 + ray * s.scale * (0.05 + 0.25 * travel)
		var fade_flake := 1.0 - smoothstep(0.15, 0.87, t)
		var length := s.scale * (0.12 + cos(j * 9.35) * 0.060) * (1.0 - t)
		for k in 4:
			var axis := ray.rotated(s.toward, (k * 0.22 + t * 0.74) * (1 if j % 2 else -1))
			var q := p + axis * length * (0.46 + 0.13 * sin(k + j))
			var w := s.toward.cross(axis) * length * (0.24 - 0.049 * k) * (0.84 + 0.23 * sin(j * 2 + k))
			var middle := p.lerp(q, 0.55) + w * 0.24
			_kite(p - axis * length * 0.16, q, middle, w, Color(JADE if k < 3 else MINT, fade_flake * 0.86))
			_kite(p, q, middle + w * 0.3, w * 0.29, Color(MINT, fade_flake))
			p = q
	var flash := 0.73 * s.scale * (1.0 - smoothstep(0.04, 0.47, t))
	if flash > 0.0:
		var axis := s.along * flash
		var cross_axis := s.across * flash
		_kite(s.centre - axis * 0.115, s.centre + axis * 0.15, s.centre, cross_axis * 0.057, MINT)
		_kite(s.centre - cross_axis * 0.095, s.centre + cross_axis * 0.085, s.centre, axis * 0.042, HOT)
		_kite(s.centre - axis * 0.09, s.centre + axis * 0.11, s.centre, cross_axis * 0.03, HOT)


func _kite(tail: Vector3, tip: Vector3, edge: Vector3, width: Vector3, colour: Color) -> void:
	if not _local:
		colour.a *= 0.64
	_mesh.surface_set_color(colour)
	_mesh.surface_add_vertex(tail)
	_mesh.surface_add_vertex(edge + width)
	_mesh.surface_add_vertex(tip)
	_mesh.surface_add_vertex(tail)
	_mesh.surface_add_vertex(tip)
	_mesh.surface_add_vertex(edge - width)
