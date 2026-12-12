extends RefCounted
## Local intent only. Every request still goes through the ordinary host checks.
var locked := ""
var next_try := 0
var swings := 0 # accepted swings since this lock began


func swing_due(target: String, pressed: bool, interrupted: bool, now: int) -> bool:
	if not locked.is_empty():
		# Nick 2026-12-11: one click or E keeps swinging until the tree or rock
		# is gone. Extra clicks just keep going; only moving, jumping or losing
		# the target stops it.
		if interrupted or target != locked:
			locked = ""
			return false
	elif pressed and not interrupted and not target.is_empty():
		locked = target
		swings = 0
		next_try = now
	else:
		return false
	if now < next_try:
		return false
	next_try = now + 100
	return true


## The host accepted a swing for the current lock.
func accepted() -> void:
	swings += 1


## The host refused a swing. Returns true when the lock should end: only a
## first swing refused outright. Later refusals are the swing cooldown or
## stamina refilling, so a one-click chop keeps going (Nick 2026-12-11).
func refused() -> bool:
	return swings == 0
