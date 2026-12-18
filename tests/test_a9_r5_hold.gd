extends SceneTree
## A9 rule R5, aggro holds while seen (CHANGE-BRIEF.md "Observable rules");
## plan step 4 (agent, 2026-12-12). Scenario S1: a lone ordinary (NORMAL)
## enemy in open ground on the mine's first floor at seed 1729.
##
##   ./scripts/run-test.sh test_a9_r5_hold.gd 60 600
##
## R5: while CHASING with the player seen (inside its 10 m radius, inside its
## 22 m ring, not concealed, clear line of sight), aggro stays at 100
## (entities/enemy.gd:692-698: out <= 0 and _holds -> aggro = AGGRO_MAX).
##
## How the test drives it (no decision function is called; nothing writes
## state, aggro, home_position or _rearm_timer):
##  - The enemy is a "thug" (radius 10 m, leash 22 m) at the R1 spot
##    (a9_rig.find_spot): a bearing at least 60 deg off its facing, so its view
##    cone cannot wake it at 14 m and it wakes by the 10 m sense, already
##    holding her (_holds reads _can_perceive, the 10 m sense, not the cone).
##  - She is PLACED 14 m out between ticks and walks in by a real left click
##    on the ground 8 m from it. The enemy wakes (positive control F4) and
##    closes on her; she is invulnerable (r2 Q4), so its swings change nothing.
##  - From the first CHASING tick, WINDOW ticks are sampled.

const Rig = preload("res://tests/a9_rig.gd")
const TYPE := "thug"
const MIN_OFF_FACING := 60.0
const START := 14.0
const CLICK_AT := 8.0
## 3 s at 60 ticks/s: the brief's Exercise 3 case "player continuously visible
## for 3 s -> aggro 100" (CHANGE-BRIEF.md, Exercise 3), and the plan's 180.
const WINDOW := 3 * 60

var r

func _initialize() -> void: call_deferred("run")

func run() -> void:
	r = Rig.new(self)
	var booted: bool = await r.boot("mine")
	if not booted:
		quit(await r.finish())
		return
	var game: GameManager = r.game
	var player: Player = game.player

	var spot: Dictionary = r.find_spot(TYPE, MIN_OFF_FACING, START + 1.0, [CLICK_AT, 10.0, 12.0, START])
	var e: Enemy = spot.enemy
	var home: Vector3 = spot.home
	var b: Vector3 = spot.bearing
	r.note("spot: candidates tried %d; home (%.3f, %.3f); bearing (%.4f, %.4f), %.1f deg off its facing" % [
		spot.tried, home.x, home.z, b.x, b.z, r.flat_angle(b, e.facing_dir()) if e != null else -1.0])
	if not r.check("PRE", "P9", "found open ground with a clear %.0f m line at least %.0f deg off the enemy's facing" % [START + 1.0, MIN_OFF_FACING], e != null):
		quit(await r.finish())
		return
	r.check("PRE", "P10", "the enemy is NORMAL, IDLE, radius 10 m, leash 22 m, not neutral",
		e.behavior == Enemy.Behavior.NORMAL and e.state == Enemy.State.IDLE and is_equal_approx(e.perception_radius, 10.0)
		and is_equal_approx(e.leash_radius, 22.0) and not e.attack_profile.get("neutral", false) and not e.attack_profile.get("alarm", false),
		"behavior %d state %d radius %.1f leash %.1f" % [e.behavior, e.state, e.perception_radius, e.leash_radius])
	r.check("PRE", "P11", "sight multiplier 1 and the player is not concealed at 10 m",
		is_equal_approx(e._sight_mult(), 1.0) and not player.families.concealed_from(10.0), "%.3f" % e._sight_mult())

	# ---- wake it: she walks in by a real click --------------------------------
	r.place(home + b * START, "S1 start, 14 m out, off the cone")
	await r.step(5)
	var target: Vector3 = home + b * CLICK_AT
	target.y = game.ground_y(target)
	var clicked: bool = await r.click_ground(target)
	if not r.check("R5", "F1", "fixture: the click is a walk on the ground", clicked):
		quit(await r.finish())
		return
	var woke := -1
	var t0: int = r.tick()
	for i in range(300):
		await r.step()
		if e.state == Enemy.State.CHASING:
			woke = r.tick() - t0
			break
	if not r.check("R5", "F4", "positive control: the enemy wakes as she walks in (tick %d after the click, %.3f m)" % [woke, r.flat(player.global_position, e.global_position)], woke >= 0):
		quit(await r.finish())
		return

	# ---- WINDOW ticks of chasing her in sight ----------------------------------
	var t1: int = r.tick()
	var not_full: Array = []
	var not_chasing: Array = []
	var unseen: Array = []
	var max_d := 0.0
	var max_her_home := 0.0
	var max_e_home := 0.0
	var trail: Array = []
	var min_d := INF
	for i in range(WINDOW):
		await r.step()
		var t: int = r.tick() - t1
		var d: float = r.flat(player.global_position, e.global_position)
		var her_home: float = r.flat(player.global_position, e.home_position)
		var e_home: float = r.flat(e.global_position, e.home_position)
		var sight: bool = game.line_of_sight(e.global_position, player.global_position)
		max_d = maxf(max_d, d)
		min_d = minf(min_d, d)
		max_her_home = maxf(max_her_home, her_home)
		max_e_home = maxf(max_e_home, e_home)
		if e.aggro != Enemy.AGGRO_MAX: not_full.append("%d:%.6f" % [t, e.aggro])
		if e.state != Enemy.State.CHASING: not_chasing.append(t)
		if not (d <= e.perception_radius and sight and her_home <= e.leash_radius and e_home <= e.leash_radius and not player.families.concealed_from(d)):
			unseen.append("%d:%.3f:%s" % [t, d, str(sight)])
		if t % 30 == 0: trail.append("%d:%.2f m:%.1f:%s" % [t, d, e.aggro, Enemy.State.keys()[e.state]])
	r.note("trail (tick:distance:aggro:state): %s" % str(trail))
	r.note("over %d ticks: distance %.3f..%.3f m; her home distance up to %.3f m, its own up to %.3f m; enemy health %.1f / %.1f" % [
		WINDOW, min_d, max_d, max_her_home, max_e_home, e.health, e.max_health])
	r.check("R5", "A1", "on each of %d ticks (3 s) of chasing her in sight it is CHASING with aggro exactly 100" % WINDOW,
		not_full.is_empty() and not_chasing.is_empty(), "aggro below 100 %s, not CHASING %s" % [str(not_full), str(not_chasing)])
	r.check("R5", "A2", "fixture: on each tick she is seen (within 10 m, clear line of sight, not concealed) and both are inside the 22 m ring",
		unseen.is_empty(), "unseen ticks %s" % str(unseen))

	var patrols := get_nodes_in_group("patrols").filter(func(p): return is_instance_valid(p) and p.game == game)
	r.check("PRE", "P12", "no threat patrol entered during the test (threat %.2f)" % game.threat.value, patrols.is_empty())
	quit(await r.finish())
