"""Rebuild the shared Godot AnimationLibrary from the shipped Quaternius settler.

Run python tools/rebuild_villager_clips.py /path/to/godot-4.6.1.
The isolated import keeps the playable settler's own rest pose and clip paths intact.
"""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SAVE_LIBRARY = '''extends SceneTree
func _initialize() -> void:
	var scene = load("res://settler.glb").instantiate()
	var player = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]
	assert(skeleton.find_bone("Hips") >= 0)
	var library = AnimationLibrary.new()
	for clip in ["Idle", "Walk", "Run", "Jump", "Fall"]:
		var animation: Animation = player.get_animation(clip).duplicate()
		library.add_animation(clip, animation)
	var sit: Animation = library.get_animation("Idle").duplicate()
	# Retain the Idle breathing and head motion, with a seated lower body.
	for i in range(sit.get_track_count()-1, -1, -1):
		var bone = sit.track_get_path(i).get_concatenated_subnames()
		if bone in ["LeftUpperLeg","RightUpperLeg","LeftLowerLeg","RightLowerLeg","LeftFoot","RightFoot","LeftToes","RightToes"]:
			sit.remove_track(i)
	for side in ["Left", "Right"]:
		var sign_x = 1.0 if side == "Left" else -1.0
		var parent_pose = skeleton.get_bone_global_rest(skeleton.find_bone("Hips")).basis
		for step in [["UpperLeg","LowerLeg",Vector3(.13*sign_x,-.12,.98)],["LowerLeg","Foot",Vector3(.06*sign_x,-1,.09)],["Foot","Toes",Vector3(.08*sign_x,-.2,1)]]:
			var index = skeleton.find_bone(side+step[0])
			var child = skeleton.find_bone(side+step[1])
			var rest = skeleton.get_bone_global_rest(index)
			var axis = rest.origin.direction_to(skeleton.get_bone_global_rest(child).origin)
			var goal = Basis(Quaternion(axis,step[2].normalized())) * rest.basis
			var track = sit.add_track(Animation.TYPE_ROTATION_3D)
			sit.track_set_path(track,NodePath("%GeneralSkeleton:"+side+step[0]))
			sit.rotation_track_insert_key(track,0,(parent_pose.inverse()*goal).get_rotation_quaternion())
			parent_pose = goal
	library.add_animation("Sit",sit)
	var status = ResourceSaver.save(library,"res://villager_clips.res",ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES)
	scene.free()
	quit(status)
'''

def main(engine):
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        (work / "project.godot").write_text('config_version=5\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        shutil.copy(ROOT / "game/characters/settler.glb", work)
        shutil.copy(ROOT / "tools/ual_humanoid.tres", work)
        settings = (ROOT / "game/characters/settler.glb.import").read_text()
        settings = settings.replace("res://characters/settler.glb", "res://settler.glb")
        settings = settings.replace("_subresources={}", '_subresources={"nodes":{"PATH:Rig/Skeleton3D":{"retarget/bone_map":Resource("res://ual_humanoid.tres"),"retarget/remove_tracks/unmapped_bones":true}}}')
        (work / "settler.glb.import").write_text(settings)
        (work / "save.gd").write_text(SAVE_LIBRARY)
        for args in [["--import"], ["--script", "save.gd"]]:
            subprocess.run([engine, "--headless", "--path", str(work), *args], check=True, timeout=90)
        shutil.copy(work / "villager_clips.res", ROOT / "game/characters/villager_clips.res")

if __name__ == "__main__":
    main(sys.argv[1])
