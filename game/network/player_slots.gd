extends RefCounted

# The Windows launcher reads the same palette. One entry makes one playable slot.
const PALETTE: JSON = preload("res://network/player_colors.json")


static func count() -> int:
	return PALETTE.data.size()


static func contains_slot(slot: int) -> bool:
	return slot >= 1 and slot <= count()


static func color_for(slot: int) -> Color:
	return Color.html(PALETTE.data[slot - 1])

static func color_index(color: String) -> int:
	return PALETTE.data.find("#"+color.trim_prefix("#").to_lower())+1

static func available_color(preferred: int,occupied: Array) -> int:
	for offset in count():
		var candidate := 1+posmod(preferred-1+offset,count())
		if not occupied.has(candidate):
			return candidate
	return 0
