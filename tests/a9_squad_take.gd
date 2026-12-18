extends SceneTree
const Rig = preload("res://tests/a9_rig.gd")
func _initialize(): call_deferred("run")

func run():
	var r = Rig.new(self)
	var screen = SubViewport.new()
	screen.size = Vector2i(3840,2160)
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(screen)
	var preview = TextureRect.new()
	preview.texture = screen.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.size = root.get_visible_rect().size
	root.add_child(preview)
	var main = load("res://game/main.tscn").instantiate()
	main.persist_sessions = false
	screen.add_child(main)
	await r.step(5)
	var game = r._find_game(main)
	game.fixed_map_seed = 1729
	game.seed_rng(1729)
	await game.start_contract("city")
	seed(1729)
	await r.step(12)
	var start = game.player.global_position
	var target = null
	for e in get_nodes_in_group("guard_posts"):
		if target==null or start.distance_to(e.global_position)<start.distance_to(target.global_position): target=e
	print("start ",start," enemy ",target.global_position)
	r.game = game
	var goal = target.global_position
	var last = Vector2.ZERO
	for i in 270:
		if not is_instance_valid(target) or game.in_base:
			quit(1)
			return
		if i==30:
			var key = InputEventKey.new()
			key.keycode = KEY_F3
			key.pressed = true
			screen.push_input(key,true)
			key.pressed = false
			screen.push_input(key,true)
		if i%15==0 and i>=45:
			var p = game.player.global_position
			var destination = goal
			var route = r.nav_path(p,destination)
			var point = destination
			for waypoint in route:
				if p.distance_to(waypoint)>1.2:
					point = waypoint
					break
			point = p + (point-p).limit_length(5)
			point.y = game.ground_y(point)
			last = game.camera.unproject_position(point)
			var move = InputEventMouseMotion.new()
			move.position = last
			move.global_position = last
			screen.push_input(move,true)
		if i>=45 and i%15 in [0,1]:
			var mouse = InputEventMouseButton.new()
			mouse.position = last
			mouse.global_position = last
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.pressed = i%15==0
			mouse.button_mask = 1 if mouse.pressed else 0
			Input.parse_input_event(mouse.duplicate())
			screen.push_input(mouse,true)
		await RenderingServer.frame_post_draw
		if i==90 and game.player.global_position.distance_to(start)<0.1:
			print("FAIL no movement")
			quit(1)
			return
		if i%30==0:
			var counts = [0,0,0]
			for e in game.floor_enemies(): counts[e.state]+=1
			print("POST ",target.active," distance ",game.player.global_position.distance_to(goal))
			print("SHOT ",i," ",game.player.global_position," ",counts," F3 ",game.ai_overlay.visible)
		if screen.get_texture().get_image().save_jpg("D:/策划测试题/a9-squad/%04d.jpg"%i,0.97)!=OK:
			quit(1)
			return
	quit()
