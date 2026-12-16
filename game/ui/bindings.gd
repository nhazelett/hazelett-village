extends RefCounted
const RESERVED := [KEY_F4,KEY_F6,KEY_F7,KEY_F8,KEY_F9,KEY_F10,KEY_F11,KEY_F12]
static var defaults := {}

static func code(event: InputEvent) -> int:
	if event is InputEventKey:
		return event.physical_keycode if event.physical_keycode else event.keycode
	if event is InputEventMouseButton:
		return -int(event.button_index)
	return 0

static func caption(value: int) -> String:
	if value<0:
		return {1:"Left click",2:"Right click",3:"Middle click",4:"Wheel up",5:"Wheel down",6:"Wheel left",7:"Wheel right",8:"Mouse 4",9:"Mouse 5"}.get(-value,"Mouse %d" % -value)
	return "Ctrl" if value==KEY_CTRL else OS.get_keycode_string(value)

static func snapshot() -> Dictionary:
	var result := {}
	for action in InputMap.get_actions():
		if str(action).begins_with("ui_"):
			continue
		var values := []
		for event in InputMap.action_get_events(action):
			if code(event)!=0:
				values.append(code(event))
		result[str(action)] = values
	return result

static func load_for(config: ConfigFile, identity: String) -> void:
	if defaults.is_empty():
		defaults = snapshot()
	var saved: Variant = config.get_value("controls",identity,{})
	var next := defaults.duplicate(true)
	if saved is Dictionary:
		for action: String in defaults:
			var row: Variant = saved.get(action)
			if row is Array and row.size()==defaults[action].size() and row.all(func(v): return v is int and v!=0 and v not in RESERVED):
				next[action] = row
	apply(next)

static func apply(table: Dictionary) -> void:
	for action: String in table:
		if not InputMap.has_action(action):
			continue
		for old in InputMap.action_get_events(action):
			if code(old)!=0:
				InputMap.action_erase_event(action,old)
		for value: int in table[action]:
			if value<0:
				var mouse := InputEventMouseButton.new()
				mouse.button_index = -value
				InputMap.action_add_event(action,mouse)
			else:
				var key := InputEventKey.new()
				key.physical_keycode = value
				InputMap.action_add_event(action,key)

static func conflict(table: Dictionary, value: int) -> String:
	for action: String in table:
		if table[action].has(value):
			return action
	return ""

static func replace(table: Dictionary, action: String, index: int, value: int) -> void:
	if value==0 or value in RESERVED or table[action][index] in RESERVED:
		return
	var other := conflict(table,value)
	if other!="":
		table[other][table[other].find(value)] = table[action][index]
	table[action][index] = value
