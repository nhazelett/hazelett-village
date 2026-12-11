extends RefCounted
## Local intent only. Every request still goes through the ordinary host checks.
var locked := ""
var next_try := 0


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
		next_try = now
	else:
		return false
	if now < next_try:
		return false
	next_try = now + 100
	return true
