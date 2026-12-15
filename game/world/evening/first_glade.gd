extends RefCounted
const Areas = preload("res://world/world_areas.gd")
const Entry = preload("res://world/evening/opening.gd")
const Lesson = preload("res://world/evening/lesson.gd")
const GLADE := Vector2(-246,14)
const GUARD := "whisperwood-grove-0"

static func tick(net) -> void:
	var t: Dictionary = net.evening.data.town
	if int(t.get("chapter",0))!=4 or int(t.step) not in [2,3]:
		return
	var herd = net.critters
	var now: float = net.evening_time()
	var close := false
	var returning := false
	var inside := false
	for peer: int in net._bodies:
		if net._bodies[peer].downed or not net._motion.has(peer):
			continue
		var p: Vector3 = net.combat._position(peer)
		if int(t.step)==2:
			if net.combat.lit.has("wood_gate") and p.distance_to(net.combat.locations.wood_gate)<7:
				t.step = 3
				Lesson.record(net,net._bodies[peer].stable_id,"trail_opened",p)
				return
			continue
		if Areas.inside(p):
			inside = true
			if Vector2(p.x,p.z).distance_to(GLADE)<21:
				close = true
		elif p.z>=32 and p.z<54 and absf(p.x+244)<12:
			returning = true
	if int(t.step)!=3:
		return
	if t.has("glade_at"):
		if returning and not inside:
			t.step = 4
			Lesson.record(net,"world","family_returned",Entry.Town.ground(Areas.threshold))
		return
	if not close:
		return
	for i in 3:
		var id := "whisperwood-gate-%d"%i
		if not herd.brains.has(id) or herd.brains[id].health>0:
			return
	if not herd.brains.has(GUARD):
		return
	var moss = herd.brains[GUARD]
	if not t.has("guardian"):
		var at := Entry.Town.ground(GLADE+Vector2(0,-6))
		herd.tokens.release(moss.target,GUARD)
		herd._new_brain(GUARD,"mossback","whisperwood-grove",at)
		herd.capture()
		t.guardian = true
		Lesson.record(net,"world","mossback_arrived",at)
	elif moss.health<=0:
		t.glade_at = now
		Lesson.record(net,"world","glade_cleared",Entry.Town.ground(GLADE))
