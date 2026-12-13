extends SubViewportContainer
## One independent camera and rig per portrait, with no scene or network dependency.
const SkinShader = preload("skin.gdshader")
const Fabric = preload("fabric.gdshader")
const FABRIC_TAGS := ["cloth","trim","trousers","hat","hat_light","hat_dark","scarf","pack","pack_dark"]
const FELT := ["644432","313b3b","7f302b","ac6b35","485e50","42546b","653f5e","c09860"]
const LEATHER := ["985634","60372a","473029","592629","364b46","383d48"]
const Back = preload("linen.gdshader")
const MOTION := ["Idle-loop","Walk-loop","Run-loop"]
const BUILDS := ["Lean","Muscular","Large","Petite"]
const FIT_PARTS := ["Torso","Outfit1","Outfit2","Boots","Trousers","Scarf","Pack",
	"Straps0","Straps1","Straps2"]
const LOCKS := ["33201b","61392a","9a4224","c58949","d0b488","988e85","282126","533424"]
const TONES := ["f3c7ad","e8ae8b","d6926e","b47754","925638","683e2c"]
const DYES := ["2a6262","7c3934","405271","737642","b2723a","61455a","383c40","795335"]
const EDGE := ["e6b971","b45336","438a84","e0cfac","b68150","466385","83434c","574034"]
const PANTS := ["453331","343944","493c50","353129","525348","614536"]
const EYES := ["66391f","947033","5a8767","5c8cb0","42454d"]
const GLOWS := ["9d8159","5e8c82","847288","809173","7c8598","a66954"]
const SHADE := ["3a2921","102930","261f2b","202e27","192738","381f24"]
var vp := SubViewport.new()
var sky := ShaderMaterial.new()
var world := Node3D.new()
var camera := Camera3D.new()
var rig: Skeleton3D
var player: AnimationPlayer
var face: MeshInstance3D
var body := ShaderMaterial.new()
var forms := {}
var heads := {}
var skins := {}
# Share the large texture maps and meshes. Pose, dyes and facial weights
# remain local to each independently animated portrait.
static var models := {}
static var maps := {}
static var fits := {}
var locks := preload("plaits.gd").new()
var shared_scale := false
var fit := 0
var fit_error := ""
var _base_path: String
var _meshes := {}
var _dyes := {}
var parts := {}
var materials := {}
var data: Dictionary
var index := 0
var settings: Dictionary
var person: Node3D
var head := -1
var feet: Array[int] = []
var shoulder := -1
var neck := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = false
	add_child(vp)
	vp.add_child(world)
	var bg := CanvasLayer.new()
	bg.layer = -2
	world.add_child(bg)
	var sheet := ColorRect.new()
	bg.add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.shader = Back
	sheet.material = sky
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CANVAS
	env.environment.background_canvas_max_layer = -2
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#f3e6dd")
	env.environment.ambient_light_energy = .36
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world.add_child(env)
	for entry in [[Vector3(-32,-29,0),.281,"ffefe4"],[Vector3(-12,65,0),.145,"d9e6ff"],[Vector3(-17,149,0),.46,"ffe1bd"]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = entry[0]
		sun.light_energy = entry[1]
		sun.light_color = Color(entry[2])
		if world.get_child_count()==2:
			sun.shadow_enabled = true
			sun.directional_shadow_max_distance = 7.
			sun.shadow_opacity = .135
			sun.shadow_bias = .035
			sun.shadow_normal_bias = .42
		world.add_child(sun)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	world.add_child(camera)
	camera.make_current()


func setup(path: String, which: int) -> bool:
	index = which
	_base_path = path
	if models.has(path):
		settings = models[path].settings
		person = models[path].scene.instantiate() as Node3D
	else:
		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		if gltf.append_from_file(path,state)!=OK: return false
		settings = state.json.asset.extras.workshop
		if settings.get("gear_version")!=2 or not settings.has("heads") or settings.heads.size()!=3: return false
		person = gltf.generate_scene(state,30.,false,false) as Node3D
		# Cache a pristine template. Slot one can already be wearing a saved
		# non-Lean build when the next slot opens.
		var template := PackedScene.new()
		if not person: return false
		if template.pack(person)!=OK:
			person.free()
			return false
		models[path] = {"settings":settings,"scene":template}
	if not person: return false
	world.add_child(person)
	player = person.find_children("*","AnimationPlayer",true,false).front()
	rig = person.find_children("*","Skeleton3D",true,false).front()
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for bone in ["foot_l","ball_l","foot_r","ball_r"]:
		var id := rig.find_bone(bone)
		if id<0: return false
		feet.append(id)
	head = rig.find_bone("Head")
	neck = rig.find_bone("neck_01")
	shoulder = rig.find_bone("spine_03")
	if mini(head,mini(shoulder,neck))<0: return false
	for mesh: MeshInstance3D in person.find_children("*","MeshInstance3D",true,false):
		var name_tag: String = str(mesh.mesh.resource_name).split("_")[-1]
		_meshes[name_tag] = mesh
		if name_tag=="Torso" or name_tag.begins_with("Head"):
			var local := ShaderMaterial.new()
			local.shader = SkinShader
			skins[name_tag] = local
			var mat := mesh.mesh.surface_get_material(0) as BaseMaterial3D
			for key in ["atlas","bump"]:
				var texture: Texture2D = mat.albedo_texture if key=="atlas" else mat.normal_texture
				if not maps.has(texture):
					var pix := texture.get_image()
					pix.generate_mipmaps(key=="bump")
					maps[texture] = ImageTexture.create_from_image(pix)
				local.set_shader_parameter(key,maps[texture])
			mesh.material_override = local
			if name_tag=="Torso":
				body = local
				continue
			var slot := name_tag.right(1).to_int()
			var pt: Array = settings.heads[slot].pupils
			local.set_shader_parameter("pupils",Vector4(pt[0],pt[1],pt[2],pt[3]))
			local.set_shader_parameter("sculpt",slot)
			heads[slot] = mesh
			for k in mesh.get_blend_shape_count():
				forms[str(mesh.mesh.get_blend_shape_name(k))] = k
		else:
			parts[name_tag] = mesh
			_dyes[name_tag] = []
			for j in mesh.mesh.get_surface_count():
				var tag := str(mesh.mesh.surface_get_material(j).resource_name).trim_prefix("Dye_")
				if not materials.has(tag) and tag in FABRIC_TAGS:
					var textile := ShaderMaterial.new()
					textile.shader = Fabric
					textile.set_shader_parameter("leather",tag.begins_with("pack"))
					materials[tag] = textile
				if not materials.has(tag):
					var cloth := StandardMaterial3D.new()
					cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
					cloth.metallic_specular = .26
					cloth.vertex_color_use_as_albedo = true
					cloth.roughness = .81
					if tag.begins_with("c_"):
						cloth.albedo_color = Color(tag.substr(2))
					materials[tag] = cloth
				mesh.set_surface_override_material(j,materials[tag])
				_dyes[name_tag].append(materials[tag])

	for slot in 3:
		if not parts.has_all(["Hair1For%d"%slot,"Hat1For%d"%slot,"Hat2For%d"%slot,"Straps%d"%slot]):
			return false
	if not _meshes.has_all(FIT_PARTS) or not heads.has_all([0,1,2]) or not forms.has_all(["Smile","Blink","Delver"]):
		return false
	if not fits.has(path):
		var lean := _capture_fit(person)
		if lean.is_empty(): return false
		fits[path] = lean
	rig.add_child(locks)
	locks.bone_idx = head
	return true


func _fit_key(build: int) -> String:
	return "%s_%s" % ["M" if index<3 else "F",("Delver" if build>=4 else "")+BUILDS[build%4]]


func _fit_path(build: int) -> String:
	if build==0: return _base_path
	return _base_path.get_base_dir().path_join("Fit_%s.glb" % _fit_key(build))


func _capture_fit(model: Node3D) -> Dictionary:
	# Only store resources, never a live second model. Animation paths and
	# skinned headwear must address the same joints in every build.
	var skel := model.get_node_or_null(person.get_path_to(rig)) as Skeleton3D
	var clips := model.get_node_or_null(person.get_path_to(player)) as AnimationPlayer
	if not skel or not clips or skel.get_bone_count()!=rig.get_bone_count(): return {}
	if not clips.has_animation_library(&""): return {}
	for action in MOTION:
		if not clips.has_animation(action): return {}
	var rests: Array[Transform3D] = []
	for i in rig.get_bone_count():
		if skel.get_bone_name(i)!=rig.get_bone_name(i) or skel.get_bone_parent(i)!=rig.get_bone_parent(i):
			return {}
		rests.append(skel.get_bone_rest(i))
	var meshes := {}
	var skin: Skin
	for node: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var tag: String = node.mesh.resource_name.split("_")[-1]
		if tag not in FIT_PARTS: continue
		if node.mesh.get_surface_count()!=_meshes[tag].mesh.get_surface_count(): return {}
		if not node.skin or (skin and skin!=node.skin): return {}
		skin = node.skin
		meshes[tag] = node.mesh
	if not meshes.has_all(FIT_PARTS): return {}
	var reference: Skin = _meshes.Torso.skin
	if skin.get_bind_count()!=reference.get_bind_count(): return {}
	for i in skin.get_bind_count():
		if skin.get_bind_bone(i)!=reference.get_bind_bone(i) or skin.get_bind_name(i)!=reference.get_bind_name(i):
			return {}
	return {"meshes":meshes,"skin":skin,"rests":rests,"clips":clips.get_animation_library(&"")}


func can_fit(build: int) -> bool:
	fit_error = ""
	if build<0 or build>=2*BUILDS.size():
		fit_error = "Unknown build."
		return false
	var path := _fit_path(build)
	if fits.has(path): return true
	fit_error = "Check Characters/" + path.get_file()
	if not FileAccess.file_exists(path): return false
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	if gltf.append_from_file(path,state)!=OK: return false
	var extras: Variant = state.json.get("asset",{}).get("extras",{})
	if not extras is Dictionary or extras.get("workshop_fit")!=_fit_key(build): return false
	if build>=4 and extras.get("delver_height_cm")!=149:
		fit_error = "Extract the matching Characters folder."
		return false
	var model := gltf.generate_scene(state,30.,false,false) as Node3D
	if not model: return false
	var candidate := _capture_fit(model)
	model.free()
	if candidate.is_empty(): return false
	fits[path] = candidate
	fit_error = ""
	return true


func _wear_build(build: int) -> void:
	if not can_fit(build) or build==fit: return
	var pieces: Dictionary = fits[_fit_path(build)]
	player.stop()
	player.remove_animation_library(&"")
	player.add_animation_library(&"",pieces.clips)
	for i in rig.get_bone_count():
		rig.set_bone_rest(i,pieces.rests[i])
	rig.reset_bone_poses()
	for tag in _meshes:
		var node: MeshInstance3D = _meshes[tag]
		node.skin = pieces.skin
		if tag not in FIT_PARTS: continue
		node.mesh = pieces.meshes[tag]
		if tag=="Torso": continue
		for j in _dyes[tag].size():
			node.set_surface_override_material(j,_dyes[tag][j])
	fit = build


func dress(card: Dictionary) -> void:
	_wear_build(card.get("build",0)+4*card.get("ancestry",0))
	data = card
	var female: bool = index>=3
	sky.set_shader_parameter("glow",Color(GLOWS[index]))
	sky.set_shader_parameter("edge",Color(SHADE[index]))
	var hair := Color(LOCKS[card.hair_dye])
	body.set_shader_parameter("dressed",card.coat!=0)
	body.set_shader_parameter("work_shirt",card.coat==2)
	body.set_shader_parameter("long_legs",card.legs==1)
	body.set_shader_parameter("shod",card.boots==1)
	var fabric := Color(DYES[card.dye])
	face = heads[card.face]
	for k in heads: heads[k].visible = k==card.face
	for material: ShaderMaterial in [body,face.material_override]:
		material.set_shader_parameter("female",female)
		material.set_shader_parameter("locks",hair)
		material.set_shader_parameter("skin",Color(TONES[card.skin]))
		material.set_shader_parameter("iris",Color(EYES[card.eyes]))
		material.set_shader_parameter("cloth",fabric.darkened(.22))
		material.set_shader_parameter("freckle",float(card.freckles))
	# Headwear changes the visible silhouette, never the chosen hairstyle.
	var pattern: int = 1 if card.coat==3 else card.coat
	var worn := ["Outfit%d"%pattern]
	face.set_blend_shape_value(forms.Delver,1. if fit>=4 else 0.)
	if not female:
		parts["Beard%d"%card.face].set_blend_shape_value(0,1. if fit>=4 else 0.)
	materials.cloth.set_shader_parameter("forge",card.coat==3)
	materials.cloth.set_shader_parameter("edging",Color(EDGE[card.trim]))
	if card.hat!=0:
		worn.append("Hat%dFor%d"%[card.hat,card.face])
		if card.hat==1 and card.hair==1: worn.append("HatHairFor%d"%card.face)
	elif card.hair==1:
		worn.append("Hair1For%d"%card.face)
	var beard: int = card.beard if fit<4 or female else card.whiskers
	if beard>0: worn.append("Beard%d"%card.face)
	locks.configure(rig.get_bone_global_rest(head),fit,card,hair,female)
	if card.scarf==1: worn.append("Scarf")
	if card.pack==1:
		worn.append("Pack")
		worn.append("Straps%d"%pattern)
	if card.legs==1: worn.append("Trousers")
	if card.boots==1: worn.append("Boots")
	for k in parts: parts[k].visible = k in worn
	var felt := Color(FELT[card.hat_dye])
	var bag := Color(LEATHER[card.pack_dye])
	var palette := {"trousers":Color(PANTS[card.bottom]),"cloth":fabric,"trim":Color(EDGE[card.trim]),
		"hat":felt,"hat_light":felt.lightened(.12),"hat_dark":felt.darkened(.12),
		"scarf":Color(DYES[card.scarf_dye]),"pack":bag,"pack_dark":bag.darkened(.48),
		"hair":hair,"hair_light":hair.lerp(Color("#ffcf99"),.12),"hair_dark":hair.darkened(.17)}
	for tag in palette:
		if not materials.has(tag): continue
		if tag in FABRIC_TAGS:
			materials[tag].set_shader_parameter("dye",palette[tag])
		else:
			materials[tag].albedo_color = palette[tag]
	if forms.has("Tuck"): face.set_blend_shape_value(forms.Tuck,1. if card.hat==2 else 0.)


func pose(t: float, mode: int, frame: int, yaw: float, pitch: float, zoom: float, expression: int, compare_faces:=false) -> void:
	var k := 0. if compare_faces else t + index*1.731
	var clip: String = MOTION[mode]
	if player.assigned_animation!=clip: player.play(clip,0.)
	var span := player.get_animation(clip).length
	if fit>=4 and mode==1:
		t *= 1.02
		t += .005*sin(2.*TAU*(t+index*.213)/span)
	var phase := 0. if compare_faces else fposmod(t+index*.213,span)
	rig.reset_bone_poses()
	player.seek(phase,true)
	var style: int = data.style
	var step := TAU*phase/span
	var ease := sin(k*1.43) if mode==0 else cos(step)
	var pulse := sin(k*2.33) if mode==0 else sin(step*2.)
	var lift: float = [-.01,-.063,-.067,.015][style]
	var spring: float = [.52,.79,1.26,.38][style]
	_turn(shoulder,Vector3(lift*.49+.017*pulse*spring,.025*ease*spring,.019*ease*spring))
	_turn(neck,Vector3(-.065+.034*sin(k*1.1)-lift*.45,.076*sin(.91*k)*spring,.014*sin(k*1.17)))
	_turn(head,Vector3(-.086+.022*pulse*spring+lift,.091*cos(.82*k)*spring,.033*ease*spring))
	if locks.visible:
		var skull := rig.get_bone_global_pose(head)*rig.get_bone_global_rest(head).affine_inverse()
		var chest := rig.get_bone_global_pose(shoulder)*rig.get_bone_global_rest(shoulder).affine_inverse()
		locks.mat.set_shader_parameter("chest",skull.affine_inverse()*chest)
		var sway := .001 if mode==0 else (.005 if mode==1 else .009)
		locks.mat.set_shader_parameter("swing",Vector2(sin(step-.52),.41*cos(2.*step-.76))*sway)
	var blink := fposmod(k+sin(k*.76)*.23,3.76+index*.119)
	var amount := smoothstep(.0,.075,blink)*(1.-smoothstep(.103,.219,blink))
	var smile: float = [.42,.24,.86,.12][style]+.22*sin(.78*k)
	if compare_faces:
		smile = 0.
		amount = 0.
		var straight := rig.get_bone_global_pose(head)
		straight.basis = rig.get_bone_global_rest(head).basis
		rig.set_bone_global_pose(head,straight)
	if expression==1: smile=0.
	if expression==2: smile=1.
	if expression==3: amount=1.
	face.set_blend_shape_value(forms.Blink,amount)
	face.set_blend_shape_value(forms.Smile,clampf(smile,0.,1.))
	var floor_y := .35 if fit>=4 else 0.
	var h: float = data.delver_height/149. if fit>=4 else data.height/184.
	person.position.y = -floor_y*h
	person.scale = Vector3.ONE*h
	person.rotation.y = yaw
	var focus := rig.to_global(rig.get_bone_global_pose(head).origin)
	var aim := Vector3(.0,1.62*h,.0)
	if frame==0:
		aim = Vector3(focus.x*.62,focus.y+(.092 if data.hat!=0 else (.079 if compare_faces else .069))*h,focus.z*.60)
		camera.size = (.544 if data.hat!=0 else (.357 if compare_faces else .444))*h/zoom
	elif frame==1:
		aim = Vector3(0.,(1.387-floor_y)*h,-.055*h if data.pack==1 else 0.)
		camera.size = (1.27 if data.hat!=0 else 1.145)*h/zoom
	else:
		aim = Vector3(0,1.00,0)
		camera.size = 2.28/zoom
		if fit>=4 and not shared_scale:
			aim.y = .74
			camera.size = 1.74/zoom
	camera.position = aim + Vector3(0,sin(pitch),cos(pitch))*5.
	camera.look_at(aim)
	if frame==2 and vp.size.y>0:
		var a := _sole(0,h)
		var b := _sole(2,h)
		sky.set_shader_parameter("feet",Vector4(a.x,a.y,b.x,b.y))
		sky.set_shader_parameter("contact",Vector2(a.z,b.z))
		sky.set_shader_parameter("scale_m",Vector2(vp.size)*camera.size/(h*vp.size.y))
	else:
		sky.set_shader_parameter("scale_m",Vector2.ZERO)


func _sole(which: int,h: float) -> Vector3:
	# Project the moving ankle and ball onto the studio floor. Lifted
	# feet cast less shadow. Leave the rig and animation untouched.
	var ankle := rig.to_global(rig.get_bone_global_pose(feet[which]).origin)
	var ball := rig.to_global(rig.get_bone_global_pose(feet[which+1]).origin)
	var ground := ankle.lerp(ball,.57)
	ground.y = 0.
	var uv := camera.unproject_position(ground)/Vector2(vp.size)
	var lift := minf(ankle.y/h-.084,ball.y/h-.045)
	return Vector3(uv.x,uv.y,1.-smoothstep(.008,.14,lift))



func _turn(bone: int, v: Vector3) -> void:
	rig.set_bone_pose_rotation(bone,(rig.get_bone_pose_rotation(bone)*Quaternion.from_euler(v)).normalized())
