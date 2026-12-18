extends SceneTree
## A10 audit (Module 14 audit style): a case the A9 rule tests cannot reach,
## because it needs the in-run save, a system the A9 scenario scenes never had.
##
## Question: if the player saves and quits ("保存并退出") while an enemy is
## CHASING her, does the chase survive the reload?
## Expected rule (CHANGE-BRIEF.md prediction 1): yes — after the reload the
## enemy is still CHASING, its aggro is within 3 of the saved value, and its
## home (the leash anchor it returns to) has not moved.
##
## Reads only Enemy.state, Enemy.aggro, Enemy.home_position, global positions
## and the floor_id meta the run save already uses. The player is placed by
## setting her position between physics ticks (declared); the enemy decides on
## the following tick. No decision function is called.
var failures := 0
var checks := 0
var PATH := "user://audit_save_chase_TEST_ONLY_%d.json" % OS.get_process_id()

func _initialize() -> void: call_deferred("run")

func step(n: int = 1) -> void:
	for i in range(n):
		await physics_frame
		await process_frame

func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks += 1
	print(("PASS " if passed else "FAIL ") + label + ("" if str(detail).is_empty() else "  " + str(detail)))
	if not passed: failures += 1

func clean() -> void:
	for suffix in ["", ".bak", ".tmp", ".lock", ".market", ".market.bak", ".market.tmp", ".release"]:
		if FileAccess.file_exists(PATH + suffix): DirAccess.remove_absolute(PATH + suffix)

func boot() -> GameManager:
	var game := GameManager.new()
	game.save_path = PATH
	root.add_child(game)
	while game.booting: await step(1)
	await step(2)
	return game

func by_id(game: GameManager, id: int) -> Enemy:
	for n in RunSave.floor_pieces(game):
		if n is Enemy and not n._dead and int(n.get_meta("floor_id", -1)) == id: return n
	return null

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func run() -> void:
	# Case A: she is still in its sight when she saves.
	await scenario("A (in sight)", 0.0)
	# Case B: she has stepped out of its sight (19 m: past every sense radius
	# and the 16 m cone, inside its 22 m leash) and it is chasing on aggro
	# alone. On reload it cannot simply see her again, so only a saved state
	# keeps the chase.
	await scenario("B (out of sight)", 19.0)
	finish()

func scenario(label: String, away: float) -> void:
	clean()
	SystemScreens.settings["auto_potion"] = ""
	var game := await boot()
	game.fixed_map_seed = 3105
	game.route_plain = true
	await game.start_contract("mine")
	await step(10)
	game.player.invulnerable = true
	# A lone NORMAL enemy that is IDLE and has a floor id.
	var target: Enemy = null
	for n in RunSave.floor_pieces(game):
		if n is Enemy and not n is Boss and not n._dead and n.behavior == Enemy.Behavior.NORMAL and n.state == Enemy.State.IDLE and int(n.get_meta("floor_id", -1)) >= 0:
			target = n
			break
	check(label + ": found an idle NORMAL enemy on the floor", target != null)
	if target == null:
		game.queue_free()
		await step(3)
		return
	var id := int(target.get_meta("floor_id"))
	var home_before := target.home_position
	# Placed between ticks: 6 m from the enemy, on walkable ground.
	var spot := game.world_map.nearest_walkable(target.global_position + Vector3(6, 0, 0))
	game.player.teleport(spot)
	for k in range(30):
		await step(1)
		if target.state == Enemy.State.CHASING: break
	check(label + ": the enemy starts CHASING once she is in sight", target.state == Enemy.State.CHASING, target.state)
	await step(30)
	if away > 0.0:
		# Placed between ticks again: `away` m from its home, out of its sight.
		# The first of 16 directions whose walkable spot is 18.5–21.5 m from home.
		var far := Vector3.INF
		for d in range(16):
			var aim := target.home_position + Vector3(away, 0, 0).rotated(Vector3.UP, TAU * d / 16.0)
			var p := game.world_map.nearest_walkable(aim)
			var r := flat(p, target.home_position)
			if r >= 18.5 and r <= 21.5:
				far = p
				break
		check(label + ": a walkable spot out of sight inside the leash", far != Vector3.INF)
		if far == Vector3.INF:
			game.queue_free()
			await step(3)
			return
		game.player.teleport(far)
		await step(20)
		check(label + ": out of sight it keeps chasing on draining aggro", target.state == Enemy.State.CHASING and target.aggro < Enemy.AGGRO_MAX, "state %d aggro %.1f" % [target.state, target.aggro])
	var before := {"state": target.state, "aggro": target.aggro, "at": target.global_position, "home": target.home_position,
		"gap": flat(target.global_position, game.player.global_position)}
	print("%s before save: state=%d aggro=%.1f enemy=%s home=%s gap=%.2f m" % [label, before.state, before.aggro, before.at, before.home, before.gap])
	check(label + ": saving in the field works", game.can_save_run() and game.save_run())
	game.queue_free()
	await step(3)

	var back := await boot()
	await step(1)
	var again := by_id(back, id)
	check(label + ": the same enemy is on the reloaded floor", again != null)
	if again == null:
		back.queue_free()
		await step(3)
		return
	var after := {"state": again.state, "aggro": again.aggro, "at": again.global_position, "home": again.home_position,
		"gap": flat(again.global_position, back.player.global_position)}
	print("%s after load:  state=%d aggro=%.1f enemy=%s home=%s gap=%.2f m" % [label, after.state, after.aggro, after.at, after.home, after.gap])
	check(label + ": after the reload it is still CHASING", after.state == Enemy.State.CHASING, "state %d" % after.state)
	# Tolerance 3, declared: the reloaded game runs a few physics ticks before
	# this read, and unseen aggro drains 0.25 per tick (15/s).
	check(label + ": its aggro is within 3 of the saved value", absf(float(after.aggro) - float(before.aggro)) <= 3.0, "%.1f -> %.1f" % [before.aggro, after.aggro])
	check(label + ": its home has not moved", flat(after.home, home_before) < 0.3, "%s -> %s" % [home_before, after.home])
	check(label + ": it is where it was when saved", flat(after.at, before.at) < 0.6, "%.2f m apart" % flat(after.at, before.at))
	back.queue_free()
	await step(3)

func finish() -> void:
	clean()
	print("DOWNFALL AUDIT_A10_SAVE_CHASE: %d checks / %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
