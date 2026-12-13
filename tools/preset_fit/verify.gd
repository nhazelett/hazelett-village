extends SceneTree
func _initialize():run.call_deferred()
func run():
	if not OS.get_cmdline_user_args().has("--isolated"):
		push_error("Use a disposable profile and pass --isolated")
		quit(1)
		return
	var room=load("res://room.tscn").instantiate()
	root.add_child(room)
	await process_frame
	if "--read" in OS.get_cmdline_user_args():
		print("Restored ",room.values," ",room.hair_color.to_html())
		if room.values.Body!=6 or room.values.Age!=1 or room.values.Hat!=2 or room.hair_color.to_html()!="853414ff":
			quit(2)
			return
		room.change("Age",-1)
		if room.actor.scene_file_path!="res://models/wood_heavy_strong_woman.glb":
			quit(3)
			return
		print("Adult outfit restored")
	else:
		room.testing=true
		for i in 7:
			room.values.Body=i
			for j in 3:
				room.values.Outfit=j%2
				room.values.Age=int(j==2)
				room.refresh()
				for k in room.MOVES.size():
					room.values.Motion=k
					room.refresh("Motion")
					for t in [0.0,.25,.5,.75]:
						room.player.seek(t*room.player.current_animation_length,true)
						room.sk.force_update_all_bone_transforms()
						if not room.sk.get_bone_global_pose(room.sk.find_bone("Head")).is_finite():
							quit(4)
							return
				for h in [1,2,3,4]:
					room.values.Hair=h
					for hat in 7:
						room.values.Hat=hat
						room.dress()
						if not room.anchor.get_child_count():
							quit(5)
							return
		print("21 presets / 126 clip plays / 588 hair + hat fitting calls")
		room.testing=false
		room.values.Outfit=1
		room.values.Hat=2
		room.dye(Color("#853414"),"Hair")
		print("Saved ",room.values," ",room.hair_color.to_html())
	quit()