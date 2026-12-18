extends SceneTree
const Rig = preload("res://tests/a9_rig.gd")
class Probe extends Node:
	var start
	var values := []
	func _physics_process(_delta):
		var now = Time.get_ticks_usec()
		if start == null: values = [now]
		else: values.append(now-start.values[0])

func _initialize():
	call_deferred("run")

func measure(nodes):
	var a = Probe.new()
	var b = Probe.new()
	a.process_physics_priority = 100
	b.process_physics_priority = 102
	b.start = a
	for e in nodes: e.process_physics_priority = 101
	root.add_child(a)
	root.add_child(b)
	for i in 60: await physics_frame
	await process_frame
	b.values.clear()
	for i in 300:
		await physics_frame
		await process_frame
	var samples = b.values.duplicate()
	a.queue_free()
	b.queue_free()
	if samples.size() != 300: return -1.0
	samples.sort()
	print("n=",nodes.size()," p95_us=",samples[284]," peak_us=",samples.back())
	return samples.reduce(func(x,y):return x+y,0)/300.0

func run():
	var base = await measure([])
	var r = Rig.new(self)
	if base < 0 or not await r.boot() or r.game.ai_overlay.visible:
		quit(1)
		return
	var p = r.game.player.global_position
	for n in [r.original_count,80]:
		for i in n:
			r.spawn_enemy(r.walkable(p+Vector3.RIGHT.rotated(Vector3.UP,TAU*i/n)*(6+i%9)),"thug")
		var enemies = r.game.floor_enemies()
		var us = await measure(enemies)
		if us < 0 or enemies.size()!=n or r.game.floor_enemies().size()!=n or r.game.ai_overlay.visible:
			print("FAIL cost preconditions")
			quit(1)
			return
		print("COST n=%d baseline_us=%.3f raw_us=%.3f net_ms=%.4f per_us=%.3f %s" % [n,base,us,(us-base)/1000,(us-base)/n,"WITHIN" if us-base<=2000 else "OVER"])
		r.game._clear_field()
		await r.step(3)
	quit(await r.finish())
