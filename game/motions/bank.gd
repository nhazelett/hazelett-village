extends RefCounted
## Body-only beta libraries. The caller owns state selection, movement and props.
const GROUPS := [
	"stride", "leap", "quiet", "trail", "hands", "social",
	"daily", "jobs", "work", "ambient", "weather", "traversal",
]
const NATIVE_SPEED := {"walk": 1.56, "jog": 3.8, "sprint": 6.6}


static func attach(player: AnimationPlayer, group: String) -> Error:
	if not GROUPS.has(group):
		return ERR_INVALID_PARAMETER
	var model := player.get_node_or_null(player.root_node)
	if model == null or not model.has_node("Rig/GeneralSkeleton"):
		return ERR_DOES_NOT_EXIST
	var id := StringName("approved_" + group)
	var path := "res://motions/" + group + ".res"
	if player.has_animation_library(id):
		return OK if player.get_animation_library(id).resource_path == path else ERR_ALREADY_EXISTS
	var library := load(path) as AnimationLibrary
	if library == null:
		return ERR_CANT_OPEN
	return player.add_animation_library(id, library)
