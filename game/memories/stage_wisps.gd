extends MultiMeshInstance3D
## Deterministic smoke and sparks. Seeking backward can't duplicate an event,
## and pausing freezes even the smallest fleck of light.

const Life = preload("res://world/sky/ambient_life.gd")
const CAP := 192
const TEAL := Color(0.42, 0.98, 0.94)
const HONEY := Color(1.0, 0.65, 0.21)
var _used := 0


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := Life.glow_material(Color.WHITE)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = Life.dot_mesh(1.0, mat)
	multimesh.instance_count = CAP
	multimesh.visible_instance_count = 0


func _dot(at: Vector3, size: float, shade: Color, opacity: float) -> void:
	if _used >= CAP:
		return
	shade.a = opacity
	multimesh.set_instance_transform(_used, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), at))
	multimesh.set_instance_color(_used, shade)
	_used += 1


func drift(clock: float, center: Vector3, events: Array) -> void:
	_used = 0
	for event: Dictionary in events:
		var age := clock - float(event.t)
		if age < 0.0 or age >= 2.2:
			continue
		var pos: Array = event.pos
		_burst(Vector3(pos[0], pos[1], pos[2]), age, event.verb == "mission_completed")
	for i in 45:
		var phase_offset := i * 2.39996
		var phase := phase_offset + clock * 0.18
		var flash := 0.5 + 0.5 * sin(phase_offset * 9.2 + clock * 1.6)
		var place := center + Vector3(cos(phase), 0, sin(phase)) * (1.0 + fposmod(phase_offset, 3.8))
		place.y += 0.6 + sin(phase_offset * 3.5 + clock * 0.41) * 1.38
		var tint := TEAL if i % 3 else HONEY
		_dot(place, 0.25, tint, flash * 0.22)
		_dot(place, 0.065, tint, flash)
	# Two slowly uncoiling curls of mist rise through the figures.
	for i in 36:
		var rise := fposmod(i / 18.0 + clock * 0.21, 1.0)
		var angle := rise * 3.7 - clock * 0.53 + (PI if i >= 18 else 0.0)
		var radius := 1.4 - rise * 0.75
		var at := center + Vector3(cos(angle) * radius, rise * 2.8 - 1.0, sin(angle) * radius)
		_dot(at, 0.65 + 0.42 * rise, TEAL, sin(rise * PI) * 0.073)
	multimesh.visible_instance_count = _used


func _burst(at: Vector3, age: float, milestone: bool) -> void:
	var progress := age / 2.2
	var fade := (1.0 - progress) * (1.0 - progress)
	var base := at + Vector3.UP * 0.34
	_dot(base, 1.7 if milestone else 0.9, HONEY, fade * 0.48)
	var count := 42 if milestone else 12
	for i in count:
		var angle := i * 2.39996
		var radius := (0.12 + sqrt(progress)) * (1.6 if milestone else 0.9)
		var height := (0.4 + fposmod(angle, 2.6)) * age - age * age * 0.52
		var place := base + Vector3(cos(angle) * radius, maxf(0, height), sin(angle) * radius)
		_dot(place, 0.14, HONEY, fade)
