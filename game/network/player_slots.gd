extends RefCounted

# The Windows launcher reads the same palette. One entry makes one playable slot.
const PALETTE: JSON = preload("res://network/player_colors.json")


static func count() -> int:
	return PALETTE.data.size()


static func contains_slot(slot: int) -> bool:
	return slot >= 1 and slot <= count()


static func color_for(slot: int) -> Color:
	return Color.html(PALETTE.data[slot - 1])
