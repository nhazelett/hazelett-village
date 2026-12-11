extends RefCounted

const Data = preload("res://world/critter_data.gd")
const Tokens = preload("res://world/critter_tokens.gd")
static var B: Dictionary = Data.rules.behavior

var id: String
var species: String
var zone: String
var profile: Dictionary
var home: Vector3
var position: Vector3
var yaw := 0.0
var health: float
var state := "idle"
var target := 0
var direction := Vector3.ZERO
var goal: Vector3
var since := 0.0
var until := 0.0
var next_tick := 0.0
var last_tick := 0.0
var last_hit := -INF
var stagger_until := 0.0
var strike_at := INF
var respawn_at := -1.0
var action := ""
var action_serial := 0
var revision := 0
var _random := RandomNumberGenerator.new()


func _init(key: String, animal: String, zone_id: String, at: Vector3) -> void:
	id = key
	species = animal
	zone = zone_id
	profile = Data.rules.species[animal]
	health = profile.health
	position = at
	home = at
	goal = at
	_random.seed = hash(key)
	yaw = _random.randf_range(-PI,PI)
	until = _range(B.idle_seconds)

func _range(bounds: Array) -> float:
	return _random.randf_range(bounds[0],bounds[1])

func enter(next: String, now: float, duration := 0.0) -> void:
	if state != next:
		state = next
		since = now
		revision += 1
	until = now+duration

func one_shot(clip: String) -> void:
	action = clip
	action_serial += 1
	revision += 1

func hurt(amount: float, attacker: int, from: Vector3, heavy: bool, now: float, tokens: Tokens) -> void:
	health = maxf(0.0,health-amount)
	last_hit = now
	if health <= 0:
		tokens.release(target,id)
		target = 0
		enter("dead",now)
		one_shot("Die")
		return
	one_shot("Hit")
	stagger_until = now+float(B.heavy_stagger_seconds if heavy else B.light_stagger_seconds)
	if profile.temper == "skittish":
		direction = flat(position-from).normalized()
		if direction.is_zero_approx():
			direction = Vector3.FORWARD.rotated(Vector3.UP,yaw)
		enter("flee",now,B.flee_seconds)
		return
	if state == "attack" and not heavy:
		return
	tokens.release(target,id)
	target = attacker
	enter("chase",now)

static func flat(vector: Vector3) -> Vector3:
	return Vector3(vector.x,0,vector.z)

static func nearest(at: Vector3, players: Dictionary, radius: float) -> int:
	var result := 0
	var best := radius*radius
	for peer: int in players:
		var ds: float = at.distance_squared_to(players[peer])
		if ds <= best:
			best = ds
			result = peer
	return result

func _travel(delta: float, toward: Vector3, speed: float, advance: Callable) -> void:
	var heading := flat(toward).normalized()
	if heading.is_zero_approx():
		return
	var next: Vector3 = advance.call(position,heading*speed*delta)
	if next.is_equal_approx(position):
		return
	var moved := next-position
	yaw = lerp_angle(yaw,atan2(moved.x,moved.z),1.0-exp(-float(B.turn_speed)*delta))
	position = next

func _lose_target(tokens: Tokens, now: float) -> void:
	tokens.release(target,id)
	target = 0
	enter("idle",now,_range(B.idle_seconds))

func suspend(tokens: Tokens, now: float) -> void:
	if target != 0 or state != "idle":
		_lose_target(tokens,now)

func tick(delta: float, now: float, players: Dictionary, tokens: Tokens, advance: Callable, hit: Callable) -> void:
	if state == "dead":
		return
	if target != 0 and (not players.has(target) or flat(position-home).length() > float(B.leash)):
		_lose_target(tokens,now)
	if now < stagger_until:
		return
	var nearby := nearest(position,players,profile.notice)
	if profile.temper == "skittish" and nearby != 0 and state != "flee":
		direction = flat(position-players[nearby]).normalized()
		if direction.is_zero_approx():
			direction = Vector3.FORWARD.rotated(Vector3.UP,yaw)
		enter("flee",now,B.flee_seconds)
	elif profile.temper == "aggressive" and nearby != 0 and target == 0 and flat(position-home).length() <= float(B.leash):
		target = nearby
		enter("alert",now,B.alert_seconds)
	match state:
		"idle", "graze":
			if now >= until:
				if state == "idle" and _random.randf() < float(B.graze_chance):
					enter("graze",now,_range(B.graze_seconds))
				else:
					goal = home+Vector3.FORWARD.rotated(Vector3.UP,_random.randf_range(-PI,PI))*float(B.wander_radius)*_random.randf()
					enter("wander",now,_range(B.wander_seconds))
		"wander":
			if now >= until or flat(goal-position).length() <= float(B.arrival_distance):
				enter("idle",now,_range(B.idle_seconds))
			else:
				_travel(delta,goal-position,profile.walk,advance)
		"alert":
			if now >= until:
				enter("chase",now)
		"flee":
			if now >= until and nearby == 0:
				enter("idle",now,_range(B.idle_seconds))
			else:
				if nearby != 0:
					var away := flat(position-players[nearby]).normalized()
					if not away.is_zero_approx():
						direction = away
				_travel(delta,direction,profile.run,advance)
		"chase":
			var toward: Vector3 = players[target]-position
			if toward.length() > float(profile.reach):
				_travel(delta,toward,profile.run,advance)
			elif tokens.acquire(target,id):
				yaw = atan2(toward.x,toward.z)
				strike_at = now+float(B.windup_seconds)
				enter("attack",now,B.attack_seconds)
				one_shot("Attack")
			else:
				_travel(delta,flat(toward).normalized().rotated(Vector3.UP,PI/2)-flat(toward)*float(B.circle_offset),profile.walk,advance)
		"attack":
			if now >= strike_at:
				strike_at = INF
				if position.distance_to(players[target]) <= float(profile.reach):
					hit.call(target,profile.damage,id,profile.hit_kind)
			if now >= until:
				tokens.release(target,id)
				enter("recover",now,B.recover_seconds)
		"recover":
			if now >= until:
				enter("chase",now)

func saved() -> Dictionary:
	return {"species":species,"zone":zone,"at":Data.coords(position),"home":Data.coords(home),
		"yaw":yaw,"health":health,"respawn_at":respawn_at}
