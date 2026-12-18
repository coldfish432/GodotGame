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
	lab = preload("res://ex3_aggro.tscn").instantiate()
	root.add_child(lab)
	await physics_frame
	await scenario()
	quit(1 if failed else 0)

func scenario():
	lab.wall.position.z = 8
	lab.aggro = 40
	await steps(180)
	check(lab.aggro==100,"Restore and hold 100 for a visible player.")
	lab.player.position.x = 24
	await steps(60)
	check(abs(lab.aggro-60)<0.01,"At 2 m outside expect 60 after 1 s. Include the distance penalty.")
	lab.player.position.x = 8
	await steps(1)
	check(lab.aggro==100,"Refresh aggro when sight returns.")
	lab.wall.position.z = 0
	await steps(1)
	for hz in [30,120,60]:
		Engine.physics_ticks_per_second=hz
		await steps(3)
		lab.aggro=100
		lab.state=1
		await steps(hz*2)
		check(abs(lab.aggro-70)<0.01,"%d Hz: expect 70 after 2 s. Multiply decay by delta." % hz)
		await steps(hz*2)
		check(abs(lab.aggro-40)<0.01 and lab.state==1,"Keep chasing with 40 after 4 s.")
	await steps(159)
	check(lab.state==1,"Do not return before tick 400.")
	await steps(1)
	check(lab.state==2,"Switch to RETURNING at zero on tick 400.")
