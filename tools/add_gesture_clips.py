"""A21: add the talking gestures to the shared villager AnimationLibrary.

Run python tools/add_gesture_clips.py /path/to/godot-4.6.1 /path/to/gesture-glbs
after tools/rebuild_villager_clips.py. Each <name>.glb is a Meshy text_to_motion
clip applied to the Mayor's Mixamo rig (task ids in docs/milestones/A21-gestures.md).
They are imported exactly like the cast (mixamo_humanoid BoneMap + fix_silhouette),
so the clips address %GeneralSkeleton and play on every Meshy villager.
Each gesture also gets a "<Name>Sit" twin: upper body only, legs from Sit.
"""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GESTURES = ["talk", "nod", "wave", "laugh", "shrug", "point", "think", "proud"]
LOWER = ["Hips", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot", "LeftToes", "RightToes"]

SAVE = '''extends SceneTree
const GESTURES := %s
const LOWER := %s
func _initialize() -> void:
	var library: AnimationLibrary = load("res://villager_clips.res")
	var sit: Animation = library.get_animation("Sit")
	var known := {}
	for n in ["Idle", "Walk", "Run"]:
		var a: Animation = library.get_animation(n)
		for i in a.get_track_count():
			known[a.track_get_path(i).get_concatenated_subnames()] = true
	for g in GESTURES:
		var scene = load("res://%%s.glb" %% g).instantiate()
		var player = scene.find_children("*", "AnimationPlayer", true, false)[0]
		var source: Animation = player.get_animation(player.get_animation_list()[0])
		var clip: Animation = source.duplicate()
		clip.loop_mode = Animation.LOOP_NONE
		# Keep the villager where it stands: drop root motion and hip travel.
		for i in range(clip.get_track_count()-1, -1, -1):
			var path := String(clip.track_get_path(i))
			if not known.has(clip.track_get_path(i).get_concatenated_subnames()):
				clip.remove_track(i) # Mixamo extras such as headfront
			elif clip.track_get_type(i) == Animation.TYPE_POSITION_3D and not path.ends_with(":Hips"):
				clip.remove_track(i)
			elif clip.track_get_type(i) == Animation.TYPE_POSITION_3D and path.ends_with(":Hips"):
				# Hips height only (keeps knees honest), no drifting sideways.
				var keep := clip.position_track_interpolate(i, 0.0)
				for k in clip.track_get_key_count(i):
					var p: Vector3 = clip.track_get_key_value(i, k)
					clip.track_set_key_value(i, k, Vector3(keep.x, p.y, keep.z))
		var name: String = g.capitalize()
		library.add_animation(name, clip)
		var seated: Animation = clip.duplicate()
		for i in range(seated.get_track_count()-1, -1, -1):
			var bone := seated.track_get_path(i).get_concatenated_subnames()
			if bone in LOWER:
				seated.remove_track(i)
		for i in sit.get_track_count():
			var bone := sit.track_get_path(i).get_concatenated_subnames()
			if bone in LOWER and sit.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				var t := seated.add_track(Animation.TYPE_ROTATION_3D)
				seated.track_set_path(t, sit.track_get_path(i))
				seated.rotation_track_insert_key(t, 0, sit.rotation_track_interpolate(i, 0.0))
		library.add_animation(name + "Sit", seated)
		print(name, " ", snappedf(clip.length, 0.01), " s, tracks ", clip.get_track_count())
		scene.free()
	quit(ResourceSaver.save(library, "res://villager_clips.res", ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES))
''' % (GESTURES, LOWER)

def main(engine, folder):
    import_settings = (ROOT / "game/art/meshy/characters/mayor.glb.import").read_text()
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        (work / "project.godot").write_text('config_version=5\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        (work / "characters").mkdir()
        shutil.copy(ROOT / "game/characters/mixamo_humanoid.tres", work / "characters")
        shutil.copy(ROOT / "game/characters/villager_clips.res", work)
        for g in GESTURES:
            shutil.copy(Path(folder) / f"{g}.glb", work / f"{g}.glb")
            settings = import_settings.replace("res://art/meshy/characters/mayor.glb", f"res://{g}.glb")
            settings = "\n".join(l for l in settings.splitlines() if not l.startswith(("uid=", "path=", "dest_files=", "import_script/path")))
            (work / f"{g}.glb.import").write_text(settings + "\n")
        (work / "save.gd").write_text(SAVE)
        for args in [["--import"], ["--script", "save.gd"]]:
            subprocess.run([engine, "--headless", "--path", str(work), *args], check=True, timeout=300)
        shutil.copy(work / "villager_clips.res", ROOT / "game/characters/villager_clips.res")

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
