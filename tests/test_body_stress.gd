extends GutTest
## Deterministic, test-only. No additional profile or network values.
const Study = preload("res://characters/body_study.gd")
const Contact = preload("res://characters/body_contact.gd")
const COUNT := 100
const SEED := 12112026

class Giant extends Study.Body:
	func _shape(p: Vector3, surface: String) -> Vector3:
		var fitted := super._shape(p,surface)
		if surface=="Arms":
			var hand := smoothstep(.61,.74,absf(p.x))
			var center := Vector3(signf(p.x)*.74,1.44,-.058)
			fitted += (p-center)*.16*hand
		return fitted


static func oversized(model: Study) -> void:
	var body := Giant.new()
	model.actor.physique = body
	body.fit(model.actor.mesh,model.actor.original_mesh,{"height":213,"build":115,"belly":20,"shoulders":110,"frame":0})
	model.actor.combo.base = Transform3D(Basis.from_scale(Vector3.ONE*body.size),Vector3.ZERO)


static func sweep(model: Study, samples := 5) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var result := {"clips":0,"poses":0,"sweeps":0,"errors":{}}
	var anim: AnimationPlayer = model.actor.animation
	var clips := anim.get_animation_list()
	for i in COUNT+1:
		var shape := {}
		for key in Study.Body.LIMITS:
			var bounds: Array = Study.Body.LIMITS[key]
			shape[key] = rng.randi_range(bounds[0],bounds[1])
		if i==COUNT:
			oversized(model)
		else:
			model.actor.set_shape(shape)
		var body = model.actor.physique
		for k in Study.POSES.size():
			model.show_pose(k)
			var support := Contact.support(model.actor.mesh)
			var pose: String = Study.POSES[k]
			_check(result,i,pose,"soles",absf(minf(support.x,support.y)))
			if k!=1:
				_check(result,i,pose,"other sole",absf(maxf(support.x,support.y)))
			if k==6:
				_check(result,i,pose,"seat",absf(support.z-model.seat))
			_check(result,i,pose,"torso",body.guard.worst())
			result.poses += 1
		for k in [2,3]:
			for step in 41:
				model.show_pose(k,float(step)/40.)
				result.sweeps += 1
				var label: String = Study.POSES[k]+" sweep"
				_check(result,i,label,"hands",model.actor.swing.last_error)
				_check(result,i,label,"ankle",model.actor.swing.foot_error)
				_check(result,i,label,"torso",body.guard.worst())
		model.show_pose(0)
		for clip in clips:
			anim.stop()
			model.sk.reset_bone_poses()
			anim.play(clip,0.)
			for sample_index in samples:
				anim.seek(anim.current_animation_length*sample_index/samples,true)
				model.actor.adapt.apply()
				_check(result,i,clip,"torso",body.guard.worst())
				result.clips += 1
	return result


static func _check(result: Dictionary, index: int, clip: String, what: String, error: float) -> void:
	if is_finite(error) and error<.006:
		return
	var key := ("giant " if index==COUNT else "")+clip+" "+what
	var row: Array = result.errors.get(key,[0,0.,0])
	row[0] += 1
	if error>row[1]:
		row[1] = snappedf(error,.0001)
		row[2] = index
	result.errors[key] = row

func test_seeded_bodies_and_oversized_rig() -> void:
	var model := Study.new()
	add_child_autofree(model)
	var result := sweep(model)
	print("Body stress seed ",SEED," ",result)
	assert_eq(result.poses,(COUNT+1)*Study.POSES.size())
	assert_eq(result.sweeps,(COUNT+1)*2*41)
	assert_eq(result.clips,(COUNT+1)*model.actor.animation.get_animation_list().size()*5)
	assert_eq(result.errors,{})
	assert_almost_eq(model.actor.physique.size*model.actor.mesh.mesh.get_aabb().size.y,2.13,.003)
	assert_eq(Study.Body.clean({"height":213}).height,195)
