extends Node3D
const Opening = preload("res://world/evening/opening.gd")
const Town = preload("res://world/evening/village_morning.gd")
const Fit = preload("res://art/meshy/meshy_model.gd")
const Posts = preload("res://world/evening/evening_props.gd")
const MARKER := "res://art/meshy/props/homestead_marker.glb"
const CLOTH := ["ac4139","d9a444","4d8790","77825b"]
var _surface: SurfaceTool
var _canvas: Node3D
var _stamp := ""
var free_flags: Array[Vector3] = []
var beacon: Label3D

func guide(at: Vector3, enabled: bool) -> String:
	if not beacon:
		beacon = _label(self,"",Vector3.ZERO,.007)
		beacon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		beacon.fixed_size = true
		beacon.pixel_size = .001
		beacon.no_depth_test = true
		beacon.outline_size = 7
	beacon.visible = enabled and not free_flags.is_empty()
	if not beacon.visible:
		return ""
	var closest := free_flags[0]
	for candidate in free_flags:
		if candidate.distance_squared_to(at)<closest.distance_squared_to(at):
			closest = candidate
	var delta := closest-at
	var metres := Vector2(delta.x,delta.z).length()
	var compass := ["E","SE","S","SW","W","NW","N","NE"]
	var heading: String = compass[posmod(roundi(atan2(delta.z,delta.x)*4/PI),8)]
	beacon.position = closest+Vector3.UP*2.25
	beacon.text = "Gold flag  ·  %d m"%ceili(metres)
	return "Gold flag  ·  %d m %s"%[ceili(metres),heading]

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: String) -> void:
	var normal := (b-a).cross(c-a).normalized()
	for p in [a,b,c,a,c,d]:
		_surface.set_color(Color(color))
		_surface.set_normal(normal)
		_surface.add_vertex(p)

func _stick(a: Vector3,b: Vector3,width: float,color: String) -> void:
	var axis := a.direction_to(b)
	var x := axis.cross(Vector3.FORWARD if absf(axis.z)<.85 else Vector3.RIGHT).normalized()*width*.5
	var y := axis.cross(x).normalized()*width*.5
	var corners := [x+y,-x+y,-x-y,x-y]
	for i in 4:
		var u: Vector3 = corners[i]
		var v: Vector3 = corners[(i+1)%4]
		_quad(a+u,a+v,b+v,b+u,color)
	_quad(b+x+y,b-x+y,b-x-y,b+x-y,color)

func _border(area: Rect2,festive: bool) -> void:
	var corners := [area.position,Vector2(area.end.x,area.position.y),area.end,Vector2(area.position.x,area.end.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i+1)%4]
		var spans := ceili(a.distance_to(b)/(4.4 if festive else 3.0))
		for j in spans:
			var foot := Town.ground(a.lerp(b,float(j)/spans))
			var next := Town.ground(a.lerp(b,float(j+1)/spans))
			var h := 1.13 if festive else .59
			_stick(foot,foot+Vector3.UP*(h+.14),.10 if festive else .065,"916d4a")
			var start := foot+Vector3.UP*h
			var end := next+Vector3.UP*h
			var sag := (start+end)*.5-Vector3.UP*.12
			_stick(start,sag,.027,"ab9876")
			_stick(sag,end,.027,"ab9876")
			if festive:
				for k in 4:
					var f := (k+.5)/4.0
					var p := start.lerp(end,f)-Vector3.UP*(.12*(1-absf(f*2-1)))
					var side := (end-start).normalized()*.17
					_quad(p-side,p+side,p+Vector3.DOWN*.33,p+Vector3.DOWN*.33,CLOTH[(i+j+k)%4])

func _label(parent: Node3D,words: String,at: Vector3,scale_px: float) -> Label3D:
	var text := Label3D.new()
	text.text = words
	text.font_size = 38
	text.pixel_size = scale_px
	text.outline_size = 3
	text.modulate = Color("#fff0bc")
	text.position = at
	text.double_sided = true
	parent.add_child(text)
	return text

func _sign(lot: Dictionary) -> void:
	var area := Town.rect(lot.rect)
	var p := area.get_center().clamp(area.position,area.end)
	var inward := p.direction_to(Vector2.ZERO)
	p += inward*(minf(area.size.x,area.size.y)*.5)
	var signpost := Node3D.new()
	_canvas.add_child(signpost)
	signpost.position = Town.ground(p)
	signpost.rotation.y = atan2(inward.x,inward.y)
	Posts.box(signpost,Vector3(0,.52,-.09),Vector3(.12,1.04,.12),"745637")
	Posts.box(signpost,Vector3.UP*1.0,Vector3(1.43,.59,.09),"79603c")
	_label(signpost,lot.name,Vector3(0,.93,.052),.0039)
	var ink := "dcc795"
	var lines: Array = []
	match lot.doodle:
		"pot": lines = [[-.15,.02],[-.12,-.07],[.11,-.07],[.15,.02],[-.15,.02],[-.08,.06],[.08,.06]]
		"bell": lines = [[-.12,-.06],[-.075,-.015],[-.06,.075],[0,.11],[.06,.075],[.075,-.015],[.12,-.06],[-.12,-.06]]
		"anvil": lines = [[-.14,.07],[.14,.07],[.09,.01],[.04,.01],[.02,-.05],[.09,-.08],[-.09,-.08],[-.035,-.05],[-.05,.01],[-.14,.07]]
		"leaf": lines = [[-.11,-.07],[-.09,.02],[.11,.09],[.07,-.03],[-.11,-.07],[.055,.05]]
	for i in range(1,lines.size()):
		Posts.beam(signpost,Vector3(lines[i-1][0],1.15+lines[i-1][1],.058),Vector3(lines[i][0],1.15+lines[i][1],.058),.019,ink)

func refresh(town: Dictionary,world,show_hearth: bool) -> void:
	var key := JSON.stringify([Opening.chapter(town),town.get("band_frame",false),town.claims,town.stones,show_hearth,world.changes.size()])
	if key == _stamp:
		return
	_stamp = key
	free_flags.clear()
	if _canvas:
		remove_child(_canvas)
		_canvas.queue_free()
	_canvas = Node3D.new()
	add_child(_canvas)
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lot: Dictionary in Opening.lots(town):
		if lot.id=="band_house" and town.get("band_frame",false):
			continue
		_border(Town.rect(lot.rect),false)
		_sign(lot)
	var claimed := {}
	for c: Dictionary in town.claims.values():
		claimed[c.id] = true
		var deed := Town.rect(c.rect)
		# Low corner stakes show the full buildable footprint from the mailbox.
		for corner: Vector2 in [deed.position,Vector2(deed.end.x,deed.position.y),deed.end,Vector2(deed.position.x,deed.end.y)]:
			var foot := Town.ground(corner)
			var tip := foot+Vector3.UP*.72
			_stick(foot,tip,.13,"916d4a")
			_stick(tip,tip+Vector3.UP*.11,.15,"e1bd7d")
		var marker := Fit.fit(load(MARKER),1.4)
		_canvas.add_child(marker)
		var place := Town.marker(c.rect)
		marker.position = Town.ground(place)
		var inward := place.direction_to(Vector2.ZERO)
		marker.rotation.y = atan2(inward.x,inward.y)
		# The mesh pivot includes the flag; the plank extends right of center.
		var label := _label(marker,c.name,Vector3(.24,.54,.054),.0035)
		var width := ThemeDB.fallback_font.get_string_size(c.name,HORIZONTAL_ALIGNMENT_LEFT,-1,label.font_size).x
		label.pixel_size = minf(label.pixel_size,.59/maxf(1,width))
		marker.name = "Mail_"+c.id
	for id: String in Town.plots(town):
		var edges: Array = Town.plots(town)[id]
		if claimed.has(id) or not Town.free_plot(town,edges,world):
			continue
		var p := Town.ground(Town.marker(edges))
		free_flags.append(p)
		_stick(p,p+Vector3.UP*1.3,.10,"ac8764")
		_quad(p+Vector3.UP*1.26,p+Vector3(.42,1.22,0),p+Vector3(.24,1.03,0),p+Vector3.UP,"deaa56")
	var mesh := MeshInstance3D.new()
	mesh.mesh = _surface.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1
	mesh.material_override = mat
	_canvas.add_child(mesh)
	# Level 2's benches and ring now come from the Hearth itself
	# (campfire.gd pit + hearth_decor.json), so they follow every level-up.
