extends SceneTree
## Captures the new-save card and a finance save's 持仓 row (玩法选择策划案 v0.2).
## Writes evidence/play-mode-*.png. Not part of run_all (no checks).
func _initialize() -> void: call_deferred("run")
func find_screens(node: Node) -> SystemScreens:
	if node is SystemScreens: return node
	for child in node.get_children():
		var found := find_screens(child)
		if found != null: return found
	return null
func shot(name: String) -> void:
	for i in range(30): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../evidence/play-mode-%s.png" % name)
func run() -> void:
	var rig: Node = load("res://game/main.tscn").instantiate()
	root.add_child(rig)
	for i in range(30): await process_frame
	var game: GameManager = null
	var stack: Array = [rig]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GameManager: game = n
		stack.append_array(n.get_children())
	var layer := CanvasLayer.new()
	layer.layer = 30
	root.add_child(layer)
	var screens := SystemScreens.new()
	screens.game = game
	layer.add_child(screens)
	for i in range(10): await process_frame
	screens.show_title()
	screens._show_slots(true)
	screens._ask_play_mode(2)
	await shot("card")
	quit()
