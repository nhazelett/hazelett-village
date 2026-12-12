extends SubViewportContainer
## One independent camera and rig per portrait, with no scene or network dependency.
const SkinShader = preload("skin.gdshader")
const Back = preload("linen.gdshader")
const MOTION := ["Idle-loop","Walk-loop","Run-loop"]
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
var parts := {}
var materials := {}
var data: Dictionary
var index := 0
var settings: Dictionary
var person: Node3D
var head := -1
var shoulder := -1
var neck := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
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
	env.environment.ambient_light_energy = .379
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world.add_child(env)
	for entry in [[Vector3(-29,-34,0),.303,"fff1d8"],[Vector3(-7,63,0),.29,"d7e9ff"],[Vector3(-17,149,0),.90,"ffe1aa"]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = entry[0]
		sun.light_energy = entry[1]
		sun.light_color = Color(entry[2])
		if world.get_child_count()==2:
			sun.shadow_enabled = true
			sun.directional_shadow_max_distance = 7.
			sun.shadow_opacity = .33
			sun.shadow_bias = .035
			sun.shadow_normal_bias = .42
		world.add_child(sun)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	world.add_child(camera)
	camera.make_current()


func setup(path: String, which: int) -> bool:
	index = which
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	if gltf.append_from_file(path,state)!=OK: return false
	settings = state.json.asset.extras.workshop
	person = gltf.generate_scene(state,30.,false,false) as Node3D
	if not person: return false
	world.add_child(person)
	player = person.find_children("*","AnimationPlayer",true,false).front()
	rig = person.find_children("*","Skeleton3D",true,false).front()
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	head = rig.find_bone("Head")
	neck = rig.find_bone("neck_01")
	shoulder = rig.find_bone("spine_03")
	if mini(head,mini(shoulder,neck))<0: return false
	for mesh: MeshInstance3D in person.find_children("*","MeshInstance3D",true,false):
		if mesh.get_blend_shape_count()>0:
			face = mesh
			for k in face.get_blend_shape_count():
				forms[str(mesh.mesh.get_blend_shape_name(k))] = k
			body.shader = SkinShader
			var mat := mesh.get_active_material(0) as BaseMaterial3D
			for key in ["atlas","bump"]:
				var texture: Texture2D = mat.albedo_texture if key=="atlas" else mat.normal_texture
				var pix := texture.get_image()
				pix.generate_mipmaps(key=="bump")
				body.set_shader_parameter(key,ImageTexture.create_from_image(pix))
			mesh.material_override = body
		else:
			var name_tag: String = str(mesh.mesh.resource_name).split("_")[-1]
			parts[name_tag] = mesh
			for j in mesh.mesh.get_surface_count():
				var tag := str(mesh.get_active_material(j).resource_name).trim_prefix("Dye_")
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
	if index in [0,3]: print("RIG ", index," ",forms," ",parts.keys()," ")
	return face!=null and forms.has_all(["Broad","Fine","Smile","Blink"]) and parts.has_all(["Hair1","Hair2","Outfit1","Outfit2","Boots","Trousers"])


func dress(card: Dictionary) -> void:
	data = card
	var female: bool = index>=3
	sky.set_shader_parameter("glow",Color(GLOWS[index]))
	sky.set_shader_parameter("edge",Color(SHADE[index]))
	var hair := Color(LOCKS[card.hair_dye])
	body.set_shader_parameter("long_legs",card.legs==1)
	body.set_shader_parameter("shod",card.boots==1)
	var fabric := Color(DYES[card.dye])
	body.set_shader_parameter("female",female)
	body.set_shader_parameter("locks",hair)
	body.set_shader_parameter("skin",Color(TONES[card.skin]))
	body.set_shader_parameter("iris",Color(EYES[card.eyes]))
	body.set_shader_parameter("cloth",fabric.darkened(.22))
	body.set_shader_parameter("freckle",float(card.freckles))
	for k in parts:
		parts[k].visible = k=="Hair"+str(card.hair) or k=="Outfit"+str(card.coat) or (k=="Beard" and card.beard==1) or (k=="Trousers" and card.legs==1) or (k=="Boots" and card.boots==1)
	var palette := {"trousers":Color(PANTS[card.bottom]),"cloth":fabric,"trim":Color(EDGE[card.trim]),"hair":hair,
		"hair_light":hair.lerp(Color("#ffcf99"),.12),"hair_dark":hair.darkened(.17)}
	for tag in palette:
		if tag in materials: materials[tag].albedo_color = palette[tag]
	if forms.has("Tuck"): face.set_blend_shape_value(forms.Tuck,1. if data.hair==2 else 0.)
	face.set_blend_shape_value(forms.Broad,1. if card.face==1 else 0.)
	face.set_blend_shape_value(forms.Fine,(.79 if female else .90) if card.face==2 else 0.)


func pose(t: float, mode: int, frame: int, yaw: float, pitch: float, zoom: float, expression: int, compare_faces:=false) -> void:
	var k := t if compare_faces else t + index*1.731
	var clip: String = MOTION[mode]
	if player.assigned_animation!=clip: player.play(clip,0.)
	var span := player.get_animation(clip).length
	var phase := fposmod(t if compare_faces else t+index*.213,span)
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
	_turn(head,Vector3(-.132+.028*pulse*spring+lift,.091*cos(.82*k)*spring,.055*ease*spring))
	var blink := fposmod(k+sin(k*.76)*.23,3.76+index*.119)
	var amount := smoothstep(.0,.075,blink)*(1.-smoothstep(.103,.219,blink))
	var smile: float = [.42,.24,.86,.12][style]+.22*sin(.78*k)
	if compare_faces: smile = 0.
	if expression==1: smile=0.
	if expression==2: smile=1.
	if expression==3: amount=1.
	face.set_blend_shape_value(forms.Blink,amount)
	face.set_blend_shape_value(forms.Smile,clampf(smile,0.,1.))
	var h: float = data.height / 184.
	person.scale = Vector3.ONE*h
	person.rotation.y = yaw
	var focus := rig.to_global(rig.get_bone_global_pose(head).origin)
	var aim := Vector3(.0,1.62*h,.0)
	if frame==0:
		aim = Vector3(focus.x*.62,focus.y+(.083 if data.hair==2 else .053)*h,focus.z*.60)
		camera.size = (.56 if data.hair==2 else .483)*h/zoom
	elif frame==1:
		aim = Vector3(0.,1.375*h,0.)
		camera.size = 1.11*h/zoom
	else:
		aim = Vector3(0,1.00,0)
		camera.size = 2.28/zoom
	camera.position = aim + Vector3(0,sin(pitch),cos(pitch))*5.
	camera.look_at(aim)



func _turn(bone: int, v: Vector3) -> void:
	rig.set_bone_pose_rotation(bone,(rig.get_bone_pose_rotation(bone)*Quaternion.from_euler(v)).normalized())
