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
	lab = preload("res://ex1_activation.tscn").instantiate()
	root.add_child(lab)
	await physics_frame
	await scenario()
	quit(1 if failed else 0)

func scenario():
	await steps(1)
	lab.player.position.x = 10.5
	await steps(1)
	check(lab.state==0,"Stay IDLE at 10.5 m.")
	lab.wall.position.z = 0
	await steps(2)
	lab.player.position.x = 5
	await steps(2)
	check(lab.state==0,"Check line of sight before chasing through a wall.")
	lab.enemy.position.x = 19
	lab.player.position.x = 24
	lab.wall.position.z = 8
	await steps(2)
	check(lab.state==0,"Measure the leash from home, not from the enemy.")
	lab.enemy.position.x = 0
	lab.player.position.x = 10
	await steps(1)
	check(lab.state==1,"At exactly 10 m enter CHASING in one tick. Include the boundary.")
