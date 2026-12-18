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
	lab = preload("res://ex4_return.tscn").instantiate()
	root.add_child(lab)
	await physics_frame
	await scenario()
	quit(1 if failed else 0)

func scenario():
	lab.player.position.x=19
	await steps(60)
	check(lab.state==2,"Ignore visible players while returning.")
	check(abs(lab.enemy.position.x-10)<0.01,"Return at 2.5 times base speed (10 m/s).")
	check(abs(lab.hp-62)<0.01,"Heal 12 percent of maximum HP per second.")
	lab.player.position.x=1
	lab.enemy.position.x=0.2
	await steps(1)
	check(lab.state==0 and lab.enemy.position==lab.home,"Snap home within 0.3 m and enter IDLE.")
	check(lab.hp==100,"Restore full health at home.")
	await steps(18)
	check(lab.state==0,"Keep the 0.6 s rearm delay.")
	await steps(20)
	check(lab.state==1,"Allow perception after the cooldown.")
