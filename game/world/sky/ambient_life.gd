extends Node3D
## Little living touches around the player (A9): fireflies after dark, a few drifting
## leaves by day. Particles live in world space; the emitters follow the local player.

var fireflies := CPUParticles3D.new()
## Nick 2026-12-11: fewer fireflies at knee height, more drifting up high.
var high_fireflies: CPUParticles3D
var leaves := CPUParticles3D.new()
var _firefly_mat := StandardMaterial3D.new()

static func glow_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.disable_fog = true
	mat.albedo_texture = soft_dot()
	return mat

static var _dot: GradientTexture2D
static func soft_dot() -> GradientTexture2D:
	# Round soft glow so particles read as specks of light, not squares.
	if _dot == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0,.25,1])
		g.colors = PackedColorArray([Color(1,1,1,1),Color(1,1,1,.55),Color(1,1,1,0)])
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(.5,.5)
		_dot.fill_to = Vector2(1,.5)
		_dot.width = 32
		_dot.height = 32
	return _dot

static func dot_mesh(size: float, material: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE*size
	q.material = material
	return q

func _ready() -> void:
	_firefly_mat = glow_material(Color(1,1,1))
	fireflies.mesh = dot_mesh(.16,_firefly_mat)
	fireflies.amount = 55
	fireflies.lifetime = 7.0
	fireflies.local_coords = false
	fireflies.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fireflies.emission_box_extents = Vector3(15,1.0,15)
	fireflies.position.y = 1.4
	fireflies.direction = Vector3.UP
	fireflies.spread = 180
	fireflies.gravity = Vector3(0,.02,0)
	fireflies.initial_velocity_min = .05
	fireflies.initial_velocity_max = .25
	fireflies.damping_min = .02
	fireflies.damping_max = .05
	fireflies.color = Color(2.4,3.2,1.1)
	var blink := Gradient.new()
	blink.offsets = PackedFloat32Array([0,.15,.3,.45,.6,.8,1])
	blink.colors = PackedColorArray([Color(1,1,1,0),Color(1,1,1,1),Color(1,1,1,.15),Color(1,1,1,1),Color(1,1,1,.1),Color(1,1,1,.9),Color(1,1,1,0)])
	fireflies.color_ramp = blink
	fireflies.emitting = false
	add_child(fireflies)
	high_fireflies = fireflies.duplicate()
	high_fireflies.amount = 85
	high_fireflies.lifetime = 9.0
	high_fireflies.emission_box_extents = Vector3(18,2.5,18)
	add_child(high_fireflies)

	var leaf := StandardMaterial3D.new()
	leaf.vertex_color_use_as_albedo = true
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf.roughness = 1.0
	var leaf_mesh := QuadMesh.new()
	leaf_mesh.size = Vector2(.11,.07)
	leaf_mesh.material = leaf
	leaves.mesh = leaf_mesh
	leaves.amount = 26
	leaves.lifetime = 12.0
	leaves.preprocess = 12.0
	leaves.local_coords = false
	leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	leaves.emission_box_extents = Vector3(18,1.5,18)
	leaves.position.y = 9.0
	leaves.direction = Vector3(1,0,.3)
	leaves.spread = 25
	leaves.gravity = Vector3(.12,-.45,.04)
	leaves.initial_velocity_min = .2
	leaves.initial_velocity_max = .5
	leaves.angular_velocity_min = -160
	leaves.angular_velocity_max = 160
	leaves.particle_flag_rotate_y = true
	leaves.angle_min = 0
	leaves.angle_max = 360
	var tones := Gradient.new()
	tones.colors = PackedColorArray([Color("#c9772f"),Color("#d9a441"),Color("#7d8b3e"),Color("#b5532c")])
	tones.offsets = PackedFloat32Array([0,.35,.7,1])
	leaves.color_initial_ramp = tones
	add_child(leaves)

func update(follow: Vector3, night: float) -> void:
	fireflies.global_position = Vector3(follow.x,follow.y+1.0,follow.z)
	leaves.global_position = Vector3(follow.x,follow.y+9.0,follow.z)
	high_fireflies.global_position = Vector3(follow.x,follow.y+5.5,follow.z)
	fireflies.emitting = night > .55
	high_fireflies.emitting = fireflies.emitting
	_firefly_mat.albedo_color = Color(1,1,1).lerp(Color(0,0,0),1.0-clampf(night,0,1))
	leaves.emitting = night < .5
