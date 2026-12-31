## §10 victory conditions and §11.3 General–Guard endgame.
extends "res://tests/test_case.gd"

const T := Vector3i(1, 1, 1)


func test_corner_throne_sovereignty() -> void:
	var g := combat([
		[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, CANNON, v(1, 1, 0)],
		[P1, GENERAL, v(-1, -1, -1)], [P1, SOLDIER, v(-1, -1, 0)],
	], T)
	eq(g.support_needed(), 2, "corner throne needs 2 supporters")
	check(play(g, v(0, 1, 1), T), "General enters the throne")
	check(g.is_over(), "game over")
	eq(g.winner, P0, "P1 wins")
	eq(g.result, Game.Result.SOVEREIGNTY, "by sovereignty")
	done()


func test_vacated_square_does_not_count() -> void:
	var g := combat([
		[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(-1, 0, 0)],
		[P1, GENERAL, v(-1, -1, -1)], [P1, SOLDIER, v(-1, -1, 0)],
	], T)
	check(not can_move(g, v(0, 1, 1), T), "General + 1 supporter is not enough after the move")
	done()


func test_throne_support_count() -> void:
	var g := combat([
		[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)],
		[P1, GENERAL, v(-1, -1, -1)], [P1, SOLDIER, v(1, 1, 0)],
	], T)
	eq(g.throne_support(P0), 1, "the General's own square never counts")
	eq(g.throne_support(P1), 1, "the other side counts its own pieces")
	check(not g.can_claim_throne(P0), "1 / 2 is not enough")
	done()


func test_enemy_guard_blocks_sovereignty() -> void:
	var g := combat([
		[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(1, 1, 0)],
		[P1, GENERAL, v(-1, -1, -1)], [P1, GUARD, v(-1, -1, 0)],
	], T)
	check(not g.can_claim_throne(P0), "an enemy Guard on the board blocks the throne")
	check(not can_move(g, v(0, 1, 1), T), "so the General cannot enter")
	done()


func test_centre_throne_needs_four() -> void:
	var spec := [
		[P0, GENERAL, v(1, 0, 0)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(0, 1, 0)],
		[P0, SOLDIER, v(0, -1, 0)], [P0, CANNON, v(0, 0, 1)],
		[P1, GENERAL, v(-1, -1, -1)], [P1, SOLDIER, v(1, 1, 1)],
	]
	var g := combat(spec, Board.CENTER)
	eq(g.support_needed(), 4, "centre throne needs 4 supporters")
	check(play(g, v(1, 0, 0), Board.CENTER), "General enters with 4 supporters")
	eq(g.result, Game.Result.SOVEREIGNTY, "sovereignty")
	spec.remove_at(4)
	g = combat(spec, Board.CENTER)
	check(not can_move(g, v(1, 0, 0), Board.CENTER), "3 supporters are not enough")
	done()


func test_win_beats_draw_threshold() -> void:
	var cfg := Config.new()
	cfg.no_progress_sudden_death = 1
	var g := combat([
		[P0, GENERAL, v(0, 1, 1)], [P0, SOLDIER, v(1, 0, 1)], [P0, SOLDIER, v(1, 1, 0)],
		[P1, GENERAL, v(-1, -1, -1)], [P1, SOLDIER, v(-1, -1, 0)],
	], T, P0, Game.Stage.SUDDEN_DEATH, cfg)
	play(g, v(0, 1, 1), T)
	eq(g.result, Game.Result.SOVEREIGNTY, "the winning move wins even as the last no-progress move")
	done()


func test_elimination_on_capture() -> void:
	var g := combat([
		[P0, GENERAL, v(1, 1, -1)], [P0, SOLDIER, v(0, 0, 0)],
		[P1, GENERAL, v(-1, -1, -1)], [P1, SOLDIER, v(1, 0, 0)],
	], T)
	play(g, v(0, 0, 0), v(1, 0, 0))
	eq(g.winner, P0, "capturing the last non-General piece wins")
	eq(g.result, Game.Result.ELIMINATION, "by elimination")
	done()


## P2's General is boxed in by P1's General and protected Guard;
## P2's cannon is boxed in by P1 soldiers and has no diagonal targets.
func _boxed_spec() -> Array:
	return [
		[P1, GENERAL, v(-1, -1, -1)], [P1, CANNON, v(-1, -1, 0)],
		[P0, GENERAL, v(0, -1, -1)], [P0, GUARD, v(-1, 0, -1)],
		[P0, SOLDIER, v(0, -1, 0)], [P0, SOLDIER, v(-1, 0, 0)], [P0, SOLDIER, v(-1, -1, 1)],
		[P0, SOLDIER, v(1, 0, 0)],
	]


func test_containment_at_start_of_turn() -> void:
	var g := combat(_boxed_spec(), T, P1)
	check(g.is_over(), "P2 has no legal action")
	eq(g.winner, P0, "P1 wins")
	eq(g.result, Game.Result.CONTAINMENT, "by containment")
	g = combat(_boxed_spec(), T, P0)
	check(not g.is_over(), "P1 to move: game on")
	play(g, v(1, 0, 0), v(1, -1, 0))
	eq(g.result, Game.Result.CONTAINMENT, "containment after P1's quiet move")
	done()


func test_stuck_general_is_not_containment() -> void:
	var spec := _boxed_spec()
	spec.remove_at(6)  # free (-1,-1,1) for the cannon
	var g := combat(spec, T, P1)
	check(not g.is_over(), "the cannon can still move")
	check(basic_moves(g, v(-1, -1, -1)).is_empty(), "though the General cannot")
	done()


func test_encircled_squares_count_toward_containment() -> void:
	var spec := _boxed_spec()
	spec.remove_at(7)
	spec.remove_at(6)
	# (-1,-1,1) is empty but encircled; the cannon's diagonal targets all land
	# on encircled nodes too.
	spec.append([P0, SOLDIER, v(0, -1, 1)])
	spec.append([P0, SOLDIER, v(-1, 0, 1)])
	spec.append([P0, SOLDIER, v(0, 0, 1)])
	var g := combat(spec, T, P1)
	eq(g.result, Game.Result.CONTAINMENT, "only moves into encirclements left: contained")
	done()


func test_general_guard_endgame_at_start() -> void:
	var g := combat([
		[P0, GENERAL, v(0, 0, 0)], [P0, GUARD, v(-1, -1, -1)],
		[P1, GUARD, v(1, 0, 0)], [P1, GENERAL, v(1, 0, -1)],
	], T)
	check(g.endgame_triggered, "endgame detected")
	eq(g.stage, Game.Stage.SUDDEN_DEATH, "Sudden Death")
	check(can_move(g, v(0, 0, 0), v(1, 0, 0)), "Guard next to its General can be taken")
	done()


func test_general_guard_endgame_after_capture() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, GUARD, v(-1, -1, 0)], [P0, SOLDIER, v(1, -1, -1)],
		[P1, GENERAL, v(1, 1, -1)], [P1, GUARD, v(1, 0, -1)],
	], T, P1)
	eq(g.stage, Game.Stage.NORMAL, "not yet")
	play(g, v(1, 0, -1), v(1, -1, -1))
	check(g.endgame_triggered, "triggered by the capture")
	eq(g.stage, Game.Stage.SUDDEN_DEATH, "Sudden Death")
	check(not g.is_protected(g.find_piece(P0, GUARD)), "protection removed")
	done()
