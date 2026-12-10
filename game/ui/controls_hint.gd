extends PanelContainer
const ThemeKit = preload("res://ui/village_theme.gd")
const LIMIT := 180.0
const ROWS := [["WASD","Move"],["Shift","Run"],["Space","Jump"],["Left click","Use / chop"],["E","Talk / interact"],["B","Build"],["Esc","Menu"]]
const ACTIONS := ["walk","run","jump","gather_click","gather_once","build","menu"]
var elapsed := 0.0
var done := {}
var identity := ""
var labels := {}
var _checkpoint := 0.0
var fading := false
var tween: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel",ThemeKit.box(Color("#1d2924eb"),Color("#607060")))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",1)
	add_child(grid)
	for i in ROWS.size():
		for j in 2:
			var label := Label.new()
			label.text = ROWS[i][j]
			label.add_theme_font_size_override("font_size",13)
			label.modulate = ThemeKit.GOLD if j==0 else ThemeKit.CREAM
			grid.add_child(label)
			if j==0:
				labels[ACTIONS[i]] = label
	hide()

func start(world_id: String,player_id: String) -> void:
	if tween:
		tween.kill()
	fading = false
	identity = "hint-"+world_id.sha256_text()+"-"+player_id
	elapsed = 0
	done = {}
	if Preferences.config.get_value(identity,"generation",-1)==Preferences.generation():
		elapsed = float(Preferences.config.get_value(identity,"elapsed",0.0))
		done = Preferences.config.get_value(identity,"actions",{}).duplicate()
	_checkpoint = elapsed
	modulate.a = 1
	for key in labels:
		labels[key].modulate = ThemeKit.MUTED if done.has(key) else ThemeKit.GOLD
	visible = Preferences.values.hint and not finished()

func finished() -> bool:
	return elapsed>=LIMIT or done.size()==ACTIONS.size()

func record(action: String) -> void:
	if visible and not fading and ACTIONS.has(action) and not done.has(action):
		done[action] = true
		labels[action].modulate = ThemeKit.MUTED
		persist()
		check()

func advance(delta: float) -> void:
	if not visible or fading:
		return
	elapsed = minf(LIMIT,elapsed+delta)
	if elapsed-_checkpoint>=10:
		persist()
	check()

func check() -> void:
	if not finished() or fading:
		return
	persist()
	fading = true
	tween = create_tween()
	tween.tween_property(self,"modulate:a",0.0,.45)
	tween.tween_callback(hide)

func persist() -> void:
	if identity.is_empty():
		return
	_checkpoint = elapsed
	Preferences.config.set_value(identity,"elapsed",elapsed)
	Preferences.config.set_value(identity,"actions",done)
	Preferences.config.set_value(identity,"generation",Preferences.generation())
	Preferences.save()
