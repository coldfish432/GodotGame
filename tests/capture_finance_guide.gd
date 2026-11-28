extends SceneTree
## Captures the finance save's tutorial over the exchange (用户 2026-11-26: 补详细的教程).
## Writes evidence/finance-guide-<n>.png. Not part of run_all (no checks).
func _initialize() -> void: call_deferred("run")
func find_game(node: Node) -> GameManager:
	if node is GameManager: return node
	for child in node.get_children():
		var found := find_game(child)
		if found != null: return found
	return null
func run() -> void:
	if OS.get_environment("DOWNFALL_LANG") == "en": I18n.set_language("en")
	var rig: Node = load("res://game/main.tscn").instantiate()
	rig.persist_sessions = false
	root.add_child(rig)
	for i in range(15): await process_frame
	var game := find_game(rig)
	game.save_enabled = false
	if is_instance_valid(game.system_screens): game.system_screens.hide()
	game.start_finance()
	game.finance_guide.forced = true
	for step in [0, 5, 8]:
		game.base.finance_guide = step
		ExchangeScreen.tab = [0, 2, 2][[0, 5, 8].find(step)]
		game.open_exchange()
		for i in range(90): await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../evidence/finance-guide-%s%d.png" % ["en-" if I18n.is_english() else "", step])
		game.close_modal()
		for i in range(5): await process_frame
	# The hall with only the usable stations marked (用户 2026-11-26).
	game.finance_guide.forced = false
	game.player.global_position = game.base_map.station("exchange").position + Vector3(0, 0, 6)
	for i in range(60): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../evidence/finance-hall.png")
	game.finance_guide.show_finished()
	for i in range(20): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../evidence/finance-guide-finished.png")
	quit()
