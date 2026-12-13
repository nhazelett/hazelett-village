extends RefCounted
## The front of each stream reaches the meadow before its tail. Each point
## is a small group, with individual wingbeats and wandering in the shader.
const Ground = preload("res://world/ground.gd")
const DURATION := 58.0
const FIRST := 27.0
const LAST := 43.0
const STREAMS := 6
const GROUPS := 40
const COUNT := STREAMS * GROUPS
const HOUR := 350.0


static func valid_time(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= FIRST and value < LAST


static func place(i: int, t: float) -> Vector3:
	var lane := i % STREAMS
	var u := floorf(float(i) / STREAMS) / float(GROUPS - 1)
	var phase := lane * TAU / STREAMS
	var arrival := 19.0 + 20.0 * u + 1.7 * sin(phase * 2.0)
	var left := arrival - t
	# Decelerate onto a curved path around the bonfire, never through it.
	var travel := left + sqrt(left * left + 5.0)
	var curl := smoothstep(-6.0, 8.0, -left)
	var radius := 8.6 + 2.1 * sin(phase * 2.0 + u * 5.0) + travel
	var bearing := phase + 0.18 * sin(travel * 0.13 + phase)
	bearing += 0.14 * (t - arrival) * curl + 0.36 * sin(t * 0.21 + u * 7.0)
	# Two plumes unwind from the meadow, the first insects banking out
	# over the treetops while the last are still skimming the flowers.
	var age := t - 37.0 - u * 8.0 - 1.1 * cos(phase)
	var rise := smoothstep(0.0, 12.8, age)
	var gather := smoothstep(-2.5, 5.0, age)
	var scatter := smoothstep(6.0, 14.0, age)
	var spiral := (lane % 2) * PI + 0.48 * age + 0.31 * t + 0.22 * sin(phase + u * TAU)
	var bend := Vector2.from_angle(bearing) * radius
	var plume := Vector2.from_angle(spiral) * (3.2 + 1.4 * sin(phase + u * 4.0) + 3.0 * rise)
	var p := bend.lerp(plume, gather)
	p += Vector2.from_angle(phase + u * 2.3) * 18.0 * scatter
	var height := 2.35 + 0.7 * sin(phase * 3.0 + t * 0.5 - u * 9.0)
	height += 1.05 * sin(phase + 4.6 * u + 0.22 * t) * curl
	height += 0.35 * sin(i * 93.7 + t * 0.5) + 1.65 * gather + rise * (15.0 + 3.7 * sin(i * 1.7))
	var floor_y := Ground.height_at(p.x, p.y) if p.length_squared() > 4.0 else 0.0
	return Vector3(p.x, floor_y + maxf(1.2, height), p.y)


static func pulse(t: float) -> float:
	return smoothstep(30.0, 37.0, t) * (1.0 - smoothstep(40.0, 49.0, t))
