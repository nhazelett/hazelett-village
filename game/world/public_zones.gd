extends RefCounted
## X/Z in metres. Project each continuous part of the reserve onto Z over
## the ENTIRE input X interval. A box spanning the lane or grazing the
## middle of an arc can miss every corner and still overlap the reserve.
const Valley = preload("res://world/valley.gd")
const RESERVED := "That spot's reserved for the village (public grounds)"
static var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/public_zones.json"))
static var civic: Array = JSON.parse_string(FileAccess.get_file_as_string("res://world/data/mayor_morning.json")).center

static func rect(edges: Array) -> Rect2:
	return Rect2(edges[0],edges[1],edges[2]-edges[0],edges[3]-edges[1])

static func footprint(box: AABB) -> Rect2:
	return Rect2(box.position.x,box.position.z,box.size.x,box.size.z)

static func market_edge(x: float) -> float:
	return plan.market_start + plan.market_bend * pow(x / plan.market_half_width, 2)

static func spans(left: float, right: float) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var near_x := absf(clampf(0.0,left,right))
	var far_x := maxf(absf(left),absf(right))
	if near_x < plan.hearth_radius:
		var reach := sqrt(plan.hearth_radius * plan.hearth_radius - near_x * near_x)
		result.append(Vector2(-reach,reach))
	if near_x < plan.lane_half_width:
		result.append(Vector2(0,market_edge(minf(far_x,plan.lane_half_width))))
	if near_x < plan.market_half_width:
		result.append(Vector2(market_edge(near_x),market_edge(minf(far_x,plan.market_half_width))+plan.market_depth))
	# The working town center stays protected until its fixtures actually move.
	if left < civic[2] and right > civic[0]:
		result.append(Vector2(civic[1],civic[3]))
	return result

static func overlaps(area: Rect2) -> bool:
	for span in spans(area.position.x,area.end.x):
		if span.x < area.end.y and span.y > area.position.y:
			return true
	return false

static func land_reason(area: Rect2) -> String:
	if not Rect2(-Valley.HALF_SIZE,-Valley.HALF_SIZE,2*Valley.HALF_SIZE,2*Valley.HALF_SIZE).encloses(area):
		return "Keep the whole footprint inside the valley"
	# River mesh vertices are sampled at two-metre intervals.
	if area.end.x > 140 and area.position.x < 256:
		for z in range(floori(area.position.y/2)*2,ceili(area.end.y/2)*2+1,2):
			var x := Valley.channel(z)
			var width := Valley.width(z)+1.8
			if area.position.x < x+width and area.end.x > x-width:
				return "Choose dry land away from the river"
	return ""

## CPU raster, no second formula in the shader. One row per 12.5 cm, with
## linear filtering at the edge. The exact vector test above decides placement.
const ORIGIN := Vector2(-180,-36)
const PIXELS := 8
const SIZE := Vector2i(360,272)*PIXELS

static func mask(claims: Dictionary, yards := {}) -> Image:
	var image := Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_R8)
	for i in SIZE.x:
		var x := ORIGIN.x+(i+.5)/PIXELS
		for span in spans(x,x):
			var top := roundi((span.x-ORIGIN.y)*PIXELS)
			var bottom := roundi((span.y-ORIGIN.y)*PIXELS)
			image.fill_rect(Rect2i(i,top,1,bottom-top),Color.WHITE)
	for deed: Dictionary in claims.values():
		var area := rect(deed.rect)
		if overlaps(area):
			image.fill_rect(Rect2i((area.position-ORIGIN)*PIXELS,area.size*PIXELS),Color.BLACK)
	for parts: Array in yards.values():
		for edges: Array in parts:
			var area := rect(edges)
			var pixels := Rect2i((area.position-ORIGIN)*PIXELS,area.size*PIXELS)
			pixels = pixels.intersection(Rect2i(Vector2i.ZERO,SIZE))
			if pixels.has_area():
				image.fill_rect(pixels,Color.BLACK)
	return image

static func paint(material: ShaderMaterial, claims: Dictionary, yards := {}) -> void:
	material.set_shader_parameter("reserve_map",ImageTexture.create_from_image(mask(claims,yards)))
	material.set_shader_parameter("reserve_uv",Vector4(ORIGIN.x,ORIGIN.y,float(PIXELS)/SIZE.x,float(PIXELS)/SIZE.y))
