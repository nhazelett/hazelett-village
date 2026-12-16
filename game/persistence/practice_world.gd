extends RefCounted
## A practice playthrough is always a new local world, never a replacement for Play.
const CASES := {
	"Clem":["Clem arrives","Watch the wagon come down the lantern road."],
	"Hale":["Hale's cottage","Hold E at the wall while the Mayor works."],
	"Tobin":["Meet Tobin","Follow the smoke to Tobin and Soot."],
	"Iron":["The iron seam","Hold E by the vein at the restored forge."],
	"Gift":["Tobin's gift","Press E beside the fire."],
	"Wren":["Wren's trail","Press E at the trail sign and look for tracks."],
	"Whisperwood":["Whisperwood","Practice beyond the waystone."],
	"Old-Stump":["The Old Stump","Start near the shrine for a practice encounter."]
}

static func prepare(id: String) -> String:
	if not CASES.has(id):
		return ""
	var template := "res://practice/"+id+".json"
	if not FileAccess.file_exists(template):
		return ""
	var raw := FileAccess.get_file_as_string(template)
	var seed = JSON.parse_string(raw)
	if not seed is Dictionary or seed.get("world")!="hazelett" or not seed.has("missions"):
		return ""
	var folder := "user://practice/"+id+"-"+Crypto.new().generate_random_bytes(10).hex_encode()
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		return ""
	var path := folder.path_join("world.json")
	var f := FileAccess.open(path,FileAccess.WRITE)
	if not f:
		return ""
	f.store_string(raw)
	f.close()
	return folder if FileAccess.get_file_as_string(path)==raw else ""
