## §11 repetition, no-progress stages and draws.
extends "res://tests/test_case.gd"

const T := Vector3i(1, 1, 1)

const A0 := Vector3i(-1, 1, -1)
const A1 := Vector3i(-1, 1, 0)
const B0 := Vector3i(1, -1, -1)
const B1 := Vector3i(1, -1, 0)


## Two soldiers far apart that can shuttle back and forth.
func _shuttle(cfg: Config = null, stage: int = Game.Stage.NORMAL) -> Game:
	return combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, GUARD, v(-1, -1, 0)], [P0, SOLDIER, A0],
		[P1, GENERAL, v(1, -1, 1)], [P1, GUARD, v(0, -1, 1)], [P1, SOLDIER, B0],
	], T, P0, stage, cfg)


func test_third_repetition_forbidden() -> void:
	var g := _shuttle()
	for i in 2:
		check(play(g, A0, A1), "P1 forward (%d)" % i)
		check(play(g, B0, B1), "P2 forward (%d)" % i)
		check(play(g, A1, A0), "P1 back (%d)" % i)
		if i == 0:
			check(play(g, B1, B0), "P2 back (first time)")
	check(not can_move(g, B1, B0), "moving back would create the start position a third time")
	check(not g.legal_actions().is_empty(), "other moves remain")
	check(not g.is_over(), "not a containment")
	check(not g.basic_combat_actions(P1).filter(func(a): return a.to == B0).is_empty(),
		"the move is still a basic legal action")
	done()


func test_swapping_identical_soldiers_is_same_state() -> void:
	var g := _shuttle()
	var e1 := g._entries()
	var ids := []
	for pc in g.pieces_of(P0):
		ids.append(pc.id)
	var e2 := e1.duplicate(true)
	var tmp = e2[ids[0]]
	e2[ids[0]] = e2[ids[1]]
	e2[ids[1]] = tmp
	eq(g._state_key(e1, P0), g._state_key(e2, P0), "piece identity is not part of the state")
	done()


func test_unavoidable_repetition_advances_stage() -> void:
	var g := _shuttle()
	for a in g.legal_actions():
		g.history[g._key_after(a)] = 2
	g._resolve_tiebreak()
	eq(g.stage, Game.Stage.SIEGE, "advanced to Siege")
	eq(g.current_player, P0, "same player still to move")
	eq(g.no_progress, 0, "counter reset")
	eq(g.history.size(), 1, "history reset; current position recorded once")
	eq(g.repetition_count(), 1, "current position counts as the first occurrence")
	check(not g.legal_actions().is_empty(), "moves available again")
	done()


func test_unavoidable_repetition_in_sudden_death_draws() -> void:
	var g := _shuttle(null, Game.Stage.SUDDEN_DEATH)
	for a in g.legal_actions():
		g.history[g._key_after(a)] = 2
	g._resolve_tiebreak()
	check(g.is_over(), "game over")
	eq(g.result, Game.Result.DRAW, "draw")
	done()


func test_no_progress_stages_then_draw() -> void:
	var cfg := Config.new()
	cfg.no_progress_normal = 4
	cfg.no_progress_siege = 2
	cfg.no_progress_sudden_death = 2
	var g := _shuttle(cfg)
	play(g, A0, A1); play(g, B0, B1); play(g, A1, A0)
	eq(g.no_progress, 3, "three quiet turns counted")
	eq(g.stage, Game.Stage.NORMAL, "still Normal")
	play(g, B1, B0)
	eq(g.stage, Game.Stage.SIEGE, "4 quiet turns: Siege")
	eq(g.no_progress, 0, "counter restarts")
	play(g, A0, A1); play(g, B0, B1)
	eq(g.stage, Game.Stage.SUDDEN_DEATH, "2 more: Sudden Death")
	play(g, A1, A0)
	check(not g.is_over(), "one short of the limit")
	play(g, B1, B0)
	eq(g.result, Game.Result.DRAW, "2 more in Sudden Death: draw")
	done()


func test_capture_resets_counter_but_not_decay() -> void:
	var g := combat([
		[P0, GENERAL, v(-1, -1, -1)], [P0, GUARD, v(-1, -1, 0)], [P0, SOLDIER, v(0, 0, 0)],
		[P0, SOLDIER, v(-1, 1, -1)],
		[P1, GENERAL, v(1, -1, 1)], [P1, GUARD, v(0, -1, 1)], [P1, SOLDIER, v(1, 1, -1)],
		[P1, SOLDIER, v(1, 0, 0)],
	], T, P0, Game.Stage.SIEGE)
	play(g, v(-1, 1, -1), v(-1, 1, 0))
	play(g, v(1, 1, -1), v(1, 1, 0))
	eq(g.no_progress, 2, "two quiet turns")
	play(g, v(0, 0, 0), v(1, 0, 0))
	eq(g.no_progress, 0, "capture resets the counter")
	eq(g.stage, Game.Stage.SIEGE, "protection decay is not undone")
	done()
