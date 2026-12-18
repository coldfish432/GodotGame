extends Node3D
enum {IDLE, CHASING, RETURNING}
@export var exercise := 1
var state = IDLE
var home = Vector3.ZERO
var enemy = Node3D.new()
var player = Node3D.new()
var walls = {}
var route = []
var aggro = 100.0
var hp = 50.0
var cooldown = 0.0
var speed = 4.0
var status = Label.new()
var elapsed = 0.0
var wall
var trace = Node3D.new()

func box(parent, pos, size, color):
	var m = MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.mesh.size = size
	m.material_override = StandardMaterial3D.new()
	m.material_override.albedo_color = color
	parent.add_child(m)
	m.position = pos
	return m

func _ready():
	seed(1729)
	add_child(enemy)
	add_child(player)
	add_child(trace)
	box(enemy,Vector3.UP*0.55,Vector3(0.7,1.1,0.7),Color.CORAL)
	box(player,Vector3.UP*0.55,Vector3(0.7,1.1,0.7),Color.CYAN)
	box(self,Vector3.DOWN*0.1,Vector3(60,0.2,60),Color("#203242"))
	var sun = DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees.x = -60
	var cam = Camera3D.new()
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.position = Vector3(0,38,12)
	cam.look_at(Vector3.ZERO)
	cam.size = 12 if exercise==2 else 48
	add_child(status)
	status.position = Vector2(18,16)
	status.add_theme_font_size_override("font_size",20)
	wall = StaticBody3D.new()
	add_child(wall)
	var shape = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.4,3,5)
	wall.add_child(shape)
	box(wall,Vector3.ZERO,shape.shape.size,Color.GRAY)
	wall.position = Vector3(4,1,8)
	player.position.x = 12
	for i in 96:
		box(self,Vector3.RIGHT.rotated(Vector3.UP,i*TAU/96)*22,Vector3.ONE*0.2,Color.GOLD)
	if exercise==2:
		wall.position.z = 50
		state = CHASING
		enemy.position = world(Vector2i(1,3))
		player.position = world(Vector2i(5,3))
		for y in range(1,6):
			walls[Vector2i(3,y)] = true
		for cell in walls: box(self,world(cell)+Vector3.UP*0.5,Vector3.ONE,Color.GRAY)
		repath()
	if exercise==3:
		state = CHASING
		player.position.x = 8
		wall.position.z = 0
	if exercise==4:
		state = RETURNING
		aggro = 0
		enemy.position.x = 20
		player.position.x = 1

func world(c): return Vector3(c.x-3,0,c.y-3)
func grid(p): return Vector2i(roundi(p.x)+3,roundi(p.z)+3)
func neighbours(c):
	var result = []
	for d in [Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]:
		var n = c+d
		if Rect2i(0,0,7,7).has_point(n) and not walls.has(n): result.append(n)
	return result

func repath():
	route = search(grid(enemy.position),grid(player.position))
	for child in trace.get_children(): child.queue_free()
	for cell in route: box(trace,world(cell),Vector3(0.25,0.08,0.25),Color.YELLOW)

func clear_ray():
	var q = PhysicsRayQueryParameters3D.create(enemy.position+Vector3.UP,player.position+Vector3.UP)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _physics_process(dt):
	elapsed += dt
	if exercise != 2:
		var v = Input.get_vector("ui_left","ui_right","ui_up","ui_down")
		player.position += Vector3(v.x,0,v.y)*dt*6
	var p = player.position
	var distance = enemy.position.distance_to(p)
	var reach = home.distance_to(p)
	var sees = clear_ray()
	match exercise:
		1: sense(distance,reach,sees)
		2:
			if route.size():
				var target = world(route[0])
				enemy.position = enemy.position.move_toward(target,speed*dt)
				if enemy.position.is_equal_approx(target): route.pop_front()
		3:
			if state==CHASING:
				drain(dt,sees and distance<=10,maxf(reach,enemy.position.distance_to(home))-22)
		4: recover(dt,distance<=10 and reach<=22 and sees)
	status.text = "Lab %d    %s    Aggro %.1f    HP %.1f    %.2fs\n1-4 restart labs    Arrows move cyan player    Orange enemy" % [exercise,["IDLE","CHASING","RETURNING"][state],aggro,hp,elapsed]

func _input(event):
	if event is InputEventKey and event.pressed and event.keycode in [KEY_1,KEY_2,KEY_3,KEY_4]:
		var lab = get_script().new()
		lab.exercise = event.keycode-KEY_1+1
		get_parent().add_child(lab)
		queue_free()


func sense(distance,reach,sees):
	if state==IDLE and distance<=10 and reach<=22 and sees:
		state = CHASING

func search(start,goal):
	var open = [start]
	var cost = {start:0}
	var prev = {}
	while not open.is_empty():
		var current = open[0]
		var best = INF
		for cell in open:
			var diff = (goal-cell).abs()
			var score = cost[cell]+diff.x+diff.y
			if score < best:
				best = score
				current = cell
		open.erase(current)
		if current==goal:
			var path = [goal]
			while current!=start:
				current = prev[current]
				path.push_front(current)
			return path
		for n in neighbours(current):
			var next = cost[current]+1
			if next < cost.get(n,INF):
				prev[n] = current
				cost[n] = next
				if n not in open: open.append(n)
	return []

func drain(dt,seen,outside):
	if outside>0: aggro -= (30+5*outside)*dt
	elif seen: aggro = 100
	else: aggro -= 15*dt
	if aggro<=0.000001:
		aggro = 0
		state = RETURNING

func recover(dt,detected):
	if state==RETURNING:
		enemy.position = enemy.position.move_toward(home,speed*2.5*dt)
		hp = minf(100,hp+12*dt)
		if enemy.position.distance_to(home)<0.3:
			enemy.position = home
			hp = 100
			state = IDLE
			cooldown = 0.6
	elif state==IDLE:
		cooldown = maxf(0,cooldown-dt)
		if cooldown<=0.000001 and detected: state = CHASING
