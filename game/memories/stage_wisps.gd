extends MultiMeshInstance3D
## Deterministic smoke and sparks. Seeking backward can't duplicate an event,
## and pausing freezes even the smallest fleck of light.

const Life = preload("res://world/sky/ambient_life.gd")
const CAP := 192
const SONG_LIGHTS := 16.0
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


# The same fireflies visit the actual Hearth and its memory. Time and seat
# positions share the host's clock and coordinates, including for late joiners.
func song(age: float) -> void:
	_used = 0
	if age >= 0.0 and age < SONG_LIGHTS:
		for i in 80:
			var seed := float(i) * 2.39996
			var arc := fmod(seed, 1.0)
			var flight := clampf((age + 0.85 - arc * 2.0) / 13.0, 0.0, 1.0)
			var side := 1.0 if i % 2 else -1.0
			var angle := seed + side * (age * 0.32 + 1.1 * sin(flight * PI))
			var radius := (2.2 + sin(seed * 3.1) + 1.7 * sin(flight * PI)) * (1.0 - 0.55 * flight)
			var height := 0.7 + 0.39 * cos(age * 1.7 + seed) + flight * flight * 5.7 + arc * 1.2
			var point := Vector3(cos(angle) * radius, height, sin(angle) * radius)
			var fade := smoothstep(0.0, 0.07, flight) * (1.0 - smoothstep(0.67, 1.0, flight))
			var light := fade * (0.70 + 0.30 * sin(age * TAU * 95.0 / 60.0 + seed))
			var glow := Color(1.0, 0.82, 0.22) if i % 4 else Color(.55, 1.0, .55)
			_dot(point, .53, glow, light * .44)
			_dot(point, .115, glow, light)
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
