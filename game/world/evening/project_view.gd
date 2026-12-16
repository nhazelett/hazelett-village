extends Node3D
const Work = preload("res://world/evening/projects.gd")
const Town = Work.Town
const Props = preload("res://world/evening/evening_props.gd")
const STAGES := ["stakes","frame","walls","roof"]
var carried: MeshInstance3D
var plank: MeshInstance3D
var letter: Node3D
var last := ""
var holding := false
var confirmed := -1
var spoke := false
var asked := false
var thanked := false

# Draft lines for story review. Keep the request local to the work site.
func wall_cue(body, town: Dictionary, clock: float) -> String:
	if int(town.get("chapter",0))!=2 or town.has("dusk_at"):
		return ""
	var site := Town.ground(Town.point(Work.sites.wall))
	if body.position.distance_to(site)>5.5:
		return ""
	if int(town.step)==2 and not asked and Work.ready(town,clock):
		asked = true
		return "My first cottage! Every time I reach for a nail, the wall tips. Could you hold it steady?"
	if int(town.step)==3 and asked and not thanked and town.get("cottage",false):
		thanked = true
		return "It’s standing! Baxter, we’ve got a wall!"
	return ""

func structure(id: String, stage: int) -> void:
	if stage==0:
		return
	var site: Dictionary = Work.sites[id]
	var half := Vector2(site.width,site.depth)*.5
	if not Work.Opening.clear_site(NetTransport.registry,site.center,half):
		return
	var lot := Node3D.new()
	add_child(lot)
	lot.position = Town.ground(Town.point(site.center))
	var path: String = site.models[STAGES[stage-1]]
	if not path.is_empty():
		lot.add_child((load(path) as PackedScene).instantiate())
		return
	var height := .82 if stage==1 else 2.75
	var width := .09 if stage==1 else .19
	var x := half.x
	var z := half.y
	var corners := [Vector3(-x,0,z),Vector3(x,0,z),Vector3(x,0,-z),Vector3(-x,0,-z)]
	for i in 4:
		var foot: Vector3 = corners[i]
		var top := foot+Vector3.UP*height
		Props.beam(lot,foot,top,width,"805233")
		Props.beam(lot,top,corners[(i+1)%4]+Vector3.UP*height,.024 if stage==1 else width,"c79d64")
	if stage>=3:
		Props.box(lot,Vector3.UP*1.32,Vector3(x*2,2.64,z*2),"c69569" if id=="band" else "ceae84")
		Props.box(lot,Vector3(0,1,(z+.04)*(1 if id=="band" else -1)),Vector3(1.2,2,.1),"573c30")
	if stage==4:
		Props.box(lot,Vector3.UP*2.9,Vector3(x*2+.6,.4,z*2+.6),"734033")

func rebuild(town: Dictionary, board: Node3D) -> void:
	var step := int(town.step) if int(town.chapter)==2 else 0
	var mask := int(town.get("ribbons",0))
	var band := Work.stage(town,"band")
	var cottage := Work.stage(town,"cottage")
	var key := str([step,band,cottage,mask,town.get("carrier","")])
	if last==key:
		return
	last = key
	for child in get_children():
		child.queue_free()
	carried = null
	plank = null
	structure("band",band)
	structure("cottage",cottage)
	if step==1:
		carried = Props.box(self,Town.ground(Town.point(Work.sites.post))+Vector3.UP*1.2,Vector3(.2,2.4,.2),"d89349")
	if step==2:
		plank = Props.box(self,Town.ground(Town.point(Work.sites.wall))+Vector3.UP*.82,Vector3(2,1.55,.14),"bb884f")
	if step==3 or mask!=0:
		for i in 4:
			var p := Town.ground(Town.point(Work.sites.poles[i]))
			var q := Town.ground(Town.point(Work.sites.poles[(i+1)%4]))
			Props.beam(self,p,p+Vector3.UP*2.9,.12,"7c5638")
			if mask & (1<<i):
				Props.beam(self,p+Vector3.UP*2.9,q+Vector3.UP*2.9,.04,"edd1a2")
				for j in 9:
					Props.box(self,p.lerp(q,(j+1)/10.0)+Vector3.UP*2.72,Vector3(.27,.35,.27),"e8b74c" if j%2 else "bc533b")
	if town.get("letter",false) and not letter:
		letter = Props.box(board,Vector3(.28,1.36,.31),Vector3(.47,.58,.04),"4a281e")
		Props.box(letter,Vector3(0,0,.03),Vector3(.4,.51,.04),"efd4a5")

func update(body, town: Dictionary, clock: float, nearby: String) -> void:
	if carried and town.has("carrier"):
		carried.hide()
		for person in NetTransport._bodies.values():
			if person.stable_id==town.carrier:
				carried.visible = true
				carried.transform = person.transform.translated_local(Vector3(.44,.64,0))
				carried.rotate_object_local(Vector3.RIGHT,.94)
	if plank:
		plank.rotation.z = 0 if town.has("brace") else -.17
	var mine: bool = town.get("brace","")==body.stable_id
	if not mine or not holding:
		confirmed = -1
	elif confirmed<0:
		confirmed = Time.get_ticks_msec()
	if holding and (nearby!="job-wall" or not Input.is_action_pressed("gather_once")):
		holding = false
		NetTransport.converse("job-wall","cancel")
	elif mine and holding and Time.get_ticks_msec()-confirmed>=Work.HOLD*1000:
		holding = false
		NetTransport.converse("job-wall","finish")

func prompt(task: String, town: Dictionary, clock: float) -> String:
	if task=="job-post":
		return "E · Carry the post"
	if task.begins_with("job-pin"):
		return "E · Hang bunting"
	var price := Work.cost(int(town.step),NetTransport._bodies.size())
	if not Work.enough(NetTransport.gathering.stockpile,price):
		return "Need %d wood and %d stone"%[price.x,price.y]
	if task=="job-frame":
		return "E · Raise the frame"
	if not Work.ready(town,clock):
		return "Waiting for Mayor Hale"
	if town.has("brace"):
		if confirmed<0:
			return "Wall held"
		return "Steady…  %d%%"%clampi(int(.1*(Time.get_ticks_msec()-confirmed)/Work.HOLD),0,100)
	return "Hold E · Steady the wall"

func progress(town: Dictionary) -> String:
	if int(town.step)==3:
		var n := 0
		for i in 4:
			n += (int(town.get("ribbons",0)) >> i) & 1
		return "%d / 4"%n
	var price := Work.cost(int(town.step),NetTransport._bodies.size())
	if int(town.step)==1:
		return ("By the crate" if not town.has("carrier") else "At the Band House")+" · %d wood"%price.x
	return "Across the road · %d wood, %d stone"%[price.x,price.y]
