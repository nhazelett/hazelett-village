extends RefCounted
## Extra character acting, sampled in actor space before the hands solve.
## Coefficients in radians. No history, random numbers or second song clock.
## A new profile can use the same phrasing with its own weight and timing.
const PROFILES := {
	&"clem": {
		"lean": .038, "sway": .062, "nod": .114, "lag": .13,
		"glance": .155, "tilt": .108, "pickup": .120,
	}
}


static func apply(turns: Dictionary, actor, t: float) -> void:
	var mix := clampf(actor.movement_amount, 0.0, 1.0)
	if mix <= 0.0 or actor.movement_blocked or actor.dancing or actor._gesture != &"":
		return
	if actor.face and actor.face._talk_left > 0.0:
		return
	var profile: Dictionary = PROFILES.get(actor.movement_profile, {})
	if profile.is_empty():
		return
	var energy := 1.0
	var focus := 0.0
	match actor.movement_mood:
		&"quiet":
			energy = .42
		&"bright":
			energy = 1.24
		&"focused":
			energy = .60
			focus = 1.0
	if actor.fiddle_expression and not is_nan(actor.beat_time):
		var beat: float = actor.beat_time * actor.bpm / 60.0
		_phrase(turns, profile, actor, beat, energy, focus, mix * actor.movement_fade)
	elif actor._base in [&"Idle", &"Walk", &"Sit"]:
		# Keep the authored stride and feet. A little counter-turn and delayed
		# head tilt at the step carry the same character between performances.
		var walking: bool = actor._base == &"Walk"
		var cycle := t * TAU / 6.6
		if walking and actor.animation.current_animation_length > 0.0:
			cycle = TAU * actor.animation.current_animation_position / actor.animation.current_animation_length
		var sway: float = profile.sway * sin(cycle) * energy * mix
		turns[&"Chest"] += Vector3(profile.lean * mix, sway * .46, sway * .36)
		turns[&"Head"] += Vector3(.06 * focus * mix, -.32 * sway,
				profile.tilt * mix * (.33 + .26 * energy * cos(cycle - TAU * profile.lag)))


static func _phrase(turns: Dictionary, p: Dictionary, actor, beat: float, energy: float, focus: float, mix: float) -> void:
	# At rest she looks up toward her partner. Before the lift she draws
	# in a breath and drops her gaze. The instrument follows the chin.
	var lift: float = actor.movement_lift
	var pickup: float = actor.movement_prepare
	var listen := (1.0 - lift) * (1.0 - pickup) * (1.0 - focus)
	var phrase := fposmod(beat + 1.5, 8.0)
	var look := smoothstep(0.0, 1.3, phrase) * (1.0 - smoothstep(4.8, 7.6, phrase))
	var weight := mix * energy * smoothstep(.0, .72, actor.groove)
	var rock := sin(beat * PI - .38)
	# Unequal accents. The head settles after the chest on the downbeat,
	# then recovers more slowly than it dipped.
	var delayed: float = (beat - p.lag) * TAU
	var nod := pow(.5 + .5 * cos(delayed), 2.0) * (.70 + .30 * cos(delayed * .5))
	var pulse := (.5 + .5 * cos(beat * TAU)) * (.74 + .26 * cos(beat * PI))
	var sway: float = p.sway * weight * (.66 * rock + .34 * sin(beat * TAU / 8.0))
	# Trade some stock bounce for the answer, avoiding two simultaneous nods.
	for bone: StringName in [&"Spine", &"Chest", &"UpperChest", &"Neck", &"Head"]:
		var soften := lerpf(.26, .58, 1.0 - lift) + .24 * (1.0 - energy)
		turns[bone] *= 1.0 - mix * soften
	turns[&"Spine"] += Vector3(p.lean * (weight * pulse - mix * pickup), 0, -.48 * sway)
	turns[&"Chest"] += Vector3(p.lean * (.58 * weight * pulse - .45 * mix * listen),
			.036 * mix * listen * look, -.52 * sway)
	turns[&"Neck"] += Vector3(0, p.glance * mix * listen * (.46 + .54 * look),
			.44 * sway)
	turns[&"Head"] += Vector3(
			p.nod * weight * nod + mix * (p.pickup * pickup - .115 * listen + .053 * focus),
			-.055 * mix * pickup, p.tilt * mix * (listen * (.54 + look) - .34 * pickup))
