## §4 Deployment.
extends "res://tests/test_case.gd"


func _deploy(spec: Array, to_move: int = P0) -> Game:
	var g := Game.new()
	g.setup_position(Game.Phase.DEPLOYMENT, spec, {"to_move": to_move, "placements": [3, 3]})
	return g


func _place_actions(g: Game, p: Vector3i) -> Array:
	return g.legal_actions().filter(func(a): return a.pos == p)


func test_cannon_first_then_soldiers_alternating() -> void:
	var g := Game.new()
	g.new_game(P1)
	eq(g.current_player, P1, "chosen first deployer starts")
	check(g.apply({"type": "place", "pos": v(-1, -1, 0)}), "P2 places")
	eq(type_at(g, v(-1, -1, 0)), CANNON, "first piece is the cannon")
	eq(g.current_player, P0, "turns alternate")
	check(g.apply({"type": "place", "pos": v(1, 1, 0)}), "P1 places")
	eq(type_at(g, v(1, 1, 0)), CANNON, "P1's first piece is the cannon")
	check(g.apply({"type": "place", "pos": v(0, 1, 0)}), "P2 second placement")
	eq(type_at(g, v(0, 1, 0)), SOLDIER, "later pieces are soldiers")
	done()


func test_centre_and_occupied_nodes_forbidden() -> void:
	var g := Game.new()
	g.new_game(P0)
	check(_place_actions(g, Board.CENTER).is_empty(), "centre cannot be used")
	check(not g.apply({"type": "place", "pos": Board.CENTER}), "apply rejects the centre")
	g.apply({"type": "place", "pos": v(1, 0, 0)})
	check(_place_actions(g, v(1, 0, 0)).is_empty(), "occupied node cannot be used")
	eq(g.legal_actions().size(), 25, "25 free non-centre nodes remain")
	done()


func test_two_corners_stay_empty() -> void:
	var corners := Board.corners()
	var spec: Array = []
	for i in 5:
		spec.append([i % 2, SOLDIER, corners[i]])
	var g := _deploy(spec)
	check(not _place_actions(g, corners[5]).is_empty(), "6th corner allowed while 3 are empty")
	g.apply({"type": "place", "pos": corners[5]})
	check(_place_actions(g, corners[6]).is_empty(), "7th corner refused: only 2 empty corners left")
	check(_place_actions(g, corners[7]).is_empty(), "8th corner refused")
	check(not g.legal_actions().is_empty(), "other nodes still available")
	done()


func test_formation_attack_is_mandatory() -> void:
	var g := _deploy([
		[P0, SOLDIER, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, -1)],
		[P1, SOLDIER, v(0, 0, -1)],
	])
	var acts := _place_actions(g, v(-1, 1, -1))
	eq(acts.size(), 1, "one placement option at the line-completing node")
	var target: int = g.piece_at(v(0, 0, -1)).id
	eq(acts[0].capture, target, "it must capture the adjacent enemy soldier")
	check(not g.apply({"type": "place", "pos": v(-1, 1, -1), "capture": -1}), "skipping the capture is illegal")
	check(g.apply(acts[0]), "placement with capture applies")
	check(g.piece_at(v(0, 0, -1)).is_empty(), "target removed, node left empty")
	eq(type_at(g, v(-1, 1, -1)), SOLDIER, "placed soldier stays on its own node")
	done()


func test_cannon_does_not_form_lines() -> void:
	var g := _deploy([
		[P0, CANNON, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, -1)],
		[P1, SOLDIER, v(0, 0, -1)],
	])
	var acts := _place_actions(g, v(-1, 1, -1))
	eq(acts.size(), 1, "single option")
	eq(acts[0].capture, -1, "no capture: the cannon is not part of a formation")
	done()


func test_diagonal_lines_do_not_count() -> void:
	var g := _deploy([
		[P0, SOLDIER, v(-1, -1, -1)], [P0, SOLDIER, v(0, 0, -1)],
		[P1, SOLDIER, v(1, 0, -1)],
	])
	var acts := _place_actions(g, v(1, 1, -1))
	eq(acts.size(), 1, "single option")
	eq(acts[0].capture, -1, "planar diagonal is not a formation")
	done()


func test_formation_targets_any_enemy_soldier() -> void:
	# Decision C5: adjacency is not required; cannons stay immune.
	var g := _deploy([
		[P0, SOLDIER, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, -1)],
		[P1, CANNON, v(0, 0, -1)],         # adjacent, but cannons are immune
		[P1, SOLDIER, v(1, 0, -1)],        # distance 2 from the line
		[P1, SOLDIER, v(1, 1, 1)],         # far corner, other layer
	])
	var acts := _place_actions(g, v(-1, 1, -1))
	var caps := acts.map(func(a): return a.capture)
	caps.sort()
	var expected := [g.piece_at(v(1, 0, -1)).id, g.piece_at(v(1, 1, 1)).id]
	expected.sort()
	eq(caps, expected, "every enemy soldier is a target, wherever it is")
	check(not caps.has(g.piece_at(v(0, 0, -1)).id), "the cannon is never a target")
	check(not g.apply({"type": "place", "pos": v(-1, 1, -1), "capture": -1}), "skipping the capture is still illegal")
	done()


func test_formation_needs_a_completed_line_for_any_target() -> void:
	var g := _deploy([
		[P0, SOLDIER, v(-1, -1, -1)],
		[P1, SOLDIER, v(1, 1, 1)],
	])
	for a in g.legal_actions():
		eq(a.capture, -1, "no line, no capture at %s" % Board.fmt(a.pos))
	done()


func test_formation_adjacent_only_variant() -> void:
	# The rulebook v0.1 wording stays available as a config switch.
	var cfg := Config.new()
	cfg.formation_any_target = false
	var g := Game.new(cfg)
	g.setup_position(Game.Phase.DEPLOYMENT, [
		[P0, SOLDIER, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, -1)],
		[P1, CANNON, v(0, 0, -1)],
		[P1, SOLDIER, v(1, 0, -1)],
	], {"to_move": P0, "placements": [3, 3]})
	var acts := _place_actions(g, v(-1, 1, -1))
	eq(acts.size(), 1, "single option")
	eq(acts[0].capture, -1, "adjacent-only: no legal target, so no attack")
	done()


func test_two_lines_union_but_one_capture() -> void:
	var g := _deploy([
		[P0, SOLDIER, v(-1, -1, -1)], [P0, SOLDIER, v(-1, 0, -1)],   # y-line
		[P0, SOLDIER, v(0, 1, -1)], [P0, SOLDIER, v(1, 1, -1)],      # x-line
		[P1, SOLDIER, v(0, -1, -1)],   # next to the y-line only
		[P1, SOLDIER, v(1, 1, 0)],     # next to the x-line only
	])
	var acts := _place_actions(g, v(-1, 1, -1))
	eq(acts.size(), 2, "targets from both new lines are offered")
	g.apply(acts[0])
	var enemy_soldiers := g.pieces_of(P1).size()
	eq(enemy_soldiers, 1, "only one enemy soldier is removed")
	done()


func test_full_deployment_random_games() -> void:
	var rng := RandomNumberGenerator.new()
	for game_i in 200:
		rng.seed = game_i
		var g := Game.new()
		g.new_game(game_i % 2)
		var steps := 0
		while g.phase == Game.Phase.DEPLOYMENT:
			var acts := g.legal_actions()
			if acts.is_empty():
				failures.append("game %d: no legal placement" % game_i)
				break
			g.apply(acts[rng.randi_range(0, acts.size() - 1)])
			steps += 1
		eq(steps, 16, "game %d: 16 placements" % game_i)
		eq(g.phase, Game.Phase.APPOINTMENT, "game %d: appointment follows" % game_i)
		var empty_corners := 0
		for c in Board.corners():
			if g.piece_at(c).is_empty():
				empty_corners += 1
		check(empty_corners >= 2, "game %d: at least two empty corners" % game_i)
		for pl in 2:
			check(g.appointment_candidates(pl).size() >= 2, "game %d: P%d keeps >= 2 soldiers" % [game_i, pl + 1])
			var cannons := g.pieces_of(pl).filter(func(pc): return pc.type == CANNON).size()
			eq(cannons, 1, "game %d: one cannon each" % game_i)
	done()
