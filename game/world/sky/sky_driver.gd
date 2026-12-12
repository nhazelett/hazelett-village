extends Node
## Drives the Hazelett sky shader and the world light through dusk, day and night.
## Pure look() math is static so tests can check it without a scene.

const CYCLE := 600.0 # 5 min day + 5 min night, matching VillageMorning.night()
const TWILIGHT := 30.0 # seconds of blend each side of sunset and sunrise
const Dressing = preload("res://world/sky/sky_dressing.gd")
const SUNRISE := Vector3(0.48,0.0,0.88)
const NIGHT_SPIN := 0.9 # radians the stars turn across one night
# Brightness raised ~10-30% after Nick's v0.6.3 playtest ("a bit too dark").
const PRESETS := {
	"dusk": {"light": Color(.98,.80,.72), "energy": .64, "ambient": Color(.76,.75,.85), "ambient_energy": .68, "fog": Color(.42,.43,.55), "haze": Color(.58,.50,.62), "cloud": Color(1.0,.80,.76), "glow": .18, "fog_end": 325.0},
	"day": {"light": Color("#ffe5bb"), "energy": .95, "ambient": Color(.80,.80,.86), "ambient_energy": .90, "fog": Color("#9fb3c8"), "haze": Color(.70,.81,.92), "cloud": Color(1,1,1), "glow": .12, "fog_end": 475.0},
	"night": {"light": Color("#a9b3e0"), "energy": .32, "ambient": Color("#8792b6"), "ambient_energy": .56, "fog": Color("#2f3352"), "haze": Color(.16,.15,.33), "cloud": Color(.46,.45,.74), "glow": .30, "fog_end": 350.0},
}

var env: Environment
var sun: DirectionalLight3D
var material: ShaderMaterial
var current := {}
var clear_fog_begin := 38.0
var open_contrast := 1.0
var open_sky_fog := 0.0

static func arc(t: float, rise: Vector3, height: float) -> Vector3:
	# t 0 = rising, 0.5 = highest, 1 = setting on the far side.
	var side := rise.cross(Vector3.UP).normalized()
	var lift := (Vector3.UP*height + side*sqrt(maxf(0,1-height*height))).normalized()
	return (rise*cos(PI*t) + lift*sin(PI*t)).normalized()

static func dusk_look() -> Dictionary:
	# The first evening's original golden-hour framing, kept exactly.
	var look := _mix({"night": 0.0, "dusk": 1.0}, Vector3(-0.48,0.03,-0.88).normalized(), arc(-.2,SUNRISE,.55), 0.0)
	look.light_dir = Basis.from_euler(Vector3(deg_to_rad(-24),deg_to_rad(-128),0)).z
	look.spin = 0.0
	return look

static func night_look(clock: float) -> Dictionary:
	# First evening after the lanterns: a fixed, flattering moon over the camp.
	var look := _mix({"night": 1.0, "dusk": 0.0}, arc(1.3,SUNRISE,.8), arc(.3,SUNRISE,.55), 1.0)
	look.spin = fmod(clock*.002,TAU)
	return look

static func look(seconds: float) -> Dictionary:
	## Continuous day/night cycle. seconds = time since the Mayor's morning (town.start).
	## Day is the first half (sunrise at 0), night the second, like VillageMorning.night().
	var c := fposmod(seconds,CYCLE)
	var half := CYCLE*.5
	var night := 0.0
	var dusk := 0.0
	var sun_t := 0.0
	var moon_t := 0.0
	if c < half:
		dusk = maxf(1.0 - smoothstep(0,TWILIGHT*1.5,c), smoothstep(half-TWILIGHT*2,half,c))
		sun_t = c/half
		moon_t = 1.0 + c/half
	else:
		night = smoothstep(half,half+TWILIGHT,c) * (1.0 - smoothstep(CYCLE-TWILIGHT,CYCLE,c))
		dusk = maxf(1.0 - smoothstep(half,half+TWILIGHT*1.5,c), smoothstep(CYCLE-TWILIGHT*1.5,CYCLE,c))
		sun_t = 1.0 + (c-half)/half
		moon_t = (c-half)/half
	var out := _mix({"night": night, "dusk": dusk}, arc(sun_t,SUNRISE,.8), arc(moon_t,SUNRISE,.55), night)
	out.spin = (clampf((c-half)/half,0,1) if c >= half else 0.0)*NIGHT_SPIN
	return out

static func _mix(base: Dictionary, sun: Vector3, moon: Vector3, night: float) -> Dictionary:
	var dusk := float(base.dusk)
	var a: Dictionary = PRESETS.day
	var b: Dictionary = PRESETS.dusk
	var n: Dictionary = PRESETS.night
	var out := base.duplicate()
	out.sun_dir = sun
	out.moon_dir = moon
	# The one directional light follows the sun by day and the moon by night.
	out.light_dir = sun.slerp(moon,night) if sun.dot(moon) > -.99 else (moon if night > .5 else sun)
	if out.light_dir.y < .3:
		out.light_dir = Vector3(out.light_dir.x,0,out.light_dir.z).normalized()*.954 + Vector3.UP*.3
	for key in ["light","ambient","fog","haze","cloud"]:
		out[key] = (a[key] as Color).lerp(b[key],dusk).lerp(n[key],night)
	for key in ["energy","ambient_energy","glow","fog_end"]:
		out[key] = lerpf(lerpf(a[key],b[key],dusk),n[key],night)
	return out

func setup(environment: Environment, light: DirectionalLight3D) -> void:
	env = environment
	sun = light
	if env and env.sky:
		material = env.sky.sky_material as ShaderMaterial
		env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	if env:
		env.background_energy_multiplier = 1.0
		clear_fog_begin = env.fog_depth_begin
		open_contrast = env.adjustment_contrast
		open_sky_fog = env.fog_sky_affect

func apply(target: Dictionary, delta: float, clock: float) -> void:
	## Ease toward target so switches (dusk -> night) never pop.
	var k := 1.0 if current.is_empty() or delta < 0 else clampf(delta*.6,0,1)
	# A ten-metre transition already eases spatially. The long weather fade
	# would otherwise continue for several seconds beyond the forest edge.
	var canopy := float(target.get("canopy",0.0))
	if canopy > 0.0 or current.get("canopy",0.0) > 0.0:
		k = 1.0 if delta < 0.0 else 1.0-exp(-12.0*delta)
	if current.is_empty():
		current = target.duplicate()
	current.canopy = canopy
	for key in target:
		var v = target[key]
		if v is float:
			current[key] = lerpf(current.get(key,v),v,k)
		elif v is Color:
			current[key] = (current.get(key,v) as Color).lerp(v,k)
		elif v is Vector3:
			var from: Vector3 = current.get(key,v)
			current[key] = from.slerp(v,k) if from.dot(v) > -.99 else v
	if material:
		for key in ["night","dusk","sun_dir","moon_dir","spin"]:
			if current.has(key):
				material.set_shader_parameter(key,current[key])
		material.set_shader_parameter("clock",clock)
	if sun:
		var d: Vector3 = current.light_dir
		sun.global_basis = Basis.looking_at(-d,Vector3.UP if absf(d.y) < .99 else Vector3.FORWARD)
		sun.light_color = current.light
		sun.light_energy = current.energy
	if Dressing.mountains:
		Dressing.mountains.set_shader_parameter("haze",current.haze)
		Dressing.mountains.set_shader_parameter("valley_fog",current.fog)
		Dressing.mountains.set_shader_parameter("glow",.14 + float(current.night)*.1)
		Dressing.clouds.set_shader_parameter("haze",current.haze)
		Dressing.clouds.set_shader_parameter("tint",current.cloud)
		Dressing.clouds.set_shader_parameter("glow",current.glow)
	if env:
		env.ambient_light_color = current.ambient
		env.ambient_light_energy = current.ambient_energy
		env.fog_light_color = current.fog
		env.fog_depth_begin = current.get("fog_begin",clear_fog_begin)
		env.fog_depth_end = current.fog_end
		env.fog_sky_affect = lerpf(open_sky_fog,.76,canopy)
		# Preserve detail under overlapping branches instead of crushing the blacks.
		env.adjustment_contrast = lerpf(open_contrast,1.0,canopy)
