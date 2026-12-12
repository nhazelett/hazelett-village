extends SceneTree
## Read-only, no Save.open_world (which can migrate, repair or archive).
const Build = preload("res://world/build_rules.gd")
const Town = preload("res://world/evening/village_morning.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or not FileAccess.file_exists(args[0]):
		printerr("Supply one existing world.json after --")
		quit(2)
		return
	var before := FileAccess.get_sha256(args[0])
	var data = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not data is Dictionary or not data.get("object_changes") is Dictionary or not data.get("missions") is Dictionary or not data.missions.get("town",{}).get("claims") is Dictionary:
		printerr("Unsupported save. No changes made.")
		quit(2)
		return
	var claims: Dictionary = data.missions.town.claims
	var counts := {"claims":claims.size(),"public_deeds":0,"builds":0,"public_builds":0,"old_center":0,"skip_lots":[]}
	var occupied: Array[Rect2] = []
	for deed: Dictionary in claims.values():
		var area := Town.rect(deed.rect)
		occupied.append(area)
		counts.public_deeds += int(Town.Zones.overlaps(area))
	for edit: Dictionary in data.object_changes.values():
		var item: Dictionary = edit.get("fields",{})
		if edit.op!="add" or item.get("kind")!="building":
			continue
		if not Build.catalog.pieces.has(item.get("piece")):
			printerr("Unknown piece. Audit incomplete.")
			quit(2)
			return
		var boxes := Build.bounds(item)
		var reserved := false
		for box: AABB in boxes:
			var area := Town.Zones.footprint(box)
			occupied.append(area)
			reserved = reserved or Town.Zones.overlaps(area)
		counts.builds += 1
		counts.public_builds += int(reserved)
		counts.old_center += int(Town.intersects(boxes,Town.rect(Town.catalog.center)))
	for lot: Dictionary in Town.catalog.lots:
		for area in occupied:
			if area.intersects(Town.rect(lot.rect).grow(.2)):
				counts.skip_lots.append(lot.id)
				break
	if before.is_empty() or FileAccess.get_sha256(args[0])!=before:
		printerr("The input changed during the audit. Repeat on a stable file.")
		quit(1)
		return
	print("Unchanged input. ",JSON.stringify(counts))
	quit()
