extends SceneTree
const Rig = preload("res://tests/a9_rig.gd")

func _initialize():
	call_deferred("run")

func replay(enabled):
	var r = Rig.new(self)
	if not await r.boot(): return []
	var spot = r.find_spot("thug",95,15,[8,10,14])
	if spot.enemy == null: return []
	r.spawn_enemy(spot.home + spot.bearing * 2,"thug")
	r.place(spot.home + spot.bearing * 8,"wake")
	var view = r.game.ai_overlay
	if enabled:
		var key := InputEventKey.new()
		key.keycode = KEY_F3
		key.pressed = true
		Input.parse_input_event(key)
		await r.step()
		key.pressed = false
		Input.parse_input_event(key)
	else: await r.step()
	var result = []
	var woke = false
	for i in 300:
		if i == 60: r.place_away(spot.home,32,"release")
		await r.step()
		var frame = []
		for e in r.game.floor_enemies():
			woke = woke or e.state == Enemy.State.CHASING
			frame.append([e.state,e.global_position,e.aggro,e.health,e.attack_phase,e.facing_dir()])
		if frame.size() < 2 or view.visible != enabled or (enabled and view.labels.size() < 2):
			print("FAIL overlay fixture ",i," ",view.visible," ",view.labels.size())
			return []
		result.append(var_to_bytes(frame).hex_encode().sha256_text())
	await r.finish()
	return result if woke else []

func run():
	var a = await replay(false)
	var b = await replay(true)
	var ok = a.size() == 300 and a == b
	print("PASS" if ok else "FAIL"," F3 300 tick traces ",a.size()," ",b.size())
	for i in mini(a.size(),b.size()):
		if a[i] != b[i]:
			print("first mismatch ",i)
			break
	quit(0 if ok else 1)
