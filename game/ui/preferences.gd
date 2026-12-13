extends Node
## Device preferences. Each local copy uses its own file, and Steam cards are per account.
signal changed(option: String)
const DEFAULTS := {"sensitivity":1.0,"invert_y":false,"master":1.0,"music":.72,"effects":.85,"fullscreen":false,"hint":true,"testing_unlocked":false,"invulnerable":false}
const Keys = preload("res://ui/bindings.gd")
var config := ConfigFile.new()
var path := ""
var values := DEFAULTS.duplicate()
var card_key := ""
var requested_color := 0

func _ready() -> void:
	preload("res://ui/village_theme.gd").install()
	load_file("user://front-door-%d.cfg"%SessionLog.arguments.instance)
	apply()

func load_file(filename: String) -> void:
	path = filename
	config = ConfigFile.new()
	config.load(path)
	Keys.load_for(config,"local")
	for key: String in DEFAULTS:
		values[key] = normalized(key,config.get_value("settings",key,DEFAULTS[key]))

func normalized(key: String,value: Variant) -> Variant:
	if typeof(DEFAULTS[key])==TYPE_BOOL:
		return value if typeof(value)==TYPE_BOOL else DEFAULTS[key]
	if not (value is float or value is int) or not is_finite(float(value)):
		return DEFAULTS[key]
	return clampf(value,.25,3.0) if key=="sensitivity" else clampf(value,0,1)

func save() -> void:
	if config.save(path)!=OK:
		push_warning("Could not save player preferences.")

func set_option(key: String,value: Variant) -> void:
	if not DEFAULTS.has(key):
		return
	var next: Variant = normalized(key,value)
	if values[key]==next:
		return
	values[key] = next
	config.set_value("settings",key,next)
	if key=="hint" and next:
		config.set_value("settings","hint_generation",generation()+1)
	apply()
	save()
	changed.emit(key)

func apply() -> void:
	for key: String in ["master","music","effects"]:
		var bus := AudioServer.get_bus_index(key.capitalize())
		if bus>=0:
			AudioServer.set_bus_volume_db(bus,linear_to_db(maxf(.0001,values[key])))
			AudioServer.set_bus_mute(bus,values[key]<=0.0)
	if DisplayServer.get_name()!="headless":
		var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
		if full!=values.fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if values.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)

func load_card(identity: String) -> Dictionary:
	card_key = "card-"+identity
	Keys.load_for(config,card_key)
	requested_color = int(config.get_value(card_key,"color",0))
	return {"name":str(config.get_value(card_key,"name","")),"color":requested_color,"ready":bool(config.get_value(card_key,"ready",false))}

func save_card(label: String,shade: int,follow_persona := false) -> void:
	requested_color = clampi(shade,1,8)
	config.set_value(card_key,"name",label)
	config.set_value(card_key,"color",requested_color)
	config.set_value(card_key,"ready",true)
	config.set_value(card_key,"follow_persona",follow_persona)
	save()

func card_look() -> Dictionary:
	var raw: Variant = config.get_value(card_key,"look",{})
	return raw if raw is Dictionary else {}


func join_look() -> Dictionary:
	# A newly edited front-door card is an explicit request. On ordinary
	# reconnects the world's last confirmed look wins over a stale device.
	return {"requested":config.get_value(card_key,"look_changed",false),"value":card_look()}


func save_look(value: Dictionary, pending_edit := false) -> void:
	config.set_value(card_key,"look_changed",pending_edit)
	config.set_value(card_key,"look",preload("res://characters/appearance.gd").clean(value))
	save()


func testing_enabled() -> bool:
	return values.testing_unlocked or "--dev" in OS.get_cmdline_user_args() or "--dev" in OS.get_cmdline_args()

func generation() -> int:
	return int(config.get_value("settings","hint_generation",0))

## A19: story scenes this device has already watched (skippable next time).
func seen(scene: String) -> bool:
	return bool(config.get_value("scenes",scene,false))

func mark_seen(scene: String) -> void:
	if seen(scene):
		return
	config.set_value("scenes",scene,true)
	save()
