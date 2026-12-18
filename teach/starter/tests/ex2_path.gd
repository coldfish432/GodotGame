extends SceneTree
var lab
var failed = 0
func _initialize(): call_deferred("run")
func check(ok, message):
	print("PASS " if ok else "FAIL: ",message)
	if not ok: failed += 1
func steps(n):
	for i in n: await physics_frame
func run():
	lab = preload("res://ex2_path.tscn").instantiate()
	root.add_child(lab)
	await physics_frame
	await scenario()
	quit(1 if failed else 0)

func scenario():
	var a = Vector2i(1,3)
	var b = Vector2i(5,3)
	var avoided = true
	for i in 180:
		await steps(1)
		if lab.walls.has(lab.grid(lab.enemy.position)): avoided=false
	check(avoided,"Follow waypoints around walls. Direct movement cuts through a blocked cell.")
	check(lab.enemy.position.distance_to(lab.player.position)<0.1,"Follow the route to its final waypoint.")
	var original = lab.walls.duplicate()
	for level in range(4):
		if level==0: lab.walls.clear()
		if level==1: lab.walls=original
		if level==2:
			for c in [Vector2i(2,1),Vector2i(4,3),Vector2i(5,4)]: lab.walls[c]=true
		if level==3:
			for c in lab.neighbours(b): lab.walls[c]=true
		var path = lab.search(a,b)
		if level==3:
			check(path.is_empty(),"Return an empty route for a sealed goal.")
			continue
		var expected = 4 if level==0 else 10
		check(path.size()==expected+1,"Map %d needs %d steps. Include accumulated movement cost." % [level,expected])
		check(path.size()>0 and path.front()==a and path.back()==b,"Reverse the predecessor chain from goal to start.")
		var legal = true
		for i in range(1,path.size()):
			if path[i] not in lab.neighbours(path[i-1]): legal=false
		check(legal,"Only orthogonal unblocked neighbours are legal.")
