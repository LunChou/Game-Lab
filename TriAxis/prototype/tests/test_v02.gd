## Standard v0.2 test candidate (rulebook v0.2 §0, regression table §15.2).
## Each test names the §15.2 case it covers. v0.1 comparisons use Config.new().
##
## Designer decision (2026-12-31): the v0.2 preset keeps the v0.1 throne rule,
## so the enemy Guard must be gone before a throne win. The rulebook's local
## Guard block stays available as a switch; the Throne-01..03 cases test it
## through _local_block().
extends "res://tests/test_case.gd"


func _v02() -> Config:
	return Config.preset("v0.2") as Config


func _v01() -> Config:
	return Config.new()


## v0.2 with the rulebook's local Guard block switched on.
func _local_block() -> Config:
	var c := _v02()
	c.guard_blocks_only_adjacent_protected = true
	return c


func _has_throne_move(g: Game, player: int) -> bool:
	return g.basic_combat_actions(player).any(func(a): return a.throne)


# --------------------------------------------------------------------------
# Presets
# --------------------------------------------------------------------------

func test_presets() -> void:
	var c := _v02()
	eq(c.version, "v0.2", "version name")
	eq(c.protection_normal, 1, "protection range 1")
	check(c.encircle_any_angle, "any-angle encirclement")
	check(c.throne_support_includes_general, "support counted with the General")
	check(not c.guard_blocks_only_adjacent_protected, "designer decision: the Guard must be gone first")
	check(not c.use_siege_stage, "no Siege stage")
	eq([c.no_progress_normal, c.no_progress_sudden_death], [20, 20], "20 / 20 no-progress limits")
	check(c.formation_any_target, "formation target range kept from the prototype (C5)")
	var old := _v01()
	eq(old.protection_normal, 2, "v0.1 keeps range 2")
	check(old.use_siege_stage and not old.encircle_any_angle, "v0.1 keeps Siege and 90° only")
	done()


# --------------------------------------------------------------------------
# Link: General–Guard protection
# --------------------------------------------------------------------------

func _link_position(cfg: Config, stage := Game.Stage.NORMAL) -> Game:
	return combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, GUARD, v(-1, -1, 0)], [P0, SOLDIER, v(-1, 1, -1)],
		[P1, GENERAL, v(1, -1, -1)], [P1, GUARD, v(1, -1, 0)], [P1, SOLDIER, v(1, 1, -1)],
	], v(1, 1, 1), P0, stage, cfg)


func test_link01_protection_needs_adjacency() -> void:
	var g := _link_position(_v02())
	var guard := g.piece_at(v(-1, -1, 0))
	check(g.is_protected(guard), "distance 1: protected")
	check(play(g, v(-1, -1, 0), v(-1, 0, 0)), "Guard steps away")
	check(not g.is_protected(g.piece_at(v(-1, 0, 0))), "distance 2: protection lost at once")
	check(play(g, v(1, 1, -1), v(1, 1, 0)), "Blue waits")
	check(play(g, v(-1, -1, -1), v(-1, 0, -1)), "General steps next to the Guard again")
	check(g.is_protected(g.piece_at(v(-1, 0, 0))), "adjacent again: protected again")
	var old := _link_position(_v01())
	play(old, v(-1, -1, 0), v(-1, 0, 0))
	check(old.is_protected(old.piece_at(v(-1, 0, 0))), "v0.1: distance 2 is still protected")
	done()


func test_link02_sudden_death_removes_protection_and_block() -> void:
	var g := combat([
		[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(-1, -1, -1)],
		[P1, GUARD, v(1, 1, 0)], [P1, GENERAL, v(1, 0, 0)], [P1, SOLDIER, v(-1, 1, -1)],
	], v(1, 1, 1), P0, Game.Stage.SUDDEN_DEATH, _local_block())
	check(not g.is_protected(g.piece_at(v(1, 1, 0))), "distance 1 but Sudden Death: unprotected")
	check(not g.throne_blocked(P0), "local block: an unprotected Guard does not block")
	check(_has_throne_move(g, P0), "local block: Red may take the throne")
	done()


# --------------------------------------------------------------------------
# Capture: two-soldier encirclement
# --------------------------------------------------------------------------

## A protected Blue Guard on the centre (throne in a corner), a Red soldier on
## one side and a second Red soldier that can step to the opposite side.
func _capture01(cfg: Config) -> Game:
	return combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 1, 0)],
		[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, v(0, 0, 1)], [P1, SOLDIER, v(1, -1, -1)],
	], v(1, 1, 1), P0, Game.Stage.NORMAL, cfg)


func test_capture01_180_degrees() -> void:
	var g := _capture01(_v02())
	check(g.is_protected(g.piece_at(v(0, 0, 0))), "the Guard is protected")
	var acts := moves(g, v(1, 1, 0), v(1, 0, 0))
	eq(acts.size(), 1, "one action: move and encircle")
	check(not acts.is_empty() and acts[0].encircle == g.piece_at(v(0, 0, 0)).id, "it removes the Guard")
	check(play(g, v(1, 1, 0), v(1, 0, 0)), "Red encircles at 180°")
	eq(type_at(g, v(0, 0, 0)), -1, "protected Guard removed")
	eq(g.records[-1].encircle, "180°（2 兵）", "record names the angle")
	var old := _capture01(_v01())
	var old_acts := moves(old, v(1, 1, 0), v(1, 0, 0))
	check(old_acts.size() == 1 and old_acts[0].encircle == -1, "v0.1: 180° is a plain move")
	done()


func test_capture02_diagonal_soldier_does_not_count() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 1, -1)],
		[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, v(0, 0, 1)], [P1, SOLDIER, v(1, -1, -1)],
	], v(1, 1, 1), P0, Game.Stage.NORMAL, _v02())
	var acts := moves(g, v(1, 1, -1), v(1, 1, 0))
	check(acts.size() == 1 and acts[0].encircle == -1, "a soldier on a diagonal point does not encircle")
	done()


func test_capture03_existing_encirclement_is_not_automatic() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, v(0, 0, 1)], [P1, SOLDIER, v(1, -1, -1)],
	], v(1, 1, 1), P0, Game.Stage.NORMAL, _v02())
	eq(type_at(g, v(0, 0, 0)), GUARD, "start of combat removes nothing")
	check(play(g, v(-1, -1, -1), v(-1, -1, 0)), "Red makes another move")
	eq(type_at(g, v(0, 0, 0)), GUARD, "an unmoved encirclement never removes the Guard")
	done()


func test_capture04_capture_never_adds_an_encirclement() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 1)],
		[P1, GUARD, v(0, 0, 0)], [P1, GENERAL, v(0, -1, 0)], [P1, SOLDIER, v(1, 0, 0)],
		[P1, SOLDIER, v(1, -1, -1)],
	], v(1, 1, 1), P0, Game.Stage.NORMAL, _v02())
	var acts := moves(g, v(1, 0, 1), v(1, 0, 0))
	check(acts.size() == 1 and acts[0].capture != -1 and acts[0].encircle == -1,
		"capturing onto a 180° point is only a capture")
	play(g, v(1, 0, 1), v(1, 0, 0))
	eq(type_at(g, v(0, 0, 0)), GUARD, "the Guard survives")
	done()


func test_capture04_several_targets_must_choose_one() -> void:
	var g := combat([
		[P0, GENERAL, v(1, 1, -1)], [P0, SOLDIER, v(0, 0, -1)], [P0, SOLDIER, v(0, 1, 0)],
		[P0, SOLDIER, v(1, 0, 1)],
		[P1, GUARD, v(0, 0, 0)], [P1, CANNON, v(0, 1, 1)], [P1, GENERAL, v(-1, 0, 0)],
	], v(1, -1, -1), P0, Game.Stage.NORMAL, _v02())
	var acts := moves(g, v(1, 0, 1), v(0, 0, 1))
	eq(acts.size(), 2, "two actions, one per target")
	check(acts.all(func(a): return a.encircle != -1), "no version of the move skips the attack")
	check(play(g, v(1, 0, 1), v(0, 0, 1), v(0, 1, 1)), "Red picks the cannon")
	eq(type_at(g, v(0, 1, 1)), -1, "cannon removed")
	eq(type_at(g, v(0, 0, 0)), GUARD, "only one piece removed")
	done()


func _capture05(cfg: Config) -> Game:
	return combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P0, SOLDIER, v(0, 0, 0)],
		[P1, GUARD, v(0, 0, -1)], [P1, GENERAL, v(0, -1, -1)], [P1, SOLDIER, v(1, 1, 1)],
	], v(1, -1, 1), P1, Game.Stage.NORMAL, cfg)


func test_capture05_no_capture_onto_a_180_point() -> void:
	# The Guard would capture the soldier on (0,0,0) and then stand between
	# two Red soldiers on the x axis.
	var g := _capture05(_v02())
	check(not can_move(g, v(0, 0, -1), v(0, 0, 0)), "v0.2: no capture onto a 180° point")
	var old := _capture05(_v01())
	check(can_move(old, v(0, 0, -1), v(0, 0, 0)), "v0.1: the same capture is allowed")
	done()


func test_capture05_180_only_node() -> void:
	# Only an x-axis pair next to (0,0,0): closed in v0.2, open in v0.1.
	var spec := [
		[P0, GENERAL, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(1, 0, 0)],
		[P1, CANNON, v(0, 0, 1)], [P1, GUARD, v(0, 1, 0)], [P1, GENERAL, v(1, 1, 0)],
	]
	var g := combat(spec, v(1, -1, 1), P1, Game.Stage.NORMAL, _v02())
	check(not can_move(g, v(0, 0, 1), v(0, 0, 0)), "v0.2: cannon may not enter a 180° point")
	check(not can_move(g, v(0, 1, 0), v(0, 0, 0)), "v0.2: Guard may not enter a 180° point")
	var old := combat(spec, v(1, -1, 1), P1, Game.Stage.NORMAL, _v01())
	check(can_move(old, v(0, 0, 1), v(0, 0, 0)), "v0.1: a 180° point is open")
	done()


# --------------------------------------------------------------------------
# Throne
# --------------------------------------------------------------------------

func test_throne01_enemy_general_alone_cannot_veto() -> void:
	var spec := [
		[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(-1, -1, -1)],
		[P1, GENERAL, v(1, 1, 0)], [P1, GUARD, v(-1, -1, 0)], [P1, SOLDIER, v(-1, 1, -1)],
	]
	var g := combat(spec, v(1, 1, 1), P0, Game.Stage.NORMAL, _local_block())
	eq(g.throne_support(P0), 2, "General plus one soldier count as 2")
	check(not g.throne_blocked(P0), "local block: a Guard away from the throne does not block")
	check(play(g, v(0, 1, 1), v(1, 1, 1)), "the General enters")
	eq(g.result, Game.Result.SOVEREIGNTY, "sovereignty win")
	var old := combat(spec, v(1, 1, 1), P0, Game.Stage.NORMAL, _v01())
	check(not _has_throne_move(old, P0), "v0.1: the living Guard blocks")
	done()


func _throne02(general_at: Vector3i, stage := Game.Stage.NORMAL) -> Game:
	return combat([
		[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(-1, -1, -1)],
		[P1, GUARD, v(1, 1, 0)], [P1, GENERAL, general_at], [P1, SOLDIER, v(-1, 1, -1)],
	], v(1, 1, 1), P0, stage, _local_block())


func test_throne02_adjacent_protected_guard_blocks() -> void:
	var g := _throne02(v(1, 0, 0))
	check(g.throne_blocked(P0), "Guard next to the throne and protected: blocks")
	check(not _has_throne_move(g, P0), "no throne move")
	done()


func test_throne03_block_lifts() -> void:
	var g := _throne02(v(0, 0, 0))
	check(not g.throne_blocked(P0), "unprotected Guard (General at distance 2) does not block")
	check(_has_throne_move(g, P0), "throne move available")
	g = _throne02(v(1, 0, 0), Game.Stage.SUDDEN_DEATH)
	check(_has_throne_move(g, P0), "Sudden Death: protection gone, block gone")
	done()


func test_throne04_centre_needs_four_with_the_general() -> void:
	var three := combat([
		[P0, GENERAL, v(1, 0, 0)], [P0, SOLDIER, v(0, 1, 0)], [P0, SOLDIER, v(0, 0, 1)],
		[P0, SOLDIER, v(-1, -1, -1)],
		[P1, GENERAL, v(-1, 1, 1)], [P1, SOLDIER, v(-1, 1, -1)], [P1, SOLDIER, v(1, -1, -1)],
	], Board.CENTER, P0, Game.Stage.NORMAL, _v02())
	eq(three.support_needed(), 4, "centre needs 4")
	check(not _has_throne_move(three, P0), "3 including the General: not enough")
	var four := combat([
		[P0, GENERAL, v(1, 0, 0)], [P0, SOLDIER, v(0, 1, 0)], [P0, SOLDIER, v(0, 0, 1)],
		[P0, SOLDIER, v(-1, 0, 0)],
		[P1, GENERAL, v(-1, 1, 1)], [P1, SOLDIER, v(-1, 1, -1)], [P1, SOLDIER, v(1, -1, -1)],
	], Board.CENTER, P0, Game.Stage.NORMAL, _v02())
	check(play(four, v(1, 0, 0), Board.CENTER), "4 including the General: enters")
	eq(four.result, Game.Result.SOVEREIGNTY, "win stands although only 3 supporters remain")
	done()


func test_throne05_general_and_guard_endgame() -> void:
	var spec := [
		[P0, GENERAL, v(0, 1, 1)], [P0, GUARD, v(1, 0, 1)],
		[P1, GENERAL, v(-1, -1, -1)], [P1, GUARD, v(-1, -1, 0)],
	]
	var preset := combat(spec, v(1, 1, 1), P0, Game.Stage.NORMAL, _v02())
	eq(preset.stage, Game.Stage.SUDDEN_DEATH, "General–Guard endgame: Sudden Death")
	check(not _has_throne_move(preset, P0), "v0.2 preset: Blue's Guard is alive, so no throne win")
	var corner := combat(spec, v(1, 1, 1), P0, Game.Stage.NORMAL, _local_block())
	eq(corner.stage, Game.Stage.SUDDEN_DEATH, "General–Guard endgame: Sudden Death")
	check(not corner.is_protected(corner.piece_at(v(1, 0, 1))), "protection gone")
	check(play(corner, v(0, 1, 1), v(1, 1, 1)), "local block: corner General and Guard are enough")
	eq(corner.result, Game.Result.SOVEREIGNTY, "local block: corner sovereignty")
	var centre := combat([
		[P0, GENERAL, v(1, 0, 0)], [P0, GUARD, v(0, 1, 0)],
		[P1, GENERAL, v(-1, -1, -1)], [P1, GUARD, v(-1, -1, 0)],
	], Board.CENTER, P0, Game.Stage.NORMAL, _v02())
	check(not _has_throne_move(centre, P0), "centre: two pieces can never reach 4")
	done()


func test_v02_preset_needs_the_enemy_guard_gone() -> void:
	# Same as Throne-01, but with the preset: a living Guard anywhere blocks.
	var g := combat([
		[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(-1, -1, -1)],
		[P1, GENERAL, v(1, 1, 0)], [P1, GUARD, v(-1, -1, 0)], [P1, SOLDIER, v(-1, 1, -1)],
	], v(1, 1, 1), P0, Game.Stage.NORMAL, _v02())
	eq(g.throne_support(P0), 2, "support is complete (General counted)")
	check(g.throne_blocked(P0), "a living enemy Guard far from the throne still blocks")
	check(not _has_throne_move(g, P0), "no throne move while the Guard lives")
	done()


func test_v02_preset_throne_opens_when_the_guard_falls() -> void:
	# Red's General takes an unprotected Blue Guard next to the throne, then
	# enters the throne on its next turn.
	var g := combat([
		[P0, GENERAL, v(0, 1, 0)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(0, 1, 1)],
		[P0, SOLDIER, v(-1, -1, -1)],
		[P1, GENERAL, v(-1, -1, 1)], [P1, GUARD, v(1, 1, 0)], [P1, SOLDIER, v(-1, 1, -1)],
	], v(1, 1, 1), P0, Game.Stage.NORMAL, _v02())
	check(not g.is_protected(g.piece_at(v(1, 1, 0))), "setup: the Blue Guard is unprotected")
	check(play(g, v(0, 1, 0), v(1, 1, 0)), "Red's General captures the Guard")
	check(not g.throne_blocked(P0), "Guard gone: the throne is open to Red")
	check(play(g, v(-1, 1, -1), v(-1, 1, 0)), "Blue waits")
	check(play(g, v(1, 1, 0), v(1, 1, 1)), "the General enters")
	eq(g.result, Game.Result.SOVEREIGNTY, "sovereignty")
	done()


# --------------------------------------------------------------------------
# Break: tie-break stages
# --------------------------------------------------------------------------

const A0 := Vector3i(-1, 1, -1)
const A1 := Vector3i(-1, 1, 0)
const B0 := Vector3i(1, -1, -1)
const B1 := Vector3i(1, -1, 0)


func _shuttle(stage := Game.Stage.NORMAL) -> Game:
	return combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, GUARD, v(-1, -1, 0)], [P0, SOLDIER, A0],
		[P1, GENERAL, v(1, -1, 1)], [P1, GUARD, v(0, -1, 1)], [P1, SOLDIER, B0],
	], v(1, 1, 1), P0, stage, _v02())


func test_break01_twenty_quiet_moves_go_straight_to_sudden_death() -> void:
	var g := _shuttle()
	g.no_progress = 18
	check(play(g, A0, A1), "19th quiet move")
	eq(g.stage, Game.Stage.NORMAL, "19: still Normal")
	check(play(g, B0, B1), "20th quiet move")
	eq(g.stage, Game.Stage.SUDDEN_DEATH, "20: Sudden Death, no Siege")
	eq(g.no_progress, 0, "counter reset")
	eq(g.history.size(), 1, "repetition record reset")
	eq(g.current_player, P0, "next player still to move")
	check(not g.is_protected(g.piece_at(v(-1, -1, 0))), "protection gone for good")
	done()


func test_break02_capture_resets_but_protection_stays_off() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, GUARD, v(-1, -1, 0)], [P0, SOLDIER, A0],
		[P0, SOLDIER, v(0, 0, 1)],
		[P1, GENERAL, v(1, -1, 1)], [P1, GUARD, v(0, -1, 1)], [P1, SOLDIER, B0],
		[P1, SOLDIER, v(0, 1, 1)],
	], v(1, 1, 1), P0, Game.Stage.SUDDEN_DEATH, _v02())
	g.no_progress = 15
	check(play(g, v(0, 0, 1), v(0, 1, 1)), "Red captures a soldier")
	eq(g.no_progress, 0, "capture resets the counter")
	eq(g.stage, Game.Stage.SUDDEN_DEATH, "still Sudden Death")
	check(not g.is_protected(g.piece_at(v(-1, -1, 0))), "protection does not come back")
	g.no_progress = 19
	check(play(g, B0, B1), "20th quiet move in Sudden Death")
	eq(g.result, Game.Result.DRAW, "draw")
	done()


func test_break03_unavoidable_repetition() -> void:
	var g := _shuttle()
	for a in g.legal_actions():
		g.history[g._key_after(a)] = 2
	g._resolve_tiebreak()
	eq(g.stage, Game.Stage.SUDDEN_DEATH, "Normal → Sudden Death")
	check(not g.is_over(), "not containment")
	var sd := _shuttle(Game.Stage.SUDDEN_DEATH)
	for a in sd.legal_actions():
		sd.history[sd._key_after(a)] = 2
	sd._resolve_tiebreak()
	eq(sd.result, Game.Result.DRAW, "Sudden Death: draw")
	done()


func test_break04_win_beats_the_limit() -> void:
	var g := combat([
		[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(-1, -1, -1)],
		[P1, GENERAL, v(-1, 1, -1)], [P1, SOLDIER, v(-1, -1, 0)], [P1, SOLDIER, v(1, -1, -1)],
	], v(1, 1, 1), P0, Game.Stage.SUDDEN_DEATH, _v02())
	g.no_progress = 19
	check(play(g, v(0, 1, 1), v(1, 1, 1)), "the General enters on the 20th quiet move")
	eq(g.result, Game.Result.SOVEREIGNTY, "the win counts, not a draw")
	done()


# --------------------------------------------------------------------------
# Deployment
# --------------------------------------------------------------------------

func test_deployment01_centre() -> void:
	var g := Game.new(_v02())
	g.new_game(P0)
	check(g.legal_actions().all(func(a): return a.pos != Board.CENTER), "centre closed during deployment")
	var corner := combat([
		[P0, GENERAL, v(0, 0, 1)], [P0, SOLDIER, v(-1, -1, -1)],
		[P1, GENERAL, v(1, -1, 1)], [P1, GUARD, v(1, -1, 0)], [P1, SOLDIER, v(-1, 1, -1)],
	], v(1, 1, 1), P0, Game.Stage.NORMAL, _v02())
	check(can_move(corner, v(0, 0, 1), Board.CENTER), "corner throne: the centre is an ordinary node")
	done()


func test_double_pass_puts_the_throne_in_the_centre() -> void:
	var g := Game.new(_v02())
	g.setup_position(Game.Phase.AUCTION, [
		[P0, GENERAL, v(-1, -1, -1)], [P0, GUARD, v(-1, -1, 0)], [P0, SOLDIER, v(-1, 0, 0)],
		[P1, GENERAL, v(1, 1, 1)], [P1, GUARD, v(1, 1, 0)], [P1, SOLDIER, v(1, 0, 0)],
	])
	g.apply({"type": "pass"})
	g.apply({"type": "pass"})
	eq(g.throne, Board.CENTER, "double pass: centre throne")
	check(g.piece_at(Board.CENTER).is_empty(), "the throne is empty")
	done()


# --------------------------------------------------------------------------
# Records / preview
# --------------------------------------------------------------------------

func test_link_preview() -> void:
	var g := _link_position(_v02())
	var guard_id: int = g.piece_at(v(-1, -1, 0)).id
	var away := g.actions_for_piece(guard_id).filter(func(a): return a.to == v(-1, 0, 0))
	check(not away.is_empty() and not g.link_after(away[0]).protected, "preview: stepping away loses protection")
	check(g.actions_for_piece(guard_id).all(func(a): return not g.link_after(a).protected),
		"v0.2: every single step from distance 1 breaks protection (§8)")
	eq(g.piece_at(v(-1, -1, 0)).id, guard_id, "preview leaves the board unchanged")
	var old := _link_position(_v01())
	var old_id: int = old.piece_at(v(-1, -1, 0)).id
	var stay := old.actions_for_piece(old_id).filter(func(a): return a.to == v(0, -1, 0))
	check(not stay.is_empty() and old.link_after(stay[0]).protected, "v0.1: distance 2 keeps protection")
	done()


func test_records_carry_v02_fields() -> void:
	var g := _throne02(v(1, 0, 0))
	check(play(g, v(-1, -1, -1), v(-1, -1, 0)), "a quiet move")
	var r: Dictionary = g.records[-1]
	eq(r.blocking, [false, true], "Blue's Guard blocks Red's throne")
	eq(r.protected, [false, true], "Blue's Guard protected")
	eq(r.support, [2, 1], "support counts include the General; Blue's Guard sits next to the throne")
	eq(r.no_progress, 1, "no-progress count")
	done()
