extends RefCounted
## Classify a grounded sole at the moment of contact. Nothing is written to the
## terrain or world state. Local and interpolated players use the same surfaces.
const Ground = preload("res://world/ground.gd")
const Valley = Ground.Valley
const Areas = Ground.Areas

# Midpoints of the soft dirt borders in meadow.gdshader. Ignore individual
# flecks of straw and gravel so a single step has one consistent material.
const CLEARING := 6.27
const TRACK := 1.06
static var _trail := Areas.trail()
static var _trail_box := Areas.trail_bounds(_trail)

static func at(foot: Vector3, collider: Object = null, roots: Image = null) -> String:
	# Sample the actual contact height, including a deck or rock above the ford.
	if Valley.water_scale(foot,foot.y) < 1.0:
		return "water"
	if collider is StaticBody3D and not collider is Ground:
		# Planks, crates and boulders all block the camera. Only the built
		# pieces carry layer 4. Natural rocks use their stable world IDs.
		if collider.get_collision_layer_value(4):
			return "wood"
		var id := String(collider.get_meta("world_id",collider.name))
		if id.begins_with("stone-") or id.begins_with("wild-boulder-") or id.begins_with("StandingStone"):
			return "stone"
		return "wood"
	var p := Vector2(foot.x,foot.z)
	if p.length_squared() < CLEARING*CLEARING or absf(p.x-Valley.channel(p.y)) < Valley.width(p.y)+1.35:
		return "dirt"
	if Ground.on_path(p.x,p.y,Ground.wagon_path,TRACK):
		return "dirt"
	if _trail_box.has_point(p) and Ground.on_path(p.x,p.y,_trail,float(Areas.woods.path_width)*.75+.06):
		return "dirt"
	if Areas.inside(foot):
		return "pine"
	if roots != null and not roots.is_empty():
		var uv := p / (2.0 * Ground.HALF_SIZE) + Vector2(.5,.5)
		var size := roots.get_size()
		var texel := Vector2i(uv * Vector2(size)).clamp(Vector2i.ZERO,size-Vector2i.ONE)
		if roots.get_pixelv(texel).r >= .5:
			return "pine"
	return "grass"
