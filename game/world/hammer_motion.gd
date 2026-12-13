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
	[.23,-32,-25,11,16,-7,-5, -4,119,42, -63,45,10,36],
	[.51,-52,-69,16,24,-13,-10, -6,117,43,-131,23,0,38],
	[.65,-39,-82,19,27,-11,-8, -5,111,45,-148,16,0,37],
	[.80,-4,-55,23,26,-4,2, -7,102,51,-115,8,0,32],
	[.93,23,-11,21,22,4,11, -4,96,60,-41,0,0,23],
	[1,33,13,20,19,8,15, -2,94,65,0,-4,0,19],
	[1.10,45,53,22,18,12,16, 4,92,60,63,-6,0,21],
	[1.22,51,80,21,20,15,14, 6,95,50,114,-3,0,25],
	[1.34,49,88,18,23,15,12, 6,101,45,133,5,0,29],
	[1.50,34,73,14,22,11,8, 5,108,43,121,18,4,32],
	[1.77,2,18,9,13,3,1, 3,116,43,37,37,9,34],
]
const HIGH := [
	READY,
	[.22,-19,-23,8,16,-6,-5, -10,115,42,-48,43,36,36],
	[.46,-23,-30,-8,11,-9,-10, -14,152,42,-21,86,78,37],
	[.68,-13,-23,-15,7,-6,-10, -6,182,29,-5,136,90,35],
	[.78,0,-14,-8,13,-1,-3, -2,182,32,0,141,90,30],
	[.88,7,-3,13,19,3,6, 0,155,49,0,104,90,23],
	[.96,9,3,31,23,4,12, 0,113,64,0,34,90,19],
	[1,12,6,39,26,4,16, 0,87,68,0,-4,90,17],
	[1.10,14,11,49,34,6,19, 1,62,66,0,-24,90,17],
	[1.21,13,13,53,36,7,19, 2,57,65,1,-26,90,17],
	[1.36,8,9,45,31,5,14, 1,69,63,0,-20,90,19],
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
	[1.14,12,10,57,40,7,21, 0,56,61,0,-24,90,16],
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
	[1.14,33,29,-4,8,9,13, 2,144,55,26,54,90,25],
	[1.31,36,45,-13,6,10,9, 2,166,42,44,102,80,31],
	[1.56,14,22,-5,11,5,1, 0,147,42,32,79,54,33],
]
# Meet the near cheek on the ascent, then cross the centre line.
# The separate parry counter meets a charging target farther forward.
const COMBO_RISE := [
	RISE[0], RISE[1], RISE[2], RISE[3],
	[.91,7,-16,28,29,0,9, -4,78,51,-39,-25,90,23],
	[1,13,-4,23,24.73,2.16,11.52, -1.91,85.1,52.85,-28.7,-21.94,90,20],
	[1.05,20,7,15,19,4,13, 0,99,54,-15,-9,90,19],
	RISE[6], RISE[7], RISE[8],
]
# Carry the high finish of the uppercut into a compact knee load.
# The final descent and grounded recovery share the slam's rim lock.
const HOP := [
	READY,
	[.17,14,24,6,14,5,4, 2,151,41,25,95,84,32],
	[.28,1,11,12,24,2,1, 2,147,42,14,104,88,34],
	[.42,-6,-4,0,8,-2,-3, -2,168,33,4,122,90,36],
	[.63,-9,-17,-14,6,-4,-6, -3,186,26,0,146,90,34],
	[.75,1,-12,-10,9,0,-2, -1,183,30,0,144,90,30],
	[.85,8,-3,10,16,3,7, 0,152,46,0,102,90,23],
	[.93,10,3,31,24,4,13, 0,115,62,0,41,90,18],
	[.966,10,5,41,30,5,16, 0,88,67,0,5,90,17],
	SLAM[8], SLAM[9], SLAM[10], SLAM[11], SLAM[12],
]
const BRACE := [1,-10,-5,11,17,1,4, 1,133,45,-87,15,12,46]

var _rows: Array
var _prior := {}
var _back := false
var _held := false
var _hop := false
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
	_hop = kind == "hammer_hop"
	_leap = kind == "hammer_leap"
	_charge = kind == "hammer_charge"
	match kind:
		"hammer_overhead": _rows = HIGH
		"hammer_slam", "hammer_leap": _rows = SLAM
		"hammer_uppercut": _rows = RISE
		"hammer_rise": _rows = COMBO_RISE
		"hammer_hop": _rows = HOP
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
	# Feed the sweep finish into the reverse load. Blending back through
	# the ready pose would pull the head in and start a second wind-up.
	var reverse := _back and float(_prior.get("yaw",0.0)) > 65.0
	var carry := smoothstep(0.0, 1.0 if _held else (.28 if _hop else .51), phase)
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
			value = lerpf(-value,value,smoothstep(1.66,2.0,phase))
		if reverse and phase < .51:
			var loaded_value: float = _rows[2][k]
			if key in ["hip","turn","x","cx","yaw"]:
				loaded_value *= -1.0
			# Leave the raised head out to the side, then roll it into
			# the new backswing without travelling through the centre.
			p[key] = lerpf(_prior[key],loaded_value,smoothstep(0.0,.51,phase))
		else:
			p[key] = lerpf(_prior.get(key,value),value,carry)
	var settle := smoothstep(1.50,2.0,phase)
	p.left = lerpf(_prior.get("left",0.0),1.0,smoothstep(.25,.79,phase)) * (1.0-settle)
	p.right = lerpf(_prior.get("right",0.0),1.0,smoothstep(.0,.32,phase)) * (1.0-smoothstep(1.22,1.61,phase))
	if _rows == SWEEP:
		# Keep the support leg wide until the head has run out of arc.
		p.right = lerpf(_prior.get("right",0.0),1.0,smoothstep(.0,.32,phase)) * (1.0-smoothstep(1.44,1.81,phase))
	if _held:
		p.left = carry
		p.right = carry
	p.floor_lock = smoothstep(.966,1.0,phase)*(1.0-smoothstep(1.33,1.54,phase)) if _rows == SLAM or _hop else 0.0
	p.flight = 0.0
	if _hop:
		# A 0.36 s arc at normal gravity. The boots set just before impact.
		var t_air := clampf((phase-.31)*contact,0.0,.36)
		p.flight = 4.905*t_air*(.36-t_air)
	elif _leap or _charge:
		var airborne := clampf((phase-.25)/.70,0.,1.)
		p.flight = sin(PI*airborne) * (0.30 if _leap else 0.06)
	return p
