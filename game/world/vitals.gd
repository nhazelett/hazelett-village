extends RefCounted
## Plain vitals shared by the host simulation and the owner's prediction.
const Feel = preload("res://world/feel.gd")

const REST_DELAY := 10.0
const REST_GAIN := 3.0
var quiet := 0.0
var regenerating := false
var health := maximum_health()
var stamina := maximum_stamina()
var refill_wait := 0.0
var fall := ""
var respawn_at := Vector3.INF

static func maximum_health() -> float:
	return float(Feel.get_value("health","max"))

static func maximum_stamina() -> float:
	return float(Feel.get_value("stamina","max"))

static func cost(action: String) -> float:
	var amount: Variant = Feel.get_value("stamina",action)
	return float(amount) if amount is float or amount is int else -1.0

func is_down() -> bool:
	return health <= 0.0

func can_spend(action: String) -> bool:
	var amount := cost(action)
	return not is_down() and amount >= 0.0 and stamina >= amount

func spend(action: String) -> bool:
	if not can_spend(action):
		return false
	var amount := cost(action)
	if amount > 0.0:
		stamina -= amount
		refill_wait = float(Feel.get_value("stamina","rest_seconds"))
	return true

func tick(delta: float) -> void:
	if is_down():
		return
	var refill_delta := maxf(0.0,delta-refill_wait)
	refill_wait = maxf(0.0,refill_wait-delta)
	stamina = minf(maximum_stamina(),stamina+refill_delta*float(Feel.get_value("stamina","refill_per_second")))

func interrupt_rest() -> void:
	quiet = 0.0
	regenerating = false

func rest(delta: float) -> bool:
	if is_down() or health>=maximum_health() or delta<=0.0:
		return false
	quiet += delta
	if quiet + .000001 < REST_DELAY:
		return false
	quiet = REST_DELAY - 1.0
	health = minf(health+REST_GAIN,maximum_health())
	regenerating = health<maximum_health()
	return true

func hit(amount: float, safe: bool, protected: bool) -> bool:
	if is_down() or safe or not is_finite(amount) or amount <= 0.0:
		return false
	var floor := float(Feel.get_value("health","testing_floor")) if protected else 0.0
	interrupt_rest()
	health = maxf(floor,health-amount)
	return true

func recover(at_hearth: bool) -> void:
	interrupt_rest()
	health = maximum_health() if at_hearth else maximum_health()*float(Feel.get_value("health","help_fraction"))
	if at_hearth:
		stamina = maximum_stamina()
		refill_wait = 0.0
	fall = ""

func snapshot() -> Dictionary:
	return {"health":health,"stamina":stamina,"refill_wait":refill_wait,"fall":fall,
		"respawn_at":[respawn_at.x,respawn_at.y,respawn_at.z] if respawn_at.is_finite() else []}

func restore(data: Dictionary) -> void:
	# Rejoining never awards offline healing; require fresh quiet time.
	interrupt_rest()
	health = clampf(float(data.get("health",maximum_health())),0.0,maximum_health())
	stamina = clampf(float(data.get("stamina",maximum_stamina())),0.0,maximum_stamina())
	refill_wait = float(data.get("refill_wait",0.0))
	fall = str(data.get("fall",""))
	var spawn: Array = data.get("respawn_at",[])
	if spawn.size() == 3:
		respawn_at = Vector3(spawn[0],spawn[1],spawn[2])
