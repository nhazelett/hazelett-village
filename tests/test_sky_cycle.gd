extends GutTest

const SkyCycle = preload("res://world/sky/sky_driver.gd")
const Morning = preload("res://world/evening/village_morning.gd")

func test_noon_is_bright_day_and_midnight_is_full_night() -> void:
	var noon := SkyCycle.look(SkyCycle.CYCLE*.25)
	assert_almost_eq(float(noon.night),0.0,.001)
	assert_lt(float(noon.dusk),.05)
	assert_gt((noon.sun_dir as Vector3).y,.7,"sun high at noon")
	var midnight := SkyCycle.look(SkyCycle.CYCLE*.75)
	assert_almost_eq(float(midnight.night),1.0,.001)
	assert_gt((midnight.moon_dir as Vector3).y,.4,"Bitten Moon well up at midnight")
	assert_lt((midnight.sun_dir as Vector3).y,0.0,"sun below the horizon at night")

func test_cycle_never_jumps() -> void:
	var last := SkyCycle.look(-1.0)
	for i in range(0,int(SkyCycle.CYCLE*2)+1):
		var now := SkyCycle.look(float(i))
		assert_lt(absf(float(now.night)-float(last.night)),.1,"night smooth at %d" % i)
		assert_lt(absf(float(now.dusk)-float(last.dusk)),.1,"dusk smooth at %d" % i)
		assert_gt((now.sun_dir as Vector3).dot(last.sun_dir),.99,"sun smooth at %d" % i)
		assert_gt((now.moon_dir as Vector3).dot(last.moon_dir),.99,"moon smooth at %d" % i)
		assert_gt((now.light_dir as Vector3).y,.29,"light never skims the ground at %d" % i)
		last = now

func test_sky_agrees_with_gameplay_night() -> void:
	var town := {"start": 100.0}
	for s in range(0,int(SkyCycle.CYCLE),5):
		var c := float(s)
		if absf(c-SkyCycle.CYCLE*.5) < SkyCycle.TWILIGHT or c < SkyCycle.TWILIGHT or c > SkyCycle.CYCLE-SkyCycle.TWILIGHT:
			continue
		var dark := float(SkyCycle.look(c).night) > .5
		assert_eq(dark,Morning.night(town,100.0+c),"sky and gameplay agree at %d" % s)

func test_first_evening_looks_keep_the_old_dusk_light() -> void:
	var dusk := SkyCycle.dusk_look()
	assert_almost_eq(float(dusk.energy),.56,.001)
	assert_eq(dusk.fog,Color(.42,.43,.55))
	var night := SkyCycle.night_look(0.0)
	assert_almost_eq(float(night.night),1.0,.001)
	assert_gt((night.moon_dir as Vector3).y,.3)

func test_driver_eases_light_and_sky() -> void:
	var lighting: Node = autofree(load("res://world/clearing_light.tscn").instantiate())
	var env: Environment = lighting.get_node("Environment").environment
	var light := DirectionalLight3D.new()
	add_child_autofree(light)
	var driver := SkyCycle.new()
	add_child_autofree(driver)
	driver.setup(env,light)
	driver.apply(SkyCycle.dusk_look(),-1,0)
	driver.apply(SkyCycle.night_look(0),.1,0)
	assert_between(light.light_energy,.24,.56,"halfway between dusk and night, no pop")
	for i in 200:
		driver.apply(SkyCycle.night_look(0),.1,0)
	assert_almost_eq(light.light_energy,.24,.01)
	assert_almost_eq(float(driver.material.get_shader_parameter("night")),1.0,.01)
