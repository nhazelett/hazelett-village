extends RefCounted
## Authored in the +Z-facing bind rig. Phase 1 is the actual hit beat, 2
## the end of recovery. The two halves can have different durations.
##                        pelvis  chest  bow  sit  side drive   hand centre     orbit         span
const CHANNELS := ["hip","turn","bend","drop","x","z","cx","cy","cz","yaw","pitch","roll","gap"]
# Distances below are centimetres. Yaw and pitch stay unwrapped through
# vertical so that the head never reverses direction above the shoulders.
const READY := [0, -9,-12, 8, 9,0,0, -4,117,40, -36,54,18,34]
const SWEEP := [
	READY,
	[.23,-31,-28,11,15,-6,-4, -4,119,42, -68,45,10,36],
	[.52,-49,-72,16,21,-12,-9, -6,118,43,-134,25,0,38],
	[.69,-35,-79,18,24,-10,-7, -5,114,45,-143,18,0,37],
	[.83,-7,-48,22,25,-4,2, -7,103,51,-100,8,0,32],
	[.94,18,-13,22,23,2,9, -4,97,60,-38,0,0,23],
	[1,26,8,20,20,6,12, -2,94,64,0,-4,0,19],
	[1.13,38,51,18,18,10,11, 4,94,57,69,-5,0,22],
	[1.29,42,75,15,17,12,8, 6,102,45,112,4,0,28],
	[1.48,32,62,13,16,10,5, 5,110,43,101,16,4,32],
	[1.73,5,19,9,12,3,1, 3,116,43,32,36,9,34],
]
const HIGH := [
	READY,
	[.22,-19,-23,8,16,-6,-5, -10,115,42,-48,43,36,36],
	[.46,-23,-30,-8,11,-9,-10, -14,152,42,-21,86,78,37],
	[.68,-13,-23,-15,7,-6,-10, -6,182,29,-5,136,90,35],
	[.78,0,-14,-8,13,-1,-3, -2,182,32,0,141,90,30],
	[.88,7,-3,13,19,3,6, 0,155,49,0,104,90,23],
	[.96,9,3,31,23,4,12, 0,113,64,0,34,90,19],
	[1,9,5,39,27,4,15, 0,86,68,0,-4,90,17],
	[1.11,8,6,44,30,5,16, 0,72,66,0,-18,90,17],
	[1.32,6,4,39,28,4,13, 0,77,62,0,-14,90,19],
	[1.62,-4,-6,21,19,0,5, -4,102,52,-9,12,67,27],
]
const SLAM := [
	READY,
	[.18,-18,-22,17,19,-5,-5, -8,102,43,-54,29,26,36],
	[.39,-21,-31,-2,14,-9,-9, -14,145,42,-33,75,67,40],
	[.59,-18,-26,-16,8,-6,-11, -6,181,28,-8,125,87,38],
	[.74,-9,-19,-21,6,-4,-10, -3,191,23,0,153,90,34],
	[.82,1,-12,-14,12,0,-3, 0,187,28,0,153,90,29],
	[.91,8,-3,14,23,3,8, 0,149,48,0,105,90,21],
	[.967,10,3,41,31,5,15, 0,92,65,0,28,90,17],
	[1,10,6,51,36,6,18, 0,56,65,0,-24,90,16],
	[1.14,9,7,54,37,6,18, 0,56,64,0,-24,90,16],
	[1.33,7,6,48,34,5,16, 0,57,63,0,-24,90,17],
	[1.54,2,1,37,30,3,11, -2,76,56,-4,-16,82,22],
	[1.78,-6,-10,17,17,0,4, -6,108,46,-17,19,58,31],
]
const RISE := [
	READY,
	[.28,-24,-28,20,22,-7,-3, -8,100,44,-52,21,55,33],
	[.57,-30,-46,31,32,-10,-6, -8,77,45,-59,-20,84,29],
	[.72,-17,-38,34,34,-6,0, -6,71,48,-52,-25,90,26],
	[.9,9,-10,26,27,1,10, -3,83,59,-21,-20,90,21],
	[1,19,6,16,20,4,13, 0,99,62,0,-7,90,19],
	[1.16,26,23,-4,9,7,11, 2,140,55,24,49,90,25],
	[1.33,27,32,-10,7,8,6, 2,160,42,39,88,80,31],
	[1.56,14,22,-5,11,5,1, 0,147,42,32,79,54,33],
]
const BRACE := [1,-10,-5,11,17,1,4, 1,133,45,-87,15,12,46]

var _rows: Array
var _prior := {}
var _back := false
var _held := false
var _leap := false
var _charge := false
var contact: float
var length: float


func begin(kind: String, duration: float, hit: float, previous: Dictionary) -> void:
	_prior = previous
	length = duration
	contact = hit
	_back = kind == "hammer_backhand"
	_held = kind == "hammer_brace"
	_leap = kind == "hammer_leap"
	_charge = kind == "hammer_charge"
	match kind:
		"hammer_overhead": _rows = HIGH
		"hammer_slam", "hammer_leap": _rows = SLAM
		"hammer_uppercut": _rows = RISE
		"hammer_brace": _rows = [READY, BRACE]
		_: _rows = SWEEP


# Bounded cubic slopes keep the arc moving through intermediate samples.
# At a reversal the tangent goes to zero instead of overshooting the stop.
static func _slope(a: Array, b: Array, c: Array, k: int) -> float:
	var left := float(b[k] - a[k]) / float(b[0] - a[0])
	var right := float(c[k] - b[k]) / float(c[0] - b[0])
	return 2.0 * left * right / (left + right) if left * right > 0 else 0.0


func sample(t: float) -> Dictionary:
	var phase := minf(t / contact, 1.0)
	if not _held and t > contact:
		phase += clampf((t - contact) / (length - contact), 0.0, 1.0)
	var i := 0
	while i + 1 < _rows.size() and phase > float(_rows[i + 1][0]):
		i += 1
	var a: Array = _rows[i]
	var b: Array = _rows[i+1] if i+1 < _rows.size() else [2] + READY.slice(1)
	var width := float(b[0] - a[0])
	var f := (phase - float(a[0])) / width
	var w := f * f * (3.0 - 2.0 * f)
	var carry := smoothstep(0.0, 1.0 if _held else 0.53, phase)
	var p := {"phase":phase}
	for j in CHANNELS.size():
		var k := j + 1
		var key: String = CHANNELS[j]
		var s0 := _slope(_rows[i-1],a,b,k) if i else 0.0
		var s1 := 0.0
		if i+2 <= _rows.size() and not _held:
			var c: Array = _rows[i+2] if i+2 < _rows.size() else [2] + READY.slice(1)
			s1 = _slope(a,b,c,k)
		var value := lerpf(a[k],b[k],w) + width*f*(1.0-f)*((1.0-f)*s0-f*s1)
		if _back and key in ["hip","turn","x","cx","yaw"]:
			value *= -1.0
		p[key] = lerpf(_prior.get(key,value),value,carry)
	var settle := smoothstep(1.50,2.0,phase)
	p.left = lerpf(_prior.get("left",0.0),1.0,smoothstep(.25,.79,phase)) * (1.0-settle)
	p.right = lerpf(_prior.get("right",0.0),1.0,smoothstep(.0,.32,phase)) * (1.0-smoothstep(1.22,1.61,phase))
	if _held:
		p.left = carry
		p.right = carry
	p.floor_lock = smoothstep(.966,1.0,phase)*(1.0-smoothstep(1.33,1.54,phase)) if _rows == SLAM else 0.0
	p.flight = 0.0
	if _leap or _charge:
		var airborne := clampf((phase-.25)/.70,0.,1.)
		p.flight = sin(PI*airborne) * (0.30 if _leap else 0.06)
	return p
