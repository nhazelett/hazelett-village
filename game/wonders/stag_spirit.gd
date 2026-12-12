extends Node3D
## A visitor has no hitbox, nameplate, harvest state or combat identity.
const Path = preload("res://wonders/stag_path.gd")
const Form = preload("res://wonders/stag_form.gd")
const Sound = preload("res://wonders/stag_sound.gd")
const Motes = preload("res://wonders/stag_motes.gdshader")
const COUNT := 340
const FIREFLIES := 16
var bow_weight := 0.0
var form := Form.new()
var _voice := Sound.new()
var _light := OmniLight3D.new()
var _sparks := MultiMesh.new()
var _seeds := PackedVector4Array()


func _ready() -> void:
	add_child(form)
	add_child(_voice)
	_light.light_color = Color("#ffcc7c")
	_light.omni_range = 3.4
	_light.light_specular = 0.2
	add_child(_light)
	_sparks.transform_format = MultiMesh.TRANSFORM_3D
	_sparks.use_colors = true
	_sparks.mesh = QuadMesh.new()
	_sparks.instance_count = COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = 8361
	for i in COUNT:
		_seeds.append(Vector4(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var motes := MultiMeshInstance3D.new()
	var material := ShaderMaterial.new()
	material.shader = Motes
	motes.multimesh = _sparks
	motes.material_override = material
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)
	hide()


func silence() -> void:
	_voice.play_at(-1.0, false, 0.0, 0.0, false)


func crown() -> Vector3:
	return form.crown()


func show_at(v: Dictionary, t: float, audible: bool) -> void:
	visible = t >= 0.0 and t < Path.DURATION
	if not visible:
		bow_weight = 0.0
		silence()
		return
	global_position = Path.place(v, t)
	# Pitch across the two hoof pairs, especially on the sloping gate trail.
	var yaw := Path.facing(v, t)
	var forward := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var front := global_position + forward * 0.4
	var rear := global_position - forward * 0.8
	var rise := Path.Ground.height_at(front.x, front.z) - Path.Ground.height_at(rear.x, rear.z)
	rotation = Vector3(clampf(atan2(rise, 1.2), -0.24, 0.24), yaw, 0.0)
	var walk := Path.walk(v, t)
	var alert := smoothstep(3.6, 4.47, t) * (1.0 - smoothstep(5.95, 6.5, t))
	var fade := clampf((t - Path.FADE) / Path.FADING, 0.0, 1.0)
	var presence := smoothstep(2.0, 3.93, t) * (1.0 - smoothstep(0.0, 1.0, fade))
	bow_weight = Path.bow(v, t)
	form.pose("idle", t, bow_weight, presence, walk, alert)
	_voice.play_at(t, walk > 0.38, bow_weight, fade, audible)
	_light.global_position = crown() - Vector3.UP * 0.45
	_light.light_energy = presence * (0.65 + 0.35 * bow_weight + 0.08 * sin(t * 3.0))
	_drift(t, presence)


func _drift(t: float, presence: float) -> void:
	# Deterministic births along the departing stag's back. The released
	# sparks linger where they were shed, even when scrubbing backwards.
	var head := to_local(crown())
	var count := COUNT if t > Path.FADE else FIREFLIES
	_sparks.visible_instance_count = count
	for i in count:
		var s := _seeds[i]
		var angle := TAU * s.x
		var wave := angle + t * (0.4 + 0.55 * s.z)
		var glow := 0.73 + 0.27 * sin(t * (2.5 + 3.0 * s.w) + angle)
		var size := 0.075 + 0.12 * s.w
		var p: Vector3
		if i < FIREFLIES:
			p = head + Vector3(cos(wave), 0.64 * sin(wave + angle), sin(wave)) * (0.45 + 0.61 * s.y)
			glow *= presence * 0.87
		else:
			var age := t - Path.FADE - 2.82 * s.y
			if age <= 0.0:
				_sparks.set_instance_color(i, Color.TRANSPARENT)
				continue
			var lift := age * (0.45 + 0.82 * s.z)
			var radius := 0.18 + age * (0.29 + 0.76 * s.w)
			p = Vector3(cos(angle) * radius, 0.37 + 1.67 * s.z, (s.w - 0.5) * 1.82)
			p += Vector3(0.24 * sin(wave) + age * 0.22, lift, sin(angle) * radius + age * 0.8)
			glow *= smoothstep(0.0, 0.22, age) * (1.0 - smoothstep(1.2, 2.65, age))
			glow *= 1.0 - smoothstep(25.0, Path.DURATION, t)
			size *= 1.3
		_sparks.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), p))
		_sparks.set_instance_color(i, Color(1.0, 0.57 + 0.4 * s.x, 0.17 + 0.5 * s.x, glow))
