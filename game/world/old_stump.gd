extends "res://world/critter_brain.gd"
## A short pursuit. Roots and aim stay planted through each tell.
## Ordinary flinches never interrupt it. Parries and the split expose the heart.
const ID := "whisperwood-stump"
const SITE := Vector2(-218,-80)
const KEY := "old_stump"
const TERRITORY := 4.5
var party := 0

static func mode(town: Dictionary,testing: bool) -> String:
	if int(town.get("chapter",0))>=8:
		return "story" if not town.get("stump_felled",false) else ""
	return "preview" if testing and town.get("stump_preview",false) else ""

func saved() -> Dictionary:
	var row := super.saved()
	row.party = party
	return row

func count_party(players: Dictionary) -> void:
	if party!=0:
		return
	var nearby := 0
	for at: Vector3 in players.values():
		if flat(at-position).length()<=14.0:
			nearby += 1
	party = clampi(nearby,1,8)

func hurt(amount: float, attacker: int, from: Vector3, heavy: bool, now: float, tokens: Tokens) -> void:
	var before := health
	# Lock the pool at first contact. A late join or departure never heals it.
	amount /= 1.0+.55*maxi(0,party-1)
	if amount>=health-.001:
		super.hurt(health,attacker,from,heavy,now,tokens)
		return
	health -= amount
	revision += 1
	if before>profile.health*.5 and health<=profile.health*.5:
		_next_attack = 1
		_cancel_attack("interrupted")
		super.stagger(3.1,now,tokens)
	elif now>=stagger_until:
		last_hit = now

func stagger(seconds: float,now: float,tokens: Tokens) -> void:
	# Only the host-confirmed parry path can stagger this boss.
	super.stagger(clampf(seconds,1.5,2.0),now,tokens)

func _step(at: Vector3, stride: Vector3, advance: Callable) -> Vector3:
	var next: Vector3 = advance.call(at,stride)
	return next if flat(next-home).length()<=TERRITORY else at

func _settle(delta: float, now: float, tokens: Tokens, advance: Callable) -> void:
	if target!=0:
		suspend(tokens,now)
	var back := flat(home-position)
	if back.length()<.1:
		enter("idle",now)
		return
	enter("return",now)
	_travel(delta,back,minf(profile.walk,back.length()/maxf(delta,.001)),advance)

func tick(delta: float, now: float, players: Dictionary, tokens: Tokens, advance: Callable, hit: Callable) -> void:
	if health<=0 or now<stagger_until:
		return
	if target!=0 and not players.has(target):
		_lose_target(tokens,now)
	if state=="attack":
		_foe_strike(delta,now,players,tokens,advance,hit)
		return
	if state=="recover" and now<until:
		# A short recoil after the red hit. The warned circle never slides.
		if attack_id=="stump_quake" and now>phase_since+.16 and target in players:
			var back := Vector3.FORWARD.rotated(Vector3.UP,yaw)
			if flat(players[target]-position).length()<3.5:
				position = _step(position,back*1.65*minf(delta,now-phase_since-.16),advance)
		return
	if not attack.is_empty():
		_cancel_attack("")
	# A runner just outside the clearing cannot pull focus from a player inside.
	var eligible := {}
	for peer: int in players:
		if flat(players[peer]-home).length()<=TERRITORY+3.0:
			eligible[peer] = players[peer]
	var nearest_peer := nearest(position,eligible,profile.notice)
	if nearest_peer==0:
		_settle(delta,now,tokens,advance)
		return
	target = nearest_peer
	var toward: Vector3 = players[target]-position
	yaw = atan2(toward.x,toward.z)
	# The second half alternates sweep and quake instead of two sweeps per quake.
	if health<=profile.health*.5:
		_next_attack = 0 if _next_attack%3==0 else 2
	_foe_chase(delta,now,toward,tokens,_step.bind(advance))
