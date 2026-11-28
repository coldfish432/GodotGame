extends SceneTree
## Captures the forward negotiation and the 关系 page (交易包报价与实物合约谈判修订案 v0.2).
## Writes evidence/negotiate-*.png. Not part of run_all (no checks).
func _initialize() -> void: call_deferred("run")
func find_game(node: Node) -> GameManager:
	if node is GameManager: return node
	for child in node.get_children():
		var found := find_game(child)
		if found != null: return found
	return null
func shot(name: String) -> void:
	for i in range(60): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../evidence/negotiate-%s%s.png" % ["en-" if I18n.is_english() else "", name])
func run() -> void:
	if OS.get_environment("DOWNFALL_LANG") == "en": I18n.set_language("en")
	var rig: Node = load("res://game/main.tscn").instantiate()
	rig.persist_sessions = false
	root.add_child(rig)
	for i in range(15): await process_frame
	var game := find_game(rig)
	game.save_enabled = false
	if is_instance_valid(game.system_screens): game.system_screens.hide()
	game.base.set_facility("exchange", 1)
	game.gold = 2000000
	ExchangeScreen.tab = 0
	ExchangeScreen.selected = "karlan:trinket"
	ExchangeScreen.mode = 2
	ExchangeScreen.fwd_deliver = true
	ExchangeScreen.qty = 5
	game.open_exchange()
	await shot("forward")
	ExchangeScreen.fwd_offset = 8.0
	ExchangeScreen.build(game.menu)
	await shot("forward-greedy")
	ExchangeScreen.tab = 4
	ExchangeScreen.build(game.menu)
	await shot("relations")
	quit()
