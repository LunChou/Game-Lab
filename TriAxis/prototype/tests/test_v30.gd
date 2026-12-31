## Standard v3.0 candidate (rulebook v3.0): defensive encirclement (§8.2) and
## the optional Sovereign Awakening (§9). Regression checklist: §13.
extends "res://tests/test_case.gd"


func _v30(awaken := false) -> Config:
	var c := Config.preset("v3.0") as Config
	c.sovereign_awakening = awaken
	return c


## Sets awakening states on a staged position and refreshes the move list.
func _awake(g: Game, states: Array) -> Game:
	g.awakened = states.duplicate()
	g._resolve_tiebreak()
	return g


func _defensive_moves(g: Game) -> Array:
	return g.legal_actions().filter(func(a): return a.get("defensive", false))


# --------------------------------------------------------------------------
# Preset
# --------------------------------------------------------------------------

func test_preset() -> void:
	var c := _v30()
	eq(c.version, "v3.0", "version name")
	check(c.defensive_encirclement, "defensive encirclement on")
	check(not c.sovereign_awakening, "Sovereign Awakening off by default")
	check(not c.guard_blocks_only_adjacent_protected, "C6: a living enemy Guard blocks the throne")
	eq(c.protection_normal, 1, "protection range 1")
	check(c.encircle_any_angle and c.throne_support_includes_general, "v0.2 rules kept")
	check(not c.use_siege_stage and c.no_progress_normal == 20, "20 / 20 tie-break kept")
	check(not (Config.preset("v0.2") as Config).defensive_encirclement, "v0.2 unchanged")
	var g := Game.new(_v30(true))
	g.new_game(P0)
	eq(g.awakened, [false, false], "nobody starts awakened, even with the option on")
	done()


# --------------------------------------------------------------------------
# 13.1 Encirclement
# --------------------------------------------------------------------------

func test_active_encirclement_still_works() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P0, SOLDIER, v(0, 1, 1)],
		[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, v(0, -1, 0)], [P1, SOLDIER, v(1, -1, -1)],
	], v(1, 1, -1), P0, Game.Stage.NORMAL, _v30())
	check(g.is_protected(g.piece_at(v(0, 0, 0))), "the Guard is protected")
	var acts := moves(g, v(0, 1, 1), v(0, 0, 1))
	check(acts.size() == 1 and acts[0].encircle != -1, "cross-layer step completes an encirclement")
	play(g, v(0, 1, 1), v(0, 0, 1))
	eq(type_at(g, v(0, 0, 0)), -1, "protected Guard removed")
	eq(g.records[-1].encircle, "90°+180°（3 兵）", "three soldiers, both angles")
	eq(g.records[-1].reason, "主動夾殺", "removal reason")
	done()


## Red soldiers on (-1,0,0) and (1,0,0) encircle the centre. Blue's Guard can
## step in from (0,0,1); Blue's General on (0,1,0) protects it there.
func _intrusion(cfg: Config) -> Game:
	return combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P0, SOLDIER, v(-1, 1, -1)],
		[P1, GENERAL, v(0, 1, 0)], [P1, GUARD, v(0, 0, 1)], [P1, CANNON, v(1, -1, 1)],
		[P1, SOLDIER, v(1, 1, -1)],
	], v(-1, -1, 1), P1, Game.Stage.NORMAL, cfg)


func test_guard_may_enter_and_red_may_capture_next_move() -> void:
	var g := _intrusion(_v30())
	check(can_move(g, v(0, 0, 1), v(0, 0, 0)), "the Guard may enter the encircled node")
	play(g, v(0, 0, 1), v(0, 0, 0))
	check(g.is_protected(g.piece_at(v(0, 0, 0))), "the intruding Guard is protected")
	eq(g.defense_right.get("owner", -1), P0, "Red holds the defensive right")
	check(g.event_log[-1].contains("闖入包圍"), "log: intrusion")
	var d := _defensive_moves(g)
	eq(d.size(), 2, "either encircling soldier may capture")
	check(play(g, v(1, 0, 0), v(0, 0, 0)), "Red's soldier steps onto the Guard")
	eq(type_at(g, v(0, 0, 0)), SOLDIER, "the soldier now stands on the Guard's node")
	check(g.find_piece(P1, GUARD).is_empty(), "protected Guard removed")
	eq(g.records[-1 if g.records[-1].action != "系統" else -2].reason, "防禦夾殺", "removal reason")
	check(g.defense_right.is_empty(), "the right is used up")
	eq(g.no_progress, 0, "a capture resets no-progress")
	eq(g.awakened, [false, false], "option off: no awakening")
	done()


func test_cannon_may_enter_by_step_and_by_diagonal_capture() -> void:
	# The cannon captures a Red soldier diagonally and lands between two more.
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P0, SOLDIER, v(0, 0, 0)],
		[P1, GENERAL, v(1, 1, 1)], [P1, CANNON, v(1, -1, 1)], [P1, SOLDIER, v(1, 1, -1)],
	], v(-1, -1, 1), P1, Game.Stage.NORMAL, _v30())
	check(can_move(g, v(1, -1, 1), v(0, 0, 0)), "cannon may capture diagonally into the encircled node")
	play(g, v(1, -1, 1), v(0, 0, 0))
	eq(g.defense_right.get("type", -1), CANNON, "Red gets a right on the cannon")
	var step := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P1, GENERAL, v(1, 1, 1)], [P1, CANNON, v(0, 0, 1)], [P1, SOLDIER, v(1, 1, -1)],
	], v(-1, -1, 1), P1, Game.Stage.NORMAL, _v30())
	check(can_move(step, v(0, 0, 1), v(0, 0, 0)), "cannon may step into the encircled node")
	play(step, v(0, 0, 1), v(0, 0, 0))
	check(play(step, v(-1, 0, 0), v(0, 0, 0)), "Red captures the cannon defensively")
	eq(type_at(step, v(0, 0, 0)), SOLDIER, "soldier on the cannon's node")
	done()


func test_capture_landing_counts_neighbours_after_the_move() -> void:
	# Blue's Guard captures the Red soldier on (0,0,0).
	var one := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(0, 0, 0)], [P0, SOLDIER, v(-1, 0, 0)],
		[P0, SOLDIER, v(-1, 1, -1)],
		[P1, GENERAL, v(1, 1, 1)], [P1, GUARD, v(0, 0, 1)], [P1, SOLDIER, v(1, 1, -1)],
	], v(-1, -1, 1), P1, Game.Stage.NORMAL, _v30())
	play(one, v(0, 0, 1), v(0, 0, 0))
	check(one.defense_right.is_empty(), "one enemy soldier left next to the landing node: no right")
	var two := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(0, 0, 0)], [P0, SOLDIER, v(-1, 0, 0)],
		[P0, SOLDIER, v(1, 0, 0)],
		[P1, GENERAL, v(1, 1, 1)], [P1, GUARD, v(0, 0, 1)], [P1, SOLDIER, v(1, 1, -1)],
	], v(-1, -1, 1), P1, Game.Stage.NORMAL, _v30())
	play(two, v(0, 0, 1), v(0, 0, 0))
	eq(two.defense_right.get("owner", -1), P0, "two left: Red gets the right")
	done()


func test_no_right_without_two_soldiers_or_for_other_pieces() -> void:
	var diagonal := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 1, 0)],
		[P1, GENERAL, v(1, 1, 1)], [P1, GUARD, v(0, 0, 1)], [P1, SOLDIER, v(1, 1, -1)],
	], v(-1, -1, 1), P1, Game.Stage.NORMAL, _v30())
	play(diagonal, v(0, 0, 1), v(0, 0, 0))
	check(diagonal.defense_right.is_empty(), "a diagonal soldier does not count")
	var non_soldier := combat([
		[P0, GENERAL, v(-1, 0, 0)], [P0, GUARD, v(1, 0, 0)], [P0, SOLDIER, v(-1, 1, -1)],
		[P1, GENERAL, v(1, 1, 1)], [P1, GUARD, v(0, 0, 1)], [P1, SOLDIER, v(1, 1, -1)],
	], v(-1, -1, 1), P1, Game.Stage.NORMAL, _v30())
	play(non_soldier, v(0, 0, 1), v(0, 0, 0))
	check(non_soldier.defense_right.is_empty(), "a General and a Guard are not encircling soldiers")
	var general := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P1, GENERAL, v(0, 0, 1)], [P1, GUARD, v(1, 1, 1)], [P1, SOLDIER, v(1, 1, -1)],
	], v(-1, -1, 1), P1, Game.Stage.NORMAL, _v30())
	play(general, v(0, 0, 1), v(0, 0, 0))
	check(general.defense_right.is_empty(), "a General entering gives no right")
	var soldier := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P1, GENERAL, v(1, 1, 1)], [P1, SOLDIER, v(0, 0, 1)], [P1, SOLDIER, v(1, 1, -1)],
	], v(-1, -1, 1), P1, Game.Stage.NORMAL, _v30())
	play(soldier, v(0, 0, 1), v(0, 0, 0))
	check(soldier.defense_right.is_empty(), "a soldier entering gives no right")
	done()


func test_unused_right_lapses() -> void:
	var g := _intrusion(_v30())
	play(g, v(0, 0, 1), v(0, 0, 0))
	check(play(g, v(-1, 1, -1), v(-1, 1, 0)), "Red plays something else")
	check(g.defense_right.is_empty(), "the right is gone")
	check(g.event_log.any(func(l): return l.contains("未行使防禦夾殺權")), "log: right lapsed")
	check(play(g, v(1, 1, -1), v(1, 1, 0)), "Blue waits")
	check(_defensive_moves(g).is_empty(), "no late capture")
	check(not can_move(g, v(-1, 0, 0), v(0, 0, 0)), "a soldier cannot simply take the Guard")
	eq(type_at(g, v(0, 0, 0)), GUARD, "the old encirclement does not kill")
	done()


## Blue's Guard intrudes; instead of capturing, Red's Guard intrudes into a
## Blue encirclement. Red's old right ends and Blue gets a new one.
func test_counter_intrusion_gives_blue_a_right() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P0, GUARD, v(1, 1, 0)],
		[P1, GENERAL, v(0, 1, 0)], [P1, GUARD, v(0, 0, 1)], [P1, SOLDIER, v(1, 1, -1)],
		[P1, SOLDIER, v(1, 0, 1)], [P1, SOLDIER, v(0, 1, 1)],
	], v(-1, -1, 1), P1, Game.Stage.NORMAL, _v30())
	play(g, v(0, 0, 1), v(0, 0, 0))
	eq(g.defense_right.get("owner", -1), P0, "Red's right")
	# (1,1,1) is next to Blue soldiers (1,0,1) and (0,1,1).
	check(play(g, v(1, 1, 0), v(1, 1, 1)), "Red's Guard intrudes")
	eq(g.defense_right.get("owner", -1), P1, "the right passes to Blue")
	eq(g.defense_right.get("pos", Vector3i.ZERO), v(1, 1, 1), "on Red's Guard")
	check(_defensive_moves(g).size() == 2, "Blue may capture with either soldier")
	done()


func test_stage_change_keeps_the_right_and_game_end_clears_it() -> void:
	var g := _intrusion(_v30())
	g.no_progress = 19
	play(g, v(0, 0, 1), v(0, 0, 0))
	eq(g.stage, Game.Stage.SUDDEN_DEATH, "the quiet intrusion was the 20th: Sudden Death")
	eq(g.defense_right.get("owner", -1), P0, "the right survives the stage change")
	check(not _defensive_moves(g).is_empty(), "and can still be used")
	# A throne win while holding a right clears it.
	var w := combat([
		[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(-1, 0, 0)],
		[P0, SOLDIER, v(1, 0, 0)],
		[P1, GENERAL, v(-1, -1, -1)], [P1, CANNON, v(0, 0, 1)], [P1, SOLDIER, v(-1, 1, -1)],
	], v(1, 1, 1), P1, Game.Stage.NORMAL, _v30())
	play(w, v(0, 0, 1), v(0, 0, 0))
	eq(w.defense_right.get("owner", -1), P0, "Red holds a right")
	check(play(w, v(0, 1, 1), v(1, 1, 1)), "Red takes the throne instead")
	check(w.is_over() and w.defense_right.is_empty(), "game over clears the right")
	done()


func test_right_is_a_basic_action_for_containment() -> void:
	var g := _intrusion(_v30())
	play(g, v(0, 0, 1), v(0, 0, 0))
	check(g.basic_combat_actions(P0).any(func(a): return a.get("defensive", false)),
		"the defensive capture counts as a basic legal action, so it prevents containment")
	done()


func test_v02_still_forbids_entry() -> void:
	var g := _intrusion(Config.preset("v0.2") as Config)
	check(not can_move(g, v(0, 0, 1), v(0, 0, 0)), "v0.2 (C6): no entry into the encirclement")
	done()


# --------------------------------------------------------------------------
# 13.2 Sovereign Awakening
# --------------------------------------------------------------------------

func _guard_capture(cfg: Config) -> Game:
	# Red's Guard takes the unprotected Blue Guard on (0,0,0).
	return combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, GUARD, v(1, 0, 0)], [P0, SOLDIER, v(-1, 1, -1)],
		[P1, GENERAL, v(1, 1, 1)], [P1, GUARD, v(0, 0, 0)], [P1, SOLDIER, v(1, 1, -1)],
	], v(-1, -1, 1), P0, Game.Stage.NORMAL, cfg)


func test_awakening_off_never_triggers() -> void:
	var g := _guard_capture(_v30(false))
	play(g, v(1, 0, 0), v(0, 0, 0))
	eq(g.awakened, [false, false], "option off")
	done()


func test_awakening_on_ordinary_capture() -> void:
	var g := _guard_capture(_v30(true))
	play(g, v(1, 0, 0), v(0, 0, 0))
	eq(g.awakened, [false, true], "Blue lost its Guard: Blue's General awakens, not Red's")
	check(g.event_log.any(func(l): return l.contains("青方將王者覺醒")), "log: awakening")
	eq(g.records[-1].awakened, [false, true], "record keeps the state")
	done()


func test_awakening_on_active_and_defensive_encirclement() -> void:
	var active := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 1, 0)],
		[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, v(0, 0, 1)], [P1, SOLDIER, v(1, -1, -1)],
	], v(1, 1, 1), P0, Game.Stage.NORMAL, _v30(true))
	check(active.is_protected(active.piece_at(v(0, 0, 0))), "protected Guard")
	play(active, v(1, 1, 0), v(1, 0, 0))
	eq(active.awakened, [false, true], "active encirclement of a protected Guard awakens Blue")
	var defensive := _intrusion(_v30(true))
	play(defensive, v(0, 0, 1), v(0, 0, 0))
	play(defensive, v(1, 0, 0), v(0, 0, 0))
	eq(defensive.awakened, [false, true], "defensive encirclement awakens Blue")
	done()


func test_no_awakening_from_sacrifice_or_separation() -> void:
	var g := Game.new(_v30(true))
	g.setup_position(Game.Phase.AUCTION, [
		[P0, GENERAL, v(-1, -1, -1)], [P0, GUARD, v(-1, -1, 0)], [P0, SOLDIER, v(-1, 0, 0)],
		[P1, GENERAL, v(1, 1, 1)], [P1, GUARD, v(1, 1, 0)], [P1, SOLDIER, v(1, 0, 0)],
	])
	check(g.apply({"type": "bid", "amount": 3}), "Red bids 3")
	check(g.apply({"type": "pass"}), "Blue passes")
	check(g.apply({"type": "pay", "pieces": [g.piece_at(v(-1, -1, 0)).id]}), "Red pays its Guard")
	eq(g.awakened, [false, false], "a sacrificed Guard never awakens the General")
	var sep := _intrusion(_v30(true))
	play(sep, v(0, 1, 0), v(0, 1, 1))
	eq(sep.awakened, [false, false], "losing protection does not awaken")
	done()


func test_losing_the_guard_as_last_piece_is_elimination() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, GUARD, v(1, 0, 0)], [P0, SOLDIER, v(-1, 1, -1)],
		[P1, GENERAL, v(1, 1, 1)], [P1, GUARD, v(0, 0, 0)],
	], v(-1, -1, 1), P0, Game.Stage.NORMAL, _v30(true))
	play(g, v(1, 0, 0), v(0, 0, 0))
	eq(g.result, Game.Result.ELIMINATION, "Blue has only its General: elimination")
	eq(g.awakened, [false, false], "no awakening to extend the game")
	done()


func _awakened_general() -> Game:
	# Red's General on (0,-1,0), already awakened. Throne at (1,-1,1).
	var g := combat([
		[P0, GENERAL, v(0, -1, 0)], [P0, SOLDIER, v(-1, 1, 1)],
		[P1, GENERAL, v(1, 0, 1)], [P1, CANNON, v(-1, 0, -1)], [P1, SOLDIER, v(1, 0, 0)],
		[P1, GUARD, v(-1, 0, 1)], [P1, SOLDIER, v(1, 1, 1)],
	], v(1, -1, 1), P0, Game.Stage.NORMAL, _v30(true))
	return _awake(g, [true, false])


func test_awakened_general_moves() -> void:
	var g := _awakened_general()
	check(can_move(g, v(0, -1, 0), v(-1, 0, -1)), "space diagonal capture of the cannon")
	check(can_move(g, v(0, -1, 0), v(1, 0, 0)), "plane diagonal capture of a soldier")
	check(can_move(g, v(0, -1, 0), v(-1, 0, 1)), "space diagonal capture of an unprotected Guard")
	check(not can_move(g, v(0, -1, 0), v(1, 0, 1)), "never the enemy General")
	check(not can_move(g, v(0, -1, 0), v(-1, -1, -1)), "no diagonal step to an empty node")
	check(not can_move(g, v(0, -1, 0), v(1, -1, 1)), "no diagonal entry into the throne")
	check(can_move(g, v(0, -1, 0), v(0, 0, 0)), "ordinary orthogonal step kept")
	var plain := combat([
		[P0, GENERAL, v(0, -1, 0)], [P0, SOLDIER, v(-1, 1, 1)],
		[P1, GENERAL, v(1, 0, 1)], [P1, CANNON, v(-1, 0, -1)], [P1, SOLDIER, v(1, 0, 0)],
		[P1, GUARD, v(-1, 0, 1)], [P1, SOLDIER, v(1, 1, 1)],
	], v(1, -1, 1), P0, Game.Stage.NORMAL, _v30(true))
	check(not can_move(plain, v(0, -1, 0), v(-1, 0, -1)), "not awakened: no diagonal capture")
	done()


func test_awakened_general_respects_protection_and_c6() -> void:
	var g := combat([
		[P0, GENERAL, v(0, -1, 0)], [P0, SOLDIER, v(-1, 1, 1)], [P0, SOLDIER, v(1, -1, 0)],
		[P1, GENERAL, v(-1, 0, 0)], [P1, GUARD, v(-1, 0, 1)], [P1, SOLDIER, v(1, 1, 1)],
	], v(1, -1, 1), P0, Game.Stage.NORMAL, _v30(true))
	_awake(g, [true, false])
	check(g.is_protected(g.piece_at(v(-1, 0, 1))), "Blue's Guard is protected")
	check(not can_move(g, v(0, -1, 0), v(-1, 0, 1)), "no capture of a protected Guard")
	check(g.throne_blocked(P0), "C6: the living Blue Guard still blocks Red's throne")
	done()


func test_counterfactual_from_the_v20_record() -> void:
	# Rulebook v3.0 §13.3: Red General on (0,-1,0) or (0,1,-1), Blue cannon on
	# (-1,0,-1), Red's Guard already captured.
	for spot in [v(0, -1, 0), v(0, 1, -1)]:
		var spec := [
			[P0, GENERAL, spot], [P0, SOLDIER, v(1, 1, 1)], [P0, SOLDIER, v(1, -1, 1)],
			[P1, GENERAL, v(1, 0, 0)], [P1, CANNON, v(-1, 0, -1)], [P1, GUARD, v(1, 1, -1)],
			[P1, SOLDIER, v(-1, -1, 1)],
		]
		var off := combat(spec, v(-1, 1, 1), P0, Game.Stage.NORMAL, _v30(false))
		var on := _awake(combat(spec, v(-1, 1, 1), P0, Game.Stage.NORMAL, _v30(true)), [true, false])
		check(not can_move(off, spot, v(-1, 0, -1)), "%s: no capture without awakening" % Board.fmt(spot))
		check(can_move(on, spot, v(-1, 0, -1)), "%s: the awakened General can take the cannon" % Board.fmt(spot))
	done()


func test_state_key_includes_awakening_and_right() -> void:
	var a := _awakened_general()
	var b := _awake(_awakened_general(), [false, false])
	check(a._state_key(a._entries(), P0, a.awakened, a.defense_right)
		!= b._state_key(b._entries(), P0, b.awakened, b.defense_right), "awakening changes the state")
	var g := _intrusion(_v30())
	play(g, v(0, 0, 1), v(0, 0, 0))
	var with_right := g._state_key(g._entries(), P0, g.awakened, g.defense_right)
	var without := g._state_key(g._entries(), P0, g.awakened, {})
	check(with_right != without, "a pending right changes the state")
	done()


func test_illegal_attempts_and_clones_keep_the_state() -> void:
	var g := _intrusion(_v30(true))
	play(g, v(0, 0, 1), v(0, 0, 0))
	var soldier_id: int = g.piece_at(v(-1, 0, 0)).id
	# A soldier jumping two nodes is rejected before anything changes.
	check(not g.apply({"type": "move", "piece": soldier_id, "to": v(1, 0, 1), "capture": -1,
		"encircle": -1, "throne": false}), "illegal move rejected")
	eq(g.defense_right.get("owner", -1), P0, "the right survives a rejected attempt")
	eq(_defensive_moves(g).size(), 2, "both captures still offered")
	var c := g.clone(P0)
	eq(c.defense_right, g.defense_right, "a search copy keeps the right")
	eq(c.awakened, g.awakened, "a search copy keeps awakening")
	done()
