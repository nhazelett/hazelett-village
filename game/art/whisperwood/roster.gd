extends RefCounted
## Visuals for host-spawned practice enemies only. The host owns all combat.
## Names travel in the existing temporary ID, including for late joiners.
const NAMES := [
	"Oakshield", "Briarback", "Bellcap", "Shivercone", "Rattlewing",
	"Burrtail", "Lanternjaw", "Splitleaf", "Miretoad", "Cinderkit",
	"Russet", "Rookmask", "Knothop",
]
# Locomotion, visual gesture, approximate contact fraction in the gesture.
# These do not add special attacks or modify the Thornling's damage timings.
const MOTION := {
	"Oakshield": ["Walk","Snap",0.52],
	"Briarback": ["Trot","Bristle",0.48],
	"Bellcap": ["Hop","Chorus",0.52],
	"Shivercone": ["Walk","Roll",0.50],
	"Rattlewing": ["Idle","Swoop",0.52],
	"Burrtail": ["Scamper","Scatter",0.5],
	"Lanternjaw": ["Creep","Snap",0.5],
	"Splitleaf": ["Idle","Ambush",0.55],
	"Miretoad": ["Hop","Spit",0.37],
	"Cinderkit": ["Bound","Sneeze",0.37],
	"Russet": ["Idle","Alarm",0.2],
	"Rookmask": ["Trot","Idle",0.66],
	"Knothop": ["Hop","Hop",0.52],
}

static func identify(id: String) -> String:
	if not id.begins_with("test-ww-"):
		return ""
	var key := id.get_slice("-",2)
	return key if key in NAMES else ""

static func path(key: String) -> String:
	return "res://art/whisperwood/%s.glb" % key if key in NAMES else ""

static func flight_offset(chest_y: float) -> float:
	# Approved low hover, fading out on the dive.
	return -smoothstep(.85,1.16,chest_y)*(.188+maxf(0.,chest_y-1.26)*.61)
