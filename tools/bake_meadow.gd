extends SceneTree
## Bake the ground's three independent data channels once. From the repo root,
## run godot --headless --script tools/bake_meadow.gd, then import game/.
## Red = layered paint, green = tapered leaves, blue = embedded soil fragments.
const SIDE := 512
const OUTPUT := "game/world/sky/ground_detail.png"
var rng := RandomNumberGenerator.new()
var field := FastNoiseLite.new()
var tile: Image

func _initialize() -> void:
	rng.seed = 30291
	field.seed = 2223
	field.frequency = .018
	field.fractal_octaves = 5
	tile = field.get_seamless_image(SIDE,SIDE,false,false,.18)
	tile.convert(Image.FORMAT_RGB8)
	for y in SIDE:
		for x in SIDE:
			var n := tile.get_pixel(x,y).r
			var grit := rng.randf_range(-.115,.115)
			tile.set_pixel(x,y,Color(n,.33 + .25*n + grit, .27 + .4*n + grit))
	# Groups of leaves turn together. Paint a little shade beneath each tuft.
	for i in 3100:
		var origin := Vector2(rng.randf(),rng.randf())*SIDE
		var angle := tile.get_pixelv(Vector2i(origin)).r*TAU + rng.randf_range(-1.0,1.0)
		for j in 5:
			var dir := Vector2.from_angle(angle + rng.randf_range(-.95,.95))
			var start := origin + dir.orthogonal() * rng.randf_range(-8,8)
			var length := rng.randf_range(5,18)
			var width := rng.randf_range(1.1,3.6)
			_leaf(start+Vector2(.7,1.3),dir,length,width*1.2,.16)
			_leaf(start,dir,length,width,rng.randf_range(.33,.97))
	for i in 2200:
		var origin := Vector2(rng.randf(),rng.randf())*SIDE
		var size := 1.0 + 7.5*pow(rng.randf(),4)
		var axis := Vector2.from_angle(rng.randf()*TAU)
		var value := rng.randf_range(.32,.85)
		var ratio := rng.randf_range(.4,.88)
		for y in range(-ceili(size),ceili(size)+1):
			for x in range(-ceili(size),ceili(size)+1):
				var d := Vector2(x,y)/size
				var u := absf(d.dot(axis))
				var v := absf(d.cross(axis))/ratio
				var edge := maxf(maxf(u,v),.68*u+.75*v)
				if edge > 1.0:
					continue
				var p := Vector2i(origin)+Vector2i(x,y)
				var c := tile.get_pixel(posmod(p.x,SIDE),posmod(p.y,SIDE))
				c.b = value - .12*d.y - .21*smoothstep(.65,1.0,edge)
				tile.set_pixel(posmod(p.x,SIDE),posmod(p.y,SIDE),c)
	quit(tile.save_png(OUTPUT))

func _leaf(start: Vector2, dir: Vector2, length: float, width: float, light: float) -> void:
	for i in ceili(length):
		var t := float(i)/length
		var radius := width*(1.0-t*t)
		var center := start + dir*i + dir.orthogonal()*(t*t*2.0)
		for j in range(-floori(radius),floori(radius)+1):
			var p := Vector2i(center+dir.orthogonal()*j)
			var x := posmod(p.x,SIDE)
			var y := posmod(p.y,SIDE)
			var c := tile.get_pixel(x,y)
			c.g = lerpf(c.g,light*(.65+.35*t) + (.08 if j<0 else 0.0),.88)
			tile.set_pixel(x,y,c)
