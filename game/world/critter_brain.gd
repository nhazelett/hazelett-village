extends RefCounted

const Data = preload("res://world/critter_data.gd")
const Tokens = preload("res://world/critter_tokens.gd")
const Feel = preload("res://world/feel.gd")
static var B: Dictionary = Data.rules.behavior
static var F: Dictionary = Data.rules.foes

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
var attack_id := ""
var attack_phase := ""
var phase_since := 0.0
var phase_until := 0.0
var attack: Dictionary = {}
var report_attack: Callable
## C4b: the host's guard check (peer, brain) -> "dodged"/"parried"/"blocked"/"".
var guard: Callable
var _next_attack := 0
var _lunge_left := 0.0
var _feint_at := INF
var _next_feint := 0.0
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
		_cancel_attack("interrupted")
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
		if not attack.is_empty():
			# A light flinch leaves the live attack clock running.
			stagger_until = now
		return
	_cancel_attack("interrupted")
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
	_cancel_attack("missed")
	tokens.release(target,id)
	target = 0
	enter("idle",now,_range(B.idle_seconds))

func suspend(tokens: Tokens, now: float) -> void:
	if target != 0 or state != "idle":
		_lose_target(tokens,now)

func return_home(tokens: Tokens, now: float) -> void:
	_lose_target(tokens,now)
	stagger_until = now
	enter("return",now)

func walk_home(delta: float, now: float, waypoint: Vector3, advance: Callable) -> void:
	if flat(home-position).length() <= float(B.arrival_distance):
		restore_at_home(now)
	else:
		_travel(delta,waypoint-position,profile.walk,advance)

func restore_at_home(now: float) -> void:
	position = home
	health = float(profile.health)
	respawn_at = -1.0
	last_hit = -INF
	stagger_until = now
	_next_attack = 0
	target = 0
	_cancel_attack("")
	enter("idle",now,_range(B.idle_seconds))
	one_shot("")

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
		"chase", "circle":
			var toward: Vector3 = players[target]-position
			if profile.get("foe",false):
				_foe_chase(delta,now,toward,tokens,advance)
			elif toward.length() > float(profile.reach):
				_travel(delta,toward,profile.run,advance)
			elif tokens.acquire(target,id):
				yaw = atan2(toward.x,toward.z)
				strike_at = now+float(B.windup_seconds)
				enter("attack",now,B.attack_seconds)
				one_shot("Attack")
			else:
				_travel(delta,flat(toward).normalized().rotated(Vector3.UP,PI/2)-flat(toward)*float(B.circle_offset),profile.walk,advance)
		"attack":
			if not attack.is_empty():
				_foe_strike(delta,now,players,tokens,advance,hit)
				return
			if now >= strike_at:
				strike_at = INF
				if position.distance_to(players[target]) <= float(profile.reach):
					hit.call(target,profile.damage,id,profile.hit_kind)
			if now >= until:
				tokens.release(target,id)
				enter("recover",now,B.recover_seconds)
		"recover":
			if now >= until:
				_cancel_attack("")
				enter("chase",now)
			elif attack_phase == "recover" and profile.get("circle",false) and now-since < float(F.retreat_seconds):
				_travel(delta,position-players[target],float(F.retreat_distance)/float(F.retreat_seconds),advance)

func _foe_chase(delta: float, now: float, toward: Vector3, tokens: Tokens, advance: Callable) -> void:
	if profile.get("circle",false) and not tokens.available(target,id):
		enter("circle",now)
		_circle(delta,now,toward,advance)
		return
	enter("chase",now)
	var pattern: Array = profile.attacks
	var next: String = pattern.back() if (_next_attack+1)%int(profile.heavy_every) == 0 else pattern.front()
	var spec: Dictionary = Data.rules.attacks[next]
	var lunge := Feel.number(next,"lunge",spec.get("lunge",0.0))
	var reach := Feel.number(next,"radius",spec.get("radius",spec.get("reach",0.0)))+lunge
	if toward.length() > reach:
		_travel(delta,toward,profile.run,advance)
	elif tokens.acquire(target,id):
		_next_attack += 1
		attack = spec.duplicate()
		attack.windup = Feel.number(next,"windup",spec.windup)
		attack.recovery = Feel.number(next,"recovery",spec.recovery)
		if attack.has("radius"):
			attack.radius = Feel.number(next,"radius",spec.radius)
		attack.lunge = lunge
		_lunge_left = lunge
		attack_id = next
		yaw = atan2(toward.x,toward.z)
		enter("attack",now)
		_phase("windup",now,attack.windup)
		one_shot("Attack" if attack.parry else "AttackHeavy")

func _circle(delta: float, now: float, toward: Vector3, advance: Callable) -> void:
	var inward := flat(toward).normalized()
	if inward.is_zero_approx():
		inward = Vector3.BACK.rotated(Vector3.UP,yaw)
	var desired: float = F.circle_distance
	if now >= _next_feint and absf(flat(toward).length()-desired) < float(F.feint_depth):
		_feint_at = now
		_next_feint = now+_range(F.feint_gap)
		one_shot("Feint")
	if now-_feint_at < float(F.feint_seconds) and now >= _feint_at:
		desired -= float(F.feint_depth)*sin(PI*(now-_feint_at)/float(F.feint_seconds))
	var tangent := inward.rotated(Vector3.UP,PI/2 if hash(id)%2 == 0 else -PI/2)
	var steer := (flat(toward).length()-desired)*float(F.circle_steering)
	_travel(delta,tangent+inward*steer,profile.walk,advance)
	yaw = atan2(inward.x,inward.z)

func _phase(next: String, now: float, duration: float) -> void:
	attack_phase = next
	phase_since = now
	phase_until = now+duration
	revision += 1

func _foe_strike(delta: float, now: float, players: Dictionary, tokens: Tokens, advance: Callable, hit: Callable) -> void:
	if attack_phase == "windup" and now >= phase_until:
		_phase("active",now,attack.active)
		strike_at = now+float(attack.active)*float(attack.impact)
		return
	if attack_phase != "active":
		return
	if _lunge_left > 0.0 and is_finite(strike_at):
		var heading := Vector3.BACK.rotated(Vector3.UP,yaw)
		var nearest_forward := maxf(0.0,heading.dot(players[target]-position)-float(F.lunge_stop))
		var step := minf(minf(_lunge_left,nearest_forward),float(attack.lunge)*delta/(float(attack.active)*float(attack.impact)))
		position = advance.call(position,heading*step)
		_lunge_left -= step
	if now >= strike_at:
		strike_at = INF
		var outcomes := {}
		var candidates: Array = players.keys() if attack.has("radius") else [target]
		for peer: int in candidates:
			var toward: Vector3 = players[peer]-position
			var in_reach: bool
			if attack.has("radius"):
				in_reach = toward.length() <= float(attack.radius)
			else:
				var heading := Vector3.BACK.rotated(Vector3.UP,yaw)
				in_reach = toward.length() <= float(attack.reach) and (
					flat(toward).is_zero_approx() or flat(toward).normalized().dot(heading) >= float(F.face_arc_cosine))
			if in_reach:
				var guarded: String = str(guard.call(peer,self)) if guard.is_valid() else ""
				if not guarded.is_empty():
					outcomes[peer] = guarded
				else:
					outcomes[peer] = "hit" if hit.call(peer,attack.damage,id,attack.kind) else "dodged"
		if report_attack.is_valid():
			report_attack.call(self,outcomes,"resolved")
	if now >= phase_until:
		tokens.release(target,id)
		enter("recover",now,attack.recovery)
		_phase("recover",now,attack.recovery)

func parry_window(now: float) -> bool:
	return attack_phase == "active" and attack.parry and now >= phase_since and now < phase_until

func stagger(seconds: float, now: float, tokens: Tokens) -> void:
	_cancel_attack("parried")
	tokens.release(target,id)
	last_hit = now
	stagger_until = maxf(stagger_until,now+seconds)
	enter("recover" if target != 0 else "idle",now,seconds)
	one_shot("Hit")

func _cancel_attack(reason: String) -> void:
	if attack.is_empty():
		return
	if not reason.is_empty() and (attack_phase == "windup" or (attack_phase == "active" and is_finite(strike_at))) and report_attack.is_valid():
		report_attack.call(self,{},reason)
	attack.clear()
	attack_id = ""
	attack_phase = ""
	strike_at = INF
	_lunge_left = 0.0
	revision += 1

func saved() -> Dictionary:
	return {"species":species,"zone":zone,"at":Data.coords(position),"home":Data.coords(home),
		"yaw":yaw,"health":health,"respawn_at":respawn_at}
