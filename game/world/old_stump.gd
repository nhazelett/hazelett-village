extends "res://world/critter_brain.gd"
## A rooted encounter. Hold the committed direction through the wind-up.
## Ordinary flinches never interrupt it. Parries and the split expose the heart.
const ID := "whisperwood-stump"
const SITE := Vector2(-218,-80)
const KEY := "old_stump"
var party := 0
var last_stun := -INF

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
		super.stagger(3.1,now,tokens)
		last_stun = now
	elif now>=stagger_until:
		last_hit = now

func stagger(seconds: float,now: float,tokens: Tokens) -> void:
	if now-last_stun>=5.0:
		last_stun = now
		super.stagger(clampf(seconds,1.5,2.0),now,tokens)

func tick(delta: float, now: float, players: Dictionary, tokens: Tokens, advance: Callable, hit: Callable) -> void:
	if health<=0 or now<stagger_until:
		return
	if target!=0 and not players.has(target):
		_lose_target(tokens,now)
	if state=="attack":
		_foe_strike(delta,now,players,tokens,advance,hit)
		return
	if state=="recover" and now<until:
		return
	if not attack.is_empty():
		_cancel_attack("")
	var nearest_peer := nearest(position,players,profile.notice)
	if nearest_peer==0:
		suspend(tokens,now)
		return
	target = nearest_peer
	var toward: Vector3 = players[target]-position
	yaw = atan2(toward.x,toward.z)
	# The second half alternates sweep and quake instead of two sweeps per quake.
	if health<=profile.health*.5:
		_next_attack = 0 if _next_attack%3==0 else 2
	_foe_chase(delta,now,toward,tokens,advance)
