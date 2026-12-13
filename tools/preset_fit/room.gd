extends Node3D
const CLIPS = preload("res://characters/player_clips.res")
const BODIES = ["lean_man","man","muscular_man","woman","muscular_woman","strong_woman","heavy_strong_woman"]
const NAMES = ["Lean man","Man","Muscular man","Woman","Muscular woman","Strong woman","Heavy strong woman"]
const MOVES = ["Walk","Jog","Sprint","Breath","TurnLeft","Sidestep"]
const GOLD = Color("#f3c988")
const PAPER = Color("#fff5e3")
const SEA = Color("#acdbcf")
const NEW = ["hair_crew","hair_long_straight","hair_afro","hair_bob"]
var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://art/meshy/wear/wear.json")).pieces
var values = {"Body":1,"Outfit":0,"Age":0,"Hair":0,"Beard":0,"Hat":0,"Motion":0}
var options = {"Body":NAMES,"Outfit":["Settler","Woodsman"],"Age":["Adult","Elder"],"Motion":MOVES}
var items = {"Hair":[""],"Beard":[""],"Hat":[""]}
var buttons = {}
var pivot = Node3D.new()
var cam = Camera3D.new()
var actor: Node3D
var player: AnimationPlayer
var sk: Skeleton3D
var original_mesh: Mesh
var tucked_mesh: ArrayMesh
var body_mesh: MeshInstance3D
var anchor: BoneAttachment3D
var mount_scale = Vector3.ONE
var mount_offset = Vector3.ZERO
var hair_color = Color("#714534")
var beard_color = Color("#54352a")
var hint: Label
var paused = false
var zoom = false
var dragging = false
var ui = CanvasLayer.new()
var elapsed = 0.
var pause_button: Button
var zoom_button: Button
var turn = false
var testing = false

func _ready():
	testing = "--check" in OS.get_cmdline_user_args()
	for k in NEW:items.Hair.append(k)
	for row in catalog:
		var key = row.kind.capitalize()
		if not items[key].has(row.id):items[key].append(row.id)
	for key in items:
		options[key]=["Original" if key=="Hair" else "None"]
		for id in items[key].slice(1):
			options[key].append(str(id).trim_prefix(key.to_lower()+"_").capitalize())
	add_child(pivot)
	add_child(cam)
	add_child(ui)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.environment=Environment.new()
	cam.environment.background_mode=Environment.BG_COLOR
	cam.environment.background_color=Color("#20323a")
	cam.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_color=Color("#eaf4ff")
	cam.environment.ambient_light_energy=.53
	for i in 2:
		var sun=DirectionalLight3D.new()
		add_child(sun)
		sun.rotation_degrees=[Vector3(-28,-30,0),Vector3(-30,144,0)][i]
		sun.light_color=[Color("#fff1df"),Color("#ffe0b5")][i]
		sun.light_energy=[.68,1.16][i]
	pivot.rotation.y=-.22
	if not testing and FileAccess.file_exists("user://preview.json"):
		var saved=JSON.parse_string(FileAccess.get_file_as_string("user://preview.json"))
		if saved is Dictionary:
			for key in values:values[key]=clampi(int(saved.get(key,0)),0,options[key].size()-1)
			hair_color=Color.from_string(str(saved.get("hair_color","")),hair_color)
			beard_color=Color.from_string(str(saved.get("beard_color","")),beard_color)
	build_ui()
	refresh()
	if testing:check.call_deferred()

func save_preview():
	if testing:return
	var data=values.duplicate()
	data.hair_color=hair_color.to_html()
	data.beard_color=beard_color.to_html()
	var f=FileAccess.open("user://preview.json",FileAccess.WRITE)
	if f:f.store_string(JSON.stringify(data))

func panel(x,y,w,h,ink):
	var rect=ColorRect.new()
	rect.color=ink
	rect.position=Vector2(x,y)
	rect.size=Vector2(w,h)
	ui.add_child(rect)

func label(x,y,w,h,txt,fs,ink,serif=false):
	var l=Label.new()
	l.position=Vector2(x,y)
	l.size=Vector2(w,h)
	l.text=txt
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var font=SystemFont.new()
	font.font_names=PackedStringArray(["Georgia"] if serif else ["Segoe UI"])
	font.font_weight=400 if serif else 600
	l.add_theme_font_override("font",font)
	l.add_theme_font_size_override("font_size",fs)
	l.add_theme_color_override("font_color",ink)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ui.add_child(l)
	return l

func button(x,y,w,txt,action):
	var b=Button.new()
	b.position=Vector2(x,y)
	b.size=Vector2(w,42)
	b.focus_mode=Control.FOCUS_NONE
	b.text=txt
	b.add_theme_font_size_override("font_size",17)
	b.add_theme_color_override("font_color",PAPER)
	for mode in ["normal","hover","pressed","disabled"]:
		var box=StyleBoxFlat.new()
		box.bg_color=Color("#29424a") if mode=="normal" else (Color("#1c3037") if mode=="disabled" else Color("#416966"))
		box.set_corner_radius_all(6)
		b.add_theme_stylebox_override(mode,box)
	b.pressed.connect(action)
	ui.add_child(b)
	return b

func build_ui():
	panel(0,0,448,800,Color("#13262d"))
	panel(448,0,2,800,Color("#b79c6b"))
	label(33,24,380,25,"HAZELETT VILLAGE    /    STUDIO  01",16,GOLD)
	label(31,54,402,56,"The fitting room",40,PAPER,true)
	var y=135
	for key in ["Body","Outfit","Age","Hair","Beard","Hat","Motion"]:
		if key=="Hair" or key=="Motion":
			panel(32,y+4,382,1,Color("#36525a"))
			y+=27
		label(32,y,90,42,key,18,SEA)
		var left=button(119,y,38,"‹",change.bind(key,-1))
		var mid=button(161,y,209,"",change.bind(key,1))
		var right=button(374,y,38,"›",change.bind(key,1))
		buttons[key]=[left,mid,right]
		y+=53
		if key=="Hair" or key=="Beard":
			var picker=ColorPickerButton.new()
			picker.position=Vector2(119,y)
			picker.size=Vector2(293,24)
			picker.edit_alpha=false
			picker.color=hair_color if key=="Hair" else beard_color
			picker.color_changed.connect(dye.bind(key))
			ui.add_child(picker)
			label(32,y,85,25,"Tint",14,GOLD)
			y+=38
	pause_button=button(32,650,118,"Pause",pause)
	zoom_button=button(160,650,130,"Face",toggle_zoom)
	button(300,650,112,"Turn",spin)
	hint=label(32,707,387,75,"",15,Color("#b8cbd0"))
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label(482,28,350,26,"PRESET STUDY",15,GOLD)
	label(482,746,770,35,"Drag to rotate     /     Wheel to zoom     /     Space to pause     /     Esc to close",16,SEA)

func change(key,direction):
	values[key]=posmod(values[key]+direction,options[key].size())
	refresh(key)
	save_preview()

func dye(color,key):
	if key=="Hair":hair_color=color
	else:beard_color=color
	dress()
	save_preview()

func pause():
	paused=not paused
	pause_button.text="Play" if paused else "Pause"

func spin():
	turn=not turn

func toggle_zoom():
	zoom=not zoom
	zoom_button.text="Full body" if zoom else "Face"
	position_camera()

func position_camera():
	cam.size=.89 if zoom else 2.34
	cam.position=Vector3(-.28*cam.size,1.588 if zoom else .90,5)

func refresh(key="Body"):
	for k in buttons:
		for b in buttons[k]:b.disabled=(k=="Outfit" and values.Age==1)
		buttons[k][1].text="Base clothing" if k=="Outfit" and values.Age==1 else options[k][values[k]]
	hint.text="Elder models have base clothing only. Your adult outfit is kept." if values.Age==1 else "Original hair is part of the model. Added hair and beards can be tinted. Check the fit from the side."
	if key in ["Body","Outfit","Age"]:
		if actor:actor.free()
		var prefix="elder" if values.Age==1 else ["settler","wood"][values.Outfit]
		actor=load("res://models/"+prefix+"_"+BODIES[values.Body]+".glb").instantiate()
		pivot.add_child(actor)
		var view=actor.find_children("*","MeshInstance3D",true,false)[0]
		body_mesh=view
		original_mesh=view.mesh
		var bounds=view.mesh.get_aabb()
		var factor=1.8/bounds.size.y
		actor.scale=Vector3.ONE*factor
		actor.position=-Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)*factor
		sk=actor.get_node("%GeneralSkeleton")
		var head=sk.get_bone_global_rest(sk.find_bone("Head")).origin
		var top=bounds.end.y-head.y
		var box=AABB()
		var started=false
		for v in view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var p=v-head
			if p.y<top*.27 or p.y>top*.79:continue
			if not started:
				box=AABB(p,Vector3.ZERO)
				started=true
			else:box=box.expand(p)
		mount_scale=Vector3(box.size.x/.187,top/.23,box.size.z/.23)
		mount_offset=Vector3(box.get_center().x,0,box.get_center().z)
		# Keep the base hairstyle intact for Original. Tuck the crown inside
		# fitted hair without touching the imported mesh or face below the brow.
		tucked_mesh=ArrayMesh.new()
		var arrays=original_mesh.surface_get_arrays(0)
		var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			var p=verts[i]-head-mount_offset
			var amount=smoothstep(.53,.93,p.y/top)
			p.x*=1.-.16*amount
			p.z*=1.-.21*amount
			p.y-=top*.14*amount
			verts[i]=head+mount_offset+p
		arrays[Mesh.ARRAY_VERTEX]=verts
		tucked_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		tucked_mesh.surface_set_material(0,original_mesh.surface_get_material(0))
		anchor=BoneAttachment3D.new()
		anchor.bone_name="Head"
		sk.add_child(anchor)
		player=AnimationPlayer.new()
		actor.add_child(player)
		player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		player.add_animation_library("",CLIPS)
		position_camera()
	if key=="Motion" or key in ["Body","Outfit","Age"]:
		player.play(MOVES[values.Motion])
		player.seek(fmod(elapsed,player.current_animation_length),true)
	dress()

func dress():
	for c in anchor.get_children():c.free()
	var holder=Node3D.new()
	anchor.add_child(holder)
	holder.position=mount_offset
	holder.scale=mount_scale
	var hat=items.Hat[values.Hat]
	body_mesh.mesh=tucked_mesh if values.Hair or values.Hat else original_mesh
	for row in catalog:
		var key=row.kind.capitalize()
		if row.id!=items[key][values[key]]:continue
		if key=="Hair" and hat=="hat_bonnet":continue
		var mount=Node3D.new()
		holder.add_child(mount)
		mount.position=Vector3(row.offset[0],row.offset[1],row.offset[2])
		mount.rotation_degrees=Vector3(row.rotation_degrees[0],row.rotation_degrees[1],row.rotation_degrees[2])
		mount.scale=Vector3.ONE*row.scale
		if row.id=="hair_bob" and hat=="":mount.position.y+=.023
		if row.id=="hair_long_straight" and hat=="":mount.position.z+=.006
		var part=load(row.get("under_hat",row.file) if hat!="" else row.file).instantiate()
		mount.add_child(part)
		if row.tint:
			for mesh in part.find_children("*","MeshInstance3D",true,false):
				for i in mesh.mesh.get_surface_count():
					var mat=mesh.get_active_material(i).duplicate()
					mat.albedo_color=hair_color if key=="Hair" else beard_color
					mesh.set_surface_override_material(i,mat)

func _process(delta):
	if turn:pivot.rotation.y+=delta*.72
	if paused or testing:return
	elapsed+=delta
	player.seek(fmod(elapsed,CLIPS.get_animation(MOVES[values.Motion]).length),true)

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ESCAPE:get_tree().quit()
		if event.keycode==KEY_SPACE:pause()
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:dragging=event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if zoom!=(event.button_index==MOUSE_BUTTON_WHEEL_UP):toggle_zoom()
	if event is InputEventMouseMotion and dragging and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		turn=false
		pivot.rotation.y+=event.relative.x*.009

func check():
	var folder=OS.get_environment("FIT_CAPTURE_DIR")
	if folder.is_empty():folder=ProjectSettings.globalize_path("user://checks/")
	DirAccess.make_dir_recursive_absolute(folder)
	for i in BODIES.size():
		for j in 3:
			values.Body=i
			values.Outfit=j%2
			values.Age=int(j==2)
			values.Hair=0
			values.Hat=0
			values.Beard=0
			refresh()
			await RenderingServer.frame_post_draw
			if i==1 and j==0:get_viewport().get_texture().get_image().save_png(folder+"room.png")
			zoom=true
			position_camera()
			for h in 5:
				values.Hair=h
				dress()
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().get_region(Rect2i(602,30,530,540)).save_jpg(folder+"%d_%d_%d.jpg"%[i,j,h],.93)
			zoom=false
	for k in items:
		for i in items[k].size():
			values[k]=i
			dress()
			await RenderingServer.frame_post_draw
		values[k]=0
	print("Checked 21 presets and all accessory IDs.")
	get_tree().quit()
