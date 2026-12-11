"""C1: build the player's movement AnimationLibrary from Meshy library clips.

Run python tools/build_player_clips.py /path/to/godot-4.6.1 /path/to/clip-glbs
Each <file>.glb is a Meshy animate_model clip on Hazel's Mixamo rig (action ids
and task ids in docs/milestones/C1-movement.md). They are imported like the cast
(mixamo_humanoid BoneMap + fix_silhouette), so the clips address %GeneralSkeleton
and play on the player settler (imported with ual_humanoid) and every villager.
Root motion is removed: the game moves the body, the clip only animates it.
"""
from pathlib import Path
import json
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
# name in game: (source glb, loop, start s, end s or 0 = whole clip)
CLIPS = {
    "Walk": ("walk_566", True, 0, 0),
    "Jog": ("run_14", True, 0, 0),
    "Sprint": ("sprint_509", True, 0, 0),
    "SprintStop": ("stop_531", False, 0, 0),
    "TurnLeft": ("turnL_576", False, 0, 0),
    "TurnRight": ("turnR_586", False, 0, 0),
    "Sidestep": ("step_157", False, 0, 0),
    "Roll": ("roll_159", False, 0, 0),
    "Breath": ("breath_31", True, 0, 0),
}

SAVE = '''extends SceneTree
const CLIPS := %s
func _initialize() -> void:
	var cast: AnimationLibrary = load("res://villager_clips.res")
	var known := {}
	for n in ["Idle", "Walk", "Run"]:
		var a: Animation = cast.get_animation(n)
		for i in a.get_track_count():
			known[a.track_get_path(i).get_concatenated_subnames()] = true
	var library := AnimationLibrary.new()
	for name in CLIPS:
		var spec: Array = CLIPS[name]
		var scene = load("res://%%s.glb" %% spec[0]).instantiate()
		var player = scene.find_children("*", "AnimationPlayer", true, false)[0]
		var clip: Animation = player.get_animation(player.get_animation_list()[0]).duplicate()
		clip.loop_mode = Animation.LOOP_LINEAR if spec[1] else Animation.LOOP_NONE
		for i in range(clip.get_track_count()-1, -1, -1):
			var path := String(clip.track_get_path(i))
			if not known.has(clip.track_get_path(i).get_concatenated_subnames()):
				clip.remove_track(i)
			elif clip.track_get_type(i) == Animation.TYPE_POSITION_3D and not path.ends_with(":Hips"):
				clip.remove_track(i)
			elif clip.track_get_type(i) == Animation.TYPE_POSITION_3D:
				# In place: keep the hips' height, drop their travel.
				var keep := clip.position_track_interpolate(i, 0.0)
				for k in clip.track_get_key_count(i):
					var p: Vector3 = clip.track_get_key_value(i, k)
					clip.track_set_key_value(i, k, Vector3(keep.x, p.y, keep.z))
		library.add_animation(name, clip)
		print(name, " ", snappedf(clip.length, 0.01), " s, tracks ", clip.get_track_count())
		scene.free()
	quit(ResourceSaver.save(library, "res://player_clips.res", ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES))
''' % (json.dumps({k: [v[0], v[1]] for k, v in CLIPS.items()}),)

def main(engine, folder):
    import_settings = (ROOT / "game/art/meshy/characters/mayor.glb.import").read_text()
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        (work / "project.godot").write_text('config_version=5\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
        (work / "characters").mkdir()
        shutil.copy(ROOT / "game/characters/mixamo_humanoid.tres", work / "characters")
        shutil.copy(ROOT / "game/characters/villager_clips.res", work)
        for source in {v[0] for v in CLIPS.values()}:
            shutil.copy(Path(folder) / f"{source}.glb", work / f"{source}.glb")
            settings = import_settings.replace("res://art/meshy/characters/mayor.glb", f"res://{source}.glb")
            settings = "\n".join(l for l in settings.splitlines() if not l.startswith(("uid=", "path=", "dest_files=", "import_script/path")))
            (work / f"{source}.glb.import").write_text(settings + "\n")
        (work / "save.gd").write_text(SAVE)
        for args in [["--import"], ["--script", "save.gd"]]:
            subprocess.run([engine, "--headless", "--path", str(work), *args], check=True, timeout=300)
        shutil.copy(work / "player_clips.res", ROOT / "game/characters/player_clips.res")

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
